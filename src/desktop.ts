import { availableMarkingFields, markingChoices, supportsMarkingField, type MarkingField } from './coat-layers/markings';
import { coatBaseColors, nativeBaseSwatches } from './coat-layers/base-color';
import { diluteCalicoFaceBottom } from './coat-layers/generated';
import { checkPhotoFurEditing, checkPhotoSplitEars } from './desktop-photo-fur-check';
import { checkDragArtwork, checkPixel80Review } from './desktop-pixel80-check';
import { catPhotoEarPigments } from './cat-photo-request';
import { CAT_SIZE, vanGoghHat, vanGoghJacket, catAccessoryOriginalSide, catHeadAccessories, catPhotoEarSides, catPhotoParts } from './pet-assets';
import { appearanceFromCatPhoto, appearanceFromCatPhotoViews } from './cat-photo';
import { furPatchBounds, furPatchDimensions, furPatchLimit, furPatchPresets } from './cat-fur-patches';
import { prepareCatAssets as prepareLegacyCatAssets } from './cat-legacy-render';
import { prepareCatAssets as prepareFirstPixel80Assets } from './cat-pixel80-v1-render';
import { checkCatActions, checkDragHold } from './desktop-check';
import { catFileActionFrameAt, type CatFileAction } from './cat-file-action';
import { catListeningFrameAt } from './cat-listening';
import { Motion } from './motion';
import { options, presets } from './model';
import { catCoatCards, catCoatColors, catCoatSchemes, catFeatureColors, catHeadphoneColors, catIrisColors, coatLayerOptions, catMarkingOptions, catOptions, catPaletteColors, catPresets, currentFurPatternColors, nativePaleInCoatDistribution,
  orangeCatOptions, readPetConfig, type CatCoatScheme, type CatConfig, type CatIrisColor, type PetConfig } from './cat';
import { catBodyEditFrame, catEditorImage, catEditorSide, photoFurEditorData, prepareCatCustomization, prepareStructuredCatCustomization, readCatEditSource, saveCatInk, seedCatInkForEditor,
  type CatCustomization, type CatEditSource, type CatInkSource } from './cat-custom';
import { catTypingFrameDuration, currentTypingAnimation, frenzyHeatFrameAt } from './cat-typing';
import { actions, assetsReady, catMarkingLayout, catNaturalSwatches, catArtVersionForCustomization, editableCoatLayers, supportsCoatBaseColor, supportsLayeredMarkings, currentTypingInkVersion, frameCount, horizontalGazeRange, pointerGazeLimit, prepareCatAssets, render, replacementMarkingFields, type Action, type CatEdge, type Gaze, type TypingMode } from './render';

const canvas = document.querySelector('canvas')!;
let preview: { freeze: boolean; config: PetConfig; action: Action; listening: boolean; fileAction?: CatFileAction;
  typingMode: TypingMode; started: number; frenzyStarted?: number } | undefined;
let visibleSource: CatEditSource | undefined;
let visibleCustom: CatCustomization | undefined;
let custom: CatCustomization | undefined;
let customRequest = 0;
let gaze: Gaze = { x: 0, y: 0 };
const allPresets = { ...catPresets, ...presets };
let configured: PetConfig = catPresets.preset_cat_orange;
const motion = new Motion(canvas, configured, true);
const desktopReady = Promise.all([assetsReady, prepareCatAssets()]);
const pixel80Art = Boolean(import.meta.env.VITE_PET_PIXEL80_KEYS);
let paintDesktopFrame: ((now: number) => void) | undefined;

// The canvas fills the pet panel, including the transparent pixels around its silhouette.
function hasVisiblePixelAt([x, y]: [number, number]) {
  if (!(x >= 0 && x < 1 && y >= 0 && y < 1)) return false;
  const context = canvas.getContext('2d');
  return Boolean(context?.getImageData(Math.floor(x * canvas.width), Math.floor(y * canvas.height), 1, 1).data[3]);
}

function canPlayPetLoveAt(first: [number, number], second: [number, number]) {
  return !preview && motion.canPlayPetLove() && hasVisiblePixelAt(first) && hasVisiblePixelAt(second);
}

