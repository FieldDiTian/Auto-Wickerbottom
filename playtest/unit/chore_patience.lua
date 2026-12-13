-- A started chore that cannot go on holds the worker for at most 40 seconds.
-- After that other chores may start; the paused chore keeps its progress and
-- resumes when its inputs return. Guide orders never count as a held chore.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local D=require("wicker_decision")
local Machine=require("wicker_task_state")
local clock=0
local m=Machine.new(function() return clock end,function() end)
local now={homeX=0,homeZ=0}
local function job(id,tier,site)
    return {id=id,tier=tier,subject=site,binding=site and {site=site},reason=id}
end
local function choose(options)
    D.Sequence({},options,m:Chore())
    return options[1]
end
local function eligibleOther(other)
    -- The brain's rule: a priority-0 chore may start only when no chore is held.
    D.Sequence({},{other},m:Chore())
    local held=m:Chore()
    return other.priority>0 or other.continues or not held
end

-- A routine resource trip holds the worker while waiting for its inputs.
local resources=job("resources",2,"pig_village/1")
m:Consider(choose({resources}),now)
m:BeginStep("PACK",nil,4)
m:Confirm(true,"packed",now)
m:Park("waiting for supplies",3,"resources_inputs",1,now)
local cook=job("collect_dishes",1)
m:ReleaseStale()
assert(m:Chore() and m:Chore().id=="resources" and not eligibleOther(cook),"a fresh wait still holds the chore")

-- Re-checks that park again without progress do not restart the clock.
clock=30
m:Begin(resources,now)
m:Park("waiting for supplies",3,"resources_inputs",1,now)
m:ReleaseStale()
assert(m:Chore(),"30 s is within patience")
clock=40
m:ReleaseStale()
assert(not m:Chore() and m.paused.resources and m.paused.resources.confirmed==1,"released after 40 s, progress kept")
assert(eligibleOther(job("collect_dishes",1)),"another chore may now start")

-- When supplies arrive the trip resumes from its paused record.
m:Begin(resources,now)
assert(m.current.confirmed==1)
m:BeginStep("GIVE",nil,2)
assert(m:Chore() and m:Chore().id=="resources","a new step holds the worker again")
m:Confirm(true,"fed",now)
assert(next(m.stuck)==nil,"progress clears the patience clock")

-- A confirmed step during the wait restarts the patience window.
m:Park("waiting for bait",3,"resources_inputs",2,now)
clock=70
m:Begin(resources,now)
m:BeginStep("DROP",nil,2)
m:Confirm(true,"dropped",now)
m:Park("waiting for bait",3,"resources_inputs",2,now)
clock=100
m:ReleaseStale()
assert(m:Chore(),"30 s since the last progress")
clock=110
m:ReleaseStale()
assert(not m:Chore(),"40 s since the last progress")

-- A repeatedly failing chore is released the same way.
local store=job("store",1)
m.paused={}
m:Begin(choose({store}),now)
m:BeginStep("DEPOSIT",nil,2)
m:Finish("failed","container closed",now)
assert(m:Chore() and m:Chore().id=="store")
clock=150
m:ReleaseStale()
assert(not m:Chore(),"a failed chore is released after 40 s")

-- Guide orders never hold as chores, so patience does not touch them.
m.paused={}
local order=job("player_order",4.5,"quill/1")
m:Begin(order,now)
order.priority=7
m.current.priority=7
m:BeginStep("WALK_TO_ORDER",nil,8)
m:Confirm(true,"arrived",now)
m:Park("waiting for supplies",3,"order",1,now)
clock=400
m:ReleaseStale()
assert(m.paused.player_order and not m.paused.player_order.chore and not m.stuck.player_order)
print("PASS a stuck chore holds the worker for 40 s, then other chores may run; progress and Guide orders are unaffected")

-- Farm waits release immediately, even when parked by a retry callback.
m=Machine.new(function() return clock end,function() end)
m:Begin(choose({job("farm",2,"field-1")}),now)
m:BeginStep("TILL",nil,4)
m:Confirm(true,"tilled",now)
m:Park("waiting for seeds",3,"farm_inputs",1,now)
assert(not m:Chore() and not m.stuck.farm and m.paused.farm.confirmed==1)

local function failAt(guid)
    local o=job("harvest",2)
    o.target={entity={GUID=guid,prefab="berrybush"}}
    require("robot/tasks").Bind(o,{})
    m:Reconcile({harvest=o},now)
    m:ReleaseStale()
    m:Consider(choose({o}),now)
    m:BeginStep("PICK","berrybush",3)
    m:Confirm(false,"target changed",now)
end
clock=0
failAt(101)
clock=38
failAt(102)
clock=40
m:ReleaseStale()
assert(m:Chore() and m.stuck.harvest.at==38,"a new target owns its whole patience window")
clock=78
m:ReleaseStale()
assert(not m:Chore() and m.paused.harvest)
failAt(103)
m:Defer("harvest",true,20,"blocked")
m:Reconcile({},now)
for _,tab in ipairs({m.stuck,m.stalls,m.paused,m.blocked,m.retries,m.subjects}) do
    assert(not tab.harvest,"retirement drops all target-specific state")
end

failAt(104)
m:Defer("harvest","input",40,"blocked")
local otherHome={homeX=20,homeZ=0}
local candidate=job("harvest",2,104)
m:Reconcile({harvest=candidate},otherHome)
assert(m:Available("harvest","input") and not m:Chore() and not m:NextRetry(clock),
    "old-home delays must clear before the new home's admission check")
