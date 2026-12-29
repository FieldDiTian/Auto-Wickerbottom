-- Run from the repository root with Lua 5.1. No DST client or world required.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
local Decision = require("wicker_decision")
local Machine = require("wicker_task_state")

local s={home=true, homeDistance=3, speed=6, foodSeconds=300, feedSeconds=10,
    cow={distance=3,hunger=.10},plant={distance=2,stageLeft=120}, field=true}
local function best() return Decision.Rank(s)[1] end
assert(best().id=="feed_beefalo")
s.prepare,s.preparation,s.untilDark="spare torch","provision",120
assert(best().id=="feed_beefalo")
local ordinary=Decision.Rank(s)
Decision.Sequence(s,ordinary,{id="feed_beefalo"},nil,1)
assert(ordinary[1].id=="feed_beefalo")
s.untilDark,s.lightSeconds=5,0
assert(best().id=="prepare_survival")
s.prepare,s.preparation,s.untilDark,s.lightSeconds=nil,nil,nil,nil
s.plant.stageLeft=1
assert(best().id=="tend")
s.need="hunger"
assert(best().id=="self_meal")
s.danger="boss_transition"
s.deliveryPlan={kind="store",reason="free a slot"}
assert(best().id=="survive_boss_transition" and #Decision.Rank(s)==1,"keep gear during the handoff")
s.deliveryPlan=nil
s.danger="pursuit"
assert(best().id=="survive_pursuit" and #Decision.Rank(s)==1)
s.danger,s.need,s.plant=nil,nil,nil
s.foodSeconds=2
assert(#Decision.Rank(s)==0)
s.foodSeconds=300
local feeding=best()
s.hounds,s.homeDistance=true,18
s.retreat={id="hound_shelter",tier=4,urgency=93,eta=2,reason="stage during wave"}
assert(best().id=="hound_shelter" and #Decision.Rank(s)==1)
do
    s.flingomatic={kind="on",urgent=true,distance=25}
    local options=Decision.Rank(s,"hound_shelter")
    Decision.Sequence(s,options)
    assert(options[1].id=="flingomatic","switch before the outward walk if the whole trip fits")
    assert(not Decision.Preempt(options[2],options[1],"travel"),"start first without cancelling an armor trip already in flight")
    assert(Decision.Preempt(options[1],{id="survive_pursuit",priority=6}),"live attack still wins")
    s.flingomatic=nil
end
for _,need in ipairs({"hunger","health","sanity"}) do
    s.need=need
    local options=Decision.Rank(s,"self_meal")
    assert(#options==1 and options[1].id=="hound_shelter","a waiting post cannot dispatch a meal trip")
end
s.need=nil
s.prepare="fetch a spear"
assert(#Decision.Rank(s,"prepare_survival")==1,"a waiting post owns field equipment too")
s.hearthDeadline,s.prepare,s.lightSeconds=true,"insufficient light for the return trip",98
assert(#Decision.Rank(s,"prepare_survival")==1 and best().id=="hound_shelter",
    "an overnight reserve shortage cannot recall a guard between escape legs")
s.danger="dark"
assert(best().id=="survive_dark","actual darkness interrupts the watch")
s.danger,s.hearthDeadline,s.lightSeconds=nil,nil,nil
s.thermalDeadline,s.prepare=true,"cool down before heat exposure"
assert(#Decision.Rank(s)==1 and best().id=="hound_shelter","the guard owns pre-wave cooling")
s.danger="hot"
assert(best().id=="survive_hot","actual overheating interrupts the watch")
s.danger,s.thermalDeadline,s.prepare=nil,nil,nil
s.retreat={id="retreat_recover",tier=3,urgency=80,eta=2,reason="return home"}
for _,hold in ipairs({true,false}) do
    s.retreat.hold=hold
    for _,why in ipairs({"low lantern fuel","cool down before heat exposure"}) do
        s.prepare,s.thermalDeadline=why,why:find("heat")~=nil
        local ranked=Decision.Rank(s,"prepare_survival")
        assert(#ranked==1 and ranked[1].id=="retreat_recover","no supply detours while recovering")
    end
end
s.danger="hot"
assert(best().id=="survive_hot","actual overheating interrupts the return")
s.danger,s.retreat=nil,nil
assert(best().id=="prepare_survival","resume preparation after arriving")
s.prepare,s.thermalDeadline=nil,nil
s.retreat,s.hounds,s.homeDistance=nil,false,3
assert(Decision.Preempt(feeding,{id="self_meal",tier=4}))
assert(not Decision.Preempt(feeding,{id="tend",tier=2}))
assert(Decision.Rank({speed=6,homeDistance=0,foodSeconds=100})[1]==nil)

local garden={home=true,homeDistance=1,speed=6,foodSeconds=300,
    ripe={distance=3,staple=true},loot={distance=1},resources={kind="pickup",distance=32,urgency=64}}
garden.rationPlan=function(seconds,trip)return {kind="pack",trip=trip,seconds=seconds} end
for _,action in ipairs({"sow","water"}) do
    garden.field={action=action,distance=5,urgency=action=="water" and 85 or 76}
    local job=Decision.Rank(garden)[1]
    assert(job.id=="farm","grow crops before ordinary materials and their travel supplies")
    local fallback=false
    for _,option in ipairs(Decision.Rank(garden)) do
        if option.id=="pack_rations" and option.tier==1 then fallback=true end
    end
    assert(fallback,"keep optional travel supplies available if the farm step gets parked")
    assert(not Decision.Preempt({id="resources",tier=1},job,"travel"))
    assert(not Decision.Preempt({id="resources",tier=1},job,"interact"))
end
garden.field=nil
assert(Decision.Rank(garden)[1].id=="harvest","harvest home staples before packing for distant pickups")
garden.playerOrder={kind="till"}
-- Precedence in Sequence is the one scale that lets the Guide outrank other work.
local function choose(state) local ranked=Decision.Rank(state); Decision.Sequence(state,ranked); return ranked[1] end
assert(choose(garden).id=="player_order")
do
    local s={home=true,speed=6,homeDistance=2.55,foodSeconds=200,untilDark=158,lightSeconds=78.5,
        prepare="pack for the approaching raid",preparation="raid_gear",ripe={food=true},
        field={action="tend",urgency=50}}
    assert(choose(s).id=="prepare_survival","use daylight at the stores before another optional harvest")
    s.playerOrder={kind="till"}
    assert(choose(s).id=="player_order")
    s.playerOrder=nil
    s.need,s.foodUrgent="hunger",true
    assert(choose(s).id=="self_meal")
    s.need,s.foodUrgent=nil,nil
    s.bulbExpedition={tripActive=true,seconds=5,reason="return home with bulbs"}
    assert(Decision.Precedence(s,{id="prepare_survival",preparation="raid_gear"})==0)
    s.bulbExpedition=nil
    local o=choose(s)
    assert(not Decision.Preempt({id="farm",tier=2},o),"finish a live action before packing")
    s.preparation="provision"
    assert(choose(s).id=="harvest","routine provisions remain ordinary work")
end
garden.danger="hot"
assert(choose(garden).id=="player_order")
garden.playerOrder=nil
assert(Decision.Rank(garden)[1].id=="survive_hot")
local fallback={home=true,speed=6,homeDistance=0,foodSeconds=200,field={action="fertilizer_supply",urgency=99,continuing=true},
    resources={kind="feed_transplant",urgency=99,seconds=1},loot={distance=1}}
local options=Decision.Rank(fallback)
Decision.Sequence(fallback,options)
local tiers={}
for _,o in ipairs(options) do tiers[o.id]=o.tier end
assert(tiers.fertilize_field==0,"fetching field fertilizer waits until all other work is done")
assert(tiers.fertilize_transplant==1,"a barren home bush is fed with routine housework, not after everything else")
fallback.loot=nil
assert(Decision.Rank(fallback)[1].id=="fertilize_transplant","feeding a barren bush ranks ahead of fetching field fertilizer")

do
    local guard={id="storm_cover",target={kind="leave"}}
    local prep={id="prepare_survival",priority=5}
    local dusk={hearthDeadline=true,untilDark=38,lightSeconds=0}
    guard.priority=Decision.Precedence(dusk,guard)
    assert(Decision.Preempt(prep,guard,"travel"),"leave the exposed chest before repeated night fuel trips")
    dusk.untilDark=6
    assert(Decision.Precedence(dusk,guard)==0,"rescue light before darkness")
    dusk.untilDark,dusk.flingomatic=38,{urgent=true,kind="smother"}
    assert(Decision.Precedence(dusk,guard)==0,"a smoldering structure still needs immediate help")
    dusk.flingomatic,dusk.danger=nil,"pursuit"
    assert(Decision.Precedence(dusk,guard)==0)
    dusk.danger,guard.target.kind=nil,"hold"
    assert(Decision.Precedence(dusk,guard)==0,"ordinary work under the rod can resume")
end

local wardrobe={home=true,speed=6,homeDistance=0,foodSeconds=200,
    walkingCane={kind="equip"},gearRepair={urgent=true,reason="low worn vest"}}
assert(Decision.Rank(wardrobe)[1].id=="repair_gear")
wardrobe.danger="pursuit"
assert(Decision.Rank(wardrobe)[1].id=="survive_pursuit")
wardrobe.danger=nil
wardrobe.need="hunger"
assert(Decision.Rank(wardrobe)[1].id=="self_meal")
wardrobe.need,wardrobe.gearRepair=nil,nil
assert(Decision.Rank(wardrobe)[1].id=="prepare_walking_cane")
local kitJob={id="repair_gear",target={summerStone=true,kind="fetch_kit"}}
assert(Decision.Precedence(wardrobe,kitJob)>0,"collect the summer stone kit before resuming routine work")
kitJob.target.distance=4
assert(Decision.Precedence(wardrobe,kitJob)>Decision.Precedence(wardrobe,{id="forage_supplies",target={reserveFish=true}}),
    "take the kit from a passing chest before continuing to the pond for reserve fish")
local gathering={id="forage_supplies",priority=1}
for _,kind in ipairs({"pickup_kit","fetch_kit"}) do
    kitJob.target.kind,kitJob.target.packKit=kind,true
    kitJob.priority=Decision.Precedence(wardrobe,kitJob)
    assert(kitJob.priority==3 and not Decision.Preempt(gathering,kitJob,"travel")
        and not Decision.Preempt(gathering,kitJob,"work"),"future stone repairs wait for grass collection")
    kitJob.target.packKit=nil
    kitJob.priority=Decision.Precedence(wardrobe,kitJob)
    assert(Decision.Preempt(gathering,kitJob,"work"),"a nearby kit for current damage can interrupt")
end
kitJob.priority=nil
wardrobe.thermalDeadline=true
assert(Decision.Precedence(wardrobe,kitJob)==0,"reach cooling first when the thermal deadline is close")
wardrobe.thermalDeadline=nil
wardrobe.foodUrgent=true
assert(Decision.Precedence(wardrobe,kitJob)==0,"collect emergency food before visiting the kit chest")

local berryJob={id="fertilize_transplant"}
local orchard={need="hunger",untilDark=80,speed=6}
assert(Decision.Precedence(orchard,berryJob)<Decision.Precedence(orchard,{id="forage_supplies"}),
    "autonomous fertilizing waits even for ordinary food gathering")

local late={home=true,homeDistance=2,speed=6,foodSeconds=200,untilDark=2,nightSeconds=60,
    lightSeconds=7,resources={kind="CHOP",distance=24,urgency=55,seconds=7,reason="collect charcoal"}}
assert(Decision.Rank(late)[1].id=="prepare_survival" and late.requiredLight>7)
late.lightSeconds=30
assert(Decision.Rank(late)[1].id=="resources")
local function learned(_,_,_,default) return default,0,"route",42 end
assert(Decision.Rank(late,nil,learned)[1].id=="prepare_survival")
late.untilDark=100
assert(Decision.Rank(late,nil,learned)[1].id=="resources")

late.resources.item="charcoal"
late.resourcePlanFacts={due={charcoal=6},available={charcoal=0}}
assert(Decision.Rank(late)[1].tier==2)
late.resourcePlanFacts.available.charcoal=6
assert(Decision.Rank(late)[1].tier==1)
local stock="fetch"
local trip={home=true,homeDistance=0,speed=6,foodSeconds=2,
    exchange={id="gold_trade",reason="surplus eggs",entity={},distance=50,roundTrip=90,eta=25,tier=1,urgency=58}}
trip.rationPlan=function(seconds,job)
    assert(seconds==90 and job.id=="gold_trade")
    return {kind=stock,trip=job,seconds=seconds}
end
assert(Decision.Rank(trip)[1].id=="pack_rations")
stock="ready"
assert(Decision.Rank(trip)[1].id=="gold_trade")
trip.exchange={id="gold_trade",reason="return",eta=4,tier=2,urgency=87,distance=50}
trip.rationPlan=function() error("payment already settled") end
assert(Decision.Rank(trip)[1].id=="gold_trade")

local t,events=0,{}
local function clock() return t end
local function log(event) events[#events+1]=event end
do
    local activity=require("wicker_activity")
    local machine=Machine.new(clock,function() end)
    local wire
    local actor={HasTag=function() return false end,_wickerActivity={
        value=function() return wire end,set=function(_,v) wire=v end}}
    local owner={machine=machine,retreat={}}
    machine.paused.prepare_survival={id="prepare_survival",chore=true}
    machine:Begin({id="retreat_recover",tier=4},{})
    machine:Park("watching for renewed pursuit",1,"retreat","hold",{})
    activity.Update(actor,owner)
    assert(activity.Text(wire,false)=="Return to safety · Waiting","show the active wait, not the interrupted supplies")
    machine:Begin({id="survive_mutant_bird",tier=5},{})
    machine:Park("waiting for native attack cooldown",.3,"combat_cooldown","cooldown",{})
    activity.Update(actor,owner)
    assert(activity.Text(wire,true)=="清理变异鸟 · 等待中")
end
local m=Machine.new(clock,log)
m:Begin(feeding,{twigs=1})
local token=m:BeginStep("RUMMAGE","treasurechest",14)
assert(m.phase=="travel")
t=8
assert(m:Poll(true,5,false)==nil)
t=14
assert(m:Poll(true,1,true)==nil and m.phase=="interact")
m:Result(token,true,"stock callback")
assert(m:Poll(false,0,false)=="confirm")
m:Confirm(true,"twig deficit filled",{twigs=4})
assert(m.current.confirmed==1 and m.phase=="settle")
local stale=m:BeginStep("RUMMAGE","cookpot",6)
m:Finish("interrupted","pursuit")
m:Begin({id="survive_pursuit",tier=5},{})
local escape=m:BeginStep("WALKTO","clearing",5)
m:Result(stale,true,"late callback")
assert(m.pending.token==escape and m.pending.ok==nil)
m:Result(escape,true,"arrived")
m:Confirm(true,"safe position",{})
m:Finish("completed","danger cleared",{})
m:Begin(feeding,{twigs=4})
assert(m.current.confirmed==1 and events[#events]=="resumed")
m:BeginStep("GIVE","beefalo",3)
local restored=Machine.new(clock,log,m:Save())
assert(not restored.pending and restored.mode=="recovering")
restored:Reconcile({}, {cowIsHungry=false})
assert(next(restored.paused)==nil and events[#events]=="retired")

m:Result(m.pending.token,true,"native result")
m:Confirm(false,"cow hunger unchanged",{})
assert(not m.current and events[#events]=="failed")
m:Begin(feeding,{})
m:BeginStep("RUMMAGE","removed chest",10)
assert(m:Poll(false,10,false)=="failed")
t=t+13
local _,why=m:Poll(true,10,false)
assert(why=="timeout")
m:Defer("feed_beefalo","empty chest",6)
assert(not m:Available("feed_beefalo","empty chest"))
assert(m:Available("feed_beefalo","twigs restocked"))
assert(m:InputsChanged("feed_beefalo","twigs restocked") and not m:InputsChanged("feed_beefalo","empty chest"))
assert(not m:MayInterrupt("feed_beefalo","twigs restocked",3))
assert(m:MayInterrupt("feed_beefalo","twigs restocked",4))
assert(m:Available("tend","empty chest"))
t=t+8
assert(m:Available("feed_beefalo","empty chest") and not m:MayInterrupt("feed_beefalo","empty chest"))
local live=Machine.new(clock,log)
live:Begin(feeding,{twigs=4})
local filled=live:BeginStep("COOK","cookpot",0)
live:Result(filled,true,"stew started")
live:Confirm(true,"stew observed",{})
live:Park("steamed twigs cooking",15,"cow_pot","cooking",{})
assert(live:WaitingFor().feed_beefalo=="steamed twigs cooking")
live:Wait(true)
assert(live.phase=="await_result" and not live:Available("feed_beefalo","cooking"))
local n=#events
live:Begin(feeding,{})
live:Park("steamed twigs cooking",15,"cow_pot","cooking",{})
assert(#events==n)
live:Begin({id="tend",tier=2},{})
assert(live:Available("feed_beefalo","ready"))
live:Finish("completed","plant tended",{})
live:Reconcile({}, {},function(id) return id=="feed_beefalo" end)
live:Begin(feeding,{})
assert(live.current.confirmed==1 and not live.current.wait)
local walking=live:BeginStep("GIVE","beefalo",12)
live:Result(walking,false,"native action failed")
assert(live.pending.reportedPhase=="travel" and live:Poll(true,12,false)=="failed")
local retry=Machine.new(clock,log)
local bin={guid=88,x=14,z=0,item="twigs"}
retry:Begin(feeding,{homeX=0,homeZ=0})
retry:BeginStep("WITHDRAW","treasurechest",14,bin)
retry:Confirm(false,"timeout",{})
retry:Begin(feeding,{homeX=0,homeZ=0})
retry:BeginStep("WITHDRAW","treasurechest",14,bin)
assert(retry.current.inProgress.retry)
retry:Confirm(true,"received twigs",{})
retry:Finish("interrupted","pursuit",{})
retry:Begin(feeding,{homeX=40,homeZ=40})
assert(retry.current.confirmed==0 and retry.current.start.homeX==40)
-- Native pathfinding is outside this Lua test. Exercise the two-attempt policy
-- with valid positions and a moving target using the same adapter as the server.
local Approach=require("wicker_approach")
GetTime=clock
local function point(x,z)
    return {x=x,z=z,Get=function(self) return self.x,0,self.z end,
        DistSq=function(self,b) return (self.x-b.x)^2+(self.z-b.z)^2 end}
end
Vector3=function(x,_,z) return point(x,z) end
TheWorld={Map={IsAboveGroundAtPoint=function()return true end,IsPassableAtPoint=function()return true end,IsPointNearHole=function()return false end},
    Pathfinder={IsClear=function()return true end}}
local solids={}
TheSim={FindEntities=function() return solids end}
ACTIONS={WALKTO={id="WALKTO"}}
BufferedAction=function(_,_,native,_,pos) return {action=native,GetActionPoint=function() return pos end} end
local actor={GetPosition=function() return point(0,0) end,GetCurrentPlatform=function()end,
    GetPhysicsRadius=function()return .5 end,components={locomotor={pathcaps={}}}}
local chest={IsValid=function() return true end,GetPosition=function() return point(12,0) end,GetPhysicsRadius=function() return .5 end}
local rummage={action={id="RUMMAGE"},target=chest,IsValid=function() return true end}
local routes=Approach.new()
local f={action=rummage,startedPhase="travel"}
assert(routes:Blocked("feed_beefalo",f,"timeout",12).retry)
local first,r=routes:Detour(actor,"feed_beefalo",rummage)
assert(first and first.validfn() and first.wickerStep=="CHANGE_APPROACH" and r.tries==1)
assert(routes:Blocked("feed_beefalo",f,"timeout",12).retry)
local second=routes:Detour(actor,"feed_beefalo",rummage)
assert(second and second:GetActionPoint().z*first:GetActionPoint().z<0)
assert(not routes:Blocked("feed_beefalo",f,"timeout",12).retry)
assert(not routes:Detour(actor,"feed_beefalo",rummage))
-- A detour never ends inside another building's body (a pot beside the chest).
do
    local fresh=Approach.new()
    local free=(function() local r2=Approach.new(); r2:Blocked("t",{action=rummage,startedPhase="travel"},"timeout",12)
        return r2:Detour(actor,"t",rummage):GetActionPoint() end)()
    solids[1]={Physics={},GetPhysicsRadius=function() return .5 end,components={},
        Transform={GetWorldPosition=function() return free.x,0,free.z end}}
    fresh:Blocked("t",{action=rummage,startedPhase="travel"},"timeout",12)
    local moved=fresh:Detour(actor,"t",rummage):GetActionPoint()
    assert((moved.x-free.x)^2+(moved.z-free.z)^2>1.1^2,"detour skips the pot's footprint")
    solids[1]=nil
end
local map=TheWorld.Map
local function retryAtShore()
    local routes=Approach.new()
    routes:Blocked("collect",f,"NO_PATH",12)
    return routes:Detour(actor,"collect",rummage)
end
map.IsAboveGroundAtPoint=function(_,x,y,z)return z>=-.55 end
local along=assert(retryAtShore())
assert(along:GetActionPoint().z>=0,"reject passable visual overhang and use opposite shore")
map.IsAboveGroundAtPoint=function(_,x,y,z)return x<5 or x>7 end
assert(not retryAtShore(),"land at both ends of a passable cave chasm is not a route")
local oldGetTime=GetTime;GetTime=function()return oldGetTime()+1 end
assert(not along.validfn(),"a newly opened fissure invalidates the original native walk")
GetTime=oldGetTime
map.IsAboveGroundAtPoint=function()return true end
TheWorld.Pathfinder.IsClear=function()return false end
assert(not retryAtShore(),"respect native colliders on solid ground")
TheWorld.Pathfinder.IsClear=function()return true end
local boat={};actor.GetCurrentPlatform=function()return boat end
map.IsAboveGroundAtPoint=function()return false end
map.GetPlatformAtPoint=function()return boat end
assert(retryAtShore(),"a native walking detour on the same deck still works")
map.GetPlatformAtPoint=function(_,x)if x<6 then return boat end end
assert(not retryAtShore(),"never invent a walk between a boat and the void")
print("PASS real cave footing, same-deck approach, intact path and live route revalidation")
print("PASS task ranking, deadlines, safety margin, preemption, observed results, reload, stale callbacks and per-task retries")

-- A ripe home crop is food. While hungry she picks it before walking off to
-- forage, so the produce and its seeds do not rot in the bed.
do
    local hungry={home=true,homeDistance=2,speed=6,foodSeconds=300,need="hunger",
        field={action="harvest",distance=4,urgency=82},
        forage={distance=30,urgency=70,eta=8,reason="gather food near home"}}
    local harvest
    for _,o in ipairs(Decision.Rank(hungry)) do if o.id=="farm" then harvest=o end end
    assert(harvest and harvest.tier==3,"hungry harvest ranks with foraging")
    local forage={id="forage_supplies",target={}}
    assert(Decision.Precedence(hungry,{id="farm",target=hungry.field})==Decision.Precedence(hungry,forage))
    hungry.foodUrgent=true
    assert(Decision.Precedence(hungry,{id="farm",target=hungry.field})==4)
    hungry.need,hungry.foodUrgent=nil,nil
    assert(Decision.Precedence(hungry,{id="farm",target=hungry.field})==0,"a fed harvest stays ordinary housework")
    hungry.need="hunger"
    hungry.field={action="sow",distance=4,urgency=76}
    assert(Decision.Precedence(hungry,{id="farm",target=hungry.field})==0,"only picking food is a hunger action")
end
do
    local bed={home=true,homeDistance=2,speed=6,foodSeconds=300,field={action="fertilize",distance=3,urgency=80}}
    local o=Decision.Rank(bed)[1]
    assert(o.id=="fertilize_field" and o.tier==2,"spread fertilizer at home with field care")
    bed.field={action="fertilizer_supply",distance=3,urgency=76}
    o=Decision.Rank(bed)[1]
    assert(o.id=="fertilize_field" and o.tier==0,"fetching fertilizer waits for all other work")
end
print("core ok")

do
    local s={home=true,need="hunger",foodUrgent=true,untilDark=80}
    local search={id="forage_supplies",tier=3,target={home=true,kind="explore"}}
    local prep={id="prepare_survival",priority=3}
    local farm={id="farm",priority=0}
    local walk={action=ACTIONS.WALKTO}
    Decision.Sequence(s,{search})
    assert(not Decision.Preempt(prep,search,"travel",walk) and not Decision.Preempt(farm,search,"travel",walk))
    search.target.patch="known"
    Decision.Sequence(s,{search})
    assert(Decision.Preempt(farm,search,"travel",walk),"a known food patch is a real lead")
    search.target={kind="pickup",food=true}
    local meal={id="self_meal",tier=4}
    local jobs={search,meal}
    s.packMeal=true
    Decision.Sequence(s,jobs)
    assert(jobs[1]==meal,"eat before collecting another portion")
    s.packMeal=false
    search.target.nativeHarvest=true
    Decision.Sequence(s,jobs)
    assert(jobs[1]==search,"an accessible harvest can save the trip")
end
-- A hungrier resident never ranks her meal lower than a less hungry one.
for _,id in ipairs({"self_meal","forage_supplies"}) do
    local calm={need="hunger",commandSurvival=true}
    local urgent={need="hunger",commandSurvival=true,foodUrgent=true}
    assert(Decision.Precedence(urgent,{id=id})>=Decision.Precedence(calm,{id=id}),id)
    assert(Decision.Precedence({need="hunger",foodUrgent=true},{id=id})==4,id)
end
-- Rot in the chests feeds the beds before anything idle; only gathering waits.
do
    local Decision=require("wicker_decision")
    local s={home=true,field={action="fertilize",distance=3,urgency=80}}
    assert(Decision.Precedence(s,{id="fertilize_field",target=s.field})==0,"stocked fertilizer is field care")
    s.field.action="fertilizer_supply"
    assert(Decision.Precedence(s,{id="fertilize_field",target=s.field})==-1,"looking for more waits")
end
print("field feeding ok")

do
    local repair={home=true,homeDistance=5,speed=6,foodSeconds=400,world={free=0},
        gearRepair={kind="craft_kit",name="sewing_kit",urgent=true,reason="repair rain cover"},
        craftGoalPlan={kind="craft",name="sewing_kit",reason="make sewing kit"}}
    local function jobs()
        local choices={}
        for _,o in ipairs(Decision.Rank(repair)) do choices[o.id]=true end
        return choices
    end
    assert(not jobs().repair_gear and not jobs().craft_goal,"neither task starts the same blocked kit")
    repair.world.free=1
    assert(jobs().repair_gear and not jobs().craft_goal,"one owner for the sewing kit")
    repair.craftGoalPlan.name="axe"
    assert(jobs().repair_gear and jobs().craft_goal,"unrelated recipe stays available")
    repair.world.free=0
    repair.gearRepair={kind="sew",reason="use carried kit"}
    assert(jobs().repair_gear,"use an existing kit with no spare slot")
end

-- Rain under a partial canopy cannot dry an already saturated worker.
-- Release the existing trip home only. All other shelter rules survive.
do
    local wet={home=true,homeDistance=48,speed=6,foodSeconds=900,holdShelter=true,
        cow={distance=8,hunger=.10},plant={distance=9,stageLeft=120},field=true}
    local function offers()
        local r={}
        for _,o in ipairs(Decision.Rank(wet)) do r[o.id]=true end
        return r
    end
    assert(not offers().return_home)
    wet.rainReturn=true
    local ready=offers()
    assert(ready.return_home and not ready.feed_beefalo and not ready.tend,"only return, no optional errands")
    local going={id="return_home"}
    going.priority=Decision.Precedence(wet,going)
    local flower={id="recover_sanity",priority=3}
    assert(not Decision.Preempt(going,flower,"travel",nil,{need="sanity"}),"finish this leg after leaving the canopy")
    assert(Decision.Preempt(going,{id="survive_cold",priority=7},"travel"),"real cold still interrupts")
    assert(Decision.Preempt({id="return_home"},flower,"travel"),"ordinary trips still yield")
    wet.hounds=true
    assert(not offers().return_home,"never bring a pack home")
    local old=TheWorld
    TheWorld={state={isday=true,israining=true}}
    local rain=require("wicker_rain")
    local pct,incoming=1,.15
    local actor={components={moisture={GetMoisturePercent=function() return pct end,
        GetMoistureRate=function() return incoming end}}}
    assert(rain.SoakedThrough(actor),"full wetness under partial protection")
    incoming=0
    assert(not rain.SoakedThrough(actor),"stay where drying is possible")
    incoming,pct=.15,.9
    assert(not rain.SoakedThrough(actor),"still gaining protection")
    pct,TheWorld.state.isday=1,false
    assert(not rain.SoakedThrough(actor),"do not leave the light at night")
    TheWorld=old
end
