import * as legacyRenderer from './cat-legacy-render';
import * as firstPixel80Renderer from './cat-pixel80-v1-render';
import { canChooseCatFaceBase, catKeepsBreedPigment, catRenderConfig, currentFurPatternColors, hasShortCalicoChest, legacyCatPresets, readPetConfig, usesOrangeCatArt, usesWhiteCatCoat,
  type CatConfig, type FurPatternColors, type PetConfig } from './cat';
import { catTypingFrameCountFor, currentTypingAnimation, frenzySteamLoopStart, isFrontTyping, usesFallingTyping, type TypingAnimation } from './cat-typing';
import { captureCatInk, capturePhotoFurInk, readCatInk, type CatInkChange, type CatInkDocument } from './cat-ink';
import { atlasNoseTips, CAT_SIZE, faceTiles, frontTypingEffects, legacyMouthIds, retiredTailStyles, sharedMouthStyles, sharedTailStyles } from './pet-assets';
import { alignTypingLayer, catGlintAperture, catHeadPlacement, catInkGeometry, catMarkingLayout, catOpenEyeCoverage, catTypingLaptop, catArtVersions, currentTypingInkVersion, hasB3FaceEdges, drawCatHead, frameCount, hasLegacyNoseOutline, horizontalGazeRange, makeLayer, pointerGazeLimit, render, tailArtPaths, visiblePhotoFur, type CatArtVersion, type Gaze, type LaptopVersion, type MarkingLayout, type OutlineVersion, type TailArtVersion, type TypingInkVersion, type TypingLayout, type TypingMode, type TypingMouthVersion } from './render';

import { markingFields, type MarkingField } from './coat-layers/markings';

const size = CAT_SIZE;
const coarseSide = 80;
const straight: Gaze = { x: 0, y: 0 };

export type CatEditSource = {
  config: CatConfig;
  artVersion?: CatArtVersion;
  replacementMarkings?: readonly MarkingField[];
  action: 'sit' | 'typing';
  frame: number;
  typingMode: TypingMode;
  typingAnimation: TypingAnimation;
  frenzyHeatFrame?: number;
  typingInkVersion?: TypingInkVersion;
  typingMouthVersion?: TypingMouthVersion;
  tailArtVersion?: TailArtVersion;
  laptopVersion: LaptopVersion;
  outlineVersion: OutlineVersion;
  typingLayout: TypingLayout;
  earLayout: 'shared' | 'legacy';
  markingLayout: MarkingLayout;
  furPatternColors?: FurPatternColors;
  legacyNoseOutline: boolean;
  gaze: Gaze;
};

export type CatPixelEdits = { paint: HTMLCanvasElement; mask: HTMLCanvasElement };
export type CatInkSource = CatEditSource & { pixelEdits: CatInkDocument };
type CatHeadEdits = { full?: CatPixelEdits; idleHead?: CatPixelEdits; typingHead?: CatPixelEdits };

export type CatCustomization = {
  source: CatEditSource;
  ink?: CatInkDocument;
  scratch: ReturnType<typeof makeLayer>;
  laptop?: CatPixelEdits;
  idleTorso?: CatPixelEdits;
  typingTorso?: CatPixelEdits;
  fixedGlints: readonly [boolean, boolean];
  paint: CatHeadEdits;
  following?: CatHeadEdits;
  bareLegacy?: CatCustomization;
};

function catBodyConfig(config: CatConfig): CatConfig {
  if (config.accessory === 'A00' && config.eyeAccessory === 'A00' && !config.clothing
    && !config.accessorySide && !config.eyeAccessorySide && config.headphoneColor === 'natural') return config;
  const body: CatConfig = { ...config, accessory: 'A00', eyeAccessory: 'A00', headphoneColor: 'natural' };
  delete body.accessorySide;
  delete body.eyeAccessorySide;
  delete body.clothing;
  return body;
}

export function catBodyEditFrame(source: CatEditSource, custom?: CatCustomization) {
  const body: CatEditSource = {
    ...source, config: catBodyConfig(source.config), action: 'sit', frame: 0, gaze: straight, frenzyHeatFrame: undefined,
  };
  const overlay = custom?.bareLegacy ?? custom;
  const canvas = document.createElement('canvas');
  render(canvas, body.config, body.action, body.frame, body.gaze, { ...body, custom: overlay });
  return { canvas, source: body, custom: overlay };
}

