import type { CatConfig } from '../cat';
import { coatBaseColors, type BaseFurTint } from './base-color';
import { cowFaceMasks } from './cow-face.generated';
import { isPaleNeckRow, paleNeckFace, whitePaleFace } from './pale-neck';

export const cowFaceChoices = [
  { id: 'face-cow-muzzle', name: '口鼻浅底' },
  { id: 'face-cow-blaze', name: '八字开脸' },
  { id: 'face-cow-cap', name: '近全浅底' },
] as const;

const faceColors: Partial<Record<CatConfig['palette'], readonly [number, number]>> = {
  CC01: [0xfdfdfd, 0xd3d0dc],
  CC02: [0xfdfdfd, 0xf2f1f6],
  CC05: [0xfdfdfd, 0xebeaf1],
  CC06: [0xfdfdfd, 0xeeedf2],
  CC09: [whitePaleFace, 0xedebea],
};

export function cowFaceMask(config: CatConfig) {
  const { coatFaceCoverage } = config;
  return coatFaceCoverage && faceColors[config.palette] && Object.hasOwn(cowFaceMasks, coatFaceCoverage)
    ? cowFaceMasks[coatFaceCoverage] : undefined;
}

const rgb = (color: number) => [color >>> 16, color >>> 8 & 255, color & 255];

function isOpaqueFur(data: Uint8ClampedArray, roles: Uint8ClampedArray, offset: number) {
  return roles[offset] === 1 && roles[offset + 1] === 0 && data[offset + 3] === 255;
}

export function paintCowFace(
  { data }: ImageData,
  roles: Uint8ClampedArray,
  mask: NonNullable<ReturnType<typeof cowFaceMask>>,
  config: CatConfig,
  face: { eyes: Uint8ClampedArray; mouth: Uint8ClampedArray },
  tint: BaseFurTint | undefined,
  chest?: Uint8Array,
  neck?: Uint8Array,
) {
  const [lightColor, shadowColor] = faceColors[config.palette]!;
  const light = rgb(lightColor);
  const shadow = neck && config.palette === 'CC09' ? light.map(channel => channel - 7) : rgb(shadowColor);
  const selected = config.coatBaseColor;
  const main = tint?.shades.get(lightColor)
    ?? (selected ? rgb(Number.parseInt(coatBaseColors[selected].hex.slice(1), 16)) : light);
  const underJaw = tint?.shades.get(shadowColor) ?? (selected ? shadow.map((channel, i) =>
    Math.max(0, main[i]! + Math.round((channel - light[i]!) * .54))) : shadow);
  const jaw = chest && new Uint8Array(80);
  const isFur = (offset: number) => isOpaqueFur(data, roles, offset);
  for (const [start, length, shade] of mask) {
    const color = shade ? underJaw : main;
    for (let cell = start; cell < start + length; cell++) {
      const i = cell * 4;
      if (isFur(i)) {
        data.set(color, i);
        if (neck && isPaleNeckRow(Math.floor(cell / 80))) neck[cell] = paleNeckFace;
        if (jaw) {
          const x = cell % 80;
          jaw[x] = Math.max(jaw[x]!, Math.floor(cell / 80));
        }
      }
      if (face.eyes[i + 3] === 255) face.eyes.set(color, i);
      if (face.mouth[i + 3] === 255) face.mouth.set(color, i);
    }
  }

  if (!jaw || !chest) return;
  // The face template ends higher than the shared body template under the
  // chin. Join the two pale areas only where opaque fur spans the gap.
  for (let x = 0; x < 80; x++) {
    const bottom = jaw[x]!;
    if (bottom < 41) continue;
    const first = (bottom + 1) * 80 + x;
    const last = Math.min(bottom + 5, 49) * 80 + x;
    let cell = first;
    while (cell <= last && isFur(cell * 4) && !chest[cell]) cell += 80;
    if (cell > last || !isFur(cell * 4) || !chest[cell]) continue;
    for (let gap = first; gap < cell; gap += 80) data.set(main, gap * 4);
  }
}

export function repairBritishBluePaleJaw({ data }: ImageData, roles: Uint8ClampedArray) {
  // The three pale-face masks pass above these gaps in the chin transition.
  // The pale fur between the two gaps carries the current coat and base tint.
  const row = 44 * 80;
  const donor = (row + 38) * 4;
  const isFur = (i: number) => roles[i] === 1 && roles[i + 1] === 0 && data[i + 3] === 255;
  if (!isFur(donor)) return;
  const pale = data.subarray(donor, donor + 3);
  for (const x of [35, 36, 37, 39, 40]) {
    const i = (row + x) * 4;
    if (isFur(i)) data.set(pale, i);
  }
}

export function repairAmericanShorthairPaleNeck(
  { data }: ImageData,
  roles: Uint8ClampedArray,
  body: CatConfig['coatBodyCoverage'],
) {
  const copyFur = (row: number, x: number, donorX: number) => {
    const offset = (row * 80 + x) * 4;
    const donor = (row * 80 + donorX) * 4;
    if (isOpaqueFur(data, roles, offset) && isOpaqueFur(data, roles, donor)) {
      data.set(data.subarray(donor, donor + 3), offset);
    }
  };

  // Use adjacent rendered fur so the repair follows the current palette.
  copyFur(44, 38, 37);
  if (body !== 'body-broad' && body !== 'body-mostly') return;

  // Continue the jaw shadow on the left and the chest edge on the right.
  copyFur(42, 24, 26);
  copyFur(42, 25, 26);
  copyFur(43, 24, 25);
  copyFur(43, 26, 25);
  copyFur(44, 48, 47);
  copyFur(44, 49, 47);
}
