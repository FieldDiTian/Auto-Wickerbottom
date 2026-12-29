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
TUNING={STARTING_TEMP=35}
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
local cursor
function inv:GetActiveItem()return cursor end
inv.CanTakeItemInSlot,c.CanTakeItemInSlot,c.IsOpenedBy=yes,yes,yes
function inv:TakeActiveItemFromAllOfSlot(i) cursor,bag[i]=bag[i],nil end
function inv:PutAllOfActiveItemInSlot(i) assert(not bag[i]);bag[i],cursor=cursor,nil end
function c:SwapActiveItemWithSlot(i)
    cursor.components.inventoryitem.owner=box
    slots[i],cursor=cursor,slots[i]
    cursor.components.inventoryitem.owner=actor
end
box.GUID=101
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
do
    local position=box.GetPosition
    box.GetPosition=function()return pt(32)end
    actor.components.locomotor.GetRunSpeed=function()return 6 end
    local cross=S.Plan(h,home)
    assert(cross and cross.kind=="swap" and S.Work(h,home,cross))
    safe=false;assert(not valid());safe=true
    t.rate=1
    assert(not valid() and not S.Plan(h,home),"insufficient time to reach the far fridge")
    t.rate=.4
    box.GetPosition=position
end
local plan=S.Plan(h,home);assert(plan.kind=="swap" and plan.item==cold and plan.outgoing==warm)
assert(S.Work(h,home,plan));available=false;assert(not valid());available=true
slots[1]=nil;assert(not valid(),"a teammate already took the promised stone");slots[1]=cold
h.reservedN=2;assert(not valid(),"team reserves changed");h.reservedN=0
safe=false;assert(not valid());safe=true
local dark=require("wicker_dark")
local access=dark.WorkAccess
dark.WorkAccess=no
TheWorld.state.isnight=true;assert(not valid());TheWorld.state.isnight=false
dark.WorkAccess=access
do
    local previous=package.loaded.wicker_survival
    package.loaded.wicker_survival={ThermalRoom=function(_,_,_,item,check,needed)
        assert(item==cold)
        if check then return true end
        assert(needed())
        slots[1]=nil
        assert(not needed(),"cancel if the stone is taken")
        slots[1]=cold
        return true
    end}
    room=false;bag={}
    plan=S.Plan(h,home)
    assert(plan.kind=="stone_space" and S.Work(h,home,plan),"free a slot for the cold stone")
    local dawn=40
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase) assert(phase=="day");return dawn end}}}
    TheWorld.state.isnight=true
    TheWorld.HasTag=no
    t.current,t.delta,t.rate=63,.15,.15
    assert(not S.Risk(actor,true))
    dawn=8
    assert(not S.Risk(actor) and S.Risk(actor,true),"take precautions without triggering combat retreat")
    dark.WorkAccess=no
    assert(not S.CoolingNow(h,home),"a dark gap with no usable light blocks the trip")
    local lamp={}
    dark.WorkAccess=function() return false,lamp end
    local control=require("wicker_light_control")
    local equip=control.Equip
    control.Equip=function(_,item,target,_,needed)
        assert(item==lamp and target==box and needed())
        safe=false;assert(not needed());safe=true
        h.reservedN=2;assert(not needed());h.reservedN=0
        dark.WorkAccess=yes
        assert(not needed(),"cancel the equip if the route is lit")
        return true
    end
    plan=assert(S.CoolingNow(h,home))
    assert(plan.kind=="stone_space" and S.Work(h,home,plan),"equip portable light before dropping cargo")
    assert(S.Work(h,home,plan),"lit route and full pack allow freeing a slot before dawn")
    room=true
    plan=assert(S.CoolingNow(h,home))
    assert(plan.kind=="take" and S.Work(h,home,plan))
    room=false
    t.current,t.delta,t.rate=64,10,.4
    dark.WorkAccess,control.Equip=access,equip
    TheWorld.net,TheWorld.state.isnight,TheWorld.HasTag=nil,false,nil
    bag={warm}
    package.loaded.wicker_survival=previous