export function readCatEditSource(value: unknown): CatEditSource | undefined {
  if (!value || typeof value !== 'object') return;
  const record = value as Partial<CatEditSource>;
  try {
    const config = readPetConfig(record.config, {
      preserveLegacyNose: true, preserveLegacyMouth: true, preserveLegacyTail: true, preserveLinkedMarkings: true,
    });
    const { action, frame, typingMode, frenzyHeatFrame, gaze } = record;
    const typingAnimation = record.typingAnimation ?? (action === 'typing' ? 'legacy' : 'shared');
    const typingInkVersion = record.typingInkVersion ?? 'original';
    const typingMouthVersion = record.typingMouthVersion ?? 'legacy';
    const tailArtVersion = record.tailArtVersion ?? 'initial';
    const referenceAnimation = typingAnimation === 'reference' || typingAnimation === 'reference-v2' || isFrontTyping(typingAnimation);
    const typingLayout = record.typingLayout ?? (action === 'typing' && !referenceAnimation ? 'legacy' : 'aligned');
    // Even the first reference-animation saves used the original laptop.
    const laptopVersion = record.laptopVersion ?? (isFrontTyping(typingAnimation) ? 'clean' : 'original');
    // Older saved images have the fixed source ink, even when their fur was recolored.
    const outlineVersion = record.outlineVersion ?? 'original';
    const earLayout = record.earLayout ?? 'legacy';
    const markingLayout = record.markingLayout ?? 'legacy';
    const furPatternColors = record.furPatternColors ?? 'original';
    if (config.frame !== 'CAT' || (action !== 'sit' && action !== 'typing')
      || frame === undefined || !Number.isInteger(frame) || frame < 0
      || frame >= (action === 'typing' ? catTypingFrameCountFor(typingAnimation) : frameCount(config, action))
      || (typingMode !== 'gentle' && typingMode !== 'fast' && typingMode !== 'frenzy') || !gaze
      || (frenzyHeatFrame !== undefined && (action !== 'typing' || typingMode !== 'frenzy' || !usesFallingTyping(typingAnimation)
        || !Number.isInteger(frenzyHeatFrame) || frenzyHeatFrame < 0 || frenzyHeatFrame > frenzySteamLoopStart))
      || (typingLayout !== 'aligned' && typingLayout !== 'legacy')
      || (laptopVersion !== 'clean' && laptopVersion !== 'original')
      || (typingInkVersion !== currentTypingInkVersion && typingInkVersion !== 'clean' && typingInkVersion !== 'original')
      || (typingMouthVersion !== 'shared' && typingMouthVersion !== 'legacy')
      || !Object.hasOwn(tailArtPaths, tailArtVersion)
      || (outlineVersion !== 'adaptive' && outlineVersion !== 'original')
      || (laptopVersion === 'clean' && typingLayout === 'legacy')
      || (!referenceAnimation && typingAnimation !== 'shared' && typingAnimation !== 'legacy')
      || (typingMode === 'frenzy' && !referenceAnimation)
      || (action === 'typing' && referenceAnimation && typingLayout !== 'aligned')
      || (earLayout !== 'shared' && earLayout !== 'legacy')
      || (markingLayout !== 'clean-forehead' && markingLayout !== 'shared' && markingLayout !== 'legacy')
      || (furPatternColors !== currentFurPatternColors && furPatternColors !== 'clean-honey-gold'
        && furPatternColors !== 'honey-gold' && furPatternColors !== 'independent-fur'
        && furPatternColors !== 'connected-chest' && furPatternColors !== 'clean-face'
        && furPatternColors !== 'breed-pigment' && furPatternColors !== 'calico-chest'
        && furPatternColors !== 'matched' && furPatternColors !== 'original')
      || !Number.isInteger(gaze.x) || !Number.isInteger(gaze.y)) return;
    if (gaze.space === 'pointer') {
      if (Math.abs(gaze.x) > pointerGazeLimit || Math.abs(gaze.y) > pointerGazeLimit) return;
    } else if (gaze.space !== undefined || gaze.x < horizontalGazeRange.min || gaze.x > horizontalGazeRange.max
      || Math.abs(gaze.y) > 2) return;
    // Saves from before the nose cleanup have no flag and used the outlined art.
    const legacyNoseOutline = hasLegacyNoseOutline(config) && record.legacyNoseOutline !== false;
    const artVersion = catArtVersions.find(version => version === record.artVersion);
    const replacementMarkings = Array.isArray(record.replacementMarkings)
      ? markingFields.filter(field => record.replacementMarkings?.includes(field) && config[field]) : [];
    return { config, artVersion, action, frame, typingMode, typingAnimation, frenzyHeatFrame, typingInkVersion, typingMouthVersion, tailArtVersion, laptopVersion, outlineVersion, typingLayout,
      earLayout, markingLayout, furPatternColors, legacyNoseOutline, gaze,
      ...(replacementMarkings.length ? { replacementMarkings } : {}) };
  } catch {
    return;
  }
}

function pixels(ctx: CanvasRenderingContext2D) {
  return new Uint32Array(ctx.getImageData(0, 0, size, size).data.buffer);
}

