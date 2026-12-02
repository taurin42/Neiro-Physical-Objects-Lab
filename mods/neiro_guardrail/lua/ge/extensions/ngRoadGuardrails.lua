local M = {}
local impactPath = require("neiro/impactPath")
local streaming = require("neiro/objectStreaming")

local tag = "ngRoadGuardrails"
local model = "neiro_road_guardrail"
local configPath = "/settings/ngRoadGuardrails.json"
local defaults = {enabled = true, posts = true, adaptive = true, maxSections = 12, radius = 85, customSections = ""}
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

local settings
-- Each slot owns a physics prop. Its source records the map object to restore.
-- A slot with no source can be reused. A source is either a TSStatic or a Forest item.
local slots, forests = {}, {}
local forestKinds, staticKinds, customSections, railBounds = {}, {}, {}, {}
local mission, scanDelay, spawnDelay, forestRefreshDelay
local candidates, scanBox = {}, Box3F()
local streamTime = 0
local lastDriver, lastDirX, lastDirY
local averageFrameTime, slowFrameTime, fastFrameTime, adaptiveReduction = 0.023, 0, 0, 0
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
  result.maxSections = boundedInt(result.maxSections, defaults.maxSections, 4, 24)
  result.radius = boundedInt(result.radius, defaults.radius, 30, 120)
  if #result.customSections > 2048 then result.customSections = "" end
  return result
end

local function baseName(value)
  local name = value:lower():gsub("\\", "/"):match("([^/]+)$") or ""
  return (name:gsub("%.[%a%d]+$", ""))
end

local function readCustomSections()
  customSections = {}
  for entry in settings.customSections:gmatch("[^,\r\n;]+") do
    local name = baseName(entry:match("^%s*(.-)%s*$"))
    if name ~= "" then customSections[name] = true end
  end
end

local function classify(value)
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

local function suitable(kind)
  return kind and (settings.posts or not separatePosts[kind])
end

local function fits(scale)
  return type(scale) == "number" and math.abs(scale - 1) <= 0.065
end

local function getForestKind(item)
  local data = item:getData()
  if not data then return end
  local id = data:getId()
  local kind = forestKinds[id]
  if kind == nil then
    kind = classify(tostring(data:getShapeFile() or "")) or classify(tostring(data:getInternalName() or "")) or false
    forestKinds[id] = kind
  end
  return kind
end

-- Restore map objects and reset the pool.

local function restoreOriginal(source)
  if source.objectId then
    local original = scenetree.findObjectById(source.objectId)
    if original then
      original:setHidden(false)
      if source.collisionType then
        original:setField("collisionType", 0, source.collisionType)
        original:enableCollision()
        streaming.mark(tag, source, false)
      end
    end
  elseif scenetree.findObjectById(source.forestId) then
    source.data:addItem(source.item)
    if source.collidable then streaming.mark(tag, source, false) end
  end
end

local function deleteSlot(index)
  local slot = slots[index]
  local prop = be:getObjectByID(slot.id)
  if prop then prop:delete() end
  if slot.source then restoreOriginal(slot.source) end
  table.remove(slots, index)
end

