local Combat = require("wicker_combat")
local Retreat = require("wicker_retreat")
local Forage = require("wicker_foraging")
local Ghost = require("wicker_ghost")
local Sanity = require("wicker_sanity")
local Dark = require("wicker_dark")
local Knowledge = require("wicker_knowledge")
local Rain = require("wicker_rain")
local Pond = require("wicker_pond_threat")
local Climate = require("wicker_climate")
local Survival = {}
Survival.TripClimate=Climate.Trip
Survival.ObserveSanity=Sanity.Observe
Survival.RecoverSanity=Sanity.Work
Survival.SanityRecovered=Sanity.Recovered
Survival.GhostStatus=Ghost.Status
Survival.GhostSignal=Ghost.Signal
local LIGHTS = Dark.Portable
local WARMTH = {firepit=true, campfire=true, stafflight=true}
local COOLING = {coldfirepit=true, coldfire=true, staffcoldlight=true}
local EXCLUDE = {"INLIMBO","FX","NOCLICK","burnt"}

local function equip(house, item)
    return house:inventoryAction(item, ACTIONS.EQUIP)
end

local function fueled(item)
    return not item.components.fueled or not item.components.fueled:IsEmpty()
end

local function clothing(house, season)
    local inv = house.actor.components.inventory
    local function value(item)
        if not item or not item.components.equippable then return 0 end
        local insulation = item.components.insulator
        return season and insulation and insulation:IsType(season) and insulation:GetInsulation() or 0
    end
    local best, gain = nil, 0
    for _, item in ipairs(inv:FindItems(function(v) return value(v) > 0 end)) do
        local worn = inv:GetEquippedItem(item.components.equippable.equipslot)
        local delta = value(item) - value(worn)
        if delta > gain and not (worn and LIGHTS[worn.prefab] and not TheWorld.state.isday) then
            best, gain = item, delta
        end
    end
    return best and equip(house, best)
end

local function closest(actor, radius, predicate, tags)
    local x,y,z = actor.Transform:GetWorldPosition()
    local best, dist
    for _, ent in ipairs(TheSim:FindEntities(x,y,z,radius,tags,EXCLUDE)) do
        if ent ~= actor and predicate(ent) then
            local d = actor:GetDistanceSqToInst(ent)
            if not dist or d < dist then best, dist = ent, d end
        end
    end
    return best
end

function Survival.Danger(actor)
    if Ghost.Status(actor) then return "ghost" end
    if not actor._wickerWatchCombat then
        actor._wickerWatchCombat=true
        actor:ListenForEvent("firedamage",function() actor._wickerFireHit=GetTime() end)
        actor:ListenForEvent("attacked",function(_,data)
            local attacker=data and data.attacker
            if attacker and attacker~=actor and attacker:IsValid() and attacker.components.combat
                and not actor.components.combat:IsAlly(attacker) then
                actor._wickerLastAttacker,actor._wickerHitTime=attacker,GetTime()
            end
        end)
    end
    local health=actor.components.health
    if (health.takingfiredamage or actor._wickerFireHit and GetTime()-actor._wickerFireHit<.75)
        and not health:IsInvincible() and health:GetFireDamageScale()>0 then
        return "fire"
    end
    local function pursuing(ent)
        return ent and not Pond.Kind(ent) and ent:IsValid() and ent.components.combat and (ent.components.combat.target==actor
            or ent==actor._wickerLastAttacker and GetTime()-actor._wickerHitTime<2)
            and not (ent.components.health and ent.components.health:IsDead())
            and not (ent.components.sleeper and ent.components.sleeper:IsAsleep())
            and not (ent.components.freezable and ent.components.freezable:IsFrozen())
    end
    local threat = closest(actor, 15, function(ent)
        return pursuing(ent)
    end, {"_combat"})
    if not threat and pursuing(actor._wickerPursuer) and actor:IsNear(actor._wickerPursuer,24) then threat=actor._wickerPursuer end
    actor._wickerPursuer=threat
    if threat then return "pursuit", threat end
    if Dark.Unsafe(actor) then return "dark" end
    local temperature = actor.components.temperature
    if temperature:IsFreezing() then return "cold" end
    if temperature:IsOverheating() then return "hot" end
    local animal=Pond.Observe(actor)
    if animal then return "pond_animals",animal end
