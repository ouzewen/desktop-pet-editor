import { coatBaseColors, tintAt, type BaseFurTint, type CoatBaseColor } from './base-color';
import { coatLayerMasks, diluteCalicoFaceBottom } from './generated';
import type { CatConfig } from '../cat';
import { coatPart } from '../cat-coat-recipe';
import { roundNoBaseJaw } from './paint';
import { isPaleNeckRow, paleNeckChest, paleNeckFace } from './pale-neck';

type Recipe = 'calico' | 'CC10';
type FurRGB = readonly [number, number, number];
type Backings = { eyes: Uint8ClampedArray; mouth: Uint8ClampedArray };
type NoBaseReference = Partial<Backings> & {
  fur: Uint8ClampedArray;
  roles: Uint8ClampedArray;
  repairRightCheek: boolean;
};
type Distribution = { id: Recipe; face?: string; body?: string; color?: CoatBaseColor };
const authoredShapes = coatLayerMasks.CC12!;
const lightDonorShade: Readonly<Record<number, number>> = { 1398: 1, 2380: 2, 3097: 3 };
const rightEarRootFur = new Set(authoredShapes['face-mostly-right-ear-fur']!.flatMap(
  ([start, length]) => Array.from({ length }, (_, index) => start + index),
));
const templateShade: Readonly<Record<number, number>> = { 0xfffaf3: 1, 0xf7f3ee: 2, 0xedebe9: 3 };
const calicoShade: Readonly<Record<number, number>> = { 0xfdfdfd: 1, 0xe7e6e9: 2, 0xd8d7dd: 2, 0xd5d3de: 3 };
const rightHindPawSockEdge = (64 * 80 + 59) * 4;
const protectedInk = new Set([0x3e221d, 0x272120, 0x381c11, 0x594036, 0x291e22, 0x45291e]);
// These stock outline cells can be left inside the light fur when a
// distribution covers the old cheek or neck boundary.
const coveredOutlineFragments = {
  calico: [
    { cells: [23 * 80 + 34], donor: 23 * 80 + 35 },
    { cells: [44 * 80 + 50, 44 * 80 + 51, 43 * 80 + 52, 43 * 80 + 53], donor: 44 * 80 + 52 },
  ],
  CC10: [
    { cells: [44 * 80 + 50, 44 * 80 + 51], donor: 44 * 80 + 52 },
  ],
};
const ringOffsets = [-81, -80, -79, -1, 1, 79, 80, 81];
const legacyCoverage: Readonly<Record<string, readonly [string, string]>> = {
  'low-white': ['face-chin', 'body-bib'],
  'high-white': ['face-wide', 'body-broad'],
};

export function adaptedCalicoDistribution(id: string, config: CatConfig): Distribution | undefined {
  if (id !== 'calico' && id !== 'CC10') return;
  const legacy = config.coatCoverage && legacyCoverage[config.coatCoverage];
  const face = config.coatFaceCoverage ?? (legacy ? legacy[0] : undefined);
  const body = config.coatBodyCoverage ?? (legacy ? legacy[1] : undefined);
  const hasPale = (face ? face !== 'face-none' : id === 'calico')
    || (body ? body !== 'body-none' : id === 'calico');
  const color = hasPale ? config.coatBaseColor : undefined;
  // The tortoiseshell already has no pale fur in either native region.
  if ((id === 'CC10' && !hasPale) || (!face && !body && !color)) return;
  return { id, face, body, color };
}

const rgbCode = (pixels: Uint8ClampedArray, i: number) => pixels[i]! << 16 | pixels[i + 1]! << 8 | pixels[i + 2]!;
const rgb = (hex: number): FurRGB => [hex >>> 16, hex >>> 8 & 255, hex & 255];
const onFace = (cell: number) => Math.floor(cell / 80) <= diluteCalicoFaceBottom[cell % 80]!;

