local Approach = require("wicker_approach")
local Nav = require("wicker_land_navigation")
local History = require("wicker_history")
local Decision = require("wicker_decision")
local Machine = require("wicker_task_state")
local EmergencyObservation = require("wicker_emergency_observation")
local Survival = require("wicker_survival")
local Dark = require("wicker_dark")
local Combat = require("wicker_combat")
local EquippedLight = require("wicker_equipped_light")
local Retreat = require("wicker_retreat")
local Raid = require("wicker_raid")
local Pond = require("wicker_pond_threat")
local Meals = require("wicker_meals")
local Rations = require("wicker_rations")
local Feed = require("wicker_beefalo_feed")
local Trade = require("wicker_trade")
local Books = require("wicker_books")
local BookHarvest = require("wicker_book_harvest")
local Resources = require("wicker_resources")
local Spread = require("wicker_observe_spread")
local PigPresence = require("wicker_pig_presence")
local BulbExpedition=require("wicker_bulb_expedition")
local Farm = require("wicker_farm")
local Dragonpie = require("wicker_dragonpie")
local Water = require("wicker_farm_water")
local Repair = require("wicker_gear_repair")
local Cane = require("wicker_walking_cane")
local SeasonGear = require("wicker_season_gear")
local House = require("wicker_housework")
local WorkTravel = require("wicker_work_travel")
local Kernel = require("robot/kernel")
local Homeostasis = require("robot/homeostasis")
local Learning = require("robot/learning")
local Perception = require("robot/perception")
local Brain = {}
Brain.__index = Brain

local function snapshot(actor,home)
    local c=actor.components
    local x,_,z=actor.Transform:GetWorldPosition()
    local bag,oldest=History.Pack(actor)
    local light,lightStock=Survival.LightSupply(actor)
    return {day=TheWorld.state.cycles, time=TheWorld.state.time, season=TheWorld.state.season,
        phase=TheWorld.state.phase,bag=bag,oldest=oldest,light=light,lightStock=lightStock,
        x=x,z=z, homeX=home and home.x,homeZ=home and home.z, ghost=actor:HasTag("playerghost"),
        hunger=c.hunger.current, health=c.health.currenthealth, sanity=c.sanity.current,
        temperature=c.temperature:GetCurrent(),wetness=c.moisture:GetMoisture(),rain=TheWorld.state.israining}
end

local function distance(actor,action)
    local target=action.target
    if target and target:IsValid() then
        if target.components.inventoryitem and target.components.inventoryitem:IsHeldBy(actor) then return 0 end
        return math.sqrt(actor:GetDistanceSqToInst(target))
    end
    local pt=action:GetActionPoint()
    return pt and actor:GetPosition():Dist(pt) or 0
end

local function count(inv,prefab)
    local _,n=inv:Has(prefab,1)
    return n
end

-- Verify the effects most likely to differ after a teammate or ground stack moves.
local function evidence(actor,a)
    local inv, target, item = actor.components.inventory, a.target, a.invobject
    local id=a.action.id
    if id=="WALKTO" then return function() return distance(actor,a)<=2 end end
    if id=="PICKUP" then
        local before=count(inv,target.prefab)
        return function() return require("wicker_storage").PickupGain(inv,target,before)>0 end
    end
    if id=="EAT" then
        local name,before=item.prefab,count(inv,item.prefab)
        local c=actor.components
        local hp,sp,hunger=c.health.currenthealth,c.sanity.current,c.hunger.current
        return function()
            return count(inv,name)<before and (c.health.currenthealth>hp or c.sanity.current>sp or c.hunger.current>hunger
                or a.wickerStep=="EAT_COOLING_FOOD" and a.wickerEffect==true)
        end
    end
    if id=="EQUIP" then
        local slot=item.components.equippable.equipslot
        return function() return inv:GetEquippedItem(slot)==item end
    end
    if id=="UNEQUIP" then
        local slot=item.components.equippable.equipslot
        return function()
            return item:IsValid() and item.components.inventoryitem:GetGrandOwner()==actor and inv:GetEquippedItem(slot)~=item
                and (a.wickerStep~="STOW_UNUSED_GEAR" or not item.components.fueled or not item.components.fueled.consuming)
        end
    end
    if id=="BUILD" and a.wickerExpectedProduct then return function() return a.wickerBuilt==true end end
    if id=="PICK" and target.components.pickable then
        return function() return a.wickerPicked==true end
    end
    if id=="PICK" then return function() return not target:IsValid() or not target:HasTag("pickable") end end
    if id=="INTERACT_WITH" and target:HasTag("tendable_farmplant") then
        return function() return not target:IsValid() or not target:HasTag("tendable_farmplant") end
    end
    -- Container transfers and GIVE expose their own component-level postconditions.
    return function() return a.wickerEffect~=false end
end

local function signature(option,s,signal,house)
    local state=TheWorld.components.wicker_survivor
    if option and option.id=="player_order" then
        local o=option.target
        return table.concat({o.id,o.cancel and "cancel" or o.remaining or "",s.stockVersion or "",s.potAccess or "",
            s.packSlots or 0,TheWorld.state.phase},"/")
    end
    if signal=="book_stock" then return s.stockVersion end
    if signal=="dragonpie_pot" then return s.potAccess end
    if signal=="farm_inputs" then
        local field=s.field
        return table.concat({house.farmStatus or "",field and field.plot or "",field and field.action or "",
            s.stockVersion or "",s.storageVersion or "",s.packSlots or 0,TheWorld.state.phase},"/")
    end
    if option and (option.id=="repair_gear" or option.id=="prepare_walking_cane" or option.id=="season_gear") then
        local p=option.target
        return table.concat({p.kind,p.item and p.item.GUID or 0,p.kit and p.kit.GUID or 0,
            s.stockVersion or "",s.packSlots or 0},"/")
    end
    if not signal and option and option.id=="read_book" then
        local b=option.target or {}
        local t=b.entity
        return table.concat({b.phase or "read",b.bookName or t and t.prefab or "",t and t.GUID or 0,
            s.stockVersion or "",s.packSlots or 0}, "/")
    end
    if signal=="fishing_line" then
        local plan=option and option.target
        return plan and (plan.kind.."/"..tostring(plan.stage).."/"..tostring(plan.targetFish and plan.targetFish.GUID)) or "absent"
    end
    if signal=="pig_activity" then
        local pig=option.target and option.target.entity
        if not pig or not pig:IsValid() or not pig.components.werebeast then return "gone" end
        return table.concat({pig.GUID,pig:IsAsleep() and 1 or 0,pig.components.werebeast.triggeramount or 0,
            pig.components.werebeast:IsInWereState() and 1 or 0,option.target.kind},"/")
    elseif signal=="ghost_recovery" then
        return Survival.GhostSignal(state.actor)
    elseif s.danger and (option.tier==5 or option.id=="emergency_ration") then
        return EmergencyObservation.Signal(state.actor,s)
    elseif signal=="retreat" then
        local t=house.actor.components.temperature
        local cold=t and t:GetCurrent() or 36
        return table.concat({option.id,s.danger or "-",s.threat and s.threat.GUID or 0,s.hounds and 1 or 0,
            s.retreat and s.retreat.hold and 1 or 0,TheWorld.state.phase or "",math.floor(cold/5)}, "/")
    elseif signal=="book_effect" then
        return state.reading and state.reading.phase or "absent"
    elseif signal=="cow_pot" then
        return table.concat({s.cow and s.cow.entity.GUID or 0,s.feedPotState or "empty",
            s.packSlots or 0,(s.counts or {}).beefalofeed or 0,s.potAccess or ""},"/")
    elseif signal=="meal_pot" or signal=="meal_shortage" then
        s.mealInputs=s.mealInputs or Meals.Inputs(house)
        return table.concat({s.potAccess or "",s.need or "-",s.mealInputs,house.actor.components.hunger:GetPercent()<.26 and "critical" or "normal",s.full and "full" or "space"},"/")
    elseif signal=="rations" then
        local p=option.target
        return table.concat({p.kind,p.prefab or "",p.quantity or 0,s.potAccess or "",s.stockVersion or "",s.storageVersion or ""},"/")
    elseif signal=="exchange_reward" then
        return table.concat({s.exchange and s.exchange.signal or "absent",s.packSlots or 0,s.storageVersion or ""},"/")
    end
    local t=option.target and option.target.entity
    local stock=s.counts or {}
    return table.concat({option.reason,option.subject or "",option.target and (option.target.plot or option.target.kind) or "",t and t.GUID or 0,s.full and 1 or 0,
        s.feedPotState or "-",stock.twigs or 0,stock.beefalofeed or 0,stock.preparedfood or 0,s.stockVersion or 0,
        (option.id=="store" or option.id=="food_storage") and s.storageVersion or "",s.packSlots or 0}, "/")
end