end

local function lightSeconds(item)
    if not LIGHTS[item.prefab] or not fueled(item) then return 0 end
    local f=item.components.fueled
    return f and f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get()) or math.huge
end

local function portable(actor)
    local best,seconds,total=nil,0,0
    for _,v in ipairs(actor.components.inventory:FindItems(function(i) return LIGHTS[i.prefab] end)) do
        local n=lightSeconds(v)
        total=total+n
        if n>seconds then best,seconds=v,n end
    end
    return best,seconds,total
end

function Survival.RaidLight(house)
    local actor=house.actor
    if not Dark.RequiresLight(actor) or require("wicker_equipped_light").Active(actor) then return false end
    local lamp=portable(actor)
    if lamp and not lamp.components.equippable:IsEquipped() and equip(house,lamp) then return true end
    local function needed() return not portable(actor) and Dark.RequiresLight(actor) end
    if Dark.NearbyLamp(house,lightSeconds,true,2,needed) then return true end
    return Knowledge.Craft(house,"torch",true,needed)
end

function Survival.LightSupply(actor)
    local total,items=0,{}
    for _,v in ipairs(actor.components.inventory:FindItems(function(item) return LIGHTS[item.prefab] end)) do
        local seconds=lightSeconds(v)
        if seconds==math.huge then return nil,"unlimited" end
        total=total+seconds
        items[#items+1]=v.prefab
    end
    table.sort(items)
    return total,table.concat(items,"/")
end

local function allowedFuel(target,item)
    local f=target.components.fueled
    if not (item.components.fuel or item.components.fueler) then return false end
    if target.prefab=="minerhat" or target.prefab=="lantern" then return require("wicker_light_fuel").IsSupply(target,item) end
    return f and f:CanAcceptFuelItem(item) and (f.fueltype~=FUELTYPE.BURNABLE or item.prefab=="log" or
        item.prefab=="cutgrass" or item.prefab=="twigs" or item.prefab=="pinecone" or item.prefab=="charcoal")
end

local function torchAmount(actor,prefab)
    local r=GetValidRecipe("torch")
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==prefab then return math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
end

local function useFuel(house,target,fromStores,saveTorch,required,inspect,onAdded)
    local actor=house.actor
    -- A numeric demand is the fuel actually needed for the remaining night.
    -- Re-read it at the chest and at the fire: daylight or another player
    -- can remove the need during either native action.
    local function demand() return target:IsValid() and (not required or required()) end
    local budget=demand()
    if not budget then return false end
    local function spare(v)
        if not target:IsValid() or not v:IsValid() or not allowedFuel(target,v) then return false end
        if saveTorch then
            local need=torchAmount(actor,v.prefab)
            if need>0 and not actor.components.inventory:Has(v.prefab,need+1) then return false end
        end
        local reserved=house:reserved(v.prefab)
        return reserved==0 or (house:counts()[v.prefab] or 0)>reserved
    end
    local item,value=nil,0
    for _,v in ipairs(actor.components.inventory:FindItems(spare)) do
        local component=v.components.fuel or v.components.fueler
        local n=(component.fuelvalue or 0)*(v:GetIsWet() and TUNING.WET_FUEL_PENALTY or 1)
        if type(budget)=="number" then
            local f=target.components.fueled
            n=n*(f.bonusmult or 1)*(f.multfn and f.multfn(target,v) or 1)
            local mastery=actor.components.fuelmaster
            if mastery then n=n*mastery:GetBonusMult(v,target) end
        end
        local enough=type(budget)=="number" and value>=budget
        if n>0 and (enough and n>=budget and n<value or not enough and n>value) then item,value=v,n end
    end
    if not item and fromStores then
        local candidate
        house:eachStock(function(v)
            if not candidate and spare(v) then candidate=v.prefab end
        end)
        if candidate then
            if inspect then return true end
            if house:fetch(candidate,1,function() return demand() and target.components.fueled:GetPercent()<.4 end,spare) then return true end
        end
        local drop=closest(actor,16,function(v)
            local ii=v.components.inventoryitem
            return ii and not ii.owner and house:available(v) and spare(v) and Forage.SafePoint(actor,v:GetPosition())
        end,{"_inventoryitem"})
        if drop and (inspect or house:pickup(drop,function() return demand() and spare(drop) and target.components.fueled:GetPercent()<.4 end)) then return true end
    end
    if not item then return false end
    if inspect then return true end
    local before=target.components.fueled.currentfuel
    local function valid() return demand() and spare(item) and item.components.inventoryitem:GetGrandOwner()==actor end
    local function settled()
        if target:IsValid() and target.components.fueled.currentfuel>before then
            if onAdded then onAdded() end
            return true
        end
        return false
    end
    return house:action(target,ACTIONS.ADDFUEL,item,valid,settled) or house:action(target,ACTIONS.ADDWETFUEL,item,valid,settled)
end

function Survival.FuelForRoast(h,fire,seconds,needed,inspect)
    local function missing()
        local home=h.materialHome
        if not home or not fire:IsValid() or fire.prefab~="firepit" or fire:GetPosition():Dist(home)>20
            or not fire.components.cooker or not h:available(fire) or needed and not needed() then return end
        local f=fire.components.fueled
        if f then
            local short=(seconds+3)*f.rate*f.rate_modifiers:Get()-f.currentfuel
            if short>0 then return short end
        end
    end
    return useFuel(h,fire,true,true,missing,inspect)
end

local function walkTo(house,point,valid)
    if house.actor:GetPosition():DistSq(point)<1 or not TheWorld.Map:IsPassableAtPoint(point:Get()) then return false end
    local action=BufferedAction(house.actor,nil,ACTIONS.WALKTO,nil,point)
    action.validfn=valid
    house.submit(action)
    return true
end

local function shelterSpot(house)
    local actor=house.actor
    local under=actor.components.sheltered
    if under and (under.sheltered or under.presheltered) then return end
    local origin=actor:GetPosition()
    local best,point,dist
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,44,{"shelter"},EXCLUDE)) do
        local p=v:GetPosition()
        local d=origin:DistSq(p)
        if (not dist or d<dist) and house:available(v) and not v:HasOneOfTags("fire","smolder","stump","burnt") then
            local dir=origin-p
            local near=p+(dir:LengthSq()>0 and dir:GetNormalized() or Vector3(1,0,0))*1.35
            if Forage.SafePoint(actor,near) and TheWorld.Pathfinder:IsClear(origin.x,0,origin.z,near.x,0,near.z,
                actor.components.locomotor.pathcaps or {}) then best,point,dist=v,near,d end
        end
    end
    return best,point
