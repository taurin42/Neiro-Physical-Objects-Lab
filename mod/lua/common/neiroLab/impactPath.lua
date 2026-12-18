local M = {}
local abs, min, max = math.abs, math.min, math.max
local sampledFrame, sampledCar
local motion = {}
local pathFrame, cachedTravel, cachedPath
local measuredCar, halfLength, halfWidth

-- Both mods use the same car sample for this render frame. The velocity sets the
-- travel direction, while the car's heading sets how much body can hit an object.
function M.sample(car)
  local frame = Engine.Render.getFrameId()
  local id = car:getID()
  if sampledFrame == frame and sampledCar == id then return motion end
  sampledFrame, sampledCar, pathFrame = frame, id, nil
  if measuredCar ~= id then
    measuredCar = id
    halfLength = max(1.3, min(9, car:getInitialLength() * 0.5))
    halfWidth = max(0.65, min(3, car:getInitialWidth() * 0.5))
  end
  local velocity = car:getVelocity()
  local speed = math.sqrt(velocity.x * velocity.x + velocity.y * velocity.y)
    -- A vehicle spawn/reset can briefly report the displacement as velocity.
  -- Never treat an entire stretch of forest as simultaneous impacts.
  motion.pos, motion.speed, motion.velocity, motion.id = car:getPosition(), min(speed,110), velocity, id
  motion.halfLength, motion.halfWidth = halfLength, halfWidth
  if speed >= 0.45 then
    motion.dirX, motion.dirY = velocity.x / speed, velocity.y / speed
    local forward = car:getDirectionVector()
    local length = math.sqrt(forward.x * forward.x + forward.y * forward.y)
    motion.facing = length > 0.01 and vec3(forward.x / length, forward.y / length, 0)
      or vec3(motion.dirX, motion.dirY, 0)
    motion.side = vec3(-motion.facing.y, motion.facing.x, 0)
  else
    motion.dirX, motion.dirY = 0, 0
  end
  return motion
end

function M.new(car, range, defaultRange)
  if car.speed < 0.45 then return end
  -- A short lookahead gives the swap time to finish. Long-range direction can
  -- change before the player reaches the object, especially on curved roads.
  local lookahead = 0.48 * math.sqrt(range / defaultRange)
  local travel = min(range, 0.7 + car.speed * lookahead)
  if car == motion and pathFrame == sampledFrame and cachedTravel == travel then return cachedPath end
  -- Project the car's width and length onto the direction of travel.
  -- This accounts for a car sliding sideways into an object.
  local alongTravel = abs(car.facing.x * car.dirX + car.facing.y * car.dirY)
  local acrossTravel = abs(car.facing.x * car.dirY - car.facing.y * car.dirX)
  local front = alongTravel * car.halfLength + acrossTravel * car.halfWidth
  local side = acrossTravel * car.halfLength + alongTravel * car.halfWidth
  local dz = max(-travel, min(travel, car.velocity.z * travel / car.speed))
  local path = {car = car, front = front, side = side, travel = travel,
    delta = vec3(car.dirX * travel, car.dirY * travel, dz)}
  if car == motion then pathFrame, cachedTravel, cachedPath = sampledFrame, travel, path end
  return path
end

function M.queryBox(path, box)
  local car = path.car
  local pos, delta = car.pos, path.delta
  local marginX = abs(car.facing.x) * car.halfLength + abs(car.facing.y) * car.halfWidth + 1
  local marginY = abs(car.facing.y) * car.halfLength + abs(car.facing.x) * car.halfWidth + 1
  box.minExtents = vec3(pos.x + min(0, delta.x) - marginX, pos.y + min(0, delta.y) - marginY,
    pos.z + min(0, delta.z) - 3.2)
  box.maxExtents = vec3(pos.x + max(0, delta.x) + marginX, pos.y + max(0, delta.y) + marginY,
    pos.z + max(0, delta.z) + 2.2)
  return box
end

