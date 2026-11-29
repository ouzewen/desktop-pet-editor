export const coatBaseColors = {
  cream: { name: '奶油白', hex: '#FFF4E1' },
  oat: { name: '燕麦米', hex: '#F7EBDC' },
  mistBlue: { name: '浅蓝', hex: '#EAF5FD' },
  paleSage: { name: '柔绿', hex: '#EDF7EC' },
  dustyPink: { name: '贝壳粉', hex: '#FCEDF0' },
  mistLilac: { name: '浅紫', hex: '#F4EFFC' },
} as const;
export type CoatBaseColor = keyof typeof coatBaseColors;

export const nativeBaseSwatches: Readonly<Record<string, string>> = {
  CC01: '#FDFDFD',
  CC02: '#FDFDFD',
  CC05: '#FDFDFD',
  CC06: '#FDFDFD',
  CC07: '#FFF6E9',
  CC08: '#FDFDFD',
  CC09: '#FCFAF8',
  CC11: '#F9E1B5',
  CC03: '#FDFDFD',
  CC10: '#FBF5EA',
  CC12: '#FFFAF3',
  CC04: '#FDF3E1',
};

// These shades belong to the light material in the original recipe or its
// authored stock retouch. Fur roles exclude features, even at the same RGB.
const baseFurTones: Readonly<Record<string, Readonly<Record<number, number>>>> = {
  orange: { 0xfdfdfd: 0, 0xd3d0dc: -19 },
  CC12: { 0xfffaf3: 0, 0xf7f3ee: -4, 0xedebe9: -10 },
  siamese: { 0xfcfcfc: 4, 0xfdf3e1: 0, 0xf8e9d2: -5, 0xedd7bb: -12, 0xe8ccad: -18 },
};

type RGB = readonly [number, number, number];
export type BaseFurTint = { stock: Uint8ClampedArray; shades: ReadonlyMap<number, RGB> };

export function baseFurTint(id: string, color: CoatBaseColor, stock: Uint8ClampedArray): BaseFurTint | undefined {
  const tones = baseFurTones[id];
  if (!tones) return;
  const hex = Number.parseInt(coatBaseColors[color].hex.slice(1), 16);
  const channel = (value: number, offset: number) => Math.min(255, Math.max(0, value + offset));
  return {
    stock,
    shades: new Map(Object.entries(tones).map(([source, offset]) => [Number(source), [
      channel(hex >>> 16, offset), channel(hex >>> 8 & 255, offset), channel(hex & 255, offset),
    ]])),
  };
}

export function tintAt({ stock, shades }: BaseFurTint, offset: number) {
  return shades.get(stock[offset]! << 16 | stock[offset + 1]! << 8 | stock[offset + 2]!);
}