end

local function getShelter(house,raining)
    local tree,near=shelterSpot(house)
    if not tree then return false end
    if house.actor:GetPosition():DistSq(near)<.16 then return false,"waiting for tree cover",1,"rain_shelter" end
    return house:walkOut(tree,near,function()
        return (not raining or TheWorld.state.israining) and tree:HasTag("shelter")
            and not tree:HasOneOfTags("fire","smolder","stump","burnt") and Forage.SafePoint(house.actor,near)
    end)
end

local function activeFire(fire)
    local burn=fire.components.burnable
    return fueled(fire) and (not burn or burn:IsBurning())
end

local function star(house,cold)
    local actor=house.actor
    local staff=house:held(cold and "opalstaff" or "yellowstaff")
    if not staff or not staff.components.finiteuses or staff.components.finiteuses:GetUses()<=0 or
        actor.components.sanity.current-TUNING.SANITY_MEDLARGE<=actor.components.sanity:GetMaxWithPenalty()*TUNING.SANITY_BECOME_SANE_THRESH then return false end
    local pos=actor:GetPosition()
    if closest(actor,12,function(v) return v.prefab==(cold and "staffcoldlight" or "stafflight") end) then return false end
    for i=0,11 do
        local angle=2*math.pi*i/12
        local pt=pos+Vector3(3.5*math.cos(angle),0,3.5*math.sin(angle))
        local function allowed()
            if not TheWorld.Map:IsPassableAtPoint(pt:Get()) or TheWorld.Map:IsGroundTargetBlocked(pt) then return false end
            if not cold then
                -- Stock star has a propagator. Leave clearance around flammable plants, structures and items.
                for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,6,nil,{"INLIMBO","FX"})) do
                    if v~=actor and (v.components.burnable or v:HasTag("player")) then return false end
                end
            end
            return true
        end
        if allowed() and house:point(pt,staff,ACTIONS.CASTSPELL,allowed) then return true end
    end
    return false