function checkPetLoveMotion() {
  const cat = readPetConfig(catPresets.preset_cat_orange);
  const dog = readPetConfig(presets.preset_m1_12);
  const sprite = document.createElement('canvas');
  const test = new Motion(sprite, cat);
  const now = Math.ceil(performance.now());
  const duration = test.playPetLove(now);
  if (duration <= 0 || test.playPetLove(now + 100) !== 0) throw Error('双击动作没有正确启动，或播放期间被重复启动');
  test.tick(now + duration - 1);
  if (test.canPlayPetLove()) throw Error('双击动作提前结束');
  test.tick(now + duration);
  const idle = document.createElement('canvas');
  render(idle, cat, 'sit', 0);
  if (!test.canPlayPetLove() || sprite.toDataURL() !== idle.toDataURL()) throw Error('双击动作结束后没有恢复待机');

  test.beginDrag(now + duration);
  if (test.playPetLove(now + duration + 1) <= 0) throw Error('后一次按下吞掉了已确认的双击动作');
  test.beginDrag(now + duration + 10);
  test.drag(0, 16, now + duration + 26);
  if (test.playPetLove(now + duration + 27) !== 0) throw Error('拖动时启动了双击动作');
  test.release(now + duration + 30);
  if (!test.canPlayPetLove()) throw Error('拖动没有取消双击动作');
  test.playPetLove(now + duration + 40);
  test.playFileAction('shredder', now + duration + 50);
  if (test.playPetLove(now + duration + 60) !== 0) throw Error('双击动作覆盖了文件动作');

  const switched = new Motion(sprite, cat);
  switched.playPetLove(now);
  switched.setConfig(dog);
  if (switched.playPetLove(now + 10) !== 0) throw Error('非猫宠物触发了双击动作');
  switched.setConfig(cat);
  if (switched.playPetLove(now + 20) <= 0) throw Error('切换宠物没有清理旧的双击动作');
  switched.cancelPetLove(now + 30);
  if (!switched.canPlayPetLove()) throw Error('隐藏宠物没有清理双击动作');
}

function readDesktopAppearance(input: unknown): PetConfig {
  const config = readPetConfig(input);
  if (config.frame === 'CAT' && config.palette === 'CC02' && !config.mouthContrast
    && (config.coat === 'jetBlack' || (config.coat === 'native' && !config.furPatches?.length))) {
    return { ...config, mouthContrast: 'light' };
  }
  return config;
}

// Show existing general coat schemes below the breed's authored variants without changing the render recipes.
type AdditionalWorkbenchCoat = Exclude<CatCoatScheme, (typeof catCoatCards)[string][number]['id']>;
const additionalWorkbenchCoats = {
  CC01: ['honey', 'cocoa', 'ivory'],
  CC02: ['darkTabby', 'deepSea', 'cocoa'],
  CC03: ['cream', 'cocoa', 'rose'],
  CC04: ['cream', 'cocoa', 'silver'],
  CC05: ['silver', 'blue', 'deepSea'],
  CC06: ['silver', 'darkTabby', 'cocoa'],
  CC07: ['honey', 'darkTabby', 'cocoa'],
  CC08: ['ivory', 'cream', 'lavender'],
  CC09: ['ivory', 'cream', 'silver'],
  CC10: ['cocoa', 'darkTabby', 'rose'],
  CC11: ['honey', 'cream', 'cocoa'],
  CC12: ['ivory', 'silver', 'lavender'],
} as const satisfies Record<CatConfig['palette'], readonly [AdditionalWorkbenchCoat, AdditionalWorkbenchCoat, AdditionalWorkbenchCoat]>;

const workbenchCoatCards = Object.fromEntries(
  Object.entries(additionalWorkbenchCoats).map(([palette, coats]) => {
    const authored = catCoatCards[palette] ?? [];
    const suggestions = coats.map(id => ({ id, name: catCoatSchemes[id].name }));
    return [palette, [...authored, ...suggestions]];
  }),
);

// Workbench cards share an 80×80 tile. Parts use a fixed rectangle on
// that grid and an integer zoom for their whole group.
const partCrops = {
  ear: [8, 2, 60, 26, 1],
  leftEar: [8, 2, 30, 26, 2],
  rightEar: [38, 2, 30, 26, 2],
  eye: [17, 20, 40, 17, 2],
  nose: [30, 25, 16, 16, 4],
  mouth: [30, 28, 16, 16, 4],
  tail: [42, 37, 37, 38, 2],
} as const;
const markingCrops = {
  foreheadMark: [22, 10, 32, 21, 2],
  cheekMark: [12, 23, 51, 22, 1],
  bodyMark: [12, 44, 52, 28, 1],
  tailMark: [57, 47, 14, 24, 3],
} as const satisfies Record<MarkingField, readonly [number, number, number, number, number]>;
type ThumbnailCrop = 'portrait' | 'coat-head' | 'coat-body' | keyof typeof partCrops | MarkingField | 'accessory';
const coatHeadCrop = [10, 0, 60, 45, 1] as const;

