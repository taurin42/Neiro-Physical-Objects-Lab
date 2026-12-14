-- Only loaded on Neiro rail props. A token ties the event to this placement.
local M={}
local token
function M.arm(n) token=n end
function M.onBeamBroke()
  if not token then return end
  local groups=beamstate.brokenBreakGroups
  if groups.tear_panel0 then
    obj:queueGameEngineLua(string.format("if extensions.neiroLab then extensions.neiroLab.reportTear(%d,%d) end",obj:getID(),token))
    token=nil
  end
end
return M