end

local function emergencyFire(house,cool)
    local actor=house.actor
    local name=cool and "coldfire" or "campfire"
    local builder,recipe=actor.components.builder,GetValidRecipe(name)
    if not recipe or not builder:KnowsRecipe(recipe) or
        not (builder:IsBuildBuffered(name) or builder:HasIngredients(recipe)) then return false end
    local pos=actor:GetPosition()
    for i=1,8 do
        local ang=i*math.pi/4
        local p=pos+Vector3(2.5*math.cos(ang),0,2.5*math.sin(ang))
        if TheWorld.Map:CanDeployRecipeAtPoint(p,recipe,0,actor) and not TheWorld.Map:IsPointNearHole(p) then
            local clear=true
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,5,nil,{"INLIMBO","FX"})) do
                if v~=actor and (v.components.burnable or v:HasTag("structure")) then clear=false; break end
            end
            if clear then
                if not builder:IsBuildBuffered(name) then builder:BufferBuild(name) end
                builder:MakeRecipeAtPoint(recipe,p,0)
                local a=actor:GetBufferedAction() or actor.components.locomotor.bufferedaction
                if a and a.action==ACTIONS.BUILD then house.submit(a,nil,true); return true end
            end
        end
    end
    return false
end

local function lighting(house)
    local actor=house.actor
    if require("wicker_equipped_light").Settling(actor) then
        return false,"waiting for the equipped lamp to illuminate the player",.6,"lamp_waking"
    end
    for _,item in ipairs(actor.components.inventory:FindItems(function(i) return lightSeconds(i)>0 end)) do
        local eq=item.components.equippable
        if eq and not eq:IsEquipped() and not eq:IsRestricted(actor) and equip(house,item) then return true end
    end
    local function needed() return not portable(actor) and Dark.Unsafe(actor) end
    if Dark.NearbyLamp(house,lightSeconds,false,3,needed) then return true end
    if Knowledge.Craft(house,"torch",true,needed) then return true end
    local function couldLight(v)
        return (WARMTH[v.prefab] or COOLING[v.prefab]) and house:available(v)
            and not (actor._wickerDarkFuel and actor._wickerDarkFuel[v])
            and v.components.fueled and v.components.fueled:GetPercent()<.25
            and v.components.burnable and (not v.components.burnable:IsBurning() or Dark.HearthRadius(v)>0)
    end
    local fire=closest(actor,6,couldLight)
    if fire and useFuel(house,fire,false,false,function() return Dark.Unsafe(actor) and couldLight(fire) end,nil,function()
        actor._wickerDarkFuel=actor._wickerDarkFuel or setmetatable({},{__mode="k"})
        actor._wickerDarkFuel[fire]=true
    end) then return true end
    local grue=actor.components.grue
    local time=grue and grue.nextHitTime or 5
    local speed=actor.components.locomotor:GetRunSpeed()
    if Dark.WalkToLight(house,math.max(3,(time-.5)*speed)) or Dark.NearbyLamp(house,lightSeconds,false,nil,needed) then return true end
    if star(house,false) or star(house,true) or emergencyFire(house,false) then return true end
    local radius=math.max(4,math.min(20,(time-2)*speed))
    if Forage.TorchMaterial(house,radius,false) then return true end
    if Dark.WalkToLight(house) then return true end
    return false,"in darkness; awaiting a reachable light, usable lamp, fuel or torch ingredients",1,"dark_light"
end

