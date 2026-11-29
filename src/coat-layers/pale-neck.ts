// The rendered material, independent of RGB, distinguishes pale fur from
// highlights in the main coat. Each coverage painter records its own side.
export const paleNeckFace = 1;
export const paleNeckChest = 2;
export const whitePaleFace = 0xf8f6f3;
export const isPaleNeckRow = (y: number) => y >= 37 && y <= 53;

export function joinsPaleNeck(body: string | undefined) {
  return body === 'body-bib' || body === 'body-shared-bib' || body === 'body-broad' || body === 'body-mostly';
}

export function joinPaleNeck({ data }: ImageData, roles: Uint8ClampedArray, material: Uint8Array) {
  const width = 80;
  const hasWideJaw = [40, 41, 42, 43].some(y => {
    let run = 0;
    for (let x = 24; x <= 52; x++) {
      run = material[y * width + x] === paleNeckFace ? run + 1 : 0;
      if (run >= 16) return true;
    }
    return false;
  });
  if (!hasWideJaw) return;

  const furAt = (cell: number) => {
    const i = cell * 4;
    return roles[i] === 1 && roles[i + 1] === 0 && data[i + 3] === 255;
  };
  // Sample the finished chest, which already includes any selected base color.
  let center = 48 * width + 37;
  while (center <= 53 * width + 37 && material[center] !== paleNeckChest) center += width;
  if (center > 53 * width + 37) return;
  const color = data.slice(center * 4, center * 4 + 3);

  for (let x = 24; x <= 52; x++) {
    let jaw = 47 * width + x;
    while (jaw >= 37 * width + x && material[jaw] !== paleNeckFace) jaw -= width;
    if (jaw < 37 * width + x || !furAt(jaw)) continue;
    const limit = Math.min(jaw + 6 * width, 50 * width + x);
    let chest = jaw + width;
    while (chest <= limit && furAt(chest) && material[chest] !== paleNeckChest) chest += width;
    if (chest > limit || material[chest] !== paleNeckChest || !furAt(chest)) continue;
    for (let cell = jaw + width; cell < chest; cell += width) data.set(color, cell * 4);
  }
}
