-- A stone-fruit session keeps the resources chore across native steps:
-- opening one fruit, collecting its flesh and opening the next do not give
-- routine tier-2 work a chance to take over. Danger interrupts and the same
-- session resumes; it ends once the observation offers no further stone step.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.wicker_knowledge={}
package.loaded.wicker_stone_pantry={}
local D=require("wicker_decision")
local Machine=require("wicker_task_state")
local Stone=require("wicker_stone_fruit")
local events={}
local m=Machine.new(function() return 1 end,function(e,task,reason) events[#events+1]=e..":"..task.id end)
local now={homeX=0,homeZ=0}
local site="food/0.0/0.0"
local function stone(stage) return {id="resources",tier=1,score=55,subject=site,binding={site=site},reason=stage} end
local function farm() return {id="farm",tier=2,score=76,subject="0,0",binding={site="0,0",round="0,0"},reason="sow"} end
local function rank(options)
    table.sort(options,function(a,b) return a.tier>b.tier or a.tier==b.tier and a.score>b.score end)
    return options
end
-- Mirrors the brain's eligibility: a held chore admits only itself or needs.
local function choose(s,options)
    rank(options)
    D.Sequence(s,options,m:Chore())
    local held=m:Chore()
    for _,o in ipairs(options) do
        if o.priority>0 or o.continues or not held then return o end
    end
end
local function step(name,nextOptions)
    m:BeginStep(name,nil,1)
    m:Confirm(true,"native action completed",now)
    local nextStone
    for _,o in ipairs(nextOptions) do if o.id=="resources" then nextStone=o end end
    if not Stone.SessionContinues(m.current.binding,nextStone) then m:Finish("completed","goal observed",now) end
end
-- No chore yet: the tier-2 farm outranks a fresh stone batch.
assert(choose({},{farm(),stone("mine")}).id=="farm")
-- Once the stone batch has begun (no other work), every following step stays with it.
m:Consider(choose({},{stone("mine")}),now)
local run=m.current.run
step("MINE",{farm(),stone("pickup")})
assert(m.current and m:Chore()==m.current,"flesh on the ground keeps the session")
local nextStep=choose({},{farm(),stone("pickup")})
assert(nextStep.id=="resources")
m:Consider(nextStep,now)
step("PICKUP",{farm(),stone("mine")})
assert(choose({},{farm(),stone("mine")}).id=="resources" and m.current.run==run)
-- A pursuit interrupts; afterwards the same session resumes ahead of farm work.
m:Finish("interrupted","pursuit",now)
local danger={id="survive_pursuit",tier=5,score=100,reason="pursuit"}
assert(choose({},{danger,farm(),stone("mine")}).id=="survive_pursuit")
m:Consider(danger,now)
m:BeginStep("RUN",nil,4)
m:Confirm(true,"escaped",now)
m:Finish("completed","danger cleared",now)
local resumed=choose({},{farm(),stone("mine")})
assert(resumed.id=="resources")
m:Consider(resumed,now)
assert(m.current.run==run and m.current.confirmed==2,"the interrupted batch continues with its checkpoint")
-- Hunger still takes precedence over the committed session.
local meal={id="self_meal",tier=4,score=80,reason="hunger"}
assert(choose({need="hunger"},{meal,farm(),stone("mine")}).id=="self_meal")
-- The last fruit is salted and no further stone step is observed.
step("SALT",{farm()})
assert(not m.current and not m:Chore(),"the session ends when no stone step remains")
assert(choose({},{farm()}).id=="farm")
print("PASS stone-fruit session holds across open/collect steps, resumes after danger, yields to needs and ends when done")
