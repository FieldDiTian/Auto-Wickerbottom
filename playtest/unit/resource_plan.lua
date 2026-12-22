package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local A=require("robot/resource_account")
local P=require("robot/resource_plan")
local World=require("robot/world")
local function eq(a,b) assert(a==b,tostring(a).." ~= "..tostring(b)) end

-- No cursor, gear, ground or inaccessible stack can pay a recipe. Reserve
-- store units first, including when the reserve exceeds visible stock.
local w=World.New("test",10,{})
World.Add(w,"bag","a",4,1)
World.Add(w,"store","a",3,2)
World.Add(w,"ground","a",12,3)
World.Add(w,"bag","a",12,3)
World.Add(w,"equipped","a",1,4)
World.Add(w,"transit","a",7,5)
World.Add(w,"blocked","a",8,6)
w.reserved.a=5
local bag,store=World.Spendable(w,"a",11)
eq(bag,2);eq(store,0)
local _,status=World.Count(w,"store","b",11)
eq(status,"unknown")
_,status=World.Count(w,"bag","a",13)
eq(status,"expired")
World.Add(w,"bag","food",1,9,nil,nil,.5)
_,status=World.Count(w,"bag","food",11)
eq(status,"expired")
local items={{GUID=1,prefab="a",components={stackable={StackSize=function() return 4 end}}},
    {GUID=2,prefab="a",components={stackable={StackSize=function() return 3 end}}},
    {GUID=3,prefab="a",components={inventoryitem={islockedinslot=true}}}}
local raw,held=A.Live({eachStock=function(_,visit)
    visit(items[1],true);visit(items[2],false);visit(items[2],false);visit(items[3],true)
end})
local net,carried=A.Net(raw,held,function() return 5 end)
eq(raw.a,7);eq(held.a,4);eq(net.a,2);eq(carried.a,2)
net,carried=A.Net(raw,held,function() return 9 end)
eq(net.a,-2);eq(carried.a,0)

-- Distinct consumers compete for the same existing intermediate. A
-- two-unit batch can cover both remaining bills with one payment.
local recipes={
    left={ingredients={{type="binding",amount=2},{type="a",amount=2}}},
    right={ingredients={{type="binding",amount=1},{type="rare",amount=1}}},
    binding={ingredients={{type="a",amount=3}},numtogive=2},
    recursive={ingredients={{type="recursive",amount=1}}},
    broken={ingredients={{type="binding",amount=1},{type="missing",amount=1}}},
}
local function get(k) return recipes[k] end
local inter={binding=true,recursive=true,missing=true}
recipes.reusable={ingredients={{type="press",amount=0},{type="a",amount=1}}}
local repeated=P.Expand({{name="reusable",id="one"},{name="reusable",id="two"}},{},get,inter)
eq(repeated.due.press,1);eq(repeated.due.a,2)
local jobs={{name="broken",id="bad"},{name="recursive",id="cycle"},
    {name="left",id="main"},{name="right",id="next",forecast=true,branch="route"},
    {name="left",id="other",forecast=true,branch="route"},{name="right",id="next"},
    {name="right",id="gone",cancelled=true}}
