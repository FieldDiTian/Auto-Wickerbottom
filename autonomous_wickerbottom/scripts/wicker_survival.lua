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
local WARMTH = {firepit=true, campfire=true, stafflight=true, dragonflyfurnace=true}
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
        if delta > gain and not (worn and LIGHTS[worn.prefab] and Dark.NeedsEquippedLight(house.actor,worn,item)) then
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

local PURSUIT_STALEMATE=30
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
    local shade=require("wicker_brightshade").Near(actor:GetPosition())
    if shade then return "brightshade",shade end
    -- A creature that keeps her targeted but neither closes in nor lands a
    -- hit for half a minute (blocked by a wall, water or its leash) is a
    -- stalemate, not a chase. It must not pin her in place while cold,
    -- hunger or darkness keep costing health.
    local watch=actor._wickerPursuitWatch or setmetatable({},{__mode="k"})
    actor._wickerPursuitWatch=watch
    local function stale(ent)
        local now,d=GetTime(),math.sqrt(actor:GetDistanceSqToInst(ent))
        local w=watch[ent]
        local hit=ent==actor._wickerLastAttacker and actor._wickerHitTime or -math.huge
        if not w or hit>w.hit or d<w.closest-2 then
            watch[ent]={since=now,closest=d,hit=hit}
            return false
        end
        return now-w.since>=PURSUIT_STALEMATE
    end
    -- Full-moon gestalts lock onto players but deal no damage: not a chase.
    local function pursuing(ent)
        return ent and not Pond.Kind(ent) and ent:IsValid() and not ent:HasTag("brightmare_gestalt")
            and ent.components.combat and (ent.components.combat.target==actor
            or ent==actor._wickerLastAttacker and GetTime()-actor._wickerHitTime<2)
            and not (ent.components.health and ent.components.health:IsDead())
            and not (ent.components.sleeper and ent.components.sleeper:IsAsleep())
            and not (ent.components.freezable and ent.components.freezable:IsFrozen())
            and not stale(ent)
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

function Survival.DuskTorch(h)
    if not TheWorld.state.isdusk or TheWorld:HasTag("cave") then return false end
    local _,night=Survival.NightWindow(h.actor)
    if night<=0 or (Survival.LightSupply(h.actor) or math.huge)>6 then return false end
    local plan=Knowledge.Plan(h,"torch",true)
    return plan and plan.kind=="craft"
end

function Survival.RaidLight(house,raid)
    local actor=house.actor
    local safeToPack=not raid or not raid.boss or not raid.boss:IsValid() or not actor:IsNear(raid.boss,24)
    if safeToPack and Survival.DuskTorch(house) and Knowledge.Craft(house,"torch",true) then return true end
    if safeToPack and not TheWorld.state.isnight then
        local torch=Survival.DayTorch(house)
        if torch and house:inventoryAction(torch,ACTIONS.UNEQUIP,function()
            return Survival.DayTorch(house)==torch
        end,"STOW_RAID_TORCH") then return true end
        -- A lantern or miner hat left on from the night goes away too.
        local lamp=Survival.IdleLamp(house)
        if lamp and house:inventoryAction(lamp,ACTIONS.UNEQUIP,function()
            return Survival.IdleLamp(house)==lamp
        end,"STOW_RAID_LAMP") then return true end
    end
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
    local fuel=item.components.fuel or item.components.fueler
    if not fuel then return false end
    if target.prefab=="minerhat" or target.prefab=="lantern" then return require("wicker_light_fuel").IsSupply(target,item) end
    return f and f:CanAcceptFuelItem(item) and (f.fueltype~=FUELTYPE.BURNABLE or
        f.secondaryfueltype and f.secondaryfueltype==fuel.fueltype or item.prefab=="log" or item.prefab=="driftwood_log" or item.prefab=="glommerfuel" or
        item.prefab=="cutgrass" or item.prefab=="twigs" or item.prefab=="pinecone" or item.prefab=="charcoal")
end

local function torchAmount(actor,prefab)
    local r=GetValidRecipe("torch")
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==prefab then return math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
end

