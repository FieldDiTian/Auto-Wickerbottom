local Forage=require("wicker_field_safety")
local Hunger=require("robot/homeostasis").Hunger
local Cold={}
local lights=setmetatable({},{__index=function(_,prefab) return require("wicker_light_gear").IsPrefab(prefab) end})
local heatSources={campfire=true,firepit=true,stafflight=true,dragonflyfurnace=true}
local PATH={ignorewalls=false,ignorecreep=true,allowocean=false}
local coldEquilibrium=2

-- Temperature.rate is the native degrees/second after insulation and wetness.
-- Temperature.delta is the equilibrium offset, including local heaters.
function Cold.Risk(actor,home,moving)
    local temp=actor.components.temperature
    local current=temp:GetCurrent()
    -- With a known hearth, budget the walk AND lighting it. At a degree a
    -- second the old nine-degree cap ran out during the first fuel action.
    local urgent=current<=9
    if current<=0 or not home and not urgent or not temp.rate or temp.rate>=-.01 then return false end
    local wet=actor.components.moisture
    -- During pursuit the actual cooling rate and a freezing equilibrium
    -- matter even on dry ground. Ordinary chores retain the wet-weather test.
    local freezing=moving and temp.delta and current+temp.delta<=0
    if not freezing and (not wet or wet:GetMoisturePercent()<.30) then return false end
    -- A chase or dodge can take her outside a heater's range in one step.
    -- With little heat left, only trust a safe equilibrium if she can stay.
    if not (moving and urgent) and temp.delta and current+temp.delta>coldEquilibrium then return false end
    return (current-1)/-temp.rate<=20
end

local function insulation(item,actor)
    local c=item and item.components
    local eq=c and c.equippable
    if not eq or eq:IsRestricted(actor) or not c.insulator or not c.insulator:IsType(SEASONS.WINTER) then return 0 end
    return c.insulator:GetInsulation()
end

-- The watch can warm at the fire or put on a hat while wearing armor.
-- Replacing the suit with a vest would immediately restart the dress step.
local function keepSuit(actor,slot,worn)
    local armor=worn and worn.components.armor
    if not armor or (armor.condition or 0)<=0 then return false end
    local retreat=require("wicker_retreat")
    return slot==EQUIPSLOTS.BODY and retreat.HoundArmorDue(actor) or retreat.Bracing(actor)
end

local function clothing(h)
    local a=h.actor
    local inv=a.components.inventory
    local best,gain=nil,0
    for _,v in ipairs(inv:FindItems(function(item) return insulation(item,a)>0 end)) do
        local slot=v.components.equippable.equipslot
        local worn=inv:GetEquippedItem(slot)
        if v~=worn and not keepSuit(a,slot,worn) and not v.components.inventoryitem.islockedinslot and not (worn and
            (worn.components.container and worn.prefab~="alterguardianhat" or worn.components.equippable.preventunequipping or
            lights[worn.prefab] and require("wicker_light_gear").Working(worn,a) and not TheWorld.state.isday and not require("wicker_dark").Moonlit(a))) then
            local benefit=insulation(v,a)-insulation(worn,a)
            if benefit>gain then best,gain=v,benefit end
        end
    end
    return best
end
local function sheds(item)
    local w=item and item.components.waterproofer
    return w and w:GetEffectiveness() or 0
end
Cold.COVER=.7
-- Soaked, she cooled a degree a second under a straw hat, with her winter hat
-- in the pack; under that hat it is one in five seconds. The straw hat kept
-- off a fifth of the rain and also slowed the fire's warmth to a third (SV1).
function Cold.WarmerThan(actor,worn,item)
    if TheWorld.state.issummer or not worn or actor.components.temperature:GetCurrent()>=40 then return false end
    return insulation(worn,actor)>insulation(item,actor) and sheds(item)<Cold.COVER
end
-- Do not use the slower cooling rate *with* the winter hat to
-- justify taking it off while soaked. The garland undid each change.
local function wetCold(a)
    local t,wet=a.components.temperature,a.components.moisture
    return not TheWorld.state.issummer and t and t:GetCurrent()<30
        and wet and wet:GetMoisturePercent()>=.3
end

function Cold.KeepWarm(actor,worn,replacement)
    return wetCold(actor) and Cold.WarmerThan(actor,worn,replacement)
end

