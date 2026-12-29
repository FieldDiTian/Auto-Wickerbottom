local Nav = require("wicker_land_navigation")
local Hazard = require("wicker_route_hazards")
local Dark = require("wicker_dark")
local Combat = require("wicker_combat")
local Retreat = require("wicker_retreat")
local Raid = require("wicker_raid")
local Pond = require("wicker_pond_threat")
local Water = require("wicker_farm_water")
local Cane = require("wicker_walking_cane")
local WorkTravel = require("wicker_work_travel")
local Perception = require("robot/perception")
local signature=require("robot/task_inputs")
local Tasks=require("robot/tasks")
local achieved=require("wicker_worker_dispatch").Achieved

-- The brain instance owns one flight. Only this adapter submits and settles it.
local Actuator={}
local Delivery=require("robot/resource_delivery")
local Outcome=require("robot/resource_outcome")
local Spend=require("robot/resource_spend")
local Reasons=require("robot/reasons")
local Watch=require("wicker_stuck")

local HAND_FIRE=require("wicker_flingomatic").HandWork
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
        return function()
            local n=require("wicker_inventory").PickupGain(inv,target,before)
            a.wickerPickupGain=math.min(n,a.wickerPickupGain or n)
            if n<=0 then a.wickerMissingEffect="no inventory gain" end
            return n>0
        end
    end
    if id=="EAT" then
        local name,before=item.prefab,count(inv,item.prefab)
        local c=actor.components
        -- Full health, hunger and sanity are common between Champion casts.
        -- Verify the intended effect, including when those meters cannot rise.
        if a.wickerStep=="DUEL_CAP" and name=="green_cap" then
            local previous=c.sanity.current
            return function()
                return count(inv,name)<before and c.sanity.current<previous
            end
        end
        if a.wickerStep=="DUEL_YAWN" and name=="shroomcake" then
            local protected=actor:HasDebuff("shroomsleepimmunity")
            return function()
                return not protected and count(inv,name)<before and actor:HasDebuff("shroomsleepimmunity")
            end
        end
        if a.wickerStep=="DUEL_AWAKE" and name=="shroomcake" then
            local groggy=c.grogginess and c.grogginess:IsGroggy()
            return function()
                return groggy and count(inv,name)<before and not c.grogginess:IsGroggy()
                    and actor:HasDebuff("shroomsleepimmunity")
            end
        end
        if a.wickerStep=="DUEL_TEMP" and (name=="mitegland" or name=="firenettles_dried") then
            local buff=name=="mitegland" and "mitegland_debuff" or "firenettle_toxin"
            local warm=actor:HasDebuff(buff)
            return function()
                return not warm and count(inv,name)<before and actor:HasDebuff(buff)
            end
        end
        if a.wickerStep=="DUEL_TEMP" and c.temperature and item.components.edible then
            local temp=c.temperature
            local old,delta=temp.bellytime,item.components.edible.temperaturedelta or 0
            return function()
                return count(inv,name)<before and temp.bellytime~=old and temp.bellytime~=nil
                    and (temp.bellytemperaturedelta or 0)*delta>0
            end
        end
        if a.wickerStep=="DUEL_LIGHT" or a.wickerStep=="DUEL_REGEN" then
            return function()
                if count(inv,name)>=before then return false end
                if a.wickerStep=="DUEL_REGEN" then return actor:HasDebuff("healthregenbuff") end
                local light=actor.wormlight
                local spell=light and light:IsValid() and light.components.spell
                return spell and spell.active and spell.target==actor and spell.lifetime<3
            end
        end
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
    if act.wickerStep and act.wickerStep:match("^COOK") and c.stewer and (c.stewer:IsCooking() or c.stewer:IsDone()) then return "pot occupied" end
    if c.workable and (act.action==ACTIONS.CHOP or act.action==ACTIONS.MINE or act.action==ACTIONS.DIG)
        and (not c.workable:CanBeWorked() or c.workable:GetWorkAction()~=act.action) then return "work site changed" end
    if act.action==ACTIONS.PICK and c.pickable and not c.pickable:CanBePicked() then return "plant no longer ripe" end
end

-- What stood behind a failure, for the records only. The reason string the
-- machine and the workers compare is never touched. Reads values that are
-- already known: no route is tested and no check is repeated.
local function lightAt(p)
    return p and TheSim and TheSim.GetLightAtPoint and TheSim:GetLightAtPoint(p.x,0,p.z) or nil
end
local function stateName(actor)
    local sg=actor.sg
    return sg and sg.currentstate and sg.currentstate.name or nil
end
-- Many fight steps end on one compound test (foe gone, foe swinging, window
-- over). Which part failed is not known here, so the facts are recorded.
local function workerFacts(actor,a,since,said)
    local c=a.wickerCombat
    local foe=a.wickerDuelTarget or c and c.target or a.action==ACTIONS.ATTACK and a.target or nil
    local item=a.invobject
    local out={step=a.wickerStep or a.action.id,said=said,age=since and GetTime()-since or nil}
    if type(foe)=="table" and foe.IsValid then
        local live=foe:IsValid()
        local health=live and foe.components and foe.components.health
        out.foe=foe.prefab
        out.foe_state=not live and "gone" or health and health.IsDead and health:IsDead() and "dead"
            or foe.sg and foe.sg.HasStateTag and foe.sg:HasStateTag("attack") and "attacking" or stateName(foe) or "alive"
        out.foe_distance=live and actor:GetPosition():Dist(foe:GetPosition()) or nil
    end
    if item then
        local held=item:IsValid() and item.components and item.components.inventoryitem
        out.item=item.prefab
        out.item_held=held and held.GetGrandOwner and held:GetGrandOwner()==actor or false
    end
    return out