export function prepareStructuredCatCustomization(reference: unknown): CatCustomization | undefined {
  if (!reference || typeof reference !== 'object' || !Object.hasOwn(reference, 'pixelEdits')) return;
  const record = reference as Partial<CatInkSource>;
  const ink = readCatInk(record.pixelEdits);
  const config = readPetConfig(record.config);
  if (config.frame !== 'CAT') throw Error('自定义笔迹须关联猫咪外观');
  // Pose metadata is only context for the editor. Old poses are not needed
  // to play any per-part ink, even if one is no longer supported.
  const source = readCatEditSource(reference) ?? {
    config, action: 'sit', frame: 0, gaze: straight, typingMode: 'gentle',
    typingAnimation: currentTypingAnimation, typingLayout: 'aligned', laptopVersion: 'clean', typingInkVersion: currentTypingInkVersion, typingMouthVersion: 'shared',
    outlineVersion: 'adaptive', tailArtVersion: 'clean', earLayout: 'shared', markingLayout: catMarkingLayout(config.pattern),
    furPatternColors: currentFurPatternColors, legacyNoseOutline: false,
  };
  return { source, ink, scratch: makeLayer(size), fixedGlints: [false, false], paint: {} };
}

export function catEditorSide(source?: CatEditSource): number {
  return source?.artVersion ? coarseSide : size;
}

function editorSampleIndex(index: number) {
  const scale = size / coarseSide;
  const center = Math.floor(scale / 2);
  const x = (index % coarseSide) * scale + center;
  const y = Math.floor(index / coarseSide) * scale + center;
  return y * size + x;
}

export function catEditorImage(canvas: HTMLCanvasElement, side: number): HTMLCanvasElement {
  if (canvas.width === side && canvas.height === side) return canvas;
  const result = makeLayer(side);
  if (side === coarseSide && canvas.width === size && canvas.height === size) {
    // The editor PNG and the photo-fur mask sample the same point in each block.
    const original = pixels(canvas.getContext('2d')!);
    const image = result.ctx.createImageData(side, side);
    const target = new Uint32Array(image.data.buffer);
    for (let i = 0; i < target.length; i++) target[i] = original[editorSampleIndex(i)]!;
    result.ctx.putImageData(image, 0, 0);
  } else {
    result.ctx.imageSmoothingEnabled = false;
    result.ctx.drawImage(canvas, 0, 0, side, side);
  }
  return result.canvas;
}

function expandEditorChanges(changes: CatInkChange[]): CatInkChange[] {
  if (changes.length > coarseSide * coarseSide) throw Error('像素改动超出画布');
  const scale = size / coarseSide;
  const expanded: CatInkChange[] = [];
  for (const [index, value] of changes) {
    if (!Number.isInteger(index) || index < 0 || index >= coarseSide * coarseSide) throw Error('像素改动无效');
    const x = (index % coarseSide) * scale;
    const y = Math.floor(index / coarseSide) * scale;
    for (let row = 0; row < scale; row++) {
      for (let column = 0; column < scale; column++) {
        expanded.push([(y + row) * size + x + column, value]);
      }
    }
  }
  return expanded;
}

export function saveCatInk(reference: unknown, changes: CatInkChange[], editorSide = size): CatInkSource {
  const source = readCatEditSource(reference);
  if (!source || !Array.isArray(changes) || (editorSide !== size && editorSide !== catEditorSide(source))) {
    throw Error('像素编辑预览无效，请重新打开编辑器');
  }
  // Keep the stored part coordinates compatible with existing artwork and saves.
  const touches = editorSide === coarseSide ? expandEditorChanges(changes) : changes;
  const saved = (reference as Partial<CatInkSource>).pixelEdits;
  const previous = saved === undefined ? undefined : readCatInk(saved);
  const typing = source.action === 'typing';
  const offsetY = typing ? 0 : catHeadPlacement(false, source.frame).y;
  if (previous?.scope === 'photo-fur') {
    const geometry = visiblePhotoFur(source.config, typing, source.frame, source.gaze, source);
    return { ...source, pixelEdits: capturePhotoFurInk(geometry, touches, previous, offsetY) };
  }
  const geometry = catInkGeometry(source.config, typing, source.frame, source);
  return { ...source, pixelEdits: captureCatInk(geometry, touches, previous, offsetY) };
}

export function photoFurEditorData(source: CatEditSource, editorSide = size) {
  const typing = source.action === 'typing';
  const geometry = visiblePhotoFur(source.config, typing, source.frame, source.gaze, source);
  const offsetY = typing ? 0 : catHeadPlacement(false, source.frame).y;
  const mask = new Uint8Array(size * size);
  for (const { mask: part } of Object.values(geometry)) {
    if (!part) continue;
    for (let i = 0; i < part.length; i++) if (part[i]) mask[i + offsetY * size] = 1;
  }
  const original = makeLayer(size);
  drawSource(original, source);
  const editorMask = editorSide === coarseSide
    ? Uint8Array.from({ length: coarseSide * coarseSide }, (_, i) => mask[editorSampleIndex(i)]!)
    : mask;
  // Chunk the native bridge payload to stay below the argument limit.
  let bytes = '';
  for (let i = 0; i < editorMask.length; i += 8192) bytes += String.fromCharCode(...editorMask.subarray(i, i + 8192));
  return { furMask: btoa(bytes), original: catEditorImage(original.canvas, editorSide).toDataURL('image/png') };
}

function isPale(pixel: number) {
  return (pixel >>> 24) === 255 && Math.min(pixel & 255, (pixel >>> 8) & 255, (pixel >>> 16) & 255) >= 220;
}