function Survival.Emergency(house, reason, threat, home)
    local actor = house.actor
    if reason == "ghost" then return Ghost.Work(house) end
    if reason=="fire" then
        local moved,why,delay,signal,blocked=Retreat.FireEscape(house,home)
        if moved then return true end
        if TheWorld.state.isnight and blocked then
            local light=portable(actor)
            if light and not light.components.equippable:IsEquipped() and equip(house,light) then return true end
            return Retreat.FireEscape(house,home,true)
        end
        return false,why,delay,signal
    end
    if reason == "pursuit" then
        if TheWorld.state.isnight then
            local carrying=false
            for _,v in pairs(actor.components.inventory.equipslots) do
                if LIGHTS[v.prefab] and fueled(v) then carrying=true; break end
            end
            if not carrying then
                local light=portable(actor)
                if light and equip(house,light) then return true end
            end
        end
        local acted,why,delay,signal=Combat.Work(house,threat)
        if acted or signal then return acted,why,delay,signal end
        return Retreat.Escape(house,threat,home)
    end
    if reason == "dark" then
        if TheWorld.state.israining then
            local kind,item=Rain.Plan(house,nil,LIGHTS,portable)
            if kind=="equip" and LIGHTS[item.prefab] and Rain.Work(house,kind,item,LIGHTS) then return true end
        end
        return lighting(house)
    end
    local warm = reason == "cold"
    if clothing(house, warm and SEASONS.WINTER or SEASONS.SUMMER) then return true end
    local fires = warm and WARMTH or COOLING
    local target = closest(actor, 45, function(v) return fires[v.prefab] and house:available(v) end)
    if target then
        if target.components.fueled and target.components.fueled:GetPercent() < .20 and useFuel(house,target,false,false,function()
            local t=actor.components.temperature
            return (warm and t:IsFreezing() or not warm and t:IsOverheating()) and target.components.fueled:GetPercent()<.20
        end) then return true end
        if activeFire(target) then
            if actor:IsNear(target,3.5) then
                return false,warm and "warming by the fire" or "cooling by the endothermic fire",1,"temperature"
            end
            if walkTo(house,target:GetPosition()) then return true end
        end
    end
    if star(house,not warm) then return true end
    if not warm and getShelter(house) then return true end
    return emergencyFire(house,not warm)
end

function Survival.ObserveForage(house,s)
    local _,seconds=portable(house.actor)
    return Forage.Observe(house,s,seconds>12)
end

Survival.Forage=Forage.Work

function Survival.NightWindow()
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

local function lightNeed(house,home)
    local actor=house.actor
    local state=TheWorld.state
    local untilDark,left=Survival.NightWindow()
    if Dark.Moonlit(actor) or state.isday and untilDark>math.min(90,TUNING.TOTAL_DAY_TIME*.2) then return false end
    local _,_,supply=portable(actor)
    local trip=home and actor:GetPosition():Dist(home)/math.max(1,actor.components.locomotor:GetRunSpeed()) or left
    local shelterLight=0
    if home then
        for _,v in ipairs(house.nearby or {}) do
            local f=v:IsValid() and v.components.fueled
            if f and (WARMTH[v.prefab] or COOLING[v.prefab]) and v:GetPosition():DistSq(home)<=18^2
                and activeFire(v) and Dark.HearthRadius(v)>0 then
                local seconds=f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get())
                shelterLight=math.max(shelterLight,seconds-math.max(untilDark,trip))
            end
        end
    end
    local goal=math.max(12,math.min(left+4,trip+18),left+4-shelterLight)
    return supply<goal
end

-- An unlit pit supplies no light and spends nothing while waiting for dark.
-- In a lit pit reserve only what is missing between now and dawn.
local function nightFireDemand(house,fire)
    local actor,state=house.actor,TheWorld.state
    if not state.isnight or not fire:IsValid() or not house:available(fire) then return end
    local _,remaining=Survival.NightWindow()
    if remaining<=0 or Dark.Moonlit(actor)
        or actor.components.playervision and actor.components.playervision:HasNightVision() then return end
    local f=fire.components.fueled
    if not f then return end
    local rate=math.max(.01,f.rate*f.rate_modifiers:Get())
    local burning=activeFire(fire)
    if burning and Dark.HearthRadius(fire)<=0 then return end
    local left=burning and f.currentfuel/rate or 0
    local eta=actor:GetPosition():Dist(fire:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed())
    if left>=remaining or left>=eta+8 then return end
    local _,_,supplied=portable(actor)
    if left+supplied>=remaining or Dark.OtherFixedLight(actor,fire,remaining) then return end
    return (remaining-left)*rate