-- Two fresh field fires can be needed during the same Deerclops warning.
function Survival.WinterCampGrass(actor)
    local recipe=TheWorld.state.iswinter and GetValidRecipe("campfire")
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do
        if ing.type=="cutgrass" then return 2*math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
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
    local function spare(v,fromStock)
        if not target:IsValid() or not v:IsValid() or not allowedFuel(target,v) then return false end
        if v.components.edible and actor.components.eater:PrefersToEat(v) and v.components.edible:GetHunger(actor)>0
            and actor.components.hunger:GetPercent()<.40 then return false end
        local temp=actor.components.temperature
        local freezingAtHearth=WARMTH[target.prefab] and temp and temp.IsFreezing
            and (temp:IsFreezing() or house.rewarming and temp:GetCurrent()<12)
        if saveTorch and not fromStock and not freezingAtHearth then
            local need=torchAmount(actor,v.prefab)
            if need>0 and not actor.components.inventory:Has(v.prefab,need+1) then return false end
        end
        local reserved=house:reserved(v.prefab)
        return reserved==0 or (house:counts()[v.prefab] or 0)>reserved
    end
    local item,value=nil,0
    local function consider(v)
        if item and v.prefab=="glommerfuel" and item.prefab~="glommerfuel" then return end
        local component=v.components.fuel or v.components.fueler
        local n=(component.fuelvalue or 0)*(v:GetIsWet() and TUNING.WET_FUEL_PENALTY or 1)
        if type(budget)=="number" then
            local f=target.components.fueled
            n=n*(f.bonusmult or 1)*(f.multfn and f.multfn(target,v) or 1)
            local mastery=actor.components.fuelmaster
            if mastery then n=n*mastery:GetBonusMult(v,target) end
        end
        local enough=type(budget)=="number" and value>=budget
        if n>0 and (item and item.prefab=="glommerfuel" and v.prefab~="glommerfuel" or
            enough and n>=budget and n<value or not enough and n>value) then item,value=v,n end
    end
    for _,v in ipairs(actor.components.inventory:FindItems(function(v) return spare(v,false) end)) do consider(v) end
    if not item and fromStores then
        -- A trip to a chest should also bring fuel for the next top-up.
        -- Comparing loose items in the pack only needs the current shortfall.
        if type(budget)=="number" and (WARMTH[target.prefab] or COOLING[target.prefab]) then
            budget=math.max(budget,4*TUNING.SEG_TIME)
        end
        house:eachStock(function(v,held)
            local owner=v.components.inventoryitem and v.components.inventoryitem.owner
            if not held and (not owner or house:available(owner)) and spare(v,true) then consider(v) end
        end)
        if item then
            if inspect then return true end
            local candidate=item.prefab
            local qty=1
            if type(budget)=="number" then
                qty=math.min(math.ceil(budget/value),math.max(1,(house:counts()[candidate] or 0)-house:reserved(candidate)))
                if candidate=="log" and (WARMTH[target.prefab] or COOLING[target.prefab]) then
                    qty=math.max(qty,math.min(Climate.WoodGoal(),(house:counts().log or 0)-house:reserved("log")))
                elseif candidate=="nitre" and COOLING[target.prefab] then
                    -- Keep enough nitre for two more visits before crossing the settlement again.
                    qty=math.max(qty,math.min(3,(house:counts().nitre or 0)-house:reserved("nitre")))
                end
            end
            local function stillShort()
                local missing=demand()
                return missing and (type(missing)=="number" or target.components.fueled:GetPercent()<.4)
            end
            local keep=saveTorch and torchAmount(actor,candidate) or 0
            if house:fetch(candidate,qty+keep,stillShort,function(v) return spare(v,true) end) then return true end
            item=nil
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

Survival.UseFuel=useFuel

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
                -- The stock dwarf star heats and ignites anything flammable
                -- around it for three and a half days. Never call one inside
                -- the base (the home hearth, furnace or a torch serve there),
                -- and keep it well clear of anything that burns.
                local home=house.materialHome
                if home and require("wicker_home_range").Contains(home,pt,require("wicker_storage").RADIUS+8) then return false end
                for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,8,nil,{"INLIMBO","FX"})) do
                    if v~=actor and (v.components.burnable or v:HasTag("player") or v:HasTag("structure")) then return false end
                end
            end
            return true
        end
        if allowed() and house:point(pt,staff,ACTIONS.CASTSPELL,allowed) then return true end
    end
    return false
end

-- A vanilla prebuilt campfire travels with the player when a raid or a
-- food trip takes her beyond the reach of the established hearth.
function Survival.FireKit(h,home)
    if not home or not TheWorld.state.isday or not TheWorld.state.season or not GetValidRecipe then return end
    local a=h.actor
    if a:GetPosition():DistSq(home)>28^2 or a.components.hunger:GetPercent()<.40 then return end
    local name=TheWorld.state.season=="summer" and "coldfire" or "campfire"
    local recipe=GetValidRecipe(name)
    local builder=a.components.builder
    if not recipe or builder:IsBuildBuffered(name) or not builder:KnowsRecipe(recipe) then return end
    local plan=Knowledge.PlanPlacement(h,recipe)
    if not plan then return end
    if plan.kind=="fetch" or plan.kind=="craft" and plan.recipe==recipe then return plan end
end

function Survival.PackFireKit(h,home)
    local plan=Survival.FireKit(h,home)
    if not plan then return false end
    if plan.kind=="fetch" then
        return h:fetch(plan.prefab,plan.total,function()
            local again=Survival.FireKit(h,home)
            return again and again.kind=="fetch" and again.prefab==plan.prefab
        end)
    end
    local builder=h.actor.components.builder
    local name=plan.recipe.name
    builder:BufferBuild(name)
    if builder:IsBuildBuffered(name) then
        print("[Wickerbot] PREBUILT "..name.." for travel")
        return true
    end
    return false
end