function paleShape(choice: string | undefined, template: Uint8ClampedArray) {
  if (!choice) return;
  if (choice === 'face-none' || choice === 'body-none') return new Uint8Array(80 * 80);
  // The source layers are changes to the dilute calico stock. Recover the
  // entire pale area, including pixels that were already pale in the stock.
  const shades = Uint8Array.from({ length: 80 * 80 }, (_, cell) => templateShade[rgbCode(template, cell * 4)] ?? 0);
  for (const [start, count, donor] of authoredShapes[choice] ?? []) {
    shades.fill(lightDonorShade[donor] ?? 0, start, start + count);
  }
  return shades;
}

const sharedBodyChoices: Readonly<Record<string, string>> = {
  'body-shared-bib': 'body-bib',
  'body-broad': 'body-broad',
  'body-mostly': 'body-mostly',
};

export function isSharedCalicoBodyChoice(choice: string | undefined): choice is string {
  return choice !== undefined && Object.hasOwn(sharedBodyChoices, choice);
}

export function sharedCalicoBodyShape(choice: string, template: Uint8ClampedArray,
  calico: Uint8ClampedArray, roles: Uint8ClampedArray,
) {
  const shape = paleShape(sharedBodyChoices[choice], template)!;
  // Use the same body-only fur and original color exclusions as the calico.
  // Keep the receiving breed's outline and tail in its own composition.
  const pale = shape.map((shade, cell) => {
    const i = cell * 4;
    const color = rgbCode(calico, i);
    if (calico[i + 3] !== 255 || roles[i] !== 1 || roles[i + 1] !== 0 || protectedInk.has(color)) return 0;
    return onFace(cell) ? calicoShade[color] ?? 0 : shade;
  });
  // Resolve the old seam against the donor's original head fur. Only its
  // body footprint is transferred, and the receiving breed keeps its linework.
  for (const { cells, donor } of coveredOutlineFragments.calico) {
    const shade = pale[donor];
    if (shade && cells.every(cell => !onFace(cell)) && isCoveredOutline(cells, pale, roles, calico)) {
      for (const cell of cells) pale[cell] = shade;
    }
  }
  return pale.map((shade, cell) => onFace(cell) ? 0 : shade);
}

function isCoveredOutline(cells: readonly number[], pale: Uint8Array, roles: Uint8ClampedArray, pixels: Uint8ClampedArray) {
  return cells.every(cell => roles[cell * 4] === 2 && roles[cell * 4 + 1] === 0 && pixels[cell * 4 + 3] === 255
    && ringOffsets.every(offset => cells.includes(cell + offset) || pale[cell + offset]));
}

function palePalette(id: Recipe, source: Uint8ClampedArray, color: CoatBaseColor | undefined) {
  const main = color ? rgb(Number.parseInt(coatBaseColors[color].hex.slice(1), 16))
    : id === 'calico' ? rgb(rgbCode(source, (17 * 80 + 38) * 4)) : rgb(0xfbf5ea);
  return [main, main.map(channel => Math.max(0, channel - 10)), main.map(channel => Math.max(0, channel - 20))];
}

export function paintSharedPaleCrown(
  { data }: ImageData, roles: Uint8ClampedArray, pigmentSource: Uint8ClampedArray, id: Recipe | 'CC12',
  color: CoatBaseColor | undefined, tint: BaseFurTint | undefined,
) {
  const donorColor = (donor: number) => {
    const offset = donor * 4;
    return (tint && tintAt(tint, offset)) ?? pigmentSource.subarray(offset, offset + 3);
  };
  const pale = id === 'CC12' ? [1398, 2380, 3097].map(donorColor) : palePalette(id, pigmentSource, color);
  for (const [start, count, donor] of authoredShapes['face-mostly-shared-crown']!) {
    const shade = lightDonorShade[donor];
    const pigment = shade ? pale[shade - 1]! : pigmentSource.subarray(donor * 4, donor * 4 + 3);
    for (let cell = start; cell < start + count; cell++) {
      const i = cell * 4;
      const part = roles[i + 1];
      // The right ear root's four fur cells share the inner-ear ownership.
      const earRoot = part === coatPart.rightEar && rightEarRootFur.has(cell);
      const fur = roles[i] === 1 && (part === 0 || part === coatPart.leftEar || part === coatPart.rightEar);
      if (data[i + 3] === 255 && (fur || earRoot)) data.set(pigment, i);
    }
  }
  return pale;
}

