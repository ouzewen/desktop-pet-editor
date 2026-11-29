-- Export each artist-editable layer at sprite coordinates, without flattening.
local sprite = app.open(assert(app.params.source))
local target = assert(app.params.target)
for _, layer in ipairs(sprite.layers) do
  if layer.name:match("^face%-cow%-") then
    local cel = assert(layer:cel(1), layer.name)
    local image = Image(sprite.width,sprite.height,ColorMode.RGB)
    image:drawImage(cel.image,cel.position)
    assert(image:saveAs(app.fs.joinPath(target,layer.name..".png")))
  end
end
