local source, target = assert(app.params.source), assert(app.params.target)
local names = {
 ["head.fur"]=true, ["head.forehead"]=true, ["head.cheek.left"]=true,
 ["head.cheek.right"]=true, ["head.coat"]=true, ["head.chin"]=true
}
for _,id in ipairs({"black","CC09","orange","british_blue","american_shorthair"}) do
 local sprite = app.open(app.fs.joinPath(source,id..".aseprite"))
 local head = Image(80,80,ColorMode.RGB)
 for _,group in ipairs(sprite.layers) do
  for _,layer in ipairs(group.layers or {}) do
   local cel=layer:cel(1)
   if names[layer.name] and cel then head:drawImage(cel.image,cel.position) end
  end
 end
 assert(head:saveAs(app.fs.joinPath(target,id..".png")))
 sprite:close()
end