local function emergencyFire(house,cool,raid)
    local actor=house.actor
    local name=cool and "coldfire" or "campfire"
    local builder,recipe=actor.components.builder,GetValidRecipe(name)
    if not recipe or not builder:KnowsRecipe(recipe) or
        not (builder:IsBuildBuffered(name) or builder:HasIngredients(recipe)) then return false end
    local pos=actor:GetPosition()
    local grue=actor.components.grue
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local function canPlace(p,dist)
        if raid and not require("wicker_raid").AllowsApproach(raid,pos,p) then return false end
        if not TheWorld.Map:CanDeployRecipeAtPoint(p,recipe,0,actor) or require("wicker_land_navigation").NearHole(TheWorld.Map,p) then return false end
        if dist>2.5 then
            if grue and grue.level~=nil and not actor:IsInLight() and (grue.nextHitTime or 0)<dist/speed+2 then return false end
            if not require("wicker_land_navigation").Leg(actor,pos,p,true) then return false end
            local steps=math.ceil(dist/3)
            for i=1,steps do
                if not Forage.SafePoint(actor,pos+(p-pos)*(i/steps)) then return false end
            end
        end
        if not cool then
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,5,nil,{"INLIMBO","FX"})) do
                if v~=actor and v.components.burnable then return false end
            end
        end
        return true
    end
    -- A crowded farm can block every placement at the survivor's feet.
    -- The stock builder walks to an open site when the kit is already buffered.
    for _,dist in ipairs({2.5,6,10,16,22}) do
        for i=1,12 do
            local angle=i*math.pi/6
            local p=pos+Vector3(dist*math.cos(angle),0,dist*math.sin(angle))
            if canPlace(p,dist) then
                if not builder:IsBuildBuffered(name) then builder:BufferBuild(name) end
                if not builder:IsBuildBuffered(name) then return false end
                builder:MakeRecipeAtPoint(recipe,p,0)
                local a=actor:GetBufferedAction() or actor.components.locomotor.bufferedaction
                if a and a.action==ACTIONS.BUILD then house.submit(a,nil,true); return true end
                if not builder:IsBuildBuffered(name) then return true end
            end
        end
    end
    return false
end

-- A Scaled Furnace heats forever without fuel. While one is within a short
-- walk, go back to it instead of spending logs and grass on a campfire.
local FURNACE_WALK=20 -- seconds of running
local function furnaceWarmth(h,raid)
    local actor=h.actor
    local p=actor:GetPosition()
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,speed*FURNACE_WALK,{"HASHEATER"},{"INLIMBO","burnt"})) do
        if v.prefab=="dragonflyfurnace" and v.components.heater and h:available(v)
            and (not raid or require("wicker_raid").AllowsApproach(raid,p,v:GetPosition())) then
            local d=p:Dist(v:GetPosition())
            if not dist or d<dist then best,dist=v,d end
        end
    end
    if not best then return end
    if dist<=3.5 then return false,"warming at the Scaled Furnace",1,"temperature" end
    local q=best:GetPosition()
    local point=q+(p-q)*(2.2/dist)
    local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
    if not Forage.SafeLeg(actor,p,point,dark) then
        local path=Forage.FieldRoute(actor,p,point,dark)
        point=path and path[1]
    end
    if not point or not Forage.SafePoint(actor,point) then return end
    print(string.format("[Wickerbot] WARMTH walk to dragonflyfurnace dist=%.0f temp=%.1f",dist,actor.components.temperature:GetCurrent()))
    return h:walkOut(best,point,function()
        return best:IsValid() and Forage.SafePoint(actor,point)
            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),point))
    end)
end

