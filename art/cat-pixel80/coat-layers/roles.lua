return {
  { id = "black",
    layers = { "front-cuff-transition" },
    donors = {
      [0x012040] = 4832, [0x014040] = 4843, -- main fur, (32, 60) and (43, 60)
      [0x022040] = 4827, [0x024040] = 4848, -- middle fur, (27, 60) and (48, 60)
      [0x032040] = 4830, [0x034040] = 4845, -- deep fur, (30, 60) and (45, 60)
    },
  },
  { id = "orange",
    layers = { "small-bib", "high-socks", "soft-tabby", "fine-tabby" },
    donors = {
      [0xf2ad6c] = 500, -- (20, 6)
      [0xf4ad6a] = 534, -- (54, 6)
      [0xdd8651] = 928, -- (48, 11)
      [0xd07645] = 537, -- (57, 6)
      [0xfdfdfd] = 1946, -- (26, 24)
      [0xd3d0dc] = 4916, -- (36, 61)
      [0xe28e56] = 663, -- (23, 8)
    },
  },
  { id = "CC12",
    -- Last face-owned row by x range inclusive. The neck follows the
    -- underside of the jaw, with the center dipping between the shoulders.
    faceFloor = {
      {0, 19, 39}, {20, 22, 40}, {23, 24, 41}, {25, 26, 42},
      {27, 28, 43}, {29, 30, 44}, {31, 33, 45}, {34, 36, 46},
      {37, 40, 47}, {41, 43, 46}, {44, 46, 45}, {47, 48, 44},
      {49, 50, 43}, {51, 52, 42}, {53, 54, 41}, {55, 57, 40}, {58, 79, 39},
    },
    layers = { "low-white", "high-white", "round-shoulders", "staggered-flanks",
      "face-none", "face-chin", "face-muzzle", "face-wide", "face-left", "face-right", "face-mostly",
      "body-none", "body-bib", "body-bib-socks", "body-broad", "body-mostly", "neck-face", "neck-chest", "neck-join",
      "face-none-stock", "body-none-stock", "face-chin-stock-edge", "face-muzzle-stock-edge",
      "face-wide-stock-edge", "face-left-stock-edge", "face-right-stock-edge", "neck-chest-stock-edge",
      "chin-bib-socks-join", "no-base-neck-line", "face-mostly-right-ear-fur", "face-none-pale-jaw",
      "face-wide-stock-edge-clean-cheek", "face-right-stock-edge-clean-cheek", "body-bib-stock",
      "face-mostly-shared-crown" },
    donors = {
      [0xe1c3a6] = 533, -- (53, 6)
      [0xd7bea8] = 818, -- (18, 10)
      [0x63666f] = 1073, -- (33, 13)
      [0x60626a] = 497, -- (17, 6)
      [0x676a73] = 498, -- (18, 6)
      [0xfffaf3] = 1398, -- (38, 17)
      [0xf7f3ee] = 2380, -- (60, 29)
      [0xedebe9] = 3097, -- (57, 38)
      [0xf4d3b1] = 4140, -- (60, 51)
      [0x838088] = 3460, -- (20, 43)
    },
  },
  { id = "siamese",
    layers = { "light-points", "wide-points" },
    donors = {
      [0xfdf3e1] = 994, -- (34, 12)
      [0xf8e9d2] = 1148, -- (28, 14)
      [0xedd7bb] = 993, -- (33, 12)
      [0xe8ccad] = 1383, -- (23, 17)
      [0xb98d6b] = 1147, -- (27, 14)
      [0x946c51] = 3901, -- (61, 48)
      [0x6e472c] = 497, -- (17, 6)
      [0x583620] = 533, -- (53, 6)
    },
  },
}