local function underdressed(h)
    local a=h.actor
    if (a.components.temperature.rate or 0)>=-.3 or not wetCold(a)
        or h.coatRefused and GetTime()<h.coatRefused then return false end
    local coat=clothing(h)
    return coat and sheds(a.components.inventory:GetEquippedItem(coat.components.equippable.equipslot))<Cold.COVER or false
end
local function warm(v,actor)
    local heater=v:IsValid() and heatSources[v.prefab] and v.components.heater
    if not heater then return false end
    local heat=heater:GetHeat(actor)
    return heat and heater:IsExothermic() and heat>actor.components.temperature:GetCurrent()+3
end
-- Walk to an accessible point beside the heat or hearth. Short legs also let
-- the brain react to new hazards and newly observed temperature rates.
local function coldSources(a)
    local origin=a:GetPosition()
    local found={}
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,20,{"HASHEATER"},{"INLIMBO","burnt"})) do
        local c=v.components.heater
        if c then
            local heat=c:GetHeat(a)
            if heat and heat<0 and c:IsEndothermic() then
                found[#found+1]={p=v:GetPosition(),radius=math.min(10,c:GetHeatRadiusCutoff() or 10)}
            end
        end
    end
    return found
end
local function exposure(p,sources)
    local n=0
    for _,v in ipairs(sources) do n=n+math.max(0,v.radius-p:Dist(v.p)) end
    return n
end
local function clear(actor,p,mid,dest)
    return Forage.SafePoint(actor,mid) and Forage.SafePoint(actor,dest) and
        TheWorld.Pathfinder:IsClear(p.x,0,p.z,dest.x,0,dest.z,PATH)
        and require("wicker_land_navigation").Leg(actor,p,dest)
end
local function escapeCold(a,sources,home)
    local p=a:GetPosition()
    local initial=exposure(p,sources)
    if initial<=0 then return end
    -- At night by a cold fire, with nothing else to see by: out of its chill was
    -- into the dark, and back to its light into the chill, once a second until
    -- the dark struck her for 40 (SV1). The chill takes one a second.
    local bound=TheWorld.state.isnight and require("wicker_dark").WornLightSeconds(a)<5
    local function seen(q) return not bound or TheSim:GetLightAtPoint(q.x,0,q.z,.075)>=.075 end
    local best,bestScore
    for i=1,16 do
        local angle=2*math.pi*i/16
        local dx,dz=math.cos(angle),math.sin(angle)
        local mid=Vector3(p.x+4*dx,0,p.z+4*dz)
        local goal=Vector3(p.x+8*dx,0,p.z+8*dz)
        local half,last=exposure(mid,sources),exposure(goal,sources)
        if half<initial and (last<half or last==0) and seen(mid) and seen(goal) and clear(a,p,mid,goal) then
            local score=initial-last+(initial-half)*.4+(home and (p:Dist(home)-goal:Dist(home))*.02 or 0)
            if not bestScore or score>bestScore then best,bestScore=goal,score end
        end
    end
    return best
end
local STRIDE=8
-- The cold approach issues a new stride on a decision tick. Allow for
-- rounding each leg up to that tick, plus the usual detours around threats.
function Cold.ReturnSeconds(distance,speed)
    speed=math.max(1,speed)
    return 1.4*(math.floor(distance/STRIDE)*math.ceil(STRIDE/speed)
        + math.ceil((distance%STRIDE)/speed))
end
local function approach(actor,target,stop,sources)
    local p=actor:GetPosition()
    local distance=p:Dist(target)
    if distance<=stop+.5 then return end
    local dx,dz=(target.x-p.x)/distance,(target.z-p.z)/distance
    local stride=math.min(STRIDE,distance-stop)
    for _,angle in ipairs({0,.52,-.52,1,-1}) do
        local c,s=math.cos(angle),math.sin(angle)
        local x,z=dx*c-dz*s,dz*c+dx*s
        local pt=Vector3(p.x+x*stride,0,p.z+z*stride)
        local mid=Vector3(p.x+x*stride*.5,0,p.z+z*stride*.5)
        if pt:DistSq(target)<distance*distance and exposure(mid,sources)==0 and exposure(pt,sources)==0
            and clear(actor,p,mid,pt) then return pt end
    end
end
-- A giant loose around the camp makes her run at any moment, at a degree a
-- second. She let the day take her from 24 down to 8 beside her own hearth,
-- was chased off it and froze (E05). While one is about she keeps warm enough
-- for the chase.
-- A fight costs a degree every five seconds: from 28 she had half a minute
-- before the cold sent her off again. From 50 she has two minutes and more.
Cold.LOOSE_RANGE,Cold.CHASE_START,Cold.CHASE_HEAT=160,35,50
Cold.PARKED=80
local function chaseHeat(h,home)
    if not home or not Cold.Season() then return false end
    local now=GetTime()
    local seen=h.looseGiant
    if not seen or now-seen.at>=3 then
        seen={at=now}
        h.looseGiant=seen
        for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Cold.LOOSE_RANGE,{"epic","_combat","hostile"},{"INLIMBO"})) do
            if v.components.health and not v.components.health:IsDead()
                and not (v.components.sleeper and v.components.sleeper:IsAsleep())
                -- Still, with the ground under it asleep, 42 from the hearth: it
                -- did not count. She farmed at 24 degrees down to 8, it woke,
                -- and had the wall and two mushroom beds before she was warm (SV1).
                and not (v.IsAsleep and v:IsAsleep() and v:GetPosition():DistSq(home)>Cold.PARKED^2) then seen.near=true;break end
        end
    end
    if not seen.near then return false end
    local here=h.actor:GetPosition()
    -- A temporary break to recover heat can begin well outside the yard.
    -- With the giant still at the walls she chopped wood until she reached
    -- eight degrees. Resume the trip to warmth once it loses her.
    local s=TheWorld.components and TheWorld.components.wicker_survivor
    local raid=s and s.retreat and s.retreat.raid
    local foe=h.actor._wickerColdBreak
    if raid and raid.truce and foe and foe:IsValid() and not foe.components.health:IsDead() then
        return foe.components.combat.target~=h.actor and here:DistSq(home)<=Cold.LOOSE_RANGE^2
    end
    return here:DistSq(home)<=24^2 or Cold.PostFire(here)~=nil