end

local function neededFire(house,home)
    if not TheWorld.state.isnight then return end
    local actor=house.actor
    local cool=TheWorld.state.issummer and actor.components.temperature:GetCurrent()>35
    return closest(actor,26,function(v)
        return (cool and (v.prefab=="coldfire" or v.prefab=="coldfirepit")
            or not cool and (v.prefab=="campfire" or v.prefab=="firepit"))
            and (not home or v:GetPosition():DistSq(home)<=18^2) and nightFireDemand(house,v)
    end)
end

local function rainPlan(house,home)
    local kind,item=Rain.Plan(house,home,LIGHTS,portable)
    if kind=="shelter" and not shelterSpot(house) then return end
    return kind,item
end

local lampsToPack={torch=1,minerhat=2,lantern=3}
local coversToPack={umbrella=4,eyebrellahat=5,grass_umbrella=6}

local function gearToPack(house)
    local actor=house.actor
    local inv=actor.components.inventory
    local best,rank
    local travel=TheWorld.components.wicker_shard_travel
    local trip=travel and travel.trip
    local descent=trip and trip.kind=="bulbs" and trip.phase=="outbound" and not trip.stop and trip.atDescent
    local enteringCave=descent and actor:GetPosition():DistSq(Vector3(descent.x,0,descent.z))<=8^2
    for _,item in pairs(inv.equipslots) do
        local priority=lampsToPack[item.prefab] or coversToPack[item.prefab]
        if priority and (not rank or priority<rank) and house:available(item) then
            local ii,eq=item.components.inventoryitem,item.components.equippable
            local idle=lampsToPack[item.prefab] and not enteringCave and (Dark.Daylight(actor,Survival.NightWindow) or Dark.Moonlit(actor))
                or coversToPack[item.prefab] and not Rain.NeedsWornCover(actor,item) and not Climate.NeedsCover(house,item)
            if idle and ii.cangoincontainer and not ii.islockedinslot and not eq.preventunequipping
                and not GetGameModeProperty("non_item_equips") then
                if inv:CanAcceptCount(item,1)>0 then
                    best,rank=item,priority
                elseif house.needRoom then
                    house:needRoom(item)
                end
            end
        end
    end
    return best
end

local function refuelLamp(house,home,inspect)
    local nearStock=home and house.actor:GetPosition():DistSq(home)<=require("wicker_storage").RADIUS^2
    for _,name in ipairs({"minerhat","lantern"}) do
        local lamp=house:held(name)
        if lamp and lamp.components.fueled:GetPercent()<.3 and useFuel(house,lamp,nearStock,false,
            function() return lamp.components.fueled:GetPercent()<.3 end,inspect) then
            return name=="minerhat" and "low miner hat fuel" or "low lantern fuel"
        end
    end
end

function Survival.PreparationReason(house,home)
    local actor=house.actor
    local upcoming=Climate.Local(house)
    if upcoming then return upcoming.reason end
    if rainPlan(house,home) then return "rain exposure" end
    local gear=gearToPack(house)
    if gear then return lampsToPack[gear.prefab] and "save "..gear.prefab.." fuel for nightfall" or "pack unused rain gear" end
    local fuel=refuelLamp(house,home,true)
    if fuel then return fuel end
    if lightNeed(house,home) then return "insufficient light for the return trip" end
    if neededFire(house,home) then return "campfire fuel will run out" end
end

function Survival.HoldShelter(actor)
    return Rain.HoldShelter(actor) or Rain.HoldAtLight(actor)
end

function Survival.HoldNightLight(actor)
    if not TheWorld.state.isnight or not actor:IsInLight() or Dark.Moonlit(actor) then return false end
    local _,_,supply=portable(actor)
    if supply>=3 or actor.components.playervision and actor.components.playervision:HasNightVision() then return false end
    -- At the start of stock night the daylight fades over several seconds.
    -- Spend that time gathering torch supplies unless a lasting source
    -- actually covers this position.
    return Dark.AtRainRefuge(actor)