function savedGlints(edited: Uint32Array, original: Uint32Array, aperture: Uint32Array | undefined) {
  const fixed: [boolean, boolean] = [false, false];
  const inside: [number[], number[]] = [[], []];
  if (aperture) {
    // Flattened saves may contain a larger or displaced glint over the stock pupil.
    for (let index = 0; index < edited.length; index++) {
      if (!aperture[index] || !isPale(edited[index]!)) continue;
      const eye = index % size < size / 2 ? 0 : 1;
      inside[eye].push(index);
      if (edited[index] !== original[index]) fixed[eye] = true;
    }
  }
  const hide = new Set(inside.flatMap((indices, eye) => fixed[eye] ? indices : []));
  return { fixed, hide };
}

function sourceRenderer(source: CatEditSource) {
  if (source.artVersion === 'pixel80') return firstPixel80Renderer;
  return source.artVersion
    ? { render, drawCatHead, catGlintAperture, catOpenEyeCoverage, catTypingLaptop }
    : legacyRenderer;
}

function drawSource(layer: ReturnType<typeof makeLayer>, source: CatEditSource, custom?: CatCustomization) {
  sourceRenderer(source).render(layer.canvas, source.config, source.action, source.frame, source.gaze, {
    typingMode: source.typingMode, typingAnimation: source.typingAnimation, frenzyHeatFrame: source.frenzyHeatFrame, typingLayout: source.typingLayout,
    typingInkVersion: source.typingInkVersion, typingMouthVersion: source.typingMouthVersion, tailArtVersion: source.tailArtVersion,
    laptopVersion: source.laptopVersion, outlineVersion: source.outlineVersion,
    earLayout: source.earLayout, markingLayout: source.markingLayout, furPatternColors: source.furPatternColors,
    legacyNoseOutline: source.legacyNoseOutline, artVersion: source.artVersion, replacementMarkings: source.replacementMarkings, custom,
  });
  return pixels(layer.ctx);
}

function argb(pixel: number) {
  return ((pixel & 0xff00ff00) | ((pixel & 255) << 16) | ((pixel >>> 16) & 255)) >>> 0;
}

// Only legacy overlays need a one-time conversion, when actually re-edited.
// Compare against this exact live frame so the stock art never enters the edits.
export function seedCatInkForEditor(
  preview: HTMLCanvasElement, source: CatEditSource, custom: CatCustomization,
): CatInkDocument {
  if (custom.ink) return custom.ink;
  const layer = makeLayer(size);
  // A legacy static reflection belongs to the open-eye renderer. Use the
  // same filtered paint as tracking and let the current eye draw its glint.
  const edited = custom.following && source.gaze.space !== 'pointer'
    ? drawSource(layer, source, { ...custom, paint: custom.following, fixedGlints: [false, false] })
    : pixels(preview.getContext('2d')!);
  const clean = drawSource(layer, source);
  const changes: CatInkChange[] = [];
  for (let i = 0; i < edited.length; i++) {
    if (edited[i] !== clean[i]) changes.push([i, argb(edited[i]!)]);
  }
  const { pixelEdits } = saveCatInk(source, changes);
  // The computer is absent in idle, but old computer strokes must survive
  // opening the idle preview and saving another edit.
  if (source.action === 'sit' && custom.laptop) {
    const coverage = pixels(custom.laptop.mask.getContext('2d')!);
    const color = pixels(custom.laptop.paint.getContext('2d')!);
    const laptopChanges: CatInkChange[] = [];
    for (let i = 0; i < coverage.length; i++) {
      if (coverage[i]) laptopChanges.push([i, argb(color[i]!)]);
    }
    const laptop = captureCatInk(catInkGeometry(source.config, true, 0), laptopChanges).parts.laptop;
    if (laptop) pixelEdits.parts.laptop = laptop;
  }
  return pixelEdits;
}