end
-- The fire she lit to meet the giant by. Shaken off at 20 degrees she walked
-- the 80 home past it, and the giant came after her to the chests (SV1).
Cold.POST_REACH=45
local function post(here)
    local s=TheWorld.components and TheWorld.components.wicker_survivor
    local q=s and s._raidQuestions and s._raidQuestions.deerclops
    local v=q and q.site
    if v and require("wicker_raid").LitSite(v) and here:DistSq(v:GetPosition())<=Cold.POST_REACH^2 then return v end
end
function Cold.PostFire(here)
    local v=post(here)
    if v and v.components.fueled then return v end
end

-- Leaving a star changes the measured rate from warming to cooling in
-- one step. Budget the way back to the same verified post for both
-- departure and interruption. The home remains the fallback at every tick.
function Cold.BackSeconds(actor,here,home,speed,out)
    local back=Cold.ReturnSeconds(here:Dist(home),speed)
    local v=post(here)
    if not v then return back end
    local p=v:GetPosition()
    local trip=Cold.ReturnSeconds(here:Dist(p),speed)
    if trip>=back then return back end
    local c=v.components
    local life
    if v.prefab=="stafflight" then
        if not warm(v,actor) then return back end
        life=c.timer:GetTimeLeft("extinguish")
    elseif c.fueled and c.fueled.consuming then
        local f=c.fueled
        life=f.currentfuel/math.max(1,f.rate*f.rate_modifiers:Get())
    end
    if life and life>trip+(out or 0)+3 and Forage.SafeLeg(actor,here,p,false) then return trip end
    return back