function Survival.FieldWarmth(h,home,raid)
    local actor=h.actor
    local t=actor.components.temperature
    -- A raid or an empty home hearth can leave a resident freezing inside camp.
    if not home or not raid and actor:GetPosition():DistSq(home)<24^2 and t:GetCurrent()>3 then return false end
    local p=actor:GetPosition()
    local seekFire=t:GetCurrent()<20 and t.rate and t.rate<0
    local radius=seekFire and 60 or 7
    local fires=TheSim:FindEntities(p.x,0,p.z,radius,{"campfire"},{"INLIMBO","burnt"})
    local saved=h.fieldFire
    local returnForFuel=false
    if raid and TheWorld.state.iswinter and saved and saved:IsValid() and saved.components.fueled
        and saved.components.burnable:IsBurning() and not actor:IsNear(saved,12) and t.rate and t.rate<0 then
        local builder=actor.components.builder
        local recipe=GetValidRecipe("campfire")
        if recipe and not builder:IsBuildBuffered("campfire") and not builder:HasIngredients(recipe) then
            local trip=p:Dist(saved:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed())
            local fuel=saved.components.fueled
            local remaining=fuel.currentfuel/math.max(.01,fuel.rate*fuel.rate_modifiers:Get())
            returnForFuel=remaining>trip and (remaining<2*trip+18 or trip>7 and t:GetCurrent()<40)
        end
    end
    if saved and saved:IsValid() and not actor:IsNear(saved,7) and (returnForFuel or actor:IsNear(saved,35) and t:GetCurrent()<20) then
        local seen=false
        for _,v in ipairs(fires) do if v==saved then seen=true; break end end
        if not seen then fires[#fires+1]=saved end
    end
    if seekFire then table.sort(fires,function(a,b) return actor:GetDistanceSqToInst(a)<actor:GetDistanceSqToInst(b) end) end
    for _,v in ipairs(fires) do
        local f=v.components.fueled
        if WARMTH[v.prefab] and f and h:available(v) and (not raid or require("wicker_raid").AllowsApproach(raid,p,v:GetPosition())) then
            h.fieldFire=v
            local function demand()
                if not v:IsValid() or not actor:IsNear(v,7) or t:GetCurrent()>48 then return end
                local missing=f.maxfuel*.75-f.currentfuel
                if missing>f.maxfuel*.20 then return missing end
            end
            if useFuel(h,v,false,true,demand) then return true end
            local burning=v.components.burnable and v.components.burnable:IsBurning()
            local function canRelight()
                return seekFire and t:GetCurrent()<24 and v.prefab=="firepit"
                    and useFuel(h,v,false,true,function() return f.maxfuel*.75 end,true)
            end
            if burning or canRelight() then
                local q=v:GetPosition()
                local d=p:Dist(q)
                if d>2.2 and (t:GetCurrent()<24 and t.rate<0 or v==saved and returnForFuel) then
                    local point=q+(p-q)*(1.6/d)
                    if d>7 then
                        local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
                        if not Forage.SafeLeg(actor,p,point,dark) then
                            local path=Forage.FieldRoute(actor,p,point,dark)
                            point=path and path[1]
                        end
                    end
                    if point and Forage.SafePoint(actor,point) then
                        return h:walkOut(v,point,function() return v:IsValid() and (v.components.burnable:IsBurning() or canRelight())
                            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),point)) end)
                    end
                end
                if raid and d<=2.2 and t:GetCurrent()<30
                    and (t:GetCurrent()<18 or p:Dist(home)>45)
                    and (not raid.boss or not raid.boss:IsValid() or not actor:IsNear(raid.boss,24)) then
                    return "continue"
                end
                return false
            end
        end
    end
    if t:GetCurrent()>14 or t.rate>=0 and t:GetCurrent()+(t.delta or 0)>8 then return false end
    local walked,why,delay,signal=furnaceWarmth(h,raid)
    if walked~=nil then return walked,why,delay,signal end
    if emergencyFire(h,false,raid) then return true end
    local builder,recipe=actor.components.builder,GetValidRecipe("campfire")
    if not recipe or not builder:KnowsRecipe(recipe) or builder:IsBuildBuffered("campfire")
        or builder:HasIngredients(recipe) then return false end
    local inv=actor.components.inventory
    local missing={}
    for _,ingredient in ipairs(recipe.ingredients) do
        local n=math.max(1,RoundBiasedUp(ingredient.amount*builder.ingredientmod))
        if not inv:Has(ingredient.type,n) then missing[ingredient.type]=n end
    end
    local function accessible(v)
        return v:IsValid() and not v.components.inventoryitem.owner and v.components.inventoryitem.canbepickedup
            and h:available(v) and inv:CanAcceptCount(v,1)>0 and not inv:Has(v.prefab,missing[v.prefab])
            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),v:GetPosition()))
            and Forage.SafeLeg(actor,actor:GetPosition(),v:GetPosition(),false)
            and (not TheWorld.state.isnight or Dark.WorkAccess(actor,v))
    end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"_inventoryitem"},EXCLUDE)) do
        if missing[v.prefab] and accessible(v) and h:pickup(v,function() return accessible(v) end,nil,"COLLECT_FIRE_INGREDIENT") then return true end
    end
    return false
end

