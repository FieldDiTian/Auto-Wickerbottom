local Autonomy=require("wicker_autonomy")
local Approach = require("wicker_approach")
local Decision = require("wicker_decision")
local Machine = require("wicker_task_state")
local Survival = require("wicker_survival")
local Dark = require("wicker_dark")
local EquippedLight = require("wicker_equipped_light")
local Raid = require("wicker_raid")
local Meals = require("wicker_meals")
local Trade = require("wicker_trade")
local Resources = require("wicker_resources")
local PigPresence = require("wicker_pig_presence")
local BulbExpedition=require("wicker_bulb_expedition")
local Farm = require("wicker_farm")
local House = require("wicker_housework")
local WorkTravel = require("wicker_work_travel")
local Kernel = require("robot/kernel")
local Tasks = require("robot/tasks")
local Arbitration = require("robot/arbitration")
local Perception = require("robot/perception")
local Observation=require("robot/observation")
local Planning=require("robot/planning")
local Actuator=require("robot/actuator")
local signature=require("robot/task_inputs")
local Dispatch=require("wicker_worker_dispatch")
local Recorder=require("wicker_recorder")
local Watch=require("wicker_stuck")
local Reasons=require("robot/reasons")

local Brain = {}
Brain.__index = Brain
Brain.WaitAtContainer=Actuator.WaitAtContainer
Brain.Submit=Actuator.Submit
Brain.StopMovement=Actuator.StopMovement
Brain.UpdateStep=Actuator.UpdateStep
Brain.CommitTransfer=Actuator.CommitTransfer


function Brain:RunTick()
    -- The heartbeat, native callbacks and enemy windups can share a frame.
    -- Keep a late signal for the next frame, including signals during Step.
    local frame=GetTick()
    if self.ticking or self.lastDecisionFrame==frame then return self:WakeForDecision() end
    self.lastDecisionFrame=frame
    self.ticking=true
    local perf=TheWorld._wickerPerformance
    if perf then perf:Tick(self) else self:Tick() end
    self.ticking=false
end

-- Windups take the current frame if it is still available.
function Brain:ReflexTick()
    -- Duels park between swings on "combat_cooldown"; the windup ends that wait.
    self.machine:Signal("combat_cooldown")
    self.machine:Signal("combat_route")
    if TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] REFLEX t=%.3f ticking=%s current=%s flight=%s",GetTime(),tostring(self.ticking),
            tostring(self.machine.current and self.machine.current.id),tostring(self.flight and self.flight.action.wickerStep)))
    end
    if self.ticking or self.actor.components.health:IsDead() then return self:WakeForDecision() end
    if self.decisionWake then
        self.decisionWake:Cancel()
        self.decisionWake=nil
    end
    self:RunTick()
end

-- Re-rank on the next frame when danger changes or a newly confirmed food
-- shortage unlocks foraging. Multiple events still schedule just one tick.
function Brain:WakeForDecision()
    if self.governor then self.governor:Mark("wake") end
    if self.decisionWake then return end
    self.decisionWake=self.actor:DoTaskInTime(FRAMES,function()
        self.decisionWake=nil
        self:RunTick()
    end)
end

function Brain:ListenForDanger()
    if self.listeningForDanger then return end
    self.listeningForDanger=true
    self.actor:ListenForEvent("wicker_giant_warning",function(_,data)
        if Raid.Hear(self.actor,self:Home(),data) then self:WakeForDecision() end
    end,TheWorld)
    self.actor:ListenForEvent("wicker_smoke",function(_,data)
        local v=data and data.target
        local step=self.flight and self.flight.action.wickerStep
        if v and v:IsValid() and self.actor:IsNear(v,30) and step~="SMOTHER_SMOKE" and step~="DOUSE_FIRE" then
            self.smokeSeen=true
            self.house.smokeAlarm={target=v,at=GetTime()}
            self:WakeForDecision()
        end
    end,TheWorld)
    self.actor:ListenForEvent("onsinkholesstarted",function() self:WakeForDecision() end,TheWorld)
    for _,event in ipairs({"fishingnibble","fishingstrain","fishingcollect"}) do
        self.actor:ListenForEvent(event,function() self:WakeForDecision() end)
    end
    for _,event in ipairs({"enterdark","wicker_falling_debris"}) do
        self.actor:ListenForEvent(event,function() self:WakeForDecision() end)
    end
    self.actor:ListenForEvent("attacked",function(_,data)
        if data and data.attacker then self:WakeForDecision() end
    end)
    -- Only a completed equip starts the wear interval. Combat gear
    -- can go straight through the native controller, bypassing chores.
    self.actor:ListenForEvent("equip",function(_,data)
        if data and data.item then data.item._wickerEquippedAt=GetTime() end
    end)
    self.actor:ListenForEvent("unequip",function(_,data)
        if data and data.slip and data.eslot==EQUIPSLOTS.HANDS then
            require("wicker_combat_response").Slipped(self.house,data.item)
        end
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
    self.house.reflex=function() self:ReflexTick() end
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
            self.machine:Result(self.flight.token,false,Actuator.Failure(data.action,data.reason))
        end
    end)
    actor:ListenForEvent("wicker_order_changed",function()
        self.orderChanged=true
        self.machine:Unblock("force_move")
        self.machine:Unblock("player_order")
        self:WakeForDecision()
    end)
    self:ListenForDanger()
    Kernel.Attach(self)
    return self