local function failure(action, reason)
    if action.target and not action.target:IsValid() then return "target removed" end
    if action.invobject and not action.invobject:IsValid() then return "item no longer available" end
    return tostring(reason or action.reason or "native action failed")
end

local function changedWorld(actor,target,act)
    if not target then return end
    if not target:IsValid() then return "target removed" end
    local c=target.components
    local owner=c.inventoryitem and c.inventoryitem:GetGrandOwner()
    if owner and owner~=actor and owner:HasTag("player") then return "item taken by another player" end
    if c.container and c.container:IsOpenedByOthers(actor) then return "container in use" end
    if act.wickerStep=="COOK" and c.stewer and (c.stewer:IsCooking() or c.stewer:IsDone()) then return "pot occupied" end
    if act.action==ACTIONS.PICK and c.pickable and not c.pickable:CanBePicked() then return "plant no longer ripe" end
end

local function tickBrain(brain)
    local perf=TheWorld._wickerPerformance
    if perf then perf:Tick(brain) else brain:Tick() end
end

-- Re-rank on the next frame when danger changes or a newly confirmed food
-- shortage unlocks foraging. Multiple events still schedule just one tick.
function Brain:WakeForDecision()
    if self.governor then self.governor:Mark("wake") end
    if self.decisionWake then return end
    self.decisionWake=self.actor:DoTaskInTime(FRAMES,function()
        self.decisionWake=nil
        tickBrain(self)
    end)
end

function Brain:ListenForDanger()
    if self.listeningForDanger then return end
    self.listeningForDanger=true
    self.actor:ListenForEvent("wicker_giant_warning",function(_,data)
        if Raid.Hear(self.actor,self:Home(),data) then self:WakeForDecision() end
    end,TheWorld)
    self.actor:ListenForEvent("onsinkholesstarted",function() self:WakeForDecision() end,TheWorld)
    for _,event in ipairs({"fishingnibble","fishingstrain","fishingcollect"}) do
        self.actor:ListenForEvent(event,function() self:WakeForDecision() end)
    end
    self.actor:ListenForEvent("enterdark",function() self:WakeForDecision() end)
    self.actor:ListenForEvent("attacked",function(_,data)
        if data and data.attacker then self:WakeForDecision() end
    end)
    local function equipmentArrived(_,data)
        local item=data and data.item
        if not item or not (item.components.equippable or item.components.saddler or item.components.sewing
            or item.prefab=="heatrock") then return end
        local flight=self.flight
        if flight and (flight.action.action==ACTIONS.BUILD or flight.action.action==ACTIONS.PICKUP
            or flight.action.action==ACTIONS.RUMMAGE or flight.action.action==ACTIONS.EQUIP) then
            flight.checkEquipment=true
        end
        self:WakeForDecision()
    end
    self.actor:ListenForEvent("itemget",equipmentArrived)
    self.actor:ListenForEvent("trade",function(inst,data)
        local ii=data and data.item and data.item.components.inventoryitem
        if ii and ii:GetGrandOwner()==inst then equipmentArrived(inst,data) end
    end)
    self.actor:ListenForEvent("newstate",function()
        if (self.combatThreat or self.nextCrop) and not self.actor.sg:HasStateTag("busy") and
            (not self.flight or self.machine.pending and self.machine.pending.ok~=nil) then self:WakeForDecision() end
    end)
end

function Brain:Home()
    local travel=TheWorld.components.wicker_shard_travel
    if travel and travel.trip and travel.trip.kind=="bulbs" and TheWorld:HasTag("cave") then return nil end
    if type(self.fixture)=="function" then return self.fixture() end
    return self.fixture or TheWorld.components.wicker_hearth:GetHome()
end

function Brain.new(actor, fixture, findAction)
    local self=setmetatable({actor=actor,fixture=fixture,approaches=Approach.new()},Brain)
    local survivor=TheWorld.components.wicker_survivor
    self.machine=Machine.new(GetTime,function(...) survivor:Record(...) end,survivor.taskState,survivor.subjectsResolved)
    survivor.subjectsResolved=nil
    survivor.machine,survivor.taskState=self.machine,nil
    self.house=House.new(actor,function(...) self:Submit(...) end,findAction)
    self.house.currentHome=function() return self:Home() end
    self.house.wakeForDecision=function() self:WakeForDecision() end
    Farm.Attach(self.house)
    require("wicker_shore_fishing").Attach(self.house,self.house.wakeForDecision)
    actor.components.inventory:ForEachItem(Dark.TrackTorch)
    local function observeBuild(_,data)
        if data and data.item then Dark.TrackTorch(data.item) end
        local action=self.flight and self.flight.action
        if action and action.wickerExpectedProduct and data and data.recipe and data.recipe.name==action.recipe
            and data.item and data.item.prefab==action.wickerExpectedProduct then action.wickerBuilt=true end
    end
    actor:ListenForEvent("builditem",observeBuild)
    actor:ListenForEvent("buildstructure",observeBuild)
    actor:ListenForEvent("actionfailed",function(_,data)
        if self.flight and data and data.action==self.flight.action then
            self.machine:Result(self.flight.token,false,failure(data.action,data.reason))
        end
    end)
    actor:ListenForEvent("wicker_order_changed",function()
        self.orderChanged=true
        self.machine.blocked.force_move,self.machine.blocked.player_order=nil,nil
        self:WakeForDecision()
    end)
    self:ListenForDanger()
    Kernel.Attach(self)
    return self
end

-- A native RUMMAGE success opens the lid. Keep the task in flight while the
-- container is open. Only the owner of this exact step can commit the transfer.
function Brain:WaitAtContainer(flight)
    local a,actor=flight.action,self.actor
    local target=a.target
    local box=target:IsValid() and target.components.container
    if not box or not box:IsOpenedBy(actor) then
        self.machine:Result(flight.token,false,"container did not open")
        return
    end
    local valid=a.validfn
    a.validfn=function(act)
        return target:IsValid() and target.components.container==box and box:IsOpenedBy(actor)
            and actor:IsNear(target,4) and valid(act)
    end
    self.machine:Poll(true,0,true)
    local seconds=3+2*math.random()
    print(string.format("[Wickerbot] CONTAINER_OPEN %s wait=%.2fs",target.prefab,seconds))
    local timer=actor:DoTaskInTime(seconds,function()
        if self.flight~=flight then return end
        flight.containerReady=true
        self:Tick()
    end)
    flight.release=function()
        timer:Cancel()
        if target:IsValid() and target.components.container==box and box:IsOpenedBy(actor) then box:Close(actor) end
    end
end

-- SGwilson checks held work input at frame 14 of the normal chop/mine loop.
-- Wake at that point, with a new BufferedAction so each hit gets its own receipt.
local function scheduleSwing(brain,action)
    local actor,sg=brain.actor,brain.actor.sg
    local state=action.action==ACTIONS.CHOP and "chop" or action.action==ACTIONS.MINE and "mine" or nil
    if not state or sg.currentstate.name~=state or sg.statemem.action~=action then return end
    local target,tool=action.target,action.invobject
    local work=target and target:IsValid() and target.components.workable
    if not work or not work:CanBeWorked() or work:GetWorkAction()~=action.action or not tool or not tool:IsValid() then return end
    local delay=math.max(FRAMES,14*FRAMES-sg:GetTimeInState())
    local swing={action=action,task=brain.machine.current,at=GetTime()+delay,
        from=actor:GetPosition(),to=target:GetPosition()}
    brain.swing=swing
    actor:DoTaskInTime(delay,function()
        if brain.swing==swing then
            swing.ready=true
            tickBrain(brain)
            if brain.swing==swing then brain.swing=nil end
        end
    end)
end

local function sameSwing(brain,swing)
    local actor,old=brain.actor,swing.action
    return brain.machine.current==swing.task and actor.sg.statemem.action==old
        and old.target:IsValid() and old.invobject:IsValid()
        and actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)==old.invobject
        and actor:GetDistanceSqToInst(old.target)<=actor.components.locomotor.arrive_dist^2
        and actor:GetPosition():DistSq(swing.from)<.01 and old.target:GetPosition():DistSq(swing.to)<.01
end

