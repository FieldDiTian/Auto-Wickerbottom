-- One-trip rule: after a chore gets real work done, the same kind of work
-- close by is finished before she walks off to an unrelated chore.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local D=require("wicker_decision")
local Machine=require("wicker_task_state")
local clock=0
local m=Machine.new(function() return clock end,function() end)
local snap={homeX=0,homeZ=0}
local function job(id,tier,site,distance)
    return {id=id,tier=tier,subject=site,binding=site and {site=site,guid=site},reason=id,target={distance=distance}}
end
local function choose(s,options)
    D.Sequence(s,options,m:Chore(),m.momentum,clock)
    return options[1]
end
-- She picks one berry bush near the field.
local bush1=job("resources",1,"bush-1",3)
m:Consider(choose({},{bush1}),snap)
m:BeginStep("PICK",nil,3)
m:Confirm(true,"picked",snap)
-- Its target is gone; the chore retires with the step done.
m:Finish("retired","previous target replaced",snap)
assert(m.momentum and m.momentum.id=="resources","a finished step leaves momentum")
-- The ranker now prefers a tier-2 chore across the map, but the next bush
-- is six steps away: she keeps picking.
clock=1
local far=job("dragonpie",2,"pot",40)
local bush2=job("resources",1,"bush-2",6)
assert(choose({},{far,bush2})==bush2,"same work close by comes first")
-- A precedence option (a survival need) still wins.
local need=job("survive_dark",5)
assert(choose({},{far,need,bush2})==need,"survival still comes first")
-- Hunger turns the rule off, and so does an order from the Guide.
assert(choose({need="hunger"},{far,bush2})==far)
assert(choose({playerOrder={}},{far,bush2})==far)
-- Far work of the same kind is a new trip and ranks normally.
local bush3=job("resources",1,"bush-3",30)
assert(choose({},{far,bush3})==far,"far work is a new trip")
-- The rule expires after a few seconds without a new confirmed step.
clock=1+D.MOMENTUM_SECONDS+0.5
assert(choose({},{far,bush2})==far,"momentum expires")
-- A failure does not create momentum.
clock=20
local tree=job("timber_cleanup",2,"tree-1",4)
m:Consider(choose({},{tree}),snap)
m:BeginStep("CHOP",nil,4)
m:Confirm(false,"no axe",snap)
assert(m.momentum==nil,"a failed step leaves no momentum")
-- Starting a different chore drops momentum for the old one.
clock=30
m:Consider(job("resources",1,"bush-4",3),snap)
m:BeginStep("PICK",nil,3)
m:Confirm(true,"picked",snap)
m:Finish("completed","done",snap)
assert(m.momentum.id=="resources")
m:Consider(job("store",1,"chest",5),snap)
assert(m.momentum==nil,"another chore clears momentum")
print("one_trip ok")

-- Home errands: back home after storing, the lamp that needs fuel (same
-- tier) is done before she leaves for an equal-tier chore across the map.
clock=50
m=Machine.new(function() return clock end,function() end)
m:Consider(job("store",2,"chest",2),snap)
m:BeginStep("STORE",nil,2)
m:Confirm(true,"stored",snap)
m:Finish("completed","surplus transferred",snap)
clock=51
local outing=job("dragonpie",2,"pot",40);outing.score=9
local lamp=job("light_fuel",2,"lamp",5);lamp.score=1
local home={home={},homeDistance=1}
assert(choose(home,{outing,lamp})==lamp,"home errand before leaving")
-- A lower-tier home chore does not hold back a higher-tier trip.
local tidy=job("tidy_ground",1,"twigs",4)
local trip=job("harvest",3,"bush",40)
assert(choose(home,{trip,tidy})==trip,"lower tier waits")
-- Away from home the errand rule does not apply.
assert(choose({home={},homeDistance=50},{outing,lamp})==outing)
print("one_trip home errands ok")