function inferSource(edited: Uint32Array, layer: ReturnType<typeof makeLayer>, fallback: PetConfig) {
  // Older saves are just PNGs. Match their closest built-in coat and pose once
  // when selected, while keeping the saved image bytes intact.
  const { mouthContrast: _mouthContrast, ...black } = legacyCatPresets.preset_cat_black;
  const originalBlack = { ...black, coat: 'native', pattern: 'P00' } as const;
  const choices = [...Object.values(legacyCatPresets), originalBlack];
  const candidates: CatConfig[] = fallback.frame === 'CAT' ? [fallback, ...choices] : choices;
  if (fallback.frame === 'CAT' && fallback.faceBase === 'native' && fallback.bodyBase === 'native'
    && fallback.cheekPattern === fallback.bodyPattern
    && (fallback.tailPattern === fallback.bodyPattern
      || (catKeepsBreedPigment(catRenderConfig(fallback)) && fallback.bodyPattern === 'plain' && fallback.tailPattern === 'native'))) {
    const { faceBase, bodyBase, cheekPattern, tailPattern, ...linked } = fallback;
    candidates.splice(1, 0, linked);
  }
  const configs: CatConfig[] = [];
  const seen = new Set<string>();
  for (const config of candidates) {
    // Names do not affect the drawing; do not repeat a preset search when
    // the selected configuration already has that exact appearance.
    const key = JSON.stringify(Object.entries(config).filter(([field]) => field !== 'name')
      .sort(([left], [right]) => left.localeCompare(right)));
    if (!seen.has(key)) { seen.add(key); configs.push(config); }
  }
  let source: CatEditSource = {
    config: configs[0]!, action: 'sit', frame: 0, typingMode: 'gentle', typingLayout: 'aligned',
    typingAnimation: currentTypingAnimation, laptopVersion: 'clean', outlineVersion: 'adaptive', typingInkVersion: currentTypingInkVersion, typingMouthVersion: 'shared',
    tailArtVersion: 'clean', earLayout: 'shared', markingLayout: catMarkingLayout(configs[0]!.pattern),
    furPatternColors: currentFurPatternColors, legacyNoseOutline: false, gaze: straight,
  };
  const idlePoses = [0, 17].map(frame =>
    ({ frame, typingMode: 'gentle', typingLayout: 'aligned', typingAnimation: 'reference-v2' } as const));
  const oldTypingPoses = [
    ...(['aligned', 'legacy'] as const).flatMap(typingLayout =>
      (['gentle', 'fast'] as const).flatMap(typingMode => [0, 1, 2, 3].map(frame =>
        ({ frame, typingMode, typingLayout, typingAnimation: 'legacy' } as const)))),
    ...(['gentle', 'fast'] as const).flatMap(typingMode =>
      Array.from({ length: catTypingFrameCountFor('shared') }, (_, frame) =>
        ({ frame, typingMode, typingLayout: 'aligned', typingAnimation: 'shared' } as const))),
  ];
  // Keep every saved animation's own frame count. Old reference PNGs still
  // need their original twelve poses, rather than wrapping through v2's 32.
  const referenceTypingPoses = ([currentTypingAnimation, 'front-v5', 'front-v4', 'front-v3', 'reference-v2', 'reference'] as const).flatMap(typingAnimation =>
    (['gentle', 'fast', 'frenzy'] as const).filter(mode => {
      // These versions share their unaffected speeds with the current one.
      if (typingAnimation === 'front-v5') return mode === 'fast';
      if (typingAnimation === 'front-v4') return mode === 'frenzy';
      return typingAnimation !== 'front-v3' || mode !== 'fast';
    }).flatMap(typingMode =>
      Array.from({ length: catTypingFrameCountFor(typingAnimation) }, (_, frame) =>
        ({ frame, typingMode, typingLayout: 'aligned', typingAnimation } as const))));
  const currentTypingPoses = [...referenceTypingPoses, ...oldTypingPoses];
  // Rank pose matches before details such as a retired tail or mouth, which
  // can differ at more pixels than two adjacent frames. Include the face
  // tile's old typing placement in the detail region.
  const detailRegion = new Uint8Array(edited.length);
  for (let y = 136; y < size; y++) detailRegion.fill(1, y * size + 210, (y + 1) * size);
  if (configs.some(config => config.pattern === 'P03')) {
    for (let y = 52; y <= 58; y++) detailRegion.fill(1, y * size + 115, y * size + 187);
  }
  const { left, top, width, height } = faceTiles;
  const legacyHead = catHeadPlacement(true, 0, 'legacy');
  const detailTop = Math.floor(legacyHead.y + top * legacyHead.scale);
  const detailRight = Math.ceil(legacyHead.x + (left + width) * legacyHead.scale);
  for (let y = detailTop; y < top + height; y++) detailRegion.fill(1, y * size + left, y * size + detailRight);
  // A PNG can contain a hot panel at any paw phase. Prioritize geometry
  // when identifying the pose, then match the laptop heat and steam cels.
  const thermalRegion = new Uint8Array(edited.length);
  for (const bounds of [frontTypingEffects.heat, frontTypingEffects.steam]) {
    for (let y = bounds.y; y < bounds.y + bounds.height; y++) {
      thermalRegion.fill(1, y * size + bounds.x, y * size + bounds.x + bounds.width);
    }
  }
  let best = Infinity;
  for (const config of configs) {
    // Native coats retain their original pixels in either version.
    const outlineVersions: readonly OutlineVersion[] = config.coat === 'native' ? ['adaptive'] : ['adaptive', 'original'];
    const colorVersions: FurPatternColors[] = [currentFurPatternColors];
    const renderedConfig = catRenderConfig(config);
    if (renderedConfig.coat === 'breed:CC11') colorVersions.push('honey-gold', 'independent-fur');
    if (usesWhiteCatCoat(renderedConfig)) colorVersions.push('clean-honey-gold');
    if (config.bodyBase === 'solid') colorVersions.push('connected-chest', 'clean-face');
    if (hasShortCalicoChest(catRenderConfig(config, 'calico-chest'))) colorVersions.push('calico-chest');
    if (config.bodyPattern !== 'native' || config.pattern !== 'P00') {
      if (catKeepsBreedPigment(catRenderConfig(config))) colorVersions.push('matched');
      if (config.coat === 'native') colorVersions.push('original');
    }
    const drawingVersions = outlineVersions.flatMap(outlineVersion =>
      colorVersions.map(furPatternColors => ({ outlineVersion, furPatternColors })));
    for (const action of ['sit', 'typing'] as const) {
      const currentMarkings = catMarkingLayout(config.pattern);
      const markingLayouts = ['P03', 'P04', 'P05'].includes(config.pattern)
        ? [currentMarkings] as const : [currentMarkings, 'legacy'] as const;
      for (const markingLayout of markingLayouts) {
        // New references only existed after independent forehead/fur layers.
        // Idle has no animation difference, so try each idle pose just once.
        const poses = action === 'sit' ? idlePoses
          : markingLayout === 'legacy' ? oldTypingPoses : currentTypingPoses;
        for (const pose of poses) {
          const versions: readonly LaptopVersion[] = action === 'sit' ? ['clean']
            : pose.typingAnimation === 'reference-v2' || isFrontTyping(pose.typingAnimation) ? ['clean']
              : pose.typingAnimation === 'reference' ? ['clean', 'original'] : ['original'];
          for (const laptopVersion of versions) {
            for (const drawingVersion of drawingVersions) {
              const candidate = { config, action, gaze: straight, earLayout: 'shared', markingLayout,
                laptopVersion, typingInkVersion: currentTypingInkVersion, typingMouthVersion: 'shared',
                tailArtVersion: 'clean', legacyNoseOutline: false, ...drawingVersion, ...pose } as const;
              const reference = drawSource(layer, candidate);
              let difference = 0, detailDifference = 0;
              for (let index = 0; index < edited.length; index += 5) {
                if (reference[index] === edited[index]) continue;
                if (detailRegion[index] || (thermalRegion[index] && (reference[index]! >>> 24) === (edited[index]! >>> 24))) detailDifference++;
                else difference++;
              }
              const score = difference * edited.length + detailDifference;
              if (score < best) {
                best = score;
                source = candidate;
                if (score === 0) return inferHistoricalDetails(edited, layer, source);
              }
            }
          }
        }
      }
    }
  }
  return inferHistoricalDetails(edited, layer, source);
}