function Survival.RaidSupplies(h,raid,lightingOnly)
    local actor=h.actor
    local state=TheWorld.state
    if state.isnight or not raid or not raid.center then return false end
    local p=actor:GetPosition()
    local winter=state.season=="winter"
    local drops=TheSim:FindEntities(p.x,0,p.z,winter and 132 or 64,nil,EXCLUDE,{"_inventoryitem","pickable","CHOP_workable"})
    if #drops==0 then return false end
    local dusk,night=Survival.NightWindow()
    if dusk<6 then return false end
    local lampShort=night>0 and (Survival.LightSupply(actor) or math.huge)<night+6
    local inv=actor.components.inventory
    local campNeed={}
    local recipe=winter and GetValidRecipe("campfire")
    local builder=actor.components.builder
    if recipe and not builder:IsBuildBuffered("campfire") then
        for _,ingredient in ipairs(recipe.ingredients) do
            local amount=math.max(1,RoundBiasedUp(ingredient.amount*builder.ingredientmod))
            if not inv:Has(ingredient.type,amount) then campNeed[ingredient.type]=amount end
        end
    end
    local missingCamp=next(campNeed)~=nil
    if lightingOnly and not lampShort and not missingCamp then return false end
    -- A cold survivor with a torch still needs a fire. Scan farther for
    -- its missing ingredients while there is daylight for the return trip.
    local radius=missingCamp and math.max(64,math.min(132,(dusk-10)*actor.components.locomotor:GetRunSpeed()/2)) or 64
    local wanted={log=winter and require("wicker_climate").WoodGoal() or 4}
    if winter then
        wanted.driftwood_log=6
        if not h:held("axe") and not h:held("goldenaxe") then wanted.flint=2 end
    end
    for _,name in ipairs({"cutgrass","twigs"}) do
        wanted[name]=torchAmount(actor,name)*math.max(2,math.ceil(night/60)+1)
    end
    if winter then wanted.twigs=math.max(wanted.twigs,22) end
    if winter then wanted.cutgrass=wanted.cutgrass+Survival.WinterCampGrass(actor) end
    local route=require("wicker_raid")
    local function resource(v)
        local c=v.components
        local ii=c.inventoryitem
        if ii and not ii.owner and ii.canbepickedup and inv:CanAcceptCount(v,1)>0 then return v.prefab,"pickup" end
        if c.pickable and c.pickable.caninteractwith and c.pickable:CanBePicked()
            and (winter or lampShort and (c.pickable.product=="cutgrass" or c.pickable.product=="twigs")) then return c.pickable.product,"pick" end
        if not winter then return end
        local w=c.workable
        if (v.prefab=="evergreen" or v.prefab=="deciduoustree") and not v:HasOneOfTags("stump","burnt","fire","smolder")
            and w and w:CanBeWorked() and w:GetWorkAction()==ACTIONS.CHOP and dusk>30 and h:canReceive("log")
            and (h:held("axe") or h:held("goldenaxe") or Knowledge.Plan(h,"axe",true)) then return "log","chop" end
    end
    local function safe(v)
        if not v:IsValid() or not h:available(v) then return end
        local from,to=actor:GetPosition(),v:GetPosition()
        local distance=from:DistSq(to)
        if distance>radius^2 then return end
        local product,kind=resource(v)
        local lamp=lampShort and kind=="pickup" and lightSeconds(v)>5
            and v.components.equippable and not v.components.equippable:IsRestricted(actor)
            and require("wicker_spare_gear").Unclaimed(h,v)
        if kind=="chop" and missingCamp and not campNeed.log and actor.components.temperature:GetCurrent()<20 then return end
        if not lamp and (not wanted[product] or inv:Has(product,wanted[product])) then return end
        if lightingOnly and not lamp and not campNeed[product] and not (lampShort and (product=="twigs" or product=="cutgrass")) then return end
        if distance>64^2 and not campNeed[product] then return end
        if not winter and not lampShort and from:DistSq(to)>26^2 then return end
        if not route.AllowsApproach(raid,from,to) or not TheWorld.Pathfinder:IsClear(from.x,0,from.z,to.x,0,to.z,actor.components.locomotor.pathcaps or {})
            or TheWorld.state.isnight or Survival.NightWindow()<from:Dist(to)/math.max(1,actor.components.locomotor:GetRunSpeed())+5 then return end
        local steps=math.max(1,math.ceil(from:Dist(to)/3))
        for i=1,steps do if not Forage.SafePoint(actor,from+(to-from)*(i/steps)) then return end end
        return kind,product,lamp
    end
    local best,kind,product,score
    for _,v in ipairs(drops) do
        local k,id,lamp=safe(v)
        if k then
            local value=p:Dist(v:GetPosition())+(k=="chop" and 12 or k=="pick" and 3 or 0)
            if lamp then value=value-math.min(75,lightSeconds(v))
            elseif lampShort and (id=="cutgrass" or id=="twigs") and not inv:Has(id,torchAmount(actor,id)) then
                value=value-48
            elseif campNeed[id] then
                value=value-64
            end
            if not score or value<score then best,kind,product,score=v,k,id,value end
        end
    end
    if not best then return false end
    local function needed() return safe(best)==kind end
    if kind=="pickup" then return h:pickup(best,needed,nil,"GATHER_RAID_SUPPLIES") end
    if kind=="chop" then
        if not h:held("axe") and not h:held("goldenaxe") and Knowledge.Craft(h,"axe",true,needed) then return true end
        return h:work(best,ACTIONS.CHOP,"axe",needed)
    end
    local _,before=inv:Has(product,1)
    return h:action(best,ACTIONS.PICK,nil,needed,function() return select(2,inv:Has(product,1))>before end,"PICK_RAID_SUPPLIES")
end

local function thermalFallback(house,hot)
    if Climate.LeaveExposure(house,hot) then return true end
    if hot then
        if emergencyFire(house,true) then return true end
        local acted,why,delay,signal=getShelter(house)
        -- Shade slows further heating. Continued overheating needs active cooling.
        if acted then return true end
        local t=house.actor.components.temperature
        if why and t.rate<0 and t:GetCurrent()+t.delta<t.overheattemp-2 then return acted,why,delay,signal end
    end
    if not hot then
        local walked,why,delay,signal=furnaceWarmth(house)
        if walked~=nil then return walked,why,delay,signal end
    end
    if star(house,hot) then return true end
    return emergencyFire(house,hot)
end

