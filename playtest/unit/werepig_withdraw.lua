-- Run from the repository root with Lua 5.1. Leaving a werepig's range is its
-- own safety task: no committed chore or Guide order can hide it.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
local Decision = require("wicker_decision")
local Tasks = require("robot/tasks")

local pig={GUID=41,prefab="pigman"}
local function state()
    return {home=true,homeDistance=2,speed=6,foodSeconds=300,
        field={action="sow",distance=3,urgency=80},
        resources={kind="pickup",distance=6,urgency=64},
        werepigWithdraw={kind="withdraw",entity=pig,distance=4,urgency=92,seconds=5,reason="leave werepig feeding range"}}
end
local function choose(s,chore,incumbent)
    local ranked=Decision.Rank(s)
    Decision.Sequence(s,ranked,chore,nil,10,incumbent)
    for _,o in ipairs(ranked) do if Decision.MayStart(s,o) then return o end end
end

-- Ahead of the field round and of every resource chore.
local s=state()
assert(choose(s).id=="werepig_withdraw")
-- A committed farm chore still yields.
s=state()
local farm={id="farm",committedAt=0}
assert(choose(s,farm,farm).id=="werepig_withdraw")
-- During a Guide order it may start and goes first after the order itself.
s=state()
s.playerOrder={kind="till",id=3}
local ranked=Decision.Rank(s)
Decision.Sequence(s,ranked)
local seen
for _,o in ipairs(ranked) do if o.id=="werepig_withdraw" then seen=o end end
assert(seen and Decision.MayStart(s,seen),"admitted during a Guide order")
assert(Decision.Precedence(s,seen)==5)
-- It may stop a step in progress, like hound shelter.
assert(Decision.Preempt({id="farm",priority=0},seen))
assert(Tasks.StallExempt("werepig_withdraw") and Tasks.Individual("werepig_withdraw"))
-- Shelter-holding drops work below tier 4 but keeps this.
s=state(); s.holdShelter=true
assert(choose(s).id=="werepig_withdraw")
print("werepig withdraw ok")
