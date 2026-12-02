local M = {}
local edits = {}
local lastWorkFrame, lastCollisionFrame, lastUpdateFrame, lastScanFrame
local now = 0

-- Both extensions share one work budget per render frame.
function M.canWork()
  return lastWorkFrame ~= Engine.Render.getFrameId()
end

function M.reserveWork()
  local frame = Engine.Render.getFrameId()
  if lastWorkFrame == frame then return false end
  lastWorkFrame = frame
  return true
end

function M.reserveScan()
  local frame = Engine.Render.getFrameId()
  if lastWorkFrame == frame or lastScanFrame == frame then return false end
  lastScanFrame = frame
  return true
end

-- Store collision changes until the engine can rebuild them together.
function M.mark(owner, source, hidden, secondsToContact)
  local list = edits[owner]
  if not list then
    list = {}
    edits[owner] = list
  end
  local key = source.objectId or (source.forestId .. ":" .. source.key)
  local previous = list[key]
  -- Undoing a swap before the engine sees it leaves its collision unchanged.
  if previous and previous.hidden ~= hidden then
    list[key] = nil
    return
  end
  list[key] = {point = source.pos, hidden = hidden, time = now, eta = secondsToContact}
end

function M.clear(owner)
  edits[owner] = nil
end

function M.flush()
  for _, list in pairs(edits) do
    if next(list) then
      local frame = Engine.Render.getFrameId()
      lastWorkFrame, lastCollisionFrame = frame, frame
      be:reloadCollision(false, false)
      table.clear(edits)
      return true
    end
  end
end

function M.update(dt, car)
  local frame = Engine.Render.getFrameId()
  if lastUpdateFrame == frame then return lastCollisionFrame == frame end
  lastUpdateFrame = frame
  now = now + math.min(dt, 0.1)
  if lastWorkFrame == frame then return lastCollisionFrame == frame end

  -- A short window batches nearby activations across both mods. Restoring a
  -- distant original can ride on that same rebuild or wait until the car slows.
  local count = 0
  for _, list in pairs(edits) do
    for _, edit in pairs(list) do
      count = count + 1
      local age = now - edit.time
      if edit.hidden then
        local wait = math.max(0, math.min(0.075, (edit.eta or 0) - 0.08))
        if age >= wait then return M.flush() end
      elseif age >= 6 or count >= 24 then
        return M.flush()
      elseif car then
        if car.speed < 1 and age >= 0.30 then return M.flush() end
        local x, y = edit.point.x - car.pos.x, edit.point.y - car.pos.y
        if math.abs(edit.point.z - car.pos.z) < 6 then
          local along = x * car.dirX + y * car.dirY
          local side = math.abs(x * car.dirY - y * car.dirX)
          if x * x + y * y < 36 or (along > 0 and along < 10 + car.speed * 0.65 and side < 6) then
            return M.flush()
          end
        end
      end
    end
  end
end

-- Lower scores win. Keep only the best candidates in ascending order.
function M.rank(queue, source, score, limit)
  local i = #queue + 1
  while i > 1 and queue[i - 1].score > score do i = i - 1 end
  if i > limit then return end
  table.insert(queue, i, {source = source, score = score})
  if #queue > limit then table.remove(queue) end
end

-- Keep the physical prop briefly after a near miss to avoid rapid swaps.
function M.passed(slot, car, now)
  if now - slot.lastPredictedContactTime < 0.8 then return false end
  local point = slot.source.pos
  local x, y = point.x - car.pos.x, point.y - car.pos.y
  local distance = math.min(29, 15 + car.speed * 0.34)
  return math.abs(point.z - car.pos.z) > 12 or x * x + y * y > distance * distance
    or x * car.dirX + y * car.dirY < -11 - car.halfLength
end

return M
