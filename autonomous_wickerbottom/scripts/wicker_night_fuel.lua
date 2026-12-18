-- E05. When a fire is her only night light, keep enough logs at home to
-- burn it through the whole night. Summer trial 2026-12-17: she stayed at
-- her endothermic fire, but it ran dry at midnight with nothing to add.
-- Feeds Stock:target, like the mission and field targets.
local Dark=require("wicker_dark")
local Fuel={}
local hearths={firepit=true,campfire=true,coldfirepit=true,coldfire=true}
Fuel.RANGE,Fuel.MAX,Fuel.PERIOD=50,6,10

local function nightSeconds()
    local s=TheWorld.state
    return TUNING.TOTAL_DAY_TIME*(s.nightlen or 0)
end

function Fuel.Logs(actor,home,now)
    if not actor or not home or TheWorld:HasTag("cave") then return nil end
    local night=nightSeconds()
    if night<=0 or Dark.WornLightSeconds(actor)>=night then return nil end
    local best,bestD
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Fuel.RANGE,{"campfire"},{"INLIMBO","burnt"})) do
        local f=v.components.fueled
        if hearths[v.prefab] and f and f.accepting then
            local d=home:DistSq(v:GetPosition())
            if not bestD or d<bestD then best,bestD=v,d end
        end
    end
    if not best then return nil end
    local f=best.components.fueled
    local rate=(f.rate or 1)*(f.rate_modifiers and f.rate_modifiers:Get() or 1)
    local missing=night*rate-f.currentfuel
    if missing<=0 then return nil end
    local per=TUNING.MED_FUEL*(f.bonusmult or 1)
    return math.min(Fuel.MAX,math.ceil(missing/per)+1)
end

local cache
function Fuel.Target(prefab)
    if prefab~="log" then return nil end
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local hearth=TheWorld and TheWorld.components and TheWorld.components.wicker_hearth
    if not owner or not hearth or not hearth.GetHome then return nil end
    local now=GetTime and GetTime() or 0
    if cache and now<cache.until_ then return cache.n end
    local n=Fuel.Logs(owner.actor,hearth:GetHome(),now)
    cache={n=n,until_=now+Fuel.PERIOD}
    return n
end

return Fuel