end
room=false;plan=S.Plan(h,home);assert(plan.kind=="swap" and S.Work(h,home,plan))
h.summerCooling,h.summerLow=true,{}
assert(commit() and not h.summerCooling and not h.summerLow,"confirmed swap supersedes the pit")
assert(slots[1]==warm and bag[1]==cold and not cursor)
do
    -- Simulate both native cooling levels, then let the two original
    -- stones warm up and cool down in reverse order over repeated visits.
    local function set(v,temp)
        v.components.temperature.GetCurrent=function() return temp end
        v.components.heater.GetCarriedHeat=function(self)
            self.cold=temp<=60
            return temp<=40 and -10 or self.cold and 10 or 40,2
        end
    end
    local a,b=stone(0,actor),stone(0,box)
    bag,slots={a},{[4]=b}
    c.IsFull=yes
    set(a,32);set(b,0)
    assert(not S.Plan(h,home),"equal cooling effects do not warrant a visit")
    set(a,52)
    plan=assert(S.Plan(h,home))
    assert(plan.kind=="swap" and S.Work(h,home,plan))
    cursor={};assert(not valid() and not commit());cursor=nil
    h.reservedN=1;assert(not valid());h.reservedN=0
    a.components.inventoryitem.islockedinslot=true;assert(not valid());a.components.inventoryitem.islockedinslot=nil
    safe=false;assert(not valid());safe=true
    available=false;assert(not valid());available=true
    set(b,15);t.rate=0;assert(not valid(),"a warming spare must still be ready");t.rate=.4;set(b,0)
    local swap=c.SwapActiveItemWithSlot
    c.SwapActiveItemWithSlot=no
    assert(not commit() and bag[1]==a and slots[4]==b and not cursor,"refused exchange restores the carried stone")
    c.SwapActiveItemWithSlot=swap
    local pack={GetItemSlot=inv.GetItemSlot,CanTakeItemInSlot=yes,
        TakeActiveItemFromAllOfSlot=inv.TakeActiveItemFromAllOfSlot,PutAllOfActiveItemInSlot=inv.PutAllOfActiveItemInSlot}
    for i=1,6 do
        if i==4 then
            inv.GetItemSlot=function()return nil end
            inv.GetOverflowContainer=function()return pack end
        end
        local old,fresh=bag[1],slots[4]
        set(old,52);set(fresh,0)
        plan=assert(S.Plan(h,home))
        assert(plan.kind=="swap" and S.Work(h,home,plan) and commit())
        assert(bag[1]==fresh and slots[4]==old and not cursor and not S.Plan(h,home))
    end
    assert(bag[1]==a and slots[4]==b)
    inv.GetItemSlot,inv.GetOverflowContainer=pack.GetItemSlot,no
    function h:eachStockOf(name,visit)
        assert(name=="heatrock");visit(b,false)
        if bag[1] then visit(bag[1],true) end
    end
    assert(not S.NeedsStone(h,{}) and S.StoneGap(h,{})==0 and S.HasRotation(h))
    h.reservedN=1;assert(not S.HasRotation(h));h.reservedN=0
    box.nocool=true;assert(not S.HasRotation(h));box.nocool=nil
    bag={}
    assert(S.StoneGap(h,{})==1,"one stone in a full fridge still permits making the other")
    bag={a};a.components.inventoryitem.islockedinslot=true
    assert(S.NeedsStone(h,{}) and not S.HasRotation(h),"locked stones cannot be rotated")
    h.eachStockOf,c.IsFull=nil,nil
    bag,slots={cold},{warm}
