-- Exercise the stock-selection and READ guards with actual book planning.
-- Entity queries below use Euclidean radius and the game's tag-filter order.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4
FRAMES=1/30
TUNING=setmetatable({BOOK_USES_SMALL=3,BOOK_USES_LARGE=5,SANITY_LARGE=33,SANITY_HUGE=50,
    TOTAL_DAY_TIME=480,SANITY_BECOME_SANE_THRESH=.175},{__index=function()return 10 end})
ACTIONS={READ={id="READ"},WALKTO={id="WALKTO"}}
local function yes()return true end
local function no()return false end
function shallowcopy(t)local u={} for k,v in pairs(t)do u[k]=v end return u end
local vector={}
vector.__index=vector
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},vector) end
function vector.__add(a,b)return Vector3(a.x+b.x,0,a.z+b.z) end
function vector.__sub(a,b)return Vector3(a.x-b.x,0,a.z-b.z) end
function vector.__mul(a,n)return Vector3(a.x*n,0,a.z*n) end
function vector:DistSq(p)return (self.x-p.x)^2+(self.z-p.z)^2 end
function vector:Dist(p)return math.sqrt(self:DistSq(p)) end
function vector:Get()return self.x,0,self.z end

local origin=Vector3(0,0,0)
local pos,plants,stock,pass,clock=origin,{},{},yes,0
function GetTime()return clock end
TheSim={}
local function any(v,tags)
    for _,t in ipairs(tags or {}) do if v:HasTag(t) then return true end end
    return false
