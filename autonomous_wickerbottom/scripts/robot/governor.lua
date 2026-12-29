-- Deliberation governor: decides when the full decision pass must run.
--
-- A full pass observes the whole home (farm tiles, pots, chests, books, pens)
-- and ranks every chore. Profiling an idle test home showed it costing about
-- two million Lua instructions per pass, and the idle state accounting for the
-- largest share of all server Lua work. The governor keeps the one-second
-- monitor (danger, vitals, order changes) but runs the full pass only when:
--   * something salient happened (order change, attack, inventory change,
--     day phase change, a survival drive crossing a band, danger);
--   * a task is current or a native action is in flight;
--   * a parked task's retry timer expired;
--   * the idle back-off elapsed (1 s, doubling to 8 s while nothing changes).
-- A pass that starts work resets the back-off.
local Perception=require("robot/perception")
local Governor={}
Governor.__index=Governor

Governor.MaxBackoff=8

function Governor.new(actor,clock)
    local self=setmetatable({actor=actor,clock=clock or function() return GetTime and GetTime() or 0 end,dirty="start",backoff=1,nextAt=0,
        skipped=0,passes=0},Governor)
    local function mark(reason) return function() self:Mark(reason) end end
    for _,event in ipairs({"itemget","itemlose","equip","unequip","attacked","wicker_order_changed",
        "startfreezing","startoverheating","onhitother","death","respawnfromghost","ms_respawnedfromghost"}) do
        if actor.ListenForEvent then actor:ListenForEvent(event,mark(event)) end
    end
    if actor.WatchWorldState then
        actor:WatchWorldState("phase",mark("phase"))
        actor:WatchWorldState("israining",mark("rain"))
        actor:WatchWorldState("season",mark("season"))
    end
    return self
end

function Governor:Mark(reason)
    self.dirty=self.dirty or reason or "event"
end

local function band(drives)
    local top=drives and drives.top
    if not top then return "stable" end
    return top.var..":"..math.floor(top.urgency*4)
end

-- True when Brain:Tick should run its full observe-rank-act pass.
function Governor:ShouldDeliberate(brain,danger,drives)
    local now=self.clock()
    local m=brain.machine
    local driveBand=band(drives)
    local reason
    local stock=Perception.Version()
    if self.dirty then reason=self.dirty
    elseif stock~=self.stock then reason="stock"
    elseif danger or brain.flight or brain.swing then reason="active"
    elseif m and m.current then reason="current task"
    elseif driveBand~=self.driveBand then reason="drive "..driveBand
    elseif brain.actor:HasTag("playerghost") then reason="ghost"
    elseif now>=self.nextAt then reason="back-off"
    end
    self.driveBand=driveBand
    self.stock=stock
    if not reason then
        self.skipped=self.skipped+1
        return false
    end
    self.lastReason=reason
    return true
end

-- Called after a full pass. `idle` means no task started and nothing in flight.
function Governor:Done(brain,idle)
    local now=self.clock()
    self.dirty=nil
    self.passes=self.passes+1
    -- After preemption a native animation may still be busy. A pending
    -- firefighting action needs a fresh observation on the next heartbeat.
    local fire=brain.observation and brain.observation.flingomatic
    if idle and not (fire and (fire.kind=="smother" or fire.kind=="douse")) then
        self.backoff=math.min(Governor.MaxBackoff,self.backoff*2)
    else self.backoff=1 end
    local nextAt=now+self.backoff
    local retry=brain.machine and brain.machine:NextRetry(now)
    if retry and retry<nextAt then nextAt=retry end
    self.nextAt=nextAt
end

function Governor:Stats()
    return {passes=self.passes,skipped=self.skipped,backoff=self.backoff,reason=self.lastReason}
end

return Governor