end
-- waveHeat: the hounds are announced and she waits for them by the fire.
Cold.WAVE_START,Cold.WAVE_HEAT=20,35
-- Out in the snow she loses a degree a second. Let go at 16 she was back at
-- the fire six seconds later, for seven minutes, and starved twelve steps from
-- 53 potatoes (SV1).
Cold.HOLD=35
-- Early spring is as cold: gated on winter alone, she fought a Brightshade from
-- 118 health to 4, freezing five times (SV1).
Cold.Season=require("wicker_cold_season")
local function goal(h)
    -- Starving, every second at the fire costs more than a degree.
    local food=h.actor.components.hunger
    if food and food.GetPercent and food:GetPercent()<Hunger.CRISIS then return 20 end
    if h.chaseHeat then return Cold.CHASE_HEAT end
    if h.waveHeat and GetTime()<h.waveHeat then return Cold.WAVE_HEAT end
    if Cold.Season() then return require("wicker_brightshade").Present() and Cold.CHASE_HEAT or Cold.HOLD end
    -- Heat from the flame masks the outdoor equilibrium. A soaked actor
    -- leaving it at 16 can already be inside the next return window.
    local t=h.actor.components.temperature
    local p=h.actor:GetPosition()
    local air=GetTemperatureAtXZ and GetTemperatureAtXZ(p.x,p.z) or TheWorld.state.temperature
    if air and t.GetMoisturePenalty and air+(t.totalmodifiers or 0)+t:GetMoisturePenalty()<=coldEquilibrium then return Cold.HOLD end
    return 16
end
Cold.Goal=goal
local function startWarming(h)
    if h.rewarming or h.riskFailed and GetTime()-h.riskFailed<60 then return end
    h.rewarming,h.riskHold=true,{at=GetTime(),t=h.actor.components.temperature:GetCurrent()}
end
function Cold.Reason(h,home)
    local t=h.actor.components.temperature:GetCurrent()
    -- Without fuel or a fire this must not hold her: the ordinary level stands.
    h.chaseHeat=t<Cold.CHASE_HEAT and chaseHeat(h,home) and not (h.chaseHeatFailed and GetTime()-h.chaseHeatFailed<60) or nil
    if h.rewarming then
        -- A chest trip can erase the gain at the end of the window. Keep
        -- the highest confirmed gain, so repeated identical peaks still time out.
        local try=h.riskHold or {at=GetTime(),t=t}
        h.riskHold=try
        if t>try.t+1 then try.at,try.t=GetTime(),t
        elseif GetTime()-try.at>45 then h.rewarming,h.riskHold,h.riskFailed=nil,nil,GetTime() end
        if h.rewarming and t<goal(h) then return "recover body heat before leaving the fire" end
        h.rewarming,h.riskHold=nil,nil
    end
    if h.chaseHeat and t<Cold.CHASE_START then return "warm up while a giant is about" end
    if Cold.Risk(h.actor,home) then
        -- A hat put on, or one step toward the pit, ended the risk for a second
        -- and she went back to the field in the rain: from 20 degrees to 6 in
        -- half a minute, then the hounds came and she froze (SV1). At home the
        -- first alarm holds until she is warm.
        if home and h.actor:GetPosition():DistSq(home)<=24^2 then startWarming(h) end
        return "wet and cooling toward freezing"
    end
    if underdressed(h) then return "wet and cooling without her warm hat" end