// Keep the existing separation for body-only previews.
const roundedChinRows = [[28, 49, 44], [29, 48, 45], [31, 46, 46], [33, 44, 47]] as const;
const coatPreviewFaceBottom = diluteCalicoFaceBottom.map((bottom, x) =>
  roundedChinRows.reduce<number>((edge, [left, right, row]) =>
    x >= left && x <= right ? Math.max(edge, row) : edge, bottom));
const cardTileSide = coatPreviewFaceBottom.length;

function drawCoatBodyThumbnail(source: ImageData, ctx: CanvasRenderingContext2D) {
  const first = Math.min(...coatPreviewFaceBottom) + 1;
  // Keep the source grid and horizontal anchor. Center each fixed region
  // vertically without zooming the contents or measuring transparent edges.
  const shift = Math.floor(first / 2) - first;
  const region = ctx.createImageData(cardTileSide, cardTileSide);
  coatPreviewFaceBottom.forEach((bottom, x) => {
    for (let y = bottom + 1; y < cardTileSide; y++) {
      const from = (y * cardTileSide + x) * 4;
      const to = ((y + shift) * cardTileSide + x) * 4;
      region.data.set(source.data.subarray(from, from + 4), to);
    }
  });
  ctx.putImageData(region, 0, 0);
}

function thumbnailRenderer() {
  const sprite = document.createElement('canvas');
  const tile = document.createElement('canvas');
  const ctx = tile.getContext('2d')!;
  const grid = document.createElement('canvas');
  grid.width = grid.height = cardTileSide;
  const gridContext = grid.getContext('2d', { willReadFrequently: true })!;
  gridContext.imageSmoothingEnabled = false;
  return (config: PetConfig, crop: ThumbnailCrop, overlay?: CatCustomization) => {
    render(sprite, config, 'sit', 0, undefined, { custom: overlay, approvedStockIdle: true });
    if (sprite.title) throw Error(sprite.title);
    if (crop === 'accessory') {
      // The same fixed portrait is used in the accessory menu and shop.
      tile.width = tile.height = 96;
      ctx.imageSmoothingEnabled = false;
      ctx.drawImage(sprite, 16, 2, 288, 288, 0, 0, 96, 96);
    } else {
      gridContext.clearRect(0, 0, cardTileSide, cardTileSide);
      gridContext.drawImage(sprite, 0, 0, cardTileSide, cardTileSide);
      tile.width = tile.height = cardTileSide;
      ctx.imageSmoothingEnabled = false;
      if (crop === 'portrait') {
        ctx.drawImage(grid, 0, 0);
      } else if (crop === 'coat-body') {
        drawCoatBodyThumbnail(gridContext.getImageData(0, 0, cardTileSide, cardTileSide), ctx);
      } else {
        const [x, y, width, height, zoom] = crop === 'coat-head' ? coatHeadCrop
          : crop in markingCrops ? markingCrops[crop as MarkingField] : partCrops[crop as keyof typeof partCrops];
        const w = width * zoom;
        const h = height * zoom;
        ctx.drawImage(grid, x, y, width, height, Math.floor((cardTileSide - w) / 2), Math.floor((cardTileSide - h) / 2), w, h);
      }
    }
    return tile.toDataURL('image/png').slice('data:image/png;base64,'.length);
  };
}

const workbenchEyes = { Y01: catOptions.eye.Y01, Y02: catOptions.eye.Y02 };

function renderAppearanceThumbnails() {
  const thumbnail = thumbnailRenderer();
  const orange = catPresets.preset_cat_orange;
  const parts = Object.fromEntries((Object.keys(partCrops) as (keyof typeof partCrops)[]).map(part => {
    const options = part === 'eye' ? workbenchEyes
      : part === 'leftEar' || part === 'rightEar' ? catOptions.ear : catOptions[part];
    const model = part === 'eye' ? catPresets.preset_cat_calico : orange;
    return [part, Object.fromEntries(Object.keys(options).map(id =>
      [id, thumbnail(readDesktopAppearance({ ...model, [part]: id }), part)]))];
  }));
  // Orange's round eyes are baked into the head, so its cards use its own preview.
  parts.orangeEye = Object.fromEntries(Object.keys(workbenchEyes).map(eye =>
    [eye, thumbnail(readDesktopAppearance({ ...orange, eye }), 'eye')]));
  return {
    breeds: Object.fromEntries(Object.entries(catPresets).map(([id, config]) =>
      [id, thumbnail(readDesktopAppearance(config), 'portrait')])),
    parts,
  };
}

