-- Trunk centres in model-local metres. Only known tree clusters use these
-- layouts. Generic forest walls, hedges and stumps keep their map collision.
local M={}
local layouts={
  tree_douglasfir_group={"tree_douglasfir_large_a","tall",
    {-4.47,1.38},{-2.98,-0.19},{-1.70,-2.56},{0,2.86},{1.55,-0.18},{3.80,-1.03}},
  tree_douglasfir_group_low={"tree_douglasfir_large_a","tall",
    {4.61,1.97},{2.36,-2.12},{-4.11,-2.09},{0.17,2.98}},
  tree_beech_forest_group={"tree_beech_forest_a","beech",
    {-2.50,-0.13},{0.03,-0.09},{2.97,-0.17},{0.83,-2.58},{0,2.30},{0,4.08}},
  tree_oak_forest_group={"tree_oak_forest_a","beech",{-3.51,0.13},{0.17,-3.81},{2.41,0.10}},
  tree_aspen_forest_group={"tree_aspen_forest_a","aspen",
    {0,-0.01},{0.52,-1.15},{1.63,0.06},{0.44,0.29},{-1.46,1.05},{-1.67,-0.95}},
  tree_aspen_wall={"tree_aspen_small_a","aspen",
    {-0.05,-0.11},{-1.24,-0.03},{-3.33,-0.04},{-4.97,0.08},{0.84,0.07},{1.95,0.06},{4.91,0.35},{3.28,-0.10},{-1.85,-0.03}},
}
local singles={tree_aspen_blocker_a="aspen",tree_oak_blocker_a="beech",tree_beech_blocker_a="beech",
  tree_aspen_small_low_group="aspen"}
function M.identify(name,path)
  local base=path:lower():match("([^/\\]+)%.dae$") or ""
  if base~=name:lower() then return end
  local layout=layouts[base]
  if layout then return layout[2],layout end
  return singles[base]
end

-- Keep the original grouped visual until the very first trunk needs physics.
-- At that point its siblings stay visible via the level's own single tree assets.
local function addSibling(r)
  local parent=r.parent
  local transform=parent.original:getTransform() * MatrixF(true)
  transform:setColumn(3,r.position)
  r.standin=assert(parent.forest:createNewItem(parent.single,transform,parent.scale),"Missing sibling")
end
local function removeSibling(r)
  if r.standin then
    r.parent.forest:removeItem(r.standin)
    r.standin=nil
  end
end

function M.show(r,visible)
  local parent=r.parent
  local forest=parent.forest
  if visible then
    parent.active=parent.active-1
    if parent.active==0 then
      for _,other in ipairs(parent.children) do removeSibling(other) end
      forest:addItem(parent.visual)
      parent.hidden=false
    else addSibling(r) end
  else
    if parent.active==0 then
      forest:removeItem(parent.visual)
      parent.hidden=true
      for _,other in ipairs(parent.children) do
        if other~=r then addSibling(other) end
      end
    else removeSibling(r) end
    parent.active=parent.active+1
  end
end

function M.restore(parent)
  for _,r in ipairs(parent.children) do removeSibling(r) end
  if not parent.hidden then parent.forest:removeItem(parent.visual) end
  parent.forest:addItem(parent.original)
end

function M.expand(parent,index,stats)
  parent.active,parent.children=0,{}
  for i=3,#parent.layout do
    local offset=parent.layout[i]
    local point=parent.position+parent.rotation*vec3(offset[1]*parent.scale,offset[2]*parent.scale,0)
    local r={parent=parent,position=point,rotation=parent.rotation,kind="tree",
      key=parent.key,family=parent.family,index=parent.index*16+i}
    parent.children[#parent.children+1]=r
    index(r)
    stats.tree=stats.tree+1
    stats.clusterTrunks=stats.clusterTrunks+1
  end
  stats.clusters=stats.clusters+1
end
return M
