local M = {}
local extraTrees, customSections = {}, {}
local special = {
  guardrailpost = "post", eca_guardrailpost = "post_ec", utah_guardrailpost = "post_ec",
  hr_guardrailpost = "post_hr", hr_guardrail_endpost = "endpost",
  guardrail_support1 = "post_support", post_guardrail1 = "post_automation", post_guardrail2 = "post_automation2",
  guardrail_end = "end_city", guardrailendcap = "end_box",
  guardrail_bridge = "bridge", guardrail_bridge_old = "bridge",
  italy_guardrails_basic = "italy", italy_guardrails_basic_concrete = "italy_concrete",
  italy_guardrails_common_section = "italy_common", italy_guardrails_common_end = "italy_common_end",
  italy_guardrails_basic_end_ccw = "italy_end_l", italy_guardrails_basic_end_cw = "italy_end_r",
  italy_guardrails_highway_bridge_heavy = "bridge_heavy",
}
local separatePosts = {post = true, post_ec = true, post_hr = true, post_support = true,
  post_automation = true, post_automation2 = true, endpost = true}

local function baseName(value)
  local name = value:lower():gsub("\\", "/"):match("([^/]+)$") or ""
  return (name:gsub("%.[%a%d]+$", ""))
end

local function railName(value)
  local name = baseName(value)
  if special[name] then return special[name] end
  local terminal = name:match("^guardrail_endcap_([lr])$") or name:match("_guardrail_endcap_([lr])$")
  if terminal then return "end_" .. terminal end
  local n, color = name:match("^guardrail([12])_?(%a*)$")
  if not n then n, color = name:match("^[%w_]+_guardrail([12])_?(%a*)$") end
  if n and (color == "" or color == "red" or color == "blue" or color == "white") then
    return "w" .. n .. (color == "" and "" or "_" .. color)
  end
  if customSections[name] then return "w1" end
end

local function treeName(name, path)
  local shape = baseName(path)
  name = baseName(name)
  if extraTrees[name] or extraTrees[shape] then return "beech" end
  local label = (name .. "_" .. shape):gsub("([a-z])(%d)", "%1_%2"):gsub("[^%w]+", "_")
  local words = {}
  for token in label:gmatch("[a-z]+") do words[token] = true end

  -- A forest can also contain buildings, barriers, scenery and multi-tree meshes.
  if words.group or words.wall or words.wallblocker or words.blocker or words.backdrop or words.distant
    or words.filler or words.fallen or words.stump or words.chopped or words.branch
    or words.branches or words.log or words.fence or words.pole or words.powerpole or words.rock
    or words.boulder or words.billboard or words.texture or words.vine then return end
  if words.bush or words.bushes or words.winterbushes or words.generibush or words.shrub or words.shrubs then return "bush" end
  if words.aspen or words.birch or words.poplar or words.alder then return "aspen" end
  if words.pine or words.fir or words.douglasfir or words.spruce or words.redwood or words.bbz
    or words.cedar or words.cypress or words.juniper or words.larch or words.hemlock or words.sequoia then return "pine" end
  if words.tree or words.trees or words.oak or words.beech or words.maple or words.eucalyptus or words.willow
    or words.palm or words.fanpalm or words.coconutpalm or words.olive or words.scraggly or words.deserttree
    or words.acacia or words.baobab or words.mangrove or words.sapling or words.cherry or words.elm
    or words.banyan or words.ash or words.chestnut or words.apple or words.pear or words.cottonwood then return "beech" end
end


local defaults = {trees=true, rails=true, posts=false, bushes=false, adaptive=true, 
  treeStrength=100, treeMass=100, railStrength=100, railMass=100, 
  maxTrees=8, maxSections=16, radius=100, extraTrees="", customSections=""}
local limits = {maxTrees={4,16,1},maxSections={8,32,1},radius={40,155,5}}
function M.clean(input)
  local out={}
  for k,default in pairs(defaults) do
    local x=input[k]
    if type(x)~=type(default) then x=default end
    if type(x)=="number" then
      if x~=x then x=default end
      local range=limits[k] or {k:find("Mass") and 75 or 25,200,5}
      x=math.max(range[1],math.min(range[2],math.floor(x/range[3]+0.5)*range[3]))
    elseif type(x)=="string" then x=x:sub(1,512) end
    out[k]=x
  end
  return out
end

local function names(str)
  local result={}
  for part in str:gmatch("[^,;\r\n]+") do
    local name=baseName(part:match("^%s*(.-)%s*$"))
    if name~="" then result[name]=true end
  end
  return result
end
function M.init(settings)
  extraTrees,customSections=names(settings.extraTrees),names(settings.customSections)
end
local trees={pine="neiro_breakable_pine", fir="neiro_young_fir", tall="neiro_forest_pine",
  aspen="neiro_aspen", beech="neiro_beech", bush="neiro_leaf_bush"}
function M.identify(settings,name,path,scale)
  local rail=railName(name) or railName(path)
  if rail then
    if settings.rails and math.abs(scale-1)<=0.065 and (settings.posts or not separatePosts[rail]) then
      return rail,"rail"
    end
    return
  end
  if not settings.trees or scale<0.25 or scale>3.5 then return end
  local tree=treeName(name,path)
  if not tree or (tree=="bush" and not settings.bushes) then return end
  if tree=="pine" then
    local label=(name..path):lower()
    if scale<0.78 or label:find("small") then tree="fir"
    elseif scale>1.18 or label:find("large") or label:find("forest") then tree="tall" end
  end
  return tree,"tree"
