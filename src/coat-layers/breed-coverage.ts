import type { CatConfig } from '../cat';
import { coatBaseColors, type CoatBaseColor } from './base-color';
import { coatLayerMasks, diluteCalicoFaceBottom } from './generated';
import { cowFaceChoices, cowFaceMask } from './cow-face';
import { isPaleNeckRow, paleNeckChest, paleNeckFace, whitePaleFace } from './pale-neck';

const chin = { id: 'face-chin', name: '小下巴' };
const noChin = { id: 'face-none', name: '无浅毛' };
const bib = { id: 'body-bib', name: '小胸斑' };
const sharedBib = { id: 'body-shared-bib', name: bib.name };
const broad = { id: 'body-broad', name: '大片浅底' };
const mostly = { id: 'body-mostly', name: '近全浅底' };
const socks = { id: 'body-socks', name: '短袜' };
const bibSocks = { id: 'body-bib-socks', name: '胸斑加短袜' };
const noWhite = { id: 'body-none', name: '无浅毛' };
const tallSocks = { id: 'body-tall-socks', name: '高白袜' };
const noSocks = { id: 'body-no-socks', name: '净底无白袜' };
const creamChest = { id: 'body-point-chest', name: '奶油浅胸' };
const goldenChin = { ...chin, name: '奶油下巴' };
const goldenBib = { ...bib, name: '浅金胸斑' };
const pointChin = { ...chin, name: '浅下巴' };
const ragdollChin = { ...chin, name: '白下巴' };

type RGB = readonly [number, number, number];
type Shades = readonly [light: number, mid: number, shadow: number];
type CoverageChoice = { id: string; name: string; secondary?: boolean };
type SharedBodyMaterial = {
  midtone: number;
  pale?: Shades;
  creamFur?: readonly number[];
  replace?: 'white-patches' | 'white-chest';
};
type BreedCoverage = {
  // This material palette and its source cells are independent of the flower color.
  pale: Shades;
  stockPale: readonly number[];
  nativeFace: boolean;
  nativeBody: boolean;
  face?: readonly CoverageChoice[];
  body: readonly CoverageChoice[];
  bodyOnlyPresets?: boolean;
  sharedBodyMaterial?: SharedBodyMaterial;
  whole?: readonly { id: string; name: string; faceCoverage: string; bodyCoverage: string }[];
  kind?: 'gold' | 'ragdoll' | 'point';
};

const white: Shades = [0xfdfdfd, 0xf2f1f6, 0xd5d3df];
const stockGloves = [0xfdfdfd, 0xd5d3df, 0xd2d2d8, 0xd3d0dc];
const full = (id: string, name: string, faceCoverage = 'native', bodyCoverage = 'native') =>
  ({ id, name, faceCoverage, bodyCoverage });
const solid = full('all-none', '无底色', 'face-none', 'body-none');
const oldBib = { ...bib, name: '旧版小胸斑', secondary: true };
const withBib = full('all-bib', oldBib.name, 'native', bib.id);
const withSocks = full('all-socks', '短袜', 'native', socks.id);
const sharedBody = [sharedBib, broad, mostly];
const sharedBodyPresets = [
  full('all-bib', sharedBib.name, 'native', sharedBib.id),
  full('all-broad', broad.name, 'native', broad.id),
  full('all-mostly', mostly.name, 'native', mostly.id),
];
const stockWhite = { pale: white, stockPale: stockGloves, nativeFace: true, nativeBody: true,
  face: [noChin, chin], body: [...sharedBody, noWhite, socks, bibSocks, oldBib] } satisfies BreedCoverage;
const whiteStockFace = [...cowFaceChoices, ...stockWhite.face];
const plainCoat = { pale: white, stockPale: [], nativeFace: false, nativeBody: false,
  face: [chin], body: [bib, socks, bibSocks], whole: [withBib, withSocks] } satisfies BreedCoverage;