end

local function continuedAction(self,danger,home)
    local flight,m=self.flight,self.machine
    -- Smoke five steps behind her: the wake came, and the walk to the pit went
    -- on for seven seconds without a second look. Four tufts burned (SV1).
    if self.smokeSeen or self.orderChanged or not flight or flight.containerReady or danger or m.current.tier>=5 or m.pending.ok~=nil then return false end
    if (home==nil)~= (m.current.start.homeX==nil) then return false end
    if m.current.tier<4 and Meals.NeedsFood(self.actor,self.house) then return false end
    local hounds=TheWorld.components.hounded
    if hounds and (hounds:GetWarning() or hounds:GetAttacking()) then return false end
    if self.previousPhase~=TheWorld.state.phase then return false end
    if m.current.tier<3 and Survival.PreparationReason(self.house,home) then return false end
    if m.phase=="travel" and self.house.nextCropDeadline and GetTime()>=self.house.nextCropDeadline then return false end
    if home and m.phase=="travel" and m.current.tier==1 and self.house.nextFarmScan and GetTime()>=self.house.nextFarmScan
        and Tasks.Flag(m.current.id,"farmScanYields") then return false end
    if m.current.tier<3 and self.house.nextRepairCheck and GetTime()>=self.house.nextRepairCheck then return false end
    local action=flight.action
    -- The native action checks its own target/item preconditions on this path.
    -- Resume the full home scan as soon as the action settles or needs replanning.
    return m:Poll(action:IsValid(),Actuator.Distance(self.actor,action),self.actor.bufferedaction==action)==nil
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
    Watch.Tick(self)
end

function Brain:PauseForInspection()
    local m=self.machine
    if self.flight and m.pending and m.pending.ok~=nil then
        -- Settle a native action that already finished on the opening frame.
        self:UpdateStep({},Observation.Snapshot(self.actor,self:Home()))
    end
    if self.flight then
        m:Finish("interrupted","inventory opened",Observation.Snapshot(self.actor,self:Home()))
    end
    self:StopMovement()
end

