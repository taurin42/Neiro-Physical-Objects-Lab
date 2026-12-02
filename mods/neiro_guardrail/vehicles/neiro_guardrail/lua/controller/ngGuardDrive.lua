local M = {type = "auxiliary"}
local moving = false

local function updateGFX(dt)
  local drive = 0
  if playerInfo.firstPlayerSeated and (input.parkingbrake or 0) < 0.5 then
    drive = (input.throttle or 0) - (input.brake or 0)
  end
  if math.abs(drive) < 0.025 then drive = 0 end
  if drive == 0 and not moving then return end
  moving = drive ~= 0

  -- Forward one final zero-input update when movement stops.
  obj:queueGameEngineLua(string.format(
    "if not extensions.ngGuardPlacement then extensions.load('ngGuardPlacement') end; extensions.ngGuardPlacement.drive(%d,%.5f,%.5f,%.6f)",
    obj:getID(), drive, input.steering or 0, dt
  ))
end

M.updateGFX = updateGFX
return M
