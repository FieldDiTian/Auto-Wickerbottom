-- Surplus food becomes dishes for the ice box before she is hungry.
local fixture=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Cooking=require("wicker_cooking")
local h=fixture.setup(100)
local inv=h.actor.components.inventory
TheWorld={state={cycles=0,time=0,isday=true},components={wicker_survivor={}}}
TUNING.TOTAL_DAY_TIME,TUNING.PERISH_GLOBAL_MULT=480,1
Ents={}
for _,pot in ipairs(h.nearby) do Ents[pot.GUID]=pot end
function h.actor:GetPosition() return {x=0,z=0} end
function h.actor.components.eater:CanProcessSpoiledItem() return false end
h.actor.components.eater.hungerabsorption=1
function h.actor.components.hunger:GetPercent() return self.current/self.max end
h.actor.components.hunger.max=h.actor.components.hunger.max or 150
h.actor.components.hunger.current=20
local function berry(n)
    local v=fixture.ingredient("fruit",n,.8)
    function v:GetIsWet() return false end
    v.components.edible={GetHunger=function()return 9 end,GetHealth=function()return 0 end,GetSanity=function()return 0 end}
    return v
end
fixture.recipe("stew",function(_,v) return v.fruit==4 end,50)
local s={home={x=0,z=0}}
local dishes=0
function h:counts() return {preparedfood=dishes} end
inv:put(berry(8))
assert(Cooking.AheadDue(h,s))
do
    local p=inv.slots[1].components.perishable
    local segment=TUNING.SEG_TIME
    TUNING.SEG_TIME,h.strategyBurn=30,75
    p.perishtime,p.perishremainingtime=480,384
    assert(Cooking.AheadDue(h,s) and s.foodAtRisk,"more fruit than can be eaten before it goes stale")
    local free=Cooking.FreePots
    Cooking.FreePots=function()return {} end
    local full={home=s.home,kitchen=true}
    assert(not Cooking.AheadDue(h,full) and full.foodAtRisk,"finished dish must be collected before another batch")
    local foreign={home=s.home}
    assert(not Cooking.AheadDue(h,foreign) and not foreign.foodAtRisk,"no owned dish, no harvest request")
    local deadline={home=s.home,kitchen=true,thermalDeadline=true}
    assert(not Cooking.AheadDue(h,deadline) and not deadline.foodAtRisk,"thermal recovery still wins")
    local percent=p.GetPercent
    local function risk(fraction,life)
        h.nextFoodCheck,full.foodAtRisk=nil,nil
        p.GetPercent=function() return fraction end
        p.perishtime,p.perishremainingtime=life,life*fraction
        assert(not Cooking.AheadDue(h,full))
        return full.foodAtRisk
    end
    assert(risk(.4,480),"the next downgrade still makes this stack urgent")
    assert(not risk(.4,4800),"can eat the same stack in time")
    assert(not risk(.4,140),"less than 60 seconds of usable ingredient life")
    assert(not risk(.2,480),"do not prioritize spoiled food")
    p.GetPercent=percent
    Cooking.FreePots=free
    h.nextFoodCheck=nil
    p.perishtime,p.perishremainingtime=4800,3840
    assert(Cooking.AheadDue(h,s) and not s.foodAtRisk,"the same food with ample shelf life can wait")
    TUNING.SEG_TIME,h.strategyBurn,p.perishtime,p.perishremainingtime=segment,nil,nil,400
end
do
    local solver=require("wicker_cook_solver")
    local original,wake=solver.Round,h.wakeForDecision
    local state,wakes="pending",0
    h.wakeForDecision=function()wakes=wakes+1 end
    solver.Round=function()return nil,state end
    assert(Cooking.WorkAhead(h,s)=="continue" and wakes==1 and Cooking.AheadDue(h,s))
    state="unavailable"
    local acted,why=Cooking.WorkAhead(h,s)
    assert(not acted and why==state and wakes==1 and not Cooking.AheadDue(h,s))
    solver.Round,h.wakeForDecision,h.cookAheadAt=original,wake,nil
end
local acted,why=Cooking.WorkAhead(h,s)
assert(not acted and why=="nothing worth cooking ahead","50 is not enough over four nines")
assert(not Cooking.AheadDue(h,s),"wait before planning again")
h.cookAheadAt=nil
fixture.recipe("stew",function(_,v) return v.fruit==4 end,90)
require("wicker_recipe_oracle").Reset()
for _,k in ipairs({"need","danger","hounds","raid","playerOrder","moveOrder","hearthDeadline"}) do
    assert(not Cooking.AheadDue(h,{home=s.home,[k]=true}),k.." comes first")
end
assert(Cooking.AheadDue(h,{home=s.home,need="hunger"}) and not Cooking.AheadDue(h,{home=s.home,need="hunger",foodUrgent=true}))
TheWorld.state.isday=false; assert(not Cooking.AheadDue(h,s)); TheWorld.state.isday=true
do
    local margin=require("wicker_foraging").DUSK_MARGIN
    TheWorld.state.isday,TheWorld.state.isdusk=false,true
    s.untilDark=margin+1
    assert(Cooking.AheadDue(h,s),"safe time at home after sunset")
    s.thermalDeadline=true
    assert(not Cooking.AheadDue(h,s),"leave time for cooling")
    s.thermalDeadline,s.untilDark=nil,margin
    assert(not Cooking.AheadDue(h,s),"keep the night preparation margin")
    TheWorld.state.isday,TheWorld.state.isdusk=true,false