function inferHistoricalDetails(edited: Uint32Array, layer: ReturnType<typeof makeLayer>, source: CatEditSource) {
  let baseline = drawSource(layer, source);
  if (edited.every((pixel, index) => baseline[index] === pixel)) return source;
  // After matching the pose, use just the changed pixels to recognize
  // historical nose and mouth cels, tail variants and typing cleanup in PNG-only saves.
  function consider(candidate: CatEditSource) {
    const alternative = drawSource(layer, candidate);
    let alternativeMatches = 0, baselineMatches = 0;
    for (let i = 0; i < edited.length; i++) {
      if (baseline[i] === alternative[i]) continue;
      if (edited[i] === alternative[i]) alternativeMatches++;
      if (edited[i] === baseline[i]) baselineMatches++;
    }
    if (alternativeMatches > baselineMatches) {
      source = candidate;
      baseline = alternative;
    }
  }
  if (source.config.eyeRim === 'none') {
    const { eyeRim: _eyeRim, ...config } = source.config;
    consider({ ...source, config });
  } else if (source.config.palette === 'CC09') {
    consider({ ...source, config: { ...source.config, eyeRim: 'none' } });
  }
  if (source.config.mouthContrast === 'light') {
    const { mouthContrast: _mouthContrast, ...config } = source.config;
    consider({ ...source, config });
  }
  if (source.markingLayout === 'clean-forehead') consider({ ...source, markingLayout: 'shared' });
  if (source.markingLayout !== 'legacy') {
    const config = { ...source.config, faceBase: 'solid' } as const;
    if (canChooseCatFaceBase(config.palette)) consider({ ...source, config });
    consider({ ...source, config, furPatternColors: 'breed-pigment' });
  }
  if (source.action === 'typing' && usesFallingTyping(source.typingAnimation) && source.typingMode === 'frenzy') {
    for (let frenzyHeatFrame = 0; frenzyHeatFrame <= frenzySteamLoopStart; frenzyHeatFrame++) {
      consider({ ...source, frenzyHeatFrame });
    }
  }
  for (const nose of Object.keys(atlasNoseTips) as (keyof typeof atlasNoseTips)[]) {
    const config = { ...source.config, nose, noseColor: 'natural' } as const;
    consider({ ...source, config, legacyNoseOutline: false });
    if (hasLegacyNoseOutline(config)) consider({ ...source, config, legacyNoseOutline: true });
  }
  const currentMouthIds = Object.keys(sharedMouthStyles) as (keyof typeof sharedMouthStyles)[];
  // Older typing frames either used the selected mouth or one of the
  // separate expressions. Try those as a unit so their pixels stay out of ink.
  const typingMouthVersion = source.action === 'typing' ? 'legacy' : source.typingMouthVersion;
  for (const mouth of [...legacyMouthIds, ...currentMouthIds]) {
    if (mouth !== source.config.mouth || typingMouthVersion !== source.typingMouthVersion) {
      consider({ ...source, typingMouthVersion, config: { ...source.config, mouth } });
    }
  }
  // The shared mouth can cover older cleanup pixels, so resolve it before
  // matching a historical typing baseline.
  if (source.action === 'typing' && (source.typingAnimation === 'reference-v2' || isFrontTyping(source.typingAnimation))) {
    if (usesOrangeCatArt(source.config) && source.typingAnimation === 'reference-v2') consider({ ...source, typingInkVersion: 'original' });
    else if (source.typingMode === 'frenzy') consider({ ...source, typingInkVersion: 'clean' });
  }
  for (const tail of Object.keys(retiredTailStyles) as (keyof typeof retiredTailStyles)[]) {
    if (tail !== source.config.tail) consider({ ...source, config: { ...source.config, tail } });
  }
  for (const tail of Object.keys(sharedTailStyles) as (keyof typeof sharedTailStyles)[]) {
    for (const tailArtVersion of Object.keys(tailArtPaths) as TailArtVersion[]) {
      if (tail === source.config.tail && tailArtVersion === source.tailArtVersion) continue;
      consider({ ...source, tailArtVersion, config: { ...source.config, tail } });
    }
  }
  return source;
}

