-- E05: under a need with no remedy on offer the held chore still continues.
-- A paused chore is kept while a need stands. With low sanity and no flower
-- or cap in reach the need stood for days; meanwhile the chore's target was
-- replaced (the bush was picked), so its option no longer counted as
-- continuing and every option failed "not a prerequisite": she stood idle
-- for a third of the daylight (fresh trial 2026-12-18).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.cooking={}
GetTime=function() return 1 end
TUNING={TOTAL_DAY_TIME=480,SEG_TIME=30}
TheWorld={state={cycles=2,time=0,isday=true},components={wicker_survivor={}}}
for _,name in ipairs({"wicker_history","wicker_survival","wicker_retreat","wicker_resources","wicker_work_travel","robot/learning"}) do
    package.loaded[name]={}
end
local Planning=require("robot/planning")
local held={id="harvest",chore=true,tier=2,confirmed=1,binding={guid=1}}
local m={paused={harvest=held},clock=function() return 1 end}
function m:Reconcile() end
function m:ReleaseStale() end
function m:Chore() return held end
function m:ReconcileChore() return held end
function m:Available() return true end
function m:AwaitingSignal() return false end
function m:Blocked() return false end
local function options()
    local ranked={{id="harvest",tier=2,priority=0,urgency=60,eta=3,binding={guid=2}},
        {id="resources",tier=1,priority=0,urgency=40,eta=3}}
    local byID={}
    for _,o in ipairs(ranked) do byID[o.id]=o end
    return ranked,byID
end
local brain={actor={},machine=m,house={}}
local ranked,byID=options()
local plan=Planning.Sequence(brain,{need="sanity",home={x=0,z=0}},1,ranked,byID)
assert(not byID.harvest.continues,"with its target replaced the held chore is not marked as continuing")
assert(plan.eligible(byID.harvest)==true,"the held chore itself may go on")
local ok,why=plan.eligible(byID.resources)
assert(not ok and why=="not_prerequisite","other chores still wait for the held one")
-- Without a held chore nothing changes.
held=nil
ranked,byID=options()
plan=Planning.Sequence(brain,{need="sanity",home={x=0,z=0}},1,ranked,byID)
assert(plan.eligible(byID.harvest) and plan.eligible(byID.resources))
print("PASS the held chore continues under a need that has no remedy on offer")