export const breedCoverage: Readonly<Partial<Record<CatConfig['palette'], BreedCoverage>>> = {
  CC01: { ...stockWhite, face: whiteStockFace, pale: [0xfdfdfd, 0xf1eef5, 0xd3d0dc],
    sharedBodyMaterial: { midtone: 0xf2ad6c, replace: 'white-patches' } },
  CC02: { ...plainCoat, face: [...cowFaceChoices, chin], bodyOnlyPresets: true,
    body: [...sharedBody, socks, bibSocks, oldBib],
    whole: [...sharedBodyPresets, withSocks] },
  CC04: { pale: [0xfdf3e1, 0xf8e9d2, 0xedd7bb], stockPale: [0xfcfcfc, 0xfdf3e1, 0xf8e9d2, 0xedd7bb, 0xe8ccad],
    nativeFace: false, nativeBody: true, face: [pointChin], body: [...sharedBody, creamChest], kind: 'point',
    sharedBodyMaterial: { midtone: 0xfdf3e1, pale: [0xfffcf5, 0xfff4e0, 0xf4e2c5], replace: 'white-chest' } },
  CC05: { ...stockWhite, face: whiteStockFace, stockPale: [...stockGloves, 0x8e8482], whole: [solid, withBib],
    sharedBodyMaterial: { midtone: 0x95999f, replace: 'white-patches' } },
  CC06: { ...stockWhite, face: whiteStockFace, stockPale: [...stockGloves, 0xd4d5d6], whole: [solid, withBib],
    sharedBodyMaterial: { midtone: 0xc4c5c8, replace: 'white-patches' } },
  CC07: { ...plainCoat, pale: [0xfff6e9, 0xf5e8d7, 0xdfcabb], body: [...sharedBody, socks, bibSocks, oldBib],
    sharedBodyMaterial: { midtone: 0x907967 } },
  CC08: { pale: white, stockPale: [...stockGloves, 0xdadae2, 0xcabfbe],
    nativeFace: true, nativeBody: true, face: [ragdollChin], body: [...sharedBody, noSocks, tallSocks], kind: 'ragdoll',
    sharedBodyMaterial: { midtone: 0xfae8cb, pale: [0xfffbf2, 0xfaf0df, 0xeaddc5],
      creamFur: [0xfae8cb, 0xf6ddba, 0xf2d4ae, 0xefcea5], replace: 'white-chest' },
    whole: [full('all-chin-socks', '白下巴高袜', chin.id, tallSocks.id),
      full('all-cream-paws', '净底无白袜', 'native', noSocks.id)] },
  CC09: { pale: [0xfcfaf8, whitePaleFace, 0xf2efed], stockPale: [], nativeFace: false, nativeBody: false,
    face: cowFaceChoices, bodyOnlyPresets: true, body: sharedBody, whole: sharedBodyPresets },
  CC11: { pale: [0xffeecd, 0xf9e1b5, 0xf2cc98], stockPale: [0xf9e2b7, 0xf9e1b5, 0xf2cc98, 0xe9b97c],
    nativeFace: true, nativeBody: true, face: [goldenChin], body: [...sharedBody, { ...goldenBib, secondary: true }], kind: 'gold',
    sharedBodyMaterial: { midtone: 0xf9e1b5, pale: [0xffedc9, 0xfae0b5, 0xf7d6a5] },
    whole: [full('all-cream-bib', '奶油下巴浅胸', chin.id, bib.id)] },
};

const material = (data: ArrayLike<number>, i: number) => data[i]! << 16 | data[i + 1]! << 8 | data[i + 2]!;
const rgb = (color: number): RGB => [color >>> 16, color >>> 8 & 255, color & 255];
const lightness = (color: number) => (2 * (color >>> 16) + 5 * (color >>> 8 & 255) + (color & 255)) / 8;

function onFace(x: number, y: number) {
  return y <= diluteCalicoFaceBottom[x]!;
}

// Resolve the authored orange bib/sock layers against their own material;
// only their geometry and shade indices get used by other breeds.
export function coverageShapes(stock: Uint8ClampedArray) {
  const shades = new Map([[0xfdfdfd, 1], [0xd3d0dc, 3]]);
  const authored = (choice: string) => {
    const mask = Uint8Array.from({ length: 80 * 80 }, (_, cell) => shades.get(material(stock, cell * 4)) ?? 0);
    for (const [start, length, donor] of coatLayerMasks.orange![choice]!) {
      mask.fill(mask[donor]!, start, start + length);
    }
    return mask;
  };
  const bib = authored('small-bib');
  const tall = authored('high-socks');
  const chin = new Uint8Array(80 * 80);
  const chinTones = new Map([[1398, 1], [2380, 1], [3097, 3], [4140, 2]]);
  for (const [start, length, donor] of coatLayerMasks.CC12!['face-chin-stock-edge']!) {
    if (start < 37 * 80) continue;
    chin.fill(chinTones.get(donor) ?? 0, start, start + length);
  }
  return { bib, tall, chin };
}

function paleTones(shades: Shades, color?: CoatBaseColor) {
  if (!color) return shades.map(rgb);
  const selected = rgb(Number.parseInt(coatBaseColors[color].hex.slice(1), 16));
  const light = rgb(shades[0]);
  return shades.map(shade => rgb(shade).map((value, channel) =>
    Math.min(255, Math.max(0, selected[channel]! + Math.round((value - light[channel]!) * .54)))));
}

