import { coatPart } from '../cat-coat-recipe';
import { bodyPatternPath, headPatternPath, tailPath, CAT_SIZE } from '../pet-assets';
import { diluteCalicoFaceBottom } from './generated';
import type { CatConfig } from '../cat';
import { markingBacking, tailMarkFur, type MarkingBackingRun } from './marking-backing.generated';

export const markingChoices = {
  foreheadMark: [
    { id: 'diamond', name: '小菱纹', asset: headPatternPath + 'forehead_P05', channel: 0 },
    { id: 'brows', name: '双眉斑', asset: headPatternPath + 'forehead_P02', channel: 1, pale: true },
  ],
  cheekMark: [
    { id: 'stripes', name: '细颊纹', asset: headPatternPath + 'face_patterns', channel: 0 },
    { id: 'spots', name: '点状颊纹', asset: headPatternPath + 'face_patterns', channel: 2 },
  ],
  bodyMark: [
    { id: 'stripes', name: '细身纹', asset: bodyPatternPath + 'body', channel: 0 },
    { id: 'spots', name: '点状身纹', asset: bodyPatternPath + 'body', channel: 2 },
  ],
  tailMark: [
    { id: 'narrow', name: '细尾环', asset: tailPath + 'idle_CT05_patterns', channel: 0 },
    { id: 'wide', name: '宽尾环', asset: tailPath + 'idle_CT05_patterns', channel: 1 },
  ],
} as const;

export type MarkingField = keyof typeof markingChoices;
export const markingFields = Object.keys(markingChoices) as MarkingField[];

export function availableMarkingFields({ palette }: Pick<CatConfig, 'palette'>): readonly MarkingField[] {
  return palette === 'CC04' || palette === 'CC08' ? ['bodyMark', 'tailMark'] : markingFields;
}

export function readMarkingChoices(data: Record<string, unknown>): Partial<Record<MarkingField, string>> {
  const marks: Partial<Record<MarkingField, string>> = {};
  for (const field of markingFields) {
    const value = data[field];
    if (typeof value === 'string' && markingChoices[field].some(choice => choice.id === value)) marks[field] = value;
  }
  return marks;
}

export function supportsMarkingField(config: CatConfig, field: MarkingField) {
  // Other tail shapes are replacement cels, with different UV positions.
  return availableMarkingFields(config).includes(field) && (field !== 'tailMark' || config.tail === 'CT05');
}

function containsMark(field: MarkingField, x: number, y: number) {
  const onHead = y <= diluteCalicoFaceBottom[x]!;
  switch (field) {
    case 'foreheadMark': return onHead && y < 26;
    case 'cheekMark': return onHead && y >= 26 && (x < 31 || x > 44);
    case 'bodyMark': return !onHead;
    case 'tailMark': return true;
  }
}

const sameColor = (a: Uint8ClampedArray, b: Uint8ClampedArray, i: number) =>
  a[i] === b[i] && a[i + 1] === b[i + 1] && a[i + 2] === b[i + 2];

export function markableTail(id: string) {
  const cells = new Uint8Array(80 * 80);
  for (const [start, length] of tailMarkFur[id] ?? []) cells.fill(1, start, start + length);
  return cells;
}

type MarkInk = { cell: number; color: Uint8ClampedArray; ground: Uint8ClampedArray };
type ReplacementInk = Partial<Record<MarkingField, MarkInk[]>>;
const contrast = (a: Uint8ClampedArray, b: Uint8ClampedArray) =>
  Math.max(...a.map((channel, i) => Math.abs(channel - b[i]!)));

export function restoreMarkingBacking(
  { data }: ImageData, roles: Uint8ClampedArray, undrawn: Uint8ClampedArray, paleProbe: Uint8ClampedArray,
  id: string, fields: readonly MarkingField[], tailFur?: Uint8Array,
) {
  const inks: ReplacementInk = {};
  const backing = markingBacking[id];
  for (const field of fields) {
    const samples: MarkInk[] = [];
    inks[field] = samples;
    const owner = field === 'tailMark' ? coatPart.tail : 0;
    const restore = (runs: readonly MarkingBackingRun[], sampleInk: boolean) => {
      for (const [start, length, donor] of runs) {
        const from = donor * 4;
        if (undrawn[from + 3] !== 255 || roles[from] !== 1 || roles[from + 1] !== owner) continue;
        const color = undrawn.subarray(from, from + 3);
        for (let cell = start; cell < start + length; cell++) {
          if (field === 'tailMark' && !tailFur?.[cell]) continue;
          const i = cell * 4;
          if (roles[i] !== 1 || roles[i + 1] !== owner || data[i + 3] !== 255) continue;
          if (sampleInk) {
            const original = undrawn.subarray(i, i + 3);
            if (contrast(original, color) >= 8) samples.push({ cell, color: original, ground: color });
          }
          // Preserve material already changed by the selected pale distribution.
          if (sameColor(data, undrawn, i) && sameColor(data, paleProbe, i)) data.set(color, i);
        }
      }
    };
    const main = backing?.[field];
    if (main) restore(main, true);
    if (field === 'cheekMark' && backing?.cheekEdge) {
      // These lower tips are baked into the chin and head fur. Restore them
      // without borrowing their near-outline shades for dots or stripes.
      restore(backing.cheekEdge, false);
    }
  }
  return inks;
}

