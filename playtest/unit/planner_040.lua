-- Offline planner checks. No live action or prefab spawns.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function() return 1 end
TUNING={TOTAL_DAY_TIME=480}
TheWorld={state={cycles=1,time=0},meta={session_identifier="one"},components={wicker_survivor={}}}
dofile(assert(os.getenv("DST_SCRIPTS")).."/class.lua")
local Rule=require("robot/rule")
require("wicker_autonomy").Configure(true,"planner-test")
local K=require("robot/knowledge")
local T=require("robot/transition")
local World=require("robot/world")
local Atlas=require("robot/atlas")
local Search=require("robot/goap")
local HTN=require("robot/htn")
local Supply=require("robot/supply")
local Nutrition=require("robot/nutrition")
local Proposal=require("robot/proposal")
local Goals=require("robot/goals")
local Experience=require("components/wicker_experience")
local model=Experience(TheWorld)
TheWorld.components.wicker_experience=model
model:SetLearning(true)
for _,r in ipairs(Rule.Examples()) do
    assert(Rule.Validate(r))
    assert(K.Guide(r.source:match("^[^ ]+")),r.source)
end
local r=Rule.Egg("meat")
r.consume["bag:meat"]=-1
assert(not Rule.Validate(r))
local count=0
for _ in pairs(require("robot/guide_index")) do count=count+1 end
assert(count==1996,count)
local w=World.New("local",1,{season="autumn",health=85})
World.Add(w,"bag","twigs",2,1)
World.Add(w,"ground","twigs",2,1)
World.Add(w,"blocked","twigs",4,2)
World.Add(w,"store","twigs",3,3)
World.Add(w,"transit","twigs",5,4)
w.reserved.twigs=4
assert(w.available.twigs==5 and w.ground.twigs==nil)
assert(select(2,World.Count(w,"store","flint",1))=="unknown")
w.closed.store=true
assert(World.Count(w,"store","flint",1)==0)
assert(select(2,World.Count(w,"store","twigs",4))=="expired")
local root=T.FromWorld(w,{})
assert(root.q["bag:twigs"]==1 and root.q["store:twigs"]==0 and w.store.twigs==3)
local fact={["bag:monstermeat"]=1,["flag:ordinary_bird"]=1,["flag:accepts_meat"]=1,["facility:birdcage"]=1}
local meal=Rule.Egg("monstermeat")
local a=T.Start(fact)
local b=assert(T.Apply(a,meal))
assert(b.q["ground:bird_egg"]==1 and not b.q["bag:bird_egg"] and b.q["bag:monstermeat"]==0)
assert(not T.Apply(b,meal) and not T.Apply(a,meal,true) and a.q["bag:monstermeat"]==1 and not a.q["ground:bird_egg"])
assert(select(2,T.Apply(T.Start(fact,{expires={["bag:monstermeat"]=2}}),meal))=="perished")
assert(select(2,T.Apply(T.Start(fact,{busy={["facility:birdcage"]=1}}),meal))=="busy")
meal.slots=1
assert(select(2,T.Apply(T.Start(fact,{free=0}),meal))=="full")
meal.daylight=true
assert(select(2,T.Apply(T.Start(fact,{day=480,phase="day",untilDark=2,night=60}),meal))=="dark")
local origin={source="local",reason="order",exit="supplied"}
local function solve(tree)
    local q=Search.New(tree,model)
    local slices=0
    repeat
        local p=Search.Resume(q,8,2)
        slices=slices+1
        if p.status~="budget" then
            local path=table.concat(p.path,">")
            print(p.status,path,p.expanded,slices)
            return path,p.status,slices
        end
        assert(not p.capped and slices<1500)
    until false
end
local wood={id="oak",action="CHOP",prefab="evergreen",tool="axe",obtain={twigs=2,flint=1},hand=false,seconds=4,target={}}
local function supply(n,pick)
    return Supply.Tree(origin,T.Start({["facility:storage"]=1,["store:twigs"]=n,["bag:flint"]=1}),
        {},{wood,pick},"log",2)
