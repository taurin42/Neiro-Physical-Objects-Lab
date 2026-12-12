local M = {}
local clusters = require("neiroLab/clusters")
local catalog = require("neiroLab/catalog")
local impact = require("neiroLab/impactPath")
local tag, file = "neiroLab", "/settings/neiroLab.json"
local options, running, mode = nil, nil, "idle"
local stats, props, ids, groups, records, visuals, grid = {}, {}, {}, {}, {}, {}, {}
local elapsed, frame, average = 0, 0, 0.02
local candidates, scanBox = {}, Box3F()
local cellSize = 24
local halfTurn = quat(0,0,1,0)
local identity = quat(0,0,0,1)
local visualFields = {"shapeFile", "radius", "windScale", "trunkBendScale", "branchAmp", "detailAmp",
  "detailFreq", "rigidity", "tightnessCoefficient", "mass", "dampingCoefficient", "annotation", "mode"}

function M.getSettings()
  if not options then
    local saved=jsonReadFile(file)
    options=catalog.clean(type(saved)=="table" and saved or {})
  end
  return shallowcopy(options)
end

function M.applySettings(values)
  if type(values)~="table" then return false end
  local clean=catalog.clean(values)
  if jsonWriteFile(file,clean,true)==false then return false end
  local saved=jsonReadFile(file)
  if type(saved)~="table" then return false end
  for k,v in pairs(clean) do if saved[k]~=v then return false end end
  options=clean
  return true
end
function M.resetSettings() return M.applySettings({}) end

local function cellKey(x, y)
  return x .. ":" .. y
end