local plan=P.Expand(jobs,{binding=1,a=5},get,inter)
eq(#plan.bills,2);eq(plan.errors.bad,"missing_recipe:missing")
eq(plan.errors.cycle,"recipe_cycle:recursive")
eq(plan.due.a,5);eq(plan.total.a,5);eq(plan.total.binding,1)
eq(plan.total.rare,1);eq(plan.due.rare,nil)
eq(P.Pickup(plan,"rare",0,2,6,2,false),1)
eq(P.Pickup(plan,"rare",0,20,6,2,false),nil)
eq(P.Pickup(plan,"rare",0,2,6,1,false),nil)
eq(P.Pickup(plan,"rare",1,2,6,2,false),nil)
local floor={due={branch=1},total={branch=3}}
P.Floor(floor,{branch=2,seed=3,loot=1})
eq(floor.total.branch,3);eq(floor.due.seed,nil)
eq(P.Pickup(floor,"seed",0,2,6,2,false,{units=2}),2)
eq(P.Pickup(floor,"seed",0,2,6,2,false,{life=5,returnTime=5}),nil)
eq(P.Pickup(floor,"loot",0,2,6,2,false,{freshness=.1}),nil)
eq(P.Pickup(floor,"loot",0,2,6,2,false,{window=1}),nil)
eq(P.Pickup(floor,"loot",0,2,6,0,true),1)
eq(P.Pickup(floor,"loot",0,2,6,0,false),nil)
eq(P.Pickup(floor,"loot",0,2,6,2,false,{unsafe=true}),nil)
eq(P.Pickup(floor,"loot",0,2,6,2,false,{urgent=true}),nil)
eq(P.Pickup(floor,"loot",0,2,6,2,false,{heavy=true}),nil)
local tool={name="cutter",id="work/1",needs={a=2}}
plan.tools={CUT=tool}
plan.claims=P.Allocate({tool,plan.bills[1],plan.bills[2]},{a=3,binding=1,rare=1})
eq(plan.claims.held.a,3);eq(plan.claims.byID.main.short.a,4)
eq(plan.claims.held.rare,nil)
eq(P.ProtectedFor(plan,"left").a,2)
eq(P.ProtectedFor(plan,"cutter").a,1)
eq(P.ProtectedFor(plan,"unrelated").a,3)
tool.cancelled=true
local released=P.Allocate({tool},{a=3})
eq(released.free.a,3);eq(released.held.a,nil)
local m={current={run=3,id="worker"},pending={token=7}}
local debit={owner="main",product="left",cost={a=2}}
assert(not P.Commit(m,6,debit))
local ticket=P.Commit(m,7,debit)
assert(ticket and not P.Commit(m,7,debit))
plan.pending=P.Pending(m)
plan.available={a=8,binding=1}
plan.requests={plan.bills[1]}
plan.claims=P.Assign(plan.requests,plan.available,plan.pending)
eq(plan.claims.held.a,5)
eq(P.ProtectedFor(plan,"left").a,2)
eq(P.ProtectedFor(plan,"left",ticket).a,0)
eq(P.ProtectedFor(plan,"other",nil,true).a,2)
assert(not P.Release(plan,6))
m.current.run=4
assert(not P.Pending(m))
assert(not P.Release(plan,{token=7,run=3}))
eq(P.ProtectedFor(plan,"other",ticket,true).a,2)
eq(P.ProtectedFor(plan,"left",ticket,true,"intruder").a,2)
assert(P.Release(plan,ticket) and not P.Release(plan,ticket))
eq(P.ProtectedFor(plan,"other",nil,true).a,0)
eq(P.ProtectedFor(plan,"other").a,5)
assert(not P.Pending({current=m.current}),"reload cannot resurrect an old debit")
local same={{id="one/3",source="one",name="identical",needs={a=3}},
            {id="two/4",source="two",name="identical",needs={a=2}}}
local view={tools={},bills=same,requests=same,available={a=4},claims=P.Allocate(same,{a=4})}
eq(P.ProtectedFor(view,"identical",nil,false,"one").a,1)
eq(P.ProtectedFor(view,"identical",nil,false,"two").a,3)
eq(P.ProtectedFor(view,"identical",nil,false,"three").a,4)
eq(P.ProtectedFor(view,"identical",nil,true,"player_order").a,0)
m.current.id="two"
m.pending={token=7}
assert(not P.Commit(m,7,{worker="one",cost={a=1}}))
m.pending={token=7}
local newer=P.Commit(m,7,{worker="two",product="identical",owner="two/4",cost={a=1}},view)
assert(newer and not P.Release(view,ticket))
eq(P.ProtectedFor(view,"identical",newer,false,"two").a,3)
eq(P.ProtectedFor(view,"identical",nil,true,"player_order").a,1)
assert(P.Release(view,newer))
local hits,unknown=P.Workload({wood=4,bark=1}, {
    {hits=6,outputs={wood=3,bark=1}},
    {hits=5,outputs={bark=2}},
    {hits=2,outputs={wood=1}}})
eq(hits,8);eq(unknown,0)
hits,unknown=P.Workload({ore=1,stone=3},{{hits=5,outputs={stone=3,ore=1}}})
eq(hits,5);eq(unknown,0)
hits,unknown=P.Workload({ore=1},{{hits=1,outputs={stone=10}}})
eq(hits,1);eq(unknown,1)
eq(P.Capacity({blade={40,2},spare={3}},function(k) return k=="blade" and 1 or 0 end),5)
local needs={
    {id="weak",uses=1,work=20,needs={x=1},deadline=2},
    {id="late",uses=0,work=9,needs={x=1},deadline=8},
    {id="early",uses=0,work=5,needs={x=1},deadline=4}}
P.ToolOrder(needs,{x=1})
eq(needs[1].id,"early");eq(needs[2].id,"late")
needs[1].uses=5
P.ToolOrder(needs,{x=1})
eq(needs[1].id,"late")
local yields=require("wicker_yields")
ACTIONS={MINE={id="MINE"},CHOP={id="CHOP"}}
local rock={prefab="rock1",IsValid=function() return true end,components={
    workable={GetWorkAction=function() return ACTIONS.MINE end,CanBeWorked=function() return true end},
    lootdropper={loot={"stone","stone"},chanceloot={{prefab="rare",chance=.5}}}}}
local function rare(k) if k=="rare" then return 1 end end
eq(yields.Product(rock,"MINE",rare),nil)
rock.components.lootdropper.loot[3]="rare"
eq(yields.Product(rock,"MINE",rare),"rare")
eq(yields.Product(rock,"MINE",function(k) return 3,k=="rare" and 1 or 0 end),"rare")
eq(yields.Product(rock,"MINE",function() return 3 end),"stone")
print("PASS resource accounts, ordered recipe expansion and allocation")
