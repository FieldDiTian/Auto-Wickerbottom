-- Durable task progress consists of observations and confirmed steps. Native
-- BufferedActions, callbacks and entity pointers belong to this session only.
local Machine = {}
local History = require("wicker_history")
local Tasks = require("robot/tasks")
Machine.__index = Machine

local function visit(saved,fn)
    if not saved then return end
    if saved.current then fn(saved.current) end
    for _,task in pairs(saved.paused or {}) do fn(task) end
end

local function worldTarget(v,b)
    return v and v:IsValid() and v.persists and v.prefab==b.prefab and v.entity:GetParent()==nil
end

-- Numeric GUIDs are session-local. A pasture is the one location-based
-- resource task: its site key comes from the persisted pasture observations.
function Machine.Refs(saved)
    local refs,seen={},{}
    visit(saved,function(task)
        local guid=task.binding and task.binding.guid
        local v=guid and Ents[guid]
        if worldTarget(v,task.binding) and not seen[guid] then
            refs[#refs+1],seen[guid]=guid,true
        end
    end)
    return refs
end

function Machine.RestoreSubjects(saved,entities)
    visit(saved,function(task)
        local b=task.binding
        if b and b.guid then
            local ref=entities[b.guid]
            local v=ref and ref.entity
            if worldTarget(v,b) then b.guid=v.GUID
            else task.binding=nil end
        end
    end)
end

function Machine.new(clock, emit, saved, refsResolved)
    local self = setmetatable({clock=clock, emit=emit, mode="waiting_base", phase="observe",
        paused=saved and saved.paused or {}, blocked={}, subjects={}, retries={}, stalls={}, stuck={},serial=0,
        taskSequence=saved and saved.taskSequence or 0}, Machine)
    visit(saved,function(task)
        if not task.run then
            self.taskSequence=self.taskSequence+1
            task.run=self.taskSequence
        end
    end)
    if saved and saved.current then
        self.paused[saved.current.id] = saved.current
        if saved.current.priority==nil and (saved.current.attempts or saved.current.confirmed or 0)>0 then
            self.legacyCurrent=saved.current
        end
        self.mode="recovering"
        emit("interrupted", saved.current, "world_reload")
        saved.current.inProgress=nil
    end
    for id,task in pairs(self.paused) do
        task.inProgress=nil
        local b=task.binding
        if id=="farm" and b and b.site and not b.round then
            b.round=b.site
            if task.estimateKey then task.estimateKey=task.estimateKey:gsub("/plot/([^/]+)$","/field/%1") end
        end
        if b and b.site then self.subjects[id]=b.round or b.site
        elseif b and b.guid and refsResolved then
            self.subjects[id]=b.group and b.group.."/"..b.guid or b.guid
        elseif Tasks.BoundTarget(id) then
            self.paused[id]=nil
            emit("retired",task,"saved target could not be identified")
        end
    end
    return self
end

function Machine:Save()
    if self.choice then
        local choice=self.choice
        local paused={}
        for id,record in pairs(self.paused) do
            if id~=choice.old.id then paused[id]=record end
        end
        paused[choice.id]=choice.prior
        return {current=choice.old,paused=paused,taskSequence=self.taskSequence}
    end
    return {current=self.current, paused=self.paused,taskSequence=self.taskSequence}
end

-- The record, subject and transient timers have one lifetime. A retry of the
-- same subject keeps them, a different subject or home starts with none.
local function resetAttempts(self,id)
    self.blocked[id],self.retries[id],self.stalls[id],self.stuck[id]=nil,nil,nil,nil
end
local function forget(self,id)
    resetAttempts(self,id)
    if self.legacyCurrent and self.legacyCurrent.id==id then self.legacyCurrent=nil end
    self.paused[id],self.subjects[id]=nil,nil
end
local function retirePaused(self,id,snapshot,reason,goal)
    local record=self.paused[id]
    forget(self,id)
    if record then self.emit(goal and "completed" or "retired",record,goal or reason,snapshot) end
end
local function replaced(self,id,option)
    local subject=self.subjects[id]
    return subject and option.subject and subject~=option.subject
end

local function changedHome(record,snapshot,tier)
    local start=record and record.start
    return start and snapshot and (tier or record.tier or 0)<5
        and (start.homeX~=snapshot.homeX or start.homeZ~=snapshot.homeZ)
end

function Machine:Record(id)
    local record=self.current and self.current.id==id and self.current or self.paused[id]
    return record,self.subjects[id]
end

function Machine:HomeChanged(snapshot)
    return changedHome(self.current,snapshot)
end

function Machine:Current()
    return self.current
end

-- Tool ownership survives a speculative choice. Weather preparation can
-- also protect a paused tool until the same work resumes.
function Machine:OwnsTool(record,preparation)
    if not record then return false end
    if self.current==record then return true end
    if preparation then
        return (not self.current or self.current.id==preparation) and self.paused[record.id]==record
    end
    return self.choice and self.choice.old==record or false
end

function Machine:Chore()
    if self.current and self.current.chore then return self.current end
    for _,record in pairs(self.paused) do
        if record.chore then return record end
    end
end

function Machine:ReconcileChore(byID,autonomous,ordinary)
    local chore=self:Chore()
    -- Older saves recorded the active native action but had no commitment flag.
    local legacy=self.legacyCurrent
    if legacy and (chore or self.paused[legacy.id]~=legacy) then self.legacyCurrent=nil
    elseif legacy and byID[legacy.id] and autonomous then
        local option=byID[legacy.id]
        if ordinary(option) and self.subjects[legacy.id]==option.subject then
            legacy.chore=true
            chore=legacy
        end
        self.legacyCurrent=nil
    end
    return chore
end

-- Patience for a started chore that cannot go on. A parked or failed chore
-- keeps the worker for at most 40 s without a confirmed step; then its hold
-- is released so other chores can run. The paused record keeps its progress
-- and resumes when its inputs return. The clock is session-local, not saved.
Machine.PATIENCE=40
local function noteStuck(self,record)
    if not record.chore then return end
    local st=self.stuck[record.id]
    if not st or record.confirmed>st.confirmed then
        self.stuck[record.id]={at=self.clock(),confirmed=record.confirmed}
    end
end

function Machine:ReleaseStale()
    local now=self.clock()
    for id,record in pairs(self.paused) do
        local st=self.stuck[id]
        if record.chore and st and record.confirmed<=st.confirmed and now-st.at>=Machine.PATIENCE then
            record.chore=nil
            self.stuck[id]=nil
            print(string.format("[Wickerbot] TASK %s released cause=no progress for %ds: %s",
                id,Machine.PATIENCE,tostring(record.wait and record.wait.reason or "failed")))
        end
    end
end

function Machine:Wait(hasHome,danger)
    if danger then
        self.mode,self.phase=danger=="ghost" and "ghost" or "emergency","observe"
        return
    end
    self.mode, self.phase = hasHome and "safe_wait" or "waiting_base", "observe"
    for _,record in pairs(self.paused) do
        if record.wait then self.phase="await_result"; break end
    end
end

-- Between native actions an incumbent can keep its checkpoint while a higher
-- priority job checks its pot, route or inputs. Only an executable step takes
-- the actor away. Keep the incumbent serializable during synchronous callbacks.
function Machine:Consider(option,snapshot)
    if self.current and self.current.id~=option.id then
        assert(not self.pending and not self.choice)
        local old=self.current
        local prior=self.paused[option.id]
        if prior then
            local copy={}
            for k,v in pairs(prior) do copy[k]=v end
            prior=copy
        end
        self.choice={old=old,id=option.id,prior=prior,mode=self.mode,phase=self.phase,at=snapshot,
            cause=Tasks.InterruptCause(option)}
        self.paused[old.id]=old
        self.current=nil
    end
    self:Begin(option,snapshot)
end

local function announceChoice(self,working)
    local choice=self.choice
    if not choice then return end
    if working then
        self.emit("interrupted",choice.old,choice.cause,choice.at)
        self.choice=nil
    end
    if choice.event then self.emit(choice.event,self.current,self.current.reason,choice.at) end
end

local function keepIncumbent(self)
    local choice=self.choice
    if choice then
        self.paused[choice.old.id]=nil
        self.current,self.mode,self.phase=choice.old,choice.mode,choice.phase
        self.choice=nil
    end
end

function Machine:Begin(option, snapshot)
    local id=option.id
    if replaced(self,id,option) then
        if self.current and self.current.id==id then
            self:Finish("retired","previous target replaced",snapshot)
        else
            retirePaused(self,id,snapshot,"previous target replaced")
        end
    end
    local record=self.paused[id]
    if changedHome(record,snapshot,option.tier) then
        retirePaused(self,id,snapshot,"home anchor changed")
        record=nil
    end
    self.subjects[id]=option.subject
    if self.momentum and self.momentum.id~=id then self.momentum=nil end
    if self.current and self.current.id==option.id then
        if option.binding then self.current.binding=option.binding end
        self.current.origin=option.origin
        self.current.reason,self.current.tier,self.current.priority=option.reason,option.tier,option.priority
        return
    end
    assert(not self.current and not self.pending)
    self.paused[id]=nil
    if not record then
        self.taskSequence=self.taskSequence+1
        self.current={id=option.id,run=self.taskSequence,goal=option.goal,start=snapshot,confirmed=0,
            estimateKey=option.estimateKey,intent=History.Intent(option)}
    else
        self.current=record
    end
    self.current.binding=option.binding
    self.current.origin=option.origin
    -- Start of this turn at the task, for the commitment window.
    self.current.committedAt=self.clock and self.clock() or nil
    self.waitProbe=record and record.wait
    self.probeObservation=self.waitProbe and snapshot
    self.current.wait=nil
    self.current.reason,self.current.tier,self.current.priority=option.reason,option.tier,option.priority
    self.current.cost, self.current.eta = option.cost, option.eta
    self.mode = Tasks.Mode(option.id) or option.tier==5 and "emergency" or "preparing"
    self.phase="prepare"
    if not self.waitProbe then
        local event=record and "resumed" or "selected"
        if self.choice then self.choice.event=event
        else self.emit(event,self.current,option.reason,snapshot) end
    end
end

-- Livelock guard. A failed task normally backs off only until its observed
-- inputs change, but a failure that itself changes the inputs (a container
-- opened and closed) can then repeat every tick. Three failures of the same
-- task within 20 s without one confirmed step hold it for 5 s, doubling to a
-- minute. Survival reflexes and the forced move keep their own handling.
local STALL_WINDOW,STALL_LIMIT,STALL_FIRST,STALL_CAP=20,3,5,60
local exemptFromStall=Tasks.StallExempt
local function noteStall(self,record,reason)
    local id,now=record.id,self.clock()
    local st=self.stalls[id]
    if st and now-st.last<=STALL_WINDOW and record.confirmed<=st.confirmed then
        st.n=st.n+1
    else
        st={n=1}
        self.stalls[id]=st
    end
    st.last,st.confirmed=now,record.confirmed
    if st.n>=STALL_LIMIT and not exemptFromStall(id) then
        local hold=math.min(STALL_CAP,STALL_FIRST*2^(st.n-STALL_LIMIT))
        st.hold=now+hold
        print(string.format("[Wickerbot] TASK %s stalled cause=%s failures=%d hold=%.0fs",id,tostring(reason),st.n,hold))
    end
end

function Machine:Finish(event, reason, snapshot)
    local current=self.current
    if not current then return end
    announceChoice(self,false)
    -- StopMovement settles the attempt after Finish. A retired step needs
    -- its own reason too, and a task without a step cannot cancel one.
    self.interruptedBy=self.pending and reason or nil
    local done=event=="completed" or event=="retired"
    if done then
        forget(self,current.id)
    elseif (event=="interrupted" or event=="failed") and current.inProgress then
        self.retries[current.id]=current.inProgress
    end
    if event=="failed" then noteStall(self,current,reason) end
    -- One-trip rule: remember a chore that just got real work done, so the
    -- next decision can carry on with the same work nearby.
    if done and current.confirmed>0 then
        self.momentum={id=current.id,at=self.clock()}
    else
        self.momentum=nil
    end
    self.pending, self.current,self.waitProbe,self.probeObservation=nil,nil,nil,nil
    self.mode,self.phase="recovering","replan"
    if event=="interrupted" or (current.chore or current.confirmed>0) and (event=="failed" or event=="unavailable") then
        self.paused[current.id]=current
        if event=="failed" then noteStuck(self,current) end
    end
    self.emit(event,current,reason,snapshot)
    current.inProgress=nil
    keepIncumbent(self)
end

local function routine(o)
    return o and (o.priority or 0)<4 and o.tier<4 and not Tasks.Urgent(o) and not Tasks.StallExempt(o.id)
end

-- A live need can always take over. If the exact same native step was
-- restarted without progress and lost to the same need again, wait for
-- changed inputs or a bounded retry before sending her right back.
function Machine:Preempt(nextTask,offer,snapshot,inputs)
    local job=self.current
    local step=job.inProgress
    local cause=Tasks.InterruptCause(nextTask)
    if step and routine(job) and routine(offer) then
        local prior=self.retries[job.id]
        if step.retry and prior and prior.preemptor==nextTask.id and prior.cause==cause then
            self:Defer(job.id,inputs(offer),STALL_FIRST,cause,STALL_CAP)
            self.blocked[job.id].preempted=true
        end
        step.preemptor,step.cause=nextTask.id,cause
    end
    self:Finish("interrupted",cause,snapshot)
end

function Machine:Reconcile(candidates, snapshot, stillRelevant, observedGoal, suspended, scene)
    -- A failed attempt with no confirmed step may have no paused record.
    -- Drop retry state as soon as a new concrete subject is offered, before
    -- Available can exclude it. Preserve per-kind stalls for unbound tasks.
    for id,option in pairs(candidates) do
        local block=self.blocked[id]
        -- Reconciliation runs before Sequence has assigned priorities.
        if block and block.preempted and (not routine(option)
            or scene and Tasks.Precedence(scene,option)>=4) then self:Unblock(id) end
        if not self.paused[id] and replaced(self,id,option) then resetAttempts(self,id) end
    end
    for id,record in pairs(self.paused) do
        local candidate=candidates[id]
        local changed=candidate and replaced(self,id,candidate)
        if not (suspended and suspended(record)) then
            if candidate and changedHome(record,snapshot,candidate.tier) then
                retirePaused(self,id,snapshot,"home anchor changed")
            elseif changed or not candidate and not (stillRelevant and stillRelevant(id,record)) then
                local goal=observedGoal and observedGoal(id,record,changed)
                retirePaused(self,id,snapshot,changed and "previous target replaced" or "goal no longer observed",goal)
            end
        end
    end
end

-- A worker that acted without a native step (an internal transition) still
-- took over from the incumbent: settle the pending choice so the next
-- Consider starts clean.
function Machine:Commit()
    announceChoice(self,true)
end

function Machine:BeginStep(name, target, distance, trace, native)
    assert(self.current and not self.pending)
    announceChoice(self,true)
    if self.current.priority==0 and not self:Chore() then self.current.chore=true end
    if self.waitProbe then
        self.emit("resumed",self.current,self.waitProbe.reason,self.probeObservation)
        self.waitProbe,self.probeObservation=nil,nil
    end
    self.interruptedBy=nil
    self.serial=self.serial+1
    local now=self.clock()
    self.pending={token=self.serial,native=native, name=name, target=target, best=distance,
        progressTime=now, started=now, deadline=now+math.max(25, (distance or 0)*2+15)}
    if self.current.tier<5 then self.mode="executing" end
    self.phase=distance and distance>2 and "travel" or "interact"
    self.current.attempts=(self.current.attempts or 0)+1
    local step={action=name,target=target,trace=trace}
    local prior=self.retries[self.current.id]
    if prior and prior.action==name and prior.target==target and prior.trace and trace and prior.trace.item==trace.item then
        -- An equipped tool's GUID identifies the tool, not its destination.
        local sameEntity=not (trace.pointTarget or prior.trace.pointTarget) and trace.guid and trace.guid==prior.trace.guid
        local samePoint=(trace.pointTarget and prior.trace.pointTarget or not trace.guid and not prior.trace.guid)
            and trace.x and prior.trace.x==trace.x and prior.trace.z==trace.z
        step.retry=sameEntity or samePoint or nil
    end
    self.current.inProgress=step
    return self.serial
end

function Machine:Pending(token)
    local p=self.pending
    return p and p.token==token and p.ok==nil
end

function Machine:Result(token, ok, reason)
    if self:Pending(token) then
        local p=self.pending
        p.ok,p.reason,p.reportedPhase=ok,reason,self.phase
        self.phase="confirm"
        return true
    end
end

function Machine:Poll(valid, distance, interacting)
    local p=self.pending
    if not p then return end
    if p.ok~=nil then return p.ok and "confirm" or "failed", p.reason end
    if not valid then return "failed","target changed" end
    local now=self.clock()
    if distance and (not p.best or distance<p.best-.4) then p.best,p.progressTime=distance,now end
    if (interacting or distance and distance<=2) and self.phase=="travel" then
        self.phase,p.progressTime="interact",now
    end
    if now>=p.deadline or now-p.progressTime>=12 then return "failed","timeout" end
end

function Machine:Confirm(ok, reason, snapshot)
    local act=self.pending
    if not act then return end
    self.pending=nil
    if ok then
        local record=self.current
        self.phase="settle"
        local step=record.inProgress
        record.inProgress=nil
        resetAttempts(self,record.id)
        record.confirmed=record.confirmed+1
        record.last={action=act.name,target=act.target,at=snapshot,trace=step.trace,retry=step.retry,
            seconds=math.max(0,self.clock()-act.started)}
        self.emit("step",record,reason,snapshot)
    else
        self:Finish("failed",reason or "effect missing",snapshot)
    end
end

-- Back off only the task that failed and retry immediately if its relevant
-- observation changes. Other work and all emergency observations stay live.
function Machine:Defer(id, signature, delay, reason, cap, accessRestored, retryInput)
    local old=self.blocked[id]
    local seconds=delay
    if cap and old and old.signature==signature and old.reason==reason and old.delay then
        seconds=math.max(delay,math.min(old.delay*2,cap))
    end
    self.blocked[id]={signature=signature,reason=reason,delay=seconds,untilTime=self.clock()+seconds,accessRestored=accessRestored,retryInput=retryInput}
end

-- A pot, spell or trader can finish while another task is using the actor.
-- Save what is awaited, but keep the wall-clock deadline local to this session.
function Machine:Park(reason,delay,signal,signature,snapshot)
    assert(self.current and not self.pending)
    announceChoice(self,false)
    local record=self.current
    record.wait={reason=reason,signal=signal}
    self.current=nil
    self.paused[record.id]=record
    if Tasks.ReleaseOnPark(record.id,record) then
        record.chore,self.stuck[record.id]=nil,nil
    else
        noteStuck(self,record)
    end
    if signal then
        self.blocked[record.id]={signature=signature,signal=signal,untilTime=self.clock()+delay}
    else
        -- No executable action. Re-observe this task less often until its
        -- inputs change; an expected game event keeps its own polling period.
        self:Defer(record.id,signature,delay,reason,record.tier==5 and 4 or 40)
    end
    self.mode,self.phase="safe_wait","await_result"
    if not self.waitProbe or self.waitProbe.reason~=reason or self.waitProbe.signal~=signal then
        self.emit(signal and "waiting" or "unavailable",record,reason,snapshot)
    end
    self.waitProbe,self.probeObservation=nil,nil
    keepIncumbent(self)
end

-- The combat director invalidated a short-lived step. Keep the same task
-- and all confirmed work. The old token must no longer accept callbacks.
function Machine:ReplanStep(reason,snapshot)
    assert(self.current and self.pending)
    self.pending=nil
    self.phase="prepare"
    self.emit("replanned",self.current,reason,snapshot)
    self.current.inProgress=nil
end

function Machine:RetryStep(reason,delay,signal,signature,snapshot)
    assert(self.current and self.pending)
    self.retries[self.current.id]=self.current.inProgress
    self.pending,self.current.inProgress=nil,nil
    self:Park(reason,delay,signal,signature,snapshot)
end

function Machine:WaitingFor()
    local result={}
    for id,record in pairs(self.paused) do
        if record.wait then result[id]=record.wait.reason end
    end
    return result
end

function Machine:InputsChanged(id,signature)
    local previous=self.blocked[id]
    return not previous or previous.signature~=signature
end

function Machine:MayInterrupt(id,signature,priority)
    -- Temporary stock reservations can change a parked worker's inputs.
    -- Reconsider it between steps. Only an acute need can cut a step short.
    return not self.blocked[id] or (priority or 0)>=4 and self:InputsChanged(id,signature)
end

function Machine:NextRetry(now)
    local soonest
    local function include(t)
        if t and t>now and (not soonest or t<soonest) then soonest=t end
    end
    for _,b in pairs(self.blocked) do include(b.untilTime) end
    for _,st in pairs(self.stalls) do include(st.hold) end
    for _,st in pairs(self.stuck) do include(st.at+Machine.PATIENCE) end
    return soonest
end

function Machine:Blocked(id)
    local b=self.blocked[id]
    -- A failed prerequisite can have its own inputs without reserving a
    -- chore slot like a pot or other pending game event.
    return b~=nil,b and (b.signal or b.retryInput)
end

function Machine:Unblock(id)
    self.blocked[id]=nil
end

-- The event a parked task waits for has happened (an enemy's windup ends a
-- combat cooldown wait): release every task parked on that signal.
function Machine:Signal(signal)
    for id,b in pairs(self.blocked) do
        if b.signal==signal then self.blocked[id]=nil end
    end
end

local function stalled(self,id)
    local st=self.stalls[id]
    return st and st.hold and self.clock()<st.hold
end

function Machine:AwaitingSignal(id)
    local b=self.blocked[id]
    return b and b.signal and b.signal~="craft_permission" and not stalled(self,id)
end

function Machine:Available(id, signature)
    local b=self.blocked[id]
    if b and b.accessRestored and b.accessRestored() then
        self.blocked[id],self.stalls[id]=nil,nil
        return true
    end
    if stalled(self,id) then return false end
    return not b or b.signature~=signature or self.clock()>=b.untilTime
end

return Machine
