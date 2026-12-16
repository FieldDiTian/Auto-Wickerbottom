-- Plain orders keep their tile in the save. Live creatures belong only to
-- this world and to the exact order/post that selected them.
local Targets={FLOOR=.20}
local bound=setmetatable({},{__mode="kv"})
local assisted=setmetatable({},{__mode="k"})

function Targets.AtFloor(hp)
    if hp.currenthealth and hp.maxhealth then return hp.currenthealth<=hp.maxhealth*Targets.FLOOR end
    return hp:GetPercentWithPenalty()<=Targets.FLOOR
end

function Targets.Assist(v,seconds) assisted[v]=GetTime()+seconds end
function Targets.Assisted(v) local t=v and assisted[v] return t~=nil and t>GetTime() end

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
function Targets.Hunted(v) return v~=nil and v==Targets.HuntTarget() end
function Targets.HuntedIn(list)
    local v=Targets.HuntTarget()
    if v then for _,e in ipairs(list) do if e.v==v then return true end end end
    return false
end

return Targets