let appearanceThumbnails: ReturnType<typeof renderAppearanceThumbnails> | undefined;
function renderAccessoryThumbnails() {
  const thumbnail = thumbnailRenderer();
  const orange = catPresets.preset_cat_orange;
  const slots = ['accessory', 'eyeAccessory', 'clothing'] as const;
  return Object.fromEntries(slots.flatMap(slot => Object.keys(orangeCatOptions[slot])
    .filter(id => id !== 'A00')
    .map(id => {
      const accessory = slot === 'clothing' && id === vanGoghJacket ? vanGoghHat : orange.accessory;
      return [id, thumbnail(readDesktopAppearance({ ...orange, accessory, [slot]: id }), 'accessory')];
    })));
}

let accessoryThumbnails: ReturnType<typeof renderAccessoryThumbnails> | undefined;


function setGaze(next: Gaze) {
  if (gaze.x === next.x && gaze.y === next.y && gaze.space === next.space) return;
  gaze = next;
  motion.setGaze(next);
}

const fields = (choices: typeof options | typeof catOptions | typeof orangeCatOptions | typeof catMarkingOptions) =>
  Object.fromEntries(Object.entries(choices)
    .filter(([key]) => key !== 'innerPupil' && key !== 'innerEyeColor')
    .map(([key, values]) => [key,
    key === 'coat'
      ? Object.entries(catCoatSchemes).map(([id, { name, colors }]) => ({ id, name, colors }))
      : key === 'noseColor' || key === 'earColor'
        ? Object.entries(catFeatureColors).map(([id, option]) => ({ id, name: option.name,
          ...('color' in option ? { colors: [option.color] } : {}) }))
      : key === 'headphoneColor'
        ? Object.entries(catHeadphoneColors).map(([id, { name, shades }]) => ({ id, name, colors: [shades[2]] }))
      : Object.entries(key === 'eye' && choices !== options ? workbenchEyes : values).map(([id, name]) => {
        if (key === 'accessory' && Object.hasOwn(catHeadAccessories, id)) {
          return { id, name, accessoryCategory: catHeadAccessories[id as keyof typeof catHeadAccessories][1],
            accessorySide: catAccessoryOriginalSide(id) };
        }
        if (key === 'eyeAccessory') return { id, name, accessorySide: catAccessoryOriginalSide(id) };
        if (choices !== options && key === 'palette') return { id, name, colors: catPaletteColors(id as CatConfig['palette']) };
        if (choices !== options && key === 'eyeColor' && Object.hasOwn(catIrisColors, id)) {
          return { id, name, colors: [catIrisColors[id as CatIrisColor]] };
        }
        return { id, name };
      }),
  ]));