end
local function explain(self,flight,why)
    local a,actor,p=flight.action,self.actor,self.machine.pending or {}
    if flight.refused then return flight.refused end
    if a.wickerDenied then return a.wickerDenied end
    local function row(check,values) return {check=check,values=Reasons.Values(values)} end
    local target,item=a.target,a.invobject
    if item and not item:IsValid() then return row("item_gone",{item=item}) end
    if target and not target:IsValid() then return row("target_gone",{target=target}) end
    if why=="timeout" then
        local now=GetTime()
        return row(self.machine.phase=="travel" and "walk_timeout" or "action_timeout",{left=distance(actor,a),
            took=p.started and now-p.started,since_closer=p.progressTime and now-p.progressTime,state=stateName(actor)})
    end
    if a.wickerMissingEffect or why=="expected change missing" then
        return row("effect_missing",{action=a.action.id,effect=a.wickerMissingEffect,item=item,target=target})
    end
    if a.reason then return row("game_refused",{game_reason=tostring(a.reason),action=a.action.id}) end
    if why~="native action failed" and why~="target changed" then return end
    local health=actor.components.health
    if health and health.IsDead and health:IsDead() then return row("actor_died") end
    local ii=target and target.components and target.components.inventoryitem
    if target and a.initialtargetowner~=(ii and ii.owner or nil) then return row("target_owner_changed",{target=target}) end
    if a.doerownsobject and item then
        local held=item.components.inventoryitem
        if held and held.GetGrandOwner and held:GetGrandOwner()~=actor then return row("item_not_held",{item=item}) end
    end
    -- Nothing refused it: another state or command cleared the action.
    return row("interrupted",{state=flight.failedIn or stateName(actor),left=distance(actor,a)})
end

-- A native RUMMAGE success opens the lid. Keep the task in flight while the
-- container is open. Only the owner of this exact step can commit the transfer.
function Actuator:WaitAtContainer(flight)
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
    -- One visible pause per opening, even for preplanned batches. Recheck
    -- the contents after the pause and move the whole batch in that visit.
    local seconds=2+math.random()
    print(string.format("[Wickerbot] CONTAINER_OPEN %s wait=%.2fs",target.prefab,seconds))
    local owner=self.machine.current
    actor._wickerLid={step=a.wickerStep,owner=owner and owner.id,untilTime=GetTime()+seconds+.5}
    local timer=actor:DoTaskInTime(seconds,function()
        if self.flight~=flight then return end
        flight.containerReady=true
        self:RunTick()
    end)
    flight.release=function()
        timer:Cancel()
        actor._wickerLid=nil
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
            brain:RunTick()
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

