local Autonomy=require("wicker_autonomy")
local Spend=require("robot/resource_spend")
-- Home resource chores use the same loaded tools, recipes and action picker as a player.
local Knowledge = require("wicker_knowledge")
local Pasture = require("wicker_pasture")
local PigField = require("wicker_pig_field")
local Village = require("wicker_pig_village")
local Bait = require("wicker_pig_bait")
local Hunt = require("wicker_werepig_hunt")
local LightFuel = require("wicker_light_fuel")
local Drying = require("wicker_drying")
local HomeFood = require("wicker_home_food")
local Birds = require("wicker_bird_harvest")
local Fishing = require("wicker_shore_fishing")
local WaterTree = require("wicker_watertree")
local Ice = require("wicker_crystal_ice")
local Materials = require("wicker_materials")
local Resources = {}
local Plan=require("robot/resource_plan")
local Delivery=require("robot/resource_delivery")

-- The user wants the stores to grow through the year. At twelve logs she never
-- cut ahead of the winter, and went from 95 to 2 in forty-five days (SV1).
local targets = {log=40, charcoal=4, flint=8, rocks=8, cutgrass=12, twigs=12,
    lightbulb=6, poop=4, fig=4, glommerfuel=1, dug_grass=1, dug_sapling=1,
    dug_berrybush=1, dug_berrybush2=1, dug_berrybush_juicy=1,
    -- No standing stock. A bill or a nearby opportunity can request it.
    goldnugget=0,silk=0}
local transplant = {grass="dug_grass",sapling="dug_sapling",berrybush="dug_berrybush",
    berrybush2="dug_berrybush2",berrybush_juicy="dug_berrybush_juicy"}
local fuelTrees = {evergreen=true, evergreen_sparse=true, deciduoustree=true, twiggytree=true}
local vegetablePriority = {petals_evil=5, petals=4, foliage=4, spoiled_food=3, lightbulb=2}
local TOOL = {DIG="shovel", CHOP="axe", MINE="pickaxe"}
local BASE_RADIUS, SEARCH_RADIUS = 28, 72
local OMIT = {"INLIMBO","FX","NOCLICK","decor","outofreach"}
local RESOURCE_TAGS = {"_inventoryitem","CHOP_workable","DIG_workable","MINE_workable","pickable","barren","withered","tree","pig"}

Resources.Stock = {feather_crow=true,feather_robin=true,feather_robin_winter=true,feather_canary=true,
    fishmeat=true,fishmeat_small=true,fishmeat_cooked=true,fishmeat_small_cooked=true,honey=true,rock_avocado_fruit=true,rock_avocado_fruit_ripe=true,treegrowthsolution=true, pinecone=true, acorn=true, twigs=true, lightbulb=true}
for name in pairs(Drying.Food) do Resources.Stock[name]=true end
Resources.Stock.meat,Resources.Stock.pigskin=true,true
Resources.Stock.rock_avocado_fruit_sprout=true
for prefab in pairs(targets) do Resources.Stock[prefab]=true end

local function units(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

local function heldCount(h, name)
    local _,n=h.actor.components.inventory:Has(name,1)
    return n
end

local function deficit(h,s,name)
    local gap=math.max(h:target(name,targets[name] or 0),h:reserved(name))-(s.counts[name] or 0)
    local plan=s.resourcePlanFacts
    if plan and plan.due[name] then
        gap=math.max(gap,plan.due[name]-(plan.available[name] or -h:reserved(name)))
    end
    return gap
end

-- The soil planner already subtracts usable soil nutrients and fertilizer.
-- A separate player stock target may ask for dung even without a farm.
local manureGap=require("wicker_farm_nutrients").ManureSupplyGap
local function villageGap(h,counts) return require("wicker_farm_nutrients").VillageSupplyGap(h,counts) end
function Resources.StoneBait(h,s)
    local observed=setmetatable({counts=h:counts()},{__index=s})
    return Village.StoneBait(h,observed,villageGap(h,observed.counts))
end

local function isGroundItem(v)
    return v.components.inventoryitem and not v.components.inventoryitem.owner and not v:IsInLimbo()
end

-- Charcoal a structure or craft goal is waiting for (the first base's
-- crock pot): only then are lone trees burnt ahead of chopping.
local function coalWanted(s)
    local o=TheWorld.components.wicker_survivor
    return require("robot/craft_goal").Claimed(o,"charcoal",false)>(s.counts.charcoal or 0)
end

local function canBurn(h,s,tree)
    if not tree:IsValid() or not fuelTrees[tree.prefab] or not tree:HasTag("canlight")
        or tree:HasAnyTag("fire","burnt","stump") or tree:GetPosition():DistSq(s.home)<(BASE_RADIUS+8)^2
        or not TheWorld.state.isday or TheWorld.state.israining or s.hounds then return false end
    local source=tree.components.propagator
    if not source then return false end
    local radius=source.propagaterange*(TheWorld.state.isspring and TUNING.SPRING_FIRE_RANGE_MOD or 1)+4
    local x,y,z=tree.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,y,z,radius,nil,{"INLIMBO","FX"})) do
        if v~=tree and v~=h.actor and (v.components.burnable or v.components.propagator or
            v:HasTag("structure") or v:HasTag("player")) then return false end
    end
    return true
end

local function nearDanger(pos, actor, except)
    local radius=PigField.WithdrawRange()
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,radius,{"_combat"},{"INLIMBO","playerghost"})) do
        if v~=actor and v~=except and not (v.components.health and v.components.health:IsDead())
            and not require("wicker_brightshade").Frozen(v) and ((v:HasTag("werepig") or v:HasTag("hostile")) or
            v.components.combat and v.components.combat.target==actor or
            v.prefab=="beefalo" and v:HasTag("scarytoprey")) then return true,v.prefab end
    end
    return false
end

-- Run at observation and again immediately before PICKUP. A forecast
-- never grants access to a protected drop, even after a worker change.
local function opportunity(h,s,v,plan,slots)
    if not plan or not v:IsValid() or not plan.total[v.prefab] or not isGroundItem(v)
        or s.foodUrgent or s.hounds or s.hearthDeadline or s.thermalDeadline or s.danger or s.retreat
        or s.playerOrder or s.moveOrder or h.playerOrder or TheWorld.state.isnight then return end
    local owner=TheWorld.components.wicker_survivor
    if owner and (owner.moveOrder or owner.playerOrder) then return end
    local name=v.prefab
    local actor=h.actor
    if actor.components.hunger:GetPercent()<require("robot/homeostasis").Hunger.URGENT then return end
    local d=actor:GetDistanceSqToInst(v)
    if d>64 or v.components.wicker_harvest_drop or v:HasTag("heavy") or not v.components.inventoryitem.canbepickedup
        or require("wicker_inventory").IsPlayerSupply(name) or require("wicker_pig_claims").IsFieldStock(v)
        or not h:available(v) then return end
    local count=math.max(0,(s.counts[name] or 0)-h:reserved(name))
    if count<(plan.due[name] or 0) or Plan.Opportunity(plan,name,count)<=0 then return end
    local _,amount=require("wicker_material_index").Pickup(h,v,name)
    if not amount or amount<=0 or not require("wicker_field_safety").SafeAt(actor,v:GetPosition())
        or nearDanger(v:GetPosition(),actor) then return end
    local room=0
    h:eachStockOf(name,function(item,held)
        local stack=item.components.stackable
        if held and stack and not item.components.inventoryitem.islockedinslot then room=room+stack:RoomLeft() end
    end)
    local perish=v.components.perishable
    local speed=math.max(1,s.speed)
    local replacement=false
    for _,tool in pairs(plan.tools) do
        if tool.needs[name] then replacement=true;break end
    end
    return Plan.Pickup(plan,name,count,math.sqrt(d),speed,slots,room>=amount,{
        units=amount,life=perish and perish.perishremainingtime,freshness=perish and perish:GetPercent(),
        returnTime=actor:GetPosition():Dist(s.home)/speed,window=s.untilDark,replacement=replacement})
