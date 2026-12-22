-- When is she stuck? Pure bookkeeping over what already happened: the last
-- attempts, and three rules read from them. No entities, no world access.
-- The caller supplies the clock; wicker_stuck gathers the facts and reports.
local Stuck={
    ATTEMPTS=10,        -- attempts kept
    REPEAT=4,           -- same action, same target, failed this often
    REPEAT_WINDOW=300,  -- seconds a run of failures may span
    SWITCHES=4,         -- changes of mind between two tasks, no step confirmed
    SWITCH_WINDOW=240,
    SWITCH_MIN=60,      -- a few quick looks between two tasks are not a loop
    IDLE=180,           -- working seconds without one confirmed step
    AWAIT=480,          -- an expected game event excuses the wait this long
    GAP=5,              -- a longer silence between looks is not counted
    COOLDOWN=300,       -- the same case again; doubles each time
    COOLDOWN_MAX=2400,
    SPACING=60,         -- between any two alarms
    FAILURES=24,        -- distinct failing actions remembered
    CASES=24,           -- distinct reported cases remembered
}
Stuck.__index=Stuck

function Stuck.New()
    return setmetatable({attempts={},failures={},takes={},cases={},idle=0,awaiting=0,serial=0},Stuck)
end

-- Tables stay bounded in a session of any length: drop the oldest entry.
local function trim(rows,limit)
    local n,oldest=0,nil
    for k,r in pairs(rows) do
        n=n+1
        if not oldest or r.at<rows[oldest].at then oldest=k end
    end
    if n>limit then rows[oldest]=nil end
end

local function key(a)
    return table.concat({tostring(a.task),tostring(a.action),tostring(a.target or "-")},"/")
end

-- a: {task,action,target,...,result="confirmed"|"failed"|"interrupted",
--     combat=true for a re-aimed fight step}
function Stuck:Attempt(a,now)
    self.serial=self.serial+1
    a.n,a.at=self.serial,now
    self.attempts[#self.attempts+1]=a
    while #self.attempts>Stuck.ATTEMPTS do table.remove(self.attempts,1) end
    local id=key(a)
    if a.result=="confirmed" then
        self.failures[id]=nil
        self:Progress(now)
    elseif a.result=="failed" and not a.combat then
        local f=self.failures[id]
        if not f or now-f.first>Stuck.REPEAT_WINDOW then
            f={first=now,n=0,task=a.task,action=a.action,target=a.target}
            self.failures[id]=f
        end
        f.n,f.at,f.reason,f.detail=f.n+1,now,a.reason,a.detail
        trim(self.failures,Stuck.FAILURES)
    end
end

-- A confirmed step: whatever she was undecided about, she is moving again.
function Stuck:Progress(now)
    self.progress,self.idle,self.awaiting,self.takes=now,0,0,{}
end

-- She took up a task. Only changes of mind count.
function Stuck:Take(id,now)
    local last=self.takes[#self.takes]
    if last and last.id==id then return end
    -- When this turning between the same two began, however fast it goes.
    local before=self.takes[#self.takes-1]
    if not (before and before.id==id) then self.turning=last and last.at or now end
    self.takes[#self.takes+1]={id=id,at=now}
    while #self.takes>Stuck.SWITCHES+1 do table.remove(self.takes,1) end
end

local function alternating(self,now)
    local t=self.takes
    if #t<=Stuck.SWITCHES or now-t[1].at>Stuck.SWITCH_WINDOW then return end
    local since=math.min(self.turning or t[1].at,t[1].at)
    if now-since<Stuck.SWITCH_MIN then return end
    for i=3,#t do if t[i].id~=t[i-2].id then return end end
    return {rule="alternating",case="alternating/"..(t[1].id<t[2].id and t[1].id.."/"..t[2].id or t[2].id.."/"..t[1].id),
        task=t[#t].id,other=t[#t-1].id,count=#t-1,seconds=now-since}
end

local function repeated(self,now)
    local worst
    for id,f in pairs(self.failures) do
        if now-f.at>Stuck.REPEAT_WINDOW then self.failures[id]=nil
        elseif f.n>=Stuck.REPEAT and (not worst or f.at>worst.at) then worst=f end
    end
    if not worst then return end
    return {rule="repeat_failure",case="repeat_failure/"..key(worst),task=worst.task,action=worst.action,target=worst.target,
        count=worst.n,seconds=now-worst.first,reason=worst.reason,detail=worst.detail},worst
end

-- state: what she is doing at this look.
--   "hold"   told or bound to wait: stand-by, follow, a night light, a ghost
--            awaiting revival. Not counted; only repeated failures report.
--   "idle"   nothing to do at all.
--   "await"  a named game event is due (a pot, a spell, a trader).
--   "moving" a walk that is getting closer: neither lost time nor progress.
--   "work"   everything else.
-- Returns the case to report, if any. Each case is rate limited.
function Stuck:Look(now,state)
    local dt=self.looked and math.min(Stuck.GAP,math.max(0,now-self.looked)) or 0
    self.looked=now
    if state=="hold" or state=="idle" then
        -- Time spent as told is not time lost, and a change of mind while
        -- she waits is not indecision.
        self.idle,self.awaiting,self.takes=0,0,{}
        if state=="idle" then return end
    elseif state=="moving" then dt=0
    elseif state=="await" and self.awaiting<Stuck.AWAIT then self.awaiting=self.awaiting+dt
    else self.idle=self.idle+dt end
    if self.alarmed and now-self.alarmed<Stuck.SPACING then return end
    local function due(row)
        local c=row and self.cases[row.case]
        return row and not (c and now<c.untilTime) and row or nil
    end
    -- A walk that keeps failing is a fault even on the way to a post. A case
    -- already reported must not hide another one.
    local found,failure=repeated(self,now)
    found=due(found)
    if not found then
        failure=nil
        found=state~="hold" and due(alternating(self,now)) or nil
    end
    -- Someone on her way is given the chance to arrive.
    if not found and state~="moving" and self.idle>=Stuck.IDLE then
        found=due({rule="no_progress",case="no_progress",seconds=self.idle,since=self.progress})
    end
    if not found then return end
    local c=self.cases[found.case]
    local wait=c and now-c.untilTime<Stuck.COOLDOWN_MAX and math.min(Stuck.COOLDOWN_MAX,c.wait*2) or Stuck.COOLDOWN
    self.cases[found.case]={at=now,wait=wait,untilTime=now+wait}
    trim(self.cases,Stuck.CASES)
    self.alarmed,found.at=now,now
    if failure then self.failures[key(failure)]=nil end
    if found.rule=="alternating" then self.takes={} end
    if found.rule=="no_progress" then self.idle=0 end
    return found
end

return Stuck