function Brain:Submit(action,onTimeout,alreadyQueued)
    local m,actor=self.machine,self.actor
    local swing=self.swing
    self.swing=nil
    if not alreadyQueued and not action.wickerRetreat and not action.wickerDuelTarget then
        local equip=Cane.ForWalk(self.house,self.observation,action,m.current)
        -- Confirm only the equipment change. The owning task replans its walk
        -- from the live goal on the next tick and keeps its own arrival receipt.
        if equip then action,onTimeout=equip,nil end
    end
    local original=action
    local detour,refusal
    if not alreadyQueued then
        self.landRoute=self.landRoute or {}
        local waypoint
        waypoint,refusal=Nav.Plan(actor,action,self.landRoute)
        local finding=refusal==Nav.Searching
        if finding then
            -- The long-range search finishes within a few frames: hold
            -- position for one step, then the task replans and walks it.
            refusal,waypoint=nil,actor:GetPosition()
        end
        if waypoint then
            action=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,waypoint)
            action.wickerStep=finding and "FIND_ROUTE" or "FOLLOW_COAST"
            detour={coast=true}
            local checkedAt=-math.huge
            local targetAt=original.target and original.target:GetPosition()
            action.validfn=function()
                if not original:IsValid() or targetAt and original.target:GetPosition():DistSq(targetAt)>4 then return false end
                if GetTime()-checkedAt>=.25 then
                    if not Nav.Leg(actor,actor:GetPosition(),waypoint,true) then return false end
                    checkedAt=GetTime()
                end
                return true
            end
        end
    end
    if not alreadyQueued and not detour and not refusal and not action.wickerRetreat and not action.wickerDuelTarget and action.wickerStep~="OPEN_RAID_EXIT" and m.current.tier<5 then
        local waypoint,route=self.approaches:Detour(actor,m.current.id,action)
        if waypoint then action,detour=waypoint,route end
    end
    if swing and not alreadyQueued and swing.action.target==action.target and swing.action.action==action.action
        and swing.action.invobject==action.invobject and sameSwing(self,swing) and CanEntitySeeTarget(actor,action.target) then
        -- Both actors are still at the previous hit. Stock held work pushes its
        -- next swing directly into the stategraph here, without another walk.
        action.options.do_not_locomote=true
        action.options.no_predict_fastforward=true
    end
    local target=original.target or original.invobject
    local name=target and target.prefab or action.recipe
    local point=action.target and action.target:GetPosition() or action:GetActionPoint()
    local trace={guid=action.target and action.target.GUID or action.invobject and action.invobject.GUID,
        x=point and point.x,z=point and point.z,item=action.invobject and action.invobject.prefab}
    local token=m:BeginStep(action.wickerStep or action.action.id,name,distance(actor,action),trace)
    m.pending.native=action.action.id
    WorkTravel.Begin(TheWorld.components.wicker_experience,actor,self.observation.home,self.selectedOption,original,detour)
    self.flight={action=action,token=token,observe=evidence(actor,action),timeout=onTimeout,
        resourceKind=m.current.id=="resources" and self.observation.resources and self.observation.resources.kind,
        detour=detour,startedPhase=m.phase,originalTarget=original.target}
    if action.wickerCombat and action.action==ACTIONS.ATTACK then
        self.flight.release=Combat.WatchHit(actor,action,function() self:WakeForDecision() end)
    elseif action.action.id=="PICK" and action.target.components.pickable then
        local function picked(_,data)
            if data and data.picker==actor then action.wickerPicked=true end
        end
        -- Some plants remove themselves in onpickedfn. The picker receives
        -- its own loot event before the plant (and its listeners) disappear.
        local function received(_,data)
            if data and data.object==action.target then
                action.wickerPicked=true
                local plant=data.object
                if plant.is_oversized and plant.plant_def and data.loot then
                    local order=TheWorld.components.wicker_survivor.playerOrder
                    local claim=m.current.id=="player_order" and order and order.kind=="harvest" and order.id or nil
                    for _,item in ipairs(data.loot.prefab and {data.loot} or data.loot) do
                        require("wicker_giant_harvest").CommandPicked(self.house,plant.plant_def,item,claim)
                    end
                end
            end
        end
        actor:ListenForEvent("picked",picked,action.target)
        actor:ListenForEvent("picksomething",received)
        self.flight.release=function()
            actor:RemoveEventCallback("picked",picked,action.target)
            actor:RemoveEventCallback("picksomething",received)
        end
    end
    local nativeValid=action.validfn
    local mobile=not detour and not alreadyQueued and action.target and action.target.components.locomotor and action.target
    local lastTarget=mobile and mobile:GetPosition()
    local home=self.observation.home
    local departingDuringRaid=self.observation.raid~=nil
    local forced=m.current.id=="force_move"
    local usesHome=m.current.tier<5 and not action.wickerRetreat
    -- Personal meals and treatment can outrank routine sheltering. Validate
    -- their actual destination as well, including a stove beyond the fire.
    local function litForWork()
        return forced or not usesHome or not self.observation.holdNightLight
            or not (action.target or point) or Dark.WorkAccess(actor,action.target,point)
    end
    -- The locomotor and stategraph call validfn every frame. The cheap
    -- ownership checks run each time; route, light and hazard checks (each a
    -- spatial query) run at most four times per second.
    local checkedAt,checkedValid=-math.huge,true
    local function routeStillSafe(a)
        if not litForWork() then return false end
        if not forced and m.current.tier<5 and not action.wickerRetreat and not require("wicker_brightshade").ClearLeg(actor,point) then return false end
        if not forced and m.current.tier<5 and not action.wickerRetreat and action.wickerStep~="OPEN_RAID_EXIT"
            and actor._wickerPondSight and #actor._wickerPondSight.rows>0 then
            local animal=action.wickerDuelTarget
            local intent=animal and Pond.Kind(animal) and Water.Intent(self.house,animal)
            if not Pond.WorkRoute(actor,point,intent and intent.allowed() and animal or nil) then return false end
        end
        local raid=self.observation.raid
        if departingDuringRaid and raid and not action.wickerRetreat and action.wickerStep~="OPEN_RAID_EXIT"
            and not Raid.AllowsApproach(raid,actor:GetPosition(),point) then return false end
        if usesHome then
            local anchor=self:Home()
            if (anchor==nil)~=(home==nil) or anchor and anchor:DistSq(home)>1 then return false end
        end
        if mobile and mobile:IsValid() then
            local current=mobile:GetPosition()
            if current:DistSq(lastTarget)>1 then
                local newWaypoint,denied=Nav.Plan(actor,a,self.landRoute)
                if newWaypoint or denied then return false end
                lastTarget=current
            end
        end
        return true
    end
    action.validfn=function(a)
        if not m.pending or m.pending.token~=token then return false end
        if m.current.id=="player_order" then
            local order=TheWorld.components.wicker_survivor.playerOrder
            if not order or m.current.binding and m.current.binding.site~="quill/"..order.id then return false end
        end
        local now=GetTime()
        if now-checkedAt>=.25 or now<checkedAt or not checkedValid then
            checkedAt,checkedValid=now,routeStillSafe(a)
        end
        if not checkedValid then return false end
        return not nativeValid or nativeValid(a)
    end
    local function result(ok,reason)
        -- A completed native step may have moved stock. Invalidate memoized views.
        Perception.Bump()
        m:Result(token,ok,reason)
        if ok and m.pending and m.pending.token==token and self.flight and self.flight.token==token then
            scheduleSwing(self,action)
            local order=TheWorld.components.wicker_survivor.playerOrder
            local task=m.current.id
            local harvest=task=="harvest" or task=="farm" or task=="harvest_book"
                or task=="player_order" and order and order.kind=="harvest"
            if harvest and (action.action==ACTIONS.PICK or action.action==ACTIONS.HARVEST or action.action==ACTIONS.PICKUP) then
                self.nextCrop=true
                self:WakeForDecision()
            end
        end
        if (self.combatThreat or action.wickerDuelTarget) and self.flight and self.flight.token==token then self:WakeForDecision() end
    end
    action:AddSuccessAction(function()
        if action.wickerContainerTransfer then
            if self.flight and self.flight.token==token and m.pending and m.pending.token==token then
                self:WaitAtContainer(self.flight)
            end
        else
            local run=m.current
            require("wicker_item_use").Note(self.house,action,run)
            result(true,"native action completed")
        end
    end)
    action:AddFailAction(function() result(false,failure(action,action.reason)) end)
    if refusal then
        if onTimeout then onTimeout() end
        result(false,refusal)
    elseif not litForWork() then
        result(false,"work route leaves night light")
    elseif not alreadyQueued then actor.components.playercontroller:DoAction(action) end
end

function Brain:StopMovement()
    self.swing=nil
    WorkTravel.Reset(self.actor)
    if self.flight then
        self.flight.action.wickerCancelled=true
        if self.flight.release then self.flight.release() end
    end
    self.flight=nil
    self.actor:ClearBufferedAction()
    self.actor.components.locomotor:Stop()
    self.actor.components.locomotor:Clear()
end

local completedBy = {feed_beefalo="GIVE", close_pen="ACTIVATE", tend="INTERACT_WITH", emergency_ration="EAT",
    harvest="PICK", gather="PICKUP", return_home="WALKTO", store="RUMMAGE", self_meal="EAT"}
local resourceActions={PICK=true,PICKUP=true,FERTILIZE=true,ADVANCE_TREE_GROWTH=true,LIGHT=true}

