local M = {}
local up = vec3(0, 0, 1)

local function groundHeight(position)
  local start = position + up * 1.35
  local distance = castRayStatic(start, -up, 3)
  if distance < 3 then return start.z - distance end
end

function M.move(id, travel, yaw)
  local vehicle = be:getPlayerVehicle(0)
  if not vehicle or vehicle:getID() ~= id or vehicle:getJBeamFilename() ~= "neiro_guardrail" then return end
  local forward = vehicle:getDirectionVector()
  local cosYaw, sinYaw = math.cos(yaw), math.sin(yaw)
  forward = vec3(forward.x * cosYaw - forward.y * sinYaw, forward.x * sinYaw + forward.y * cosYaw, 0)
  if forward:length() < 0.01 then return end
  forward:normalize()

  -- Sample the ground at four points to align the guardrail with the surface.
  local position = vehicle:getPosition() + forward * travel
  local right = forward:cross(up)
  local frontZ, backZ = groundHeight(position + forward * 3.6), groundHeight(position - forward * 3.6)
  local leftZ, rightZ = groundHeight(position - right * 0.45), groundHeight(position + right * 0.45)
  if not (frontZ and backZ and leftZ and rightZ) then return end
  forward.z = (frontZ - backZ) / 7.2
  right.z = (rightZ - leftZ) / 0.9
  local normal = right:cross(forward):normalized()
  local rotation = quatFromDir(-forward:normalized(), normal)
  position.z = (frontZ + backZ) * 0.5 + 0.005
  vehicle:setPositionRotation(position.x, position.y, position.z, rotation.x, rotation.y, rotation.z, rotation.w)
end

local activeId, speed, timeSinceInput = nil, 0, 0

local function stop()
  activeId, speed, timeSinceInput = nil, 0, 0
end

function M.drive(id, pedal, steer, dt)
  if be:getPlayerVehicleID(0) ~= id then return end
  if pedal == 0 then
    stop()
    return
  end
  if dt <= 0 or not be:getPhysicsRunning() then return end
  if activeId ~= id then
    stop()
    activeId = id
  end

  timeSinceInput = 0
  dt = math.min(dt, 0.1)
  local targetSpeed = pedal * (pedal > 0 and 18 or 7)
  local maxSpeedChange = 13 * dt
  speed = speed + math.max(-maxSpeedChange, math.min(maxSpeedChange, targetSpeed - speed))
  local travel = speed * dt
  local curvature = 0.38 / (1 + math.abs(speed) * 0.23)
  M.move(id, travel, -steer * travel * curvature)
end

function M.onUpdate(_, dtSim)
  if activeId then
    timeSinceInput = timeSinceInput + dtSim
    if timeSinceInput > 0.25 or be:getPlayerVehicleID(0) ~= activeId then stop() end
  end
end

return M
