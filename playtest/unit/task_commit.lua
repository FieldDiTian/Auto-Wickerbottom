-- A worker that acted without a native step must not leave the task
-- switch pending: the next Consider asserted (summer trial 2026-12-17).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Machine=require("wicker_task_state")
local clock=0
local events={}
local m=Machine.new(function() return clock end,function(e,r) events[#events+1]=e..":"..(r and r.id or "-") end)
local now={homeX=0,homeZ=0}
local function job(id,tier) return {id=id,tier=tier,reason=id,priority=1} end
m:Consider(job("store",2),now)
m:BeginStep("STORE",nil,2)
m:Confirm(true,"stored",now)
m:Consider(job("prepare_survival",3),now) -- switch pending until a step starts
m:Commit()                                 -- internal transition: take over
local ok,err=pcall(function() m:Consider(job("self_meal",4),now) end)
assert(ok,"a committed switch leaves Consider clean: "..tostring(err))
assert(m.current.id=="self_meal")
local saw=false
for _,e in ipairs(events) do if e=="interrupted:store" then saw=true end end
assert(saw,"the incumbent is reported as interrupted")
print("PASS an internal worker transition commits the pending task switch")

-- Two cancellations at the same chest, with no transfer in between.
local function interrupt(queue,o,guid,why)
    queue:Consider(o,now)
    queue:BeginStep("STORE_cutgrass","treasurechest",10,{guid=guid,item="cutgrass"})
    queue:Preempt({id="prepare_survival",reason=why},o,now,function() return "same" end)
    clock=clock+1
end
local function queue() return Machine.new(function() return clock end,function() end) end
local q=queue()
local store=job("store",2)
interrupt(q,store,12,"heat")
assert(q:Available("store","same"),"allow one normal return")
interrupt(q,store,13,"heat")
assert(q:Available("store","same"),"another chest is a new step")
interrupt(q,store,13,"light")
assert(q:Available("store","same"),"a different need is not the same loop")
interrupt(q,store,13,"light")
assert(not q:Available("store","same") and q:Available("store","new"),"only wait on unchanged inputs")
assert(q:Available("survive_pursuit") and q:Available("flingomatic"))
clock=clock+5
assert(q:Available("store","same"))
q:Begin(store,now)
q:BeginStep("STORE_cutgrass","treasurechest",0,{guid=13,item="cutgrass"})
q:Confirm(true,"stored",now)
interrupt(q,store,13,"light")
assert(q:Available("store","same"),"a confirmed step clears the retry")
interrupt(q,store,13,"light")
store.priority=4
q:Reconcile({store=store},now)
assert(q:Available("store","same"),"a new urgent requirement bypasses the wait")
for _,id in ipairs({"flingomatic","self_meal","player_order","survive_hot"}) do
    local urgent=job(id,4)
    q=queue()
    for i=1,3 do interrupt(q,urgent,12,"heat") end
    assert(q:Available(id,"same"))
end

q=queue()
local harvest={id="farm",tier=3,reason="crop",target={action="harvest"}}
interrupt(q,harvest,13,"heat")
interrupt(q,harvest,13,"heat")
assert(not q:Available("farm","same"))
q:Reconcile({farm=harvest},now,nil,nil,nil,{need="hunger",foodUrgent=true})
assert(q:Available("farm","same"),"hungry harvest becomes urgent before Sequence assigns priority")

q=queue()
local function till(x)
    q:Consider(harvest,now)
    q:BeginStep("TILL","farm_hoe",5,{item="farm_hoe",guid=73,pointTarget=true,x=x,z=7})
    local retry=q.current.inProgress.retry
    q:Finish("interrupted","heat",now)
    return retry
end
assert(not till(1) and not till(2) and till(2),"one hoe, different plots")

do
    local Tasks=require("robot/tasks")
    local stow={id="prepare_survival",preparation="stow"}
    assert(Tasks.CutsIn({},stow) and not Tasks.Urgent(stow))
    assert(not Tasks.CutsIn({untilDark=4,lightSeconds=0},stow))
    for _,need in ipairs({"requiredLight","requiredClimate","tripTorch","holdNightLight","localExposure"}) do
        assert(not Tasks.CutsIn({[need]=true},stow))
    end
end
