local BookShelf=require("wicker_book_shelf")
-- The stock user-session serializer skips players without a network user ID.
-- Store their stock player record in the same snapshot as the pots and chests.
local History=require("wicker_history")
local Move=require("wicker_move_state")
local Fauna=require("wicker_fauna_claims")
local PigVillage=require("wicker_pig_village")
local Meals=require("wicker_meals")
local Machine=require("wicker_task_state")
local Survivor = Class(function(self, inst)
    self.inst = inst
    self.history = {}
    self.incidents = {}
    self.preferredDishes = {}
    self.playerDishes = {}
end)

local function logIncident(entry)
    if entry.kind=="death" and entry.entity=="wickerbottom" then
        require("wicker_recorder").Death(entry)
    end
    print(string.format("[Wickerbot] INCIDENT %s entity=%s cause=%s source=%s stimulus=%s day=%d phase=%s at=%.1f,%.1f task=%s action=%s",
        entry.kind,entry.entity,tostring(entry.cause),entry.source or "-",entry.stimulus or "-",entry.day,tostring(entry.phase),
        entry.x,entry.z,entry.task or "-",entry.action or "-"))
end

function Survivor:RecordIncident(kind,entity,cause,source)
    local pos=entity:GetPosition()
    local status=self:GetStatus()
    local entry={kind=kind,entity=entity.prefab,cause=cause,source=source and source.prefab,
        day=self.inst.state.cycles+1,phase=self.inst.state.phase,x=pos.x,z=pos.z,task=status.task,action=status.action}
    if #self.incidents>=32 then table.remove(self.incidents,1) end
    self.incidents[#self.incidents+1]=entry
    if kind=="death" and (cause==nil or cause=="NIL") then
        -- Combat raises entity_death before its attacked event. For a Grue
        -- strike the native cause can be "NIL" while its stimulus is "darkness".
        self.pendingDeath=entry
        self.inst:DoTaskInTime(0,function()
            if self.pendingDeath==entry then self.pendingDeath=nil end
            logIncident(entry)
        end)
    else logIncident(entry) end
end

function Survivor:Record(event,task,reason,observation)
    if not observation and event=="interrupted" and reason=="world_reload" then
        observation={day=TheWorld.state.cycles,time=TheWorld.state.time}
    end
    if task.id=="scout_pig_king" and (event=="failed" or event=="interrupted") then
        require("wicker_trade_search").Interrupt(self,reason)
    end
    local trace=task.inProgress and task.inProgress.trace
    if event=="interrupted" and trace and trace.proposal and not trace.proposal.settled then
        require("robot/proposal").Result(self.inst.components.wicker_experience,trace.proposal,event,nil,reason)
    end
    if require("robot/resource_outcome").Measured(event,task) then
        History.Task(self.inst.components.wicker_experience,event,task,reason,observation)
        require("robot/learning").TaskOutcome(task.id,event)
    else
        task.disrupted=true
    end
    Meals.Task(self,event,task,reason)
    if self.pastures and self.pastures.trip and task.id=="resources" and (event=="failed" or event=="interrupted") then
        self.pastures.trip.interrupted=true
    end
    if self.exchange and (self.exchange.id==task.id or self.exchange.forGold and task.id=="gold_trade") and (event=="failed" or event=="interrupted") then
        local changeRoute=self.exchange.id=="gold_trade" and
            require("wicker_trade_routes").Interrupted(self,task,event,reason,observation)
        self.exchange.disrupted=true
        if self.exchange.phase=="outbound" and event=="failed" and not changeRoute then self.exchange.cancelCause=reason end
        if event=="interrupted" and reason~="world_reload" and self.exchange.phase=="offering" and self.actor then
            local _,carried=self.actor.components.inventory:Has(self.exchange.input,1)
            if carried>=self.exchange.beforeInput then self.exchange=nil end
        end
    end
    local entry={event=event, origin=task.origin, checkpoint=task.confirmed, task=task.id,run=task.run,goal=task.goal, reason=reason, confirmed=task.confirmed,
        tier=task.tier, eta=task.eta, cost=task.cost,attempts=task.attempts,at=observation}
    if task.start and observation then
        entry.elapsed=((entry.at.day-task.start.day)+(entry.at.time-task.start.time))*TUNING.TOTAL_DAY_TIME
    end
    local m=self.machine
    if m and event=="interrupted" then m.interruptedBy=reason end
    -- What the actuator or the worker's checks added about this event. Kept
    -- out of the saved history and of the reason other modules compare.
    -- Taking a task up again says nothing about why it stops: the note stays
    -- for the event that ends this look at it.
    local taking=event=="resumed" or event=="selected"
    local detail=m and not taking and m.detail or nil
    if m and not taking then m.detail=nil end
    if detail and detail.run~=task.run then detail=nil end
    local step=event=="step" and task.last or task.inProgress
    if step then
        entry.action,entry.target,entry.trace,entry.retry=step.action,step.target,step.trace,step.retry
        entry.actionSeconds=step.seconds
    end
    if event=="completed" or event=="failed" or event=="interrupted" then
        entry.changes=History.Changes(task.start,observation)
    end
    if event=="selected" or event=="completed" or event=="failed" or event=="interrupted" then entry.intent=task.intent end
    if #self.history>=128 then table.remove(self.history,1) end
    table.insert(self.history,entry)
    require("wicker_recorder").Task(entry,detail)
    print(string.format("[Wickerbot] TASK %s %s cause=%s confirmed=%d action=%s run=%s target=%s day=%s%s",
        task.id,event,tostring(reason),task.confirmed or 0,entry.action or "-",tostring(task.run or "-"),
        tostring(entry.target or "-"),tostring(observation and observation.day and observation.day+1 or "-"),require("wicker_stuck").Suffix(detail)))
    require("wicker_feedback").Task(self,event,task,reason,detail and detail.text)
end

function Survivor:GetStatus()
    local m=self.machine
    local task=m and m.current
    return {state=m and m.mode or "recovering",phase=m and m.phase or "observe",
        task=task and task.id,goal=task and task.goal,reason=task and task.reason,
        confirmed=task and task.confirmed,lastStep=task and task.last and task.last.action,
        waiting=m and m:WaitingFor(),action=m and m.pending and m.pending.name,
        target=m and m.pending and m.pending.target}
end

-- A later ritual creates a new native player with a fresh inventory. Keep
-- world knowledge, history and monotonic order IDs; discard the old player's
-- interruptions, personal claims and pending action receipts on both shards.
function Survivor:ForgetResident()
    Move.Replace(self,nil)
    self.offline,self.swap=nil,nil
    if self.playerOrder or self.orderQueue and #self.orderQueue>0 or self.commitment and #self.commitment.waiting>0 then self.lastPlayerOrder="指令因遣散结束 / Order ended on dismissal" end
    self.orderQueue=nil
    if self.commitment then require("wicker_commitment_live").Unbind(self.commitment) end
    self.commitment=nil
    self.actor,self.machine,self.taskState,self.record=nil,nil,nil,nil
    self.worldEntities,self.pendingRefs,self.subjectsResolved,self.playerOrder,self.standby,self.follow=nil,nil,nil,nil,nil,nil
    self.reading,self.bookLoans,self.savedBookLoans,self.bookHarvest=nil,nil,nil,nil
    self.retreat,self.exchange,self.surfaceBulbs,self.saltTransfer,self.stonePantry=nil,nil,nil,nil,nil
    self.meals,self.pendingDeath,self.timberSites=nil,nil,nil
    self.fauna,self.savedFauna,self.savedFaunaHeld,self.pigWaits,self.savedPigWaits=nil,nil,nil,nil,nil
    self.savedPigVillage=nil
    if self.pigVillage then self.pigVillage.trip=nil end
    if self.pastures then self.pastures.trip=nil end
    if self.kingSurvey then self.kingSurvey.trip=nil end
end

function Survivor:OnSave()
    -- The debug log is written with every world save.
    require("wicker_debug_log").Flush()
    local record, refs = self.record, self.pendingRefs
    if self.actor and self.actor:IsValid() then record,refs=self.actor:GetSaveRecord() end
    local tasks=self.machine and self.machine:Save() or self.taskState
    local combined={}
    for _,id in ipairs(refs or {}) do combined[#combined+1]=id end
    for _,id in ipairs(Meals.Refs(self) or {}) do combined[#combined+1]=id end
    for _,id in ipairs(Machine.Refs(tasks)) do combined[#combined+1]=id end
    local fauna,faunaRefs=Fauna.Save(self)
    for _,id in ipairs(faunaRefs) do combined[#combined+1]=id end
    local pigs,pigRefs=require("wicker_resources").SavePigWaits(self)
    for _,id in ipairs(pigRefs) do combined[#combined+1]=id end
    local village,villageRefs=PigVillage.Save(self)
    for _,id in ipairs(villageRefs or {}) do combined[#combined+1]=id end
    return {atlas=self.atlas,packDown=require("wicker_backpack").Save(self),swap=self.swap,offline=self.offline,moveOrder=Move.Intent(self.moveOrder),standby=self.standby,follow=self.follow,preferredDishes=self.preferredDishes,playerDishes=self.playerDishes,playerPins=self.playerPins,playerOrder=self.playerOrder,orderQueue=self.orderQueue,robot=self.robot,playerOrderSerial=self.playerOrderSerial,lastPlayerOrder=self.lastPlayerOrder,
        craftPermissions=self.craftPermissions,craftSerial=self.craftSerial,
        player=record,references=refs,history=self.history,incidents=self.incidents,reading=self.reading,
        timberSites=self.timberSites,bookLoans=BookShelf.Save(self),bookHarvest=self.bookHarvest,bookHarvestSerial=self.bookHarvestSerial,saltTransfer=self.saltTransfer,stonePantry=self.stonePantry,
        meals=self.meals,retreat=self.retreat,pastures=self.pastures,bulbPatches=self.bulbPatches,surfaceBulbs=self.surfaceBulbs,
        bulbPortals=self.bulbPortals,lastBulbTrip=self.lastBulbTrip,lastBeefaloCare=self.lastBeefaloCare,
        exchange=self.exchange,exchangeRetry=self.exchangeRetry,lastExchange=self.lastExchange,pigKing=self.pigKing,kingSurvey=self.kingSurvey,
        tradeRoads=self.tradeRoads,huntResult=self.huntResult,commitment=self.commitment,lastCommitment=self.lastCommitment,missionEvents=self.missionEvents,
        taskState=tasks,pigWaits=pigs,pigVillage=village,fauna=fauna},combined
end

function Survivor:OnLoad(data)
    self.atlas=data and data.atlas
    self.craftPermissions=data and data.craftPermissions
    self.craftSerial=data and data.craftSerial
    self.offline=data and data.offline
    self.swap=data and data.swap
    self.packDown=data and data.packDown
    Move.Replace(self,Move.Intent(data and data.moveOrder))
    self.preferredDishes=data and data.preferredDishes or {}
    self.playerDishes=data and data.playerDishes or {}
    self.playerPins=data and data.playerPins
    self.playerOrder=data and data.playerOrder
    self.standby=data and data.standby
    self.follow=data and data.follow
    if self.standby then self.standby.arrived=nil end
    self.orderQueue=data and data.orderQueue or {}
    -- A boss commitment is re-observed from its saved stage (E01).
    self.commitment=require("robot/commitment").Load(data and data.commitment)
    self.lastCommitment=data and data.lastCommitment
    self.missionEvents=data and data.missionEvents
    self.robot=data and data.robot
    require("wicker_order_queue").Restore(self)
    self.playerOrderSerial=data and data.playerOrderSerial
    self.lastPlayerOrder=data and data.lastPlayerOrder
    self.history = data and data.history or {}
    self.incidents = data and data.incidents or {}
    BookShelf.Load(self,data and data.bookLoans)
    self.reading = data and data.reading
    self.saltTransfer=data and data.saltTransfer
    self.stonePantry=data and data.stonePantry
    self.timberSites=data and data.timberSites
    self.bookHarvest=data and data.bookHarvest
    self.bookHarvestSerial=data and data.bookHarvestSerial
    self.meals = data and data.meals
    self.lastBeefaloCare=data and data.lastBeefaloCare
    self.retreat = data and data.retreat
    self.pastures = data and data.pastures
    self.bulbPatches=data and data.bulbPatches
    self.surfaceBulbs=data and data.surfaceBulbs
    self.bulbPortals=data and data.bulbPortals
    self.lastBulbTrip=data and data.lastBulbTrip
    self.savedFauna=data and data.fauna
    self.savedPigWaits=data and data.pigWaits
    self.savedPigVillage=data and data.pigVillage
    if self.pastures and self.pastures.trip then self.pastures.trip.interrupted=true end
    self.exchange = data and data.exchange
    if self.exchange then self.exchange.disrupted,self.exchange.leg=true,nil end
    self.tradeRoads=data and data.tradeRoads
    self.huntResult=data and data.huntResult
    self.pigKing = data and data.pigKing
    self.kingSurvey = data and data.kingSurvey
    if self.kingSurvey and self.kingSurvey.trip then require("wicker_trade_search").Interrupt(self,"world_reload") end
    self.exchangeRetry = data and data.exchangeRetry
    self.lastExchange = data and data.lastExchange
    self.taskState = data and data.taskState
    self.subjectsResolved=nil
    self.record = data and data.player
    self.pendingRefs = data and data.references
end

function Survivor:LoadPostPass(entities)
    Fauna.Restore(self,self.savedFauna,entities)
    self.savedFauna=nil
    require("wicker_resources").RestorePigWaits(self,self.savedPigWaits,entities)
    self.savedPigWaits=nil
    PigVillage.Restore(self,self.savedPigVillage,entities)
    self.savedPigVillage=nil
    Meals.Restore(self,entities)
    Machine.RestoreSubjects(self.taskState,entities)
    self.subjectsResolved=true
    if self.record then self.worldEntities = entities end
end

function Survivor:Attach(actor)
    self.actor = actor
    actor:ListenForEvent("entity_death",function(_,data)
        if data and data.inst==actor then self:RecordIncident("death",actor,data.cause,data.afflicter) end
    end,self.inst)
    actor:ListenForEvent("attacked",function(_,data)
        if self.pendingDeath and data and data.damageresolved and data.damageresolved>0 then
            self.pendingDeath.stimulus=data.stimuli
            self.pendingDeath=nil
        end
    end)
    local record = self.record
    if not record then return false end
    local loaded = setmetatable({}, {__index=self.worldEntities})
    local x, y, z = record.x, record.y or 0, record.z
    local manager = self.inst.components.walkableplatformmanager
    local platform = manager and record.puid and manager:GetPlatformWithUID(record.puid)
    if platform then
        x, y, z = platform.entity:LocalToWorldSpace(record.rx or 0, record.ry or 0, record.rz or 0)
    end
    actor.Transform:SetPosition(x, y, z)
    actor:SetPersistData(record.data, loaded)
    for _, child in pairs(loaded) do child.entity:LoadPostPass(loaded, child.data) end
    actor:LoadPostPass(loaded, record.data)
    BookShelf.Attach(self,actor)
    Fauna.Attach(self,actor)
    self.inst.components.playerspawner:SpawnAtLocation(self.inst, actor, x, y, z, true)
    self.record, self.worldEntities, self.pendingRefs = nil, nil, nil
    return true
end

return Survivor
