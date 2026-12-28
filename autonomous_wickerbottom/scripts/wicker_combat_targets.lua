-- Plain orders keep their tile in the save. Live creatures belong only to
-- this world and to the exact order/post that selected them.
local Targets={FLOOR=.20}
local bound=setmetatable({},{__mode="kv"})
local assisted=setmetatable({},{__mode="k"})

function Targets.AtFloor(hp)
    if hp.currenthealth and hp.maxhealth then return hp.currenthealth<=hp.maxhealth*Targets.FLOOR end
    return hp:GetPercentWithPenalty()<=Targets.FLOOR
end

-- A committed boss's script may set its own retreat floor (E01).
function Targets.FloorFor(v)
    return require("wicker_commitment_live").Floor(v) or Targets.FLOOR
end
function Targets.FloorIn(list)
    local floor=Targets.FLOOR
    for _,e in ipairs(list) do floor=math.max(floor,Targets.FloorFor(e.v)) end
    return floor
end

function Targets.Assist(v,seconds,mode,valid)
    assisted[v]={expires=GetTime()+seconds,mode=mode,valid=valid}
end
local function current(v)
    local a=v and assisted[v]
    if a and a.expires>GetTime() and (not a.valid or a.valid(v)) then return a end
    if a then assisted[v]=nil end
end
function Targets.Assisted(v) return current(v)~=nil end
function Targets.AssistMode(v)
    local a=current(v)
    return a and a.mode
end

function Targets.Active()
    local s=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    if not s or s.moveOrder then return end
    local o=s.playerOrder
    if o then
        if o.kind=="hunt" and not o.cancel then return o end
    elseif s.standby and s.standby.defend then return s.standby end
end

function Targets.Bind(o,v) bound[o]=v end
function Targets.Current(o) return bound[o] end
function Targets.HuntTarget() return bound[Targets.Active()] end
-- A committed boss counts as the one she was sent for.
function Targets.Hunted(v)
    return v~=nil and (v==Targets.HuntTarget() or require("wicker_commitment_live").Bound(v))
end
function Targets.HuntedIn(list)
    for _,e in ipairs(list) do if Targets.Hunted(e.v) then return true end end
    return false
end

return Targets
