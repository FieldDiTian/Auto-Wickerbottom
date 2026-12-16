-- Offline planner checks. No live action or prefab spawns.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function() return 1 end
TUNING={TOTAL_DAY_TIME=480}
TheWorld={state={cycles=1,time=0},meta={session_identifier="one"},components={wicker_survivor={}}}
dofile(assert(os.getenv("DST_SCRIPTS")).."/class.lua")
local Rule=require("robot/rule")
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
local wood={id="oak",action="CHOP",prefab="evergreen",tool="axe",obtain={twigs=2,flint=1},seconds=4,target={}}
local function supply(n,pick)
    return Supply.Tree(origin,T.Start({["facility:storage"]=1,["store:twigs"]=n,["bag:flint"]=1}),
        {},{wood,pick},"log",2)
end
local path,status,slices=solve(supply(2))
assert(path=="FETCH/twigs/2>build/axe>work/oak>loot/oak>return/log>deposit/log" and slices>1)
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
for i=1,215 do Atlas.Observe(brain,{danger="fire"},{x=i*4,z=0}) end
local map=Atlas.Export(TheWorld)
assert(#map.keys==192 and #Atlas.Query(map,"danger",1)==192 and #Atlas.Query(map,"danger",8)==0)
TheWorld.meta.session_identifier="two"
assert(#Atlas.Local(TheWorld).keys==0)
Atlas.Receive(TheWorld,map.shard,"invalid",map)
assert(not Atlas.Local(TheWorld).peers[map.shard])
Atlas.Receive(TheWorld,map.shard,"one",map)
assert(Atlas.Local(TheWorld).peers[map.shard])
print("PASS planner_040")