local function lighting(house)
    local actor=house.actor
    if require("wicker_equipped_light").Settling(actor) then
        return false,"waiting for the equipped lamp to illuminate the player",.6,"lamp_waking"
    end
    -- A refillable lantern or miner hat before a torch, then the longest-lasting.
    local lamps=actor.components.inventory:FindItems(function(i) return lightSeconds(i)>0 end)
    table.sort(lamps,function(a,b)
        local ta,tb=a.prefab=="torch",b.prefab=="torch"
        if ta~=tb then return tb end
        local sa,sb=lightSeconds(a),lightSeconds(b)
        if sa~=sb then return sa>sb end
        return a.GUID<b.GUID
    end)
    for _,item in ipairs(lamps) do
        local eq=item.components.equippable
        local worn=eq and eq.equipslot and actor.components.inventory.equipslots[eq.equipslot]
        if eq and not eq:IsEquipped() and not eq:IsRestricted(actor)
            and not (worn and worn.prefab==item.prefab and lightSeconds(worn)>0) and equip(house,item) then
            actor._wickerDarkLampAt=GetTime()
            return true
        end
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
    if star(house,false) or star(house,true) then return true end
    -- Summer preparation buffers an endothermic fire. It also gives native
    -- light, including in a crowded camp where an ordinary fire could spread.
    local builder=actor.components.builder
    local cool=builder and builder.IsBuildBuffered and builder:IsBuildBuffered("coldfire") and actor.components.temperature:GetCurrent()>12
    if cool and emergencyFire(house,true) or emergencyFire(house,false) then return true end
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
        if TheWorld.state.isnight and blocked and Dark.RequiresLight(actor) then
            local light=portable(actor)
            if light and not light.components.equippable:IsEquipped() and equip(house,light) then return true end
            return Retreat.FireEscape(house,home,true)
        end
        return false,why,delay,signal
    end
    if reason=="brightshade" then return Retreat.Escape(house,threat,home) end
    if reason == "pursuit" then
        if (TheWorld.state.isnight or TheWorld.state.isdusk and (not threat or not actor:IsNear(threat,12))) and Survival.RaidLight(house) then return true end
        local acted,why,delay,signal=Combat.Work(house,threat)
        if not acted and signal and Dark.Unsafe(actor) then return lighting(house) end
        if acted or signal then return acted,why,delay,signal end
        acted,why,delay,signal=Retreat.Escape(house,threat,home)
        if not acted and Dark.Unsafe(actor) then return lighting(house) end
        return acted,why,delay,signal
    end
    if reason == "dark" then
        if TheWorld.state.israining then
            local kind,item=Rain.Plan(house,nil,LIGHTS,portable)
            if kind=="equip" and LIGHTS[item.prefab] and Rain.Work(house,kind,item,LIGHTS) then return true end
        end
        return lighting(house)
    end
    local warm = reason == "cold"
    if Climate.ShedInsulation(house,not warm) then return true end
    if clothing(house, warm and SEASONS.WINTER or SEASONS.SUMMER) then return true end
    local function exposed()
        local t=actor.components.temperature
        return warm and t:IsFreezing() or not warm and t:IsOverheating()
    end
    local moved,resting=Climate.SeekSource(house,home,reason,exposed,useFuel)
    if moved then return true end
    if resting then return false,warm and "warming by the heat source" or "cooling beside a cold source",1,"temperature" end
    return thermalFallback(house,not warm)
end

function Survival.ObserveForage(house,s)
    local _,seconds=portable(house.actor)
    return Forage.Observe(house,s,seconds>12)
end

Survival.Forage=Forage.Work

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

local function lightNeed(house,home)
    local actor=house.actor
    local state=TheWorld.state
    local untilDark,left=Survival.NightWindow()
    if left==0 then return false end
    if state.isnight and Dark.LitHere(actor) or Dark.Moonlit(actor) or state.isday and untilDark>math.min(90,TUNING.TOTAL_DAY_TIME*.2) then return false end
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

-- When daylight is running out, take the materials for a real lamp
-- while there is still enough light to reach them.
function Survival.BackupLamp(house,home)
    if not home or TheWorld.state.isnight or not (TheWorld.state.season or TheWorld.state.isspring or TheWorld.state.issummer) then return false end
    local _,_,seconds=portable(house.actor)
    local dark,night=Survival.NightWindow()
    if dark<40 or night==0 or seconds>=math.min(night+10,100)
        or house.actor.components.hunger:GetPercent()<(seconds>0 and .40 or .24) or Survival.HomeLamp(house,home) then return false end
    if Knowledge.Plan(house,"torch",true) then return "craft" end
    local localMaterial=Forage.LocalTorchMaterial(house,seconds==0)
    if localMaterial then return localMaterial end
    if house.actor:GetPosition():DistSq(home)>136^2 then return false end
    if Knowledge.Plan(house,"torch") then return "craft" end
    local radius=math.min(124,math.max(0,(dark-40)*house.actor.components.locomotor:GetRunSpeed()*.45))
    local plan=Forage.VisibleTorchMaterial(house,radius,home)
    if plan and TheWorld.state.issummer and house.summerPit and house.summerPit:IsValid() then
        local goal=plan.entity:GetPosition()
        local refuge=house.summerPit:GetPosition()
        local seconds=(plan.distance+goal:Dist(refuge))/math.max(1,house.actor.components.locomotor:GetRunSpeed())+12
        if Climate.Trip(house,refuge,seconds,plan) then return false end
    end
    return plan
end

function Survival.MakeBackupLamp(house,home)
    local plan=Survival.BackupLamp(house,home)
    if plan=="craft" then
        return Knowledge.Craft(house,"torch",false,function() return Survival.BackupLamp(house,home)=="craft" end)
    end
    if plan then return Forage.Work(house,nil,plan) end
end

function Survival.NeedsNightSupplies(house,home)
    return home and (TheWorld.state.season or TheWorld.state.issummer or TheWorld.state.isspring)
        and not TheWorld:HasTag("cave") and lightNeed(house,home)
end

-- An unlit pit supplies no light and spends nothing while waiting for dark.
-- In a lit pit reserve only what is missing between now and dawn.
local function nightFireDemand(house,fire)
    local actor,state=house.actor,TheWorld.state
    if not state.isnight or not fire:IsValid() or not house:available(fire) then return end
    local _,remaining=Survival.NightWindow(actor)
    if remaining<=0 or Dark.Moonlit(actor)
        or actor.components.playervision and actor.components.playervision:HasNightVision() then return end
    local f=fire.components.fueled
    if not f then return end
    if Dark.LitHere(actor) and (not activeFire(fire) or Dark.ExternalEmitterAt(actor,actor:GetPosition(),fire)) then return end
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