function isShortSockArea(cell: number) {
  const x = cell % 80;
  // Keep the center chest and the narrow seam between the front paws out of
  // the four-paw mask. Start at 61 to replace the earlier raised cuffs too.
  return cell >= 61 * 80 && (x < 36 || x > 39);
}

export function shortSockShape(ragdoll: Uint8ClampedArray, roles: Uint8ClampedArray) {
  const shades = new Map([[0xfdfdfd, 1], [0xdadae2, 2], [0xd5d3df, 3]]);
  return Uint8Array.from({ length: 80 * 80 }, (_, cell) => {
    const i = cell * 4;
    if (!isShortSockArea(cell) || ragdoll[i + 3] !== 255 || roles[i] !== 1 || roles[i + 1] !== 0) return 0;
    return shades.get(material(ragdoll, i)) ?? 0;
  });
}

const calicoSockTones: Readonly<Partial<Record<CatConfig['palette'], Shades>>> = {
  CC03: white, CC10: [0xfbf5ea, 0xf1ebe0, 0xe7e1d6], CC12: [0xfffaf3, 0xf7f3ee, 0xedebe9],
};

export function paintShortSocks(
  { data }: ImageData, roles: Uint8ClampedArray, bare: Uint8ClampedArray, shape: Uint8Array, config: CatConfig,
) {
  const tones = paleTones(breedCoverage[config.palette]?.pale ?? calicoSockTones[config.palette] ?? white, config.coatBaseColor);
  for (let cell = 61 * 80; cell < shape.length; cell++) {
    const i = cell * 4;
    if (!isShortSockArea(cell) || roles[i] !== 1 || roles[i + 1] !== 0
      || data[i + 3] !== 255 || bare[i + 3] !== 255) continue;
    const shade = shape[cell];
    // Existing component recipes supply the coat and leg shadow outside the
    // shared shape, including where an older preset had drawn a higher cuff.
    data.set(shade ? tones[shade - 1]! : bare.subarray(i, i + 3), i);
  }
}

