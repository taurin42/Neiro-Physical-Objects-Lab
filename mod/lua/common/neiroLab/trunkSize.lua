-- Approximate physical trunk width by choosing among the existing reusable props.
local measurements = require('neiroLab/trunkMeasurements')
local M = {}
-- Width across the node square interpolated at 0.8 m above the base.
local widths = {fir=0.1469150421, aspen=0.1582680140, pine=0.1973187465,
  beech=0.2200373913, tall=0.2562040716, broad=0.4, giant=0.6}
local keys = {'fir', 'aspen', 'pine', 'beech', 'tall', 'broad', 'giant'}

function M.diameter(key)
  return widths[key]
end

function M.select(path, scale, fallbackKey)
  if fallbackKey == 'bush' or type(path) ~= 'string' or type(scale) ~= 'number'
    or scale ~= scale or scale <= 0 or scale == math.huge then
    return fallbackKey, nil
  end
  local normalized = path:lower():gsub('\\', '/'):gsub('^/+', '')
  local base = normalized:match('([^/]+)$') or ''
  if base:find('group', 1, true) or base:find('bush', 1, true) then
    return fallbackKey, nil
  end
  local measured = measurements[normalized]
  if not measured then return fallbackKey, nil end
  local target = measured * scale
  local best, distance = keys[1], math.huge
  for _, key in ipairs(keys) do
    local delta = math.abs(widths[key] - target)
    if delta < distance then best, distance = key, delta end
  end
  return best, target
end

return M
