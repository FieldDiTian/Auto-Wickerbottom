-- Livelock guard: a task that keeps failing without a confirmed step backs
-- off even when each failure changes its observed inputs.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local t=0
local Machine=require("wicker_task_state")
local m=Machine.new(function() return t end,function() end)
m.blocked.prepare_survival={signal="craft_permission"}
assert(not m:AwaitingSignal("prepare_survival"))
m.blocked.prepare_survival=nil
local snap={homeX=0,homeZ=0}
local function fail(id,signature)
    m:Begin({id=id,tier=3,priority=0,reason="test"},snap)
    m:Finish("failed","native action failed",snap)
    -- The ordinary back-off: lifted as soon as the signature changes.
    m:Defer(id,signature,4,"native action failed",40)
end
-- Each failure changes the stock signature, which lifts the ordinary back-off.
fail("self_meal","stock1"); t=t+.3
assert(m:Available("self_meal","stock2"),"one failure with new inputs may retry at once")
fail("self_meal","stock2"); t=t+.3
assert(m:Available("self_meal","stock3"),"two failures may still retry")
fail("self_meal","stock3"); t=t+.3
assert(not m:Available("self_meal","stock4"),"the third quick failure without progress holds the task")
t=t+5
assert(m:Available("self_meal","stock4"),"the first hold lasts five seconds")
fail("self_meal","stock4"); t=t+.3
assert(not m:Available("self_meal","stock5"),"a fourth failure holds it again")
t=t+5
assert(not m:Available("self_meal","stock5"),"and doubles the hold")
t=t+5
assert(m:Available("self_meal","stock5"))
-- A confirmed step or a completion clears the streak.
m:Begin({id="self_meal",tier=3,priority=0,reason="test"},snap)
m:Finish("completed","goal observed",snap)
fail("self_meal","a"); fail("self_meal","b"); fail("self_meal","c")
assert(not m:Available("self_meal","d"))
t=t+60
-- Failures spread over more than 20 s are not a livelock.
fail("collect_dishes","a"); t=t+25
fail("collect_dishes","b"); t=t+25
fail("collect_dishes","c"); t=t+.1
assert(m:Available("collect_dishes","d"),"slow failures keep the ordinary back-off only")
-- Survival reflexes and the forced move are never held by this guard.
for i=1,5 do fail("survive_cold","s"..i); t=t+.1 end
assert(m:Available("survive_cold","fresh"))
for i=1,5 do fail("force_move","s"..i); t=t+.1 end
assert(m:Available("force_move","fresh"))
local open=false
for i=1,4 do fail("prepare_survival","route"..i); t=t+.1 end
m:Defer("prepare_survival","blocked",20,"unsafe destination",nil,function() return open end)
assert(not m:Available("prepare_survival","blocked"))
open=true
assert(m:Available("prepare_survival","blocked") and not m:Blocked("prepare_survival"),"safe access wakes a stalled chore")
print("PASS livelock guard holds repeated no-progress failures, doubles, clears on success, exempts reflexes")