end

local function retreatPoint(h,pig,home)
    local pos=pig:GetPosition()
    local start=h.actor:GetPosition()
    local range=SpringCombatMod(TUNING.PIG_TARGET_DIST)+6
    local angle=math.atan2(start.z-pos.z,start.x-pos.x)
    -- While the pig is eating, circle towards the outer side of the
    -- feeding ground so its first chase leads away from the house.
    if home and pig.sg.currentstate.name=="eat" and start:DistSq(home)<pos:DistSq(home) then
        local away=math.atan2(pos.z-home.z,pos.x-home.x)
        angle=angle+(math.sin(away-angle)<0 and -.65 or .65)
    end
    for _,delta in ipairs({0,.65,-.65,1.3,-1.3,2,-2,math.pi}) do
        local pt=pos+Vector3(range*math.cos(angle+delta),0,range*math.sin(angle+delta))
        if TheWorld.Map:IsPassableAtPoint(pt:Get()) and not require("wicker_land_navigation").NearHole(TheWorld.Map,pt) and
            TheWorld.Pathfinder:IsClear(pos.x,0,pos.z,pt.x,0,pt.z,{ignorewalls=false}) and
            not nearDanger(pt,h.actor) and PigField.ClearExit(h,pig,pt) then return pt end
    end
end

-- A pig she was feeding (or would feed for manure) has turned into a
-- werepig within its targeting range. Observed every normal pass, apart
-- from the cached resource survey, and ranked as its own safety task.
-- A village trip and a werepig hunt on the same pig handle their own exit.
function Resources.Withdrawal(h,s)
    if not s.home or Village.Trip() then return end
    local actor=h.actor
    local range=PigField.WithdrawRange()
    local gap=s.manureGap or manureGap(h,s.counts)
    local x,y,z=actor.Transform:GetWorldPosition()
    local best,bestDistance
    for _,pig in ipairs(TheSim:FindEntities(x,y,z,range,{"pig"},OMIT)) do
        if pig.prefab=="pigman" and pig.components.werebeast and pig.components.werebeast:IsInWereState()
            and (gap>0 or h.manurePig==pig) and not pig:IsInLimbo() and h:available(pig)
            and s.resourceSubject~="werepig_hunt/"..pig.GUID then
            local distance=math.sqrt(actor:GetDistanceSqToInst(pig))
            if not best or distance<bestDistance then best,bestDistance=pig,distance end
        end
    end
    return best and {kind="withdraw",entity=best,distance=bestDistance,urgency=92,seconds=5,
        reason="leave werepig feeding range"} or nil
end

function Resources.Withdraw(h,plan)
    local point=retreatPoint(h,plan.entity)
    return point and h:walkOut(plan.entity,point)
end

function Resources.Remember(h,home,danger)
    Pasture.Remember(h,home,danger)
    Village.Remember(h,home,danger)
    Village.ArmEncounter(h,home,danger,nearDanger,retreatPoint)
    if home and not danger then LightFuel.Remember(h) end
end

local function veggie(item,pig)
    return item.components.edible and item.components.edible.foodtype==FOODTYPE.VEGGIE and pig.components.eater:CanEat(item)
end

local function hasPendingMeat(pig)
    local inventory=pig.components.inventory
    return inventory and inventory:FindItem(function(item)
        return item.prefab=="monstermeat" or item.prefab=="cookedmonstermeat"
    end)~=nil
end

-- Once the trader accepts food it belongs to the pig's native inventory.
-- A watch can spend six seconds near that pig, never a trip solely to wait.
-- An unchanged hibernating animal stays ineligible even after a world reload.
local PIG_WATCH_SECONDS=6
local function meatState(pig)
    local inv=pig.components.inventory
    if not inv then return end
    local _,raw=inv:Has("monstermeat",1)
    local _,cooked=inv:Has("cookedmonstermeat",1)
    if raw+cooked>0 then return raw.."/"..cooked.."/"..(pig.components.werebeast.triggeramount or 0) end
end

local function watches(owner)
    owner.pigWaits=owner.pigWaits or setmetatable({}, {__mode="k"})
    return owner.pigWaits
end

local function watchPending(h,pig)
    local ledger=watches(TheWorld.components.wicker_survivor)
    local state=meatState(pig)
    if not state then ledger[pig]=nil; return false,false end
    local near=h.actor:IsNear(pig,12)
    local t,awake=GetTime(),PigField.Active(pig)
    local rec=ledger[pig]
    if not rec or rec.meat~=state or awake and not rec.awake then
        rec={meat=state,awake=awake,untilTime=near and t+PIG_WATCH_SECONDS or t}
        ledger[pig]=rec
    end
    rec.awake=awake
    if not near then rec.untilTime=math.min(rec.untilTime,t) end
    local waiting=near and t<rec.untilTime
    if not waiting and not rec.reported then
        rec.reported=true
        print(string.format("[Wickerbot] PIG_PENDING target=%d native_meat=%s; leaving this pig for other tasks",pig.GUID,state))
    end
    return true,waiting
end