-- Any other worn hat or garment stays on only while it does something now:
-- goggles in a storm, warmth in winter, cooling or rain cover while needed,
-- general armor, or a sanity bonus while her sanity is low. Otherwise it
-- goes back into the pack (tidying takes it home), so she does not walk
-- around in whatever she last picked up.
local function servesNow(house,item)
    local actor=house.actor
    local c=item.components
    -- Something she put on herself stays on for two minutes, so a passing
    -- forecast does not take it off and put it back on again.
    if item._wickerEquippedAt and GetTime()-item._wickerEquippedAt<120 then return true end
    if item:HasTag("goggles") and require("wicker_season_gear").InStorm(actor) then return true end
    local ins=c.insulator
    if ins then
        local amount,season=ins:GetInsulation()
        local s=TheWorld.state
        local t=actor.components.temperature
        if amount and amount>0 then
            -- The climate forecast that put it on keeps it on.
            local risk=Climate.Local(house)
            if risk and (risk.direction=="cold")==(season==SEASONS.WINTER) then return true end
            -- Warm clothes stay on through the season change and on any cold day.
            if season==SEASONS.WINTER and (require("wicker_season_gear").Phase() or (s.temperature or 30)<15
                or t and t:GetCurrent()<20) then return true end
            if season==SEASONS.SUMMER and (Climate.NeedsCover(house,item) or Rain.NeedsWornCover(actor,item)) then return true end
        end
    end
    if c.waterproofer and (c.waterproofer:GetEffectiveness() or 0)>0 and Rain.NeedsWornCover(actor,item) then return true end
    -- Armor against everything (not a bee-only veil) stays on.
    if c.armor and not c.armor.tags then return true end
    local dapper=c.equippable.dapperness or 0
    if dapper>0 and actor.components.sanity and actor.components.sanity:GetPercent()<.7 then return true end
    return false
end

local function idleGarment(house,item)
    local c=item.components
    local eq=c.equippable
    if not eq or c.container or c.tool or c.weapon or c.fueled and Dark.Portable[item.prefab] then return false end
    if eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY then return false end
    if lampsToPack[item.prefab] or coversToPack[item.prefab] then return false end
    if require("wicker_amulet").Is(item) or item:HasTag("backpack") then return false end
    return not servesNow(house,item)
end

local function gearToPack(house)
    local actor=house.actor
    local inv=actor.components.inventory
    local best,rank
    local travel=TheWorld.components.wicker_shard_travel
    local trip=travel and travel.trip
    local descent=trip and trip.kind=="bulbs" and trip.phase=="outbound" and not trip.stop and trip.atDescent
    local enteringCave=descent and actor:GetPosition():DistSq(Vector3(descent.x,0,descent.z))<=8^2
    for _,item in pairs(inv.equipslots) do
        local wornOut=require("wicker_worn_out").Is(item)
        local priority=wornOut and 0 or lampsToPack[item.prefab] or coversToPack[item.prefab] or idleGarment(house,item) and 7
        if priority and (not rank or priority<rank) and house:available(item) then
            local ii,eq=item.components.inventoryitem,item.components.equippable
            -- At night a lamp equipped against darkness stays on for 30 s, and
            -- only a fire with 30 s of fuel left replaces it: a dying fire
            -- passes a 5 s check yet leaves her dark the moment it is stowed.
            local recent=actor._wickerDarkLampAt and GetTime()-actor._wickerDarkLampAt<30
            local idle=lampsToPack[item.prefab] and not enteringCave and (Dark.Daylight(actor,Survival.NightWindow) or TheWorld.state.isnight and not recent and Dark.LitHere(actor) and (Dark.FixedLightAt(actor,actor:GetPosition(),30)~=nil or Dark.ExternalEmitterAt(actor,actor:GetPosition())))
                or coversToPack[item.prefab] and not Rain.NeedsWornCover(actor,item) and not Climate.NeedsCover(house,item)
                or priority==7 or wornOut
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

-- A worn lantern or miner hat that daylight or a lasting fire makes idle.
function Survival.IdleLamp(house)
    local gear=gearToPack(house)
    if gear and lampsToPack[gear.prefab] and gear.prefab~="torch" then return gear end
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

function Survival.DayTorch(h)
    if TheWorld.state.isnight or TheWorld:HasTag("cave") then return end
    local actor=h.actor
    local item=actor.components.inventory.equipslots[EQUIPSLOTS.HANDS]
    if item and item.prefab=="torch" and Survival.NightWindow()>20 and gearToPack(h)==item then return item end
end

-- A lantern or miner hat already at home beats crafting torches: refill it
-- instead of burning a torch to nothing. Look in her pack, the home
-- containers, then the ground inside the home radius.
local refillable={lantern=true,minerhat=true}
function Survival.HomeLamp(h,home)
    if not home or not TheWorld.state.season or TheWorld:HasTag("cave") then return end
    local actor=h.actor
    local Storage=require("wicker_storage")
    if actor:GetPosition():DistSq(home)>Storage.RADIUS^2 then return end
    local inv=actor.components.inventory
    for _,v in pairs(inv.equipslots) do if refillable[v.prefab] and lightSeconds(v)>0 then return end end
    if #inv:FindItems(function(v) return refillable[v.prefab] and lightSeconds(v)>0 end)>0 then return end
    local best,score
    local function consider(item,kind)
        if not refillable[item.prefab] or lightSeconds(item)<=0 or not h:available(item) then return end
        local keep=h:reserved(item.prefab)
        if keep>0 and (h:counts()[item.prefab] or 0)<=keep then return end
        local n=lightSeconds(item)
        if not score or n>score or n==score and item.GUID<best.item.GUID then best,score={item=item,kind=kind},n end
    end
    h:eachStock(function(item,held) if not held then consider(item,"fetch") end end)
    local Spare=require("wicker_spare_gear")
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Storage.RADIUS,{"_inventoryitem"},EXCLUDE)) do
        if refillable[v.prefab] and not v.components.inventoryitem.owner and Spare.Ground(h,v,2*Storage.RADIUS) then consider(v,"pickup") end
    end
    return best