export function applyBreedCoverage(
  pixels: ImageData, roles: Uint8ClampedArray, stock: Uint8ClampedArray, pigments: Uint8ClampedArray,
  shapes: ReturnType<typeof coverageShapes>, config: CatConfig, sharedBody?: Uint8Array, neck?: Uint8Array,
) {
  const recipe = breedCoverage[config.palette];
  if (!recipe) return;
  const { coatBaseColor, coatFaceCoverage: face, coatBodyCoverage: body } = config;
  const { data } = pixels;
  const hasCowFace = neck && cowFaceMask(config);
  const whiteNativeFace = config.palette === 'CC09' && config.coat === 'native' && !face;
  // Match the existing white face material when selecting a chest preset.
  let paleMaterial = recipe.pale;
  if (neck && config.palette === 'CC09' && !coatBaseColor) {
    if (hasCowFace) paleMaterial = [whitePaleFace, 0xf5f3f0, 0xf0eeeb];
    else if (whiteNativeFace) paleMaterial = [0xf2f0ee, 0xeeecea, 0xe9e7e5];
  }
  const pale = paleTones(paleMaterial, coatBaseColor);
  const lighter = rgb(recipe.pale[0]);
  // Use the newly selected flower color as the backing when removing socks or
  // chest fur. The sample cells are on this breed's untreated torso and paw.
  const shadeAt = (x: number, y: number) => pigments.subarray((y * 80 + x) * 4, (y * 80 + x) * 4 + 3);
  const main = shadeAt(48, 48);
  const side = shadeAt(54, 56);
  const jaw = shadeAt(34, 40);
  const nearPaw = recipe.kind === 'ragdoll' ? shadeAt(44, 59) : main;
  const replacedByOrangeLayer = config.palette === 'CC01' && (config.coatCoverage === 'small-bib' || config.coatCoverage === 'high-socks');
  const inheritedOrange = config.coatCoverage === 'small-bib' ? shapes.bib : shapes.tall;
  const oldTint = config.palette === 'CC01' || recipe.kind === 'point';
  const shared = sharedBody && recipe.sharedBodyMaterial;
  const sharedPale = shared && paleTones(shared.pale ?? recipe.pale, coatBaseColor);
  const pointRuns = shared && recipe.kind === 'point' && config.coatCoverage
    ? coatLayerMasks.siamese![config.coatCoverage] : undefined;
  const pointOverlay = pointRuns && new Uint8Array(80 * 80);
  if (pointRuns && pointOverlay) {
    for (const [start, length] of pointRuns) pointOverlay.fill(1, start, start + length);
  }
  for (let cell = 0; cell < 80 * 80; cell++) {
    const i = cell * 4;
    if (roles[i] !== 1 || roles[i + 1] !== 0 || data[i + 3] !== 255) continue;
    const x = cell % 80;
    const y = Math.floor(cell / 80);
    const head = onFace(x, y);
    const choice = head ? face : body;
    const paw = y >= 63 && (x < 36 || x > 39);
    const chinArea = y >= 37 && x >= 29 && x <= 46;
    const chest = !head && y <= 56 && x >= 24 && x <= 52;
    const stockColor = material(stock, i);
    const stockIsPale = recipe.stockPale.includes(stockColor)
      && (recipe.kind !== 'gold' || (head ? chinArea : chest));
    const isPale = replacedByOrangeLayer && !head ? inheritedOrange[cell] !== 0 : stockIsPale;
    const neckRow = neck && isPaleNeckRow(y) ? neck : undefined;
    if (neckRow && head && !hasCowFace && y <= 43 && !face && (isPale || whiteNativeFace)) {
      neckRow[cell] = paleNeckFace;
    }
    if (!head && shared && sharedPale && sharedBody) {
      if (pointOverlay?.[cell]) continue;
      // Point colors and cream body fur are different materials even when the
      // selected flower color makes them look similar.
      const canLighten = recipe.kind === 'point' ? stockIsPale
        : shared.creamFur ? isPale || shared.creamFur.includes(stockColor) : true;
      const shade = sharedBody[cell]!;
      if (shade && canLighten) {
        if (neckRow) neckRow[cell] = paleNeckChest;
        const shadow = Math.max(0, lightness(shared.midtone) - lightness(stockColor));
        const depth = Math.round(shadow * (recipe.kind === 'gold' ? .55 : .34));
        data.set(sharedPale[shade - 1]!.map(channel => Math.max(0, channel - depth)), i);
      } else if (shared.replace === 'white-patches' && isPale
        && (replacedByOrangeLayer || stockGloves.includes(stockColor))) {
        // Replace displaced white chest and gloves with the current coat.
        // Fur shadows use the local side swatch rather than leaving a white rim.
        const light = stockColor === 0xfdfdfd || replacedByOrangeLayer && inheritedOrange[cell] === 1;
        data.set(light ? main : side, i);
      } else if (shared.replace === 'white-chest'
        && (recipe.kind === 'point' ? stockColor === 0xfcfcfc : isPale && y < 61)) {
        data.set(main, i);
      } else if (recipe.kind === 'point' && coatBaseColor && stockIsPale) {
        // Native cream outside the selected distribution keeps its own tone.
        data.set(pigments.subarray(i, i + 3), i);
      }
      continue;
    }
    let shade = head ? 0 : sharedBody?.[cell] ?? 0;
    let erase = false;
    switch (choice) {
      case 'face-none': erase = true; break;
      case 'face-chin':
        shade = chinArea ? shapes.chin[cell]! : 0;
        erase = recipe.kind === undefined;
        break;
      case 'body-none': erase = true; break;
      case 'body-bib': shade = chest ? shapes.bib[cell]! : 0; erase = recipe.kind !== 'gold'; break;
      case 'body-socks': shade = paw ? shapes.tall[cell]! : 0; erase = true; break;
      case 'body-bib-socks':
        shade = chest ? shapes.bib[cell]! : paw ? shapes.tall[cell]! : 0;
        erase = true;
        break;
      case 'body-tall-socks':
        if (x < 36 || x > 39) shade = y >= 59 ? shapes.tall[cell]! : 0;
        break;
      case 'body-no-socks': erase = paw; break;
      case 'body-point-chest': shade = chest ? shapes.bib[cell]! : 0; break;
    }
    if (shade) {
      if (neckRow) neckRow[cell] = head ? paleNeckFace : paleNeckChest;
      if (recipe.kind === 'gold') {
        // Brighten the existing chest/chin rather than flattening its gradient.
        const target = pale[shade - 1]!;
        const source = rgb(stockColor);
        data.set(target.map((channel, index) =>
          Math.max(0, channel - Math.max(0, lighter[index]! - source[index]! - 15) * .28)), i);
      } else {
        data.set(pale[shade - 1]!, i);
      }
    } else if (erase && isPale) {
      const dark = stockColor !== recipe.stockPale[0] && stockColor !== 0xfdfdfd;
      data.set(head ? jaw : dark ? side : paw ? nearPaw : main, i);
    } else if (coatBaseColor && !oldTint && isPale) {
      const unmixed = rgb(stockColor);
      const selected = pale[0]!;
      data.set(selected.map((channel, index) =>
        Math.max(0, Math.min(255, channel + (unmixed[index]! - lighter[index]!) * .54))), i);
    }
  }
}