function Resources.SavePigWaits(owner)
    local rows,refs={},{}
    for v,rec in pairs(owner.pigWaits or {}) do
        if v:IsValid() and v.components.werebeast and meatState(v) then
            rows[#rows+1]={guid=v.GUID,meat=rec.meat,awake=rec.awake,
                remaining=math.max(0,rec.untilTime-GetTime()),reported=rec.reported}
            refs[#refs+1]=v.GUID
        end
    end
    return rows,refs
end

function Resources.RestorePigWaits(owner,rows,newents)
    owner.pigWaits=nil
    for _,rec in ipairs(rows or {}) do
        local saved=newents and newents[rec.guid]
        local pig=saved and saved.entity
        if pig and pig:IsValid() and pig.prefab=="pigman" and pig.components.werebeast then
            watches(owner)[pig]={meat=rec.meat,awake=rec.awake,reported=rec.reported,
                untilTime=GetTime()+math.min(PIG_WATCH_SECONDS,math.max(0,rec.remaining or 0))}
        end
    end
end

local pigSteps={pig_meat=true,pig_bait=true,lead_pig=true,pack_pig_bait=true,wait_pig=true,withdraw=true}
local function subject(kind,entity)
    return (pigSteps[kind] and "werepig" or kind).."/"..entity.GUID
end

function Resources.Subject(plan)
    if plan.stockSite then return plan.stockSite end
    if plan.kind=="pasture" then return "pasture/"..plan.site.key end
    return subject(plan.kind,plan.entity)
end

local function groundBait(pig)
    local x,y,z=pig.Transform:GetWorldPosition()
    local amount=0
    for _,v in ipairs(TheSim:FindEntities(x,y,z,9,{"_inventoryitem"},OMIT)) do
        if isGroundItem(v) and veggie(v,pig) then amount=amount+units(v) end
    end
    return amount
end

local function meatRemaining(pig)
    local trigger=pig.components.werebeast
    return trigger.triggerlimit and trigger.triggerlimit-(trigger.triggeramount or 0) or 0
end

local function manurePlan(h,s,pig,trip)
    if pig.prefab~="pigman" or not pig.components.werebeast then return end
    local gap=trip and math.max(0,trip.batch-trip.eaten) or s.manureGap or manureGap(h,s.counts)
    if pig.components.werebeast:IsInWereState() and (gap>0 or h.manurePig==pig) then
        -- Outside a village trip, leaving the range is the werepig_withdraw
        -- task (Resources.Withdrawal), so no other resource chore can hide it.
        if trip and h.actor:IsNear(pig,PigField.WithdrawRange()) then
            return {kind="withdraw",reason="leave werepig feeding range",urgency=92,seconds=5}
        end
        return
    end
    if gap<=0 or PigField.Unavailable(h,s,pig) then return end
    local guarded=nearDanger(pig:GetPosition(),h.actor)
    -- No more food here. A recruited pig can still follow us out of the
    -- outer feeding buffer along a checked route to an unguarded clearing.
    if guarded and (not trip or PigField.Leader(pig)~=h.actor or trip.dropped>0) then return end
    local pending,waiting=watchPending(h,pig)
    if pending then
        return waiting and {kind="wait_pig",reason="wait for pig to eat its accepted meat",urgency=58,seconds=2} or nil
    end
    if not PigField.Active(pig) then return end
    local ground=trip and Village.Ground(trip,pig) or groundBait(pig)
    if trip and ground==0 and next(trip.bait) then
        local point=PigField.Rejoin(h,s,pig,trip,nearDanger)
        if point then return {kind="lead_pig",point=point,urgency=74,seconds=4,reason="guide pig back to the paid feeding site"} end
    end
    local wanted=trip and math.max(0,trip.batch-trip.eaten) or math.min(4,gap)
    if wanted<=0 then return end
    local bait,quality,baitAvailable=nil,-math.huge,0
    local selected
    if trip then
        local rows,_,packed=Bait.Stock(h,s.counts,3,pig,math.max(0,trip.batch-trip.dropped),true)
        local viable=ground+math.min(trip.batch-trip.dropped,packed)
        if viable<=0 or viable<wanted and (trip.given or 0)==0 then return end
        wanted=math.min(wanted,viable)
        for _,r in ipairs(rows) do if r.held then selected=r;break end end
        if selected then bait,baitAvailable=selected.name,math.min(selected.units,trip.batch-trip.dropped) end
    else h:eachStock(function(item)
        local name=item.prefab
        local available=(s.counts[name] or 0)-Spend.Hold(h,name)
        if name=="lightbulb" then available=Bait.Spare(h,s.counts,name)
            if not Bait.Eligible(h,item,8,pig) then return end end
        if available>0 and veggie(item,pig) and not item:HasTag("preparedfood") then
            local perish=item.components.perishable
            local q=vegetablePriority[name] or (perish and not perish:IsFresh() and 1) or 0
            if q>quality or q==quality and name<(bait or name) then
                bait,quality,baitAvailable=name,q,available
            end
        end
    end) end
    if not trip and ground+baitAvailable<wanted then return end
    local remaining=meatRemaining(pig)
    if remaining<=0 then return end
    local food,fetchCount,total=nil,0,0
    for _,name in ipairs({"monstermeat","cookedmonstermeat"}) do
        local available=math.max(0,(s.counts[name] or 0)-Spend.Hold(h,name))
        total=total+available
        if available>0 and (not food or not h:held(food) and h:held(name)) then
            food,fetchCount=name,math.min(remaining,available)
        end
    end
    local exactMeat
    if trip then
        local rows,_,carried=Bait.Meat(h,s.counts,4,pig)
        if (trip.given or 0)>=4 then return end
        total=carried
        for _,r in ipairs(rows) do if r.held then exactMeat,food,fetchCount=r.item,r.name,math.min(r.units,remaining);break end end
    end
    if total<remaining then return end
    local leader=PigField.Leader(pig)
    local urgency=leader==h.actor and 64 or 47
    -- Carry the vegetables before leading an already recruited pig away from
    -- storage. Only ground food within the native search range counts later.
    if not trip and leader==h.actor and ground<wanted and bait and heldCount(h,bait)<wanted-ground then
        return {kind="pack_pig_bait",item=bait,count=wanted-ground,urgency=urgency,seconds=4,
            reason="bring vegetable feed before leading pig to open ground"}
    end
    if leader==h.actor or remaining==1 then
        local unsafe=guarded and "hostile near pig" or PigField.Unsafe(h,s,pig,retreatPoint,trip and trip.dropped==0 and leader==h.actor)
        if unsafe then
            if leader~=h.actor then return end
            local point=PigField.Next(h,s,pig,nearDanger,trip and Village.TripSite())
            if not point then return end
            return {kind="lead_pig",point=point,urgency=urgency,seconds=5,
                reason="lead recruited pig to open ground",fieldReason=unsafe}
        end
    end
    if remaining>1 or ground>=wanted then
        return {kind="pig_meat",item=food,exact=exactMeat,count=fetchCount,remaining=remaining,reason="feed monster meat for manure",urgency=urgency,seconds=5}
    end
    if ground<wanted and bait then
        return {kind="pig_bait",item=bait,exact=selected and selected.item,count=math.min(wanted-ground,baitAvailable),
            reason="leave vegetable feed for manure",urgency=urgency,seconds=5}
    end
end

-- While the first base is going up (wicker_settle) there is no stock to
-- fall back on: material trips reach as far as a player's would.
Resources.BUILD_RADIUS=128
Resources.TRIP_RADIUS=30
local function materialScan(h,s)
    local o=TheWorld.components.wicker_survivor
    local radius=o and o.settleBuilding and Resources.BUILD_RADIUS or SEARCH_RADIUS
    if not h.resourceScan or h.resourceOrigin:DistSq(s.home)>1 or GetTime()>=h.nextResourceScan or h.resourceRadius~=radius then
        h.resourceOrigin,h.nextResourceScan,h.resourceRadius=s.home,GetTime()+3,radius
        h.resourceScan=require("wicker_home_range").Entities(s.home,radius,OMIT,nil,RESOURCE_TAGS)
        -- On a material trip for the first base (wicker_settle) she works
        -- what is around her too, wherever the trip led.
        if o and o.settleBuilding then
            local p=h.actor:GetPosition()
            local seen={}
            for _,v in ipairs(h.resourceScan) do seen[v]=true end
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Resources.TRIP_RADIUS,nil,OMIT,RESOURCE_TAGS)) do
                if not seen[v] then h.resourceScan[#h.resourceScan+1]=v end
            end
        end
    end
    return h.resourceScan
end

-- Home plants that the vanilla Fertilize action revives when barren (picked
-- out) or withered: transplants, stone fruit and banana bushes alike.
local Garden=require("wicker_garden")
local gardenPlants=Garden.Fertilizable
local function barrenTransplant(v)
    return gardenPlants[v.prefab] and v:IsValid() and require("wicker_command_fertilize").Needs(v)
end

local function gardenFertilizer(h,counts)
    for _,name in ipairs(Garden.Fertilizers) do
        if (counts[name] or 0)>Spend.Hold(h,name) then return name end
    end
end

-- Before a picking round: plants that this pick leaves barren (a
-- transplant on its last cycle) or that already are barren need fertilizer.
-- Returns the cheapest spare fertilizer at home and how many to carry, so
-- the picking trip brings it along instead of making a second trip.
local FERTILIZER_SET=Garden.FertilizerSet
local function fertilizerNeed(h)
    local need=0
    for _,v in ipairs(h.nearby or {}) do
        local p=gardenPlants[v.prefab] and v:IsValid() and v.components.pickable
        if p and require("wicker_home_range").GardenPlant(h.materialHome,v) and (barrenTransplant(v) or p.transplanted and p.cycles_left==1 and not p.protected_cycles
            and v:HasTag("pickable")) then need=need+1 end
    end
    return need
end
Resources.FertilizerKinds=FERTILIZER_SET

function Resources.FertilizerToCarry(h,s)
    -- Leave a slot for the harvest. A meal cancels this optional trip anyway.
    if (s and (s.need=="hunger" or s.foodUrgent)) or h:freeSlots()<=1 then return end
    local need=fertilizerNeed(h)
    if need==0 then return end
    local inv,carried=h.actor.components.inventory,0
    for name in pairs(FERTILIZER_SET) do
        local _,n=inv:Has(name,1)
        carried=carried+n
    end
    -- One trip only: with any fertilizer in hand she does not go back for more
    -- in the middle of a round.
    if carried>0 then return end
    local counts=h:counts()
    local name=gardenFertilizer(h,counts)
    if not name then return end
    local _,owned=inv:Has(name,1)
    local spare=(counts[name] or 0)-Spend.Hold(h,name)-owned
    local want=math.min(need-carried,spare)
    if want>0 then return name,owned+want end
end

local function resumeDrop(h,s)
    if not s.home or not h.resourceDelivery or s.playerOrder or s.moveOrder or s.hounds or s.foodUrgent
        or s.hearthDeadline or not TheWorld.state.isday then return end
    local actor=h.actor
    local pos=actor:GetPosition()
    local field=require("wicker_field_trip")
    local function price(site,k,expires)
        if Materials.IsStaple(k) then return end
        if not h:canReceive(k) then return nil,"no capacity" end
        local q=Vector3(site.x,0,site.z)
        if not field.SafeAt(actor,q) then return nil,"unsafe site" end
        local out=field.Distance(actor,pos,q,false)
        local d=q:Dist(s.home)
        local edge=d>2 and s.home+(q-s.home)*(1.6/d) or q
        local back=out and field.Distance(actor,q,edge,false)
        return require("robot/resource_trip").Check({source=true,expires=expires,room=true,
            outward=out,back=back,speed=s.speed,work=3,daylight=s.untilDark,food=s.foodSeconds,
            climate=s.tripClimate and function(t) return s.tripClimate(t,{point=q,id="resources"}) end})
    end
    local trip,why=Delivery.Resume(h,TheWorld,pos,GetTime(),s.resourcePlanFacts,price)
    if not trip then return nil,why end
    local site=trip.site
    trip.kind,trip.stockSite="resume_drop","delivery/"..site.token
    trip.point=Vector3(site.x,0,site.z)
    trip.distance=pos:Dist(trip.point)
    trip.urgency,trip.seconds=86,3
    trip.reason="recheck the previous work site for "..trip.item
    return trip
end

function Resources.Observe(h,s)
    if not s.home then return end
    local best,score,bestCommitted,transplantPlan
    s.resourceOptions,s.transplantOptions={},{}
    local woodOffer=false
    local function offer(v,kind,item,urgency,seconds,reason,extra)
        local distance=math.sqrt(h.actor:GetDistanceSqToInst(v))
        if (kind=="bird_harvest" or kind=="shore_fishing") and v.components.inventoryitem and v.components.inventoryitem:GetGrandOwner()==h.actor then
            distance=extra.point and h.actor:GetPosition():Dist(extra.point) or 0
        end
        if kind=="lead_pig" or kind=="light_fuel" and extra.point then distance=h.actor:GetPosition():Dist(extra.point) end
        if kind=="feed_transplant" then
            local row={entity=v,distance=distance,kind=kind,item=item,urgency=urgency,seconds=seconds,reason=reason,wildfire=extra and extra.wildfire}
            -- Dry tufts no machine covers go first. A picked-out bush by the
            -- door is only a lean harvest.
            if transplantPlan and transplantPlan.wildfire and not row.wildfire then return end
            if row.wildfire and not (transplantPlan and transplantPlan.wildfire) then s.transplantOptions,transplantPlan={},nil end
            s.transplantOptions[#s.transplantOptions+1]=row
            if not transplantPlan or distance<transplantPlan.distance then transplantPlan=row end
            return
        end
        local recent,following
        if pigSteps[kind] and v==h.manurePig then
            recent=h.pigGiftAt and GetTime()-h.pigGiftAt<2 and h.actor:IsNear(v,8) and PigField.Active(v)
            following=PigField.Leader(v)==h.actor and (v.components.werebeast.triggeramount or 0)>0
            if recent or following then urgency=math.max(urgency,79) end
        end
        local value=urgency-distance/8
        local same=s.resourceSubject and (extra and extra.stockSite or subject(kind,v))==s.resourceSubject
        if same then value=value+6 end
        local committed=same and h.chore and h.chore.id=="resources" or false
        local candidate={}
        for k,x in pairs(extra or {}) do candidate[k]=x end
        candidate.entity,candidate.distance,candidate.kind,candidate.item=v,distance,kind,item
        candidate.urgency,candidate.seconds,candidate.reason=urgency,seconds,reason
        candidate.stayAtSite=pigSteps[kind] or candidate.fishingHere or candidate.surfaceBatch~=nil or nil
        candidate.observeHere,candidate.following=recent or candidate.fishingHere,following
        candidate.committed=committed
        s.resourceOptions[#s.resourceOptions+1]=candidate
        if candidate.woodShort then woodOffer=true end
        if bestCommitted and not committed then return end
        if not score or committed and not bestCommitted or value>score or value==score and v.GUID<best.entity.GUID then
            score,bestCommitted,best=value,committed,candidate
        end
    end
    local bulbOrder=h.playerOrder and h.playerOrder.kind=="bulbs"
    local light
    if bulbOrder then
        s.orderedLightOptions={}
        light=LightFuel.Observe(h,s,h.nearby or {},s.orderedLightOptions)
        if light and light.item=="lightbulb" then s.orderedBulbs=light end
    end
    Pasture.Remember(h,s.home)
    s.manureGap=manureGap(h,s.counts)
    local villageNeed=villageGap(h,s.counts)
    s.refreshStoneBait=Resources.StoneBait
    s.pigStoneBait=Village.StoneBait(h,s,villageNeed)
    local village=Village.Observe(h,s,villageNeed,manurePlan,nearDanger,retreatPoint)
    local order=h.playerOrder
    local trip=Village.Trip()
    if village and order and order.kind=="manure" and (not trip or trip.orderId==order.id) then
        village.orderId=order.id
        s.orderedVillage=village
    end
    if village and trip then return village end
    local orderedPasture=h.playerOrder and h.playerOrder.kind=="pasture_manure"
    local pasture=not orderedPasture and Pasture.Observe(h,s,s.manureGap)
    if pasture and (pasture.penTransit or TheWorld.components.wicker_survivor.pastures.trip) then return pasture end
    local craftable={}
    local usable={}
    local function hasTool(action,target)
        -- Harder workables can require a stronger tool. Reuse eligibility
        -- only across targets with the same native tough-work requirement.
        local w=target.components.workable
        local tough=w.tough and not h.actor:HasTag("toughworker")
        local key=action..(tough and "/tough" or "/normal")
        if usable[key]==nil then usable[key]=Knowledge.FindTool(h,ACTIONS[action],target)~=nil end
        if usable[key] then return true end
        local name=TOOL[action]
        if tough then return false end
        if craftable[name]==nil then craftable[name]=Knowledge.Plan(h,name)~=nil end
        return craftable[name]
    end
    -- Wood under half its mark. As an errand of the lowest rank it lost to every
    -- ripe bush: forty days, forty-five grown trees, 150 flint and not one log
    -- in the chests at the door of winter (SV1).
    h.woodShort=deficit(h,s,"log")>0 and (s.counts.log or 0)<h:target("log",targets.log)*.5
    -- Only by day: after dark she stepped out to the tree and was called back
    -- once a second for eighty seconds (SV1).
    local woodShort=h.woodShort and TheWorld.state.isday
    local area=materialScan(h,s)
    local forecast=s.resourcePlanFacts
    local drops=Delivery.Survey(h,TheWorld,h.actor:GetPosition(),GetTime(),forecast,
        function(x,z,r) return TheSim:FindEntities(x,0,z,r,{"_inventoryitem"},OMIT) end)
    if drops and next(drops) then
        local expanded,seen={},{}
        for _,v in ipairs(area) do expanded[#expanded+1]=v;seen[v]=true end
        for v in pairs(drops) do if not seen[v] then expanded[#expanded+1]=v end end
        area=expanded
    end
    local slots=forecast and s.packSlots
    local hunts={}
    Hunt.Observe(h,s,area,retreatPoint,nearDanger,hunts)
    for _,hunt in ipairs(hunts) do offer(hunt.entity,hunt.kind,hunt.item,hunt.urgency,hunt.seconds,hunt.reason,hunt) end
    -- The pig can cross the home scan boundary while naturally following.
    -- Keep observing the same visible animal without searching distant mobs.
    local seen=h.manurePig
    if seen and seen:IsValid() and h.actor:IsNear(seen,24) and h:available(seen) then
        local option=manurePlan(h,s,seen)
        if option then offer(seen,option.kind,option.item,option.urgency,option.seconds,option.reason,option) end
    end
    local birds={}
    Birds.Observe(h,s,birds)
    for _,r in ipairs(birds) do offer(r.entity,r.kind,r.item,r.urgency,r.seconds,r.reason,r) end
    local function forward(p,rows)
        if #rows==0 and p then rows[1]=p end
        for _,r in ipairs(rows) do offer(r.entity,r.kind,r.item,r.urgency,r.seconds,r.reason,r) end
    end
    local shores={}
    forward(Fishing.Observe(h,s,shores),shores)
    HomeFood.Observe(h,s,offer)
    Ice.Observe(h,s,offer,hasTool)
    WaterTree.Observe(h,s,area,offer)
    local lights,racks={},{}
    if not bulbOrder then light=LightFuel.Observe(h,s,area,lights) end
    forward(light,lights)
    forward(Drying.Observe(h,s,racks),racks)
    local pendingCoal=0
    for _,tree in ipairs(area) do
        if tree:IsValid() and fuelTrees[tree.prefab] and (tree:HasTag("burnt") or tree:HasTag("fire"))
            and not tree:HasTag("stump") then pendingCoal=pendingCoal+1 end
    end
    for _,v in ipairs(area) do
        if v:IsValid() and not v:IsInLimbo() and h:available(v) then
            local name,pos=v.prefab,v:GetPosition()
            local atBase=require("wicker_home_range").Contains(s.home,pos,BASE_RADIUS)
            local gap=deficit(h,s,name)
            local extra,benefit=opportunity(h,s,v,forecast,slots)
            if extra then
                offer(v,"pickup",name,90+benefit,2,"nearby material for planned work: "..name,
                    {opportunity=extra,forecast=forecast.signature})
            elseif drops and drops[v] and forecast.due[name] and gap>0 and name~="poop"
                and not v.components.wicker_harvest_drop and not require("wicker_pig_claims").IsFieldStock(v)
                and require("wicker_material_index").Pickup(h,v,name)
                and require("wicker_field_safety").SafeAt(h.actor,pos) and not nearDanger(pos,h.actor)
                and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
                offer(v,"pickup",name,96,2,"collect material at completed work site",{workToken=drops[v].token,
                    woodShort=name=="log" and h.woodShort or nil})
            elseif targets[name] and name~="poop" and name~="lightbulb" and gap>0 and isGroundItem(v)
                and not v.components.wicker_harvest_drop and Materials.LocalDrop(h.actor,s.home,v) and h.actor.components.inventory:CanAcceptCount(v,1)>0
                and not nearDanger(pos,h.actor) then
                offer(v,"pickup",name,64,2,"collect "..name,{woodShort=name=="log" and h.woodShort or nil})
            elseif name=="pigman" then
                if v~=seen or not h.actor:IsNear(v,24) then
                    local option=manurePlan(h,s,v)
                    if option then offer(v,option.kind,option.item,option.urgency,option.seconds,option.reason,option) end
                end
            elseif (atBase or Garden.InFeedRange(name,s.home,pos)) and barrenTransplant(v) and require("wicker_home_range").GardenPlant(s.home,v) then
                local fertilizer=gardenFertilizer(h,s.counts)
                if fertilizer then
                    if require("wicker_field_safety").SafePoint(h.actor,pos) then
                        local tinder=require("wicker_flingomatic").Tinder(h,s.home,v)
                        offer(v,"feed_transplant",fertilizer,tinder and 84 or 60,4,(tinder and "wildfire: revive withered " or "fertilize barren home ")..name,
                            {wildfire=tinder or nil})
                    end
                end
            -- A tree needs no free slot to be felled: the logs lie where they
            -- fall until the pack is emptied. On picking days it is always full.
            elseif not s.full or woodShort and fuelTrees[name] then
                local workable=v.components.workable
                local work=workable and workable:CanBeWorked() and workable:GetWorkAction()
                if not atBase and transplant[name] and pos:DistSq(s.home)<=Garden.Reach^2 and work==ACTIONS.DIG and not v:HasTag("withered")
                    and deficit(h,s,transplant[name])>0 and hasTool("DIG",v) then
                    offer(v,"DIG",transplant[name],41,6,"dig wild "..name.." for replanting")
                elseif fuelTrees[name] and work==ACTIONS.CHOP and v:HasTag("burnt") and deficit(h,s,"charcoal")>0 and hasTool("CHOP",v) then
                    offer(v,"CHOP","charcoal",60,4,"collect charcoal from burnt tree")
                elseif not atBase and fuelTrees[name] and not v:HasTag("fire") and not require("wicker_woodlot").Growing(h,v) then
                    if work==ACTIONS.DIG and v:HasTag("stump") and deficit(h,s,"log")>0 and hasTool("DIG",v) then
                        -- The stump by the door was the cheaper log, and ranked as an
                        -- idle errand it kept her from the trees as well (SV1).
                        local near=woodShort and not nearDanger(pos,h.actor)
                        offer(v,"DIG","log",near and 72 or 52,3,"dig stump for wood",{woodShort=near or nil})
                    -- A lone tree is burnt for charcoal even while wood is also
                    -- wanted: wood never runs short for long, so a log deficit
                    -- (fuel, a craft goal) kept the first base's crock pot
                    -- waiting for charcoal all autumn.
                    elseif work==ACTIONS.CHOP and deficit(h,s,"charcoal")>pendingCoal and coalWanted(s) and hasTool("CHOP",v) and canBurn(h,s,v)
                        and (h:held("torch") or (s.counts.torch or 0)>0 or Knowledge.Plan(h,"torch")) then
                        offer(v,"light","charcoal",42,8,"burn isolated tree for charcoal")
                    elseif work==ACTIONS.CHOP and TheWorld.state.isday and deficit(h,s,"log")>0 and hasTool("CHOP",v) then
                        -- Hounds lie about in the lot; the work refuses a tree
                        -- beside one, so the nearest was offered for ever.
                        if not nearDanger(pos,h.actor) and not require("wicker_treeguard").Hears(pos) then
                            offer(v,"CHOP","log",woodShort and 72 or 45,8,"chop tree for wood",{woodShort=woodShort or nil})
                        end
                    end
                elseif not atBase and v:HasTag("boulder") and work==ACTIONS.MINE then
                    local product=require("wicker_yields").Product(v,"MINE",function(k)
                        -- The full provenance snapshot is populated after
                        -- the resource survey, so use the live targets here.
                        local bill=forecast and forecast.due[k]
                        local due=bill and bill>(forecast.available[k] or 0)
                        local mission=Autonomy.Target(k)
                        local have=s.counts[k] or 0
                        local gap=math.max(h:target(k,0),h:reserved(k))-have
                        if due then gap=math.max(gap,bill-(forecast.available[k] or -h:reserved(k))) end
                        return gap,mission and mission>have and 2 or due and 1 or 0
                    end)
                    if product and hasTool("MINE",v) then
                        offer(v,"MINE",product,44,8,"mine wild boulder for "..product)
                    end
                elseif not atBase and v.components.pickable and v.components.pickable:CanBePicked() then
                    local product=v.components.pickable.product
                    if (product=="twigs" or product=="cutgrass") and deficit(h,s,product)>0
                        and h:target(product,0)>0 and not nearDanger(pos,h.actor) then
                        -- Anywhere the survey looks: the nearest wild tufts
                        -- stood just past the old 40 (SV1).
                        offer(v,"pick",product,49,3,"harvest "..product)
                    end
                end
            end
        end
    end
    -- Fifty-six trees planted, wood wanted for two weeks and not one felled
    -- (SV1): say what stood in the way.
    if deficit(h,s,"log")>0 and GetTime()-(h.noWoodSaid or -math.huge)>120 then
        h.noWoodSaid=GetTime()
        local n={all=0,young=0,away=0,danger=0,busy=0,home=0}
        for _,v in ipairs(area) do
            if v:IsValid() and fuelTrees[v.prefab] and not v:HasTag("stump") then
                local pos=v:GetPosition()
                n.all=n.all+1
                if not h:available(v) then n.busy=n.busy+1 end
                if require("wicker_home_range").Contains(s.home,pos,BASE_RADIUS) then n.home=n.home+1 end
                if require("wicker_woodlot").Growing(h,v) then n.young=n.young+1 end
                local bad,what=nearDanger(pos,h.actor)
                if bad then n.danger,n.what=n.danger+1,what end
            end
        end
        print(string.format("[Wickerbot] WOOD short=%d trees=%d young=%d inyard=%d danger=%d/%s busy=%d axe=%s full=%s lot=%s",deficit(h,s,"log"),
            n.all,n.young,n.home,n.danger,tostring(n.what),n.busy,tostring(GetValidRecipe and Knowledge.Plan(h,"axe")~=nil),tostring(s.full),tostring((require("wicker_woodlot").Trees(h)))))
    end
    for _,item in pairs(h.actor.components.inventory.itemslots) do
        if string.sub(item.prefab,1,4)=="dug_" and Resources.Stock[item.prefab] then
            for _,chest in ipairs(h.stores) do
                if chest:IsValid() and h:available(chest) and not chest.components.container:IsOpenedByOthers(h.actor)
                    and chest.components.container:CanAcceptCount(item,1)>0 then
                    offer(chest,"store",item.prefab,75,4,"deliver "..item.prefab.." to player")
                end
            end
        end
    end
    local resume,why=resumeDrop(h,s)
    s.deliveryBlocked=not resume and why or nil
    if s.deliveryBlocked then require("robot/resource_outcome").Note(h,"resources","resume",why) end
    if resume then s.resourceOptions[#s.resourceOptions+1]=resume end
    if village then s.resourceOptions[#s.resourceOptions+1]=village end
    -- 157 walks to an old grazing ground in a hundred days, three trees felled,
    -- and the wood stood at nothing throughout (SV1). No new walk for manure
    -- while she could be felling a tree she needs.
    if woodOffer and pasture and pasture.kind=="travel" then pasture=nil end
    if pasture then s.resourceOptions[#s.resourceOptions+1]=pasture end
    if village and not (pasture and (pasture.kind=="pickup" or pasture.penTransit)) and
        (not score or village.urgency-math.min(12,village.roundTrip/16)>score) then return village end
    if pasture then
        local priority=pasture.urgency-math.min(9,pasture.distance/12)
        if not score or priority>score then return pasture end
    end
    -- A barren home bush yields nothing until fed: ahead of routine gathering.
    -- Feeding barren home plants is offered on its own, so another resource
    -- chore never hides it.
    s.transplantFeed=transplantPlan
    -- Fertilizer she carries for these plants stays with her until they are fed.
    h.fertilizerNeed=fertilizerNeed(h)
    if transplantPlan then
        local _,held=h.actor.components.inventory:Has(transplantPlan.item,1)
        transplantPlan.held=held>0 or nil
    end
    if transplantPlan and (not best or (best.urgency or 0)<transplantPlan.urgency) then return transplantPlan end
    return best or transplantPlan
end

local function storePlant(h,chest,name)
    local inv=h.actor.components.inventory
    return h:atContainer(chest,function()
        for slot,item in pairs(inv.itemslots) do
            if item.prefab==name then
                local n=chest.components.container:CanAcceptCount(item,units(item))
                if n>0 then
                    return require("wicker_inventory").Put(h,inv,slot,item,chest,n)>0
                end
            end
        end
        return false
    end,function() return heldCount(h,name)>0 end,"STORE_"..name)
end

-- A Guide may run only its own village steps, including recruitment,
-- retreat and return. A simultaneous autonomous resource plan is unrelated.
function Resources.WorkManureOrder(h,s,order)
    local plan,trip=s.orderedVillage,Village.Trip()
    if h.playerOrder~=order or not plan or plan.orderId~=order.id
        or trip and trip.orderId~=order.id or not (plan.kind=="pig_village" or pigSteps[plan.kind]) then
        return false,"等候当前指令的猪人目标 / Waiting for this order's pig"
    end
    return Resources.Work(h,s,plan)
end

function Resources.Work(h,s,plan)
    if not plan then return false end
    if plan.decision then h.proposal=plan.decision end
    if plan.kind=="CHOP" and plan.item=="log" and plan.entity and plan.entity:IsValid() then
        -- Replanning after the chest transfer must not immediately send
        -- the very same cones back to storage before the axe swings.
        h.felling={tree=plan.entity,expires=GetTime()+TUNING.SEG_TIME}
        if require("wicker_treeguard").Pack(h) then return true end
    end
    if plan.kind=="resume_drop" then
        local function needed()
            local o=TheWorld.components.wicker_survivor
            return not o.playerOrder and not o.moveOrder and TheWorld.state.isday
                and Delivery.Needed(h,TheWorld,plan.site,plan.item,GetTime())
        end
        if not needed() or not h:canReceive(plan.item) then return false,"drop demand or capacity changed" end
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.validfn=function() return needed() and h:canReceive(plan.item) end
        act.wickerStep="REVISIT_DROP"
        act:AddSuccessAction(function()
            if act.wickerCancelled then return end
            if not Delivery.Arrive(h,TheWorld,h.actor:GetPosition(),plan.site,plan.item) then
                plan.site.retry=GetTime()+20
            end
            h.resourceScan=nil
            require("wicker_observe_spread").Forget(h,"resources")
        end)
        h.submit(act,function() plan.site.retry=GetTime()+20 end)
        return true
    end
    if plan.kind=="crystal_ice" then return Ice.Work(h,plan) end
    if plan.kind=="pig_village" then
        local gap=villageGap(h,h:counts())
        local acted,reason,delay,signal=Village.Work(h,s,plan,gap,nearDanger,retreatPoint)
        if (plan.stage=="prepare" or plan.stage=="select_pig") and signal=="village" then
            local nextStep=Village.Observe(h,s,gap,manurePlan,nearDanger,retreatPoint)
            if nextStep and nextStep.stage~=plan.stage then return Resources.Work(h,s,nextStep) end
        end
        return acted,reason,delay,signal
    end
    if plan.kind=="werepig_hunt" or plan.kind=="werepig_loot" then return Hunt.Work(h,s,plan,retreatPoint,manureGap,nearDanger) end
    if plan.kind=="honey" or plan.kind=="stone_fruit" then return HomeFood.Work(h,s,plan) end
    if plan.kind=="bird_harvest" then return Birds.Work(h,s,plan) end
    if plan.kind=="shore_fishing" then return Fishing.Work(h,s,plan) end
    if plan.kind=="water_tree" then return WaterTree.Work(h,s,plan) end
    if plan.kind=="drying_rack" then return Drying.Work(h,s,plan) end
    if plan.kind=="light_fuel" then return LightFuel.Work(h,s,plan) end
    if plan.kind=="pasture" then return Pasture.Work(h,s,plan) end
    if plan.kind=="pen_exit" then return Pasture.LeavePen(h,plan) end
    if not plan.entity:IsValid() or not h:available(plan.entity) then return false end
    if s.world and plan.village and (plan.kind=="pig_meat" or plan.kind=="pig_bait") then
        local t=Village.Trip()
        if not t or t.pig~=plan.entity then return false end
        local rows
        if plan.kind=="pig_meat" then rows=Bait.Meat(h,h:counts(),4,t.pig)
        else rows=Bait.Stock(h,h:counts(),3,t.pig,math.max(0,t.batch-t.dropped),true) end
        local step,status=require("robot/manure").Payment(h,s,plan,rows)
        if not step then
            if status=="budget" then return "continue" end
            return false,"已分配的食物有变 / Packed feed changed",1,"pig_activity"
        end
        plan=step
    end
    local v,kind,name=plan.entity,plan.kind,plan.item
    local function requested()
        if plan.opportunity then
            local facts=h.resourcePlanFacts
            if not facts or facts.signature~=plan.forecast then return false end
            local active=h.context or s
            local now=setmetatable({counts=h:counts()},{__index=active})
            return opportunity(h,now,v,facts,h:freeSlots())~=nil
        end
        if kind=="MINE" and not require("wicker_yields").Outputs(v,"MINE")[name] then return false end
        if not s.provenance or not s.targets then return true end
        local facts=h.resourcePlanFacts
        if facts and facts.due[name] then
            local raw=require("robot/resource_account").Live(h,function(item) return not item:HasTag("nocrafting") end)
            if (raw[name] or 0)<facts.due[name]+h:reserved(name) then return true end
        end
        local counts=h:counts()
        return (counts[name] or 0)<math.max(h:target(name,0),h:reserved(name))
    end
    if kind=="store" then return storePlant(h,v,name) end
    if kind=="pickup" then
        if name=="poop" then return Pasture.Collect(h,plan) end
        local acted,why=h:pickup(v,function()
            if v.prefab~=name or v.components.wicker_harvest_drop then return false,"drop changed or claimed" end
            if not requested() then return false,"demand or allocation changed" end
            if plan.workToken and not require("wicker_field_safety").SafeAt(h.actor,v:GetPosition()) then
                return false,"unsafe work site"
            end
            if not Materials.LocalDrop(h.actor,s.home,v) then return false,"outside collection range" end
            if nearDanger(v:GetPosition(),h.actor) then return false,"unsafe site" end
            if not plan.opportunity and Materials.IsStaple(name) and (h:counts()[name] or 0)>=h:target(name,targets[name]) then
                return false,"stock target met"
            end
            return true
        end)
        if acted then return acted end
        require("wicker_observe_spread").Forget(h,"resources")
        return false,string.format("pickup %s/%s %s: %s",name,tostring(v.GUID),TheWorld.state.phase or "?",
            why or "target or validity changed"),2,"resource_pickup"
    elseif kind=="pick" then
        return h:action(v,ACTIONS.PICK,nil,function() return v.components.pickable and v.components.pickable:CanBePicked() end)
    elseif TOOL[kind] then
        if h.proposal then
            local acted=require("robot/worksite").Material(h,h.proposal,v,requested)
            if acted~=nil then return acted end
        end
        return h:work(v,ACTIONS[kind],TOOL[kind],requested)
    elseif kind=="light" then
        if not requested() or not canBurn(h,s,v) then return false end
        local torch=h:held("torch")
        if not torch then return h:fetch("torch",1) or h:craft("torch") end
        return h:action(v,ACTIONS.LIGHT,torch,function() return requested() and canBurn(h,s,v) end,
            function() return v:IsValid() and (v:HasTag("burnt") or v.components.burnable and v.components.burnable:IsBurning()) end)
    elseif kind=="feed_transplant" then
        local function stillNeeded()
            return barrenTransplant(v) and (h:counts()[name] or 0)>Spend.Hold(h,name)
        end
        if not stillNeeded() then return false end
        local item=h:held(name)
        if not item then
            -- One trip carries enough for every barren plant at home.
            local n=0
            for _,e in ipairs(h.nearby or {}) do if barrenTransplant(e) then n=n+1 end end
            local spare=(h:counts()[name] or 0)-Spend.Hold(h,name)
            local _,owned=h.actor.components.inventory:Has(name,1)
            return h:fetch(name,owned+math.max(1,math.min(n,spare)),stillNeeded)
        end
        local function recovered() return v:IsValid() and not require("wicker_command_fertilize").Needs(v) end
        return h:action(v,ACTIONS.FERTILIZE,item,stillNeeded,recovered)
    elseif kind=="withdraw" then
        local point=retreatPoint(h,v)
        return point and h:walkOut(v,point)
    elseif pigSteps[kind] then
        local trip=plan.village and Village.Trip()
        if plan.village and (not trip or trip.pig~=v) then return false end
        if h.manurePig~=v then h.pigGiftAt=nil end
        h.manurePig=v
        local function report(reason,a)
            if reason then
                if a then a.reason=reason end
                if h.pigDeferWhy~=reason or h.pigDeferTarget~=v then
                    print(string.format("[Wickerbot] PIG_DEFER target=%d stage=%s cause=%s",v.GUID,kind,reason))
                    h.pigDeferWhy,h.pigDeferTarget=reason,v
                end
            end
            return reason==nil
        end
        local function blocked()
            local why=PigField.Unavailable(h,s,v)
            if why then return why end
            if v.components.werebeast:IsInWereState() then return "pig has already transformed" end
            if nearDanger(v:GetPosition(),h.actor) and not (kind=="lead_pig" and trip and trip.dropped==0
                and PigField.Leader(v)==h.actor and require("wicker_survey_routes").LocalRoute(h,plan.point)) then
                return "hostile near pig"
            end
            if kind~="wait_pig" then
                if not PigField.Active(v) then return "pig is not active to eat" end
                if hasPendingMeat(v) then return "pig already holds meat" end
                if meatRemaining(v)<=0 then return "pig has reached the transformation threshold" end
            end
        end
        local reason=blocked()
        if reason then report(reason); return false,reason,1,"pig_activity" end
        if kind=="wait_pig" then
            local _,waiting=watchPending(h,v)
            if not waiting then return false,"no further local observation of this pig is needed",1,"pig_activity" end
            return false,"waiting for pig to eat accepted meat",1,"pig_activity"
        end
        if kind=="lead_pig" then
            local function following(a)
                return report(blocked() or (PigField.Leader(v)~=h.actor and "pig no longer follows actor" or nil)
                    or (nearDanger(plan.point,h.actor) and "route toward hostile" or nil),a)
            end
            return h:walkOut(v,plan.point,following)
        end
        local function stocked()
            local counts=h:counts()
            local available=(counts[name] or 0)-Spend.Hold(h,name)
            if trip or name=="lightbulb" then available=Bait.Spare(h,counts,name) end
            if trip and kind=="pig_bait" and plan.exact then available=Bait.Allowance(h,counts,plan.exact) end
            return available,trip and math.max(0,trip.batch-trip.eaten) or math.min(4,manureGap(h,counts))
        end
        local function canFeed(a)
            local why=blocked()
            if not why then
                local available,wanted=stocked()
                if wanted<=0 then why="manure target met"
                elseif available<=0 then why="food used or reserved"
                elseif kind=="pig_bait" or kind=="pig_meat" and meatRemaining(v)==1 then
                    why=PigField.Unsafe(h,s,v,retreatPoint)
                    if not why and kind=="pig_meat" then
                        local staged=trip and Village.Ground(trip,v) or groundBait(v)
                        if trip and trip.given>=3 and staged>0 then
                            local _,left=Bait.Stock(h,h:counts(),3,v,math.max(0,trip.batch-trip.dropped),true)
                            wanted=math.min(wanted,staged+left)
                        end
                        if staged<wanted then why="vegetables no longer in feeding range" end
                    end
                end
            end
            return report(why,a)
        end
        if not canFeed() then return false,h.pigDeferWhy,1,"pig_activity" end
        if kind=="pack_pig_bait" then return h:fetch(name,plan.count,canFeed) end
        local item=plan.exact or h:held(name)
        if plan.exact and (not item:IsValid() or item.components.inventoryitem:GetGrandOwner()~=h.actor) then return false end
        if not item and trip then return false,"packed supplies changed",1,"pig_activity" end
        if not item then return h:fetch(name,plan.count,canFeed) end
        if kind=="pig_meat" then
            local before=heldCount(h,name)
            local function accepted(a)
                if not canFeed(a) then return false end
                local trader,e=v.components.trader,item.components.edible
                if not (trader and e and e:GetHealth(v)<0) then return report("meat no longer triggers werebeast",a) end
                local able,why=trader:AbleToAccept(item,h.actor,1)
                if not able then return report("native trader unavailable: "..(why or "disabled"),a) end
                if not trader:WantsToAccept(item,h.actor,1) then return report("native trader does not want this meat",a) end
                return true
            end
            -- A targeted GIVE lets the native locomotor track a pig that walks
            -- while the actor approaches, as it does for ordinary player input.
            if h:action(v,ACTIONS.GIVE,item,accepted,function()
                local given=heldCount(h,name)<before
                if given then
                    h.pigDeferWhy,h.pigGiftAt=nil,GetTime(); watchPending(h,v)
                end
                return given
            end) then return true end
            if accepted() then report("game offered no GIVE for this pig and food") end
            return false,h.pigDeferWhy,1,"pig_activity"
        end
        local drop=PigField.DropPoint(h,v,trip)
        if not drop then return false,"no safe vegetable drop position within native feeding range" end
        local action=h.findAction(h.actor.components.playeractionpicker:GetPointActions(drop,item,false),ACTIONS.DROP)
        if not action then return false,"game offered no DROP for vegetable feed" end
        local before=heldCount(h,name)
        local stack=units(item)
        action.options.wholestack=stack<=plan.count
        action.validfn=function(a)
            if not canFeed(a) then return false end
            local available,wanted=stocked()
            local quantity=action.options.wholestack and units(item) or 1
            if v:GetPosition():DistSq(drop)>9^2 then return report("pig moved away from the drop position",a) end
            if (trip or name=="lightbulb") and not Bait.Eligible(h,item,3,v) then return report("bait no longer suitable",a) end
            local staged=trip and Village.Ground(trip,v) or groundBait(v)
            if quantity>math.min(available,wanted-staged,trip and trip.batch-trip.dropped or math.huge) then return report("vegetable quantity changed",a) end
            return veggie(item,v)
        end
        action:AddSuccessAction(function()
            action.wickerEffect=heldCount(h,name)<before
        end)
        if trip then Village.ArmDrop(h,v,item,action) end
        h.submit(action,function() h:failed(v) end)
        return true
    end
    return false
end

return Resources
