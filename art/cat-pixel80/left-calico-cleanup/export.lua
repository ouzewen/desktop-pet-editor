local sprite = assert(app.activeSprite)
assert(sprite.width == 80 and sprite.height == 80 and #sprite.frames == 1)
local out = assert(io.open(assert(app.params.output), "w"))
out:write("// Generated from left-calico-cleanup.aseprite by export.lua.\n")
out:write("export const leftCalicoCleanup = {\n")
local layers = {}
for _, layer in ipairs(sprite.layers) do layers[layer.name] = layer end
local function layerImage(name)
  local cel = assert(layers[name]:cel(1))
  local img = Image(80, 80, ColorMode.RGB)
  img:drawImage(cel.image, cel.position)
  return img
end
local function writeCells(id, areas)
  local reference = layerImage(id .. ".reference")
  for _, area in ipairs(areas) do
    local layer = id .. "." .. area
    local art, donors = layerImage(layer), layerImage(layer .. ".donor")
    for p in donors:pixels() do
      local a, c = art:getPixel(p.x,p.y), p()
      if app.pixelColor.rgbaA(c) > 0 then
        local x, y = app.pixelColor.rgbaR(c), app.pixelColor.rgbaG(c)
        assert(x < 80 and y < 80 and a == reference:getPixel(x,y), layer)
        out:write(("    [%d, %d, %d, %d],\n"):format(p.x, p.y, x, y))
      else
        assert(app.pixelColor.rgbaA(a) == 0, layer)
      end
    end
  end
end
for _, id in ipairs({"CC12", "calico", "CC10"}) do
  out:write(("  %s: [\n"):format(id))
  writeCells(id, {"ear", "cheek"})
  out:write("  ],\n")
end
out:write("} as const;\n\nexport const calicoSpeckCleanup = {\n")
for _, id in ipairs({"CC12", "calico", "CC10"}) do
  out:write(("  %s: [\n"):format(id))
  writeCells(id, {"specks"})
  out:write("  ],\n")
end
out:write("} as const;\n\nexport const calicoCoverageSpeckCleanup = {\n  shoulder: [\n")
writeCells("CC12", {"specks-shoulder"})
out:write("  ],\n  highWhite: [\n")
writeCells("CC12", {"specks-high-white"})
out:write("  ],\n} as const;\n")
out:close()
