local M = {}
local impactPath = require("neiro/impactPath")
local streaming = require("neiro/objectStreaming")

local tag = "neiroPines"
local configPath = "/settings/neiroPines.json"
local defaults = {enabled = true, bushes = true, adaptive = true, maxTrees = 5, radius = 110, extraTrees = ""}
local settings
local conifers = {"neiro_breakable_pine", "neiro_young_fir", "neiro_forest_pine"}
local models = {pine = conifers, aspen = {"neiro_aspen"}, beech = {"neiro_beech"}, bush = {"neiro_leaf_bush"}}
local family = {}
for _, names in pairs(models) do
  for _, name in ipairs(names) do family[name] = true end
end

-- Each slot owns a physics prop. Its source records the map object to restore.
-- A slot with no source can be reused. A source is either a TSStatic or a Forest item.
local slots, forests = {}, {}
local forestKinds, extraTrees = {}, {}
local mission, scanDelay, spawnDelay, forestRefreshDelay
local candidates, scanBox = {}, Box3F()
local streamTime = 0
local lastDriver, lastDirX, lastDirY
local averageFrameTime, slowFrameTime, fastFrameTime, adaptiveReduction = 0.023, 0, 0, 0
local rotation = 0
local halfTurn = quat(0, 0, 1, 0)

-- Settings and map model classification

local function boundedInt(value, fallback, low, high)
  if type(value) ~= "number" or value ~= value then return fallback end
  return math.max(low, math.min(high, math.floor(value)))
end

local function cleanSettings(values)
  local result = {}
  for key, default in pairs(defaults) do
    local value = values[key]
    if type(value) ~= type(default) then value = default end
    result[key] = value
  end
  result.maxTrees = boundedInt(result.maxTrees, defaults.maxTrees, 1, 10)
  result.radius = boundedInt(result.radius, defaults.radius, 35, 155)
  if #result.extraTrees > 2048 then result.extraTrees = "" end
  return result
end

local function fileName(value)
  return value:lower():gsub("\\", "/"):match("([^/]+)$") or ""
end

local function modelName(value)
  return (fileName(value):gsub("%.[%a%d]+$", ""))
end

local function refreshExtraTrees()
  extraTrees, forestKinds = {}, {}
  for entry in settings.extraTrees:gmatch("[^,\r\n;]+") do
    local name = modelName(entry:match("^%s*(.-)%s*$"))
    if name ~= "" then extraTrees[name] = true end
  end
end

local function classify(name, path)
  local shape = modelName(path)
  name = modelName(name)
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
  local folder = path:lower():gsub("\\", "/")
  if folder:find("/trees/", 1, true) or folder:find("/tree/", 1, true) then return "beech" end
end

local function getForestKind(item)
  local data = item:getData()
  if not data then return end
  local id = data:getId()
  local kind = forestKinds[id]
  if kind == nil then
    kind = classify(tostring(data:getInternalName() or ""), tostring(data:getShapeFile() or "")) or false
    forestKinds[id] = kind
  end
  return kind
end

-- Restore map objects and reset the pool.

local function restoreOriginal(source)
  if source.objectId then
    local object = scenetree.findObjectById(source.objectId)
    if object then
      object:setHidden(false)
      if source.collisionType then
        object:setField("collisionType", 0, source.collisionType)
        object:enableCollision()
        streaming.mark(tag, source, false)
      end
    end
  elseif scenetree.findObjectById(source.forestId) then
    source.data:addItem(source.item)
    if source.collidable then streaming.mark(tag, source, false) end
  end
end

local function removeSlot(index)
  local slot = slots[index]
  local prop = be:getObjectByID(slot.id)
  if prop then prop:delete() end
  if slot.source then restoreOriginal(slot.source) end
  table.remove(slots, index)
end

local function resetStreamingState(refreshCollision)
  for i = #slots, 1, -1 do removeSlot(i) end
  if refreshCollision and scenetree.MissionGroup then streaming.flush() end
  streaming.clear(tag)
  forests, forestKinds = {}, {}
  table.clear(candidates)
  streamTime = 0
  lastDriver, lastDirX, lastDirY = nil, 0, 0
  scanDelay, spawnDelay, forestRefreshDelay = 0, 0, 0
  averageFrameTime, slowFrameTime, fastFrameTime, adaptiveReduction = 0.023, 0, 0, 0
end

-- Find available Forest containers.

