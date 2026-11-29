import { tintAt, type BaseFurTint } from './base-color';
import { coatLayerMasks, diluteCalicoFaceBottom } from './generated';
import { catEarOnSide, type CatConfig } from '../cat';
import { coatPart } from '../cat-coat-recipe';
import { paleNeckChest, paleNeckFace } from './pale-neck';

type CoveragePart = 'face' | 'body';
type CoatLayer = {
  choice: string;
  runs: (typeof coatLayerMasks)[string][string];
  part?: CoveragePart;
  detail?: boolean;
  neckSeam?: boolean;
};
function onFace(cell: number) {
  return Math.floor(cell / 80) <= diluteCalicoFaceBottom[cell % 80]!;
}

const stockEdges: Readonly<Record<string, string>> = {
  'face-none': 'face-none-stock',
  'body-none': 'body-none-stock',
  'face-chin': 'face-chin-stock-edge',
  'face-muzzle': 'face-muzzle-stock-edge',
  'face-wide': 'face-wide-stock-edge',
  'face-left': 'face-left-stock-edge',
  'face-right': 'face-right-stock-edge',
};

export function selectedCoatLayers(id: string, appearance: CatConfig, localCoverage: boolean,
  naturalEdges = false, refineNeck = false, cleanPaleEar = false, cleanCheek = false, stockBib = false,
): CoatLayer[] {
  const masks = coatLayerMasks[id];
  const { coatDetail, coatCoverage, coatFaceCoverage, coatBodyCoverage } = appearance;
  const layer = (original: string | undefined, part?: CoveragePart, detail?: boolean): CoatLayer[] => {
    const stockChoice = stockBib && original === 'body-bib' ? 'body-bib-stock'
      : original && naturalEdges ? stockEdges[original] ?? original : original;
    const choice = cleanCheek && (original === 'face-wide' || original === 'face-right')
      ? stockChoice + '-clean-cheek' : stockChoice;
    return choice && masks && Object.hasOwn(masks, choice) ? [{ choice, runs: masks[choice], part, detail }] : [];
  };
  if (id !== 'CC12') return [...layer(coatDetail), ...layer(coatCoverage)];
  const neckSeam = !refineNeck || !localCoverage ? undefined
    : coatFaceCoverage === 'face-chin' && coatBodyCoverage === 'body-bib-socks' ? 'chin-bib-socks-join'
    : coatFaceCoverage === 'face-none' && coatBodyCoverage === 'body-none' ? 'no-base-neck-line'
    : undefined;
  // Local shapes replace their part of the whole-cat distribution. CC12
  // details then repaint pigment only, even where a new shape adds pale fur.
  return [
    ...layer(coatCoverage),
    ...(localCoverage ? [...layer(coatFaceCoverage, 'face'), ...layer(coatBodyCoverage, 'body')] : []),
    ...(localCoverage && cleanPaleEar && coatFaceCoverage === 'face-mostly' && catEarOnSide(appearance, 'right') === 'CE01'
      ? layer('face-mostly-right-ear-fur', 'face') : []),
    ...layer(neckSeam).map(seam => ({ ...seam, neckSeam: true })),
    ...layer(coatDetail, undefined, true),
  ];
}

const lightDonors = new Set([1398, 2380, 3097]);
const cells = (points: readonly (readonly [x: number, y: number])[]) => points.map(([x, y]) => y * 80 + x);
const neckProbes = cells([[32, 43], [38, 43], [43, 43], [34, 44], [39, 45], [45, 43]]);
const chestProbes = cells([[33, 49], [39, 49], [44, 49], [35, 51], [42, 51], [45, 51]]);

function neckTransition(light: Uint8Array) {
  const underChin = neckProbes.filter(cell => light[cell]).length >= 3;
  const upperChest = chestProbes.filter(cell => light[cell]).length >= 3;
  if (underChin) return upperChest ? 'neck-join' : 'neck-face';
  return upperChest ? 'neck-chest' : undefined;
}

const paleJawRuns = coatLayerMasks.CC12!['face-none-pale-jaw']!;

