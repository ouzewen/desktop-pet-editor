-- Export authored shape pixels as runs of [start cell, length, palette donor].
local root = assert(app.params.root)
local design = dofile(app.fs.joinPath(root, "roles.lua"))
local out = assert(io.open(assert(app.params.output), "w"))
out:write("// Generated from art/cat-pixel80/coat-layers with export.lua.\n")
out:write("type MaskRun = readonly [start: number, length: number, donor: number];\n")
out:write("export const coatLayerMasks: Readonly<Record<string, Readonly<Record<string, readonly MaskRun[]>>>> = {\n")
local function code(c)
  return (app.pixelColor.rgbaR(c) << 16) | (app.pixelColor.rgbaG(c) << 8) | app.pixelColor.rgbaB(c)
end
for _, cat in ipairs(design) do
  local art = assert(app.open(app.fs.joinPath(root, cat.id .. ".aseprite")))
  assert(art.width == 80 and art.height == 80 and #art.frames == 1)
  local layers = {}
  for _, layer in ipairs(art.layers) do layers[layer.name] = layer end
  out:write(("  %s: {\n"):format(cat.id))
  for _, id in ipairs(cat.layers) do
    local cel = assert(layers[id]:cel(1))
    local image = Image(80, 80, ColorMode.RGB)
    image:drawImage(cel.image, cel.position)
    out:write(("    '%s': [\n"):format(id))
    for y = 0, 79 do
      local x = 0
      local runs = {}
      while x < 80 do
        local c = image:getPixel(x, y)
        if app.pixelColor.rgbaA(c) == 0 then
          x = x + 1
        else
          assert(app.pixelColor.rgbaA(c) == 255, id .. " uses partial alpha")
          local donor = assert(cat.donors[code(c)], id .. " uses an unregistered swatch")
          local endX = x + 1
          while endX < 80 and image:getPixel(endX, y) == c do endX = endX + 1 end
          table.insert(runs, ("[%d, %d, %d],"):format(y * 80 + x, endX - x, donor))
          x = endX
        end
      end
      if #runs > 0 then out:write("      " .. table.concat(runs, " ") .. "\n") end
    end
    out:write("    ],\n")
  end
  out:write("  },\n")
  art:close()
end
out:write("};\n")
for _, cat in ipairs(design) do
  if cat.faceFloor then
    local floor = {}
    for _, span in ipairs(cat.faceFloor) do
      for x = span[1], span[2] do floor[x+1] = span[3] end
    end
    assert(#floor == 80)
    assert(cat.id == "CC12")
    out:write("export const diluteCalicoFaceBottom = [" .. table.concat(floor, ", ") .. "] as const;\n")
  end
end
out:close()
