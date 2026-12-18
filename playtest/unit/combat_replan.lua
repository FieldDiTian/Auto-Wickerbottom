-- Exercise the production frame gate and action settlement without a server.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
local Brain=require("wicker_brain")
local Combat=require("wicker_combat")
local Machine=require("wicker_task_state")
local frame,now,scheduled,calls=0,0,nil,0
GetTick=function() return frame end
GetTime=function() return now end
FRAMES=1/30
TheWorld={components={wicker_survivor={}}}
ACTIONS={ATTACK={},WALKTO={},EQUIP={}}
local function noop() end
local pos={DistSq=function() return 0 end}
local actor={GetPosition=function() return pos end,ClearBufferedAction=noop,
    components={health={IsDead=function() return false end},locomotor={Stop=noop,Clear=noop}}}
function actor:DoTaskInTime(delay,fn)
    assert(delay==FRAMES and not scheduled)
    scheduled=fn
    return {Cancel=function() scheduled=nil end}
end
local events={}
local m=Machine.new(GetTime,function(event) events[#events+1]=event end)
local h={actor=actor}
local b=setmetatable({actor=actor,machine=m,house=h,observation={}},Brain)
function b:Tick()
    assert(self.ticking)
    calls=calls+1
    if calls==1 then self:ReflexTick() end
end
b:RunTick()
b:RunTick()
b:ReflexTick()
assert(calls==1 and scheduled and not b.ticking)
frame=1
local wake=scheduled
scheduled=nil
wake()
assert(calls==2 and not scheduled)

local target={}
local run={id="survive_pursuit",priority=6,tier=5,confirmed=2}
m.current=run
local token=m:BeginStep("DUEL_APPROACH",nil,0)
local released=false
local a={action=ACTIONS.WALKTO,wickerDuelTarget=target,wickerReaim=true,
    IsValid=function() return false end,GetActionPoint=noop}
b.flight={token=token,action=a,release=function() released=true end}
b:UpdateStep({},{})
assert(released and not b.flight and not m.pending and not run.inProgress and m.current==run)
assert(events[1]=="replanned" and run.confirmed==2 and not m:Result(token,true))
local walk={action=ACTIONS.WALKTO,wickerPost={},IsValid=function() return false end,GetActionPoint=noop}
b.flight={token=m:BeginStep("WALK_TO_STANDBY",nil,0),action=walk,release=noop}
b:UpdateStep({},{})
assert(events[2]=="replanned" and run.confirmed==2 and not b.flight and not m.pending)
assert(not Combat.Replan(h,a,false,"timeout"))
assert(not Combat.Replan(h,{action=ACTIONS.EQUIP,wickerDuelTarget=target},false,"native action failed"))
a.action=ACTIONS.ATTACK
a.wickerReaim=nil
assert(Combat.Replan(h,a,false,"expected change missing")=="strike not confirmed")
for i=1,4 do
    now=i
    local reason=Combat.Replan(h,a,false,"native action failed")
    assert((reason~=nil)==(i<4),"a stationary loop must reach normal failure handling")
end
assert(not Combat.Replan(h,a,false,"no path"))
do
    local Live=require("wicker_commitment_live")
    local c={key="wagboss_robot"}
    TheWorld.components.wicker_survivor.commitment=c
    Live.Bind(c,target)
    ACTIONS.BLINK={}
    local interrupted={action=ACTIONS.BLINK,wickerDuelTarget=target}
    assert(not Combat.Replan(h,interrupted,false,"native action failed"))
    interrupted.wickerBlinkInterrupted=true
    assert(Combat.Replan(h,interrupted,false,"native action failed")=="blink interrupted by hit")
    assert(not Combat.Replan(h,interrupted,false,"timeout"))
    assert(not Combat.Replan(h,interrupted,true,"native action failed"))
    TheWorld.components.wicker_survivor.commitment=nil
    assert(not Combat.Replan(h,interrupted,false,"native action failed"))
end
-- A route refusal must not queue another attack on the very next frame.
token=m:BeginStep("DUEL_STRIKE",nil,0)
a.action=ACTIONS.ATTACK
b.flight={token=token,action=a,release=noop}
m:Result(token,false,require("wicker_land_navigation").NoRoute)
function actor:DoTaskInTime(delay,fn)
    assert(delay==.4)
    return {Cancel=noop}
end
b:UpdateStep({survive_pursuit={id="survive_pursuit"}},{})
assert(not b.flight and not m.pending and m.paused.survive_pursuit==run)
local blocked,signal=m:Blocked("survive_pursuit")
assert(blocked and signal=="combat_route")
frame=2
b:ReflexTick()
assert(not m:Blocked("survive_pursuit") and calls==3)
print("PASS one decision per frame, late wake preserved, no false credit or hidden stalls")