local function resetStreamingState(refreshCollision)
  for i = #slots, 1, -1 do deleteSlot(i) end
  if refreshCollision and scenetree.MissionGroup then streaming.flush() end
  streaming.clear(tag)
  forests, forestKinds, staticKinds, railBounds = {}, {}, {}, {}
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
    if data then current[#current + 1] = {id = object:getId(), data = data} end
  end
  forests = current
end

-- Spawn or reuse a physics prop, then swap out the map object.

local function spawnPhysicsProp(source, desired)
  local config = source.kind == "w1" and "standard" or source.kind
  local prop = spawn.spawnVehicle(model, "vehicles/" .. model .. "/" .. config .. ".pc", source.pos,
    halfTurn * desired, {autoEnterVehicle = false, safeSpawn = false, cling = false, vehicleName = "ngRoadRail"})
  if not prop then return end
  local id = prop:getID()
  local bundle = core_vehicle_manager.getVehicleData(id)
  if not bundle or not bundle.vdata or prop:getNodeCount() < 12 then
    prop:delete()
    return
  end
  -- Sample a few panel and support nodes to detect deformation.
  local probes = {}
  for _, node in pairs(bundle.vdata.nodes) do
    local ring = node.name and tonumber(node.name:match("^panel0(%d+)_0$"))
    if ring and ring % 2 == 0 or node.name == "support03_0" then
      probes[#probes + 1] = {cid = node.cid}
    end
  end
  local slot = {id = id, kind = source.kind, probes = probes}
  slots[#slots + 1] = slot
  return slot
end

local function activateSource(source, releasedSlot, secondsToContact)
  local object = source.objectId and scenetree.findObjectById(source.objectId)
  if source.objectId and (not object or object:isHidden()) then return end
  local rot = (object or source.item):getTransform():toQuatF()
  local desired = quat(rot.x, rot.y, rot.z, rot.w)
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
    prop:setPositionRotation(p.x, p.y, p.z, desired.x, desired.y, desired.z, desired.w)
    prop:resetBrokenFlexMesh()
  elseif spawnDelay <= 0 then
    -- Spawning uses the frame budget. A full pool evicts an unused slot first.
    if releasedSlot or not streaming.reserveWork() then return end
    local poolLimit = settings.maxSections + 3
    if #slots >= poolLimit then
      for i, entry in ipairs(slots) do
        if not entry.source then
          deleteSlot(i)
          return
        end
      end
    end
    if #slots < poolLimit then
      slot = spawnPhysicsProp(source, desired)
      spawnDelay = slot and 0.12 or 1.5
    end
  end
  if not slot then return end
  local prop = be:getObjectByID(slot.id)
  for _, probe in ipairs(slot.probes) do probe.initial = vec3(prop:getNodePosition(probe.cid)) end
  if object then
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
  slot.damaged, slot.source, slot.lastPredictedContactTime = false, source, streamTime
  return true
end

local function checkDamage(slot, prop)
  local record = map.objects[slot.id]
  if record and (record.damage or 0) > 10 then return true end
  for _, probe in ipairs(slot.probes) do
    if prop:getNodePosition(probe.cid):squaredDistance(probe.initial) > 0.035 then return true end
  end
  return false
end

-- Search the native scene and Forest indices around the short sweep.
local function scanCandidates(path)
  table.clear(candidates)
  local box = impactPath.queryBox(path, scanBox)
  local function rankCandidate(source, secondsToContact)
    streaming.rank(candidates, source, secondsToContact + (separatePosts[source.kind] and 0.065 or 0), 16)
  end

  for _, forest in ipairs(forests) do
    if scenetree.findObjectById(forest.id) then
      for _, item in ipairs(forest.data:getItemsBox(box)) do
        local kind = getForestKind(item)
        if suitable(kind) then
          local scale = item:getScale()
          if fits(scale) then
            local point = item:getPosition()
            local bounds = impactPath.railBounds(item, scale, scale, scale)
            local secondsToContact = impactPath.rail(path, point, bounds)
            if secondsToContact then
              rankCandidate({kind = kind, pos = point, bounds = bounds, item = item, data = forest.data,
                forestId = forest.id, key = item:getKey()}, secondsToContact)
            end
          end
        end
      end
    end
  end

  for _, object in ipairs(findObjectList(box, SOTStaticShape, 0) or {}) do
    if object:getClassName() == "TSStatic" and not object:isHidden() then
      local shape = object:getField("shapeName", 0) or ""
      local kind = staticKinds[shape]
      if kind == nil then
        kind = classify(shape) or false
        staticKinds[shape] = kind
      end
      if suitable(kind) then
        local id = object:getId()
        local bounds = railBounds[id]
        if bounds == nil then
          local scale = object:getScale()
          bounds = fits(scale.x) and fits(scale.y) and fits(scale.z)
            and impactPath.railBounds(object, scale.x, scale.y, scale.z) or false
          railBounds[id] = bounds
        end
        if bounds then
          local point = object:getPosition()
          local secondsToContact = impactPath.rail(path, point, bounds)
          if secondsToContact then rankCandidate({objectId = id, kind = kind, pos = point, bounds = bounds}, secondsToContact) end
        end
      end
    end
  end
end

-- Return the map object and keep its intact physics prop parked for reuse.
local function releaseSlot(slot, prop)
  restoreOriginal(slot.source)
  slot.source = nil
  prop:setActive(0)
end

local function maintainSlots(car, path, limit)
  local active = 0
  for i = #slots, 1, -1 do
    local slot = slots[i]
    local prop = be:getObjectByID(slot.id)
    if not prop then
      if streaming.reserveWork() then deleteSlot(i) end
    elseif slot.source then
      slot.damaged = slot.damaged or checkDamage(slot, prop)
      local keepActive = true
      if slot.damaged then
        local distance = slot.source.pos:squaredDistance(car.pos)
        if (distance > 38 * 38 or active >= limit) and streaming.reserveWork() then
          deleteSlot(i)
          keepActive = false
        end
      else
        local threat = path and impactPath.rail(path, slot.source.pos, slot.source.bounds)
        if threat then slot.lastPredictedContactTime = streamTime end
        if not threat and (streaming.passed(slot, car, streamTime) or active >= limit) and streaming.reserveWork() then
          releaseSlot(slot, prop)
          keepActive = false
        end
      end
      if keepActive then active = active + 1 end
    end
  end
end

-- If the active limit is full, first find a safe slot to reclaim.
local function tryActivate(source, secondsToContact, path, limit)
  local active, replacement, replacementDistanceSq = 0
  for _, slot in ipairs(slots) do
    if slot.source then
      active = active + 1
      if not slot.damaged and not impactPath.rail(path, slot.source.pos, slot.source.bounds) then
        local distance = slot.source.pos:squaredDistance(path.car.pos)
        if distance > (replacementDistanceSq or (path.front + 3) ^ 2)
          and (slot.kind == source.kind or streamTime - slot.lastPredictedContactTime > 0.8) then
          replacement, replacementDistanceSq = slot, distance
        end
      end
    end
  end
  if active < limit then return activateSource(source, nil, secondsToContact) end
  if not replacement then return end
  local prop = be:getObjectByID(replacement.id)
  if not prop then return end
  replacement.damaged = checkDamage(replacement, prop)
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
  slowFrameTime = averageFrameTime > 0.037 and slowFrameTime + sample or 0
  fastFrameTime = averageFrameTime < 0.027 and fastFrameTime + sample or 0
  if slowFrameTime > 2.5 and adaptiveReduction < math.floor(settings.maxSections * 0.5) then
    adaptiveReduction, slowFrameTime = adaptiveReduction + 2, 0
  elseif fastFrameTime > 6 and adaptiveReduction > 0 then
    adaptiveReduction, fastFrameTime = math.max(0, adaptiveReduction - 2), 0
  end
end

-- Per-frame scheduling and BeamNG extension hooks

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
  if streaming.update(dt, car) or not car or not be:getPhysicsRunning() then return end
  local playerModel = vehicle:getJBeamFilename()
  if playerModel == model or playerModel == "neiro_guardrail" then return end
  updatePerformance(dt)
  streamTime = streamTime + math.min(dt, 0.1)
  spawnDelay, scanDelay, forestRefreshDelay = spawnDelay - dt, scanDelay - dt, forestRefreshDelay - dt
  if forestRefreshDelay <= 0 then
    refreshForests()
    forestRefreshDelay = 4
  end
  local path = impactPath.new(car, settings.radius, defaults.radius)
  local limit = math.max(4, settings.maxSections - adaptiveReduction)
  local turned = path and (car.id ~= lastDriver or car.dirX * lastDirX + car.dirY * lastDirY < 0.91)
  local scanned = (scanDelay <= 0 or turned) and streaming.reserveScan()
  if scanned then
    lastDriver, lastDirX, lastDirY = car.id, car.dirX, car.dirY
    scanDelay = path and (adaptiveReduction > 0 and 0.12 or 0.075) or 0.21
    if path then scanCandidates(path) else table.clear(candidates) end
  end
  -- A candidate can outlive its scan. Check it against the current path before swapping.
  local candidateIndex = 1
  while path and candidateIndex <= #candidates and streaming.canWork() do
    local source = candidates[candidateIndex].source
    local secondsToContact = impactPath.rail(path, source.pos, source.bounds)
    if not secondsToContact then
      table.remove(candidates, candidateIndex)
    elseif tryActivate(source, secondsToContact, path, limit) then
      table.remove(candidates, candidateIndex)
      break
    else
      candidateIndex = candidateIndex + 1
    end
  end
  if scanned then maintainSlots(car, path, limit) end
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
  local reset = settings.enabled ~= nextSettings.enabled or settings.posts ~= nextSettings.posts
    or settings.maxSections ~= nextSettings.maxSections
  local reclassify = settings.customSections ~= nextSettings.customSections
  settings = nextSettings
  if reclassify then readCustomSections() end
  if reset or reclassify then resetStreamingState(true) end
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
M.onExtensionLoaded = function()
  local values = FS:fileExists(configPath) and jsonReadFile(configPath) or nil
  settings = cleanSettings(type(values) == "table" and values or {})
  readCustomSections()
  resetStreamingState()
end
M.onExtensionUnloaded = function() resetStreamingState(true) end
M.onEditorActivated = function() resetStreamingState(true) end
M.onClientPostStartMission = missionChanged
M.onClientEndMission = missionChanged
M.onModDeactivated = function(mod)
  if mod.modname == "neiro_guardrail" then extensions.unload(tag) end
end
return M