local function achieved(id,action,binding,context)
    local native=action.action.id
    local label=action.wickerStep
    if id=="equip_backpack" then
        return (label=="WEAR_GROUND_BACKPACK" or label=="SWAP_BACKPACK") and action.wickerEffect or label=="EMPTY_OLD_BACKPACK"
            or label=="EQUIP_BACKPACK"
    end
    if id=="repair_gear" then return label=="REPAIR_GEAR" and action.wickerEffect==true end
    if id=="prepare_walking_cane" then return label=="EQUIP_WALKING_CANE" end
    if id=="season_gear" then return SeasonGear.Achieved(label) end
    if label=="GET_TOOL" or label=="PICK_UP_COMBAT_GEAR" or label=="PICK_UP_SPARE_GEAR"
        or label and (label:match("^GET_MATERIAL_") or label:match("^PICK_MATERIAL_")) then return false end
    if id=="care_beefalo" then
        return (label=="BRUSH_HOME_BEEFALO" or label=="FEED_BEEFALO_TRAINING_BITE") and action.wickerEffect==true
            or label=="DISMOUNT_HOME_BEEFALO" and action.wickerRideAdvanced==true
    end
    if id=="read_book" and label=="SHELVE_BOOK" then return action.wickerEffect==true end
    if id=="dragonpie" then return label=="STORE_DRAGONPIE" and action.wickerEffect==true end
    if id=="recover_pot" then return label=="RETURN_OWN_POT_INGREDIENTS" and action.wickerEffect==true and action.wickerPotReturned==true end
    if completedBy[id]==native then return true end
    if id=="farm" and binding and binding.group=="giant" then return action.wickerWorkFinished or native=="PICKUP" end
    if id=="resources" then
        -- Opening, collecting, picking and salting stone fruit form one
        -- session. It ends when the fresh observation offers no further step.
        local site=binding and binding.site
        if site and site:match("^food/") then
            return not require("wicker_stone_fruit").SessionContinues(binding,context and context.resources)
        end
        if label=="SALT_STONE_FRUIT" then return action.wickerEffect==true end
        if label=="PICK_SURFACE_LIGHTBULBS" then return false end
        if label=="CHILL_SURFACE_LIGHTBULBS" then return action.wickerBulbBatchDone==true end
        return resourceActions[native] or action.wickerWorkFinished or label=="HANG_DRYABLE" or label=="COLLECT_DRIED" or label=="COLLECT_HONEY" or
            (action.wickerEffect==true and (label=="HOUSE_CAPTURED_BIRD" or label=="PROCESS_CAPTURED_BIRD" or label=="PROCESS_LANDED_FISH")) or
            (action.wickerStep and action.wickerStep:match("^STORE_")~=nil)
    end
    if id=="forage_supplies" then return native=="PICK" or native=="PICKUP" or native=="BUILD" and action.recipe=="torch" end
    return id=="collect_dishes" and native=="HARVEST"
end

function Brain:UpdateStep(context,now)
    local flight,m=self.flight,self.machine
    if not flight then return end
    local a=flight.action
    local valid=m.pending.ok~=nil or a:IsValid()
    local replaced=flight.checkEquipment and (not valid or m.pending.ok==false and not a:IsValid())
    flight.checkEquipment=nil
    -- GetBufferedAction also returns locomotor.bufferedaction during pathfinding.
    -- The entity's own buffer receives the action when the stategraph takes over.
    local result,why=m:Poll(valid,distance(self.actor,a),self.actor.bufferedaction==a)
    if not result then return end
    if result=="confirm" and Combat.Awaiting(self.actor,a,self.observation.threat) then return end
    if result=="confirm" and a.wickerDismountUntil and self.actor.components.rider:IsRiding() then
        if GetTime()<a.wickerDismountUntil then return end
        a.wickerEffect=false
        a.wickerMissingEffect="rider still mounted"
    end
    local ok=result=="confirm" and flight.observe() and a.wickerEffect~=false
    WorkTravel.Finish(TheWorld.components.wicker_experience,self.actor,ok)
    if not ok and result=="confirm" then why=a.wickerMissingEffect or "expected change missing" end
    local changed=not ok and changedWorld(self.actor,flight.originalTarget,a)
    if changed and not a.wickerMissingEffect then why=changed end
    if why=="timeout" and flight.timeout then flight.timeout() end
    local id=m.current.id
    local start=m.current.start
    if not ok and not a.wickerRetreat and m.current.tier<5 and
        (start.homeX~=now.homeX or start.homeZ~=now.homeZ) then
        m:Finish("retired","home anchor changed",now)
        self:StopMovement()
        return
    end
    if not ok and replaced then
        m:Finish("interrupted","equipment changed during preparation",now)
        m.blocked[id]=nil
        self:StopMovement()
        return
    end
    local nextPlan=context[id] and context[id].target
    local alternative=nextPlan and nextPlan.entity and flight.originalTarget and nextPlan.entity~=flight.originalTarget
        and (id=="store" or changed)
    local route
    if not ok and flight.detour and flight.detour.coast then
        self.landRoute.route=nil
        if flight.timeout then flight.timeout() end
    end
    Retreat.Result(self.house,a,ok,why)
    if not ok and not (flight.detour and flight.detour.coast) and not alternative and not changed and not a.wickerRetreat and not a.wickerDuelTarget
        and m.current.tier<5 and (m.pending.reportedPhase or m.phase)=="travel" then
        route=self.approaches:Blocked(id,flight,why,distance(self.actor,a))
    end
    if ok then
        if a.wickerRepair then m.current.inProgress.trace.repair=a.wickerRepair end
        m:Confirm(true,why,now)
        self.approaches:Arrived(id,a,flight.detour)
        if flight.release then flight.release() end
        self.flight=nil
        if not flight.detour and flight.resourceKind~="pasture" and achieved(id,a,m.current.binding,context) then m:Finish("completed","goal observed",now) end
    else
        self:StopMovement()
        local delay=why==Nav.NoRoute and 16 or 4
        if why==Nav.NoRoute and flight.originalTarget then self.house.retry[flight.originalTarget]=GetTime()+delay end
        if route and route.retry then
            if flight.originalTarget then self.house.retry[flight.originalTarget]=nil end
            delay=1
        elseif route then
            delay=45
            if flight.originalTarget then self.house.retry[flight.originalTarget]=GetTime()+delay end
        end
        local order=id=="player_order" and TheWorld.components.wicker_survivor.playerOrder
        if order and m.current.binding and m.current.binding.site=="quill/"..order.id then
            -- The failed action can belong to just one site in a large area.
            -- Leave target backoff in place and let the same order rescan.
            order.message="重新检查当前指令 / Rechecking the order · "..(why or "action interrupted")
            local option=context[id] or {id=id,target=order}
            m:RetryStep(order.message,1,"player_order",signature(option,self.observation,nil,self.house),now)
            return
        end
        m:Confirm(false,why,now)
        -- A hit can cancel locomotion while the pursuer is still attacking.
        -- Retreat.Result owns per-route failures. Try another direction now.
        if alternative then
            m.blocked[id]=nil
        elseif a.wickerCombat then
            Combat.Failed(self.house,a)
            m.blocked[id]=nil
        elseif a.wickerDuelTarget then
            m.blocked[id]=nil
        elseif a.wickerRetreat and (id=="survive_pursuit" or id=="survive_pond_animals" or id=="survive_fire" or id=="giant_raid") then
            m.blocked[id]=nil
        elseif context[id] then
            m:Defer(id,signature(context[id],self.observation,nil,self.house),delay,why,not route and 20 or nil)
        end
    end
end