end
room=true
t.current=72;t.rate=-.4
plan=S.Plan(h,home);assert(plan.kind=="recover")
local result,reason,_,signal=S.Work(h,home,plan);assert(not result and signal=="temperature")
t.current=60;assert(not S.Risk(actor) and not S.Plan(h,home),"continue chores once cooled")
bag={warm};slots={};warm.components.inventoryitem.owner=actor
assert(S.Plan(h,home).kind=="chill","put the neutral stone back in the fridge before the next outing")
box.nocool=true;assert(not S.Plan(h,home));box.nocool=false
do
    local climate,fuel=package.loaded.wicker_climate,package.loaded.wicker_fire_fuel
    local canLight=false
    package.loaded.wicker_climate={SeekSource=function(_,base,direction,_,_,inspect)
        assert(base==home and direction=="hot" and inspect)
        return canLight
    end}
    package.loaded.wicker_fire_fuel={UseFuel=yes}
    local old=GetTemperatureAtXZ
    GetTemperatureAtXZ=function() return 90 end
    actor.components.hunger={GetPercent=function() return .5 end}
    t.rate=1;t.current=64
    local stored=S.Plan(h,home)
    assert(stored.kind=="chill" and S.Work(h,home,stored) and valid())
    canLight=true
    assert(S.Plan(h,home).kind=="camp","use the available endothermic fire before storing a spent stone")
    assert(not valid(),"when fuel becomes available the detour must stop")
    slots[1]=cold;cold.components.inventoryitem.owner=box
    assert(S.Plan(h,home).kind=="swap","a ready cold stone gives immediate relief")
    room=false;assert(S.Plan(h,home).kind=="swap","a full pack can still exchange stones")
    room=true;slots={}
    local before=bag
    bag={}
    package.loaded.wicker_climate.CoolingGround=no
    h.summerCooling,h.summerLow=true,{t=44,at=clock-21}
    t.current,t.rate=54,-1
    assert(S.Plan(h,home).kind=="camp","walking away for supplies did not exhaust the cooling source")
    t.rate=0
    assert(not S.Plan(h,home),"a genuine plateau still releases the errand")
    h.summerCooling,h.summerLow=nil,nil
    bag=before
    actor.components.hunger=nil
    GetTemperatureAtXZ=old
    package.loaded.wicker_climate,package.loaded.wicker_fire_fuel=climate,fuel
end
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
do
    t.current,TheWorld.state.temperature=36,55
    assert(S.Plan(h,home).kind=="take","start the pair without waiting for heat stress")
    local pending
    room=false
    function h:deposit(mode) pending=mode;return true end
    plan=S.Plan(h,home)
    assert(plan.start and S.Work(h,home,plan) and pending.slots==1 and pending.needed())
    room,h.deposit=true,nil
    h.reservedN=1
    assert(not pending.needed(),"cancel the storage visit if the spare was reserved")
    assert(not S.Plan(h,home),"keep a single unreserved stone chilled for departure")
    h.reservedN,TheWorld.state.temperature=0,10
    assert(not S.Plan(h,home),"do not start cold rotation in cold weather")
    t.current,t.rate,TheWorld.state.temperature=23,-.000001,90
    assert(S.Plan(h,home).kind=="take","pack before stepping out of a cooled yard into extreme heat")
    local localTemp,heater=GetLocalTemperature,chilled.components.heater
    GetLocalTemperature=function()return 1 end
    chilled.components.heater={GetCarriedHeat=function()return 25,2.1 end,IsEndothermic=no}
    plan=S.Plan(h,home)
    assert(plan and plan.kind=="take" and S.Work(h,home,plan) and valid(),
        "a stone neutral inside the cooling field is frozen for the trip outside")
    local partial=stone(14,actor)
    partial.components.heater={GetCarriedHeat=function()return 40,2.1 end,IsEndothermic=no}
    bag[1]=partial
    assert(not S.Plan(h,home),"keep a carried stone that still gives maximum outdoor cooling")
    bag[1]=nil
    t.current,t.delta,t.rate=69,20,1
    assert(not valid(),"a neutral stone cannot relieve immediate heat")
    t.current,t.delta,t.rate=23,0,0
    chilled.components.heater,GetLocalTemperature=heater,localTemp
    t.rate=-.5
    assert(not S.Plan(h,home),"wait while cooling inside the yard")
    local ambient,radius=GetTemperatureAtXZ,TUNING.DEERCLOPSEYEBALL_SENTRYWARD_RADIUS
    GetTemperatureAtXZ=function()return -10 end
    TUNING.DEERCLOPSEYEBALL_SENTRYWARD_RADIUS=35
    t.current,t.rate=31,-1
    local trip=S.Plan(h,home)
    assert(trip and trip.start and trip.kind=="take" and S.Work(h,home,trip) and valid(),
        "there is time to get a stone and cross the cold yard")
    t.current=20
    assert(not valid() and not S.Plan(h,home),"cancel when the field crossing would take her below the cold floor")
    t.current=9
    assert(not valid() and not S.Plan(h,home))
    t.current=31
    h.reservedN=1
    assert(not valid() and not S.Plan(h,home),"a new reservation cancels early departure")
    h.reservedN=0
    GetTemperatureAtXZ,TUNING.DEERCLOPSEYEBALL_SENTRYWARD_RADIUS=ambient,radius
    t.rate=0
    t.current,TheWorld.state.temperature=55,nil