end
function Cold.Work(h,home,refuel,gather)
    local a=h.actor
    local function warmUp(fire)
        h.rewarming=true
        local t=a.components.temperature
        if t:GetCurrent()<goal(h) and (t.rate or 0)>.05 and (t.delta or 0)>1 then
            if a.components.hunger:GetPercent()<Hunger.CRITICAL and require("wicker_meals").EatCarriedInDanger(h) then return true end
            return "continue"
        end
        -- A low pit held her at 27, short of the mark. Every second she turned
        -- to the field and back, for a minute, with 240 twigs in the chest, and
        -- went to meet the Deerclops cold and without a suit (E05).
        local f=t:GetCurrent()<goal(h) and fire and fire.components.fueled
        if f and refuel and refuel(h,fire,not home or a:GetPosition():DistSq(home)<=30^2,false,function()
            return f.currentfuel<f.maxfuel*.5 and f.maxfuel*.75-f.currentfuel or nil end) then return true end
        if h.chaseHeat and t:GetCurrent()>=16 then h.chaseHeatFailed,h.rewarming=GetTime(),nil end
        -- Parking hands the rest of this tick to a chore, often a walk
        -- out of reach. Keep the bounded recovery while the source holds
        -- the temperature. Reason releases it on goal or stalled gains.
        if h.rewarming and h.riskHold and t:GetCurrent()<goal(h) and (t.rate or 0)>=0
            and a.components.hunger and a.components.hunger:GetPercent()>=Hunger.CRITICAL
            and not (h.context and (h.context.requiredLight or h.context.foodUrgent)) then return "continue" end
        return false,"warming at the heat source",1,"temperature","warming"
    end
    local coat=clothing(h)
    -- A worn-out hat in the pack is refused every time. She stood 130 from home
    -- trying it until she froze (E05).
    if coat then
        local slot=coat.components.equippable.equipslot
        if h:inventoryAction(coat,ACTIONS.EQUIP,function()
            return not keepSuit(a,slot,a.components.inventory:GetEquippedItem(slot))
        end) then return true end
        h.coatRefused=GetTime()+60
    end
    if TheWorld.state.israining and a.components.moisture:GetWaterproofness()<1 then
        local hand=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
        if not (hand and (hand.components.equippable.preventunequipping or lights[hand.prefab] and not TheWorld.state.isday)) then
            for _,name in ipairs({"umbrella","grass_umbrella"}) do
                local umbrella=h:held(name)
                if umbrella and hand==umbrella then break end
                if umbrella and umbrella.components.equippable and not require("wicker_worn_out").Is(umbrella)
                    and not umbrella.components.equippable:IsRestricted(a) then
                    return h:inventoryAction(umbrella,ACTIONS.EQUIP)
                end
            end
        end
    end
    local origin=a:GetPosition()
    local sources=coldSources(a)
    local destination=escapeCold(a,sources,home)
    local label,heater
    if destination then label="WET_COLD_ESCAPE" end
    local fires=TheSim:FindEntities(origin.x,0,origin.z,45,{"HASHEATER"},{"INLIMBO","burnt"})
    table.sort(fires,function(x,y) return a:GetDistanceSqToInst(x)<a:GetDistanceSqToInst(y) end)
    -- A campfire's heat sits on its flame, which is no heat source above. She
    -- left a burning one for a furnace behind a Brightshade, turned back for
    -- the fire, and left it again. Beside a flame she stays: the pit work
    -- below feeds it and rests there.
    local beside=false
    for _,v in ipairs(fires) do
        local c=v.prefab=="campfirefire" and v.components.heater
        local heat=c and a:IsNear(v,3.5) and c:IsExothermic() and c:GetHeat(a)
        if heat and heat>a.components.temperature:GetCurrent()+3 then beside=true;break end
    end
    if beside then h.heatRound,h.heatStraight=nil,nil end
    local function shut(v) return beside or (h.heatShut and h.heatShut[v] or 0)>GetTime() end
    local function close(v)
        h.heatShut=h.heatShut or setmetatable({},{__mode="k"})
        h.heatShut[v]=GetTime()+30
    end
    for _,v in ipairs(fires) do
        if destination then break end
        if warm(v,a) then
            if a:IsNear(v,3.5) then h.heatRound,h.heatStraight=nil,nil;return warmUp(v) end
            -- Once on the way round she keeps to it. Each corner showed her the
            -- straight step again, eight units back, until she froze (E05).
            destination=not (h.heatRound and GetTime()<h.heatRound.till) and not shut(v) and approach(a,v:GetPosition(),2.8,sources) or nil
            if destination then label,heater,h.heatStraight="WET_COLD_SEEK_HEAT",v,v; break end
        end
    end
    -- The straight steps to the furnace ended at a Brightshade's reach, two
    -- steps out. The fallback took her back to the campfire, where the furnace
    -- looked open again: 400 seconds between 0 and 5 degrees, and she starved
    -- (SV1). A heater whose way closed is left alone for a while.
    if not destination and h.heatStraight then
        close(h.heatStraight);h.heatStraight=nil
    end
    -- Something stood across every straight step, with ten furnaces 32 away.
    -- She waited there at -20 until she died (E05). Walk round it.
    -- She walks the whole way she chose. Planning afresh at each corner sent
    -- her north, then south, past the same three corners until she froze.
    local round=h.heatRound
    if round then
        while round.path[round.at] and origin:Dist(round.path[round.at])<1.5 do round.at=round.at+1 end
        local leg=round.path[round.at]
        if not leg or GetTime()>=round.till or #sources>0 or not warm(round.heater,a) or not Forage.SafePoint(a,leg)
            or not require("wicker_land_navigation").Leg(a,origin,leg) then
            if leg and warm(round.heater,a) then close(round.heater) end
            h.heatRound=nil
        elseif not destination then
            destination,label,heater=leg,"WET_COLD_SEEK_HEAT",round.heater
        end
    end
    if not destination and #sources==0 then
        local tried=0
        for _,v in ipairs(fires) do
            if tried>=2 then break end
            if warm(v,a) and not shut(v) then
                tried=tried+1
                local q=v:GetPosition()
                local k=2.8/math.max(2.8,origin:Dist(q))
                local goal=Vector3(q.x+(origin.x-q.x)*k,0,q.z+(origin.z-q.z)*k)
                local path=require("wicker_land_navigation").Itinerary(a,origin,goal,true)
                local leg=path and path[1]
                if leg and Forage.SafePoint(a,leg) then
                    destination,label,heater=leg,"WET_COLD_SEEK_HEAT",v
                    h.heatRound={heater=v,till=GetTime()+40,path=path,at=1}
                    break
                end
            end
        end
    end
    -- Keep to the long route once it is taken. A straight step looked open
    -- again from each of its corners, and she froze going back and forth. The
    -- walk to the home pit did the same from 60 away, 63 times (E05), so the
    -- route comes before it while home is far.
    local function route(within)
        local acted,why,delay,signal=h:homeward(home)
        if acted then h.coldRoute=GetTime() elseif within then return end
        return true,acted,why,delay,signal
    end
    local gap=home and origin:Dist(home) or 0
    -- Arrival ends the detour. The pit itself can be beyond the home
    -- circle, so walking the final few steps must not renew the route.
    if gap<=6 then
        h.coldRoute,h.coldSteps=nil,nil
    elseif not destination and h.coldRoute and GetTime()-h.coldRoute<20 then
        local done,acted,why,delay,signal=route(true)
        if done then return acted,why,delay,signal end
    end
    if not destination and home and refuel then
        local function needsHeat() return a.components.temperature:GetCurrent()<goal(h) end
        local action,resting,source=require("wicker_climate").SeekSource(h,home,"cold",needsHeat,refuel)
        if action or resting then h.firewood=nil end
        if action then return true end
        if resting then
            -- Rain can leave the lowest flame burning but too weak to warm
            -- her. Feed that same pit when the temperature stops rising.
            return warmUp(source)
        end
    end
    -- A confirmed source or an escape from cold wins over gathering.
    -- If the pit is gone, finish the wood trip before a speculative walk
    -- to the middle of camp. A failed dispatch cannot restart this window.
    if gather and h.firewood then
        if not destination and GetTime()-h.firewood<12 and gather(h,home) then return true end
        h.firewood=nil
    end
    -- Home without a fire is no warmer in its middle.
    if not destination and home and gap>6 then
        destination=approach(a,home,2.8,sources); label="WET_COLD_RETURN"
        -- Every step of the last while counts. Only the first was kept, and
        -- between two later ones she went back and forth for twenty seconds,
        -- from 83 health to 33, before the giant came again (E05).
        local steps,again={},false
        for _,step in ipairs(h.coldSteps or {}) do
            if GetTime()-step.at<40 then
                steps[#steps+1]=step
                again=again or destination~=nil and step.p:Dist(destination)<3
            end
        end
        h.coldSteps=steps
        if again and gap>12 then
            h.coldSteps=nil
            local done,acted,why,delay,signal=route(true)
            if done then return acted,why,delay,signal end
        elseif destination then steps[#steps+1]={p=destination,at=GetTime()} end
    end
    -- Straight steps end at a bay. She stood there for a minute and froze with
    -- the hearth 90 units off by land: take the long route instead.
    if not destination and gap>6 then
        h.coldRoute=GetTime()
        return h:homeward(home)
    end
    if not destination then return false,"waiting for a safe route to warmth",1,"temperature",gap<=6 and "hearthless" or nil end
    local action=BufferedAction(a,nil,ACTIONS.WALKTO,nil,destination)
    action.wickerStep=label
    -- The home radius is only a proxy while looking for heat. Once a
    -- real heater is reached, keep the same warming goal outside it too.
    if heater then
        action:AddSuccessAction(function()
            if warm(heater,a) and a:IsNear(heater,3.5) then startWarming(h) end
        end)
    end
    action.validfn=function()
        local t=a.components.temperature:GetCurrent()
        return t<goal(h)-4 and (not heater or warm(heater,a)) and Forage.SafePoint(a,destination)
    end
    h.submit(action)
    return true
end
return Cold