Actuator.ROUTE_STALL=20
Actuator.NO_ROUTE_MAX=480
function Actuator:Submit(action,onTimeout,alreadyQueued)
    local m,actor=self.machine,self.actor
    local swing=self.swing
    self.swing=nil
    if not alreadyQueued then
        require("wicker_storage").ClearCursor(actor,action.invobject,self.house)
        local inv=actor.components.inventory
        local hand=inv and inv.GetEquippedItem and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
        -- PICKUP can auto-equip a gallop stick. Even an ordinary run to
        -- storage then works structures on contact (SGwilson). Stow before
        -- routing, including retreat. GiveItem handles a full bag via cursor.
        if hand and hand.HasTag and hand:HasTag("gallopstick")
            and action.action~=ACTIONS.UNEQUIP and action.action~=ACTIONS.EQUIP then
            action,onTimeout=BufferedAction(actor,nil,ACTIONS.UNEQUIP,hand),nil
            action.wickerStep="STOW_GALLOP_STICK"
            action.validfn=function()
                return hand:IsValid() and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==hand
                    and not hand.components.equippable:ShouldPreventUnequipping()
            end
        else
            -- Confirm only the preparation. Replan the original task from
            -- the live goal, retaining its own arrival receipt.
            local prep=action.action~=ACTIONS.ATTACK and require("wicker_crop_group").BreakSnare(actor)
            if not prep and not action.wickerRetreat and not action.wickerDuelTarget then
                prep=Cane.ForWalk(self.house,self.observation,action,m.current)
            end
            if prep then action,onTimeout=prep,nil end
        end
    end
    local original=action
    local detour,refusal,unsafePoint
    if not alreadyQueued then
        self.landRoute=self.landRoute or {}
        local waypoint
        waypoint,refusal,unsafePoint=Nav.Plan(actor,action,self.landRoute)
        local finding=refusal==Nav.Searching
        if finding then
            -- The long-range search finishes within a few frames: hold
            -- position for one step, then the task replans and walks it.
            refusal,waypoint=nil,actor:GetPosition()
        end
        -- A route step that keeps "arriving" where she already stands is a
        -- livelock, not progress (fresh trial 2026-12-17: 1.5 days in place).
        if waypoint then
            local here=actor:GetPosition()
            local stuck=self.routeStall
            if stuck and here:DistSq(stuck.at)<.25 then stuck.n=stuck.n+1
            else self.routeStall={at=here,n=1} end
            if self.routeStall.n>Actuator.ROUTE_STALL then
                self.routeStall,self.landRoute=nil,nil
                waypoint,refusal=nil,"land route makes no progress"
            end
        else self.routeStall=nil end
        local halt=waypoint and not finding and original.wickerHalt
        if halt and original.target then
            local goal,here=original.target:GetPosition(),actor:GetPosition()
            local far=here:Dist(waypoint)
            if here:Dist(goal)>halt+1 and waypoint:Dist(goal)<halt then
                for d=1,math.floor(far) do
                    local p=here+(waypoint-here)*(d/far)
                    if p:Dist(goal)<=halt then waypoint=p;break end
                end
            end
        end
        if waypoint then
            action=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,waypoint)
            action.wickerStep=finding and "FIND_ROUTE" or "FOLLOW_COAST"
            action.wickerIntent=original.wickerStep
            detour={coast=true}
            local checkedAt,grazing=-math.huge,nil
            local targetAt=original.target and original.target:GetPosition()
            action.validfn=function()
                if not original:IsValid() then return Reasons.Else("intended_action_invalid",{intended=original.wickerStep or original.action.id}) end
                if targetAt and original.target:GetPosition():DistSq(targetAt)>4 then
                    return Reasons.Say("target_moved",{target=original.target,moved=math.sqrt(original.target:GetPosition():DistSq(targetAt))})
                end
                -- Waiting for A* has no landing point. At a shore the
                -- current footprint can be a valid start but not a valid
                -- destination. Still check the leg if she was displaced.
                if finding and actor:GetPosition():DistSq(waypoint)==0 then return true end
                if GetTime()-checkedAt>=.25 then
                    if Nav.Leg(actor,actor:GetPosition(),waypoint,true) then grazing=nil
                    else
                        local here=actor:GetPosition()
                        local by=Nav.Blocker and Nav.Blocker(actor,here,waypoint)
                        -- A step to the side of the line she set out on, it clipped
                        -- the corner of a wall or a wave beside solid ground, and the
                        -- walk to the den was dropped seven paces short of it, four
                        -- mornings running (SV1). With footing all the way she goes on.
                        local grazes=type(by)=="string" and (by:sub(1,5)=="water" or by:sub(1,4)=="wall")
                            and Nav.Leg(actor,here,waypoint,false)
                        grazing=grazes and (grazing or GetTime()) or nil
                        if not grazes or by:sub(1,4)=="wall" and GetTime()-grazing>2 then
                            return Reasons.Say("route_leg_blocked",{x=waypoint.x,z=waypoint.z,left=here:Dist(waypoint),by=by})
                        end
                    end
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
    local point=action.wickerSpringBank or action.target and action.target:GetPosition() or action:GetActionPoint()
    local trace={guid=action.target and action.target.GUID or action.invobject and action.invobject.GUID,
        pointTarget=not action.target and point~=nil or nil,
        x=point and point.x,z=point and point.z,item=action.invobject and action.invobject.prefab}
    local actual=action.target or action.invobject
    local subject=actual and actual.prefab or action.wickerExpectedProduct or name
    trace.proposal=require("robot/proposal").Submitted(self.observation,self.selectedOption or m.current,
        self.house.proposal,action.action.id,subject,point,action.wickerStep,detour~=nil)
    local token=m:BeginStep(action.wickerStep or action.action.id,name,distance(actor,action),trace,action.action.id)
    local direct,denied
    if not refusal and not detour and not action.wickerResourceBill then
        direct,denied=Spend.Prepare(self.house,action,m.current)
        refusal=denied
    end
    if not refusal and (action.wickerResourceBill or direct) then
        local bill=action.wickerResourceBill or direct
        local Plan=require("robot/resource_plan")
        bill.ticket=Plan.Commit(m,token,bill,self.house.resourcePlanFacts)
        bill.active=function() return bill.ticket and Plan.Pending(m)==bill.ticket end
        if not bill.ticket then denied="allocation changed";refusal=denied end
    end
    local issued=trace.proposal
    if issued then issued.token=token end
    require("wicker_recorder").Note("action",{token=token,search=issued and issued.search,
        first=issued and issued.first,estimate=issued and issued.estimate,action=action.action.id,step=action.wickerStep,
        target=name,guid=target and target.GUID,x=trace.x,z=trace.z,item=trace.item,detour=detour~=nil,
        intended=original.action.id,refusal=type(refusal)=="string" and refusal or nil})
    WorkTravel.Begin(TheWorld.components.wicker_experience,actor,self.observation.home,self.selectedOption,original,detour)
    self.flight={action=action,token=token,debit=m.pending.debit,trace=trace,observe=evidence(actor,action),timeout=onTimeout,
        resourceKind=m.current.id=="resources" and self.observation.resources and self.observation.resources.kind,
        detour=detour,denied=denied,startedPhase=m.phase,originalTarget=original.target,
        routeSource=original.wickerRouteSource,bank=original.wickerRouteSource and original:GetActionPoint()}
    Watch.Start(self,self.flight,original)
    local selected=self.selectedOption and self.selectedOption.target
    local product=action.action==ACTIONS.PICKUP and name or type(selected)=="table" and (selected.material or selected.item)
    if type(product)~="string" then product=nil end
    if not refusal and not detour and m.current.id~="player_order" then
        self.flight.delivery=Delivery.Start(self.house,TheWorld,m.current,token,trace,action.action.id,product)
        Delivery.Watch(self.house,self.flight.delivery,action.target)
    end
    local order=TheWorld.components.wicker_survivor.playerOrder
    local step=action.wickerStep or ""
    self.flight.cooking=m.current.id=="player_order" and order and order.kind=="cook"
        or step=="COOK" or step:sub(1,5)=="COOK_" or self.house.cookJob and step:sub(1,9)=="WITHDRAW_"
    self.flight.resumeAfterTransfer=self.flight.cooking or step:sub(1,6)=="STORE_" or step=="SHELVE_BOOK"
        or m.current.id=="player_order" and order and order.kind=="read"
        or step=="CHILL_SURFACE_LIGHTBULBS" or step=="DELIVER_ORDERED_LIGHTBULBS" or step=="CHILL_EXPEDITION_LIGHTBULBS"
    if original.action==ACTIONS.INTERACT_WITH and original.target and original.target.components.farmplanttendable then
        self.flight.tending=original.target
    end
    if self.flight.tending and not detour then
        -- SGwilson waits a second before performing INTERACT_WITH. During
        -- that animation another player or a fruit fly can finish the plant.
        local plant,watch=original.target,nil
        local function started(_,doer)
            if doer~=actor or watch then return end
            watch=actor:DoPeriodicTask(FRAMES,function()
                if m:Pending(token) and plant:IsValid() and not plant:HasTag("tendable_farmplant") then
                    self:RunTick()
                end
            end)
        end
        actor:ListenForEvent("startlongaction",started,plant)
        self.flight.release=function()
            if watch then watch:Cancel() end
            actor:RemoveEventCallback("startlongaction",started,plant)
        end
    elseif action.wickerCombat and action.action==ACTIONS.ATTACK then
        self.flight.release=Combat.WatchHit(actor,action,function() self:WakeForDecision() end)
    elseif action.action.id=="PICK" and action.target.components.pickable then
        local function picked(_,data)
            if data and data.picker==actor then action.wickerPicked=true end
        end
        -- Some plants remove themselves in onpickedfn. The picker receives
        -- its own loot event before the plant (and its listeners) disappear.
        local function received(_,data)
            if m:Pending(token) and data and data.object==action.target then
                action.wickerPicked=true
                local plant=data.object
                if plant.is_oversized and plant.plant_def and data.loot then
                    local order=TheWorld.components.wicker_survivor.playerOrder
                    local claim=Tasks.MatchesOrder(m.current,order) and Tasks.Harvest(m.current,order) and order.id or nil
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
    local nativeValid,issuedAt=action.validfn,GetTime()
    if direct then
        local originalValid=nativeValid
        nativeValid=function(a)
            local allowed,why=Spend.Validate(self.house,a,direct,originalValid)
            action.wickerSpendDenied=not allowed and why or nil
            return allowed
        end
    end
    local mobile=not detour and not alreadyQueued and action.target and action.target.components.locomotor and action.target
    local lastTarget=mobile and mobile:GetPosition()
    local home=self.observation.home
    local departingDuringRaid=self.observation.raid~=nil
    local forced=m.current.id=="force_move"
    local usesHome=m.current.tier<5 and not action.wickerRetreat
    -- Native target actions include their own approach. A shovel or axe
    -- occupies the slot that would otherwise carry a torch on that leg.
    local tool=action.wickerStep=="DOUSE_FIRE" or action.target and action.target.components.workable
        and action.target.components.workable.action==action.action
    local approach=action.action==ACTIONS.WALKTO or tool or action.wickerStep=="SMOTHER_SMOKE" or point and actor:GetPosition():DistSq(point)>4 and m.current.tier<4
    local routine=approach and not action.wickerCombat
        and not action.wickerDuelTarget and (detour~=nil or not Tasks.Flag(m.current.id,"survivalSupplies"))
    local function litForWork()
        if forced or not (action.target or point) then return true end
        -- A moving target may leave the lit attack radius between the
        -- combat decision and native contact. Dodge and escape stay free.
        if action.wickerCombat and action.target and (usesHome or action.wickerDuelTarget) then
            return Dark.StrikeAccess(actor,action.target,not usesHome,
                type(action.wickerCombat)=="table" and action.wickerCombat.bird)
                or action.wickerDuelTarget~=nil and require("wicker_combat_movement").LitApproach(actor,{stage="attack",target=action.target})
        end
        if not usesHome then return true end
        -- Orders and emergencies still check light on this leg. Only chores
        -- keep the full night reserve when the actor depends on shelter.
        local reserve=routine and Tasks.ReserveLight(self.observation,m.current)
        return not (self.observation.holdNightLight or routine and TheWorld.state.isnight)
            or action.wickerReturnLit and action.wickerReturnLit()
            or Dark.WorkAccess(actor,action.target,point,tool and EQUIPSLOTS.HANDS or nil,routine,self.house,reserve)
    end
    local function darkness()
        local goal=action.target and action.target:IsValid() and action.target:GetPosition() or point
        return {light_here=lightAt(actor:GetPosition()),light_there=lightAt(goal),need=.075}
    end
    -- The locomotor and stategraph call validfn every frame. The cheap
    -- ownership checks run each time; route, light and hazard checks (each a
    -- spatial query) run at most four times per second.
    local checkedAt,checkedValid=-math.huge,true
    -- What she makes or puts down where she stands has no route. Beside the
    -- Brightshade she was refused a torch six times and stood there for the whole
    -- minute of the Bearger's warning; it came down on the house (SV1).
    local function inPlace()
        return not action.target and (action.action==ACTIONS.BUILD or action.action==ACTIONS.DROP)
            and point~=nil and actor:GetPosition():DistSq(point)<=.25
    end
    local function blockedGarden(root)
        if root and home and point and point:DistSq(home)<actor:GetPosition():DistSq(home) then
            require("wicker_combat_lureplant").Blocked(self.house,home,root)
        end
    end
    local function routeStillSafe(a)
        if not litForWork() then
            if action.action==ACTIONS.ATTACK and action.wickerCombat and action.wickerDuelTarget and action.target then
                require("wicker_combat_movement").RefusedDip(actor,action.target)
            end
            return Reasons.Deny(action,"night_light",darkness())
        end
        if usesHome and point and not inPlace() and not Hazard.InHand(actor,action.target) then
            local danger,root=Nav.ApproachHazard(actor,a,point)
            -- A marked destination already waives its own garden. An eye
            -- discovered en route can still invalidate a waypoint.
            if danger and (not forced or root) then
                if not forced then blockedGarden(root) end
                action.wickerRouteReason="route blocked by "..danger
                return Reasons.Deny(action,"route_hazard",{hazard=danger,x=point.x,z=point.z})
            end
        end
        if not forced and m.current.tier<5 and not action.wickerRetreat and action.wickerStep~="OPEN_RAID_EXIT"
            and actor._wickerPondSight and #actor._wickerPondSight.rows>0 then
            local animal=action.wickerDuelTarget
            local intent=animal and Pond.Kind(animal) and Water.Intent(self.house,animal)
            local open,blocker=Pond.WorkRoute(actor,point,intent and intent.allowed() and animal or nil)
            if not open then
                return Reasons.Deny(action,"creature_on_route",{creature=blocker,
                    distance=blocker and blocker:IsValid() and math.sqrt(actor:GetDistanceSqToInst(blocker)) or nil})
            end
        end
        local raid=self.observation.raid
        -- A duel against the raid's own boss closes in on purpose; its steps
        -- carry their own validity against the boss's moves.
        local dueling=raid and action.wickerDuelTarget~=nil and action.wickerDuelTarget==raid.boss
        -- So does the walk back to the post the Guide holder chose beside
        -- the boss (wicker_combat_response.Beside): refused, she stood idle
        -- 10 from the post for two minutes while the warg fought the player.
        if departingDuringRaid and raid and not action.wickerRetreat and action.wickerStep~="OPEN_RAID_EXIT" and not dueling
            and not action.wickerBeside
            and not Raid.AllowsApproach(raid,actor:GetPosition(),point) then
            return Reasons.Deny(action,"raid_area",{boss=raid.boss,raid=raid.reason,x=point and point.x,z=point and point.z})
        end
        if usesHome then
            local anchor=self:Home()
            if (anchor==nil)~=(home==nil) or anchor and anchor:DistSq(home)>1 then return Reasons.Deny(action,"home_changed",{had_home=home~=nil,has_home=anchor~=nil}) end
        end
        if mobile and mobile:IsValid() then
            local current=mobile:GetPosition()
            if current:DistSq(lastTarget)>1 then
                local newWaypoint,denied=Nav.Plan(actor,a,self.landRoute)
                if newWaypoint or denied then
                    return Reasons.Deny(action,denied and "pathfinding" or "target_moved",{target=mobile,moved=current:Dist(lastTarget),
                        route=type(denied)=="string" and denied or "needs a new route"})
                end
                lastTarget=current
            end
        end
        return true
    end
    action.validfn=function(a)
        if not m.pending or m.pending.token~=token then return Reasons.Deny(action,"superseded") end
        if a.action==ACTIONS.ATTACK then
            local gear=require("wicker_combat_gear")
            local intended=a.wickerCombat and a.wickerCombat.weapon
            local combat=actor.components.combat
            local held=combat and combat.GetWeapon and combat:GetWeapon()
            if not gear.CanAttack(intended,a.target,a.wickerStep) or not gear.CanAttack(held,a.target,a.wickerStep) then
                return Reasons.Deny(action,"weapon_unfit",{weapon=held,planned=intended,target=a.target})
            end
            if held and self.house.reserved and a.wickerStep~="FREEZE_KEPT_SHADE" and not gear.CanSpend(self.house,held,a.target) then return Reasons.Deny(action,"weapon_reserved",{weapon=held}) end
        end
        -- Other combat workers (e.g. an assist) must respect the same
        -- protection as the Brightshade worker, right up to the hit.
        if a.action==ACTIONS.ATTACK and not a.wickerShadeFight
            and require("wicker_brightshade_access").Blocked(actor,a.target) then return Reasons.Deny(action,"protected_target",{target=a.target}) end
        if m.current.id=="player_order" then
            local order=TheWorld.components.wicker_survivor.playerOrder
            if not Tasks.MatchesOrder(m.current,order) then return Reasons.Deny(action,"order_changed",{order=order and order.kind}) end
        end
        local now=GetTime()
        if now-checkedAt>=.25 or now<checkedAt or not checkedValid then
            checkedAt,checkedValid=now,routeStillSafe(a)
        end
        if not checkedValid then return false end
        if nativeValid then
            Reasons.Hear()
            local allowed,why=nativeValid(a)
            if not allowed then
                if action.wickerDuelTarget then action.wickerReaim=true end
                action.wickerDenied=Reasons.Hear()
                if action.wickerDenied then return false end
                return Reasons.Deny(action,"worker_check",workerFacts(actor,action,issuedAt,
                    type(why)=="string" and why or action.wickerSpendDenied))
            end
        end
        action.wickerDenied=nil
        return true
    end
    local function result(ok,reason)
        -- A completed native step may have moved stock. Invalidate memoized views.
        Perception.Bump()
        if not m:Result(token,ok,reason) then return end
        if ok and self.flight and self.flight.token==token then
            scheduleSwing(self,action)
            local order=TheWorld.components.wicker_survivor.playerOrder
            local harvest=Tasks.Harvest(m.current,order)
            if self.flight.cooking or harvest and (action.action==ACTIONS.PICK or action.action==ACTIONS.HARVEST or action.action==ACTIONS.PICKUP) then
                self.nextCrop=true
                self:WakeForDecision()
            end
        end
        if (self.combatThreat or action.wickerDuelTarget) and self.flight and self.flight.token==token then self:WakeForDecision() end
    end
    action:AddSuccessAction(function()
        if not m:Pending(token) then return end
        if action.wickerContainerTransfer then
            if self.flight and self.flight.token==token then
                self:WaitAtContainer(self.flight)
            end
        else
            local run=m.current
            require("wicker_item_use").Note(self.house,action,run)
            result(true,"native action completed")
        end
    end)
    action:AddFailAction(function()
        if self.flight and self.flight.action==action then
            self.flight.failedIn=stateName(actor)
            -- Star casts in the dark fail at once with no reason from the game.
            if action.action==ACTIONS.CASTSPELL and not action.reason and not self.flight.refused then
                local staff=action.invobject
                local caster=staff and staff:IsValid() and staff.components.spellcaster
                local pt=action:GetActionPoint()
                print("[Wickerbot] CAST failed in="..tostring(self.flight.failedIn).." valid="..tostring(action:IsValid())
                    .." castable="..tostring(caster and caster:CanCast(actor,action.target,pt)).." held="..tostring(staff and staff.components.equippable and staff.components.equippable:IsEquipped()))
            end
        end
        result(false,failure(action,action.reason))
    end)
    if refusal then
        -- Planning can reject the whole route before a validfn ever runs.
        -- A successful detour needs no clearing.
        if not denied and not forced and usesHome and home and point
            and (refusal==Nav.NoRoute or refusal=="land route makes no progress" or unsafePoint) then
            local _,root=Nav.ApproachHazard(actor,action,point)
            blockedGarden(root)
        end
        if not denied and action.target then self.house.noWayTo={guid=action.target.GUID,at=GetTime()} end
        self.flight.refused={check=denied and "resource_claim" or "pathfinding",values=Reasons.Values({refusal=refusal,
            item=trace.item,x=trace.x,z=trace.z,hazard_x=unsafePoint and unsafePoint.x,hazard_z=unsafePoint and unsafePoint.z})}
        -- A zone can clear before the usual per-target retry expires.
        -- No native action was submitted, so the target itself hasn't failed.
        if unsafePoint then
            local x,z=unsafePoint.x,unsafePoint.z
            self.flight.accessRestored=function() return not Hazard.At(x,z) end
        elseif not denied and onTimeout then onTimeout() end
        Outcome.Refused(self.house,m.current,trace,token,denied and "authorize" or "navigate",refusal,
            denied and trace.item or product)
        result(false,refusal)
    elseif not litForWork() then
        self.flight.refused={check="night_light",values=Reasons.Values(darkness())}
        Outcome.Refused(self.house,m.current,trace,token,"light","work route leaves night light",product)
        result(false,"work route leaves night light")
    else
        -- A refusal at either gate must not publish a worker checkpoint.
        if action.wickerOnDispatch then action.wickerOnDispatch(token) end
        if not alreadyQueued then actor.components.playercontroller:DoAction(action) end
    end