export function roundNoBaseJaw(data: Uint8ClampedArray, roles: Uint8ClampedArray, light: Uint8Array) {
  if (neckTransition(light) !== 'neck-chest') return;
  for (const [start, length] of paleJawRuns) {
    const row = Math.floor(start / 80);
    // Extend the two existing jaw steps. Leave the next row of chest fur intact.
    if (row > 46) continue;
    const center = row * 80 + 38;
    const donor = center * 4;
    if (light[center] || data[donor + 3] !== 255 || roles[donor] !== 1 || roles[donor + 1] !== 0) continue;
    const fur = data.subarray(donor, donor + 3);
    for (let cell = start; cell < start + length; cell++) {
      const i = cell * 4;
      if (!light[cell] || data[i + 3] !== 255 || roles[i] !== 1 || roles[i + 1] !== 0) continue;
      data.set(fur, i);
      light[cell] = 0;
    }
  }
}

export function paintCoatLayers(pixels: ImageData, roles: Uint8ClampedArray,
  layers: readonly CoatLayer[], base?: BaseFurTint,
  face?: { eyes: Uint8ClampedArray; mouth: Uint8ClampedArray },
  coverageStock?: Uint8ClampedArray,
  naturalEdges = false, roundPaleJaw = false, roundSharedJaw = false, neck?: Uint8Array,
) {
  const { data } = pixels;
  // The immutable color donors come from the current coat before applying
  // any of its editable layers.
  const source = layers.length ? data.slice() : data;
  const faceOverride = layers.some(layer => layer.part === 'face');
  const bodyOverride = layers.some(layer => layer.part === 'body');
  // Draw in material order. The original material map starts from immutable
  // recipe cells, before shade/coat, and all paint layers update its semantics.
  let localLight: Uint8Array | undefined;
  if (coverageStock && (faceOverride || bodyOverride)) {
    const lightRGB = new Set([0xfffaf3, 0xf7f3ee, 0xedebe9]);
    localLight = Uint8Array.from({ length: 80 * 80 }, (_, cell) => {
      const i = cell * 4;
      const rgb = coverageStock[i]! << 16 | coverageStock[i + 1]! << 8 | coverageStock[i + 2]!;
      return Number(roles[i] === 1 && lightRGB.has(rgb));
    });
  }
  if (base) {
    for (let i = 0; i < data.length; i += 4) {
      if (data[i + 3] !== 255 || roles[i] !== 1) continue;
      const shade = tintAt(base, i);
      if (shade) data.set(shade, i);
    }
  }
  if (face && base) {
    // The backing carries the true fur color under each feature. It cannot
    // use the eyes/mouth values from the flattened stock cel.
    for (const backing of [face.eyes, face.mouth]) {
      const localTint = { ...base, stock: backing.slice() };
      for (let i = 0; i < backing.length; i += 4) {
        if (!backing[i + 3]) continue;
        const shade = tintAt(localTint, i);
        if (shade) backing.set(shade, i);
      }
    }
  }
  const keepFaceSpots = layers.some(layer => layer.choice === 'face-none-stock');
  const keepBodySpots = layers.some(layer => layer.choice === 'body-none-stock');
  const stockBib = layers.some(layer => layer.choice === 'body-bib-stock');
  const paint = ({ choice, runs, part, detail, neckSeam }: CoatLayer, transition = false) => {
    const paleEarPatch = choice === 'face-mostly-right-ear-fur';
    for (const [start, length, donor] of runs) {
      const startOffset = donor * 4;
      const ink = (base && tintAt(base, startOffset)) ?? source.subarray(startOffset, startOffset + 3);
      for (let cell = start; cell < start + length; cell++) {
        if (detail && localLight?.[cell]) continue;
        if (transition && (onFace(cell) ? keepFaceSpots : keepBodySpots || stockBib)) continue;
        if (!transition && !part && !detail && !neckSeam && (onFace(cell) ? faceOverride : bodyOverride)) continue;
        const i = cell * 4;
        const owner = roles[i + 1];
        const outerEar = choice === 'face-mostly' && (owner === coatPart.leftEar || owner === coatPart.rightEar);
        const tail = (choice === 'body-none' || choice === 'body-none-stock' || choice === 'body-bib-stock')
          && owner === coatPart.tail;
        // These four authored fur cells share the inner-ear component ownership.
        const earRootFur = paleEarPatch && owner === coatPart.rightEar;
        const paletteFur = roles[i] === 1 && (owner === 0 || outerEar || tail);
        if (data[i + 3] === 255 && (paletteFur || earRootFur)) {
          data.set(ink, i);
          if (localLight && !detail) localLight[cell] = Number(lightDonors.has(donor));
        } else if (face && part === 'face') {
          const backing = owner === coatPart.leftEye || owner === coatPart.rightEye ? face.eyes : face.mouth;
          if (backing[i + 3]) backing.set(ink, i);
        }
      }
    }
  };
  for (const layer of layers) if (!layer.detail && !layer.neckSeam) paint(layer);
  // When the other part inherits the original distribution, leave it alone.
  const protectOriginalPart = keepFaceSpots && !bodyOverride || keepBodySpots && !faceOverride;
  const transition = localLight && neckTransition(localLight);
  if (transition && !protectOriginalPart) {
    const choice = naturalEdges && transition === 'neck-chest' ? 'neck-chest-stock-edge' : transition;
    if (choice) paint({ choice, runs: coatLayerMasks.CC12![choice]! }, true);
  }
  if (roundPaleJaw && keepFaceSpots && !keepBodySpots && transition === 'neck-chest') {
    const choice = 'face-none-pale-jaw';
    paint({ choice, runs: paleJawRuns, neckSeam: true });
  }
  for (const layer of layers) if (layer.neckSeam) paint(layer);
  if (roundSharedJaw && keepFaceSpots && !keepBodySpots && localLight) roundNoBaseJaw(data, roles, localLight);
  for (const layer of layers) if (layer.detail) paint(layer);
  if (neck && localLight) {
    for (let cell = 37 * 80; cell < 54 * 80; cell++) {
      if (localLight[cell]) neck[cell] = onFace(cell) ? paleNeckFace : paleNeckChest;
    }
  }
}