local function runTask(self,option,s)
    local h,id,actor=self.house,option.id,self.actor
    if id=="flingomatic" then return require("wicker_flingomatic").Work(h,s.home,option.target,Survival.UseFuel) end
    if id=="force_move" then return require("wicker_player_orders").Move(h) end
    if id=="standby" then return require("wicker_player_orders").Standby(h) end
    if id=="player_order" then return require("wicker_player_orders").Work(h,s,option.target) end
    if id=="survive_pond_animals" then
        if Survival.RaidLight(h,s.raid) then return true end
        local animal=s.threat
        local intent=animal and Water.Intent(h,animal)
        if animal and (intent or animal.components.combat and animal.components.combat.target==actor) then
            local acted,reason,delay,signal=Combat.Encounter(h,animal,intent)
            if acted or signal then return acted,reason,delay,signal end
        end
        return Retreat.PondEscape(h,s.home)
    end
    if id=="survive_pursuit" and Meals.EatDuringPursuit(h,s.threat) then return true end
    if id=="giant_raid" or id=="survive_pursuit" and s.raid then
        if Survival.RaidLight(h,s.raid) then return true end
        if not s.danger and actor.components.hunger:GetPercent()<.32 and
            (not s.raid.boss or not s.raid.boss:IsValid() or not actor:IsNear(s.raid.boss,20))
            and Meals.EatCarriedInDanger(h) then return true end
        local warmth=s.danger~="pursuit" and Survival.FieldWarmth(h,s.home,s.raid)
        if warmth then return warmth end
        local acted,why,delay,signal=Retreat.Work(h,s.raid)
        if not acted and id=="survive_pursuit" and s.threat~=s.raid.boss then
            return Survival.Emergency(h,"pursuit",s.threat,s.home)
        end
        return acted,why,delay,signal
    end
    if option.tier==5 then
        local warmth=s.danger=="cold" and Survival.FieldWarmth(h,s.home,s.raid)
        if warmth then return warmth end
        local acted,reason,delay,signal=Survival.Emergency(h,s.danger,s.threat,s.home)
        if acted or signal and signal~="dark_light" then return acted,reason,delay,signal end
        local bookAction,bookReason,bookDelay,bookSignal=Books.Emergency(h,s)
        if bookAction or bookSignal then return bookAction,bookReason,bookDelay,bookSignal end
        return false,reason,delay,signal
    end
    if id=="emergency_ration" then return Meals.EatCarriedInDanger(h) end
    if id=="forage_supplies" then return Survival.Forage(h,s,option.target) end
    if id=="prepare_survival" then return Survival.Prepare(h,s.home,s.requiredLight,s.requiredClimate) end
    if id=="repair_gear" then return Repair.Work(h,s.home,option.target) end
    if id=="prepare_walking_cane" then return Cane.Work(h,s) end
    if id=="season_gear" then return SeasonGear.Work(h,s) end
    if id=="treat_injury" then return require("wicker_medicine").Work(h,s,option.target) end
    if id=="recover_sanity" then return Survival.RecoverSanity(h,s,option.target) end
    if id=="pack_rations" then return Rations.Work(h,option.target) end
    if id=="hound_shelter" or id=="retreat_recover" then return Retreat.Work(h,s.retreat) end
    if id=="self_meal" then
        if not s.home then return Meals.EatWithoutHome(h) end
        if (s.holdShelter or s.homeDistance>8 and not Meals.UseHomeMenu(h.actor,s.homeDistance))
            and Rations.EatCarried(h) then return true end
        return Meals.Work(h)
    end
    if id=="return_home" then
        return h:homeward(s.home)
    end
    if id=="feed_beefalo" then return Feed.Work(h,option.target.entity) end
    if id=="care_beefalo" then return require("wicker_beefalo_care").Work(h,s,option.target) end
    if id=="close_pen" then return Feed.CloseGate(h) end
    if id=="bird_trade" or id=="gold_trade" or id=="scout_pig_king" then return Trade.Work(h,s,option.target) end
    if id=="dragonpie" then return Dragonpie.Work(h,s,option.target) end
    if id=="equip_backpack" then return require("wicker_backpack").Work(h,option.target) end
    if id=="farm" or id=="fertilize_field" then return Farm.Work(h,s.home,s.field) end
    if id=="timber_cleanup" then return require("wicker_timber").Work(h,option.target) end
    if id=="harvest_book" then return BookHarvest.Work(h,s,option.target) end
    if id=="read_book" then return Books.Work(h,s,option.target) end
    if id=="resources" or id=="fertilize_transplant" then return Resources.Work(h,s,option.target) end
    if id=="bulb_expedition" then return BulbExpedition.Work(h,s,option.target) end
    if id=="recover_pot" then return require("wicker_partial_pot").Work(h,option.target) end
    if id=="collect_dishes" then return require("wicker_cooking").CollectLeftovers(h) end
    if id=="store" then return h:deposit(option.target and option.target.tidy and "tidy" or nil) end
    if id=="food_storage" then return require("wicker_food_storage").Work(h,option.target) end
    local v=option.target.entity
    if id=="tidy_ground" then
        local Storage=require("wicker_storage")
        -- Remember the kind, so the pickup is carried home like a harvest.
        h.tidiedLitter=h.tidiedLitter or {}
        h.tidiedLitter[v.prefab]=true
        return h:pickup(v,function()
            local item=v:IsValid() and v.components.inventoryitem
            return item and not item.owner and item.canbepickedup and Storage.Destination(h,v,1)~=nil
        end)
    end
    if id=="gather" then
        local name=option.target.stockProduct
        return h:pickup(v,function()
            return require("wicker_materials").LocalDrop(h.actor,s.home,v) and (not name or not s.home
                or s.need=="hunger" and option.target.food or (h:counts()[name] or 0)<BookHarvest.Goal(h,name))
        end)
    end
    if id=="tend" then return h:action(v,ACTIONS.INTERACT_WITH,nil,function() return v:HasTag("tendable_farmplant") end,function() return Farm.Tended(h,v) end) end
    if id=="harvest" then
        local product=option.target.product
        local function stillWanted()
            return v:HasTag("pickable") and (not product or h:canReceive(product))
                and (not product or not s.home or option.target.orchard or option.target.garden
                or s.need=="hunger" and option.target.food
                or (h:counts()[product] or 0)<BookHarvest.Goal(h,product))
        end
        -- Bring fertilizer for plants this round leaves barren, once per
        -- round, so feeding them needs no second trip home.
        if s.home and (option.target.garden or option.target.orchard)
            and (not h.fertilizerFetchFailed or GetTime()-h.fertilizerFetchFailed>120) then
            local name,total=Resources.FertilizerToCarry(h)
            if name then
                if h:fetch(name,total,stillWanted) then return true end
                h.fertilizerFetchFailed=GetTime()
            end
        end
        return h:action(v,ACTIONS.PICK,nil,stillWanted)
    end
end

local function continuedAction(self,danger,home)
    local flight,m=self.flight,self.machine
    if self.orderChanged or not flight or flight.containerReady or danger or m.current.tier>=5 or m.pending.ok~=nil then return false end
    if (home==nil)~= (m.current.start.homeX==nil) then return false end
    if m.current.tier<4 and Meals.NeedsFood(self.actor,self.house) then return false end
    local hounds=TheWorld.components.hounded
    if hounds and (hounds:GetWarning() or hounds:GetAttacking()) then return false end
    if self.previousPhase~=TheWorld.state.phase then return false end
    if m.current.tier<3 and Survival.PreparationReason(self.house,home) then return false end
    if m.phase=="travel" and self.house.nextCropDeadline and GetTime()>=self.house.nextCropDeadline then return false end
    if home and m.phase=="travel" and m.current.tier==1 and self.house.nextFarmScan and GetTime()>=self.house.nextFarmScan
        and (m.current.id=="resources" or m.current.id=="gather" or m.current.id=="harvest") then return false end
    if m.current.tier<3 and self.house.nextRepairCheck and GetTime()>=self.house.nextRepairCheck then return false end
    local action=flight.action
    -- The native action checks its own target/item preconditions on this path.
    -- Resume the full home scan as soon as the action settles or needs replanning.
    return m:Poll(action:IsValid(),distance(self.actor,action),self.actor.bufferedaction==action)==nil
end

-- One control cycle. The cheap monitor (vitals, danger, the action in flight)
-- runs every call; the governor decides whether the full observe-rank-act
-- pass runs as well.
function Brain:Tick()
    self.passRan=false
    self:Step()
    if self.passRan and self.governor then
        self.governor:Done(self,not self.flight and not self.machine.current)
    end
end