local function index(record)
  local key = cellKey(math.floor(record.position.x / cellSize), math.floor(record.position.y / cellSize))
  local cell = grid[key]
  if not cell then
    cell = {}
    grid[key] = cell
  end
  cell[#cell + 1] = record
end

local function getVisual(asset)
  local assetId = asset:getId()
  if visuals[assetId] then return visuals[assetId] end
  local visual = assert(worldEditorCppApi.createObject("ForestItemData"), "Cannot create a visual Forest type")
  visuals[assetId] = visual
  visual:registerObject("")
  local dataBlockGroup = scenetree.findObject("dataBlockGroup")
  if dataBlockGroup then dataBlockGroup:addObject(visual) end
  local name = "NeiroLabVisual_" .. tostring(assetId)
  visual:setName(name)
  visual:setInternalName(name)
  Sim.getDataBlockSet():addObject(visual)
  for _, field in ipairs(visualFields) do
    local value = asset:getField(field, 0)
    if value ~= nil and tostring(value) ~= "" then visual:setField(field, 0, tostring(value)) end
  end
  visual:setField("collidable", 0, "0")
  local collision = tostring(visual:getField("collidable", 0)):lower()
  assert(collision == "0" or collision == "false", "Visual Forest type has collision")
  return visual
end


local function inventory()
  local hist, entries, types = {tree={},rail={}}, {}, {}
  local singles={}
  local function add(o,forest,asset,key,kind,sx,sy,sz,layout)
    if not key then return end
    local mat=o:getTransform()
    local q=mat:toQuatF()
    local r={position=o:getPosition(), rotation=quat(q.x,q.y,q.z,q.w), key=key, kind=kind,
      forest=forest, asset=asset, original=o, index=#entries+1,layout=layout,scale=sx}
    if not forest then
      r.staticId=o:getID()
      r.collision=o:getField("collisionType",0)
      if not r.collision or r.collision=="" or r.collision=="None" then return end
    end
    if kind=="rail" then r.bounds=impact.railBounds(o,sx,sy,sz) end
    entries[#entries+1]=r
    hist[kind][key]=(hist[kind][key] or 0)+(layout and #layout-2 or 1)
  end
  for _,name in ipairs(scenetree.findClassObjects("Forest") or {}) do
    local forest=scenetree.findObject(name):getData()
    for _,o in ipairs(forest:getItems()) do
      local a=o:getData()
      local id=a:getId()
      if types[id]==nil then
        local c=tostring(a:getField("collidable",0)):lower()
        local n,p=tostring(a:getInternalName() or ""),tostring(a:getShapeFile() or "")
        singles[n:lower()]=a
        local known,layout=clusters.identify(n,p)
        if not running.trees then known,layout=nil,nil end
        local solid=c~="false" and c~="0"
        types[id]=(solid and (known or catalog.identify(running,n,p,1))) and {n,p,known,layout} or false
      end
      local item=types[id]
      if item then
        local s=o:getScale()
        local key,kind=item[3],"tree"
        if not key then key,kind=catalog.identify(running,item[1],item[2],s) end
        if key and (kind~="tree" or (s>=0.25 and s<=3.5)) then
          add(o,forest,a,key,kind,s,s,s,item[4])
          if item[3] and not item[4] then stats.extraSingles=stats.extraSingles+1 end
        end
      end
    end
  end
  for _,name in ipairs(scenetree.findClassObjects("TSStatic") or {}) do
    local o=scenetree.findObject(name)
    if o and not o:isHidden() then
      local path=tostring(o:getField("shapeName",0) or "")
      local s=o:getScale()
      local key,kind=catalog.identify(running,"",path,s.x)
      if key and (kind=="tree" or (math.abs(s.y-1)<=0.065 and math.abs(s.z-1)<=0.065)) then
        add(o,nil,nil,key,kind,s.x,s.y,s.z)
      end
    end
  end
  for _,r in ipairs(entries) do
    if r.layout then r.source=singles[r.layout[1]] end
  end
  return entries,hist
end

local function prepareMap(entries,accepted)
  for _,r in ipairs(entries) do
    local spec=accepted[r.key]
    if spec and (not r.layout or r.source) then
      r.family=spec.family
      local o=r.original
      if r.forest then
        if r.layout then r.single=getVisual(r.source) end
        local a=getVisual(r.asset)
        local replacement=r.forest:updateItem(o:getKey(),r.position,a,o:getTransform(),o:getScale(),o:getUid())
        assert(replacement,"Cannot replace Forest item")
        r.visual=replacement
        records[#records+1]=r
        assert(replacement:getData():getId()==a:getId(),"Visual replacement failed")
      else
        records[#records+1]=r
        o:setField("collisionType",0,"None")
        assert(o:getField("collisionType",0)=="None","Static collision still present")
      end
      if r.layout then clusters.expand(r,index,stats)
      else
        stats[r.kind]=stats[r.kind]+1
        r.index=r.index*16
        index(r)
      end
    else
      stats.keptStatic=stats.keptStatic+1
    end
  end
end

local function place(prop, position, rotation)
  prop:setPositionRotation(position.x, position.y, position.z, rotation.x, rotation.y, rotation.z, rotation.w)
end

local function anchorFrame(slot, prop)
  local origin = prop:getNodePosition(slot.anchors[1])
  local x = (prop:getNodePosition(slot.anchors[2]) - origin):normalized()
  local z = x:cross(prop:getNodePosition(slot.anchors[3]) - origin):normalized()
  return origin, x, z:cross(x), z
end

local function nodeInFrame(prop, cid, origin, x, y, z)
  local offset = prop:getNodePosition(cid) - origin
  return vec3(offset:dot(x), offset:dot(y), offset:dot(z))
end


local function createProps(specs)
  for _,spec in ipairs(specs) do
    local pool=groups[spec.family] or {}
    groups[spec.family]=pool
    local pc=assert(jsonReadFile("/vehicles/"..spec.model.."/"..spec.config..".pc"))
    pc.vars={["$labStrength"]=running[spec.kind.."Strength"],["$labMass"]=running[spec.kind.."Mass"]}
    if spec.reserve then stats.reserve=spec.count else stats.pool[spec.key]=spec.count end
    for i=1,spec.count do
      local park=vec3(#props*15,0,-750)
      local prop=assert(spawn.spawnVehicle(spec.model,deepcopy(pc),park,halfTurn,
        {autoEnterVehicle=false,safeSpawn=false,cling=false,vehicleName="NeiroLabPool"}),"Cannot create "..spec.key)
      local slot={id=prop:getID(),spec=spec,park=park,anchors={},probes={}}
      props[#props+1],pool[#pool+1],ids[slot.id]=slot,slot,true
      local data=assert(core_vehicle_manager.getVehicleData(slot.id).vdata)
      local names={}
      for _,node in pairs(data.nodes) do if node.name then names[node.name]=node.cid end end
      local anchors=spec.kind=="rail" and {"anchor","anchorLeft","anchorBack"} or
        (spec.key=="bush" and {"s00","s01","s03"} or {"r0_0","r0_1","r0_3"})
      for j,name in ipairs(anchors) do slot.anchors[j]=assert(names[name],"Missing "..name) end
      local origin,x,y,z=anchorFrame(slot,prop)
      for _,node in pairs(data.nodes) do
        if not node.fixed and node.name and (node.name:match("_0$") or node.name:match("_2$") or spec.key=="bush") then
          slot.probes[#slot.probes+1]={cid=node.cid,rest=nodeInFrame(prop,node.cid,origin,x,y,z)}
        end
      end
      assert(#slot.probes>0,"No measurement points for "..spec.key)
      prop:setActive(0)
    end
  end
  stats.poolSize=#props
end

local function show(r,value)
  if r.parent then return clusters.show(r,value) end
  if r.forest then
    if value then r.forest:addItem(r.visual) else r.forest:removeItem(r.visual) end
  else
    local obj=scenetree.findObjectById(r.staticId)
    if obj then obj:setHidden(not value) end
  end
end

local function restore(r)
  if r.layout then return clusters.restore(r) end
  if r.forest then
    if not r.slot then r.forest:removeItem(r.visual) end
    r.forest:addItem(r.original)
  else
    local obj=scenetree.findObjectById(r.staticId)
    if obj then obj:setHidden(false); obj:setField("collisionType",0,r.collision) end
  end
end
local function cleanup(rebuild)
  mode="idle"
  for _,r in ipairs(records) do
    local ok,err=pcall(restore,r)
    if not ok then log("E",tag,tostring(err)) end
  end
  for _,slot in ipairs(props) do
    local prop=be:getObjectByID(slot.id)
    if prop then prop:delete() end
  end
  for _,v in pairs(visuals) do v:delete() end
  if rebuild and #records>0 then
    be:reloadCollision(false,false)
    stats.rebuilds=stats.rebuilds+1
  end
  props,ids,groups,records,visuals,grid,candidates={},{},{},{},{},{},{}
  stats.active=0
end
local function fallback(reason)
  log("W",tag,"Returning to stock collision: "..tostring(reason))
  cleanup(true)
  stats.reason=tostring(reason)
  mode="fallback"
end
local function prepare()
  catalog.init(running)
  local timer=hptimer()
  local entries,hist=inventory()
  stats.inventoryMs=timer:stop()
  if #entries==0 then mode="empty"; return end
  local specs,accepted=catalog.plan(hist,running)
  -- Emergency slots on maps with dense clusters. They remain asleep during normal driving.
  local reserve
  for _,r in ipairs(entries) do
    if r.layout and r.source and accepted[r.key] then
      reserve=shallowcopy(accepted[r.key])
      reserve.reserve=true
      reserve.count=6
      specs[#specs+1]=reserve
      break
    end
  end
  timer:reset()
  createProps(specs)
  stats.preloadMs=timer:stop()
  timer:reset()
  prepareMap(entries,accepted)
  stats.prepareMs=timer:stop()
  timer:reset()
  be:reloadCollision(false,false)
  stats.rebuildMs,stats.rebuilds=timer:stop(),1
  mode="prepared"
  log("I",tag,"Prepared: "..jsonEncode(stats))
end

local function activate(r,slot,prop)
  local timer=hptimer()
  if r.parent and not r.parent.grounded then
    -- Group origins are shared, so correct each trunk's Z on sloping terrain.
    for _,other in ipairs(r.parent.children) do
      local dist=castRayStatic(other.position+vec3(0,0,2.4),vec3(0,0,-1),4.8)
      if dist>0.1 and dist<4.8 then other.position.z=other.position.z+2.4-dist end
    end
    r.parent.grounded=true
  end
  prop:setActive(1)
  place(prop,r.position,r.rotation)
  show(r,false)
  slot.record,slot.damaged,slot.lastWanted=r,false,elapsed
  r.slot=slot
  r.activations=(r.activations or 0)+1
  stats.activations=stats.activations+1
  if slot.spec.reserve then stats.rescue=(stats.rescue or 0)+1 end
  if r.key~=slot.spec.key then stats.borrowed=stats.borrowed+1 end
  stats.maxSwitchMs=math.max(stats.maxSwitchMs,timer:stop())
end

local function release(slot,prop)
  local r=slot.record
  show(r,true)
  place(prop,slot.park,identity)
  if slot.damaged then
    prop:queueLuaCommand("obj:requestReset(RESET_PHYSICS)")
    prop:resetBrokenFlexMesh()
    slot.resetUntil=elapsed+0.2
  else prop:setActive(0) end
  r.slot,slot.record=nil,nil
  stats.releases=stats.releases+1
end

local function trackDamage(slot, prop)
  local record = slot.record
  local origin, x, y, z = anchorFrame(slot, prop)
  local shift = 0
  for _, probe in ipairs(slot.probes) do
    local point = nodeInFrame(prop, probe.cid, origin, x, y, z)
    shift = math.max(shift, point:squaredDistance(probe.rest))
  end
  record.maxProbeShift = math.max(record.maxProbeShift or 0, math.sqrt(shift))
  if shift > (record.kind=="rail" and 0.0016 or 0.04) then
    slot.damaged = true
    record.hit = true
    stats.hits = stats.hits + 1
  end
end


local function consider(r,d,path,isPlayer)
  local delta=r.position-d.pos
  local dist=delta:length()
  if r.nearFrame~=frame then r.nearFrame,r.nearest=frame,dist else r.nearest=math.min(r.nearest,dist) end
  if math.abs(delta.z)>math.max(4,path and math.abs(path.delta.z)+3 or 0) then return end
  local eta
  if path then
    if r.kind=="tree" then eta=impact.tree(path,r.position,r.key)
    else eta=impact.rail(path,r.position,r.bounds) end
  end
  -- Nearby cover also protects reversals and low speed changes of direction.
  if not eta and (dist>d.halfLength+(isPlayer and (r.kind=="tree" and (r.parent and 0.7 or 2.0) or 1.65) or 0.75) or math.abs(delta.z)>2.1) then return end
  local priority=(eta or 0.8)+(isPlayer and 0 or 0.025)+dist*0.0002
  if r.wantedFrame~=frame then
    candidates[#candidates+1]=r
    r.wantedFrame,r.priority,r.urgent=frame,priority,false
  else r.priority=math.min(r.priority,priority) end
  if eta and eta<math.max(0.10,math.min(0.22,average*2.5)) then r.urgent=true end
end

local function scan(car,isPlayer)
  local d=impact.sample(car)
  local range=running.radius
  if not isPlayer or (running.adaptive and average>0.035) then range=math.max(40,range*0.55) end
  local path=impact.new(d,range,55)
  if path then impact.queryBox(path,scanBox) end
  local lo=path and scanBox.minExtents or d.pos
  local hi=path and scanBox.maxExtents or d.pos
  local pad=d.halfLength+3
  local x1=math.floor(math.min(lo.x-3,d.pos.x-pad)/cellSize)
  local y1=math.floor(math.min(lo.y-3,d.pos.y-pad)/cellSize)
  local x2=math.floor(math.max(hi.x+3,d.pos.x+pad)/cellSize)
  local y2=math.floor(math.max(hi.y+3,d.pos.y+pad)/cellSize)
  for x=x1,x2 do
    for y=y1,y2 do
      local cell=grid[cellKey(x,y)]
      if cell then
        for _,r in ipairs(cell) do consider(r,d,path,isPlayer) end
      end
    end
  end
  -- Include objects just behind a car after it crosses a cell boundary.
  for _,s in ipairs(props) do
    local r=s.record
    if r then
      local dist=r.position:distance(d.pos)
      if r.nearFrame~=frame then r.nearFrame,r.nearest=frame,dist else r.nearest=math.min(r.nearest,dist) end
    end
  end
end

local function allocate(r)
  local choice,best
  for _,s in ipairs(groups[r.family]) do
    if not s.resetUntil and (not s.spec.reserve or r.urgent) then
      local old=s.record
      local cost=s.spec.reserve and 4 or (s.spec.key==r.key and 0 or 1)
      if old then
        local score=old.wantedFrame==frame and old.priority or 10
        if s.damaged or old.urgent and old.wantedFrame==frame or (old.nearest<3 and not r.urgent) or score<=r.priority+0.06 then
          cost=nil
        else cost=cost+15-score end
      end
      if cost and (not best or cost<best) then choice,best=s,cost end
    end
  end
  if choice then
    local prop=be:getObjectByID(choice.id)
    if choice.record then release(choice,prop) end
    activate(r,choice,prop)
    return true
  end
end
local function byImpact(a,b)
  if a.urgent~=b.urgent then return a.urgent end
  if a.priority==b.priority then return a.index<b.index end
  return a.priority<b.priority
end
local function update(dt)
  elapsed,frame=elapsed+dt,frame+1
  table.clear(candidates)
  local player=be:getPlayerVehicle(0)
  local playerId=player and player:getID()
  if player and not ids[playerId] then scan(player,true) end
  for i=0,be:getObjectCount()-1 do
    local car=be:getObject(i)
    if car then
      local id=car:getID()
      if not ids[id] and id~=playerId and car:getActive() and car:getVelocity():squaredLength()>0.16 then scan(car,false) end
    end
  end
  for _,s in ipairs(props) do
    local prop=be:getObjectByID(s.id)
    if not prop then return fallback("missing prop") end
    local r=s.record
    if r then
      local dist=r.nearFrame==frame and r.nearest or math.huge
      if not s.damaged and (dist<10 or s.wasClose) then trackDamage(s,prop) end
      s.wasClose=dist<10
      if r.wantedFrame==frame then s.lastWanted=elapsed end
      if (s.damaged and dist> (r.kind=="tree" and 22 or 12)) or
        (not s.damaged and dist>7 and elapsed-s.lastWanted>0.35) then release(s,prop) end
    elseif s.resetUntil and elapsed>=s.resetUntil then
      prop:setActive(0)
      s.resetUntil=nil
    end
  end
  table.sort(candidates,byImpact)
  for _,r in ipairs(candidates) do
    if not r.slot and not allocate(r) then
      if r.urgent and r.nearest < 7 then
        stats.urgentMisses=stats.urgentMisses+1
        log("W",tag,"Urgent shortage "..r.key.." near "..tostring(r.position).." candidates "..#candidates)
        return fallback("capacity: "..r.key)
      end
      stats.deferred=stats.deferred+1
    end
  end
  local count=0
  for _,s in ipairs(props) do if s.record then count=count+1 end end
  stats.active=count
  stats.peak=math.max(stats.peak,count)
end

function M.onClientStartMission(level)
  if mode~="idle" then return end
  running=M.getSettings()
  elapsed,frame,average=0,0,0.02
  stats={tree=0,clusters=0,clusterTrunks=0,extraSingles=0,rail=0,keptStatic=0,active=0,peak=0,poolSize=0,pool={},rebuilds=0,
    activations=0,releases=0,hits=0,maxSwitchMs=0,maxLuaMs=0,slowFrames=0,frames=0,
    borrowed=0,urgentMisses=0,deferred=0,level=tostring(level)}
  if not running.trees and not running.rails then mode="off"; return end
  for _,other in ipairs({"neiroPines","ngRoadGuardrails","neiroPreparedSection","neiroWestCoastCoverage"}) do
    if extensions.isExtensionLoaded(other) then mode="conflict"; stats.reason=other; return end
  end
  if tostring(level):find("garage_v2") or tostring(level):find("showroom") then mode="off"; return end
  local ok,err=xpcall(prepare,debug.traceback)
  if not ok then fallback(err) end
end
function M.onWorldReadyState(state)
  if state==2 and mode=="prepared" then mode="ready" end
end
function M.onUpdate(real,dt)
  if mode~="ready" or not be:getPhysicsRunning() or dt<=0 then return end
  local timer=hptimer()
  average=average*0.96+math.min(real,0.15)*0.04
  stats.frames=stats.frames+1
  if real>0.05 then stats.slowFrames=stats.slowFrames+1 end
  local ok,err=xpcall(update,debug.traceback,dt)
  if not ok then fallback(err) end
  stats.maxLuaMs=math.max(stats.maxLuaMs,timer:stop())
end
function M.getStatus()
  return {mode=mode,stats=deepcopy(stats),running=running and shallowcopy(running)}
end
function M.inspect(x,y,z,kind)
  local pos=vec3(x,y,z)
  local best,d
  for _,r in ipairs(records) do
    if r.layout and (kind=="tree" or kind=="cluster") then
      for _,child in ipairs(r.children) do
        local dist=child.position:squaredDistance(pos)
        if not d or dist<d then best,d=child,dist end
      end
    elseif r.kind==kind then
      local dist=r.position:squaredDistance(pos)
      if not d or dist<d then best,d=r,dist end
    end
  end
  if best then
    return {clusterSize=best.parent and #best.parent.children or 1,position=best.position:toTable(),rotation=best.rotation:toTable(),key=best.key,
      activations=best.activations or 0,active=best.slot~=nil,damaged=best.hit or false,maxProbeShift=best.maxProbeShift or 0}
  end
end
function M.onClientEndMission() cleanup(false); running=nil end
function M.onExtensionUnloaded() cleanup(true) end
return M



