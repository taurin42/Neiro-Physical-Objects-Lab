-- One breakable pin per joint on the primary strip. Resolve actual world
-- positions only on placement, never search the whole level or pull a bent
-- end back into line. A detached pin stays broken for this placement.
local M={}
local serial=0
local pending={}
local function world(prop,cid) return prop:getPosition()+prop:getNodePosition(cid) end

function M.setup(slot,names)
  local family=slot.spec.family
  if family~="w" and family~="italy" and family~="italy_common"
    and family~="bridge" and family~="bridge_heavy" then return end
  local last=names.panel09_2 or names.panel06_2
  if not last or not names.panel00_2 then return end
  slot.ends={names.panel00_2,last}
  slot.pins={}
end

function M.connect(s,pool,strength,stats)
  s.joinNext=nil
  if not s.ends or s.damaged or s.retiring then return end
  local a=be:getObjectByID(s.id)
  for _,other in ipairs(pool) do
    if other~=s and other.record and other.ends and not other.damaged and not other.retiring then
      local dist=s.record.position:squaredDistance(other.record.position)
      if dist>1.45^2 and dist<3.65^2 then
        local b=be:getObjectByID(other.id)
        local best,ia,ib=.145^2
        for i,cid in ipairs(s.ends) do
          if not s.pins[i] then
            local point=world(a,cid)
            for j,target in ipairs(other.ends) do
              if not other.pins[j] then
                local d=point:squaredDistance(world(b,target))
                if d<best then best,ia,ib=d,i,j end
              end
            end
          end
        end
        if ia then
          local axis=s.record.rotation*vec3(1,0,0)
          local forward=other.record.rotation*vec3(1,0,0)
          local dot=axis:dot(forward)
          if math.abs(dot)>.96 and ((ia~=ib)==(dot>0)) then
            local joint={a=s,b=other,i=ia,j=ib}
            s.pins[ia],other.pins[ib]=joint,joint
            a:queueLuaCommand(string.format("obj:attachExternalCoupler(%d,%d,%d,%d,0.16,0.045,0.6,0)",
              s.ends[ia],other.id,other.ends[ib],math.floor(32000*strength/100)))
            stats.joinRequests=stats.joinRequests+1
          end
        end
      end
    end
  end
end

-- Keep both ends out of the free list until the owner has processed the
-- detach command. Teleporting a live coupled vehicle can drag its neighbour.
function M.retire(s,now)
  if not s.pins or not next(s.pins) then return true end
  s.retiring=s.retiring or now
  assert(now-s.retiring<1.5,"guardrail uncouple timeout")
  for _,p in pairs(s.pins) do
    if not p.ticket then
      serial=serial+1
      p.ticket=serial
      pending[serial]=p
      local owner=assert(be:getObjectByID(p.a.id))
      owner:queueLuaCommand(string.format('obj:detachCoupler(%d,0);obj:queueGameEngineLua("if extensions.neiroLab then extensions.neiroLab.unpinned(%d) end")',p.a.ends[p.i],serial))
    end
  end
  return false
end

function M.unpinned(ticket)
  local p=pending[ticket]
  if not p then return end
  p.a.pins[p.i],p.b.pins[p.j],pending[ticket]=nil,nil,nil
end
function M.clear() pending={} end
return M