local function refreshForests()
  local current = {}
  for _, name in ipairs(scenetree.findClassObjects("Forest") or {}) do
    local object = scenetree.findObject(name)
    local data = object and object:getData()
    if data then
      local id = object:getId()
      current[#current + 1] = {id = id, data = data}
    end
  end
  forests = current
end

-- Spawn or reuse a physics prop, then swap out the map object.

local function spawnPhysicsProp(kind, pos, rot, scale, sizeHint)
  local names = models[kind]
  local index = 1
  if kind == "pine" then
    if scale < 0.8 or sizeHint:find("small", 1, true) then
      index = 2
    elseif scale > 1.15 or sizeHint:find("large", 1, true) then
      index = 3
    else
      index = rotation % #names + 1
    end
  end
  local model = names[index]
  local prop = spawn.spawnVehicle(model, "vehicles/" .. model .. "/standard.pc", pos, halfTurn * quat(rot.x, rot.y, rot.z, rot.w),
    {autoEnterVehicle = false, safeSpawn = false, cling = false, vehicleName = "neiroForestPlant"})
  if not prop then return end
  local id = prop:getID()
  local bundle = core_vehicle_manager.getVehicleData(id)
  if not bundle or not bundle.vdata or prop:getNodeCount() == 0 then
    prop:delete()
    return
  end
  local slot = {id = id, kind = kind}
  if kind ~= "bush" then
    for _, node in pairs(bundle.vdata.nodes) do
      if node.name == "r0_0" then
        slot.base = node.cid
      elseif node.name == "r11_0" then
        slot.tip = node.cid
      end
    end
    if not slot.base or not slot.tip then
      prop:delete()
      return
    end
  end
  rotation = rotation + 1
  slots[#slots + 1] = slot
  return slot
end

local function getSourceTransform(source)
  if source.objectId then
    local object = scenetree.findObjectById(source.objectId)
    if not object or object:isHidden() then return end
    local scale = object:getScale()
    return object:getTransform():toQuatF(), scale.z, object:getField("shapeName", 0) or ""
  end
  local item = source.item
  return item:getTransform():toQuatF(), item:getScale(), tostring(item:getData():getShapeFile() or "")
end

local function activateSource(source, releasedSlot, secondsToContact)
  local rot, scale, sizeHint = getSourceTransform(source)
  if not rot then return end
  local slot = releasedSlot and releasedSlot.kind == source.kind and releasedSlot or nil
  for _, entry in ipairs(slots) do
    if not slot and entry.kind == source.kind and not entry.source then
      slot = entry
      break
    end
  end
  -- Reuse an intact prop after its previous source has been restored.
  if slot then
    local prop = be:getObjectByID(slot.id)
    if not prop then return end
    if slot ~= releasedSlot then
      if releasedSlot or not streaming.reserveWork() then return end
      prop:setActive(1)
    end
    local p = source.pos
    prop:setPositionRotation(p.x, p.y, p.z, rot.x, rot.y, rot.z, rot.w)
    prop:resetBrokenFlexMesh()
  elseif spawnDelay <= 0 then
    -- Spawning uses the frame budget. A full pool evicts an unused slot first.
    if releasedSlot or not streaming.reserveWork() then return end
    local poolLimit = settings.maxTrees + (settings.bushes and 2 or 0) + 2
    if #slots >= poolLimit then
      for i, entry in ipairs(slots) do
        if not entry.source then
          removeSlot(i)
          return
        end
      end
    end
    if #slots < poolLimit then
      slot = spawnPhysicsProp(source.kind, source.pos, rot, scale, sizeHint:lower())
      spawnDelay = slot and 0.12 or 1.5
    end
  end
  if not slot then return end

  local prop = be:getObjectByID(slot.id)
  if slot.tip then
    local trunk = prop:getNodePosition(slot.tip) - prop:getNodePosition(slot.base)
    slot.height = trunk:length()
    slot.direction = trunk:normalized()
  end
  if source.objectId then
    local object = scenetree.findObjectById(source.objectId)
    local collision = object:getField("collisionType", 0)
    if type(collision) == "string" and collision ~= "" and collision:lower() ~= "none" then
      source.collisionType = collision
      object:setField("collisionType", 0, "None")
      object:disableCollision()
      streaming.mark(tag, source, true, secondsToContact)
    end
    object:setHidden(true)
  else
    local collision = tostring(source.item:getData():getField("collidable", 0) or ""):lower()
    source.collidable = collision ~= "0" and collision ~= "false"
    source.data:removeItem(source.item)
    if source.collidable then streaming.mark(tag, source, true, secondsToContact) end
  end
  slot.damaged, slot.asleep, slot.source = false, false, source
  slot.lastPredictedContactTime = streamTime
  return true
end

-- Search only the volume that the car can reach before the next swap.
local function scanCandidates(path)
  table.clear(candidates)
  local box = impactPath.queryBox(path, scanBox)
  local function rankCandidate(source, secondsToContact, lateral)
    local penalty = source.kind == "bush" and 0.035 or 0
    streaming.rank(candidates, source, secondsToContact + lateral * 0.025 + penalty, 12)
  end

  for _, forest in ipairs(forests) do
    if scenetree.findObjectById(forest.id) then
      for _, item in ipairs(forest.data:getItemsBox(box)) do
        local point = item:getPosition()
        if impactPath.tree(path, point, "bush") then
          local kind = getForestKind(item)
          if kind and (kind ~= "bush" or settings.bushes) then
            local secondsToContact, lateral = impactPath.tree(path, point, kind)
            if secondsToContact then
              rankCandidate({kind = kind, pos = point, item = item, data = forest.data, forestId = forest.id,
                key = item:getKey()}, secondsToContact, lateral)
            end
          end
        end
      end
    end
  end

  for _, object in ipairs(findObjectList(box, SOTStaticShape, 0) or {}) do
    if object:getClassName() == "TSStatic" and not object:isHidden() then
      local point = object:getPosition()
      if impactPath.tree(path, point, "bush") then
        local shape = object:getField("shapeName", 0) or ""
        local kind = forestKinds[shape]
        if kind == nil then
          kind = classify("", shape) or false
          forestKinds[shape] = kind
        end
        if kind and (kind ~= "bush" or settings.bushes) then
          local secondsToContact, lateral = impactPath.tree(path, point, kind)
          if secondsToContact then rankCandidate({objectId = object:getId(), kind = kind, pos = point}, secondsToContact, lateral) end
        end
      end
    end
  end
end

local function checkDamage(slot, prop)
  if not slot.tip or slot.damaged then return end
  local record = map.objects[slot.id]
  if record and (record.damage or 0) > 0 then
    slot.damaged = true
    return
  end
  -- A shorter projection onto the original trunk axis signals a fall or bend.
  local axis = prop:getNodePosition(slot.tip) - prop:getNodePosition(slot.base)
  slot.damaged = axis:dot(slot.direction) < slot.height * 0.87
end

-- Return the map object and keep its intact physics prop parked for reuse.
local function releaseSlot(slot, prop)
  restoreOriginal(slot.source)
  slot.source = nil
  prop:setActive(0)
end

local function groupLimit(kind)
  if kind == "bush" then
    return settings.bushes and (settings.maxTrees >= 7 and adaptiveReduction == 0 and 2 or 1) or 0
  end
  return math.max(1, settings.maxTrees - adaptiveReduction)
end

local function maintainSlots(car, path)
  local activeTrees, activeBushes = 0, 0
  for i = #slots, 1, -1 do
    local slot = slots[i]
    local prop = be:getObjectByID(slot.id)
    if not prop then
      if streaming.reserveWork() then removeSlot(i) end
    elseif slot.source then
      checkDamage(slot, prop)
      local point = slot.source.pos
      local distanceSq = point:squaredDistance(car.pos)
      local count = slot.kind == "bush" and activeBushes or activeTrees
      local limit = groupLimit(slot.kind)
      local keepActive = true
      if slot.damaged then
        local cleanupDistance = math.max(settings.radius + 35, 105)
        if distanceSq > cleanupDistance * cleanupDistance then
          if streaming.reserveWork() then
            removeSlot(i)
            keepActive = false
          end
        else
          local range = slot.asleep and 75 or 100
          local sleep = distanceSq > range * range or count >= limit
          if sleep ~= slot.asleep and streaming.reserveWork() then
            prop:setActive(sleep and 0 or 1)
            slot.asleep = sleep
          end
        end
      else
        local threat = path and impactPath.tree(path, point, slot.kind)
        if threat then slot.lastPredictedContactTime = streamTime end
        if not threat and (streaming.passed(slot, car, streamTime) or count >= limit) and streaming.reserveWork() then
          releaseSlot(slot, prop)
          keepActive = false
        end
      end
      if keepActive and not slot.asleep then
        if slot.kind == "bush" then activeBushes = activeBushes + 1 else activeTrees = activeTrees + 1 end
      end
    end
  end
end

-- If the active limit is full, first find a safe slot to reclaim.
local function tryActivate(source, secondsToContact, path)
  local isBush = source.kind == "bush"
  local limit = groupLimit(source.kind)
  if limit == 0 then return end
  local count, replacement, replacementDistanceSq = 0
  for _, slot in ipairs(slots) do
    if slot.source and not slot.asleep and (slot.kind == "bush") == isBush then
      count = count + 1
      if not slot.damaged and not impactPath.tree(path, slot.source.pos, slot.kind) then
        local distance = slot.source.pos:squaredDistance(path.car.pos)
        if distance > (replacementDistanceSq or (path.front + 3) ^ 2)
          and (slot.kind == source.kind or streamTime - slot.lastPredictedContactTime > 0.8) then
          replacement, replacementDistanceSq = slot, distance
        end
      end
    end
  end
  if count < limit then return activateSource(source, nil, secondsToContact) end
  if not replacement then return end
  local prop = be:getObjectByID(replacement.id)
  if not prop then return end
  checkDamage(replacement, prop)
  if replacement.damaged or not streaming.reserveWork() then return end
  restoreOriginal(replacement.source)
  replacement.source = nil
  if replacement.kind == source.kind and activateSource(source, replacement, secondsToContact) then return true end
  prop:setActive(0)
end

local function updatePerformance(dt)
  if not settings.adaptive then return end
  local sample = math.min(dt, 0.12)
  averageFrameTime = averageFrameTime + (sample - averageFrameTime) * math.min(sample * 0.65, 1)
  slowFrameTime = averageFrameTime > 0.031 and slowFrameTime + sample or 0
  fastFrameTime = averageFrameTime < 0.027 and fastFrameTime + sample or 0
  if slowFrameTime > 2.5 and adaptiveReduction < math.min(2, settings.maxTrees - 1) then
    adaptiveReduction, slowFrameTime = adaptiveReduction + 1, 0
  elseif fastFrameTime > 7 and adaptiveReduction > 0 then
    adaptiveReduction, fastFrameTime = adaptiveReduction - 1, 0
  end
end

-- Selection runs at a fixed cadence. A queued swap is verified with current
-- motion before it changes the world, even if a different mod delayed it.
local function update(dt)
  local level = getMissionFilename()
  if not level or level == "" then return end
  if level ~= mission then
    resetStreamingState()
    mission = level
  end
  if dt <= 0 or not settings.enabled or (editor and editor.active) then return end
  local vehicle = be:getPlayerVehicle(0)
  local car = vehicle and impactPath.sample(vehicle)
  if streaming.update(dt, car) or not car or family[vehicle:getJBeamFilename()]
    or not be:getPhysicsRunning() then return end
  updatePerformance(dt)
  streamTime = streamTime + math.min(dt, 0.1)
  spawnDelay, scanDelay, forestRefreshDelay = spawnDelay - dt, scanDelay - dt, forestRefreshDelay - dt
  if forestRefreshDelay <= 0 then
    refreshForests()
    forestRefreshDelay = 4
  end
  local path = impactPath.new(car, settings.radius, defaults.radius)
  local turned = path and (car.id ~= lastDriver or car.dirX * lastDirX + car.dirY * lastDirY < 0.91)
  local scanned = (scanDelay <= 0 or turned) and streaming.reserveScan()
  if scanned then
    lastDriver, lastDirX, lastDirY = car.id, car.dirX, car.dirY
    scanDelay = path and (adaptiveReduction > 0 and 0.14 or 0.10) or 0.24
    if path then scanCandidates(path) else table.clear(candidates) end
  end
  -- A candidate can outlive its scan. Check it against the current path before swapping.
  local candidateIndex = 1
  while path and candidateIndex <= #candidates and streaming.canWork() do
    local source = candidates[candidateIndex].source
    local secondsToContact = impactPath.tree(path, source.pos, source.kind)
    if not secondsToContact then
      table.remove(candidates, candidateIndex)
    elseif tryActivate(source, secondsToContact, path) then
      table.remove(candidates, candidateIndex)
      break
    else
      candidateIndex = candidateIndex + 1
    end
  end
  if scanned then maintainSlots(car, path) end
end

local function loadSettings()
  local values = FS:fileExists(configPath) and jsonReadFile(configPath) or nil
  settings = cleanSettings(type(values) == "table" and values or {})
  refreshExtraTrees()
  resetStreamingState()
end

function M.getSettings()
  return shallowcopy(settings)
end

function M.applySettings(values)
  if type(values) ~= "table" then return false end
  local nextSettings = cleanSettings(values)
  if not jsonWriteFile(configPath, nextSettings, true, nil, true) then
    log("E", tag, "Could not write " .. configPath)
    return false
  end
  local reset = settings.enabled ~= nextSettings.enabled or settings.bushes ~= nextSettings.bushes
    or settings.maxTrees ~= nextSettings.maxTrees or settings.extraTrees ~= nextSettings.extraTrees
  local reclassify = settings.extraTrees ~= nextSettings.extraTrees
  settings = nextSettings
  if reset then resetStreamingState(true) end
  if reclassify then refreshExtraTrees() end
  if not settings.adaptive then adaptiveReduction = 0 end
  scanDelay = 0
  return true
end

function M.resetSettings()
  return M.applySettings(defaults)
end

local function missionChanged()
  resetStreamingState()
  mission = nil
end

M.onUpdate = update
M.onExtensionLoaded = loadSettings
M.onExtensionUnloaded = function() resetStreamingState(true) end
M.onEditorActivated = function() resetStreamingState(true) end
M.onClientPostStartMission = missionChanged
M.onClientEndMission = missionChanged
M.onModDeactivated = function(mod)
  if mod.modname == "neiro_breakable_pine" then extensions.unload("neiroPines") end
end
return M