function localMarkInk(samples: readonly MarkInk[], base: Uint8ClampedArray, i: number, x: number, y: number) {
  const localFur = base.subarray(i, i + 3);
  let best: Uint8ClampedArray | undefined;
  let score = Infinity;
  for (const { cell, color, ground } of samples) {
    // Use the nearest source marking on comparable fur. Warm and cold
    // materials are less interchangeable than adjacent shades in one patch.
    const d = (cell % 80 - x) ** 2 + (Math.floor(cell / 80) - y) ** 2
      + contrast(ground, localFur) ** 2 * .35;
    if (d < score) { score = d; best = color; }
  }
  return best;
}

function fallbackMarkInk(data: Uint8ClampedArray, surface: Uint8ClampedArray, roles: Uint8ClampedArray,
  paleProbe: Uint8ClampedArray, i: number, width: number, field: MarkingField,
) {
  const cell = i / 4, x = cell % width, y = Math.floor(cell / width);
  const fur = data.subarray(i, i + 3);
  const dark = Math.max(...fur) < 65;
  let choice: Uint8ClampedArray | undefined;
  let best = Infinity;
  for (let yy = Math.max(0, y - 4); yy <= Math.min(width - 1, y + 4); yy++) {
    for (let xx = Math.max(0, x - 4); xx <= Math.min(width - 1, x + 4); xx++) {
      const j = (yy * width + xx) * 4;
      if (roles[j] !== 1 || roles[j + 1] !== roles[i + 1] || surface[j + 3] !== 255
        || !containsMark(field, xx, yy) || !sameColor(surface, paleProbe, j)) continue;
      const candidate = surface.subarray(j, j + 3);
      const r = candidate[0]! - fur[0]!, g = candidate[1]! - fur[1]!, b = candidate[2]! - fur[2]!;
      const delta = (r + 2 * g + b) / 4 * (dark ? 1 : -1);
      if (delta < 8 || delta > 42 || Math.max(r, g, b) - Math.min(r, g, b) > 16) continue;
      const score = (xx - x) ** 2 + (yy - y) ** 2 + (delta - 21) ** 2 / 16;
      if (score < best) { best = score; choice = candidate; }
    }
  }
  return choice ?? fur.map(channel => Math.max(0, Math.min(255, channel + (dark ? 21 : -23))));
}

export function paintMarkingLayers(
  { data, width }: ImageData, roles: Uint8ClampedArray, paleProbe: Uint8ClampedArray,
  config: CatConfig, fields: readonly MarkingField[], readMask: (asset: string) => Uint8ClampedArray,
  markupBase = data, tailFur?: Uint8Array, inks?: ReplacementInk,
) {
  const grid = CAT_SIZE / width;
  for (const field of fields) {
    const choice = markingChoices[field].find(option => option.id === config[field]);
    if (!choice) continue;
    const mask = readMask(choice.asset);
    const owner = field === 'tailMark' ? coatPart.tail : 0;
    for (let i = 0; i < data.length; i += 4) {
      if (field === 'tailMark' && tailFur && !tailFur[i / 4]) continue;
      if (roles[i] !== 1 || roles[i + 1] !== owner || data[i + 3] !== 255) continue;
      // Any cell changed by the alternate pale-fur color belongs to the
      // underlying distribution. Leave that material and all feature ink intact.
      if (!sameColor(markupBase, paleProbe, i)) continue;
      const x = i / 4 % width;
      const y = Math.floor(i / 4 / width);
      if (!containsMark(field, x, y)) continue;
      const sample = ((y * grid + grid / 2) * CAT_SIZE + x * grid + grid / 2) * 4;
      if (!mask[sample + 3]) continue;
      const strength = mask[sample + choice.channel]! / 255;
      if (!strength) continue;
      const samples = inks?.[field];
      if (samples) {
        const ink = localMarkInk(samples, data, i, x, y)
          ?? fallbackMarkInk(data, markupBase, roles, paleProbe, i, width, field);
        for (let c = 0; c < 3; c++) data[i + c] = data[i + c]! + (ink[c]! - data[i + c]!) * strength;
        continue;
      }
      const nearBlack = Math.max(data[i]!, data[i + 1]!, data[i + 2]!) < 65;
      const lighten = nearBlack || ('pale' in choice && choice.pale);
      for (let c = 0; c < 3; c++) {
        const local = data[i + c]!;
        const contrast = lighten ? Math.min(39, (255 - local) * .30) : local * -.28;
        data[i + c] = local + contrast * strength;
      }
    }
  }
}
