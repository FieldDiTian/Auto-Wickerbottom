-- lua playtest/unit/summer_heat.lua from project root. No game process.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes()return true end
local function no()return false end
local vector={};vector.__index=vector
local function pt(x,z)return setmetatable({x=x,y=0,z=z or 0},vector) end
function vector.__add(a,b)return pt(a.x+b.x,a.z+b.z) end
function vector.__sub(a,b)return pt(a.x-b.x,a.z-b.z) end
function vector.__mul(a,n)return pt(a.x*n,a.z*n) end
function vector:Get()return self.x,0,self.z end
function vector:DistSq(b)return (self.x-b.x)^2+(self.z-b.z)^2 end
function vector:Dist(b)return math.sqrt(self:DistSq(b)) end
local origin=pt(0)
local safe=true
package.loaded.wicker_field_safety={SafePoint=function()return safe end}
package.loaded.wicker_meals={SafeFood=function(_,v)return v.safe==true end}
local S=require("wicker_summer")
local clock=0
function GetTime()return clock end
ACTIONS={EAT={}}
TheWorld={state={issummer=true},Pathfinder={IsClear=yes}}
TheSim={GetLightAtPoint=function()return 0 end}
local t={overheattemp=70,rate=.4,delta=10,current=64}
function t:GetCurrent()return self.current end
function t:IsOverheating()return self.current>self.overheattemp end
local bag,slots={},{}
local room,available=true,true
local inv={GetOverflowContainer=no}
function inv:FindItems(pred)
    local found={};for _,v in pairs(bag) do if pred(v) then found[#found+1]=v end end;return found
end
function inv:GetItemSlot(v)for slot,item in pairs(bag) do if v==item then return slot end end end
function inv:CanAcceptCount()return room and 1 or 0 end
local actor={components={temperature=t,inventory=inv,locomotor={}},GetPosition=function()return origin end}
function actor:GetDistanceSqToInst(v)return origin:DistSq(v:GetPosition()) end
local c={}
local box={components={container=c},GetPosition=function()return pt(4)end,live=true}
function box:IsValid()return self.live end
function box:HasTag(k)return k=="fridge" end
function box:HasOneOfTags()return self.nocool end
function c:IsOpenedByOthers()return not available end
function c:GetNumSlots()return 4 end
function c:GetItemInSlot(i)return slots[i] end
function c:GetItemSlot(v)for i,it in pairs(slots) do if it==v then return i end end end
function c:CanAcceptCount()return slots[4] and 0 or 1 end
function c:MoveItemFromCountOfSlot(i,who,n)
    assert(who==actor and n==1 and room)
    bag[3]=slots[i];slots[i]=nil;bag[3].components.inventoryitem.owner=actor
end
function inv:MoveItemFromCountOfSlot(i,who,n)
    assert(who==box and n==1)
    slots[4]=bag[i];bag[i]=nil;slots[4].components.inventoryitem.owner=box;room=true
end
local serial=0
local function stone(temp,owner)
    serial=serial+1
    local v={GUID=serial,prefab="heatrock",live=true,components={temperature={GetCurrent=function()return temp end},
        inventoryitem={owner=owner,GetGrandOwner=function(ii)return ii.owner end}}}
    function v:IsValid()return self.live end
    -- The native getter evaluates the relative range and updates IsEndothermic.
    v.components.heater={GetCarriedHeat=function(self)self.cold=temp<20;return self.cold and -10 or 40,2 end,
        IsEndothermic=function(self)return self.cold end}
    return v
end
local buffered,valid,commit
local h={actor=actor,stores={box},reservedN=0,available=yes}
function h:counts()return {heatrock=2,ice=1} end
function h:reserved()return self.reservedN end
function h:atContainer(_,fn,allowed)valid,commit=allowed,fn;return allowed() end
local cold,warm=stone(3,box),stone(48,actor)
slots={cold};bag={warm}
local home=pt(1)
assert(S.Risk(actor));t.delta=3;assert(not S.Risk(actor));t.delta=10;t.rate=.05;assert(not S.Risk(actor));t.rate=.4
local plan=S.Plan(h,home);assert(plan.kind=="take" and plan.item==cold)
assert(S.Work(h,home,plan));available=false;assert(not valid());available=true
slots[1]=nil;assert(not valid(),"a teammate already took the promised stone");slots[1]=cold
h.reservedN=2;assert(not valid(),"team reserves changed");h.reservedN=0
safe=false;assert(not valid());safe=true;TheWorld.state.isnight=true;assert(not valid());TheWorld.state.isnight=false
room=false;plan=S.Plan(h,home);assert(plan.kind=="chill" and plan.item==warm and S.Work(h,home,plan) and commit())
plan=S.Plan(h,home);assert(plan.kind=="take" and S.Work(h,home,plan) and commit())
t.current=72;t.rate=-.4
plan=S.Plan(h,home);assert(plan.kind=="recover")
local result,reason,_,signal=S.Work(h,home,plan);assert(not result and signal=="temperature")
t.current=60;assert(not S.Risk(actor) and not S.Plan(h,home),"continue chores once cooled")
bag={warm};slots={};warm.components.inventoryitem.owner=actor
assert(S.Plan(h,home).kind=="chill","put the neutral stone back in the fridge before the next outing")
box.nocool=true;assert(not S.Plan(h,home));box.nocool=false
local ice={prefab="ice",safe=true,IsValid=yes,components={inventoryitem={},edible={temperaturedelta=-30,temperatureduration=12,chill=0}}}
bag={ice};t.current=72;t.rate=.4
actor.components.playeractionpicker={GetInventoryActions=function()
    return {{AddSuccessAction=function(self,fn)self.succeed=fn end}}
end}
h.findAction=function(list)return list[1]end
h.submit=function(a)buffered=a end
h.reservedN=1;assert(not S.Plan(h,nil));h.reservedN=0
plan=S.Plan(h,nil);assert(plan.kind=="eat" and S.Work(h,nil,plan) and buffered.validfn())
buffered.succeed();assert(not buffered.wickerEffect)
t.bellytemperaturedelta=-30;t.bellytime=clock+12
buffered.succeed();assert(buffered.wickerEffect and not S.Plan(h,nil),"do not consume another ice while the first dose is active")
t.rate=-.5;assert(S.Plan(h,nil).kind=="recover")
t.bellytime=0
h.cookJob={total={ice=1,twigs=3}};assert(not S.Plan(h,nil));h.cookJob=nil
ice.safe=false;assert(not S.Plan(h,nil),"no unsafe cooling food")
-- Start with a warm stone in a regular chest, then put it in an ice box
-- and pick it up on a hot day before the next emergency.
local pantry={IsValid=yes,HasTag=no,GetPosition=function()return pt(3) end}
local spare=stone(55,pantry)
bag={};slots={};t.current=55;t.rate=0;t.bellytime=0;t.delta=0
TheWorld.state.isday=true
function h:eachStock(visit)
    if spare.components.inventoryitem.owner==pantry then visit(spare,false) end
end
function inv:Has(name,n)
    local count=#self:FindItems(function(v)return v.prefab==name end)
    return count>=n,count
end
function h:fetch(name,n,allowed,eligible)
    assert(name=="heatrock" and n==1 and eligible(spare) and allowed())
    h.reservedN=2;assert(not allowed());h.reservedN=0
    bag[1]=spare;spare.components.inventoryitem.owner=actor
    return true
end
plan=S.Plan(h,home);assert(plan.kind=="stage" and plan.item==spare)
assert(S.Work(h,home,plan));plan=S.Plan(h,home)
assert(plan.kind=="chill" and plan.item==spare and S.Work(h,home,plan) and commit())
assert(slots[4]==spare and not S.Plan(h,home))
-- Swap in the native-component double representing that same stone after chilling.
local chilled=stone(1,box);slots[4]=chilled
plan=S.Plan(h,home);assert(plan.kind=="take" and S.Work(h,home,plan) and commit())
assert(bag[3]==chilled and not S.Plan(h,home))
print("PASS staged a spare stone, refrigerated it and equipped for departure with a chilled stone")
print("PASS heat forecast, reachable refrigerated stone, full-pack exchange, reservations, repeat prevention and native cooling food")


-- At a camp without an ice box, the resident can put a hot stone next
-- to a fueled cold fire, leave to eat and collect the same stone later.
local pit={IsValid=yes,components={burnable={IsBurning=yes}},GetPosition=function() return origin end}
function actor:IsNear() return true end
actor.components.hunger={GetPercent=function() return .5 end}
local physical=stone(85,actor)
function physical:IsNear() return true end
h.summerPit=pit;h.stores={};bag={physical};slots={}
ACTIONS.DROP={id="DROP"}
function h:point(_,item,act,allowed,settled,label)
    assert(item==physical and act==ACTIONS.DROP and label=="COOL_STONE_AT_FIRE" and allowed())
    bag={};item.components.inventoryitem.owner=nil
    return settled()
end
plan=S.Plan(h,home)
assert(plan.kind=="ground_stone" and S.Work(h,home,plan) and h.chillingAtPit==physical)
physical.components.temperature.GetCurrent=function() return 5 end
physical.components.heater.GetCarriedHeat=function(self) self.cold=true;return -10,2 end
function h:pickup(item,allowed,after,label)
    assert(item==physical and label=="RECOVER_CHILLED_STONE" and allowed())
    bag={item};item.components.inventoryitem.owner=actor;after();return true
end
plan=S.Plan(h,home)
assert(plan.kind=="recover_stone" and S.Work(h,home,plan) and not h.chillingAtPit)
print("PASS drop and recover the same thermal stone beside a fueled cold fire")