function Brain:Step()
    local actor,m=self.actor,self.machine
    WorkTravel.Sample(TheWorld.components.wicker_experience,actor)
    PigPresence.Update(actor)
    EquippedLight.Attach(actor)
    EquippedLight.Sync(actor)
    local home=self:Home()
    local danger,threat=Survival.Danger(actor)
    if not danger and self.house.rewarming and actor.components.temperature:GetCurrent()<8 then danger="cold" end
    local owner=TheWorld.components.wicker_survivor
    local travel=TheWorld.components.wicker_shard_travel
    local caveOrder=not home and travel and travel.trip and travel.trip.orderId
    local directedAlive=danger~="ghost" and not actor.components.health:IsDead()
        and (owner.moveOrder or owner.playerOrder or caveOrder)
    local raid=danger~="ghost" and Raid.Observe(actor,home) or nil
    if not danger and not raid then
        local hound=Combat.Lingering(self.house)
        if hound then danger,threat="pursuit",hound end
    end
    if raid and danger=="pond_animals" then danger,threat=nil,nil end
    local homeSeconds
    if home then
        local x,_,z=actor.Transform:GetWorldPosition()
        local loco=actor.components.locomotor
        homeSeconds=math.sqrt((x-home.x)^2+(z-home.z)^2)/math.max(1,loco and loco.GetRunSpeed and loco:GetRunSpeed() or 6)
    end
    local _,drives=Kernel.Sense(self,{danger=danger,threat=threat,homeSeconds=homeSeconds})
    -- A living resident keeps following an accepted Guide order during an
    -- attack or darkness, unless the safety envelope says obeying is likely
    -- to kill her first (fire, darkness, temperature damage at low health).
    local bodyTemp=actor.components.temperature
    local held=self.safetyOverride
    local lingering=bodyTemp and (held=="cold" and bodyTemp:GetCurrent()<5
        or held=="hot" and bodyTemp:GetCurrent()>(bodyTemp.overheattemp or 70)-5)
    local override
    override,held=Homeostasis.Hold(held,drives,danger,lingering)
    -- A move order outranks every survival and danger response: the player
    -- is steering her (often out of trouble), so nothing pauses the walk.
    if owner.moveOrder and directedAlive then override=nil end
    if directedAlive and override then
        directedAlive=nil
        if not self.safetyOverride then
            print("[Wickerbot] SAFETY override="..tostring(drives.overrideReason).." pausing the Guide order")
        end
        self.safetyOverride=held
    elseif self.safetyOverride and not override then
        print("[Wickerbot] SAFETY cleared, resuming the Guide order")
        self.safetyOverride=nil
    end
    -- Near a fire her body temperature hovers around the threshold. While
    -- safety holds a temperature danger, keep the survival task on it until
    -- she is 5 degrees clear, or the order and the warm-up trade places.
    if not danger and lingering and self.safetyOverride==held then danger=held end
    if directedAlive then danger,threat,raid=nil,nil,nil end
    if danger or raid then WorkTravel.Reset(actor) end
    if (danger=="pond_animals" or danger=="brightshade") and self.flight and m.current and m.current.tier<5 and m.pending and m.pending.ok==nil then
        -- Preserve the checkpoint before the old waypoint's safety check can
        -- misclassify the appearance of an animal as a failed native action.
        m:Finish("interrupted",danger,snapshot(actor,home))
        self:StopMovement()
    end
    local previous=self.pursuer
    if not directedAlive and not danger and previous and previous:IsValid() and previous.components.combat
        and previous.components.combat.target==actor and not (previous.components.health and previous.components.health:IsDead())
        and actor:GetDistanceSqToInst(previous)<20*20 then
        danger,threat="pursuit",previous
    end
    if danger and self.house.careRide then self.house.careRide.interrupted=true end
    if danger=="pursuit" and previous~=threat and self.flight and m.pending.ok==nil
        and m.current.id=="survive_pursuit" then
        local destination=self.flight.action:GetActionPoint()
        if destination and threat:GetPosition():DistSq(destination)<actor:GetDistanceSqToInst(threat) then
            m:Finish("interrupted","new attacker on retreat route",snapshot(actor,home))
            self:StopMovement()
        end
    end
    self.pursuer=danger=="pursuit" and threat or nil
    self.combatThreat=self.pursuer or danger=="pond_animals" and threat or nil
    Resources.Remember(self.house,home,danger)
    BulbExpedition.Remember(self.house,home,danger or raid and raid.reason)
    Trade.Remember(self.house)
    if not raid and not (directedAlive and self.flight and (m.current.priority or 0)<7) and continuedAction(self,danger,home) then return end
    if self.orderChanged and self.flight and m.current and m.current.id=="player_order" and m.phase=="travel"
        and m.pending.ok==nil and TheWorld.components.wicker_survivor.playerOrder and TheWorld.components.wicker_survivor.playerOrder.cancel then
        m:Finish("interrupted","issuer recalled order",snapshot(actor,home))
        self:StopMovement()
    end
    if self.orderChanged and self.flight and m.current and m.pending.ok==nil and danger~="ghost" and
        (TheWorld.components.wicker_survivor.moveOrder or m.current.id=="force_move") then
        m:Finish("interrupted","move order changed",snapshot(actor,home))
        self:StopMovement()
    end
    self.orderChanged=nil
    self.previousPhase=TheWorld.state.phase
    if self.governor and not self.governor:ShouldDeliberate(self,danger or raid,drives) then return end
    self.passRan=true
    local s
    if danger or raid then
        s={home=home, danger=danger, threat=threat, raid=raid, retreat=raid, speed=1,homeDistance=0}
        s.crisisHunger=(danger=="dark" or danger=="cold" or danger=="hot" or raid~=nil) and actor.components.hunger:GetPercent()<.15
    else
        local farm=m.current and m.current.id=="farm" and m.current or m.paused.farm
        local field=farm and farm.binding
        self.house.playerOrder=TheWorld.components.wicker_survivor.playerOrder
        self.house.farmSubject=field and (field.round or field.site)
        self.house.farmFocus=field and field.site
        self.house.farmStatus=nil
        local chore=m:Chore()
        self.house.chore=chore
        -- The costly home observers take turns (wicker_observe_spread); the
        -- one feeding the chore under way always runs fresh.
        local cur=m.current and m.current.id
        local function engaged(a,b) return cur==a or cur==b or m.paused[a]~=nil or b~=nil and m.paused[b]~=nil end
        self.house.observeFresh={farm=engaged("farm","fertilize_field") or self.house.farmSubject~=nil,
            food_storage=engaged("food_storage"),storage=engaged("store")}
        Spread.Begin(self.house,require("robot/perception").Version(),home)
        s=self.house:observe(home)
        s.foodUrgent=actor.components.hunger:GetPercent()<.40
        if not s.need then self.house.foodSearchSince,self.house.foodSearchRange=nil,nil end
        s.chore=chore
        s.moveOrder=TheWorld.components.wicker_survivor.moveOrder
        s.playerOrder=self.house.playerOrder
        s.standby=TheWorld.components.wicker_survivor.standby
        if s.playerOrder or s.moveOrder or s.standby then
            s.commandSurvival=drives.commandSurvival or actor.components.hunger:GetPercent()<.12
                or actor.components.health:GetPercentWithPenalty()<.4
        end
        s.untilDark,s.nightSeconds=Survival.NightWindow(actor)
        local dusk,night=Survival.NightWindow()
        local hearth=self.house.nightHearth
        local homeward=hearth and hearth:IsValid() and actor:GetPosition():Dist(hearth:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed()) or 12
        s.hearthDeadline=night>0 and dusk<=homeward+40 and Survival.NeedsNightSupplies(self.house,home)
        if not s.hearthDeadline then
            local flinger=require("wicker_flingomatic").Plan(self.house,home,Survival.UseFuel)
            if not s.foodUrgent or flinger and (flinger.kind=="on" or flinger.kind=="fuel" and actor.components.hunger:GetPercent()>=.26 and flinger.target.components.fueled:GetPercent()<.12) then
                s.flingomatic=flinger
            end
        end
        if home then
            s.rationPlan=function(seconds,trip) return Rations.Plan(self.house,seconds,trip) end
            s.tripClimate=function(seconds,target) return Survival.TripClimate(self.house,home,seconds,target) end
        end
        s.retreat=not directedAlive and Retreat.Observe(self.house,s) or nil
        if not s.retreat then
            if s.need=="health" then s.treatment=require("wicker_medicine").Plan(self.house,s) end
            s.exchange=Trade.Observe(self.house,s)
            if home then
                local ongoing=m.current and m.current.id=="resources" and m.current or m.paused.resources
                if ongoing and (ongoing.chore or ongoing.confirmed>0 and not ongoing.wait) then s.resourceSubject=m.subjects.resources end
                -- The resource survey is the costliest observer. Between chores
                -- that do not use it, it takes its turn with the other costly
                -- observers and the last survey stands in meanwhile.
                local busy=s.playerOrder or ongoing or m.current and (m.current.id=="fertilize_transplant" or m.current.id=="resources")
                local FIELDS={"transplantFeed","orderedBulbs","manureGap","pigStoneBait","orderedVillage"}
                s.resources=Spread.Run(self.house,"resources",busy,function() return Resources.Observe(self.house,s) end,
                    function() local t={} for _,k in ipairs(FIELDS) do t[k]=s[k] end return t end,
                    function(t) for _,k in ipairs(FIELDS) do s[k]=t[k] end end)
                s.timber=require("wicker_timber").Observe(self.house)
                s.bookHarvest=BookHarvest.Observe(self.house,s)
                s.pendingBookHarvest=TheWorld.components.wicker_survivor.bookHarvest~=nil
                s.book=Books.Observe(self.house,s)
                s.dragonpie=Dragonpie.Observe(self.house,s)
            else
                self.house.bookSanityTarget=nil
            end
            s.need=Meals.NeedsFood(actor,self.house)
            s.sanityRecovery,s.sanityPassive=Survival.ObserveSanity(self.house,s)
            s.bulbExpedition=BulbExpedition.Observe(self.house,s)
            local travel=TheWorld.components.wicker_shard_travel
            s.orderedCaveTrip=not home and travel and travel.trip and travel.trip.orderId
            local meal=m.paused.self_meal
            local shortage=s.need=="hunger" and meal and meal.wait and meal.wait.signal=="meal_shortage"
            local blocked=m.blocked.self_meal
            local stranded=home and s.homeDistance>60 and s.need=="hunger" and actor.components.hunger:GetPercent()<.26
            if not home or stranded or shortage and blocked and blocked.signature==signature(nil,s,"meal_shortage",self.house)
                or home and s.need=="hunger" and s.foodUrgent and meal and meal.wait and meal.wait.signal=="meal_shortage" then
                s.forageChecked=true
                if home and not s.exchange and ((s.counts.monstermeat or 0)>0 or (s.counts.cookedmonstermeat or 0)>0) then
                    s.exchange=Trade.FoodExchange(self.house,s)
                end
                s.forage=Survival.ObserveForage(self.house,s)
            elseif home and s.need=="hunger" and actor.components.hunger:GetPercent()<.5 and not s.danger and not s.hounds then
                s.forage=require("wicker_foraging").NearMeal(self.house,s)
            elseif home and s.need~="hunger" and self.house.fishedPond then
                s.forage=require("wicker_foraging").FishReserve(self.house,s)
            end
        end
        s.prepare,s.localExposure=Survival.PreparationReason(self.house,home)
        local temp=actor.components.temperature
        if s.localExposure and temp.overheattemp and temp.rate then
            s.thermalDeadline=TheWorld.state.issummer and (temp:GetCurrent()>=temp.overheattemp-10 and temp.rate>0
                or self.house.summerCooling and temp:GetCurrent()>temp.overheattemp-25)
                or self.house.rewarming and temp:GetCurrent()<16
        end
        s.holdNightLight=Survival.HoldNightLight(actor)
        s.holdShelter=Survival.HoldShelter(actor) or s.holdNightLight
        if not s.retreat then
            s.gearRepair=Repair.Plan(self.house,home)
            s.walkingCane=Cane.Observe(self.house,s)
            local dressing=m.current and m.current.id=="season_gear"
            s.seasonGear=SeasonGear.Storm(self.house,s) or Spread.Run(self.house,"season_gear",dressing,
                function() return SeasonGear.Seasonal(self.house,s) end)
        end
    end
    Spread.End(self.house)
    self.house.pendingTrade=s.exchange
    self.observation=s
    local now=snapshot(actor,home)
    s.lightSeconds=now.light
    if danger then s.emergencyBag=now.bag end
    now.threat=danger
    now.raid=raid and raid.reason
    now.hounds=s.hounds
    now.stock=s.counts
    now.twigs,now.feed=now.bag.twigs or 0,now.bag.beefalofeed or 0
    now.eggs,now.gold=now.bag.bird_egg or 0,now.bag.goldnugget or 0
    now.cowHunger=s.cow and s.cow.hunger
    now.feedPot=s.feedPotState
    local model=TheWorld.components.wicker_experience
    local ranked=Decision.Rank(s,m.current and m.current.id,function(id,target,reason,default)
        local key=History.Key({id=id,target=target,reason=reason},now)
        if id=="gold_trade" and target and target.lane then
            -- Route planning already estimates the remaining leg from the
            -- actor's position. A completed task includes the whole return.
            return default,model:Predict(target.lane.key,"blocked",0),key,model:Predict(key,"lightUse",0)
        end
        local seconds=Meals.Estimate(self.house,id,model:Predict(key,"seconds",default),s)
        local incumbent=m.current and m.current.id==id and m.current or m.paused[id]
        return History.Remaining(model,incumbent,key,seconds),model:Predict(key,"failure",0),key,model:Predict(key,"lightUse",0)
    end,function(option) return WorkTravel.Cost(model,actor,home,option,s.speed)+Learning.TravelPenalty(option) end)
    local byID={}
    self.house.tripFood=s.tripFood
    for _,entry in ipairs(ranked) do
        byID[entry.id]=entry
        if entry.id=="player_order" then
            entry.subject="quill/"..entry.target.id
            entry.binding={site=entry.subject}
        elseif Machine.Individual[entry.id] and entry.target then
            local v=entry.target.entity
            entry.subject=v.GUID
            entry.binding={guid=v.GUID,prefab=v.prefab}
        elseif entry.id=="harvest_book" then
            entry.subject="book_harvest/"..entry.target.id
            entry.binding={site=entry.subject}
        elseif entry.id=="farm" and entry.target.plot then
            entry.subject=entry.target.round or entry.target.plot
            entry.binding={site=entry.target.plot,round=entry.subject}
        elseif entry.id=="farm" and entry.target.entity then
            local v=entry.target.entity
            entry.subject="giant/"..v.GUID
            entry.binding={guid=v.GUID,prefab=v.prefab,group="giant"}
        elseif entry.id=="resources" then
            local plan=entry.target
            entry.subject=Resources.Subject(plan)
            if plan.kind=="pasture" or plan.stockSite then entry.binding={site=entry.subject}
            else
                -- Resources groups several werepig actions under one animal.
                local group=entry.subject:match("^(.+)/%d+$")
                entry.binding={guid=plan.entity.GUID,prefab=plan.entity.prefab,group=group}
            end
        end
    end
    self:UpdateStep(byID,now)
    local function observedGoal(id,task,replaced)
        if task.confirmed==0 or danger then return end
        if id=="farm" then
            local field=task.binding
            if not s.retreat and not s.hounds and home and task.start.homeX==home.x and task.start.homeZ==home.z
                and field and field.site and (field.round or field.site)==self.house.farmSubject
                and self.house.farmStatus=="clear" then return "no further work needed in this field now" end
            return
        end
        if replaced then return end
        if id=="treat_injury" and actor.components.health:GetPercentWithPenalty()>.55 then return "health recovered above treatment threshold" end
        if id=="timber_cleanup" and not s.timber and not next(TheWorld.components.wicker_survivor.timberSites or {}) then return "grove cleared" end
        if id=="harvest_book" and not TheWorld.components.wicker_survivor.bookHarvest then return "book harvest rechecked against stock and ripe targets" end
        if id=="recover_sanity" and Survival.SanityRecovered(actor,self.house) then return "sanity restored" end
        if id=="prepare_survival" and not byID[id] and not s.retreat then return "supplies and exposure rechecked" end
        if id=="pack_rations" and not byID[id] and byID[task.tripGoal or ""] then return "food for the trip and return is ready" end
        if id=="retreat_recover" and not s.retreat and Retreat.BackAtCamp(self.house,home) then return "reached home after retreat" end
        if id=="giant_raid" and not s.raid then return "local warning ended and the raid area stayed clear" end
        if id:match("^survive_") and id~="survive_ghost" then return "danger cleared" end
    end
    local directed=s.playerOrder or s.moveOrder or s.orderedCaveTrip or s.standby
    if not danger then
        m:Reconcile(byID,now,function(id,record)
            if id=="player_order" then return TheWorld.components.wicker_survivor.playerOrder~=nil end
            if id=="standby" then return TheWorld.components.wicker_survivor.standby~=nil end
            if s.retreat and id~="hound_shelter" and id~="retreat_recover" and id~="giant_raid" and not id:match("^survive_") then return true end
            if record==s.chore and s.choreObserved then return true end
            if id=="farm" and self.house.farmStatus=="blocked" then return true end
            if id=="dragonpie" then return s.piePending end
            if id=="feed_beefalo" then return s.cow~=nil end
            if id=="close_pen" then return self.house.openGate~=nil end
            if id=="self_meal" then return s.need~=nil end
            if id=="harvest_book" then return TheWorld.components.wicker_survivor.bookHarvest~=nil end
            if id=="read_book" then return TheWorld.components.wicker_survivor.reading~=nil end
            if id=="gold_trade" or id=="bird_trade" then
                local trip=TheWorld.components.wicker_survivor.exchange
                return trip and (trip.id==id or trip.forGold and id=="gold_trade")
            end
        end,observedGoal,function(record)
            return record.chore and (directed or s.retreat or s.need)
        end)
    end
    local function readiness(option)
        local b=m.blocked[option.id]
        return b and signature(option,s,b.signal,self.house)
    end
    m:ReleaseStale()
    local chore=m:Chore()
    -- Older saves recorded the active native action but had no commitment flag.
    local legacy=m.legacyCurrent
    if legacy and (chore or m.paused[legacy.id]~=legacy) then m.legacyCurrent=nil
    elseif legacy and byID[legacy.id] and not directed and not s.retreat then
        local option=byID[legacy.id]
        if Decision.Precedence(s,option)==0 and m.subjects[legacy.id]==option.subject then
            legacy.chore=true
            chore=legacy
        end
        m.legacyCurrent=nil
    end
    -- A committed chore holds the worker while it can take its next step,
    -- or while it watches for a specific game event (a pig eating, a pot
    -- finishing). Deferred after a failure, stalled, or not offered this
    -- tick, it never keeps other work waiting.
    local function holding()
        local held=m:Chore()
        local o=held and byID[held.id]
        if not o or not Decision.MayStart(s,o) then return nil end
        if m:Available(o.id,readiness(o)) then return held end
        local b=m.blocked[o.id]
        local st=m.stalls[o.id]
        if b and b.signal and not (st and st.hold) then return held end
    end
    -- One-trip momentum applies only while no chore holds the worker.
    Decision.Sequence(s,ranked,chore,not holding() and m.momentum or nil,m.clock(),not directed and (m.current or chore) or nil)
    local function eligible(o)
        if not Decision.MayStart(s,o) then return false end
        if directed then return true end
        local held=holding()
        if o.priority<0 and held then return false end
        if o.priority>0 or o.continues or not held then return true end
        -- Keep only prerequisites of the committed autonomous chore.
        return o.id=="store" and o.tier>=3 and o.target and o.target.makesRoom
            or o.id=="prepare_survival" and (s.requiredLight or s.requiredClimate)
            or o.id=="pack_rations" and o.target.trip.id==held.id
    end
    -- A Guide assignment still owns the worker between two native actions or
    -- while its input is blocked. Preserve the displaced task's checkpoint.
    if directed and m.current then
        local incumbent=byID[m.current.id]
        if not incumbent or not eligible(incumbent) then
            m:Finish("interrupted","following the Guide assignment",now)
            if self.flight then self:StopMovement() end
        end
    end
    local best
    for _,o in ipairs(ranked) do
        if eligible(o) and m:Available(o.id,readiness(o)) then best=o; break end
    end
    if m.current and m.current.tier==5 and not danger then
        m:Finish(m.current.confirmed>0 and "completed" or "retired","danger cleared",now)
        if self.flight then self:StopMovement() end
    end
    if m.current and not self.flight then
        local reason=observedGoal(m.current.id,m.current)
        if reason then m:Finish("completed",reason,now) end
    end
    if m.current and danger and m.current.id~="survive_"..danger
        and not (m.current.id=="emergency_ration" and s.crisisHunger) then
        local action=self.flight and self.flight.action
        if danger=="pursuit" and action and action.target then
            local guardedFood=m.current.id=="forage_supplies" and (action.action==ACTIONS.PICK or action.action==ACTIONS.HARVEST)
            local guardedPantry=(m.current.id=="self_meal" or m.current.id=="prepare_survival"
                or m.current.id=="survive_hot" or m.current.id=="survive_cold")
                and action.action==ACTIONS.RUMMAGE and action.wickerStep and action.wickerStep:match("^WITHDRAW_")
            local guardedMaterial=(m.current.id=="prepare_survival" or m.current.id=="survive_dark")
                and (action.action==ACTIONS.PICK or action.action==ACTIONS.PICKUP)
            if guardedPantry or guardedMaterial then
                local now=GetTime()
                local guarded=self.house.guardedApproaches or setmetatable({},{__mode="k"})
                self.house.guardedApproaches=guarded
                if guarded[action.target] and now-guarded[action.target]<60 then
                    self.house:failed(action.target,45)
                elseif m.current.id=="prepare_survival" and
                    (action.wickerStep=="WITHDRAW_cutgrass" or action.wickerStep=="WITHDRAW_twigs") then
                    self.house:failed(action.target)
                end
                guarded[action.target]=now
            elseif guardedFood then
                self.house:failed(action.target)
            end
        end
        m:Finish("interrupted",danger,now)
        self:StopMovement()
    elseif self.flight and m.current and Decision.Preempt(m.current,best,m.phase) and m:MayInterrupt(best.id,readiness(best)) then
        print(string.format("[Wickerbot] DECIDE preempt %s from=%s priority=%s reason=%s",best.id,m.current.id,tostring(best.priority),tostring(best.reason)))
        m:Finish("interrupted",best.id=="hound_shelter" and "hound warning" or best.reason,now)
        self:StopMovement()
    end
    if self.flight then
        local flight=self.flight
        if flight.containerReady and m.pending.ok==nil then
            flight.containerReady=nil
            local action=flight.action
            local moved=action:IsValid() and action.wickerContainerTransfer()
            m:Result(flight.token,moved,moved and "container contents changed" or "container transfer no longer possible")
        end
        return
    end
    if actor:GetBufferedAction() or actor.sg:HasStateTag("busy") then return end
    if danger~="ghost" and (actor.components.health:IsDead() or not actor.components.playercontroller:IsEnabled()
        or actor.components.playercontroller:IsBusy()) then return end

    self.nextCrop=nil
    if m.current then
        local incumbent=byID[m.current.id]
        if not incumbent then
            if m.current.chore and (directed or s.retreat or s.need) then
                m:Finish("interrupted","responding to a command or survival need",now)
            elseif m.current.id=="dragonpie" and s.piePending then
                m:Park("waiting for dragonpie or access to its pot",3,"dragonpie_pot",s.potAccess,now)
            elseif m.current.id=="harvest_book" and TheWorld.components.wicker_survivor.bookHarvest and not s.retreat then
                m:Park("book-grown supplies are pending access or pack space",3,"book_stock",s.stockVersion,now)
            elseif m.current.id=="farm" and self.house.farmStatus=="blocked" then
                m:Park("plot still needs care but supplies or target are unavailable",3,"farm_inputs",
                    signature(nil,s,"farm_inputs",self.house),now)
                -- Waiting on a blocked plot never holds the worker: other
                -- chores (ripe crops, storing the harvest) run meanwhile and
                -- the field resumes when its inputs return.
                if m.paused.farm then m.paused.farm.chore=nil end
            elseif m.current==s.chore and s.choreObserved then
                m:Park("waiting for safe travel or supplies",2,nil,nil,now)
            elseif s.retreat and m.current.tier<5 then m:Finish("interrupted",s.retreat.reason,now)
            else m:Finish("retired","goal no longer observed",now) end
        elseif m.current==chore and not incumbent.continues and not directed then
            m:Finish("retired","previous target replaced",now)
        elseif not m:Available(incumbent.id,readiness(incumbent)) then
            m:Finish("interrupted","waiting for task inputs",now)
        end
    end
    -- Debug log: what she weighed whenever she takes up a different task.
    local function decideLine(o,why)
        local parts={}
        for i=1,math.min(5,#ranked) do
            local r=ranked[i]
            parts[#parts+1]=string.format("%s(t%s p%s%s%s%s)",r.id,tostring(r.tier),tostring(r.priority or 0),
                r.continues and " cont" or "",r.deferred and " wait" or "",eligible(r) and "" or " no")
        end
        print(string.format("[Wickerbot] DECIDE %s %s from=%s reason=%s | %s",why,o.id,
            tostring(m.current and m.current.id or self.lastDecided or "-"),tostring(o.reason),table.concat(parts," ")))
    end
    for _,o in ipairs(ranked) do
        local key=readiness(o)
        if eligible(o) and m:Available(o.id,key) then
            if (not m.current or m.current.id~=o.id) and self.lastDecided~=o.id then
                decideLine(o,"take")
                self.lastDecided=o.id
            end
            m:Consider(o,now)
            local swing=self.swing
            if swing and not swing.ready and GetTime()<swing.at and sameSwing(self,swing)
                and not (danger or s.retreat or s.raid or s.playerOrder and s.playerOrder.cancel) then
                return
            end
            if o.id=="pack_rations" then m.current.tripGoal=o.target.trip.id end
            self.selectedOption=o
            local acted,reason,delay,signal=runTask(self,o,s)
            self.selectedOption=nil
            if self.flight then return end
            if acted=="continue" then return end
            if acted=="completed" then
                m:Finish(acted,reason,now)
                return
            elseif acted=="failed" then
                local why=reason or "task failed"
                m:Finish("failed",why,now)
                m:Defer(o.id,signature(o,s,nil,self.house),delay or 4,why,40)
            elseif acted then
                -- An already opened container can complete its transfer in this tick.
                WorkTravel.Instant(model,actor,home,o)
                Perception.Bump()
                m:BeginStep("TRANSFER",nil,0)
                local settled=snapshot(actor,home)
                settled.stock=self.house:counts()
                settled.threat,settled.hounds=danger,s.hounds
                m:Confirm(true,"inventory or cooker changed",settled)
                if o.id=="store" or o.id=="dragonpie" and o.target.kind=="deliver" then m:Finish("completed","surplus transferred",settled) end
                return
            else
                m:Park(reason or "no executable action",delay or (signal and 2 or o.tier==5 and 1 or 5),
                    signal,signature(o,s,signal,self.house),now)
                -- A stone-fruit session holds the worker only while it can act.
                -- Its paused record resumes when the next step is executable.
                local parked=o.id=="resources" and m.paused.resources
                if parked and parked.chore and parked.binding and parked.binding.site
                    and parked.binding.site:match("^food/") then parked.chore=nil end
                -- Likewise a field waiting for its pond, rain or growth.
                if o.id=="farm" and m.paused.farm then m.paused.farm.chore=nil end
                if signal=="meal_shortage" and o.id=="self_meal" and home and not s.retreat and not s.forageChecked then
                    self:WakeForDecision()
                    return
                end
            end
        end
    end
    if danger then m.mode,m.phase=danger=="ghost" and "ghost" or "emergency","observe"
    else m:Wait(home~=nil) end
end

return Brain
