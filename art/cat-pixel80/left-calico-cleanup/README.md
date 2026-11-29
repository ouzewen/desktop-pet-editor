# 三花系画面左侧局部净底

分层稿 `left-calico-cleanup.aseprite` 按品种分参考、耳根和脸颊。每处透明色稿记录需要替换的 80×80 像素，锁定的 `.donor` 层用 R/G 通道记录从同一张工作画布取色的 x/y。原色取邻近毛色，换色取同一格经现有配方换过的颜色。改动边界以透明色稿为准。耳形、内耳、主花斑、眼鼻嘴和胡须独立叠放。

从仓库根目录重导出语义遮罩：

```sh
aseprite -b art/cat-pixel80/left-calico-cleanup/left-calico-cleanup.aseprite \
  -script-param output="$PWD/src/cat-left-calico-cleanup.ts" \
  -script art/cat-pixel80/left-calico-cleanup/export.lua
```

渲染从 `pixel80-v50` 使用净底。旧组件 PNG 和旧分层保留为历史画布参考，旧 `pixel80-v49` 仍按原像素回读。净底在自由像素笔迹之前合成。

从 `pixel80-v51` 叠加 `.specks` 层。淡三花的 `.specks-shoulder` 只处理无底色身体、小胸斑里确实孤立的像素，`.specks-high-white` 只处理身体沿用整猫多白时的右侧残点。已选局部花色和结构图层优先，历史 v49、v50 仍按各自版本回读。
