-- A scheduler alone cannot pass these cases. Keep the same task and change
-- only its alternatives, claims, deadlines or measured cost.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function()return 1 end
TUNING={TOTAL_DAY_TIME=480,BOAT={MAX_FORCE_VELOCITY=5}}
TheWorld={components={},state={cycles=1,time=0,season="autumn"}}
local searches={}
package.loaded.wicker_recorder={Note=function(kind,row)if kind=="search" then searches[row.method]=row end end}
local function point(x)
    return {x=x,z=0,Dist=function(a,b)return math.abs(a.x-b.x)end,DistSq=function(a,b)return (a.x-b.x)^2 end}
end
local function yes()return true end
local function entity(id,x,type)
    return {GUID=id,prefab=type or "cookpot",components={},IsValid=yes,
        GetPosition=function()return point(x)end}
end
local w=require("robot/world").New("1",1,{x=0,z=0,sanity=40})
w.free=4
w.closed.bag,w.closed.store,w.closed.ground=true,true,true
local s={world=w,home=point(0),speed=5,provenance=require("robot/goals").For}
local h={context=s,actor=entity(1,0,"wickerbottom"),available=yes,nearby={}}
function h.actor:GetDistanceSqToInst(v)return self:GetPosition():DistSq(v:GetPosition())end
h.actor.components.locomotor={GetRunSpeed=function()return 5 end}
local a,b=entity(2,8),entity(3,1)
local solver={Copy=function(t)local r={} for k,v in pairs(t)do r[k]=v end return r end}
function solver.Options(_,left,type)
    local out={}
    for _,id in ipairs({"x","y"}) do
        if type=="cookpot" and left[id]>=4 then
            out[#out+1]={names={id,id,id,id},price=4,need={[id]=4}}
        end
    end
    return out
end
local left={x=4,y=4}
w.bag.y,w.store.x=4,4
local function round()
    return require("robot/menu").Round(solver,{x={},y={carried=4}},left,
        {entity(4,0,"unsupported"),a,b},{{dish="one"},{dish="two"}},h)
end
local job=assert(round())
assert(searches["menu/menu/1/1"].methods==4)
assert(job.pots[1].pot==b and job.pots[1].need.y==4 and job.pots[2].pot==a and job.pots[2].need.x==4)
w.reserved.y=1
job=assert(round())
assert(#job.pots==1 and job.total.x==4 and not job.total.y and w.bag.y==4 and left.x==4)
print("PASS menu chooses stove and bill with claims and no double spending")
local C=require("robot/cultivation")
local crop={count=4,score=1,time=100,def={seed="carrot_seeds",family_min_count=4,family_check_dist=5,
    nutrient_consumption={1,0,0},nutrient_restoration={false,true,true},moisture={drink_rate=-.01},
    good_seasons={autumn=true},grow_time={seed={100}}}}
local giant={stock={can=true,refill=true,fert={0,0,0}},soil={90,90,90},remaining=480,
    points={point(0),point(1),point(2),point(3)}}
local function layout()
    local seeds,mode=C.Layout(h,point(0),"bed",{crop},4,{},{},0,yes,giant)
    assert(#seeds==4 and crop.count==4)
    return mode
end
assert(layout()=="giant" and searches["layout/bed"].methods==2)
giant.stock.can=false
assert(layout()=="ordinary" and searches["layout/bed"].methods==1)
giant.stock.can=true
TheWorld.components.wicker_experience={enabled=true,Predict=function(_,k,metric,default)
    if k:find("/giant/",1,true) and metric=="foodPerPlant" then return 0 end
    return default
end}
assert(layout()=="ordinary" and searches["layout/bed"].methods==2)
TheWorld.components.wicker_experience=nil
local field=require("robot/field")
local order={kind="plant",id=40}
s.playerOrder=order
w.reserved.x=4
local options={{name="x",point=point(1)},{name="y",point=point(1)}}
local step=assert(field.Plant(h,s,order,options,{x=4,y=3}))
assert(step.kind=="till" and step.site.name=="y")
w.reserved.x,w.reserved.y=0,4
w.capacity.x=40
step=assert(field.Plant(h,s,order,options,{x=4,y=3}))
assert(step.kind=="fetch" and step.site.name=="x" and step.total==4 and h.proposal.order==40)
s.packSlots=1
assert(field.Plant(h,s,order,options,{x=4,y=3}).kind=="fetch","leave ordered planting unchanged")
s.playerOrder=nil
local row={name="x",point=point(1)}
assert(field.Plant(h,s,nil,{row},{x=4}).kind=="till","leave space for the hoe first")
row.hole={prefab="farm_soil"}
assert(field.Plant(h,s,nil,{row},{x=4}).kind=="fetch","the mound is ready")
row.hole=nil
s.packSlots=2
assert(field.Plant(h,s,nil,{row},{x=4}).kind=="fetch","room for both steps")
s.packSlots=1
w.reserved.x=4
assert(not field.Plant(h,s,nil,{row},{x=4}),"do not till for unavailable seeds")
w.reserved.x,s.packSlots=0,nil
print("PASS soil, giant feasibility, learned yield and alternative seed routes")
local book=entity(6,0,"book_light")
book.components.finiteuses={GetUses=function()return 2 end}
local function cast(x,score)
    return {entity=book,point=point(x),score=score,costUses=1,sanity=5,tier=1,reason="light"}
end
local r=require("robot/reading")
local p,q=cast(2,40),cast(10,70)
assert(r.Select(h,s,{p,q})==q and s.bookPlan.methods==2)
q.sanity=50
assert(r.Select(h,s,{p,q})==p)
local trip=require("robot/expedition")
local gates={{point=point(30),distance=30,confidence=1,id="far"},
    {point=point(5),distance=5,confidence=.2,id="near"}}
assert(trip.Portal(h,s,gates,s.home,20)==gates[2])
assert(not trip.Portal(h,s,gates,s.home,14))
local deck=trip.Crossing(h,s,{landing=point(20)},{{boat=a,shore=point(14)},{boat=b,shore=point(1)}})
assert(deck.boat==b and h.proposal.methods==2)
local m=require("robot/maintenance")
s.stolenOptions={{entity=a},{entity=b}}
s.stolen=s.stolenOptions[1]
m.Survey(h,s)
assert(s.stolen.entity==b and s.stolenPlan.methods==2)
s.stolenOptions={}
m.Survey(h,s)
assert(not s.stolen)
local stone=require("robot/stone")
assert(stone.Limit(40,0,4,1,2,nil,false)==2)
local piles={{entity=a,units=1},{entity=b,units=3}}
assert(stone.Choose(h,s,"MINE",piles,2)==piles[1] and not w.bag.rock_avocado_fruit_ripe)
h.stonePile=a
assert(stone.Choose(h,s,"MINE",piles,3)==piles[1])
local function pie(pot,gap)
    return {pot=pot,gap=gap,stock={dragonfruit={held=1,free=1},rock_avocado_fruit_ripe={held=0,free=3-gap}}}
end
local pieChoice=require("robot/kitchen").Pie(h,s,{pie(b,2),pie(a,0)})
assert(pieChoice.pot==a and searches.pie.methods==2)
local manure=require("robot/manure")
s.untilDark,s.foodSeconds=220,130
local n,hunt=manure.Batch(h,s,{},function(_,_,_,size)return 0,2*size end,yes,
    function(_,_,_,size,_,loot)return {},size,0,not loot end)
assert(n==40 and hunt==false)
print("PASS cast sites, gates, decks, stolen items, bounded mining, pie and manure capacity")
local Work=require("robot/worksite")
local far=entity(27,30,"evergreen")
TheWorld.Pathfinder={IsClear=function(_,x,_,_,dest)return x==0 and dest>10 end}
assert(Work.Detour(h,s,a)>0 and Work.Detour(h,s,far)==0)
Work.Miss(h,a)
TheWorld.Pathfinder.IsClear=yes
assert(Work.Detour(h,s,a)>0 and Work.Detour(h,s,b)>0 and Work.Detour(h,s,far)==0)
GetTime=function()return 62 end
assert(Work.Detour(h,s,a)==0)
print("PASS shore access from actor and home, nearby failures and cooldown")

-- Even with enough twigs for many servings, stay within one search slice
-- for eight stoves. An existing serving takes precedence over another bill.
do
    local husbandry=require("robot/husbandry")
    local stock=require("robot/world").New("1",GetTime(),{x=0,z=0})
    stock.closed.bag,stock.closed.store,stock.closed.ground=true,true,true
    stock.free,stock.store.twigs,stock.bag.twigs=2,40,1
    local scene={world=stock,speed=5,home=point(0)}
    local cow,pots=entity(30,3,"beefalo"),{}
    for i=1,8 do pots[i]={entity=entity(30+i,i),wait=20} end
    local function plan()
        return husbandry.Feed(h,scene,cow,pots,function(k)
            return (stock.bag[k] or 0)+(stock.store[k] or 0)-(stock.reserved[k] or 0)
        end,{})
    end
    assert(not plan(),"three unstackable units would exceed two slots")
    stock.capacity.twigs,stock.room.twigs=40,39
    local nextStep=assert(plan())
    local report=searches.feed
    assert(nextStep.kind=="twigs" and report.methods==8 and report.expanded<=32)
    assert(report.path=="take/31>cook/31>harvest/31>feed/30/31",report.path)
    assert(stock.bag.twigs==1 and stock.store.twigs==40)
    stock.reserved.twigs=38
    assert(not plan())
    pots[7].pending=true
    assert(plan().kind=="wait" and searches.feed.methods==1)
    pots[7].ready=true
    assert(plan().entity==pots[7].entity and plan().kind=="harvest")
    stock.bag.beefalofeed=1
    assert(plan().kind=="give")
end
print("PASS one feed, eight exclusive pots, reserves and pending or ready servings")