end

-- Fetch it once night is near; a torch is the fallback when home has none.
function Survival.HomeLampDue(h,home)
    if not home or not TheWorld.state.season or TheWorld.state.isnight then return end
    local p=Survival.HomeLamp(h,home)
    if p and Survival.NightWindow(h.actor)<=150 then return p end
end

function Survival.TakeHomeLamp(h,home)
    local p=Survival.HomeLampDue(h,home)
    if not p then return false end
    local function needed()
        local fresh=Survival.HomeLampDue(h,home)
        return fresh and fresh.item==p.item
    end
    if p.kind=="pickup" then return require("wicker_spare_gear").Work(h,p.item,needed,"PICK_UP_HOME_LAMP",2*require("wicker_storage").RADIUS) end
    local _,n=h.actor.components.inventory:Has(p.item.prefab,1)
    return h:fetch(p.item.prefab,n+1,needed,function(v) return v==p.item end)
end

-- Keep two real recipes' worth in the pack. A resident standing by a dying
-- fire may be unable to walk between separate grass and twig chests at night.
function Survival.TorchStock(h,home)
    if not home or not TheWorld.state.season or TheWorld.state.isnight or TheWorld:HasTag("cave")
        or h.actor:GetPosition():DistSq(home)>30^2 or h.actor.components.hunger:GetPercent()<.24 then return end
    local recipe=GetValidRecipe("torch")
    if not recipe or not h.actor.components.builder:KnowsRecipe(recipe) then return end
    local dark,night=Survival.NightWindow()
    if dark<20 or Survival.HomeLamp(h,home) then return end
    local _,_,seconds=portable(h.actor)
    local needTorch=night>0 and seconds<night+15
    local campGrass=Survival.WinterCampGrass(h.actor)
    if not needTorch and campGrass==0 then return end
    local counts=h:counts()
    for _,ing in ipairs(recipe.ingredients) do
        local held=h.actor.components.inventory
        local goal=(needTorch and 2*torchAmount(h.actor,ing.type) or 0)+(ing.type=="cutgrass" and campGrass or 0)
        local wanted=math.min(goal,(counts[ing.type] or 0)-h:reserved(ing.type))
        if wanted>0 and not held:Has(ing.type,wanted) then return ing.type,wanted end
    end
end

function Survival.PreparationReason(house,home)
    local actor=house.actor
    if Survival.NeedsNightSupplies(house,home) then return "insufficient light for the return trip",true end
    local upcoming=Climate.Local(house)
    if upcoming then return upcoming.reason,true end
    if rainPlan(house,home) then return "rain exposure",true end
    local gear=gearToPack(house)
    if gear then
        return lampsToPack[gear.prefab] and "save "..gear.prefab.." fuel for nightfall"
            or require("wicker_worn_out").Is(gear) and "take off worn-out "..gear.prefab
            or coversToPack[gear.prefab] and "pack unused rain gear" or "take off "..gear.prefab.." she does not need now"
    end
    local fuel=refuelLamp(house,home,true)
    if fuel then return fuel end
    if lightNeed(house,home) then return "insufficient light for the return trip" end
    if neededFire(house,home) then return "campfire fuel will run out" end
end

function Survival.HoldShelter(actor)
    return Rain.HoldShelter(actor) or Rain.HoldAtLight(actor)
end

function Survival.HoldNightLight(actor)
    if not TheWorld.state.isnight or not actor:IsInLight() or Dark.AmbientLit(actor) then return false end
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
    if upcoming and not Survival.NeedsNightSupplies(house,home) and not (Dark.RequiresLight(actor) and (lightNeed(house,home) or requiredLight)) then
        local acted,why,delay,signal=Climate.Work(house,home,upcoming,useFuel,thermalFallback)
        if acted or why then return acted,why,delay,signal end
    end
    local rain,item=rainPlan(house,home)
    if rain and not portable(actor) and Dark.RequiresLight(actor) and lightNeed(house,home) then
        if Knowledge.Craft(house,"torch",true,function() return not portable(actor) and Dark.RequiresLight(actor) end) then return true end
        if rain=="equip" or rain=="fetch" then rain=nil end
    end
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
        local daylight=not TheWorld:HasTag("cave") and not TheWorld.state.isnight and Survival.NightWindow() or nil
        if Dark.NearbyLamp(house,lightSeconds,true,daylight and 80 or nil,shortage,daylight) then return true end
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
        if Knowledge.Craft(house,"torch",true,shortage) then return true end
        local localMaterial=Forage.LocalTorchMaterial(house,daylight~=nil)
        if localMaterial and Forage.Work(house,nil,localMaterial) then return true end
        if house:craft("torch",shortage)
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

require("wicker_summer").Install(Survival)
require("wicker_wetcold").Install(Survival)
return Survival