// Recoloring black can turn its almost-black upper-paw shadow into a
// conspicuous two-row strip. The mask uses nearby swatches on the same paw.
export function softenRecoloredBlackCuff(pixels: ImageData, roles: Uint8ClampedArray, stock: Uint8ClampedArray) {
  const { data } = pixels;
  const tone = (i: number) => (2 * data[i]! + 5 * data[i + 1]! + data[i + 2]!) / 8;
  const lead = tone((60 * 80 + 32) * 4);
  const shadow = tone((61 * 80 + 32) * 4);
  if (lead - shadow < 12) return;
  for (const [start, length, donor] of coatLayerMasks.black!['front-cuff-transition']!) {
    const sample = donor * 4;
    if (roles[sample] !== 1 || roles[sample + 1] !== 0) continue;
    for (let cell = start; cell < start + length; cell++) {
      const i = cell * 4;
      if (roles[i] !== 1 || roles[i + 1] !== 0 || data[i + 3] !== 255) continue;
      const original = stock[i]! << 16 | stock[i + 1]! << 8 | stock[i + 2]!;
      if (original === 0x151416) data.set(data.subarray(sample, sample + 3), i);
    }
  }
}

// White's slight native forepaw shadow becomes the darkest fur swatch under
// recoloring. Carry the local paw tone up through just those shadow pixels.
export function softenRecoloredWhiteCuff({ data }: ImageData, roles: Uint8ClampedArray, stock: Uint8ClampedArray) {
  for (const [start, pawX] of [[27, 31], [41, 44]] as const) {
    const paw = (64 * 80 + pawX) * 4;
    if (roles[paw] !== 1 || roles[paw + 1] !== 0 || data[paw + 3] !== 255) continue;
    for (let y = 61; y <= 63; y++) {
      for (let x = start; x < start + 8; x++) {
        const i = (y * 80 + x) * 4;
        if (roles[i] !== 1 || roles[i + 1] !== 0 || data[i + 3] !== 255) continue;
        const original = stock[i]! << 16 | stock[i + 1]! << 8 | stock[i + 2]!;
        if (original === 0xedebea) data.set(data.subarray(paw, paw + 3), i);
      }
    }
  }
}