end
function TheSim:FindEntities(x,y,z,r,must,cant,one)
    local out={}
    for _,v in ipairs(plants) do
        local accept=v:IsValid() and (v.pos.x-x)^2+(v.pos.z-z)^2<=r*r and not any(v,cant) and (not one or any(v,one))
        for _,t in ipairs(must or {}) do if not v:HasTag(t) then accept=false end end
        if accept then out[#out+1]=v end
    end
    return out
end
local effects={}
local owner={Record=function(_,event,task,reason,at) if event=="book_result" then effects[#effects+1]=at end end}
TheWorld={state={cycles=0,time=0},components={wicker_survivor=owner,wicker_hearth={}},
    Map={IsPassableAtPoint=function(_,x,y,z)return pass(x,z) end,IsAboveGroundAtPoint=yes,
        IsPointNearHole=no,IsGroundTargetBlocked=no},
    Pathfinder={IsClear=yes}}
package.loaded.wicker_dark={WorkAccess=yes}
package.loaded.wicker_field_safety={SafeAt=function(_,p)return pass(p.x,p.z) end}
local Books=require("wicker_books")
local actor={components={},HasTag=no,IsValid=yes,GetPosition=function()return pos end,
    GetDistanceSqToInst=function(_,v)return pos:DistSq(v:GetPosition()) end,
    GetBufferedAction=function()end,DoTaskInTime=function()end}
AllPlayers={actor}
local inv={GetNumSlots=function()return 1 end,GetOverflowContainer=function()end}
actor.components.inventory=inv
actor.components.locomotor={GetRunSpeed=function()return 6 end}
actor.components.sanity={current=225,max=250,GetMaxWithPenalty=function()return 250 end}
actor.components.reader={GetSanityPenaltyMultiplier=function()return 1 end}
local f={current=2,total=5,GetUses=function(self)return self.current end,GetPercent=function(self)return self.current/self.total end}
local book={GUID=5654,prefab="book_silviculture",IsValid=yes,HasTag=function(_,tag)return tag=="book" end,
    components={inventoryitem={owner=actor,GetGrandOwner=function()return actor end},book={read_sanity=-33},finiteuses=f}}
function inv:GetItemInSlot(slot)if slot==1 then return book end end
function inv:GetItemSlot(v)if v==book then return 1 end end
local action
function BufferedAction(_,target,id,item,point)
    return {target=target,action=id,item=item,pos=point,
        AddSuccessAction=function(self,fn)self.success=fn end,AddFailAction=function(self,fn)self.fail=fn end}
end
actor.components.playeractionpicker={GetInventoryActions=function()return {BufferedAction(actor,nil,ACTIONS.READ,book)} end}
local h={actor=actor,nearby={},stores={},available=yes,reserved=function()return 0 end,
    eachStock=function(_,fn)fn(book,true) end,counts=function()return stock end,
    target=function(_,name)return name=="twigs" and 1 or 0 end,
    findAction=function(acts)return acts[1] end,submit=function(a)action=a end}
local function plant(name,product,x,z,ready)
    local v={GUID=100+#plants,prefab=name,pos=Vector3(x,0,z),tags={plant=true,silviculture=true},
        components={},IsValid=function(self)return not self.gone end,IsInLimbo=no}
    function v:GetPosition()return self.pos end
    function v:HasTag(t)return self.tags[t] or (t=="pickable" and self.components.pickable.canbepicked) end
    function v:HasOneOfTags(...)return any(self,{...}) end
    v.HasAnyTag=v.HasOneOfTags
    v.Transform={GetWorldPosition=function()return v.pos:Get() end}
    local p={product=product,task={},canbepicked=ready or false,caninteractwith=true,targettime=1000}
    p.CanBePicked=function(self)return self.canbepicked end
    v.components.pickable=p
    plants[#plants+1]=v
    return v
end
-- Each observation is a later decision pass. Pass keep to exercise the
-- routine-choice window instead of starting a fresh choice.
local function observe(danger,keep)
    clock=clock+.05
    if not keep then h.bookChoice=nil end
    return Books.Observe(h,{home=origin,counts=stock,danger=danger})
end
local function work(plan)
    action=nil
    return Books.Work(h,{home=origin,counts=stock},plan)
end
local function covers(p,list)
    local n=0
    for _,v in ipairs(list) do if v.pos:DistSq(p)<=900 then n=n+1 end end
    return n
end
local wanted=plant("sapling","twigs",-16,0)
local all={wanted}
for i=-2,2 do all[#all+1]=plant("grass","cutgrass",43.8,i*.2) end
local mature=plant("grass","cutgrass",6,0,true)
local wrong=plant("berrybush","berries",6,1)
wrong.tags.silviculture=nil
local barren=plant("grass","cutgrass",8,0)
barren.tags.barren=true
stock.cutgrass=40
assert(not observe("pursuit"),"an emergency interrupts optional book work")
actor.components.sanity.current=130
assert(not observe() and h.bookSanityTarget,"spatial coverage cannot bypass the reading sanity reserve")
actor.components.sanity.current=225
f.current=1;assert(not observe(),"final use must stay intact")
f.current=2
local plan=assert(observe())
assert(plan.growth.coverage==6 and covers(plan.point,all)==6,"one deficient twig must position the read to cover five fully stocked grasses too")
assert(observe(nil,true)==plan,"reuse the routine book choice within its window")
f.current=1
assert(not observe(nil,true),"drop a cached choice once its book cannot be read")
f.current=2
assert(not observe(nil,true),"an empty choice holds until its window ends")
clock=clock+3
plan=assert(observe(nil,true),"replan the routine choice after its window")
assert(plan.growth.coverage==6 and covers(plan.point,all)==6)
assert(not observe("pursuit",true),"danger bypasses the routine window")
assert(plan.growth.expected.twigs==1 and not plan.growth.expected.cutgrass,"coverage must not order stockpiled grass to be harvested")
assert(work(plan) and action.action==ACTIONS.WALKTO,"stand between patches before reading")
-- A stock WALKTO may stop at a nearby, but worse, side of a radius boundary.
pos=plan.point+Vector3(-1.15,0,0)
assert(pos:Dist(plan.point)<1.5 and covers(pos,all)<#all)
work(plan)
assert(not action or action.action~=ACTIONS.READ or not action.validfn(action),"must not read from a nearby position that misses the far side")
pos=plan.point
assert(work(plan) and action.action==ACTIONS.READ and action.validfn(action))
-- Other players can replace a patch during the native reading wind-up.
for i=2,#all do all[i].pos=Vector3(-44,0,(i-4)*.2) end
assert(not action.validfn(action),"a still useful but inferior cast must not settle after the other patch moves")
local revised=assert(observe())
assert(revised.growth.coverage==#all and covers(revised.point,all)==#all)
pos=revised.point
assert(work(revised) and action.action==ACTIONS.READ and action.validfn(action))
for _,v in ipairs(all) do v.components.pickable.canbepicked=true;v.components.pickable.task=nil end
f.current=f.current-1
actor.components.sanity.current=actor.components.sanity.current-33
action.success()
clock=clock+20;TheWorld.state.time=clock/480
Books.Resume(h)
assert(#effects==1 and effects[1].affected==6 and effects[1].targets.grass==5,"the result must include useful collateral growth")
assert(owner.bookHarvest.products.twigs and not owner.bookHarvest.products.cutgrass)
assert(not effects[1].targets.berrybush and mature.components.pickable:CanBePicked() and not barren.components.pickable:CanBePicked())
-- A blocked high-coverage patch can never force a read from an invalid site.
owner.reading,owner.bookLoans,owner.bookHarvest=nil,nil,nil
f.current=2
pos=origin
for _,v in ipairs(all) do v.components.pickable.canbepicked=false;v.components.pickable.task={} end
for i=2,#all do all[i].pos=Vector3(43.8,0,(i-4)*.2) end
pass=function(x,z)return x<10 or x>26 end
plan=assert(observe())
assert(pass(plan.point.x,plan.point.z) and plan.growth.coverage==1 and covers(plan.point,all)==1)
stock.twigs=1
assert(not observe(),"full stock alone is no reason to spend a book charge")
-- Two disconnected plots both satisfy the same one-twig order. Starting
-- at the smaller plot should not win over a larger, reachable one. The
-- eastern half lies beyond 48 from home but inside a legal stand's radius.
plants={};pass=yes;pos=Vector3(-43,0,0);stock.twigs=0
plant("sapling","twigs",-43,0)
plant("grass","cutgrass",-44,2)
local eastern={plant("sapling","twigs",40,0)}
for i=1,18 do eastern[#eastern+1]=plant("grass","cutgrass",66,(i-9)*.6) end
plan=assert(observe())
assert(plan.growth.coverage==19 and covers(plan.point,eastern)==19 and plan.point:DistSq(origin)<=48^2)
assert(plan.growth.expected.twigs==1 and not plan.growth.expected.cutgrass)
print("PASS 6/6 including 5 collateral, moved targets and read guard, blocked ground, 19/21 on spread plots, stock and sanity gates")
-- A player's marked reading site survives the normal absence of a stock
-- deficit. One observed native charge settles the order even after a reload.
stock.twigs=80;pos=Vector3(12,0,2)
actor.components.sanity.current=150
local order={id=17,kind="read",book=book.prefab,x=30,z=2}
local state={home=origin,counts=stock}
action=nil
assert(Books.Order(h,state,order) and action.action==ACTIONS.WALKTO and action.pos.x==30)
pos=Vector3(29,0,2)
assert(Books.Order(h,state,order) and action.action==ACTIONS.WALKTO)
pos=Vector3(30,0,2)
assert(Books.Order(h,state,order) and action.action==ACTIONS.READ and action.validfn(action))
actor.components.sanity.current=70
assert(not action.validfn(action),"a sudden sanity loss during wind-up must stop even an ordered read")
actor.components.sanity.current=150
pos=Vector3(31,0,2)
assert(not action.validfn(action),"knockback during the wind-up must cancel the read")
pos=Vector3(30,0,2)
assert(action.validfn(action))
f.current=f.current-1; action.success()
assert(order.cast.usesBefore==2 and order.cast.usesAfter==1 and owner.reading.order==17)
assert(not owner.bookHarvest,"an explicit reading order should not create a harvest order")
clock=clock+20;TheWorld.state.time=clock/480
action=nil
local result,why=Books.Order(h,state,order)
assert(result=="done" and not action and why:find("carrying the book",1,true),
    "with no bookcase slot to return it to, the order ends and she keeps the book")
assert(not owner.bookLoans[book])
local restored={id=17,kind="read",book=book.prefab,x=30,z=2,cast=order.cast}
assert(Books.Order(h,state,restored)=="done" and not action,"a restored settled order must not read twice")
print("PASS commanded book uses exact mark, survives stock surplus and knockback, settles once across restore")