Object.assign(window, {
  pet: {
    ...(pixel80Art ? {
      checkPixel80Review,
      checkDragArtwork: async () => { await desktopReady; return checkDragArtwork(); },
      checkPhotoFurEditing,
      checkPhotoSplitEars,
      checkPixel80PreviewFrame: (elapsed: number) => {
        if (!preview || !paintDesktopFrame) throw Error('工作台预览尚未就绪');
        paintDesktopFrame(preview.started + elapsed);
        if (canvas.title) throw Error(canvas.title);
        const {data} = canvas.getContext('2d')!.getImageData(0, 0, canvas.width, canvas.height);
        let hash = 0;
        for (let i = 0; i < data.length; i += 16) {
          hash = Math.imul(hash ^ (data[i]! | data[i + 1]! << 8 | data[i + 2]! << 16 | data[i + 3]! << 24), 16777619);
        }
        return {hash, source: visibleSource};
      },
      checkPixel80Key: async () => {
        await desktopReady;
        motion.tick();
        const reference = document.createElement('canvas');
        render(reference, configured, 'typing', 0, undefined, { typingMode: 'gentle' });
        const panelPixels = (frame: HTMLCanvasElement) => frame.getContext('2d')!
          .getImageData(102, 215, 83, 45).data;
        const live = panelPixels(canvas);
        const typing = panelPixels(reference);
        return live.every((value, offset) => value === typing[offset]);
      },
    } : {}),
    checkCat: async () => {
      await desktopReady;
      checkDragHold();
      if (!pixel80Art) return checkCatActions();
      await checkPhotoFurEditing();
      await checkPhotoSplitEars();
      await checkPixel80Review();
      checkPetLoveMotion();
      return 'cat actions ready';
    },
    check: async () => { await desktopReady; motion.tick(); if (canvas.title) throw Error(canvas.title); return 'ready'; },
    appearanceThumbnails: async () => {
      await desktopReady;
      return appearanceThumbnails ??= renderAppearanceThumbnails();
    },
    accessoryThumbnails: async () => {
      await desktopReady;
      return accessoryThumbnails ??= renderAccessoryThumbnails();
    },
    coatThumbnails: async (config: unknown) => {
      await desktopReady;
      const draft = readDesktopAppearance(config);
      if (draft.frame !== 'CAT') return {};
      const thumbnail = thumbnailRenderer();
      return Object.fromEntries((workbenchCoatCards[draft.palette] ?? []).map(({ id }) => [
        id, thumbnail(readDesktopAppearance({ ...draft, coat: id }), 'portrait', custom),
      ]));
    },
    coatLayerCards: async (config: unknown, field: 'coatCoverage' | 'coatFaceCoverage' | 'coatBodyCoverage' | 'coatDetail') => {
      await desktopReady;
      const draft = readDesktopAppearance(config);
      if (draft.frame !== 'CAT') return [];
      const layers = editableCoatLayers(draft, custom);
      const choices = { coatCoverage: layers?.coverage, coatFaceCoverage: layers?.faceCoverage,
        coatBodyCoverage: layers?.bodyCoverage, coatDetail: layers?.detail };
      const options = choices[field];
      if (!options) return [];
      const thumbnail = thumbnailRenderer();
      const crops: Record<typeof field, ThumbnailCrop> = {
        coatCoverage: 'portrait', coatDetail: 'portrait',
        coatFaceCoverage: 'coat-head', coatBodyCoverage: 'coat-body',
      };
      const presets = field === 'coatCoverage' ? layers?.coveragePresets ?? [] : [];
      const preservesFace = field === 'coatCoverage' && layers?.bodyOnlyPresets === true;
      // Stock tortoiseshell has no pale fur. A saved whole-cat preset can
      // still add pale fur, so in that case inheritance and no base stay separate.
      const noBaseByField: Partial<Record<typeof field, string>> = {
        coatFaceCoverage: 'face-none', coatBodyCoverage: 'body-none',
      };
      const nativeNoBase = draft.palette === 'CC10' && (!draft.coatCoverage || draft.coatCoverage === 'native')
        ? noBaseByField[field]
        : undefined;
      const choicesWithPresets = [...options, ...presets].filter(choice => choice.id !== nativeNoBase);
      return choicesWithPresets.map(choice => {
        const { id } = choice;
        const selectionAlias = id === 'native' ? nativeNoBase : undefined;
        const config = { ...draft, [field]: id };
        if (id === 'native') delete config[field];
        if (field === 'coatCoverage') {
          if (!preservesFace) delete config.coatFaceCoverage;
          delete config.coatBodyCoverage;
        }
        const coveragePreset = presets.find(preset => preset.id === id);
        if (coveragePreset) {
          delete config.coatCoverage;
          if (!preservesFace) config.coatFaceCoverage = coveragePreset.faceCoverage;
          config.coatBodyCoverage = coveragePreset.bodyCoverage;
        }
        return { id, name: selectionAlias ? '无底色' : choice.name, secondary: choice.secondary, preservesFace, selectionAlias,
          faceCoverage: coveragePreset?.faceCoverage, bodyCoverage: coveragePreset?.bodyCoverage,
          png: thumbnail(readDesktopAppearance(config), crops[field], custom) };
      });
    },
    markingCards: async (config: unknown, field: MarkingField) => {
      await desktopReady;
      const draft = readDesktopAppearance(config);
      if (draft.frame !== 'CAT' || !availableMarkingFields(draft).includes(field)) return;
      const thumbnail = thumbnailRenderer();
      const options = editableCoatLayers(draft, custom);
      const legacy = coatLayerOptions(catPresets.preset_cat_orange)?.detail.find(option => option.id === draft.coatDetail);
      // Existing pre-layer markings and photo/archived source art are not
      // convertible to region overlays without repainting their lower layers.
      if (!options || !supportsLayeredMarkings(catArtVersionForCustomization(custom))) {
        return { field, cards: [{ id: 'current', name: '当前花纹', png: thumbnail(draft, field, custom) }],
          note: '这套外观保留当前花纹。' };
      }
      if (!supportsMarkingField(draft, field)) {
        return { field, cards: [{ id: 'current', name: '当前花纹', png: thumbnail(draft, field, custom) }],
          note: '预览保留当前尾纹。局部换纹适用于品种原尾。' };
      }
      const authoredBody = draft.palette === 'CC12' && field === 'bodyMark';
      const key = authoredBody ? 'coatDetail' : field;
      const choices = authoredBody ? options.detail.slice(1) : markingChoices[field];
      const original = { ...draft };
      delete original[key];
      const originalPNG = thumbnail(original, field, custom);
      const legacyBody = field === 'bodyMark' && draft.palette === 'CC01' && legacy && legacy.id !== 'native';
      const cards = [{ id: 'native', name: legacyBody ? legacy.name : '品种原纹', png: originalPNG }];
      const displayed = new Set([originalPNG]);
      for (const { id, name } of choices) {
        const png = thumbnail({ ...original, [key]: id }, field, custom);
        if (displayed.has(png)) continue;
        cards.push({ id, name, png });
        displayed.add(png);
      }
      const note = legacyBody ? '保留来自旧外观的花纹方案。'
        : cards.length === 1 ? '当前搭配只显示品种原纹。' : undefined;
      return { field: key, cards, note };
    },
    catalog: () => ({
      coatCards: catCoatCards,
      workbenchCoatCards,
      markingRegionsByPalette: Object.fromEntries((Object.keys(catOptions.palette) as CatConfig['palette'][]).map(
        palette => [palette, availableMarkingFields({ palette })],
      )),
      nativePaleInCoatDistribution,
      calicoLegacyCoverageNames: Object.fromEntries((coatLayerOptions(catPresets.preset_cat_calico)?.coverage ?? [])
        .filter(choice => choice.secondary).map(({ id, name }) => [id, name])),
      coatBaseColorsByPalette: Object.fromEntries(Object.entries(nativeBaseSwatches).map(([palette, native]) => [palette, [
        { id: 'native', name: '品种原色', colors: [native] },
        ...Object.entries(coatBaseColors).map(([id, { name, hex }]) => ({ id, name, colors: [hex] })),
      ]])),
      photoEarMarks: Object.fromEntries(catPhotoEarSides.map(side => [side,
        Object.entries(catPhotoParts).flatMap(([id, part]) => 'side' in part && part.side === side ? [{
          id, name: (part.placement === 'crown' ? '靠头顶' : '靠外缘') + ' · '
            + { tip: '耳尖', middle: '半耳', root: '到耳根' }[part.coverage],
        }] : []),
      ])),
      photoEarPigments: catPhotoEarPigments.map(id => ({
        id, name: { dark: '深色', orange: '橘色', brown: '棕色', gray: '灰色', white: '白色' }[id],
      })),
      furPatchPresets: furPatchPresets.map(({ shapes, ...preset }) => ({ ...preset, shapes: shapes.map(({ id, name }) => ({ id, name })) })),
      furPatchBounds, furPatchDimensions, furPatchLimit,
      fieldsByFrame: {
        M1: fields(options), CAT: fields(catOptions), CAT_ORANGE: fields(orangeCatOptions),
      },
      presets: Object.entries(allPresets).map(([id, config]) => ({
        id, name: config.name, frame: config.frame,
        ...(config.frame === 'CAT' ? {
          palette: config.palette,
          colors: config.coat === 'native' ? catPaletteColors(config.palette) : catCoatColors(config.coat),
          naturalSwatches: catNaturalSwatches(config),
        } : {}),
      })),
    }),
    preset: (id: keyof typeof allPresets) => {
      const preset = allPresets[id];
      return preset?.frame === 'CAT' ? readPetConfig(preset) : preset;
    },
    normalize: readDesktopAppearance,
    coatEditorMode: (config: PetConfig) => {
      const layers = config.frame === 'CAT' ? editableCoatLayers(config, custom) : undefined;
      return layers ? layers.faceCoverage ? 'local' : layers.bodyCoverage ? 'body' : 'whole' : 'flowers';
    },
    supportsCoatBaseColor: (config: PetConfig) => config.frame === 'CAT' && supportsCoatBaseColor(config, custom),
    appearanceFromPhoto: appearanceFromCatPhoto,
    appearanceFromPhotos: appearanceFromCatPhotoViews,
    gaze: (x: number, y: number) => setGaze({
      x: Math.max(horizontalGazeRange.min, Math.min(horizontalGazeRange.max, Math.round(x))),
      y: Math.max(-2, Math.min(1, Math.round(y))),
    }),
    trackPointer: (x: number, y: number) => setGaze({
      x: Math.max(-pointerGazeLimit, Math.min(pointerGazeLimit, Math.round(x))),
      y: Math.max(-pointerGazeLimit, Math.min(pointerGazeLimit, Math.round(y))),
      space: 'pointer',
    }),
    preview: (config: unknown, requested: Action | 'typing-gentle' | 'typing-fast' | 'listening' | CatFileAction, freeze = false) => {
      const fileAction = requested === 'shredder' || requested === 'zip' || requested === 'convert' ? requested : undefined;
      const action = requested === 'typing-gentle' || requested === 'typing-fast' ? 'typing'
        : requested === 'listening' || requested === 'shredder' || requested === 'zip' || requested === 'convert' ? 'sit' : requested;
      if (!Object.hasOwn(actions, action)) throw Error('未知动作');
      const appearance = readDesktopAppearance(config);
      const typingMode = requested === 'typing' ? 'frenzy' : requested === 'typing-fast' ? 'fast' : 'gentle';
      const started = performance.now();
      const frenzyStarted = appearance.frame === 'CAT' && typingMode === 'frenzy' ? preview?.frenzyStarted ?? started : undefined;
      const listening = appearance.frame === 'CAT' && requested === 'listening';
      preview = { config: appearance, action, listening, fileAction: appearance.frame === 'CAT' ? fileAction : undefined,
        typingMode, started, frenzyStarted, freeze: requested === 'sit' && freeze };
      // A still appearance should update even while WebKit defers its animation callbacks.
      if (requested === 'sit') paintDesktopFrame?.(started);
      return appearance.frame === 'CAT' && editableCoatLayers(appearance, custom) !== undefined;
    },
    previewSnapshot: async (photoResult = false, forEditor = false) => {
      await desktopReady;
      // Read the frame after the preview loop has drawn any pending appearance changes.
      await new Promise<void>(resolve => requestAnimationFrame(() => resolve()));
      if (canvas.title) throw Error(canvas.title);
      const body = visibleSource ? catBodyEditFrame(visibleSource, visibleCustom) : undefined;
      const snapshot = body?.canvas ?? canvas;
      if (snapshot.title) throw Error(snapshot.title);
      if (photoResult && body?.custom && body.custom.ink?.scope !== 'photo-fur') {
        throw Error('照片结果仍在加载，请重新打开编辑器');
      }
      let source: CatEditSource | CatInkSource | undefined = body?.source;
      if (body?.custom) {
        source = { ...body.source, pixelEdits: seedCatInkForEditor(snapshot, body.source, body.custom) };
      } else if (body && photoResult) {
        source = { ...body.source, pixelEdits: { version: 1, scope: 'photo-fur', parts: {} } };
      }
      const restricted = source && 'pixelEdits' in source && source.pixelEdits.scope === 'photo-fur' ? source : undefined;
      const side = catEditorSide(source);
      const image = source ? catEditorImage(snapshot, side) : snapshot;
      return { png: image.toDataURL('image/png'), source: source ?? null,
        ...(forEditor && restricted ? photoFurEditorData(restricted, side) : {}) };
    },
    exportPreviewPNG: async (catBodyOnly = false) => {
      await desktopReady;
      await new Promise<void>(resolve => requestAnimationFrame(() => resolve()));
      if (canvas.title) throw Error(canvas.title);
      const body = catBodyOnly && visibleSource ? catBodyEditFrame(visibleSource, visibleCustom) : undefined;
      return catEditorImage(body?.canvas ?? canvas, catEditorSide(body?.source ?? visibleSource)).toDataURL('image/png');
    },
    savePixelEdits: saveCatInk,
    setCustom: async (png: string | null, reference: unknown = null) => {
      const request = ++customRequest;
      const structured = prepareStructuredCatCustomization(reference);
      if (structured?.ink) {
        custom = structured;
        motion.setCustom(custom);
        return { ...custom.source, pixelEdits: structured.ink };
      }
      if (png === null) {
        custom = undefined;
        motion.setCustom(undefined);
        return;
      }
      const artVersion = readCatEditSource(reference)?.artVersion;
      const prepareSource = artVersion === 'pixel80' ? prepareFirstPixel80Assets
        : artVersion ? prepareCatAssets : prepareLegacyCatAssets;
      await Promise.all([desktopReady, prepareSource()]);
      const image = new Image();
      image.src = png;
      await image.decode();
      if (request !== customRequest) return;
      custom = prepareCatCustomization(image, reference, preview?.config ?? configured);
      motion.setCustom(custom);
      return custom.source;
    },
    configure: (config: unknown) => {
      configured = readDesktopAppearance(config);
      motion.setConfig(configured);
    },
    beginDrag: () => motion.beginDrag(),
    drag: (dx: number, elapsed?: number) => motion.drag(dx, elapsed),
    release: () => motion.release(),
    setListening: (active: boolean) => motion.setListening(active),
    setFocusTyping: (active: boolean) => motion.setFocusTyping(active),
    canPlayPetLoveAt,
    hasVisiblePixelAt,
    playPetLoveAt: (first: [number, number], second: [number, number]) =>
      canPlayPetLoveAt(first, second) ? motion.playPetLove() : 0,
    playPetLove: () => preview ? 0 : motion.playPetLove(),
    cancelPetLove: () => motion.cancelPetLove(),
    playFileAction: async (kind: CatFileAction) => {
      await desktopReady;
      return motion.playFileAction(kind);
    },
    setEdge: (edge: CatEdge | null) => motion.setEdge(edge),
    key: () => motion.key(),
    stopTyping: () => motion.stopTyping(),
  },
});

