-- Only report one break per placement, including partial bridge strip failures.
local M={}
local token
function M.arm(n) token=n end
function M.onBeamBroke()
  if not token then return end
  local g=beamstate.brokenBreakGroups
  if g and (g.tear_panel0 or g.tear_panel1 or g.tear_panel2 or g.pole_breakaway or g.pole_fracture) then
    obj:queueGameEngineLua(string.format("if extensions.neiroLab then extensions.neiroLab.reportTear(%d,%d) end",obj:getID(),token))
    token=nil
  end
end
return M
