-- Run from the repository root with Lua 5.1. Per-task rules in robot/tasks.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
ACTIONS={RUMMAGE={id="RUMMAGE"},PICK={id="PICK"},PICKUP={id="PICKUP"},HARVEST={id="HARVEST"}}
local Tasks = require("robot/tasks")
do
    local preempt=require("wicker_decision").Preempt
    for _,job in ipairs({"prepare_survival","flingomatic","farm"}) do
        for _,id in ipairs({"self_meal","forage_supplies"}) do
            local current={id=job,priority=0}
            local nextTask={id=id,priority=3}
            assert(not preempt(current,nextTask,"interact"))
            ACTIONS.WALKTO=ACTIONS.WALKTO or {id="WALKTO"}
            assert(preempt(current,nextTask,"travel",{action=ACTIONS.WALKTO}))
            assert(not preempt(current,nextTask,"travel",{action=ACTIONS.RUMMAGE}))
            current.inProgress={retry=true}
            assert(not preempt(current,nextTask,"travel"))
            nextTask.priority=4
            assert(preempt(current,nextTask,"interact") and preempt(current,nextTask,"travel"))
        end
    end
end

-- Danger members inherit the survive_ family and add their own facts.
assert(Tasks.Precedence({},{id="survive_fire"})==6 and Tasks.Flag("survive_fire","retreatRetry"))
assert(Tasks.Precedence({},{id="survive_brightshade"})==6 and Tasks.Flag("survive_brightshade","retreatRetry"),"every danger: a failed step out is followed by another at once")
assert(Tasks.Mode("survive_ghost")=="ghost" and Tasks.Mode("survive_cold")==nil)
local c={s={},survivor={}}
assert(Tasks.Goal("survive_cold",{},c)=="danger cleared")
assert(Tasks.Goal("survive_ghost",{},c)==nil)

-- Relevance: the Guide queue decides first, then a retreat keeps ordinary work.
local survivor={playerOrder={id=1}}
assert(Tasks.Relevant("player_order",{},{s={retreat={}},survivor=survivor})==true)
assert(Tasks.Relevant("player_order",{},{s={},survivor={}})==false)
assert(Tasks.Relevant("farm",{},{s={retreat={}},house={},survivor={}})==true)
assert(not Tasks.Relevant("hound_shelter",{},{s={retreat={}},house={},survivor={}}))
assert(Tasks.Relevant("close_pen",{},{s={},house={openGate={}},survivor={}})==true)

-- Pursuit guards: forage gives a pick up, a pantry withdrawal is watched.
local pick={action=ACTIONS.PICK}
local withdraw={action=ACTIONS.RUMMAGE,wickerStep="WITHDRAW_twigs"}
assert(Tasks.PursuitGuard("forage_supplies",pick)=="drop")
do
    local function compare(s)
        local o={id="forage_supplies",tier=2,target=s.forage}
        for k,v in pairs(Tasks.OptionFields(o.id,s) or {}) do o[k]=v end
        assert(Tasks.Precedence(s,o)==0 and not Tasks.CutsIn(s,o))
        return Tasks.RankTier(o)
    end
    local s={forage={pantryMeal=true}}
    assert(compare(s)>3 and compare(s)<4,"prefer a real serving before routine wood")
    s.flingomatic={kind="fuel"}
    assert(compare(s)==2,"machine fuel first")
    s.flingomatic,s.resources=nil,{kind="stone_fruit",larder=true}
    assert(compare(s)==2,"open local fruit first")
    assert(compare({forage={}})==2,"do not promote a search")
    local function priority(id,p) return Tasks.Precedence({},{id=id,tier=2,target=p}) end
    local ore=priority("explore_frontier",{trip=true,material="rocks"})
    local prep={id="prepare_survival",tier=1,preparation="provision"}
    local trip={preparation="provision"}
    assert(Tasks.Precedence(trip,prep)==0)
    trip.explore={trip=true,material="rocks"}
    trip.tripTorch=Tasks.PackTripLight(trip)
    assert(Tasks.Precedence(trip,prep)>ore and not Tasks.Urgent(prep))
    trip.playerOrder={}
    trip.tripTorch=Tasks.PackTripLight(trip)
    assert(Tasks.Precedence(trip,prep)==0)
    trip.playerOrder,trip.tripTorch=nil,nil
    assert(Tasks.Precedence(trip,prep)==0)
    assert(2<ore and ore<3 and priority("settle_base",{early=true,kind="prepare_mining"})==ore)
    assert(priority("explore_frontier",{material="rocks"})==0 and priority("explore_frontier",{trip=true})==0)
end
assert(Tasks.PursuitGuard("self_meal",withdraw)=="watch" and not Tasks.PursuitDrop("self_meal",withdraw))
assert(Tasks.PursuitGuard("prepare_survival",withdraw)=="watch" and Tasks.PursuitDrop("prepare_survival",withdraw))
assert(Tasks.PursuitGuard("survive_dark",pick)=="watch" and Tasks.PursuitGuard("survive_dark",withdraw)==nil)
assert(Tasks.PursuitGuard("farm",pick)==nil)

-- Absent records: a blocked field parks and releases the worker.
local wait=Tasks.Absent("farm",{},{s={},house={farmStatus="blocked"},signature=function() return "k" end})
assert(wait.signal=="farm_inputs" and wait.key=="k")
assert(Tasks.Absent("farm",{},{s={},house={farmStatus="clear"}})==nil)
assert(Tasks.ReleaseOnPark("resources",{binding={site="food/1"}}) and not Tasks.ReleaseOnPark("resources",{binding={guid=1}}))

-- Binding: an individual task binds its entity; resources ask the helper for a subject.
local e={id="tend",target={entity={GUID=7,prefab="farm_plant"}}}
assert(Tasks.Bind(e,{}) and e.subject==7 and e.binding.guid==7)
local r={id="resources",target={entity={GUID=9,prefab="pigman"}}}
assert(Tasks.Bind(r,{Resources={Subject=function() return "werepig/9/2" end}}) and r.binding.group=="werepig/9")
assert(not Tasks.Bind({id="tidy_ground",target={}},{}))

-- Candidates: only food storage skips trip supplies; trades carry their own eta.
assert(not Tasks.TripSupplies("food_storage") and Tasks.TripSupplies("farm"))
assert(Tasks.Flag("gold_trade","trade") and Tasks.Flag("bird_trade","trade") and not Tasks.Flag("scout_pig_king","trade"))
assert(Tasks.GuideTrip("force_move",{}) and not Tasks.GuideTrip("bulb_expedition",{}))
assert(Tasks.InterruptCause({id="hound_shelter",reason="x"})=="hound warning")
assert(Tasks.InterruptCause({id="farm",reason="x"})=="x")
print("task catalog ok")

local order={kind="harvest",id=12}
local run={id="player_order",target=order}
Tasks.Bind(run,{})
assert(Tasks.Harvest(run,order) and Tasks.Harvest({id="farm"}) and Tasks.Harvest({id="harvest_book"}))
assert(not Tasks.Harvest({id="store"},order))
assert(not Tasks.Harvest(run,{kind="harvest",id=13}))
order.cancel=true
assert(not Tasks.Harvest(run,order))
