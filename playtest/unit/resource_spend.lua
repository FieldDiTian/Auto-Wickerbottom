package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local S=require("robot/resource_spend")
local P=require("robot/resource_plan")
local actor={}
local floor,n=1,4
local function yes() return true end
local ii={owner=actor,GetGrandOwner=function(self) return self.owner end}
local item={prefab="material",IsValid=yes,components={inventoryitem=ii,
    stackable={StackSize=function() return n end}}}
local h={actor=actor,reserved=function(_,k) return k=="material" and floor or 0 end}
function h:eachStock(visit,accessible)
    assert(accessible)
    visit(item,true)
end
local row={source="craft_goal",id="next",name="tool",needs={material=2}}
local plan={available={material=3},requests={row}}
plan.claims=P.Allocate(plan.requests,plan.available)
h.resourcePlanFacts=plan
local a={action={id="GIVE"},invobject=item,target={components={}}}
local task={id="trade",tier=1,run=7}
local machine={pending={token=10},current=task}
local W=require("robot/world")
local w=W.New("forest",0,actor)
W.Add(w,"bag","material",2,1)
W.Add(w,"store","material",2,2)
w.reserved.material=1
local bag,store=W.Spendable(w,"material",0,h)
assert(bag==1 and store==0,"apply floor and claims once across bag and store")
assert(not S.Prepare(h,{action={id="CONSTRUCT"},invobject=item},task))
local drop={action={id="DROP"},invobject=item,options={wholestack=true}}
assert(not S.Prepare(h,drop,task))
drop.options.wholestack=false
assert(S.Prepare(h,drop,task))
assert(S.Prepare(h,{action={id="STORE"},target={components={occupiable=true}},invobject=item},{id="birds"}))
local bill=assert(S.Prepare(h,a,task))
local smoke={action={id="SMOTHER"},invobject=item}
assert(S.Prepare(h,smoke,task).cost.material==1)
assert(not S.Prepare(h,{action=smoke.action},task))
floor=2
assert(select(2,S.Prepare(h,smoke,task))=="reserved:material")
floor=1
assert(bill.cost.material==1)
bill.ticket=P.Commit(machine,10,bill,plan)
bill.active=function() return P.Pending(machine)==bill.ticket end
assert(S.Hold(h,"material")==4)
assert(S.Validate(h,a,bill,function() return S.Hold(h,"material")==3 end))
assert(not h.validatingSpend and S.Hold(h,"material")==4)
floor=2
assert(select(2,S.Validate(h,a,bill))=="reserved:material")
floor=1
ii.islockedinslot=true
assert(not S.Validate(h,a,bill))
ii.islockedinslot=nil
assert(not pcall(S.Validate,h,a,bill,function() error("native exception") end))
assert(not h.validatingSpend)
machine.pending=nil
assert(not S.Validate(h,a,bill))
assert(P.Release(plan,bill.ticket))
assert(S.Hold(h,"material")==3)
a.target.components.trader={IsAcceptingStacks=yes}
assert(select(2,S.Prepare(h,a,task))=="reserved:material")
a.target.components.inventory={CanAcceptCount=function() return 1 end}
assert(S.Prepare(h,a,task).cost.material==1)
n=3
assert(not S.Prepare(h,a,task))
h.origin={source="guide"}
assert(S.Prepare(h,a,task))
floor=3
assert(not S.Prepare(h,a,task),"guide priority must not spend the household floor")
floor=1
h.origin=nil
local batch={"material","material","material","material"}
n=6
assert(not S.Batch(h,batch,false))
n=7
assert(S.Batch(h,batch,false))
n=3
assert(S.Batch(h,batch,true))
floor=2
assert(not S.Batch(h,batch,true),"a new reserve before COOK must abort the batch")
local o={id=4}
h.playerOrder=o
TheWorld={components={wicker_survivor={playerOrder=o}}}
local job={intent="order",orderId=4}
assert(S.Order(h,job))
o.cancel=true
assert(not S.Order(h,job))
assert(not S.Prepare(h,{action={id="STORE"},invobject=item},task))
local paid=0
local permission=require("wicker_craft_permission")
actor.components={builder={IsBuildBuffered=function() return paid>0 end,
    BufferBuild=function() paid=paid+1 end}}
local recipe={name="test_structure"}
assert(not permission.Buffer(h,recipe,function() return false end))
assert(permission.Buffer(h,recipe,yes) and paid==1)
assert(permission.Buffer(h,recipe,function() error("prepaid") end) and paid==1)
print("PASS direct spend, stack trader, cancellation, kitchen floors and buffered payment")
