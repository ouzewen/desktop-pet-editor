# 奶牛猫式脸部底色试稿

基准为正式构建 247、提交 `0c995bc`。三款共用一个可编辑的 80×80 Aseprite 源稿。三个图层分别使用两种角色色，白色是浅毛主色，灰色是下颌浅影。最底层为隐藏且锁定的黑猫待机参照。每次单独显示一个候选图层。

| 分布 | 图层和透明 PNG 的名称 | 主要位置 |
| --- | --- | --- |
| 口鼻浅底 | `face-cow-muzzle` | 由鼻尖高度向外收出圆弧，浅口鼻与下巴连片 |
| 八字开脸 | `face-cow-blaze` | 额心窄开口朝下展开，接下颊与下巴 |
| 近全浅底 | `face-cow-cap` | 头脸多为浅毛，留偏画面右侧的帽斑和两侧颊斑 |

LibTV「素材调用」画布 [参考原图节点](https://www.liblib.tv/canvas?spaceId=15852919&projectId=2fee3cce1dc5444cb8ac4669fa9acd70) 为 `i-ru9vU3vHL0`，引用固定橘猫 `i-K11UEDqGm2`。Seedream 5.5，一张 3136×1344 三格图，任务 `20261128235303655624966`。原图 SHA-256 为 `b02acfbeb9890d945c93630645b100af61f24d3ac17aa33a1c98310e3e725218`。参考近全款的亮毛延到耳侧且覆盖身体，试稿把浅毛止于现役头脸范围，保留原耳、躯干及固定五官。

## 导出和复验

在仓库根目录执行。将参考图存为 `output/cow-face/libtv-original.png`。原色待机由原生 `frame-review` 工具从构建 247 的 Resources 读取，使用现成的非持久化 WKWebView。

```sh
review=output/cow-face
art=art/cat-pixel80/cow-face-review
recipes=art/cat-pixel80/component-recipes84
mkdir -p "$review/base" "$review/head"
frame-review "/Applications/桌宠.app/Contents/Resources" "$PWD/$review/base" "$PWD/$art/capture-idle.js"
aseprite -b -script-param source="$PWD/$recipes" -script-param target="$PWD/$review/head" -script "$art/extract-head.lua"
aseprite -b -script-param source="$PWD/$art/cow-face.aseprite" -script-param target="$PWD/$art" -script "$art/export.lua"
python3 "$art/review.py" "$review" > "$review/验证.json"
```

试装先用已登记的头毛源图层限定可覆盖区，再保护语义描边、耳朵、眼鼻嘴及 B3 胡须。遮罩本身连续，可在眼层下面使用。输出包括五品种各三款以及白猫浅蓝组三款。所有试装为 80×80、23–30 色、原透明轮廓一致，头毛允许区以外逐格一致，身体从 y44 起逐格一致。源稿和试装仅用于视觉评审。

## 工作台运行接入

`runtime-export.lua` 将同一份 Aseprite 三层和五份品种配方中的头毛交集导出为 `src/coat-layers/cow-face.generated.ts`。导出核对五个品种在相关像素上的头部归属一致。工作台卡片和实时预览通过现有 `coatFaceCoverage` 读取三款。按选定底色分配浅毛和下颌浅影。实时合成还保护现役描边、内外耳、五官和胡须，用同样的毛色补眼睛和嘴的动作背板。

```sh
aseprite -b -script-param source="$PWD/$art/cow-face.aseprite" \
  -script-param recipes="$PWD/$recipes" \
  -script-param output="$PWD/src/coat-layers/cow-face.generated.ts" \
  -script "$art/runtime-export.lua"
```

三款使用新增的 ID，既有 ID 和底稿版本沿用原语义。此改动无需重新解释已保存的笔迹；不带新增 ID 的外观复用原图。纯白猫可独立改脸和身体，选整猫页上的身体预设时沿用已选脸部。
