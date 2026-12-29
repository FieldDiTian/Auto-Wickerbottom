-- lua playtest/unit/woodlot.lua from project root. No game process.
-- A home with no tree in reach plants its pinecones outside the yard, keeps
-- them out of the fire and lets young trees grow (E05, spring save).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local vector={};vector.__index=vector
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},vector) end
function vector:DistSq(b) return (self.x-b.x)^2+(self.z-b.z)^2 end
local clock=0
function GetTime() return clock end
ACTIONS={DEPLOY={id="DEPLOY"}}
WORLD_TILES={FARMING_SOIL=9}
local keep,safe=false,true
package.loaded.wicker_keepout={Contains=function() return keep end}
package.loaded.wicker_long_route={Walkable=function() return true end}
package.loaded.wicker_field_safety={SafePoint=function() return safe end}
package.loaded.wicker_settle={Pioneering=function() return false end}
local things={}
local function thing(prefab,x,z,tags,parts)
    local v={prefab=prefab,p=Vector3(x,0,z),components=parts or {}}
    function v:HasTag(t) return tags~=nil and tags[t]==true end
    function v:GetPosition() return self.p end
    function v:IsValid() return true end
    things[#things+1]=v
    return v
end
TheSim={FindEntities=function(_,x,_,z,r)
    local found={}
    for _,v in ipairs(things) do if v.p:DistSq(Vector3(x,0,z))<=r*r then found[#found+1]=v end end
    return found
end}
local ground=true
TheWorld={state={isday=true},components={},Map={CanDeployPlantAtPoint=function() return ground end,GetTileAtPoint=function() return 1 end}}
local seed={prefab="pinecone",IsValid=function() return true end}
local bag,store={seed},{}
local asked,fetched
local here=Vector3(20,0,0)
local h={actor={components={inventory={FindItem=function(_,f) for _,v in ipairs(bag) do if f(v) then return v end end end}},
    GetPosition=function() return here end},context={home=Vector3(0,0,0)}}
function h:eachStock(f) for _,v in ipairs(bag) do f(v,true) end for _,v in ipairs(store) do f(v,false) end end
function h:counts() return {pinecone=#bag+#store} end
function h:point(p,item,act,valid,settled,label)
    asked={p=p,item=item,act=act,valid=valid,settled=settled,label=label};return true
end
function h:fetch(name,n) fetched={name,n};return true end
local s={home=h.context.home,stockVersion=1}
local Lot=require("wicker_woodlot")
local function later() clock=clock+30;h.woodlotPlan=nil end

local plan=Lot.Observe(h,s)
assert(plan and plan.have==0 and plan.held,"a treeless home plants the pinecone in hand")
local d=math.sqrt(plan.point:DistSq(s.home))
assert(d>28 and d<=Lot.FAR,"outside the yard where trees are felled, within the timber scan: "..d)
assert(plan.point:DistSq(here)<15^2,"on the side she is on")
assert(Lot.Work(h,plan) and asked.act==ACTIONS.DEPLOY and asked.item==seed and asked.label=="PLANT_TREE" and asked.valid())
assert(asked.settled()==false)
thing("pinecone_sapling",plan.point.x,plan.point.z)
assert(asked.settled()==true,"the sapling is the receipt")
later()
local nextPlan=Lot.Observe(h,s)
assert(nextPlan.have==1 and nextPlan.point:DistSq(plan.point)>=2.5^2,"the next one gets its own room")

-- Stock in the chest is fetched for the whole lot, not one at a time.
bag={}
for _=1,40 do store[#store+1]=seed end
later();plan=Lot.Observe(h,s)
assert(plan and not plan.held and Lot.Work(h,plan) and fetched[1]=="pinecone" and fetched[2]==40)
bag={seed}
do
    local start,prior=here,package.loaded.wicker_flingomatic
    local exposed=false
    package.loaded.wicker_flingomatic={WildfireWatch=function()
        return function(p) return exposed and p==plan.point end
    end}
    here=Vector3(-12,0,0)
    s.stockVersion=s.stockVersion+1
    assert(Lot.Observe(h,s).point==plan.point,"crossing camp to collect the cone does not move the plot")
    exposed=true
    s.stockVersion=s.stockVersion+1
    assert(Lot.Observe(h,s).point.x<0,"reselect when the old route risks a fire")
    here,package.loaded.wicker_flingomatic=start,prior
end

-- Never on protected or hard ground, by night, hungry or in danger.
later();keep=true;assert(not Lot.Observe(h,s));keep=false
later();ground=false;assert(not Lot.Observe(h,s));ground=true
later();safe=false;assert(not Lot.Observe(h,s));safe=true
later();TheWorld.state.isday=false;assert(not Lot.Observe(h,s));TheWorld.state.isday=true
later();s.foodUrgent=true;assert(not Lot.Observe(h,s));s.foodUrgent=nil
later();s.hounds=true;assert(not Lot.Observe(h,s));s.hounds=nil

-- Young trees of a thin lot stay; grown ones may be felled; other kinds too.
local stage=1
local tree=thing("evergreen",35,0,nil,{growable={GetStage=function() return stage end}})
assert(Lot.Saving(h) and Lot.Growing(h,tree));stage=3
assert(not Lot.Growing(h,tree))
-- SV1 spring day 251: no log at home and fifteen middling trees left standing.
do
    local logs=0
    local old=h.counts
    h.counts=function() return {log=logs} end
    stage=2;assert(not Lot.Growing(h,tree),"out of logs, one that gives its pinecone back is felled")
    stage=1;assert(Lot.Growing(h,tree),"never the small ones")
    logs,stage=10,2;assert(Lot.Growing(h,tree),"with logs it is left to grow")
    h.counts=old
    -- The pinecones of felled trees lie beyond the reach of tidying.
    local hold,put=bag,store
    bag,store={},{}
    later();assert(not Lot.Observe(h,s),"no seed at all")
    local cone=thing("pinecone",36,0,nil,{inventoryitem={canbepickedup=true}})
    h.available=function() return true end
    h.actor.components.inventory.CanAcceptCount=function() return 1 end
    later();local p=Lot.Observe(h,s)
    local got
    h.pickup=function(_,v,valid,_,label) assert(valid());got=label;return v==cone end
    assert(p and p.kind=="cone" and p.item==cone and Lot.Work(h,p) and got=="PICK_UP_PINECONE")
    table.remove(things)
    bag,store=hold,put
end
stage=1
for i=1,45 do thing("evergreen",40,i) end
later()
assert(not Lot.Saving(h) and not Lot.Growing(h,tree) and not Lot.Observe(h,s),"a wooded home changes nothing")
-- Sprouts go in near the yard while food is not assured, trees or no trees (SV1).
local sprout={prefab="rock_avocado_fruit_sprout",IsValid=function() return true end}
bag={sprout}
later();assert(not Lot.Observe(h,s),"with food for weeks the sprouts keep")
h.strategyAgenda={lean=true}
later();plan=Lot.Observe(h,s)
d=plan and math.sqrt(plan.point:DistSq(s.home))
assert(plan and plan.kind=="bed" and plan.held and d>=Lot.BED_NEAR and d<=Lot.BED_FAR,"a lean pantry plants them")
assert(Lot.Work(h,plan) and asked.item==sprout and asked.label=="PLANT_STONE_FRUIT" and asked.valid() and not asked.settled())
thing("rock_avocado_fruit_sprout_sapling",plan.point.x,plan.point.z)
assert(asked.settled(),"the sapling is the receipt")
for i=1,Lot.BUSHES do thing("rock_avocado_bush",20,i) end
later();assert(not Lot.Observe(h,s),"enough bushes")
print("woodlot ok")
