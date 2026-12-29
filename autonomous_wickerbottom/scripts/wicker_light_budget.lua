local Dark=require("wicker_dark")
local LIGHTS=Dark.Portable
local Survival={}

local function fueled(item)
    return not item.components.fueled or not item.components.fueled:IsEmpty()
end

local lightSeconds=require("wicker_light_gear").Seconds

function Survival.LightSupply(actor)
    local total,items=0,{}
    for _,v in ipairs(actor.components.inventory:FindItems(function(item) return LIGHTS[item.prefab] end)) do
        local seconds=lightSeconds(v,actor)
        if seconds==math.huge then return nil,"unlimited" end
        total=total+seconds
        items[#items+1]=v.prefab
    end
    table.sort(items)
    return total,table.concat(items,"/")
end

function Survival.NightWindow(actor)
    if Dark.BrightNightForecast() and (not TheWorld.state.isnight or not actor or Dark.Moonlit(actor)) then return math.huge,0 end
    if actor and TheWorld.state.isnight and Dark.Daylight(actor) then return math.huge,0 end
    local state=TheWorld.state
    local clock=TheWorld.net and TheWorld.net.components.clock
    if clock then
        if state.isnight then return 0,clock:GetTimeUntilPhase("day") end
        local dark=clock:GetTimeUntilPhase("night")
        local dawn=state.isday and (1-state.time)*TUNING.TOTAL_DAY_TIME or clock:GetTimeUntilPhase("day")
        return dark,math.max(0,dawn-dark)
    end
    local left=1-(state.timeinphase or 0)
    local night=TUNING.SEG_TIME*TUNING.NIGHT_SEGS_DEFAULT
    local dusk=TUNING.SEG_TIME*TUNING.DUSK_SEGS_DEFAULT
    if state.isnight then return 0,night*left end
    return state.isdusk and dusk*left or TUNING.SEG_TIME*TUNING.DAY_SEGS_DEFAULT*left+dusk,night
end

-- Withdrawal and deposit must agree even after the last ingredient arrives.
local nightMargin=15
function Survival.CoversNight(seconds,night)
    return seconds>=night+nightMargin
end

-- Unbuilt torches have no fueled component to query. Use the stock
-- burn rate in the open, without counting shelter at the chest.
function Survival.TorchKits(seconds,night)
    local gap=night+nightMargin-seconds
    if gap<=0 then return 0 end
    local fuel=TUNING.TORCH_FUEL
    if not fuel or fuel<=0 then return 1 end
    local rain=TheWorld.state.israining and TheWorld.state.precipitationrate or 0
    return math.ceil(gap*(1+rain*(TUNING.TORCH_RAIN_RATE or 0))/fuel)
end

Survival.Fueled=fueled
Survival.Seconds=lightSeconds
return Survival
