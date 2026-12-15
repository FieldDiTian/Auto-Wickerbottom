-- Lower controller: turns proprioception into drives and a safety envelope.
--
-- Each variable gets an urgency in [0,1] from a piecewise-linear set point and
-- from its predicted time to a critical value. Combination rules then adjust
-- urgencies when variables interact. The result answers three questions for
-- the layers above:
--   * which survival need is most pressing, and which skills remedy it;
--   * may survival pre-empt a player command (the safety envelope);
--   * which optional actions are constrained (for example optional kills).
-- Everything here is arithmetic on one Vitals sample. No world queries.
local Vitals=require("robot/vitals")
local Effects=require("robot/effects")
local Homeostasis={}

local function clamp(v) return v<0 and 0 or v>1 and 1 or v end
-- 0 at `start`, 1 at `full` (start>full for "falling is bad").
local function ramp(x,start,full)
    if start==full then return x<=full and 1 or 0 end
    return clamp((start-x)/(start-full))
end
-- Urgency from a predicted time to a critical value: 0 beyond `horizon`.
local function soon(seconds,horizon)
    if not seconds or seconds==math.huge then return 0 end
    return clamp(1-seconds/horizon)
end

-- Set points chosen to match the thresholds the verified survival modules
-- already use (hunger 12% and health 40% admit survival during an order).
Homeostasis.SetPoints={
    hunger={start=.50,full=0},
    health={start=.70,full=.30},
    sanity={start=.50,full=.10},
    cold={start=15,full=0},
    heat=15,
    wet={start=.35,full=1},
}
-- Named hunger and health bands shared by every layer. A module that asks
-- "is she hungry enough to ..." uses one of these, so arbitration, the
-- ranker and the workers agree where each band starts. Values are fractions
-- of the stat's maximum; each comparison keeps its original direction.
Homeostasis.Hunger={
    EMPTY=.05,     -- nearly starving: even poor food is worth its cost
    REMEDY=.12,    -- a ready meal may outrank the Guide's order
    CRISIS=.15,    -- eat carried food while sheltering from danger
    CRITICAL=.26,  -- eat now: camp rations, prepared food, the nearest crop
    LOW=.32,       -- eat before continuing or starting an outing
    NEED=.36,      -- a meal is a need, ahead of the health check
    URGENT=.40,    -- food is urgent: optional work yields to eating
    TOPUP=.70,     -- below this a meal is welcome
}
Homeostasis.Health={
    INJURED=.40,   -- a ready treatment may outrank the Guide's order
    NEED=.65,      -- healing food is a need when not hungry
}
Homeostasis.CommandSurvival=.75
Homeostasis.Horizon=120

-- Dangers that pre-empt a command whatever the vitals: each kills quickly.
local lethal={fire=true,dark=true,brightshade=true}
local underAttack={pursuit=true,pond_animals=true,mutant_bird=true}