end
plan=S.Plan(h,home);assert(plan.kind=="take" and S.Work(h,home,plan))
h.summerCooling,h.summerLow=true,{}
assert(commit() and not h.summerCooling and not h.summerLow,"confirmed withdrawal supersedes the pit")
assert(bag[3]==chilled and not S.Plan(h,home))
print("PASS staged a spare stone, refrigerated it and equipped for departure with a chilled stone")
do
    local hotbox={IsValid=yes,HasTag=no,prefab="dragonflyfurnace",GetPosition=pantry.GetPosition,components={}}
    local hot=stone(75,hotbox)
    local furnace={GetNumSlots=function()return 1 end,IsOpenedByOthers=no}
    hotbox.components.container=furnace
    function furnace:GetItemInSlot()return hot.components.inventoryitem.owner==hotbox and hot end
    function furnace:GetItemSlot(v)if v==self:GetItemInSlot() then return 1 end end
    function furnace:MoveItemFromCountOfSlot(slot,who,n)
        assert(slot==1 and n==1 and who==actor)
        bag[1]=hot;hot.components.inventoryitem.owner=actor
    end
    local counts=h.counts
    h.materialHome,h.nearby=home,{hotbox}
    function h:counts()return {heatrock=1} end
    local move=S.Plan(h,home)
    assert(move and move.furnace and move.item==hot and S.Work(h,home,move))
    safe=false
    assert(not valid() and not S.Plan(h,home))
    safe=true
    furnace.canbeopened=false
    assert(not valid() and not S.Plan(h,home))
    furnace.canbeopened=true
    hot.components.inventoryitem.islockedinslot=true
    assert(not valid() and not S.Plan(h,home))
    hot.components.inventoryitem.islockedinslot=false
    t.current,t.rate,t.delta=68,.5,10
    assert(not valid() and not (S.Plan(h,home) or {}).furnace)
    t.current,t.rate,t.delta=55,0,0
    assert(valid() and commit())
    local delivery=S.Plan(h,home)
    assert(delivery.kind=="chill" and delivery.item==hot and S.Work(h,home,delivery) and commit())
    assert(slots[4]==hot and bag[3]==chilled)
    h.counts,h.nearby,h.materialHome=counts,nil,nil
    print("PASS retrieved a furnace stone for rotation only while accessible, unlocked and safe")
end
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