type Placement = ReturnType<typeof catHeadPlacement>;

function editsFor(indices: number[], edited: Uint32Array, projection?: { from: Placement; to: Placement }): CatPixelEdits | undefined {
  if (!indices.length) return;
  const paint = makeLayer(size);
  const mask = makeLayer(size);
  const paintData = paint.ctx.createImageData(size, size);
  const maskData = mask.ctx.createImageData(size, size);
  const colors = new Uint32Array(paintData.data.buffer);
  const opaque = new Uint32Array(maskData.data.buffer);
  // An opaque mask also removes pixels intentionally erased in the editor.
  if (projection) {
    // Resolve the frame transform to whole pixels before compositing the mask.
    const { from, to } = projection;
    const scale = from.scale / to.scale;
    const selected = new Uint8Array(edited.length);
    for (const index of indices) selected[index] = 1;
    for (let y = 0; y < size; y++) {
      const sourceY = Math.floor((y + 0.5 - to.y) * scale + from.y);
      if (sourceY < 0 || sourceY >= size) continue;
      for (let x = 0; x < size; x++) {
        const sourceX = Math.floor((x + 0.5 - to.x) * scale + from.x);
        if (sourceX < 0 || sourceX >= size) continue;
        const fromIndex = sourceY * size + sourceX;
        if (!selected[fromIndex]) continue;
        const toIndex = y * size + x;
        opaque[toIndex] = 0xffffffff;
        colors[toIndex] = edited[fromIndex]!;
      }
    }
  } else {
    for (const index of indices) {
      opaque[index] = 0xffffffff;
      colors[index] = edited[index]!;
    }
  }
  paint.ctx.putImageData(paintData, 0, 0);
  mask.ctx.putImageData(maskData, 0, 0);
  return { paint: paint.canvas, mask: mask.canvas };
}