function Brain:Step()
    local actor,m=self.actor,self.machine
    if actor._wickerPackViewers then return end
    WorkTravel.Sample(TheWorld.components.wicker_experience,actor)
    PigPresence.Update(actor)
    EquippedLight.Attach(actor)
    EquippedLight.Sync(actor)
    local home=self:Home()
    local owner=TheWorld.components.wicker_survivor
    if owner.standby and owner.standby.defend and not owner.moveOrder and not owner.playerOrder then
        require("wicker_command_hunt").Scan(actor,owner.standby)
    elseif owner.playerOrder and owner.playerOrder.kind=="hunt" and not owner.moveOrder
        and not owner.playerOrder.cancel and not require("wicker_combat_targets").Current(owner.playerOrder) then
        -- Losing a plant to a confirmed kill clears its binding. The next
        -- one on this tile may already be holding the survival worker.
        require("wicker_command_hunt").Scan(actor,owner.playerOrder)
    end
    if Autonomy.enabled or owner.commitment or owner.playerOrder and owner.playerOrder.switched then
        require("wicker_boss_commitment").Update(actor)
    end
    Autonomy.Update()
    local danger,threat,raid=Survival.Danger(actor,self.house,home,self.flight and m.current and m.current.tier<5)
    -- Kindling suppresses a fresh alarm while she reaches the pit. It cannot
    -- clear an existing one. Keep polling the action until light actually
    -- returns, it fails, or another danger takes precedence.
    if not danger and self.flight and m.current then
        if m.current.id=="survive_dark" and Dark.Unsafe(actor) then
            danger="dark"
        elseif not raid and m.current.id=="survive_cold" and self.flight.action.wickerStep=="SEEK_FIELD_HEAT"
            and actor.components.temperature:GetCurrent()<Survival.COLD_DONE then
            -- A shorter walk home lowers the forecast even as she cools.
            -- Finish this validated leg to the fire before releasing it.
            danger="cold"
        end
    end
    if danger=="pursuit" then require("wicker_boss_commitment").Offer(actor,threat) end
    local travel=TheWorld.components.wicker_shard_travel
    local caveOrder=not home and travel and travel.trip and travel.trip.orderId
    local homeSeconds
    if home then
        local x,_,z=actor.Transform:GetWorldPosition()
        local loco=actor.components.locomotor
        homeSeconds=math.sqrt((x-home.x)^2+(z-home.z)^2)/math.max(1,loco and loco.GetRunSpeed and loco:GetRunSpeed() or 6)
    end
    local pond=danger=="pond_animals" and threat and require("wicker_pond_threat").Pressed(actor)
    local encounter,pressed=require("robot/encounter").Observe(actor,danger,threat,owner,m.current,caveOrder,pond)
    if encounter then
        local kind=danger
        danger,threat=Survival.Exposure(actor),nil
        local animal=not danger and not raid and require("robot/encounter").Beneath(actor,kind)
        if animal then danger,threat,pressed,encounter="pond_animals",animal,true,nil end
    end
    local vitals,drives=Kernel.Sense(self,{danger=danger,threat=threat,homeSeconds=homeSeconds,pressed=pressed})
    local control=Arbitration.Resolve(vitals,drives,{
        alive=danger~="ghost" and not actor.components.health:IsDead(),
        order=owner.playerOrder or caveOrder,move=owner.moveOrder,standby=owner.standby or owner.follow,
        held=self.safetyOverride,danger=danger,commitment=owner.commitment,
    })
    if control.hold~=self.safetyOverride then
        print(control.hold and "[Wickerbot] SAFETY override="..control.hold.." pausing the Guide order"
            or "[Wickerbot] SAFETY cleared, rechecking the Guide order")
    end
    self.safetyOverride=control.hold
    local directedAlive=control.directed
    danger=danger or control.danger
    if directedAlive then danger,threat,raid=nil,nil,nil end
    if danger or raid then WorkTravel.Reset(actor) end
    if (danger=="pond_animals" or danger=="brightshade" or danger=="lureplant" or danger=="debris") and self.flight and m.current and m.current.tier<5 and m.pending and m.pending.ok==nil then
        -- Preserve the checkpoint before the old waypoint's safety check can
        -- misclassify the appearance of an animal as a failed native action.
        m:Finish("interrupted",danger,Observation.Snapshot(actor,home))
        self:StopMovement()
    end
    local previous=self.combatThreat
    if danger and self.house.careRide then self.house.careRide.interrupted=true end
    if danger=="pursuit" and previous~=threat and self.flight and m.pending.ok==nil
        and Tasks.Flag(m.current.id,"rerouteOnNewAttacker") then
        local destination=self.flight.action:GetActionPoint()
        if destination and threat:GetPosition():DistSq(destination)<actor:GetDistanceSqToInst(threat) then
            m:Finish("interrupted","new attacker on retreat route",Observation.Snapshot(actor,home))
            self:StopMovement()
        end
    end
    local bird=danger=="mutant_bird" or danger=="pest"
    self.combatThreat=(danger=="pursuit" or danger=="pond_animals" or bird) and threat or nil
    -- Momentary threats interrupt the action, not the supply trip.
    local tripDanger=not bird and danger~="debris" and danger~="lureplant" and danger or nil
    Resources.Remember(self.house,home,tripDanger)
    BulbExpedition.Remember(self.house,home,tripDanger or raid and raid.reason)
    Trade.Remember(self.house)
    if require("robot/goals").Fast(owner,caveOrder,m.current) and not raid and not control.veto and not control.remedies and not (directedAlive and self.flight and (m.current.priority or 0)<7) and continuedAction(self,danger,home) then return end
    -- A cast already in the native stategraph owns its receipt. An order
    -- may cancel travel, but must not discard a committed interaction.
    if self.orderChanged and self.flight and m.pending and not danger and not control.veto
        and m.phase~="travel" and m.pending.ok==nil and not self.flight.containerReady
        and actor.sg:HasStateTag("busy") and GetTime()<m.pending.deadline then return end
    if self.orderChanged and self.flight and m.current and m.current.id=="player_order" and m.phase=="travel"
        and m.pending.ok==nil and TheWorld.components.wicker_survivor.playerOrder and TheWorld.components.wicker_survivor.playerOrder.cancel then
        m:Finish("interrupted","issuer recalled order",Observation.Snapshot(actor,home))
        self:StopMovement()
    end
    if self.orderChanged and self.flight and m.current and m.pending.ok==nil and danger~="ghost" and
        (TheWorld.components.wicker_survivor.moveOrder or m.current.id=="force_move") then
        m:Finish("interrupted","move order changed",Observation.Snapshot(actor,home))
        self:StopMovement()
    end
    self.orderChanged=nil
    self.previousPhase=TheWorld.state.phase
    if self.governor and not self.governor:ShouldDeliberate(self,danger or raid or control.veto or control.remedies,drives) then return end
    self.passRan,self.smokeSeen=true,nil
    control.encounter=encounter
    local s,now=Observation.Build(self,home,danger,threat,raid,control)
    self.snapshot=now
    local model=TheWorld.components.wicker_experience
    local ranked,byID,rejected=Planning.Rank(self,s,now,model)
    self:UpdateStep(byID,now)
    if self.flight and m.pending and m.pending.ok~=nil and not danger then return end
    local plan=Planning.Sequence(self,s,now,ranked,byID)
    local eligible,readiness,observedGoal=plan.eligible,plan.readiness,plan.observedGoal
    local directed,chore=plan.directed,plan.chore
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
        and not Tasks.DangerExempt(m.current.id,s) then
        local action=self.flight and self.flight.action
        if (danger=="pursuit" and m.current.id=="survive_brightshade"
            or danger=="brightshade" and m.current.id=="survive_pursuit")
            and require("wicker_retreat").Covers(actor,action,threat) then return end
        if danger=="pursuit" and action and action.target then
            -- robot/tasks `pursuitGuard`: back off a contested target, or give it up.
            local guard=Tasks.PursuitGuard(m.current.id,action)
            if guard=="watch" then
                require("wicker_stock").Guard(self.house,action.target,Tasks.PursuitDrop(m.current.id,action) and "drop" or "watch")
            elseif guard=="drop" then
                self.house:failed(action.target)
            end
        end
        m:Finish("interrupted",danger,now)
        self:StopMovement()
    elseif self.flight and m.current and Decision.Preempt(m.current,best,m.phase,self.flight.action,s,self.house,m.pending)
        and m:MayInterrupt(best.id,readiness(best),best.priority) then
        print(string.format("[Wickerbot] DECIDE preempt %s from=%s priority=%s reason=%s",best.id,m.current.id,tostring(best.priority),tostring(best.reason)))
        m:Preempt(best,byID[m.current.id],now,function(o) return signature(o,s,nil,self.house) end)
        self:StopMovement()
    elseif self.flight and m.current and m.current.id=="flingomatic"
        and require("wicker_flingomatic").Overtakes(s.flingomatic,self.flight.action) then
        m:Finish("interrupted","smoke before the machine",now)
        self:StopMovement()
    end
    if self.flight then self:CommitTransfer(); return end
    if actor:GetBufferedAction() or actor.sg:HasStateTag("busy") then return end
    if danger~="ghost" and (actor.components.health:IsDead() or not actor.components.playercontroller:IsEnabled()
        or actor.components.playercontroller:IsBusy()) then return end
    if danger~="ghost" and require("wicker_unpin").Work(actor) then return end

    self.nextCrop=nil
    if m.current then
        local incumbent=byID[m.current.id]
        if not incumbent then
            -- robot/tasks `absent`: what a task waits for when it is not offered.
            local wait=not (m.current.chore and (directed or s.retreat or s.need))
                and Tasks.Absent(m.current.id,m.current,{s=s,house=self.house,
                    survivor=TheWorld.components.wicker_survivor,signature=signature})
            if m.current.chore and (directed or s.retreat or s.need) then
                m:Finish("interrupted","responding to a command or survival need",now)
            elseif wait then
                m:Park(wait.reason,wait.delay,wait.signal,wait.key,now)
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
    local checks=rejected and {}
    -- For a later STUCK report: this pass's options and what became of each.
    local seen={}
    self.lastPass={ranked=ranked,checks=seen,rejected=rejected,at=m.clock()}
    local function available(option)
        return m:Available(option.id,readiness(option))
    end
    for index,o in ipairs(ranked) do
        local key=readiness(o)
        local admitted,why=eligible(o)
        local ready=admitted and m:Available(o.id,key)
        if ready then
            local status=require("robot/schedule").Next(self.house,s,ranked,eligible,available,index)
            if status=="budget" then return end
            if status and status~="found" then ready,why=false,status end
            o=ranked[index]
        end
        seen[o]=ready and "tried" or (admitted and "backoff" or why or "ineligible")
        if checks then checks[o]=seen[o] end
        if ready then
            if (not m.current or m.current.id~=o.id) and self.lastDecided~=o.id then
                decideLine(o,"take")
                self.lastDecided=o.id
            end
            m:Consider(o,now)
            if checks then Recorder.Plan(s,now,ranked,rejected,checks,o) end
            local swing=self.swing
            if swing and not swing.ready and GetTime()<swing.at and Actuator.SameSwing(self,swing)
                and not (danger or s.retreat or s.raid or s.playerOrder and s.playerOrder.cancel) then
                return
            end
            Tasks.OnTake(m.current,o)
            self.house.awaitCraft=nil
            self.selectedOption=o
            self.house.transferReceipt=nil
            self.house.proposal,self.house.context,self.house.origin=o.proposal,s,o.origin
            self.house.resourceWorker=o.id
            Reasons.Open()
            local acted,reason,delay,signal=Dispatch.Run(self.house,o,s)
            Watch.Dispatched(self,o,acted,reason,signal,Reasons.Close())
            self.house.resourceWorker=nil
            if not acted and not self.flight and type(reason)=="string" and s.resourcePlanFacts then
                local target=type(o.target)=="table" and o.target or {}
                delay,signal=require("robot/resource_outcome").Dispatch(self.house,o.id,reason,target,delay,signal)
            end
            self.selectedOption=nil
            local proposal=self.house.proposal
            self.house.proposal,self.house.context,self.house.origin=nil,nil,nil
            if self.flight then return end
            local question=self.house.awaitCraft
            if question and not acted then
                question.waiters[o.id]=true
                -- The question blocks the recipe, never a search for light or
                -- other emergency work. Keep the worker's own wake signal.
                if not danger then
                    local retry=Tasks.Flag(o.id,"survivalSupplies") and (s.hearthDeadline and 1 or 4) or 60
                    m:Park("waiting for crafting permission",retry,"craft_permission",signature(o,s,"craft_permission",self.house),now)
                    return
                end
            end
            -- A worker can yield across ticks without a native action. Settle
            -- the choice before another task preempts it, without a receipt.
            if acted=="continue" then m:Commit() return end
            if acted=="completed" then
                m:Finish(acted,reason,now)
                return
            elseif acted=="failed" then
                local why=reason or "task failed"
                m:Finish("failed",why,now)
                m:Defer(o.id,signature(o,s,nil,self.house),delay or 4,why,40)
            elseif acted then
                -- An already opened container can complete its transfer in this tick.
                local receipt=self.house.transferReceipt
                local settled=Observation.Snapshot(actor,home)
                local changes=require("wicker_history").Changes(now,settled)
                -- Without a native container callback or an actual pack delta
                -- this was an internal worker transition, not an inventory win.
                if not receipt and not (changes and changes.items) then m:Commit() return end
                WorkTravel.Instant(model,actor,home,o)
                Perception.Bump()
                local primitive=require("robot/proposal")
                local bound=primitive.Submitted(s,o,proposal,receipt and "RUMMAGE" or "TRANSFER",
                    receipt and receipt.name,receipt and receipt.point,receipt and receipt.label)
                local token=m:BeginStep("TRANSFER",receipt and receipt.name,0,{proposal=bound})
                settled.stock=self.house:counts()
                settled.threat,settled.hounds=danger,s.hounds
                if bound then
                    bound.token=token
                    primitive.Result(model,bound,"confirmed",0,"instant transfer")
                    bound.settled=true
                end
                m:Confirm(true,"inventory or cooker changed",settled)
                if Tasks.TransferCompletes(o) then m:Finish("completed","surplus transferred",settled) end
                return
            else
                m:Park(reason or "no executable action",delay or (signal and 2 or o.tier==5 and 1 or 5),
                    signal,signature(o,s,signal,self.house),now)
                if Tasks.WakeOnPark(o.id,signal,{s=s,home=home}) then
                    self:WakeForDecision()
                    return
                end
            end
        end
    end
    if checks then Recorder.Plan(s,now,ranked,rejected,checks) end
    m:Wait(home~=nil,danger)
end

return Brain