void desktopReady.then(() => {
  let previous = -1;
  let previousHeat: number | undefined;
  let previousPreview = preview;
  let previousGaze = gaze;
  let previousCustom = custom;
  paintDesktopFrame = (now: number) => {
    if (preview) {
      const config = preview.config;
      const isCatWalk = config.frame === 'CAT' && (preview.action === 'left' || preview.action === 'right');
      const interval = isCatWalk ? 165 : preview.action === 'typing'
        ? (config.frame === 'CAT' ? catTypingFrameDuration(preview.typingMode) : 145) : 90;
      const elapsed = Math.max(0, now - preview.started);
      const fileActionFrame = preview.fileAction ? catFileActionFrameAt(preview.fileAction, elapsed) : undefined;
      const frame = preview.fileAction ? (fileActionFrame ?? -1) : preview.freeze ? 0 : preview.listening ? catListeningFrameAt(elapsed)
        : Math.floor(elapsed / interval) % frameCount(config, preview.action);
      const frenzyHeatFrame = preview.frenzyStarted === undefined ? undefined : frenzyHeatFrameAt(now - preview.frenzyStarted);
      if (frame !== previous || frenzyHeatFrame !== previousHeat || previousPreview !== preview || previousGaze !== gaze || previousCustom !== custom) {
        const stretch = isCatWalk ? Math.sin(frame * Math.PI / 2) * (preview.action === 'left' ? -1 : 1) : 0;
        const action = isCatWalk ? 'sit' : preview.action;
        const renderedFrame = isCatWalk || preview.listening || preview.fileAction ? 0 : frame;
        const artVersion = pixel80Art ? catArtVersionForCustomization(custom) : undefined;
        render(canvas, config, action, renderedFrame, gaze, {
          approvedStockIdle: !isCatWalk, artVersion,
          typingMode: preview.typingMode, typingAnimation: currentTypingAnimation, frenzyHeatFrame, laptopVersion: 'clean', outlineVersion: 'adaptive', stretch, custom,
          listeningFrame: preview.listening ? frame : undefined,
          fileAction: preview.fileAction && fileActionFrame !== undefined ? {kind: preview.fileAction, frame: fileActionFrame} : undefined,
        });
        const replacementMarkings = config.frame === 'CAT' && custom?.ink ? replacementMarkingFields(config, custom.source) : [];
        visibleSource = config.frame === 'CAT' && (action === 'sit' || action === 'typing')
          ? { config, action, frame: renderedFrame, gaze,
            artVersion, typingMode: preview.typingMode, frenzyHeatFrame,
            ...(replacementMarkings.length ? { replacementMarkings } : {}),
            typingAnimation: currentTypingAnimation, laptopVersion: 'clean', outlineVersion: 'adaptive', typingInkVersion: currentTypingInkVersion, typingMouthVersion: 'shared',
            typingLayout: 'aligned', tailArtVersion: 'clean', earLayout: 'shared', markingLayout: catMarkingLayout(config.pattern),
            furPatternColors: currentFurPatternColors, legacyNoseOutline: false }
          : undefined;
        visibleCustom = custom;
        previous = frame;
        previousHeat = frenzyHeatFrame;
        previousPreview = preview;
        previousGaze = gaze;
        previousCustom = custom;
      }
    } else {
      motion.tick(now);
    }
  };
  function tick(now: number) {
    paintDesktopFrame?.(now);
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
});