export function prepareCatCustomization(image: CanvasImageSource, reference: unknown, fallback: PetConfig): CatCustomization {
  const layer = makeLayer(size);
  layer.ctx.drawImage(image, 0, 0, size, size);
  const edited = pixels(layer.ctx);
  const source = readCatEditSource(reference) ?? inferSource(edited, layer, fallback);
  const original = drawSource(layer, source);
  const renderer = sourceRenderer(source);
  const typing = source.action === 'typing';
  const placement = catHeadPlacement(typing, source.frame, source.typingLayout);
  function placeHead() {
    layer.ctx.resetTransform();
    layer.ctx.clearRect(0, 0, size, size);
    layer.ctx.translate(placement.x, placement.y);
    layer.ctx.scale(placement.scale, placement.scale);
  }
  const headOptions = {
    scale: placement.scale, earLayout: source.earLayout, markingLayout: source.markingLayout,
    faceEdges: hasB3FaceEdges(source.artVersion), artVersion: source.artVersion,
    outlineVersion: source.outlineVersion, legacyNoseOutline: source.legacyNoseOutline,
    typingMode: source.typingMode, typingAnimation: source.typingAnimation,
    typingInkVersion: source.typingInkVersion, typingMouthVersion: source.typingMouthVersion,
  };
  const sourceAppearance = catRenderConfig(source.config, source.furPatternColors);
  placeHead();
  renderer.drawCatHead(layer.ctx, sourceAppearance, typing, source.frame, source.gaze, headOptions);
  const headPixels = pixels(layer.ctx);
  const apertureLayer = renderer.catGlintAperture(source.config, typing, source.frame, headOptions);
  const placedMask = (image: HTMLImageElement) => {
    placeHead();
    layer.ctx.drawImage(image, 0, 0);
    return pixels(layer.ctx);
  };
  const aperture = apertureLayer && placedMask(apertureLayer);
  const reflections = savedGlints(edited, original, aperture);
  const eyeCoverage = aperture && placedMask(renderer.catOpenEyeCoverage(source.config));
  let unlitHead: Uint32Array | undefined;
  if (reflections.fixed.some(Boolean)) {
    placeHead();
    renderer.drawCatHead(layer.ctx, sourceAppearance, typing, source.frame, source.gaze, { ...headOptions, hideGlints: [true, true] });
    unlitHead = pixels(layer.ctx);
  }
  let laptopPixels: Uint32Array | undefined;
  if (typing) {
    layer.ctx.resetTransform();
    layer.ctx.clearRect(0, 0, size, size);
    // The original orange prop stored a small tail-root connector alongside
    // the computer. Its edits belong to fur: a laptop-only erasure cannot
    // remove that connector now that it is rendered on the body underneath.
    const laptopConfig = source.laptopVersion === 'original'
      && source.config.palette === 'CC01' && source.config.tail === 'CT01'
      ? { ...source.config, tail: 'CT02' as const } : source.config;
    layer.ctx.drawImage(renderer.catTypingLaptop(catRenderConfig(laptopConfig, source.furPatternColors),
      source.typingLayout, source.laptopVersion, source.typingAnimation), 0, 0);
    laptopPixels = pixels(layer.ctx);
  }
  let lastHeadPixel = headPixels.length - 1;
  while (lastHeadPixel >= 0 && headPixels[lastHeadPixel] === 0) lastHeadPixel--;
  const headBottom = Math.floor(lastHeadPixel / size);
  const full: number[] = [];
  const head: number[] = [];
  const torso: number[] = [];
  const laptop: number[] = [];
  for (let index = 0; index < edited.length; index++) {
    const before = original[index]!, changed = edited[index]!;
    if (before === changed && !reflections.hide.has(index)) continue;
    // Old flattened reflections can whiten the edge of the sclera and
    // expose the original pupil where the default reflection used to be.
    // That eye artwork must not become head paint when eyes are closed.
    if (eyeCoverage?.[index] && isPale(before)) {
      if (!aperture?.[index] && changed === 0xffffffff) continue;
      const eye = index % size < size / 2 ? 0 : 1;
      if (aperture?.[index] && reflections.fixed[eye] && changed === unlitHead?.[index]) continue;
    }
    full.push(index);
    if (laptopPixels?.[index]) {
      laptop.push(index);
      continue;
    }
    const onHead = headPixels[index] !== 0 && headPixels[index] === before;
    const aboveNeck = before === 0 && Math.floor(index / size) <= headBottom;
    (onHead || aboveNeck ? head : torso).push(index);
  }

  const projection = { from: placement, to: catHeadPlacement(!typing, 0) };
  const transferredTorso = editsFor(torso, edited, projection);
  const alignLegacyPaint = (indices: number[]) => {
    const edits = editsFor(indices, edited);
    if (!edits || !typing || source.typingLayout !== 'legacy') return edits;
    return { paint: alignTypingLayer(edits.paint), mask: alignTypingLayer(edits.mask) };
  };
  function headEdits(all: number[], onHead: number[]): CatHeadEdits {
    return {
      full: alignLegacyPaint(all),
      idleHead: typing ? editsFor(onHead, edited, projection) : undefined,
      typingHead: typing ? alignLegacyPaint(onHead) : editsFor(onHead, edited, projection),
    };
  }
  const keepWhenFollowing = (index: number) => !reflections.hide.has(index);
  const custom: CatCustomization = {
    source,
    scratch: layer,
    laptop: alignLegacyPaint(laptop),
    idleTorso: typing ? transferredTorso : undefined,
    typingTorso: typing ? alignLegacyPaint(torso) : transferredTorso,
    fixedGlints: reflections.fixed,
    paint: headEdits(full, head),
    following: reflections.hide.size ? headEdits(full.filter(keepWhenFollowing), head.filter(keepWhenFollowing)) : undefined,
  };
  const bodyConfig = catBodyConfig(source.config);
  if (bodyConfig !== source.config) {
    // Compare the PNG to its historical worn base before mapping the real
    // strokes onto the bare parts. Re-rendering a legacy flattened overlay
    // directly would fall back to different stock layers and capture them as ink.
    const bodySource = { ...source, config: bodyConfig };
    const bare = drawSource(makeLayer(size), bodySource);
    const coarse = image instanceof HTMLImageElement && image.naturalWidth === coarseSide && image.naturalHeight === coarseSide;
    const scale = size / coarseSide;
    const changes: CatInkChange[] = [];
    for (const index of full) {
      // Old 80×80 PNGs store one sample per block, even if the historical
      // renderer had fine edge detail elsewhere in that block.
      const sample = coarse
        ? editorSampleIndex(Math.floor(index / size / scale) * coarseSide + Math.floor(index % size / scale))
        : index;
      if (original[sample] === bare[sample] && edited[sample] !== original[sample]) {
        changes.push([index, argb(edited[sample]!)]);
      }
    }
    custom.bareLegacy = prepareStructuredCatCustomization(saveCatInk(bodySource, changes));
  }
  return custom;
}