// The no-base reference is the assembled dilute-calico cel, including its
// authored face/body/neck layers. These are material swatches in that cel.
const noBaseCalicoDonors: Readonly<Record<number, readonly [cell: number, shadeOffset: number]>> = {
  0x363335: [13 * 80 + 33, -9],
  0x60626a: [13 * 80 + 33, -3],
  0x63666f: [13 * 80 + 33, 0],
  0x676a73: [13 * 80 + 33, 4],
  0x838088: [62 * 80 + 65, 0],
  0x8d95a7: [62 * 80 + 65, 7],
  0xa9abb4: [62 * 80 + 65, 14],
  0xbcb3af: [62 * 80 + 65, 18],
  0xd7bea8: [8 * 80 + 51, 0],
  0xe1c3a6: [6 * 80 + 53, 0],
  0xf4d3b1: [51 * 80 + 60, 0],
};

function sharedNoBasePalette(source: Uint8ClampedArray) {
  return new Map(Object.entries(noBaseCalicoDonors).map(([material, [cell, shade]]) => [
    Number(material), source.subarray(cell * 4, cell * 4 + 3)
      .map(channel => channel + shade),
  ]));
}

function nearbyPigmentCell(cell: number, samples: readonly number[]) {
  const x = cell % 80, y = Math.floor(cell / 80);
  let best = Infinity;
  let donor = samples[0]!;
  for (const sample of samples) {
    const dx = sample % 80 - x, dy = Math.floor(sample / 80) - y;
    const distance = dx * dx + dy * dy * 2;
    if (distance < best) {
      best = distance;
      donor = sample;
    }
  }
  return donor;
}