end
do
    local hunger=h.actor.components.hunger
    local job={intent="hunger",stat="hunger",pots={{pot=h.nearby[1]}},total={fruit=4}}
    h.cookJob=job
    assert(not Cooking.AheadDue(h,{home=s.home,need="hunger"}) and h.cookJob==job)
    hunger.current=hunger.max
    assert(Cooking.AheadDue(h,s) and not h.cookJob,"another serving met the need")
    hunger.current=20
    h.cookJob=job
    job.pots[1].done=true
    assert(Cooking.AheadDue(h,s) and not h.cookJob,"the pot receipt now owns this batch")
    for _,flag in ipairs({"foodUrgent","danger","hounds","raid","flingomatic","playerOrder","moveOrder"}) do
        h.cookJob={intent="sanity",stat="sanity",waitingLight=true}
        Cooking.AheadDue(h,{home=s.home,need="sanity",[flag]=true})
        assert(not h.cookJob,"release the paused batch for "..flag)
    end
    h.cookJob={intent="sanity",stat="sanity",waitingLight=true}
    assert(not Cooking.AheadDue(h,{home=s.home,need="sanity"}) and h.cookJob)
    assert(Cooking.AheadDue(h,s) and not h.cookJob,"resolved sanity need releases the batch")
    for _,intent in ipairs({"order","health","ration"}) do
        h.cookJob={intent=intent}
        assert(not Cooking.AheadDue(h,s) and h.cookJob.intent==intent)
    end
end
h.cookJob={intent="ration"}; assert(not Cooking.AheadDue(h,s),"leave another job alone"); h.cookJob=nil
dishes=Cooking.AHEAD; assert(not Cooking.AheadDue(h,s),"enough dishes put by"); dishes=0
local fruit=inv.slots[1]
fruit.components.edible.hungervalue=9
fruit.components.perishable.perishtime=480
TUNING.SEG_TIME,h.strategyBurn,h.nextFoodCheck=30,75,nil
inv:put(fixture.ingredient("filler",8,.8))
fixture.recipe("stew",function(_,v) return (v.fruit or 0)+(v.filler or 0)==4 end,90)
assert(Cooking.AheadDue(h,s) and s.foodAtRisk.fruit==9)
assert(Cooking.WorkAhead(h,s) and inv:Has("fruit",4) and not inv:Has("fruit",5),"one pot started")
assert(inv:Has("filler",8),"use the surplus even when the alternative costs less")
-- The only free pot is now holding her own advance batch. Don't
-- declare a shortage and trade away the meat for the next batch.
do
    local pot=h.nearby[1]
    local st=pot.components.stewer
    st.product,st.phase="stew","done"
    local owner=TheWorld.components.wicker_survivor
    local row={product=st.product,intent="team"}
    owner.meals={pending={}}
    local key=tostring(pot.GUID)
    h.nearby={pot}
    local function ready()
        return Cooking.CanHeal(h,4)
    end
    fixture.recipe("stew",function() return true end,60,4)
    assert(not ready(),"no receipt")
    owner.meals.pending[key]=row
    for _,kind in ipairs({"order","ration","dragonpie"}) do
        row.intent=kind
        assert(not ready(),"reserved meal")
    end
    row.intent="team"
    st.phase="cooking"
    assert(not ready(),"do not delay an urgent meal for shared cooking")
    st.phase="done"
    pot.components.container.busy=true
    assert(not ready(),"another player has the pot")
    pot.components.container.busy=false
    assert(ready(),"her finished batch can meet her own need")
    function h:action(target,action,_,valid,settled)
        assert(target==pot and action==ACTIONS.HARVEST and valid())
        owner.meals.pending[key]=nil
        assert(not valid(),"receipt changed before harvest")
        owner.meals.pending[key]=row
        assert(not settled(),"no harvest reported before inventory gain")
        inv:put(fixture.ingredient("stew",1,1))
        return settled()
    end
    assert(Cooking.SelfMeal(h,"hunger",50) and h.mealToEat=="stew")
end
print("PASS cook ahead: worth over raw parts, other needs first, stock limit, one pot at a time")

-- Missing a second ingredient slot must not look like an empty pantry.
do
    local N=require("robot/nutrition")
    local w={free=1,room={},capacity={garlic=40,cave_banana=40}}
    local mix={need={garlic=2,cave_banana=2},exchange=0}
    local barter={need={bird_egg=2,garlic=2},exchange=1}
    assert(N.BlockedBatch(w,{barter,mix},{})==mix)
    assert(not N.BlockedBatch(w,{barter},{}),"cannot assume a future trade")
    assert(not N.BlockedBatch(w,{mix},{garlic=2}),"held ingredients need no new slot")
    w.room.garlic=2
    assert(not N.BlockedBatch(w,{mix},{}),"existing stack takes both garlic")
    w.room.garlic=1
    assert(N.BlockedBatch(w,{mix},{})==mix,"one garlic would overflow")
    w.free=2
    assert(not N.BlockedBatch(w,{mix},{}),"stop making room once the dish fits")
end
