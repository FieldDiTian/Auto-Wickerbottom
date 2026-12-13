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

function Machine:Wait(hasHome)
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
    if option.subject and self.subjects[id] and self.subjects[id]~=option.subject then
        if self.current and self.current.id==id then
            self:Finish("retired","previous target replaced",snapshot)
        elseif self.paused[id] then
            self.emit("retired",self.paused[id],"previous target replaced",snapshot)
            self.paused[id]=nil
        end
        self.blocked[id],self.retries[id],self.stalls[id]=nil,nil,nil
    end
    self.subjects[id]=option.subject
    if self.momentum and self.momentum.id~=id then self.momentum=nil end
    if self.current and self.current.id==option.id then
        if option.binding then self.current.binding=option.binding end
        self.current.reason,self.current.tier,self.current.priority=option.reason,option.tier,option.priority
        return
    end
    assert(not self.current and not self.pending)
    local record=self.paused[option.id]
    self.paused[option.id]=nil
    if record and record.start and option.tier<5 and
        (record.start.homeX~=snapshot.homeX or record.start.homeZ~=snapshot.homeZ) then
        self.emit("retired",record,"home anchor changed",snapshot)
        record=nil
        self.retries[id]=nil
    end
    if not record then
        self.taskSequence=self.taskSequence+1
        self.current={id=option.id,run=self.taskSequence,goal=option.goal,start=snapshot,confirmed=0,
            estimateKey=option.estimateKey,intent=History.Intent(option)}
    else
        self.current=record
    end
    self.current.binding=option.binding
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
    if (event=="interrupted" or event=="failed") and current.inProgress then
        self.retries[current.id]=current.inProgress
    elseif event=="completed" or event=="retired" then
        self.retries[current.id]=nil
        self.blocked[current.id]=nil
    end
    if event=="failed" then noteStall(self,current,reason)
    elseif event=="completed" or event=="retired" then self.stalls[current.id]=nil end
    -- One-trip rule: remember a chore that just got real work done, so the
    -- next decision can carry on with the same work nearby.
    if (event=="completed" or event=="retired") and current.confirmed>0 then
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

function Machine:Reconcile(candidates, snapshot, stillRelevant, observedGoal, suspended)
    -- A failed attempt with no confirmed step may have no paused record.
    -- Drop retry state as soon as a new concrete subject is offered, before
    -- Available can exclude it. Preserve per-kind stalls for unbound tasks.
    for id,option in pairs(candidates) do
        if option.subject and self.subjects[id] and option.subject~=self.subjects[id] then
            self.stalls[id],self.blocked[id],self.retries[id]=nil,nil,nil
        end
    end
    for id,record in pairs(self.paused) do
        local candidate=candidates[id]
        local replaced=candidate and self.subjects[id] and candidate.subject and self.subjects[id]~=candidate.subject
        if not (suspended and suspended(record)) and (replaced or not candidate and not (stillRelevant and stillRelevant(id,record))) then
            self.paused[id],self.blocked[id],self.subjects[id],self.retries[id],self.stalls[id]=nil,nil,nil,nil,nil
            local reason=observedGoal and observedGoal(id,record,replaced)
            self.emit(reason and "completed" or "retired",record,reason or (replaced and "previous target replaced" or "goal no longer observed"),snapshot)
        end
    end
end

function Machine:BeginStep(name, target, distance, trace)
    assert(self.current and not self.pending)
    announceChoice(self,true)
    if self.current.priority==0 and not self:Chore() then self.current.chore=true end
    if self.waitProbe then
        self.emit("resumed",self.current,self.waitProbe.reason,self.probeObservation)
        self.waitProbe,self.probeObservation=nil,nil
    end
    self.serial=self.serial+1
    local now=self.clock()
    self.pending={token=self.serial, name=name, target=target, best=distance,
        progressTime=now, started=now, deadline=now+math.max(25, (distance or 0)*2+15)}
    if self.current.tier<5 then self.mode="executing" end
    self.phase=distance and distance>2 and "travel" or "interact"
    self.current.attempts=(self.current.attempts or 0)+1
    local step={action=name,target=target,trace=trace}
    local prior=self.retries[self.current.id]
    if prior and prior.action==name and prior.target==target and prior.trace and trace and prior.trace.item==trace.item then
        local sameEntity=trace.guid and trace.guid==prior.trace.guid
        local samePoint=not trace.guid and trace.x and prior.trace.x==trace.x and prior.trace.z==trace.z
        step.retry=sameEntity or samePoint or nil
    end
    self.current.inProgress=step
    return self.serial
end

function Machine:Result(token, ok, reason)
    local p=self.pending
    if p and p.token==token and p.ok==nil then
        p.ok,p.reason,p.reportedPhase=ok,reason,self.phase
        self.phase="confirm"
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
        self.retries[record.id]=nil
        self.blocked[record.id]=nil
        self.stuck[record.id]=nil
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
function Machine:Defer(id, signature, delay, reason, cap)
    local old=self.blocked[id]
    local seconds=delay
    if cap and old and old.signature==signature and old.reason==reason and old.delay then
        seconds=math.max(delay,math.min(old.delay*2,cap))
    end
    self.blocked[id]={signature=signature,reason=reason,delay=seconds,untilTime=self.clock()+seconds}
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
    noteStuck(self,record)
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

function Machine:MayInterrupt(id,signature)
    local previous=self.blocked[id]
    return not previous or previous.signature~=signature
end

function Machine:Available(id, signature)
    local st=self.stalls[id]
    if st and st.hold and self.clock()<st.hold then return false end
    local b=self.blocked[id]
    return not b or b.signature~=signature or self.clock()>=b.untilTime
end

return Machine
