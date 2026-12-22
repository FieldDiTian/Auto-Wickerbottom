local History = require("wicker_history")
local Decision = require("wicker_decision")
local Tasks = require("robot/tasks")
local Survival = require("wicker_survival")
local Retreat = require("wicker_retreat")
local Resources = require("wicker_resources")
local WorkTravel = require("wicker_work_travel")
local Learning = require("robot/learning")
local signature=require("robot/task_inputs")

local Planning={}

function Planning.Rank(self,s,now,model)
    local actor,m,home=self.actor,self.machine,s.home
    -- Scope reads the same commitment and mission stage as the survivor.
    local resident=TheWorld.components.wicker_survivor
    s.commitment,s.missionStage=resident.commitment,resident.missionStage
    s.fieldExpansion=resident.fieldExpansion
    s.settleTargets=resident.settleTargets
    s.strategyTargets,s.craftGoal=resident.strategyTargets,resident.craftGoal
    local scope=require("robot/goals").Scope(s)
    if self.house.searchScope~=scope then
        self.house.searches,self.house.searchScope={},scope
    end
    require("robot/maintenance").Survey(self.house,s)
    require("robot/production").Local(self.house,s)
    require("robot/husbandry").Survey(self.house,s)
    require("robot/exchange").Survey(self.house,s)
    require("robot/field").Survey(self.house,s)
    require("robot/reading").Survey(self.house,s)
    require("robot/worksite").Timber(self.house,s)
    require("robot/executive").Resources(self.house,s)
    local rejected=require("wicker_recorder").Enabled() and {} or nil
    local ranked=Decision.Rank(s,m.current and m.current.id,function(id,target,reason,default,tier)
        local extra=Tasks.EstimateFields(id,s) or {}
        local key=History.Key({id=id,target=target,preparation=extra.preparation,need=extra.need},now)
        if Tasks.Flag(id,"routeEstimate") and target and target.lane then
            -- Route planning already estimates the remaining leg from the
            -- actor's position. A completed task includes the whole return.
            return default,model:Predict(target.lane.key,"blocked",0),key,model:Predict(key,"lightUse",0)
        end
        local seconds=model:Predict(key,"seconds",default)
        local incumbent=m:Record(id)
        return History.Remaining(model,incumbent,key,seconds),Learning.FailureRisk(model,key,id,tier),key,model:Predict(key,"lightUse",0)
    end,function(option) return WorkTravel.Cost(model,actor,home,option,s.speed)+Learning.TravelPenalty(option) end,rejected)
    local byID={}
    self.house.tripFood=s.tripFood
    local bindContext={Resources=Resources}
    for _,entry in ipairs(ranked) do
        entry.proposal=Tasks.Proposal(s,entry.id)
        byID[entry.id]=entry
        -- Each task names its own subject and binding (robot/tasks `bind`).
        Tasks.Bind(entry,bindContext)
    end
    return ranked,byID,rejected
end

-- Reconcile only after the actuator has verified the preceding native step.
function Planning.Sequence(self,s,now,ranked,byID)
    local actor,m,home,danger=self.actor,self.machine,s.home,s.danger
    -- What the task rules in robot/tasks may read this pass.
    local c={s=s,actor=actor,house=self.house,home=home,byID=byID,
        survivor=TheWorld.components.wicker_survivor,Survival=Survival,Retreat=Retreat}
    local function observedGoal(id,task,replaced)
        if task.confirmed==0 or danger then return end
        return Tasks.Goal(id,task,c,replaced)
    end
    local directed=Tasks.Authority(s)
    if not danger then
        m:Reconcile(byID,now,function(id,record)
            return Tasks.Relevant(id,record,c)
        end,observedGoal,function(record)
            return record.chore and (directed or s.retreat or s.need)
        end)
    end
    local function readiness(option)
        local blocked,signal=m:Blocked(option.id)
        if blocked then return signature(option,s,signal,self.house) end
    end
    m:ReleaseStale()
    local chore=m:ReconcileChore(byID,not directed and not s.retreat,function(option)
        return Decision.Precedence(s,option)==0
    end)
    -- A committed chore holds the worker while it can take its next step,
    -- or while it watches for a specific game event (a pig eating, a pot
    -- finishing). Deferred after a failure, stalled, or not offered this
    -- tick, it never keeps other work waiting.
    local function holding()
        local held=m:Chore()
        local o=held and byID[held.id]
        if not o or not Decision.MayStart(s,o) then return nil end
        if m:Available(o.id,readiness(o)) then return held end
        if m:AwaitingSignal(o.id) then return held end
    end
    -- One-trip momentum applies only while no chore holds the worker.
    Decision.Sequence(s,ranked,chore,not holding() and m.momentum or nil,m.clock(),not directed and (m.current or chore) or nil)
    -- A blocked field still owns its order. Between retries only take
    -- single-step chores on a short safe path inside the same home.
    local function nearbyWhileWaiting(o)
        if not Tasks.Flag(o.id,"whileAccessBlocked") or not home or not s.playerOrder
            or s.playerOrder.cancel or s.moveOrder or s.commandVeto or s.danger or s.retreat
            or s.full or not TheWorld.state.isday then return false end
        local blocked,signal=m:Blocked("player_order")
        local order=byID.player_order
        if not blocked or signal~="home_access" or not order or m:Available(order.id,readiness(order)) then return false end
        local v=o.target and o.target.entity
        if not v or not v:IsValid() then return false end
        local from,to=actor:GetPosition(),v:GetPosition()
        local radius=require("wicker_home_range").StorageRadius
        return from:DistSq(to)<=6^2 and from:DistSq(home)<=radius^2 and to:DistSq(home)<=radius^2
            and not (s.tripClimate and s.tripClimate(6,o.target))
            and require("wicker_field_safety").SafeLeg(actor,from,to,false)
    end
    local function eligible(o)
        if not Decision.MayStart(s,o) then
            return nearbyWhileWaiting(o),s.commandVeto and "safety_veto" or directed and "guide_policy" or "local_observation"
        end
        if directed then return true end
        local held=holding()
        if o.priority<0 and held then return false,"held_chore" end
        if o.priority>0 or o.continues or not held then return true end
        -- The held chore itself always qualifies. A paused chore is kept
        -- while a need stands; under one with no remedy on offer (low
        -- sanity, no flower or cap in reach) its target was replaced
        -- meanwhile, its option no longer counted as continuing, and
        -- nothing else is its prerequisite, so she stood idle (E05 trial
        -- 2026-12-18: a third of the daylight).
        if o.id==held.id then return true end
        -- Keep only prerequisites of the committed autonomous chore.
        return Tasks.Prerequisite(s,o,held),"not_prerequisite"
    end
    return {eligible=eligible,readiness=readiness,observedGoal=observedGoal,directed=directed,chore=chore}
end

return Planning