end

function Survival.Prepare(house,home,requiredLight,requiredClimate)
    local actor=house.actor
    local upcoming=Climate.Local(house) or requiredClimate
    if upcoming and not (Dark.RequiresLight(actor) and (lightNeed(house,home) or requiredLight)) then
        local acted,why,delay,signal=Climate.Work(house,home,upcoming,useFuel)
        if acted or why then return acted,why,delay,signal end
    end
    local rain,item=rainPlan(house,home)
    if rain=="shelter" then
        local acted,why,delay,signal=getShelter(house,true)
        if acted or why then return acted,why,delay,signal end
    elseif rain and rain~="hold" and rain~="hold_light" then
        local acted,why,delay,signal=Rain.Work(house,rain,item,LIGHTS)
        if acted or why then return acted,why,delay,signal end
    end
    local gear=gearToPack(house)
    if gear and house:inventoryAction(gear,ACTIONS.UNEQUIP,function()
        return gearToPack(house)==gear
    end,"STOW_UNUSED_GEAR") then return true end
    if refuelLamp(house,home,false) then return true end
    if rain=="hold_light" then
        local _,untilDawn=Survival.NightWindow()
        if item.seconds<untilDawn+5 then
            local f=item.source.components.fueled
            if f and f:GetPercent()<.4 and useFuel(house,item.source,false,false,function()
                return nightFireDemand(house,item.source)
            end) then return true end
            local function needsLamp() return not portable(actor) and Dark.RequiresLight(actor) end
            if Dark.NearbyLamp(house,lightSeconds,true,nil,needsLamp) then return true end
            if needsLamp() and Knowledge.Craft(house,"torch",true,needsLamp) then return true end
        end
        return Rain.Work(house,rain,item,LIGHTS)
    end
    local needsLight=requiredLight or lightNeed(house,home)
    if needsLight then
        local function shortage()
            if type(requiredLight)=="number" then
                local _,_,seconds=portable(actor)
                if seconds<requiredLight then return true end
            elseif requiredLight and not portable(actor) then return true end
            return lightNeed(house,home)
        end
        if not shortage() then return false end
        if Dark.NearbyLamp(house,lightSeconds,true,nil,shortage) then return true end
        if Survival.HoldNightLight(actor) then
            if Knowledge.Craft(house,"torch",true,shortage) then return true end
            local near=closest(actor,3.5,function(v) return (WARMTH[v.prefab] or COOLING[v.prefab])
                and v.components.fueled and v.components.fueled:GetPercent()<.25 end)
            if near and useFuel(house,near,false,false,function() return nightFireDemand(house,near) end) then return true end
            return false,"sheltering in light until dawn or a lamp becomes available",2,"dark_light"
        end
        if home then
            local source
            house:eachStock(function(v,held)
                local keep=not held and house:reserved(v.prefab)
                if not held and lightSeconds(v)>12 and (keep==0 or (house:counts()[v.prefab] or 0)>keep)
                    and Dark.WorkAccess(actor,v.components.inventoryitem.owner) then source=v.prefab end
            end)
            if source then
                local _,held=actor.components.inventory:Has(source,1)
                if house:fetch(source,held+1,shortage) then return true end
            end
        end
        if Knowledge.Craft(house,"torch",true,shortage) or house:craft("torch",shortage)
            or Forage.TorchMaterial(house,TheWorld.state.isnight and 15 or 44,home~=nil) then return true end
    end
    local fire=neededFire(house,home)
    if fire and useFuel(house,fire,home~=nil,needsLight,function() return nightFireDemand(house,fire) end) then return true end
    if needsLight then
        if TheWorld.state.isnight and Dark.NearbyLamp(house,lightSeconds) then return true end
        if home and actor:GetPosition():DistSq(home)>12^2 then return house:homeward(home) end
        return false,"awaiting torch supplies or safe fuel",3,"dark_light"
    end
    if rain=="hold" then return Rain.Work(house,rain,item,LIGHTS) end
end

require("wicker_wetcold").Install(Survival)
require("wicker_summer").Install(Survival)
return Survival