do
    TheWorld.state.isday=true
    local gear={prefab="strawhat",components={}}
    local clear,worn=true,false
    local bot={actor={components={hunger={GetPercent=function() return 1 end},builder={ingredientmod=1}},
        GetPosition=function() return origin end},counts=function() return {cutgrass=24} end,
        held=no,reserved=function() return 0 end}
    package.loaded.wicker_recovery={Loose=function(_,_,visit) visit(gear) end}
    package.loaded.wicker_spare_gear={Ground=function(_,v) return clear and v==gear end}
    package.loaded.wicker_worn_out={Is=function() return worn end}
    package.loaded.wicker_knowledge={Plan=yes}
    RoundBiasedUp=math.ceil
    GetValidRecipe=function(name)
        if name=="strawhat" then return {ingredients={{type="cutgrass",amount=12}}} end
    end
    for _,name in ipairs({"strawhat","grass_umbrella","umbrella","eyebrellahat"}) do
        gear.prefab=name
        assert(not S.Recipe(bot,origin),"already sorted usable shade on the ground")
    end
    gear.prefab="strawhat"
    clear=false
    assert(S.Recipe(bot,origin)=="strawhat","unreachable gear cannot provide cover")
    clear,worn=true,true
    assert(S.Recipe(bot,origin)=="strawhat","leave worn gear for mending")
    local stock={strawhat=1,rocks=10,heatrock=1}
    bot.counts=function() return stock end
    bot.stores,bot.available={box},yes
    c.IsFull=no
    GetValidRecipe=function(name)
        if name=="umbrella" or name=="eyebrellahat" then return {ingredients={{type=name.."_part",amount=1}}} end
    end
    assert(S.Recipe(bot,origin)=="heatrock","make a second stone for the fridge")
    local world,at=TheWorld.components,bot.actor.GetPosition
    TheWorld.components={wicker_hearth={areas={{x=45,z=0,r=6}}}}
    local here=pt(26.36)
    bot.actor.GetPosition=function() return here end
    assert(S.Recipe(bot,origin)=="heatrock","making room must survive a walk inside storage range")
    here=pt(34)
    assert(not S.Recipe(bot,origin),"a road between plots is not home")
    here=pt(45)
    assert(S.Recipe(bot,origin)=="heatrock","registered storage plot")
    stock.heatrock=2
    assert(not S.Recipe(bot,origin),"a new spare cancels material retrieval")
    TheWorld.components,bot.actor.GetPosition=world,at
    stock.heatrock=0
    assert(S.StoneGap(bot,stock)==2)
    c.IsFull=yes
    assert(S.StoneGap(bot,stock)==0 and S.StoneGap(bot,stock,true)==1)
    assert(S.StoneGap(bot,stock,nil,true)==2,"a full fridge cannot erase the spring ore deficit")
    c.IsFull=no
    stock.heatrock=2
    assert(not S.Recipe(bot,origin),"no third stone")
    stock.umbrella_part=1
    assert(S.Recipe(bot,origin)=="umbrella")
    stock.eyebrellahat_part=1
    assert(S.Recipe(bot,origin)=="eyebrellahat")
    stock.umbrella=1
    assert(not S.Recipe(bot,origin),"one usable umbrella suffices")
    stock.umbrella=nil
    local root,part={}, {components={inventoryitem={owner=box}},HasTag=no}
    package.loaded.wicker_brightshade={Present=yes}
    package.loaded.wicker_frost_harvest={
        StockAccess=function()return false,root end,
        OpenStock=function(_,r,b,needed,inspect)return r==root and b==box and inspect and needed() end,
    }
    function bot:eachStockOf(name,visit)if name=="eyebrellahat_part" then visit(part,false) end end
    package.loaded.wicker_knowledge.Plan=function(_,name)
        if name=="umbrella" then return true end
        return nil,"missing:eyebrellahat_part"
    end
    assert(S.Recipe(bot,origin)=="umbrella","never use staff when the alternative umbrella is accessible")
    stock.umbrella_part=nil
    local name,guard=S.Recipe(bot,origin)
    assert(name=="eyebrellahat" and guard.root==root and guard.item==part)
    part.components.inventoryitem.islockedinslot=true
    assert(not S.Recipe(bot,origin),"locked ingredients cannot justify a staff trip")
    part.components.inventoryitem.islockedinslot=false
    package.loaded.wicker_frost_harvest.StockAccess=no
    assert(not S.Recipe(bot,origin),"wild plant cannot unlock a crafting request")
end