function M.railBounds(object, scaleX, scaleY, scaleZ)
  local box = object:getObjBox()
  local low, high = box.minExtents, box.maxExtents
  local rotation = object:getTransform():toQuatF()
  return {
    inverse = quat(rotation.x, rotation.y, rotation.z, rotation.w):inversed(),
    lx = low.x * scaleX, ly = low.y * scaleY, lz = low.z * scaleZ,
    hx = high.x * scaleX, hy = high.y * scaleY, hz = high.z * scaleZ,
  }
end

-- Narrow the hit window against one pair of bounds. Entry and exit are fractions
-- of the movement segment, where 0 means the start and 1 means the end.
local function clipAxis(start, delta, low, high, entry, exit)
  if abs(delta) < 0.0001 then
    if start >= low and start <= high then return entry, exit end
    return
  end
  local first, last = (low - start) / delta, (high - start) / delta
  entry, exit = max(entry, min(first, last)), min(exit, max(first, last))
  if entry <= exit then return entry, exit end
end

-- Clip the actual footprint rather than the wide rectangle swept by a drifting car.
function M.tree(path, point, kind)
  local car = path.car
  local radius = kind=="bush" and 0.7 or 0.43
  local x,y=point.x-car.pos.x,point.y-car.pos.y
  local a=x*car.facing.x+y*car.facing.y
  local b=x*car.side.x+y*car.side.y
  local h=car.halfLength+radius
  local w=car.halfWidth+radius
  local enter,leave=clipAxis(a,-path.delta:dot(car.facing),-h,h,0,1)
  if not enter then return end
  enter,leave=clipAxis(b,-path.delta:dot(car.side),-w,w,enter,leave)
  if not enter then return end
  local dz=car.pos.z+path.delta.z*enter-point.z
  if dz>=-1.05 and dz<=3.8 then return enter*path.travel/car.speed end
end

function M.rail(path, point, bounds, extra)
  extra=extra or 0
  local car, inverse = path.car, bounds.inverse
  local offset = inverse * (car.pos - point)
  local delta = inverse * path.delta
  local heading = inverse * car.facing
  local side = inverse * car.side
  local padX = abs(heading.x) * car.halfLength + abs(side.x) * car.halfWidth + 0.12 + extra
  local padY = abs(heading.y) * car.halfLength + abs(side.y) * car.halfWidth + 0.12
  local entry, exit = clipAxis(offset.x, delta.x, bounds.lx - padX, bounds.hx + padX, 0, 1)
  if not entry then return end
  entry, exit = clipAxis(offset.y, delta.y, bounds.ly - padY, bounds.hy + padY, entry, exit)
  if not entry then return end
  local padZ = abs(heading.z) * car.halfLength + abs(side.z) * car.halfWidth
  entry, exit = clipAxis(offset.z, delta.z, bounds.lz - 0.9 - padZ, bounds.hz + 0.75 + padZ, entry, exit)
  if not entry then return end
  -- Finally clip against the car's own axes. These reject contacts near the
  -- corners of the broad box when the car and rail point in different directions.
  local centerX, centerY = (bounds.lx + bounds.hx) * 0.5, (bounds.ly + bounds.hy) * 0.5
  local halfExtentX, halfExtentY = (bounds.hx - bounds.lx) * 0.5 + extra, (bounds.hy - bounds.ly) * 0.5
  local offsetX, offsetY = offset.x - centerX, offset.y - centerY
  local frontReach = abs(heading.x) * halfExtentX + abs(heading.y) * halfExtentY + car.halfLength + 0.12
  local sideReach = abs(side.x) * halfExtentX + abs(side.y) * halfExtentY + car.halfWidth + 0.12
  entry, exit = clipAxis(offsetX * heading.x + offsetY * heading.y, delta.x * heading.x + delta.y * heading.y,
    -frontReach, frontReach, entry, exit)
  if not entry then return end
  entry = clipAxis(offsetX * side.x + offsetY * side.y, delta.x * side.x + delta.y * side.y,
    -sideReach, sideReach, entry, exit)
  if entry then return entry * path.travel / car.speed end
end

return M