end
local path,status,slices=solve(supply(2))
assert(path=="FETCH/twigs/2>build/axe>equip/axe>work/oak>loot/oak>return/log>deposit/log" and slices>1)
assert(select(2,solve(supply(1)))=="unavailable")
assert(solve(supply(2,{id="drop",action="PICKUP",seconds=1,target={}}))=="take/drop>return/log>deposit/log")
assert(not Goals.Stock({targets={log=6},counts={log=6}},"log"))
assert(not Goals.For({home={}},"resources",{kind="CHOP",item="log"},"routine"))
assert(Goals.Stock({targets={log=6},counts={log=3}},"log").quantity==3)
local unknown=HTN.New(origin,T.Start({}),{["bag:stone"]=1})
unknown.unknown["bag:stone"]=true
assert(select(2,solve(unknown))=="unknown")
unknown.state.q["bag:stone"]=1
assert(select(2,solve(unknown))=="achieved")
-- A dense forest must not starve the frame budget. Preserve alternatives
-- which are slower but safer, consume less durability, or use another tool.
local grove={}
for i=1,160 do grove[i]={group="axe",id=tostring(i),seconds=i,cost=5+i,hits=3} end
grove[161]={group="axe",id="risk",seconds=6,cost=2,hits=3}
grove[162]={group="dig",id="stump",seconds=7,cost=12,hits=3}
grove[163]={group="axe",id="wear",seconds=3,cost=8,hits=1}
local kept=require("robot/goap").Frontier(grove)
assert(#kept==4 and kept[1].id=="1" and kept[2].id=="risk" and kept[3].id=="stump" and kept[4].id=="wear")
local function cook(ice,meat,egg)
    local state=T.Start(fact)
    state.q["bag:monstermeat"],state.q["bag:ice"],state.q["bag:bird_egg"]=meat,ice,egg
    state.q["bag:carrot"],state.q["facility:pot"]=1,1
    return Nutrition.Tree(origin,state,{}, {item={prefab="monstermeat"}},{
        {product="perogies",need={monstermeat=1,bird_egg=1,carrot=1,ice=1},seconds=20},
        {product="perogies",need={monstermeat=1,bird_egg=2,carrot=1},seconds=20}})
end
assert(solve(cook(1,3,0)):find("cook/perogies/1",1,true))
local alt=solve(cook(0,3,0))
assert(select(2,alt:gsub("feed/",""))==2 and select(2,alt:gsub("PICKUP/",""))==2 and alt:find("cook/perogies/2",1,true))
assert(select(2,solve(cook(0,2,0)))=="unavailable")
assert(not solve(cook(0,1,2)):find("feed/"))
local h,s={},{world=w}
local opts={{id="a",target={name="a"},seconds=1,action="walk",entity="grass"},
    {id="b",target={name="b"},seconds=4,action="walk",entity="rock"}}
local function winner()
    local choice,report=Proposal.Select(h,s,"site",origin,opts)
    assert(choice.name==report.path)
    print("selected",report.first,report.cost)
    return report
end
local one=winner()
assert(one.first=="a")
Proposal.Result(model,one,"interrupted",99,"danger")
Proposal.Result(model,one,"failed",99,"inventory opened")
assert(not model.models[one.estimate].failure)
for i=1,2 do Proposal.Result(model,one,"confirmed",10,"arrived") end
assert(winner().first=="b")
local new=Experience(TheWorld)
new:OnLoad(model:OnSave())
TheWorld.components.wicker_experience=new
assert(winner().first=="b")
new:SetLearning(false)
assert(winner().first=="a" and new:Predict(one.estimate,"seconds",1)==1)
assert(not Goals.Fast({playerOrder={kind="cook",id=2}},nil,{id="resources"}))
local brain={actor={GetPosition=function() return {x=1,z=2} end},house={}}
-- E06 raised the atlas from 192 to 512 remembered points.
for i=1,540 do Atlas.Observe(brain,{danger="fire"},{x=i*4,z=0}) end
local map=Atlas.Export(TheWorld)
assert(#map.keys==512 and #Atlas.Query(map,"danger",1)==512 and #Atlas.Query(map,"danger",8)==0)
TheWorld.meta.session_identifier="two"
assert(#Atlas.Local(TheWorld).keys==0)
Atlas.Receive(TheWorld,map.shard,"invalid",map)
assert(not Atlas.Local(TheWorld).peers[map.shard])
Atlas.Receive(TheWorld,map.shard,"one",map)
assert(Atlas.Local(TheWorld).peers[map.shard])
print("PASS planner_040")

local pantry=World.New("1",1,{})
pantry.closed.store=true
pantry.partial.store=true
assert(select(2,World.Count(pantry,"store","fish",1))=="unknown")
World.Add(pantry,"bag","fish",3,7,nil,"pocket",1)
World.Add(pantry,"store","fish",2,8)
pantry.reserved.fish=3
local usable,stored=World.Spendable(pantry,"fish",1)
assert(usable==2 and stored==0)
assert(select(2,World.Count(pantry,"bag","fish",2))=="expired")

local travel=T.Start({["actor:hunger"]=3},{burn=1,day=480,untilDark=1,night=90,light=0,exposed=true})
local walk=Rule.New("cross","path","WALKTO",{seconds=2})
assert(select(2,T.Apply(travel,walk))=="light")
travel.light=2
assert(T.Apply(travel,walk).q["actor:hunger"]==1)
travel.burn=2
assert(select(2,T.Apply(travel,walk))=="hunger")
local swap=T.Start({["bag:raw"]=1},{free=0,capacity={["bag:raw"]=1,["bag:meal"]=1},
    occupied={["bag:raw"]=1,["bag:meal"]=0},room={["bag:raw"]=0,["bag:meal"]=0}})
local roast=Rule.New("roast","raw","COOK",{seconds=1,consume={["bag:raw"]=1},produce={["bag:meal"]=1}})
assert(T.Apply(swap,roast).free==0 and swap.q["bag:raw"]==1)

local active=Atlas.Local(TheWorld)
Atlas.Observe(brain,{danger="fire"},{x=10,z=0})
local route=Atlas.RouteMap(TheWorld,active)
assert(Atlas.Cost(route,{x=0,z=0},{x=20,z=0},6)>Atlas.Cost(route,{x=0,z=0},{x=0,z=20},6))
Atlas.Forget(active,"danger",{x=10,z=0})
assert(#Atlas.Query(active,"danger",1)==0)

local dispatch={origin={source="survival",reason="hunger"}}
local primitive=Proposal.Submitted(s,dispatch,{status="unavailable",method="meal",search=12},
    "EAT","carrot",nil,"EAT")
assert(primitive.first=="EAT/carrot" and primitive.estimate and primitive.method=="native")
local planned={status="found",first="work/oak",action="CHOP",entity="evergreen",estimate="test",search=15}
local equip=Proposal.Submitted(s,dispatch,planned,"EQUIP","axe")
assert(equip.estimate~="test" and equip.first=="EQUIP/axe" and equip.requested=="work/oak")
local acquired=Proposal.Submitted(s,dispatch,planned,"CHOP","evergreen")
assert(acquired.estimate=="test" and acquired.first=="work/oak")
Proposal.Result(new,acquired,"confirmed",4)
assert(not new.models.test)

local sourceCandidates={
    {target={name="a"},id="feed",seconds=9,origin={source="local",reason="feeding",exit="fed"}},
    {target={name="b"},id="read",seconds=1,origin={source="local",reason="books",exit="returned"}}}
local selected,why=Proposal.Select(h,s,"subject",origin,sourceCandidates)
assert(selected.name=="b" and why.goal=="books" and why.exit=="returned")

local inspect=HTN.New(origin,T.Start({}),{["bag:flint"]=1})
inspect.unknown["bag:flint"]="expired"
local probe={}
local rejected,reason=Proposal.Solve(probe,s,"probe",inspect)
assert(not rejected and reason.status=="unknown" and probe.pendingInspection=="bag:flint")
do
    local clock=GetTime
    local other=HTN.New(origin,T.Start({}),{["ground:spoiled_food"]=1})
    other.unknown["ground:spoiled_food"]="expired"
    local wakes=0
    probe.wakeForDecision=function() wakes=wakes+1 end
    for frame=1,60 do
        GetTime=function() return 1+frame/30 end
        probe.pendingInspection=nil
        Proposal.Solve(probe,s,"ground",other)
        Proposal.Solve(probe,s,"probe",inspect)
        assert(not probe.pendingInspection and wakes==0,"alternating unknown facts retriggered a full scan")
    end
    GetTime=function() return 3.1 end
    Proposal.Solve(probe,s,"ground",other)
    assert(probe.pendingInspection=="ground:spoiled_food" and wakes==1)
    GetTime=clock
end
local held=HTN.New(origin,T.Start({["bag:twigs"]=1,["store:twigs"]=2}),{["bag:twigs"]=2})
held:Acquire("twigs",2,{})
assert(solve(held)=="FETCH/twigs/1")

local carry=Supply.Tree(origin,T.Start({["bag:log"]=1,["facility:storage"]=1}),{},{}, "log",8)
assert(solve(carry)=="return/log>deposit/log")
local home=Supply.Tree(origin,T.Start({["bag:log"]=1,["flag:home"]=1,["facility:storage"]=1}),{},{}, "log",0)
assert(solve(home)=="deposit/log")
local worn={id="worn",action="CHOP",prefab="evergreen",tool="axe",hits=4,uses=3,held=true,hand=true,seconds=4,target={}}
local blocked=Supply.Tree(origin,T.Start({["facility:storage"]=1}),{},{worn},"log",3)
assert(select(2,solve(blocked))=="unavailable")
local mixed=T.Start(fact)
mixed.q["bag:cookedmonstermeat"]=1
mixed.q["bag:carrot"],mixed.q["bag:meat"],mixed.q["facility:pot"]=1,1,1
local exchange={variants={{item={prefab="monstermeat"}},{item={prefab="cookedmonstermeat"}}}}
local dish={product="perogies",need={bird_egg=2,carrot=1,meat=1},seconds=20}
local paid=solve(Nutrition.Tree(origin,mixed,{},exchange,{dish}))
assert(paid:find("feed/monstermeat",1,true) and paid:find("feed/cookedmonstermeat",1,true))

do
    local original=Search.Plan
    local wakes=0
    local h={wakeForDecision=function() wakes=wakes+1 end}
    local owner=TheWorld.components.wicker_survivor
    owner.machine={pending={}}
    Search.Plan=function() return {status="budget",expanded=2,path={}} end
    local function retry(key,source)
        Proposal.Solve(h,{},key,{rules={},byID={},origin=source and {source=source} or origin,goal={}})
    end
    retry("supply");retry("resources")
    retry("field");retry("timber")
    assert(wakes==0,"no background rerank during a native action")
    retry("meal");assert(wakes==1,"immediate needs still wake")
    owner.machine.pending.ok=false;retry("resources")
    owner.machine.pending=nil;retry("supply")
    assert(wakes==3,"receipts and idle searches still wake")
    owner.machine.pending={}
    retry("field","guide");retry("timber","safety");retry("kitchen","survival")
    assert(wakes==6,"priority work still wakes during an unrelated walk")
    owner.machine.pending.ok=true
    retry("field")
    assert(wakes==7,"resume field search on completion")
    owner.machine.pending=nil
    Search.Plan=original
end