function Homeostasis.Evaluate(v,ctx)
    ctx=ctx or {}
    local P=Homeostasis.SetPoints
    local d={}
    local rules={}
    local function drive(var,u,ttc,why)
        d[var]={var=var,urgency=clamp(u),ttc=ttc,reason=why,remedies=Effects.Remedies(var=="cold" and "temperature" or var=="heat" and "temperature" or var=="wet" and "wetness" or var,
            var=="heat" and "lower" or var=="wet" and "lower" or "raise")}
    end
    if v.ghost then
        return {ghost=true,drives={},ranked={},override=false,commandSurvival=false,rules={}}
    end
    local starveTTC=Vitals.TimeTo(v.hunger,0)
    drive("hunger",math.max(ramp(v.hunger.pct,P.hunger.start,P.hunger.full),soon(starveTTC,Homeostasis.Horizon)*.9),starveTTC,"hunger")
    local deathTTC=Vitals.TimeTo(v.health,0)
    drive("health",math.max(ramp(v.health.pct,P.health.start,P.health.full),soon(deathTTC,Homeostasis.Horizon)),deathTTC,"health")
    local sanity=v.sanity.lunacy and 0 or ramp(v.sanity.pct,P.sanity.start,P.sanity.full)
    drive("sanity",sanity,Vitals.TimeTo(v.sanity,v.sanity.max*.15),"sanity")
    local T=v.temperature
    local freezeTTC=Vitals.TimeTo(T,T.freeze)
    local heatTTC=Vitals.TimeToRise(T,T.overheat)
    drive("cold",math.max(ramp(T.value,P.cold.start,P.cold.full),soon(freezeTTC,Homeostasis.Horizon)),freezeTTC,"body temperature")
    drive("heat",math.max(clamp((T.value-(T.overheat-P.heat))/P.heat),soon(heatTTC,Homeostasis.Horizon)),heatTTC,"body temperature")
    drive("wet",clamp((v.wetness.pct-P.wet.start)/(P.wet.full-P.wet.start)),Vitals.TimeToRise(v.wetness,v.wetness.max*.35),"wetness")
    -- Gear wear: only equipped items that matter now.
    local lowest
    for _,r in ipairs(v.gear or {}) do
        if r.where=="equipped" and r.durability and (r.absorb or r.winter or r.summer or r.waterproof or r.damage)
            and (not lowest or r.durability<lowest.durability) then lowest=r end
    end
    drive("durability",lowest and ramp(lowest.durability,.25,.02) or 0,nil,lowest and lowest.prefab or "gear")

    -- Combination rules. Each is named so logs and the Guide can explain it.
    if d.cold.urgency>0 and v.wetness.pct>.15 then
        d.cold.urgency=clamp(d.cold.urgency*(1+v.wetness.pct))
        rules[#rules+1]="cold+wet: wetness defeats insulation"
    end
    if d.heat.urgency>0 and v.wetness.pct>.15 then
        d.heat.urgency=clamp(d.heat.urgency*(1-.5*v.wetness.pct))
        rules[#rules+1]="hot+wet: wetness cools"
    end
    if v.hunger.value<=0 then
        d.health.urgency=math.max(d.health.urgency,.8)
        d.hunger.urgency=1
        rules[#rules+1]="starving: hunger now drains health"
    end
    if (v.phase=="night" or v.phase=="dusk") and d.sanity.urgency>0 then
        d.sanity.urgency=clamp(d.sanity.urgency+.2)
        rules[#rules+1]="night+low sanity: shadows hunt the insane"
    end
    if ctx.threat and v.health.pct<.35 then
        d.health.urgency=1
        rules[#rules+1]="low health+attacker: disengage"
    end
    if ctx.homeSeconds and d.hunger.urgency>0 and starveTTC~=math.huge and ctx.homeSeconds>starveTTC*.5 then
        d.hunger.urgency=clamp(d.hunger.urgency+.25)
        rules[#rules+1]="far from home+hungry: eat before the return trip"
    end
    if (T.freezing or T.overheating) and v.health.pct<.5 then
        d.health.urgency=math.max(d.health.urgency,.85)
        rules[#rules+1]="temperature damage at half health"
    end

    local ranked={}
    for _,row in pairs(d) do if row.urgency>0 then ranked[#ranked+1]=row end end
    table.sort(ranked,function(a,b) return a.urgency>b.urgency or a.urgency==b.urgency and a.var<b.var end)

    -- Safety envelope: a command keeps priority over survival unless obeying
    -- it is likely to kill her before the command could finish.
    local danger=ctx.danger
    local override,why=false,nil
    if danger and lethal[danger] then override,why=true,danger
    -- Freezing or overheating costs health every second and is quick to stop.
    -- Keep enough health in reserve to survive one darkness hit at night.
    elseif (danger=="cold" or danger=="hot") and (v.health.pct<.8 or deathTTC<60) then override,why=true,danger
    elseif underAttack[danger] and v.health.pct<.35 then override,why=true,"injured_pursuit"
    elseif ctx.pressed then override,why=true,"close_pursuit"
    -- BirdTarget already checked reach, lighting and cooldown. Dispatch
    -- the short encounter even while a Guide order owns the queue.
    elseif danger=="mutant_bird" and ctx.threat then override,why=true,danger
    elseif deathTTC<20 then override,why=true,"health_drop" end

    local top=ranked[1]
    local naughty=v.naughty
    return {
        drives=d,ranked=ranked,top=top,rules=rules,
        override=override,overrideKind=why,
        overrideReason=why=="injured_pursuit" and "low health under attack"
            or why=="health_drop" and "health falling fast" or why,
        commandSurvival=override or (top~=nil and top.urgency>=Homeostasis.CommandSurvival
            and (top.var=="hunger" or top.var=="health" or top.var=="cold" or top.var=="heat")),
        noOptionalKills=naughty~=nil and naughty.threshold~=nil and naughty.actions>=naughty.threshold-6,
    }
end

-- Hysteresis for the safety envelope: once safety has taken over for a
-- danger, keep it until that danger is gone. Health-trend estimates flicker
-- around their thresholds, and each flip would hand her back to the order
-- mid-escape. Returns whether safety is in control and the reason it holds.
-- `lingering` says the held danger is still close: body temperature within
-- 5 degrees of freezing or overheating. Near a fire it hovers around the
-- threshold, so the danger itself flickers.
function Homeostasis.Hold(held,result,danger,lingering)
    if held and (danger==held or lingering
        or (held=="injured_pursuit" or held=="health_drop" or held=="close_pursuit")
            and (danger=="pursuit" or danger=="pond_animals" or held=="injured_pursuit" and danger=="mutant_bird")) then
        return true,held
    end
    if result and result.override then return true,result.overrideKind end
    return false,nil
end

function Homeostasis.Describe(result)
    if not result or result.ghost then return "" end
    local top=result.top
    local text=top and string.format("%s %.0f%%",top.var,top.urgency*100) or "stable"
    if result.override then text=text.." · 安全优先 / safety first ("..tostring(result.overrideReason)..")" end
    return text
end

return Homeostasis