end

function Actuator:StopMovement()
    self.swing=nil
    WorkTravel.Reset(self.actor)
    if self.flight then
        Watch.Settle(self,self.flight,"interrupted")
        require("robot/resource_plan").Release(self.house and self.house.resourcePlanFacts,self.flight.debit)
        Delivery.Cancel(self.flight.delivery)
        self.flight.action.wickerCancelled=true
        if self.flight.release then self.flight.release() end
    end
    self.flight=nil
    self.actor:ClearBufferedAction()
    self.actor.components.locomotor:Stop()
    self.actor.components.locomotor:Clear()
end

function Actuator:UpdateStep(context,now)
    local flight,m=self.flight,self.machine
    m.detail=nil
    if not flight then return end
    local a=flight.action
    -- The survey can see a cell before the walk reaches its centre.
    -- Retire the walk without reporting a failed route or a native receipt.
    if a.wickerFrontierObserved and a.wickerFrontierObserved() then
        Watch.Settle(self,flight,"confirmed","frontier observed",nil,now)
        m:Finish("retired","frontier observed",now)
        self:StopMovement()
        return
    end
    local plant=flight.tending
    if plant and m.pending.ok~=true and plant:IsValid() and not plant:HasTag("tendable_farmplant") then
        -- Re-scan the same field or Guide order. No failed attempt, no
        -- retry penalty and no credit for another worker's action.
        local id=m.current.id
        m:Finish("interrupted","crop no longer needs tending",now)
        m:Unblock(id)
        self:StopMovement()
        return
    end
    local valid=m.pending.ok~=nil or a:IsValid()
    local replaced=flight.checkEquipment and (not valid or m.pending.ok==false and not a:IsValid())
    flight.checkEquipment=nil
    -- GetBufferedAction also returns locomotor.bufferedaction during pathfinding.
    -- The entity's own buffer receives the action when the stategraph takes over.
    local result,why=m:Poll(valid,distance(self.actor,a),self.actor.bufferedaction==a)
    if not result then return end
    if result=="confirm" and Combat.Awaiting(self.actor,a,self.observation.threat) then return end
    if result=="confirm" and a.wickerLanding and self.actor:GetPosition():DistSq(a.wickerLanding)>1 then
        -- Blinkstaff re-checks the destination .25 s after a successful cast.
        a.wickerArrivalUntil=a.wickerArrivalUntil or GetTime()+.45
        if GetTime()<a.wickerArrivalUntil then return end
        a.wickerEffect=false
        a.wickerMissingEffect="blink destination not reached"
    end
    if result=="confirm" and a.wickerDismountUntil and self.actor.components.rider:IsRiding() then
        if GetTime()<a.wickerDismountUntil then return end
        a.wickerEffect=false
        a.wickerMissingEffect="rider still mounted"
    end
    local ok=result=="confirm" and flight.observe() and a.wickerEffect~=false
    local receipt=flight.delivery and Delivery.Finish(self.house,TheWorld,flight.delivery,ok,a.wickerWorkFinished,a.wickerPickupGain,GetTime())
    if receipt then
        require("wicker_recorder").Note("resource_delivery",Delivery.Trace(receipt))
        self.house.resourceScan=nil
        require("wicker_observe_spread").Forget(self.house,"resources")
    end
    WorkTravel.Finish(TheWorld.components.wicker_experience,self.actor,ok)
    -- A vine may grow or a fence may be linked during a walk. The native
    -- locomotor clears its buffer with no reason when validfn rejects it.
    if not ok and a.wickerRouteReason then why=a.wickerRouteReason end
    if not ok and a.wickerSpendDenied then
        why=a.wickerSpendDenied
        Outcome.Refused(self.house,m.current,flight.trace,flight.token,"recheck",why,flight.trace.item)
    end
    if not ok and result=="confirm" then why=a.wickerMissingEffect or "expected change missing" end
    local changed=not ok and changedWorld(self.actor,flight.originalTarget,a)
    if changed and not a.wickerMissingEffect then why=changed end
    Watch.Settle(self,flight,ok and "confirmed" or "failed",why,not ok and function() return explain(self,flight,why) end or nil,now)
    if not ok then
        self.house.searches={}
        require("wicker_observe_spread").Forget(self.house)
        Perception.Bump()
    end
    if flight.delivery then flight.delivery.noGain=a.wickerMissingEffect=="no inventory gain" end
    local outcome,skip
    if flight.trace and flight.trace.unmeasured then
        outcome="refused"
    else
        outcome,skip=Outcome.Result(self.house,flight.delivery,ok,why,receipt)
        if flight.trace then
            if not ok and (skip or changed or replaced) then flight.trace.unmeasured=true end
            if ok and skip and m.current.id=="resources" then flight.trace.awaitingGain=true end
        end
    end
    if flight.trace and flight.trace.proposal then
        local status=outcome or ok and "confirmed" or (changed or replaced) and "intervention" or "failed"
        require("robot/proposal").Result(TheWorld.components.wicker_experience,flight.trace.proposal,status,
            math.max(0,GetTime()-m.pending.started),why)
        flight.trace.proposal.settled=true
    end
    if why=="timeout" and flight.timeout then flight.timeout() end
    local id=m.current.id
    -- Changing or cancelling a post invalidates its walk, including
    -- the last few steps after she has already entered the selected tile.
    if not ok and a.wickerPost and TheWorld.components.wicker_survivor.standby~=a.wickerPost then
        m:ReplanStep("post changed",now)
        self:StopMovement()
        return
    end
    if not ok and not a.wickerRetreat and m:HomeChanged(now) then
        m:Finish("retired","home anchor changed",now)
        self:StopMovement()
        return
    end
    if not ok and replaced then
        m:Finish("interrupted","equipment changed during preparation",now)
        m:Unblock(id)
        self:StopMovement()
        return
    end
    local nextPlan=context[id] and context[id].target
    local alternative=a.wickerReselect or nextPlan and nextPlan.entity and flight.originalTarget and nextPlan.entity~=flight.originalTarget
        and (Tasks.Flag(id,"retargets") or changed)
    local refusal=flight.refused or a.wickerDenied
    local waitLight=not ok and refusal and refusal.check=="night_light"
        and m.current.tier<4 and (m.current.priority or 0)<4 and not self.observation.playerOrder
        and not self.observation.danger and not a.wickerCombat and not a.wickerDuelTarget and not a.wickerRetreat
    local route
    if not ok and flight.detour and flight.detour.coast then
        self.landRoute.route=nil
        if why~="timeout" and flight.timeout then flight.timeout() end
    end
    Retreat.Result(self.house,a,ok,why)
    if not ok and not waitLight and not flight.denied and not a.wickerSpendDenied and not (flight.detour and flight.detour.coast) and not alternative and not changed and not a.wickerRetreat and not a.wickerDuelTarget
        and m.current.tier<5 and (m.pending.reportedPhase or m.phase)=="travel"
        and not (self.house.wasCalledOff and self.house:wasCalledOff(flight.originalTarget)) then
        route=self.approaches:Blocked(id,flight,why,distance(self.actor,a))
    end
    local replan=a.wickerDuelTarget and not flight.detour and Combat.Replan(self.house,a,ok,why)
    if replan then
        m:ReplanStep(replan,now)
        self:StopMovement()
        return
    end
    if ok then
        if a.wickerRepair then flight.trace.repair=a.wickerRepair end
        m:Confirm(true,why,now)
        require("robot/resource_plan").Release(self.house.resourcePlanFacts,flight.debit)
        self.approaches:Arrived(id,a,flight.detour)
        if flight.release then flight.release() end
        self.flight=nil
        if not flight.detour and achieved(id,a,m.current.binding,context,flight.resourceKind) then m:Finish("completed","goal observed",now) end
    else
        self:StopMovement()
        -- Do not resubmit an unreachable swing every frame. A new windup
        -- still wakes the director immediately, and the obstruction is reported.
        if why==Nav.NoRoute and a.wickerDuelTarget and a.action==ACTIONS.ATTACK then
            local option=context[id] or {id=id}
            m:RetryStep(why,.4,"combat_route",signature(option,self.observation,"combat_route",self.house),now)
            self.actor:DoTaskInTime(.4,function() self:WakeForDecision() end)
            return
        end
        local delay=why==Nav.NoRoute and 16 or 4
        if why==Nav.NoRoute and flight.routeSource then
            require("wicker_stock").Guard(self.house,flight.routeSource,"route")
            self.house.guardedApproaches[flight.routeSource].bank=flight.bank
        elseif why==Nav.NoRoute and flight.originalTarget then
            -- The same unreachable target waits twice as long each time, up
            -- to a game day (fresh trial 2026-12-17: four boulders across a
            -- gap took 113 tries over five days).
            local misses=self.house.noRoute or setmetatable({},{__mode="k"})
            self.house.noRoute=misses
            local n=(misses[flight.originalTarget] or 0)+1
            misses[flight.originalTarget]=n
            delay=math.min(Actuator.NO_ROUTE_MAX,16*2^(n-1))
            self.house.retry[flight.originalTarget]=GetTime()+delay
        end
        if route and route.retry then
            if flight.originalTarget then self.house.retry[flight.originalTarget]=nil end
            delay=1
        elseif route then
            delay=45
            if flight.originalTarget then self.house.retry[flight.originalTarget]=GetTime()+delay end
        end
        if flight.detour and Tasks.Flag(id,"trackWorkApproach") and flight.originalTarget then
            require("robot/worksite").Miss(self.house,flight.originalTarget)
            self.house.retry[flight.originalTarget]=math.max(self.house.retry[flight.originalTarget] or 0,GetTime()+16)
        end
        local order=id=="player_order" and TheWorld.components.wicker_survivor.playerOrder
        if Tasks.MatchesOrder(m.current,order) then
            -- The failed action can belong to just one site in a large area.
            -- Leave target backoff in place and let the same order rescan.
            order.message="重新检查当前指令 / Rechecking the order · "..(why or "action interrupted")
            local option=context[id] or {id=id,target=order}
            m:RetryStep(order.message,1,"player_order",signature(option,self.observation,nil,self.house),now)
            return
        end
        if flight.denied or a.wickerSpendDenied then
            local option=context[id] or {id=id}
            m:RetryStep(why,4,"resource_pickup",signature(option,self.observation,"resource_pickup",self.house),now)
            return
        end
        m:Confirm(false,why,now)
        -- A hit can cancel locomotion while the pursuer is still attacking.
        -- Retreat.Result owns per-route failures. Try another direction now.
        if a.action==ACTIONS.RUMMAGE and a.wickerRouteReason and a.target and not changed then
            -- validfn can clear the native buffer without a Fail callback.
            -- Try another source now, including fuel already in the pack.
            require("wicker_stock").Guard(self.house,a.target,"route")
            m:Unblock(id)
        elseif a.wickerLightKey and Dark.Unsafe(self.actor) then
            -- A refused leg may never reach the native fail callback.
            -- Back off the destination, not the whole darkness response.
            self.house:failed(a.wickerLightKey)
            m:Unblock(id)
        elseif alternative or a.wickerCombat or a.wickerDuelTarget or a.wickerRetreat and Tasks.Flag(id,"retreatRetry") then
            if a.wickerCombat and not alternative then Combat.Failed(self.house,a) end
            m:Unblock(id)
        elseif HAND_FIRE[a.wickerStep] then
            -- The tuft caught as she reached for it. On a four-second rest she
            -- walked off with the water in her pack and the patch burned (SV1).
            m:Unblock(id)
        elseif id=="survive_pursuit" and why~=Nav.NoRoute then
            -- Fuel, a chest, a torch, a step to the light: the errand is
            -- off, the hound is not. Four seconds' rest after each cost her
            -- 80 health (E05).
            local held=flight.originalTarget or a.wickerLightKey
            if held then self.house:failed(held) end
            m:Unblock(id)
        elseif id=="giant_raid" and (flight.originalTarget or a.target) then
            -- The same for the raid: a tuft of grass she no longer needed put
            -- off the way out for 45 s, and the giant met her at home (SV1).
            self.house:failed(flight.originalTarget or a.target)
            m:Unblock(id)
        elseif context[id] then
            -- Fixed lights can also change without a new wearable or dawn.
            -- Bound that polling interval and release the worker meanwhile.
            local input=waitLight and "work_light" or nil
            m:Defer(id,signature(context[id],self.observation,input,self.house),
                waitLight and 30 or delay,why,waitLight and 60 or not route and 20 or nil,flight.accessRestored,input)
        end
    end
end

function Actuator:CommitTransfer()
    local m=self.machine
    local flight=self.flight
    if flight.containerReady and m.pending.ok==nil then
        flight.containerReady=nil
        local action=flight.action
        local moved=action:IsValid() and action.wickerContainerTransfer()
        m:Result(flight.token,moved,moved and "container contents changed" or "container transfer no longer possible")
        if moved and flight.resumeAfterTransfer then
            self.nextCrop=true
            self:WakeForDecision()
        end
    end
end

Actuator.Distance=distance
Actuator.SameSwing=sameSwing
Actuator.Failure=failure
return Actuator