end

-- Reserve compatible shapes first, then distribute spares by observed frequency.
-- A crowded stack of painted W-beams can borrow a plain W-beam of the same size class.
local densityRadius, densityHeight, resetSpare = 18, 4, 2
local bushCapacity, postCapacity, beamCapacity, railSpares = 12, 12, 22, 21

local function densityCell(x,y)
  return x..":"..y
end

local function nearbyPeak(cells,limit)
  local peak=0
  for _,cell in pairs(cells) do
    local neighbors={}
    for x=cell.x-1,cell.x+1 do
      for y=cell.y-1,cell.y+1 do
        local other=cells[densityCell(x,y)]
        if other then neighbors[#neighbors+1]=other.points end
      end
    end
    for _,p in ipairs(cell.points) do
      local count=0
      for _,points in ipairs(neighbors) do
        for _,q in ipairs(points) do
          local dx,dy=p.x-q.x,p.y-q.y
          if math.abs(p.z-q.z)<=densityHeight and dx*dx+dy*dy<=densityRadius*densityRadius then
            count=count+1
            if count>=limit then return count end
          end
        end
      end
      peak=math.max(peak,count)
    end
  end
  return peak
end

local function extendDensePools(specs,accepted,entries)
  local pools,diagnostics={},{}
  if not entries then return diagnostics end
  for _,spec in ipairs(specs) do
    local cap=spec.family=="w" and beamCapacity or
      (spec.family=="italy_common" or spec.family=="italy") and 13 or
      separatePosts[spec.key] and postCapacity or spec.key=="bush" and bushCapacity
    if cap then
      local pool=pools[spec.family]
      if not pool then
        pool={cap=cap,count=0,total=0,cells={},specs={}}
        pools[spec.family]=pool
      end
      pool.count=pool.count+spec.count
      pool.total=pool.total+spec.total
      pool.specs[#pool.specs+1]=spec
    end
  end
  for _,entry in ipairs(entries) do
    local spec=accepted[entry.key]
    local pool=spec and pools[spec.family]
    if pool and pool.count<math.min(pool.total,pool.cap) then
      local p=entry.position
      local x,y=math.floor(p.x/densityRadius),math.floor(p.y/densityRadius)
      local key=densityCell(x,y)
      local cell=pool.cells[key]
      if not cell then
        cell={x=x,y=y,points={}}
        pool.cells[key]=cell
      end
      cell.points[#cell.points+1]={x=p.x,y=p.y,z=p.z}
    end
  end
  for family,pool in pairs(pools) do
    local peak=nearbyPeak(pool.cells,pool.cap-resetSpare)
    local target=peak>=2 and math.min(pool.total,peak+resetSpare) or pool.count
    pool.missing=math.max(0,target-pool.count)
    diagnostics[family]={nearby=peak,added=0}
    if family=="bush" then
      pool.specs[1].count=pool.specs[1].count+pool.missing
      diagnostics[family].added=pool.missing
    end
  end
  -- Bound the extra rail models across maps with several dense, incompatible families.
  for i=1,railSpares do
    local chosen
    for family,pool in pairs(pools) do
      if family~="bush" and pool.missing>0 and
        (not chosen or pool.missing>pools[chosen].missing or pool.missing==pools[chosen].missing and family<chosen) then
        chosen=family
      end
    end
    if not chosen then break end
    local pool=pools[chosen]
    local best,bid=nil,-1
    for _,spec in ipairs(pool.specs) do
      local weight=math.sqrt(spec.total)/(spec.count+1)
      if spec.count<spec.total and weight>bid then best,bid=spec,weight end
    end
    best.count=best.count+1
    pool.missing=pool.missing-1
    diagnostics[chosen].added=diagnostics[chosen].added+1
  end
  return diagnostics
end

function M.plan(hist,settings,entries)
  local specs,accepted={},{}
  for _,kind in ipairs({"tree","rail"}) do
    local list={}
    local bush
    for key,count in pairs(hist[kind]) do
      local family=key
      if kind=="tree" and key~="bush" then family="trunk"
      elseif key:match("^w[12]") then family="w"
      elseif key=="italy_concrete" then family="italy" end
      local spec={kind=kind,key=key,family=family,total=count,count=0,
        model=trees[key] or "neiro_road_guardrail",
        config=(trees[key] or key=="w1") and "standard" or key}
      list[#list+1]=spec
      if key=="bush" then bush=spec end
    end
    table.sort(list,function(a,b)
      if a.total==b.total then return a.key<b.key end
      return a.total>b.total
    end)
    local limit=kind=="tree" and settings.maxTrees or settings.maxSections
    for i=1,limit do
      local best,bid=nil,-1
      for _,spec in ipairs(list) do
        if spec.count<spec.total then
          local weight=spec.count==0 and math.huge or math.sqrt(spec.total)/(spec.count+1)
          if weight>bid then best,bid=spec,weight end
        end
      end
      if not best then break end
      if best.count==0 then
        specs[#specs+1]=best
        accepted[best.key]=best
      end
      best.count=best.count+1
    end
    -- Bushes cannot borrow trunk models. Top up their pool without taking slots from trees.
    if bush then
      if bush.count==0 then
        specs[#specs+1]=bush
        accepted[bush.key]=bush
      end
      bush.count=math.max(bush.count,math.min(4,bush.total))
    end
  end
  return specs,accepted,extendDensePools(specs,accepted,entries)
end
return M