export function paintAdaptedCalicoDistribution(
  pixels: ImageData, roles: Uint8ClampedArray, native: Uint8ClampedArray, template: Uint8ClampedArray,
  distribution: Distribution, backings: Backings, nativeBackings: Backings, cleanCoveredOutline: boolean,
  noBaseReference?: NoBaseReference, roundSharedJaw = false, repairBibHindPaw = false, neck?: Uint8Array,
) {
  const { data } = pixels;
  const source = data.slice();
  const repairSockEdge = repairBibHindPaw && distribution.id === 'calico' && distribution.body === 'body-bib'
    && roles[rightHindPawSockEdge] === 1 && roles[rightHindPawSockEdge + 1] === 0
    && rgbCode(native, rightHindPawSockEdge) === 0xdbc2b7;
  const noBasePalette = noBaseReference || repairSockEdge ? sharedNoBasePalette(source) : undefined;
  const face = paleShape(distribution.face, template);
  const body = paleShape(distribution.body, template);
  const pale = palePalette(distribution.id, source, distribution.color);
  const paleCells = cleanCoveredOutline && (face || body) ? new Uint8Array(80 * 80) : undefined;
  const samples = { face: [] as number[], body: [] as number[] };
  const naturalShade = distribution.id === 'calico' ? calicoShade : {};
  const nativePale = (raw: Uint8ClampedArray, i: number) => naturalShade[rgbCode(raw, i)] ?? 0;
  if (distribution.id === 'calico' && (face || body)) {
    for (let cell = 0; cell < 80 * 80; cell++) {
      const i = cell * 4;
      if (roles[i] === 1 && roles[i + 1] === 0 && native[i + 3] === 255
        && !nativePale(native, i) && !protectedInk.has(rgbCode(native, i))) {
        samples[onFace(cell) ? 'face' : 'body'].push(cell);
      }
    }
  }

  const paint = (image: Uint8ClampedArray, i: number, shape: Uint8Array | undefined, donors: readonly number[],
    original: Uint8ClampedArray, reference?: Uint8ClampedArray | null, referenceOffset = i) => {
    const oldShade = nativePale(original, i);
    if (reference !== undefined) {
      const pigment = reference?.[referenceOffset + 3] && noBasePalette?.get(rgbCode(reference, referenceOffset));
      if (pigment) image.set(pigment, i);
      return pigment ? 0 : oldShade;
    }
    const newShade = shape ? shape[i / 4]! : oldShade;
    if (newShade) {
      if (!oldShade || distribution.color) image.set(pale[newShade - 1]!, i);
    } else if (oldShade || (repairSockEdge && i === rightHindPawSockEdge)) {
      const donor = nearbyPigmentCell(i / 4, donors) * 4;
      // The stock sock edge was treated as fur and spread into the cleared
      // sock. Restore just that edge and the cells that sampled it, using the
      // same warm fur and underside tones as the no-base reference.
      const repaired = repairSockEdge && (i === rightHindPawSockEdge || donor === rightHindPawSockEdge)
        ? noBasePalette?.get(oldShade === 3 || i === rightHindPawSockEdge ? 0xd7bea8 : 0xe1c3a6) : undefined;
      image.set(repaired ?? source.subarray(donor, donor + 3), i);
    }
    return newShade;
  };
  for (let cell = 0; cell < 80 * 80; cell++) {
    const i = cell * 4;
    const head = onFace(cell), shape = head ? face : body;
    const donors = head ? samples.face : samples.body;
    const part = roles[i + 1];
    const noBase = noBaseReference && (head ? distribution.face === 'face-none' : distribution.body === 'body-none');
    // Keep replacement ears, pink ear interiors, linework, and the existing
    // tail markings. Removing all body pale fur can also remove a pale tip.
    const ear = part === coatPart.leftEar || part === coatPart.rightEar;
    const tailShape = part === coatPart.tail && distribution.body !== 'body-none' ? undefined : shape;
    if (data[i + 3] === 255 && roles[i] === 1 && !protectedInk.has(rgbCode(native, i))) {
      // This point between the right whiskers is calico fur but dilute-calico
      // linework. Use the corresponding shaded cheek fur one row above.
      const repairCheek = noBase && noBaseReference.repairRightCheek && cell === 31 * 80 + 60;
      const referenceOffset = repairCheek ? i - 80 * 4 : i;
      const reference = noBase ? (noBaseReference.roles[referenceOffset] === 1 ? noBaseReference.fur : null) : undefined;
      const shade = paint(data, i, part === coatPart.tail ? tailShape : ear ? undefined : shape, donors, native,
        reference, referenceOffset);
      if (paleCells) paleCells[cell] = shade;
      if (neck && shade && !part && isPaleNeckRow(Math.floor(cell / 80))) {
        neck[cell] = head ? paleNeckFace : paleNeckChest;
      }
    }
    if (head && (shape || distribution.color)) {
      for (const part of ['eyes', 'mouth'] as const) {
        if (backings[part][i + 3]) paint(backings[part], i, shape, donors, nativeBackings[part],
          noBase ? noBaseReference[part] ?? null : undefined);
      }
    }
  }
  if (paleCells) {
    if (roundSharedJaw && distribution.id === 'calico' && distribution.face === 'face-none'
      && distribution.body !== 'body-none') roundNoBaseJaw(data, roles, paleCells);
    for (const { cells, donor } of coveredOutlineFragments[distribution.id]) {
      if (!paleCells[donor] || !isCoveredOutline(cells, paleCells, roles, data)) continue;
      const color = data.subarray(donor * 4, donor * 4 + 3);
      for (const cell of cells) data.set(color, cell * 4);
    }
  }
}
