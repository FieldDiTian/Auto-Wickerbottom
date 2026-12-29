-- Native temperature, inventory and action interfaces with no game process.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local function zero() return 0 end
local function nilfn() end
local V={};V.__index=V
function Vector3(x,y,z)return setmetatable({x=x,y=y,z=z},V)end
function V:Get()return self.x,self.y,self.z end
function V:LengthSq() return self.x^2+self.z^2 end
function V:GetNormalized() return self*(1/math.sqrt(self:LengthSq())) end
function V:DistSq(p)return (self.x-p.x)^2+(self.z-p.z)^2 end
function V:Dist(p)return math.sqrt(self:DistSq(p))end
function V.__add(a,b)return Vector3(a.x+b.x,0,a.z+b.z)end
function V.__sub(a,b)return Vector3(a.x-b.x,0,a.z-b.z)end
function V.__mul(a,n)return Vector3(a.x*n,0,a.z*n)end
local clear=true
package.loaded.wicker_field_safety={SafeAt=function()return clear end,SafePoint=function()return clear end}
local recipes=0
package.loaded.wicker_knowledge={Plan=function() recipes=recipes+1 end}
package.loaded.wicker_summer={Plan=nilfn}
function GetTime()return 0 end
EQUIPSLOTS={HEAD="head",HANDS="hand",BODY="body"}
SEASONS={SUMMER="summer",WINTER="winter"}
ACTIONS={EQUIP={}}
TUNING={NIGHT_SEGS_DEFAULT=2,DUSK_SEGS_DEFAULT=4,DAY_SEGS_DEFAULT=10,SEG_TIME=30,TOTAL_DAY_TIME=480,INSULATION_SMALL=60,INSULATION_MED=120}
TheWorld={components={},state={temperature=-15,isday=true},HasTag=no,Pathfinder={IsClear=yes}}
function GetTemperatureAtXZ(x) return x>50 and (TheWorld.state.override or TheWorld.state.temperature) or TheWorld.state.temperature end
local sources={}
TheSim={GetLightAtPoint=function() return 1 end,FindEntities=function()local result={};for _,v in ipairs(sources) do result[#result+1]=v end;return result end}
local home=Vector3(0,0,0)
local serial=0
local function entity(name,x)
    serial=serial+1
    return {GUID=serial,prefab=name,components={},IsValid=yes,HasTag=no,GetPosition=function()return Vector3(x,0,0) end}
end
local a=entity("wickerbottom",0)
local pos=home
a.GetPosition=function()return pos end
function a:GetDistanceSqToInst(v)return pos:DistSq(v:GetPosition())end
local bag,boxes={},{}
local slots={}
local inv={equipslots=slots,GetEquippedItem=function(_,s)return slots[s]end,CanAcceptCount=function()return 1 end}
function inv:FindItems(pred)local result={};for _,v in ipairs(bag)do if pred(v)then result[#result+1]=v end end;return result end
function inv:Has(name,n)local got=0;for _,v in ipairs(bag)do if v.prefab==name then got=got+1 end end;return got>=n,got end
local t={current=36,overheattemp=70,totalmodifiers=0,GetMoisturePenalty=zero}
function t:GetCurrent()return self.current end
function t:GetInsulation()
    local cold,hot=0,0
    for _,v in pairs(slots)do local ins=v.components.insulator;if ins then local n,season=ins:GetInsulation()
        if season==SEASONS.WINTER then cold=cold+n else hot=hot+n end end end
    return cold,hot
end
a.components={temperature=t,inventory=inv,locomotor={GetRunSpeed=function()return 6 end}}
local reserve=0
local h={actor=a,stores=boxes,nearby={},available=yes,reserved=function()return reserve end}
function h:eachStock(fn)for _,v in ipairs(bag)do fn(v,true)end;for _,b in ipairs(boxes)do for _,v in ipairs(b.items)do fn(v,false)end end end
function h:counts()local c={};self:eachStock(function(v)c[v.prefab]=(c[v.prefab]or 0)+1 end);return c end
local issued
function h:fetch(name,n,valid,eligible)issued={name=name,n=n,valid=valid,eligible=eligible};return true end
function h:inventoryAction(v,act,valid,label)issued={item=v,valid=valid,label=label};return true end
function h:walkOut(v,p,valid,label)issued={source=v,p=p,valid=valid,label=label};return true end
local function garment(name,season,strength,fuel)
    local v=entity(name,3)
    v.components.inventoryitem={}
    v.components.equippable={equipslot=EQUIPSLOTS.HEAD,IsRestricted=no}
    v.components.insulator={GetInsulation=function()return strength,season end,IsType=function(_,s)return s==season end}
    v.components.fueled={currentfuel=fuel,rate=1,rate_modifiers={Get=function()return 1 end},IsEmpty=function(self)return self.currentfuel<=0 end}
    return v
end
local box=entity("treasurechest",4)
box.components.container={IsOpenedByOthers=no}
boxes[1]=box
local coat=garment("winterhat",SEASONS.WINTER,120,200)
coat.components.inventoryitem.owner=box;box.items={coat}
local Climate=require("wicker_climate")
TheWorld.state.temperature,t.current=-20,11
assert(Climate.Trip(h,home,24).direction=="cold","prepare while still dry and above freezing at 11 C")
assert(not Climate.ReturnGear(h) and not issued,"no chest approach on the walk home")
bag,box.items,coat.components.inventoryitem.owner={coat},{},a
assert(Climate.ReturnGear(h) and issued.item==coat and issued.valid(),"use carried gear on the walk home")
bag,box.items,coat.components.inventoryitem.owner={},{coat},box
assert(not issued.valid(),"revalidate possession before putting it on")
TheWorld.state.temperature,t.current=85,60
assert(Climate.Trip(h,home,24).direction=="hot","prepare before heat damage at 60 C")
TheWorld.state.temperature,t.current=-15,36
local winter=Climate.Trip(h,home,80)
assert(winter and winter.direction=="cold" and not Climate.Trip(h,home,20),"dry and comfortable now; unsafe only on the long trip")
assert(Climate.Work(h,home,winter,no) and issued.name=="winterhat" and issued.eligible(coat) and issued.valid())
reserve=1;assert(not issued.valid(),"reserve changed on approach");reserve=0
bag[1]=coat;box.items={};coat.components.inventoryitem.owner=a
assert(Climate.Work(h,home,winter,no) and issued.item==coat and issued.valid())
slots.head=coat;bag={}
assert(not Climate.Trip(h,home,80),"native insulation now covers the round trip")
coat.components.fueled.currentfuel=4
assert(Climate.Trip(h,home,80),"near-empty clothing does not last until return")
local fire=entity("firepit",16)
fire.components.heater={GetHeat=function()return 85 end,IsExothermic=yes,IsEndothermic=no,GetHeatRadiusCutoff=function()return 10 end}
sources={fire}
assert(Climate.Work(h,home,winter,no) and issued.source==fire and issued.p.x<16 and issued.valid())
for _,name in ipairs({"dragonflyfurnace","stafflight"}) do
    fire.prefab=name
    assert(Climate.Work(h,home,winter,no) and issued.source==fire and issued.valid(),name)
end
clear=false;assert(not issued.valid(),"a newly unsafe approach cannot continue")
clear=true;fire.IsValid=no;assert(not issued.valid(),"the heat source was removed")
local nearbyFurnace=entity("dragonflyfurnace",2)
nearbyFurnace.components.heater=fire.components.heater
t.current,t.rate=71,1
sources={nearbyFurnace}
assert(Climate.LeaveExposure(h,true) and issued.p:Dist(nearbyFurnace:GetPosition())>10 and issued.valid())
t.rate,t.current=-1,60;assert(not issued.valid(),"stop escaping once temperature has recovered and is falling")
do
    local Decision=require("wicker_decision")
    local day,warm,summer=TheWorld.state.isday,TUNING.WARM_DEGREES_PER_SEC,TheWorld.state.issummer
    TheWorld.state.isday,TheWorld.state.issummer,TUNING.WARM_DEGREES_PER_SEC=true,true,1
    t.current,t.rate,t.IsOverheating=60.3,1,no
    ACTIONS.TILL={id="TILL",distance=.5}
    local plot=Vector3(14,0,0)
    local step={action=ACTIONS.TILL,distance=.5,GetActionPoint=function() return plot end}
    local pending={best=14,progressTime=0,deadline=30}
    local state={thermalDeadline=true,preparation="exposure",untilDark=100}
    local function abort()
        return Decision.Preempt({id="farm",priority=0},{id="prepare_survival",priority=5},
            "travel",step,state,h,pending)
    end
    assert(not abort(),"tilling across the furnace already takes her out")
    plot.x=12.4;assert(abort(),"the native stop can still be in range")
    plot.x=14;sources[2]=fire;assert(abort(),"another heater covers the destination")
    sources[2]=nil;clear=false;assert(abort(),"unsafe leg")
    clear=true;pending.progressTime=-1;assert(abort(),"stalled")
    pending.progressTime=0;pending.best=12;assert(abort(),"backtracking")
    pending.best=14;t.rate=2;assert(abort(),"heating too fast")
    t.rate=1;t.current=66;assert(abort(),"insufficient margin")
    t.current=60;state.untilDark=3;assert(abort(),"insufficient daylight")
    state.untilDark=100;state.requiredLight=true;assert(abort(),"need light")
    state.requiredLight=nil;state.retreat=true;assert(abort(),"retreat")
    state.retreat=nil;TheWorld.state.isday=false;assert(abort(),"night")
    TheWorld.state.isday,TUNING.WARM_DEGREES_PER_SEC,TheWorld.state.issummer=day,warm,summer
    t.IsOverheating,t.current,t.rate,ACTIONS.TILL=nil,60,-1,nil
end
nearbyFurnace.prefab="lava_pond"
nearbyFurnace.components.propagator={spreading=true,damages=true,damagerange=5}
t.current,t.rate=82,-.01
assert(not Climate.StationaryHeater(nearbyFurnace) and Climate.LeaveExposure(h,true) and issued.valid(),"escape a harmful heater even at a hot equilibrium")
local iceFire=entity("coldfirepit",1)
iceFire.components.heater={GetHeat=function() return -25 end,IsEndothermic=yes,IsExothermic=no,GetHeatRadiusCutoff=function() return 8 end}
t.current=-1;sources={iceFire}
assert(Climate.LeaveExposure(h,false) and issued.p:Dist(iceFire:GetPosition())>8 and issued.valid())
slots.head=nil;sources={}
TheWorld.state.temperature=77;t.current=46
local summer=assert(Climate.Trip(h,home,60));assert(summer.direction=="hot")
local hat=garment("strawhat",SEASONS.SUMMER,120,200)
bag[1]=hat
assert(Climate.Work(h,home,summer,no) and issued.item==hat)
slots.head=hat;bag={}
assert(not Climate.Trip(h,home,60),"summer insulation changes the estimate")
slots.head=nil
local stone=entity("heatrock",0)
stone.components.temperature={GetCurrent=zero,GetInsulation=function()return 120,120 end}
stone.components.heater={GetCarriedHeat=function()return -10,3 end,IsEndothermic=yes}
bag[1]=stone
assert(not Climate.Trip(h,home,60) and Climate.Trip(h,home,420),"a chilled stone helps until it warms")
bag={};local cool=entity("coldfirepit",12)
cool.components.heater={GetHeat=function()return -30 end,IsEndothermic=yes,IsExothermic=no,GetHeatRadiusCutoff=function()return 8 end}
sources={cool}
assert(Climate.Work(h,home,summer,no) and issued.source==cool and issued.valid())
pos=issued.p
local ok,why,delay=Climate.Work(h,home,summer,no)
assert(not ok and why=="cooling beside an endothermic source" and delay>0)
TheWorld.state.temperature=21;TheWorld.state.override=81
assert(not Climate.Trip(h,home,70) and Climate.Trip(h,home,70,{point=Vector3(60,0,0)}),"the route crosses a different local climate")
-- Exercise the public survival hooks used by Brain, including summer and
-- winter independently of the urgent thermal-damage branch.
package.loaded.wicker_summer=nil
do
    local summer=TheWorld.state.issummer
    TheWorld.state.issummer=true
    local heat={IsOverheating=no,overheattemp=70,GetCurrent=function()return 58.72 end,rate=1,delta=24}
    local dog={components={combat={},locomotor={runspeed=10}},HasTag=function(_,tag)return tag=="hound" end,
        sg={currentstate={name="taunt"}}}
    local bot={components={temperature=heat,locomotor=a.components.locomotor},IsNear=yes,Transform={GetWorldPosition=function()return 0,0,0 end}}
    assert(Climate.Hot(bot) and not Climate.HeatFight(bot,dog),"barking alone must not cancel the first cooling trip")
    dog.sg.currentstate.name="run"
    assert(Climate.HeatFight(bot,dog),"a faster pursuer still needs a defense")
    dog.sg.currentstate.name="taunt"
    bot._wickerLastAttacker,bot._wickerHitTime=dog,GetTime()
    assert(Climate.HeatFight(bot,dog),"a real bite changes the decision")
    heat.rate=-1
    assert(not Climate.Hot(bot),"release when the warming forecast clears")
    TheWorld.state.issummer=summer
end
local Survival=require("wicker_survival")
t.IsOverheating=function(self)return self.current>self.overheattemp end
a.IsInLight=yes
a.components.moisture={GetMoisturePercent=zero}
TheWorld.state.override=nil
TheWorld.state.temperature,t.current,t.rate,t.delta=-20,11,-1,-31
bag={coat};slots.head=nil;coat.components.fueled.currentfuel=200
assert(Survival.PreparationReason(h,home)=="warm up before cold exposure")
assert(Survival.Prepare(h,home) and issued.item==coat and issued.valid())
TheWorld.state.temperature,t.current,t.rate,t.delta=85,60,1,25
bag={hat}
assert(Survival.PreparationReason(h,home)=="cool down before heat exposure")
assert(Survival.Prepare(h,home,nil,Survival.TripClimate(h,home,60)) and issued.item==hat and issued.valid())
do
    local old=garment("strawhat",SEASONS.SUMMER,120,44)
    local fuel=old.components.fueled
    fuel.fueltype,fuel.maxfuel="USAGE",2400
    function fuel:GetPercent() return self.currentfuel/self.maxfuel end
    local prior=TUNING.STARTING_TEMP
    TUNING.STARTING_TEMP=35
    slots.head=entity("goggleshat",0)
    for _,items in ipairs({{old,hat},{hat,old}}) do
        bag,issued=items,nil
        assert(Survival.BaseEmergency(h,"hot",nil,home) and issued.item==hat,
            "a sewable awaiting repair cannot mask the spare during an emergency")
    end
    bag,slots.head,TUNING.STARTING_TEMP={hat},nil,prior
end
print("PASS dry-winter and summer trip budgets, native gear wear, reserve-to-equip, disappearing source, safe approach, chilled stone and route climate")

-- Day 270. An active Ice Crystaleyezer holds the base at -10 C while work
-- outside the radius is in summer heat. Replan after *every* native equip.
do
    local savedPos,savedSources,savedBag,savedHead,read=pos,sources,bag,slots.head,GetTemperatureAtXZ
    pos,sources=home,{}
    -- The Day 257 base has a local -10 C zone on an otherwise mild route.
    -- A return trip through the edge is different from staying at the cooler.
    bag,slots.head={},nil
    TheWorld.state.issummer,TheWorld.state.temperature=false,41
    GetTemperatureAtXZ=function(x,z) return x*x+z*z<=35^2 and -10 or 41 end
    t.current,t.rate,t.delta=21,-.02,-.3
    assert(Climate.Local(h),"first check the cold yard")
    h.winterCharge={spot=pos,start=-25,expires=100}
    assert(not Climate.Local(h) and not Climate.Local(h),"the same weak furnace cannot restart the wait")
    local unsafe=Climate.WorkTrip(h,home,60,{point=Vector3(11,0,0)})
    assert(unsafe and unsafe.deferGear,"reject the outing without restarting the same wait")
    t.delta=-25
    assert(Climate.Local(h),"heater lost")
    t.current,t.delta=8,0
    assert(Climate.Local(h),"stay warm at low body temperature")
    t.current,pos=21,Vector3(2,0,0)
    assert(Climate.Local(h) and not h.chargeSpot,"stepping off the warm spot restores the forecast")
    pos,h.chargeStalled=home,nil
    t.current,t.rate,t.delta=40,-1,-50
    assert(not Climate.Trip(h,home,93,{point=Vector3(200,0,0)}))
    assert(Climate.Trip(h,home,93,{point=Vector3(12,0,0)}).direction=="cold")
    t.current=4
    assert(Climate.Trip(h,home,93,{point=Vector3(200,0,0)}).direction=="cold")
    TheWorld.state.issummer,TheWorld.state.temperature=true,85
    GetTemperatureAtXZ=function(x,z) return x*x+z*z<=35^2 and -10 or 85 end
    t.current,t.rate,t.delta=51,-.2,-61
    local eye=garment("eyebrellahat",SEASONS.SUMMER,240,3000)
    local tam=garment("walrushat",SEASONS.WINTER,120,8000)
    local target={point=Vector3(60,0,0)}
    slots.head,bag=tam,{eye}
    assert(not Climate.SummerCover(h,home),"do not dress for summer inside a freezing base")
    do
        local localTemp=GetTemperatureAtXZ
        GetTemperatureAtXZ=function()return 85 end
        local parasol=garment("umbrella",SEASONS.SUMMER,120,3000)
        parasol.components.equippable.equipslot=EQUIPSLOTS.HANDS
        slots.head,bag,t.current,h.materialHome=nil,{parasol,eye},20,home
        local selected,request=Climate.SummerCover(h,home)
        assert(selected and selected.item==eye,"a chilled stone and a free hand still allow an eyebrella")
        assert(Climate.WearSummerCover(h,home,selected,request) and issued.valid())
        slots.head=eye
        assert(Climate.NeedsCover(h,eye) and not Climate.NeedsCover(h,parasol),
            "packing and dressing must agree about which slot a tool needs")
        GetTemperatureAtXZ=function()return 35 end
        assert(Climate.NeedsCover(h,eye),"keep worn shade between stone swaps")
        h.climateCover=nil; GetTemperatureAtXZ=function()return -10 end
        assert(not Climate.NeedsCover(h,eye),"release shade inside a freezing base")
        GetTemperatureAtXZ=function()return 85 end
        slots.head=nil
        bag={parasol}
        assert(not Climate.SummerCover(h,home),"keep the hand free for work while cool")
        t.current=55
        assert(Climate.SummerCover(h,home).item==parasol)
        do
            local oldPos=pos
            pos,slots.hand,t.current,bag=Vector3(388,0,0),parasol,23.46,{}
            local task,pick,rock={},entity("pickaxe",388),entity("rock1",390)
            local machine={OwnsTool=function(_,record)return record==task end}
            local work={target=rock,item=pick,task=task}
            h.workTool=work
            assert(Climate.NeedsCover(h,parasol) and not Climate.ToolWindow(h,parasol,pick,machine))
            work.roundTrip=112
            assert(not Climate.Trip(h,home,112,{entity=rock}) and not Climate.ToolWindow(h,parasol,pick,machine),
                "a route safe only under the umbrella cannot release it")
            local cold=entity("heatrock",388)
            cold.components.temperature={GetCurrent=function()return 55 end,GetInsulation=function()return 120,120 end}
            cold.components.heater={GetCarriedHeat=function()return -10,2.1 end,IsEndothermic=yes}
            bag={cold}
            assert(Climate.ToolWindow(h,parasol,pick,machine) and Climate.NeedsCover(h,parasol),
                "work may use the hand, packing cannot take the umbrella")
            assert(not Climate.ToolWindow(h,parasol,hat,machine))
            work.task={}
            assert(not Climate.ToolWindow(h,parasol,pick,machine))
            work.task=task
            t.current=50
            assert(not Climate.ToolWindow(h,parasol,pick,machine))
            t.current=23.46
            cold.components.temperature.GetCurrent=function()return 90 end
            assert(not Climate.ToolWindow(h,parasol,pick,machine),"recheck warming between selection and EQUIP")
            pos,slots.hand,h.workTool=oldPos,nil,nil
        end
        slots.head,bag,t.current,h.materialHome,h.bareHands=tam,{eye},51,nil,nil
        GetTemperatureAtXZ=localTemp
    end
    local swaps=0
    for tick=1,1200 do
        local risk=Survival.TripClimate(h,home,60,target)
        if not risk then break end
        issued=nil
        if not Climate.Work(h,home,risk,no) or not issued or not issued.item then break end
        assert(issued.valid() and issued.label=="EQUIP_CLIMATE_GEAR")
        slots.head,bag=issued.item,{slots.head}
        swaps=swaps+1
    end
    assert(swaps==1 and slots.head==eye and not Survival.TripClimate(h,home,60,target),
        "leave the cold base for a hot job without switching back")
    -- Two different chores must not take turns replacing each other's hat.
    local inside={point=Vector3(8,0,0),roundTrip=60,distance=8}
    target.roundTrip,target.distance=60,60
    local s={home=home,homeDistance=0,speed=6,foodSeconds=500,loot=inside,ripe=target,
        tripClimate=function(seconds,job) return Climate.Trip(h,home,seconds,job) end}
    local ranked=require("wicker_decision").Rank(s,"prepare_survival")
    assert(#ranked==1 and ranked[1].id=="harvest" and not s.requiredClimate,
        "start the ready job and leave the cold job blocked")
    t.current=18
    assert(not Climate.Local(h) and not Survival.TripClimate(h,home,60,inside),
        "summer cooling at home does not trigger a winter hat while comfortable")
    t.current=8
    assert(Climate.Local(h).direction=="cold" and not Climate.Local(h).deferGear,
        "actual exposure can interrupt immediately")
    t.current=51
    local clock=GetTime
    GetTime=function() return 5 end
    local later=assert(Climate.Trip(h,home,60,inside))
    assert(later.direction=="cold" and not later.deferGear,"a stalled departure must release the slot")
    GetTime=clock
    h.climateDeparture=nil
    -- A coat about to expire before the return must not cover the last leg.
    eye.components.fueled.currentfuel=20
    assert(Climate.Trip(h,home,60,target).direction=="hot")
    eye.components.fueled.currentfuel=3000
    -- With no known destination, budget both extremes conservatively.
    -- Losing either hat would undo the last decision. Keep the head slot
    -- and look for an independent source of protection.
    local warmHome=target.point
    local cold=assert(Climate.Trip(h,warmHome,60))
    issued=nil
    assert(cold.direction=="cold" and not Climate.Work(h,warmHome,cold,no) and not issued)
    local vest=garment("trunkvest_winter",SEASONS.WINTER,120,8000)
    vest.components.equippable.equipslot=EQUIPSLOTS.BODY
    bag={tam,vest}
    assert(not Climate.Work(h,warmHome,cold,no) and not issued,"a stale cold forecast cannot equip winter gear at 51 in summer")
    TheWorld.state.issummer=false
    assert(Climate.Work(h,warmHome,cold,no) and issued.item==vest and issued.valid())
    TheWorld.state.issummer=true
    -- A swap may be safe for a short crossing but must not immediately
    -- trigger the local 24-second cold forecast on the next decision.
    slots.head,bag=tam,{eye}
    t.current=23
    local hot=assert(Climate.Trip(h,home,60,target))
    issued=nil
    assert(not Climate.Local(h) and hot.direction=="hot")
    assert(not Climate.Work(h,home,hot,no) and not issued,"keep the warm hat until departure is safe")
    -- If the destination moves into the cold region, a queued swap is stale.
    t.current=51
    hot=assert(Climate.Trip(h,home,60,target))
    assert(Climate.Work(h,home,hot,no) and issued.item==eye and issued.valid())
    target.point.x=10
    assert(not issued.valid())
    print("PASS mixed-climate route, stable head slot, alternate vest and changed destination")
    pos,sources,bag,slots.head,GetTemperatureAtXZ=savedPos,savedSources,savedBag,savedHead,read
    TheWorld.state.issummer,TheWorld.state.temperature=nil,85
    t.current,t.rate,t.delta=60,1,25
    h.climateCover,h.climateDeparture=nil,nil
end

-- The actual article in the pack can prevent both a pickup and a stored
-- upgrade even when a teammate gives a different prefab during the walk.
local oldFind=TheSim.FindEntities
a.Transform={};TheWorld.Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsPointNearHole=no}
function V:LengthSq()return self.x*self.x+self.z*self.z end
local loose=garment("catcoonhat",SEASONS.WINTER,100,200)
loose.components.inventoryitem.canbepickedup=true
loose.components.equippable.IsEquipped=no
loose.IsInLimbo=no;loose.HasOneOfTags=no
TheSim.FindEntities=function(sim,x,y,z,r,tags,...)
    if tags and tags[1]=="_inventoryitem" then return {loose} end
    return oldFind(sim,x,y,z,r,tags,...)
end
function h:pickup(v,valid)issued={picked=v,valid=valid};return valid() end
TheWorld.state.temperature,t.current,t.rate,t.delta=-15,36,-1,-51
bag={};slots.head=nil;box.items={coat};coat.components.inventoryitem.owner=box
assert(Climate.Work(h,home,winter,no) and issued.picked==loose and issued.valid())
local given=garment("beefalohat",SEASONS.WINTER,240,300)
given.components.inventoryitem.owner=a;bag={given}
assert(not issued.valid() and Climate.Work(h,home,winter,no) and issued.item==given)
bag={};loose.components.inventoryitem.owner=box
assert(Climate.Work(h,home,winter,no) and issued.name==coat.prefab and issued.valid())
bag={given};assert(not issued.valid(),"a direct gift cancels fetching the less effective coat")
print("PASS thermal clothing follows carried, safe ground, then storage and reacts to received equipment")

TUNING.STARTING_TEMP=35
ACTIONS.UNEQUIP={}
function h:inventoryAction(item,action,valid)
    assert(action==ACTIONS.UNEQUIP)
    issued={item=item,valid=valid}
    return valid()
end
function t:IsFreezing() return self.current<0 end
slots.head=given
TheWorld.state.temperature,t.current,t.rate=-10,76,-.077
assert(Climate.ShedInsulation(h,true) and issued.item==given)
t.current=69;assert(not issued.valid(),"stop stripping once native heat damage has ended")
t.current=76;slots.head.components.inventoryitem.islockedinslot=true
assert(not Climate.ShedInsulation(h,true))
slots.head=hat
TheWorld.state.temperature,t.current,t.rate=80,-4,.15
assert(Climate.ShedInsulation(h,false) and issued.item==hat)
TheWorld.state.temperature=-10;assert(not issued.valid(),"keep the garment if the surrounding air changes")
print("PASS stow opposite-season insulation during native thermal damage and recheck on arrival")

-- Native cold fire pits carry the fuel themselves and the heat on a fire FX.
-- Recall a previously seen pit from the other side of the kitchen.
local pit=entity("coldfirepit",55)
local burning=false
pit.components.burnable={IsBurning=function()return burning end}
pit.components.fueled={currentfuel=0,rate=1,rate_modifiers={Get=function()return 1 end},
    IsEmpty=function(self)return self.currentfuel==0 end}
h.summerPit=nil
pos=home;sources={pit};clear=true;TheWorld.state.isnight=false
local function refuel(_,target,_,_,demand,inspect)
    assert(target==pit and inspect and demand()>0)
    return true
end
do
    local nearby=h.nearby
    local lost=entity("dragonflyfurnace",0)
    lost.IsValid=no
    lost.GetPosition=function() error("removed furnace has no transform") end
    h.nearby={lost}
    Climate.SeekSource(h,home,"cold",yes,no,true)
    local cold=entity("firepit",1)
    cold.components.fueled={maxfuel=100,currentfuel=0,rate=1,rate_modifiers={Get=function()return 1 end},IsEmpty=yes}
    local prior,valid=sources
    sources={cold}
    assert(Climate.SeekSource(h,home,"cold",yes,function(_,target,_,_,demand)
        assert(target==cold and demand()>0)
        valid=demand
        return true
    end))
    clear,pos=false,Vector3(10,0,0)
    assert(valid(true) and not valid(),"finish fetching, then recheck the route to the pit")
    cold.components.fueled.currentfuel=100
    assert(not valid(true),"another player filled the pit")
    clear,pos=true,home
    cold.components.fueled.IsEmpty=no
    cold.components.burnable={IsBurning=yes}
    local acted,resting,source=Climate.SeekSource(h,home,"cold",yes,no)
    assert(not acted and resting and source==cold,"retain the pit when the flame needs strengthening")
    clear,pos,sources=true,home,prior
    h.nearby=nearby
end
assert(Climate.SeekSource(h,home,"hot",yes,refuel,true) and h.summerPit==pit)
pos=Vector3(54,0,0);clear=false
assert(Climate.SeekSource(h,home,"hot",yes,refuel,true),
    "an unlit hearth already within reach can receive fuel when its approach becomes unsafe")
clear=true
pos=Vector3(-18,0,0);sources={};burning=true;pit.components.fueled.currentfuel=120
assert(Climate.SeekSource(h,home,"hot",yes,no) and issued.source==pit and issued.valid())
burning=false;assert(not issued.valid(),"a remembered fire must still be burning")
print("PASS rediscover the unlit summer pit, then return to its live fire beyond local sight")

local campRecipe={name="campfire"}
function GetValidRecipe(name) if name=="campfire" then return campRecipe end end
pos=home
TheWorld.state.isday,TheWorld.state.season=true,"winter"
a.components.hunger={GetPercent=function() return .8 end}
local buffered,spent=false,0
a.components.builder={
    IsBuildBuffered=function(_,name) return name=="campfire" and buffered end,
    KnowsRecipe=function(_,recipe) return recipe==campRecipe end,
    HasIngredients=function(_,recipe) return recipe==campRecipe end,
    BufferBuild=function(_,name) assert(name=="campfire"); buffered=true;spent=spent+1 end,
}
do
    -- The same furnace and tree used to win alternating decisions.
    local rain,dark=require("wicker_rain"),require("wicker_dark")
    local before={sources,bag,inv.equipslots,TheWorld.state}
    local plan,window,climate=rain.Plan,Survival.NightWindow,Climate.Local
    local fixed,at,near=dark.RainRefuge,dark.RefugeAt,dark.NearbyLamp
    local walk,each,worldPos=h.walkOut,h.eachStock,a.Transform.GetWorldPosition
    a.Transform.GetWorldPosition=function() return pos:Get() end
    local tree,other=entity("evergreen",6),entity("evergreen",10)
    tree.HasTag,other.HasTag,tree.HasOneOfTags,other.HasOneOfTags=yes,yes,no,no
    rain.Plan=function() return "shelter" end
    Climate.Local,dark.NearbyLamp,h.eachStock=nilfn,nilfn,nilfn
    Survival.NightWindow=function()return 60,120 end
    TheWorld.state={isdusk=true,israining=true,season="spring"}
    sources,bag,inv.equipslots={tree,other},{},{}
    dark.RainRefuge=function()return {here=true,point=home,seconds=math.huge} end
    local function cover()
        local rows={}
        Survival.PrepareOptions(h,home,true,nil,rows)
        for _,r in ipairs(rows)do if r.kind=="rain_shelter" then return r end end
    end
    dark.RefugeAt=nilfn
    assert(not cover(),"a dark tree must not pull her straight back out of her only night refuge")
    dark.RefugeAt=function(_,p,seconds) return p.x>8 and seconds>=180 and other or nil end
    h.walkOut=function(_,v,p,valid) return {tree=v,valid=valid} end
    local offered=assert(cover()).run()
    assert(offered.tree==other and offered.valid(),"use the lit canopy even when another tree is closer")
    dark.RefugeAt=nilfn
    assert(not offered.valid(),"recheck a lost emitter before completing the walk")
    dark.RainRefuge=nilfn
    local known=a.components.builder.KnowsRecipe
    a.components.builder.KnowsRecipe=no
    assert(cover().run().tree==tree,"rain cover remains useful when no fixed alternative exists")
    local spot=pos
    pos=home+Vector3(90,0,0)
    assert(Survival.LightBeforeRain(h,home) and not cover(),"far from home without a light, do not wait out the rain")
    pos=spot
    a.components.builder.KnowsRecipe=known
    do
        -- SV1: 150 grass at home, the fire low and the lamp empty at dusk.
        local K=package.loaded.wicker_knowledge
        local oldPlan,oldCraft=K.Plan,K.Craft
        K.Plan=function(_,id) return id=="torch" and {kind="fetch"} end
        local made
        K.Craft=function(_,id,_,needed) made=id;return needed() end
        rain.Plan,sources=nilfn,{}
        local knows=a.components.builder.KnowsRecipe
        a.components.builder.KnowsRecipe=no
        pos=home
        local left=60
        Survival.NightWindow=function() return left,120 end
        local function torch()
            local rows={}
            Survival.PrepareOptions(h,home,true,nil,rows)
            for _,r in ipairs(rows) do if r.name=="torch" then return r end end
        end
        assert(not torch(),"at home there is still time for the fire")
        left=40
        assert(torch().run() and made=="torch","before dark, with no fire that lasts, she makes a torch")
        K.Plan,K.Craft,pos=oldPlan,oldCraft,spot
        a.components.builder.KnowsRecipe=knows
    end
    sources,bag,inv.equipslots,TheWorld.state=unpack(before)
    rain.Plan,Survival.NightWindow,Climate.Local=plan,window,climate
    dark.RainRefuge,dark.RefugeAt,dark.NearbyLamp=fixed,at,near
    h.walkOut,h.eachStock,a.Transform.GetWorldPosition=walk,each,worldPos
end
local kitPlan={kind="fetch",prefab="log",total=2}
package.loaded.wicker_knowledge.PlanPlacement=function(_,recipe) assert(recipe==campRecipe);return kitPlan end
do
    -- D162: the furnace was lost in a raid. There is light, grass and
    -- a box of logs, but the stock campfire recipe cannot be paid yet.
    local saveBag,saveSlots,previous=bag,slots,issued
    local day,summer=TheWorld.state.isday,TheWorld.state.issummer
    local temp,rate,delta=t.current,t.rate,t.delta
    local oldHeld,oldIngredients=h.held,a.components.builder.HasIngredients
    local freezing=t.IsFreezing
    local oldSources=sources
    TheWorld.state.isday,TheWorld.state.issummer=false,false
    t.current,t.rate,t.delta=-1,-.1,-5
    t.IsFreezing=function()return t.current<0 end
    h.held=function() end
    a.components.builder.HasIngredients=no
    sources,bag,slots,issued={},{},{},nil
    inv.equipslots=slots
    kitPlan.recipe=campRecipe
    sources={nearbyFurnace}
    local prefab=nearbyFurnace.prefab
    nearbyFurnace.prefab="dragonflyfurnace"
    nearbyFurnace.components.propagator=nil
    Survival.BaseEmergency(h,"cold",nil,home)
    assert(not issued or not issued.name,"use the furnace instead of fetching logs")
    sources,issued={},nil
    assert(Survival.BaseEmergency(h,"cold",nil,home) and issued.name=="log" and issued.n==2 and issued.valid(),
        "seek the missing recipe ingredients even when daylight is gone")
    local taking=issued
    t.current=24
    assert(not taking.valid(),"a resolved emergency ends the withdrawal")
    t.current=-1
    pos=Vector3(60,0,0)
    assert(not taking.valid() and not Survival.BaseEmergency(h,"cold",nil,home),"do not recall a distant fighter")
    pos=home
    nearbyFurnace.prefab=prefab
    sources,bag,slots,issued=oldSources,saveBag,saveSlots,previous
    inv.equipslots=slots
    h.held,a.components.builder.HasIngredients=oldHeld,oldIngredients
    t.IsFreezing=freezing
    t.current,t.rate,t.delta=temp,rate,delta
    TheWorld.state.isday,TheWorld.state.issummer=day,summer
end
assert(Survival.PackFireKit(h,home) and issued.name=="log" and issued.valid())
kitPlan={kind="craft",recipe=campRecipe}
assert(not issued.valid() and Survival.PackFireKit(h,home) and spent==1)
assert(not Survival.PackFireKit(h,home) and spent==1)
print("PASS fetch the missing campfire ingredients and buffer the native recipe exactly once")

TheWorld.state.season="summer"
campRecipe={name="coldfire"}
function GetValidRecipe(name) if name=="coldfire" then return campRecipe end end
buffered=false
a.components.builder.IsBuildBuffered=function(_,name) return name=="coldfire" and buffered end
a.components.builder.BufferBuild=function(_,name) assert(name=="coldfire"); buffered=true;spent=spent+1 end
kitPlan={kind="craft",recipe=campRecipe}
assert(Survival.PackFireKit(h,home) and not Survival.PackFireKit(h,home) and spent==2)
print("PASS prebuild the native endothermic fire for summer travel")
do
    local previous,oldround,mod,oldbag=issued,RoundBiasedUp,a.components.builder.ingredientmod,bag
    local spaces,request=1
    RoundBiasedUp=function(n)return n end
    a.components.builder.ingredientmod=1
    buffered=false
    campRecipe.ingredients={{type="cutgrass",amount=3},{type="nitre",amount=2}}
    kitPlan={kind="fetch",prefab="cutgrass",total=3,recipe=campRecipe}
    h.freeSlots=function() return spaces end
    h.deposit=function(_,bill) request=bill;return false end
    issued,bag=nil,{}
    local summer=require("wicker_summer")
    local rotation=summer.HasRotation
    summer.HasRotation=yes
    assert(not Survival.FireKit(h,home) and not Survival.PackFireKit(h,home) and not request)
    assert(Survival.FireKit(h,home,true)==kitPlan,"an explicit raid request still checks its kit")
    summer.HasRotation=rotation
    assert(not Survival.PackFireKit(h,home) and not issued and request.slots==2 and request.needed())
    assert(request.recipeParts.cutgrass and request.recipeParts.nitre)
    spaces=2
    assert(Survival.PackFireKit(h,home) and issued.name=="cutgrass" and issued.valid())
    assert(h.craftHold.needs.cutgrass==3 and h.craftHold.needs.nitre==2)
    buffered=true
    assert(not request.needed() and not issued.valid())
    h.freeSlots,h.deposit,h.craftHold,campRecipe.ingredients=nil,nil,nil,nil
    issued,RoundBiasedUp,a.components.builder.ingredientmod,bag=previous,oldround,mod,oldbag
end

local torchRecipe={name="torch",ingredients={{type="cutgrass",amount=2},{type="twigs",amount=2}}}
function GetValidRecipe(id) return id=="torch" and torchRecipe end
function RoundBiasedUp(n) return math.floor(n+.5) end
a.components.builder.ingredientmod=1
a.components.builder.KnowsRecipe=function(_,r) return r==torchRecipe end
Survival.NightWindow=function() return 60,120 end
h.counts=function() return {cutgrass=5,twigs=8} end
h.reserved=function(_,name) return name=="cutgrass" and 2 or 0 end
local held={}
inv.Has=function(_,name,n) return (held[name] or 0)>=n,held[name] or 0 end
bag={}
TUNING.TORCH_FUEL,TUNING.TORCH_RAIN_RATE=75,1.5
do
    local light=require("wicker_light_budget")
    assert(light.TorchKits(0,60)==1 and light.TorchKits(0,120)==2)
    assert(light.TorchKits(60,120)==1 and light.TorchKits(135,120)==0)
    TheWorld.state.israining,TheWorld.state.precipitationrate=true,1
    assert(light.TorchKits(0,120)==5)
    TheWorld.state.israining,TheWorld.state.precipitationrate=nil,nil
end
local material,amount=Survival.TorchStock(h,home)
assert(material=="cutgrass" and amount==3,"reserve two shared grass even when short")
held.cutgrass,held.twigs=24,2
material,amount=Survival.TorchStock(h,home)
assert(material=="twigs" and amount==4,"one torch will run out before dawn")
held.twigs=4
assert(not Survival.TorchStock(h,home))
held.cutgrass,held.twigs=2,2
do
    local K=package.loaded.wicker_knowledge
    local craft,plan=K.Craft,K.Plan
    local check
    K.Craft=function(_,id,localOnly,valid)
        assert(id=="torch" and localOnly and valid())
        check=valid
        return true
    end
    K.Plan=function() return {kind="craft"} end
    local access=Survival.PostAccess
    Survival.PostAccess=no
    assert(Survival.LeaveGlow(h,false,home) and check(),"prepare for an unlit cooling route")
    Survival.PostAccess=yes
    assert(not check() and not Survival.LeaveGlow(h,false,home),"cancel if the route has become lit")
    Survival.PostAccess=access
    K.Craft,K.Plan=craft,plan
end
held.twigs=nil;TheWorld.state.isnight=true
assert(not Survival.TorchStock(h,home),"at night the distant chest is no longer a safe place to get twigs")
print("PASS budget torch supplies through dawn, preserve shared reserves, stop fetching at night")
TheWorld.state.iswinter=true
TUNING.MED_FUEL=60
assert(Climate.WoodGoal()==18)
TheWorld.state.iswinter=false
assert(Climate.WoodGoal()==5)
print("PASS budget two winter days of fuel using the native log fuel value")
do
    local state=TheWorld.state
    local day,winter=state.isday,state.iswinter
    state.isday,state.iswinter=true,true
    local stock,held={log=5,charcoal=91,driftwood_log=75},{}
    local near=setmetatable({DistSq=function() return 0 end},{})
    local h={counts=function() return stock end,reserved=function() return 0 end,nearby={},
        nightHearth={IsValid=function() return true end},
        actor={GetPosition=function() return near end,components={hunger={GetPercent=function() return .8 end},
            inventory={Has=function(_,name,n) return (held[name] or 0)>=n end}}}}
    local n,name=Climate.CampWood(h,near)
    assert(n==8 and name=="charcoal","a house short of logs packs the fuel it has most of")
    assert(h.campFuel.name=="charcoal" and h.campFuel.count==8,"and keeps it out of the chests")
    held.charcoal=8
    assert(not Climate.CampWood(h,near),"one load is enough")
    stock={twigs=35,cutgrass=263}
    n,name=Climate.CampWood(h,near)
    assert(name=="cutgrass" and h.campFuel.count==n)
    held.cutgrass=n
    assert(not Climate.CampWood(h,near),"keep the grass already packed")
    stock={twigs=263,cutgrass=35}
    n,name=Climate.CampWood(h,near)
    assert(name=="twigs","select the larger usable reserve")
    stock.log=40
    n,name=Climate.CampWood(h,near)
    assert(n==18 and name=="log" and not h.campFuel,"logs come first where there are any")
    stock={log=5}
    n,name=Climate.CampWood(h,near)
    assert(n==5 and name=="log","the last logs still count")
    -- A home warmed by a furnace alone has no pit to stock for.
    local logs=GetValidRecipe
    GetValidRecipe=function(id) return id=="campfire" and {ingredients={{type="cutgrass",amount=3},{type="log",amount=2}}} or logs and logs(id) end
    h.nightHearth,stock=nil,{log=137}
    h.actor.components.builder={ingredientmod=1}
    n,name=Climate.CampWood(h,near)
    assert(n==4 and name=="log","the campfire's logs go with its grass")
    held.log=4
    assert(not Climate.CampWood(h,near))
    GetValidRecipe=logs
    state.isday,state.iswinter=day,winter
end
do
    local Supplies=require("wicker_provisions")
    local api=setmetatable({NightFireReason=function() return "campfire fuel will run out" end,
        BaseReason=function() error("asked for errands before the fire") end},{__index=function() return function() end end})
    local Summer,climate=require("wicker_summer"),require("wicker_climate")
    local cool,pit=Summer.CoolingNow,climate.RememberSummerPit
    Summer.CoolingNow,climate.RememberSummerPit=function() end,function() end
    local why,urgent=Supplies.Reason(api,{},{})
    assert(why=="campfire fuel will run out" and urgent,"a dying night fire is not kept behind a lamp without fuel")
    Summer.CoolingNow,climate.RememberSummerPit=cool,pit
end
print("PASS pack other fuel when logs run short, and feed the night fire before any errand")

pos=Vector3(40,0,0);sources={};t.current=0;t.rate=-.5
TheWorld.state.isday=true;TheWorld.state.isnight=false
campRecipe={name="campfire"}
GetValidRecipe=function(name) return name=="campfire" and campRecipe end
local builder=a.components.builder
builder.KnowsRecipe=yes
builder.IsBuildBuffered=yes
local placed,building=nil,nil
ACTIONS.BUILD={id="BUILD"}
a.GetBufferedAction=function() return building end
builder.MakeRecipeAtPoint=function(_,recipe,point)
    assert(recipe==campRecipe)
    placed=point
    building={action=ACTIONS.BUILD}
end
TheWorld.Map.CanDeployRecipeAtPoint=function(_,point) return pos:DistSq(point)>=5^2 end
h.submit=function(action) assert(action==building) end
assert(Survival.FieldWarmth(h,home) and placed and pos:Dist(placed)>=5,
    "use a real buffered campfire on reachable open ground outside a crowded placement ring")
do
    local find,ground=TheSim.FindEntities,TheWorld.Map.CanDeployRecipeAtPoint
    local radius=PLAYER_CAMERA_SEE_DISTANCE
    PLAYER_CAMERA_SEE_DISTANCE=30
    local machine=entity("firesuppressor",pos.x)
    machine.components={fueled={IsEmpty=yes},machine={IsOn=no},firedetector={range=15}}
    local scans=0
    TheSim.FindEntities=function(self,x,y,z,r,tags,...)
        if tags and tags[1]=="hasemergencymode" then scans=scans+1; return {machine} end
        return find(self,x,y,z,r,tags,...)
    end
    building,placed=nil,nil
    assert(Survival.FieldWarmth(h,home) and pos:Dist(placed)>15 and scans==1,
        "leave an empty machine's circle before deploying a prepaid campfire")
    building,placed=nil,nil
    TheWorld.Map.CanDeployRecipeAtPoint=function(_,p) return pos:Dist(p)<=15 end
    assert(not Survival.StageFire(h,{choice="hold",center=home}) and not placed,"no tight search inside coverage")
    assert(not Survival.FightFire(h,entity("deerclops",pos.x+24)) and not placed,"no combat exception")
    local state,window,recipe=TheWorld.state,Survival.NightWindow,GetValidRecipe
    local worn=inv.equipslots
    inv.equipslots={}
    TheWorld.state={isdusk=true,issummer=true,season="summer"}
    Survival.NightWindow=function() return 5,120 end
    GetValidRecipe=function(name) return name=="coldfire" and {name=name} end
    assert(not Survival.GuardLight(h) and not placed,"no summer fallback inside coverage")
    TheWorld.state,Survival.NightWindow,GetValidRecipe=state,window,recipe
    inv.equipslots=worn
    TheSim.FindEntities,TheWorld.Map.CanDeployRecipeAtPoint=find,ground
    PLAYER_CAMERA_SEE_DISTANCE=radius
end
do
    local raid=require("wicker_raid")
    local radius=PLAYER_CAMERA_SEE_DISTANCE
    PLAYER_CAMERA_SEE_DISTANCE=30
    h.context={raid={center=Vector3(50,0,0)}}
    a.components.grue={level=1,nextHitTime=5}
    a.IsInLight=no
    placed,building=nil,nil
    assert(Survival.FieldWarmth(h,home) and placed and raid.AllowsApproach(h.context.raid,pos,placed),
        "ordinary emergency placement must respect the same raid area as the executor")
    local previous=assert(building.wickerLightKey)
    h.available=function(_,key) return key~=previous end
    assert(Survival.FieldWarmth(h,home) and building.wickerLightKey~=previous,
        "move to another safe site after a failed emergency build")
    TheWorld.Map.CanDeployRecipeAtPoint=yes
    assert(Survival.FieldWarmth(h,home) and pos:Dist(placed)<2,"prefer a fire within reach during an alert")
    TheWorld.Map.CanDeployRecipeAtPoint=function(_,point) return pos:DistSq(point)>=5^2 end
    h.available,h.context,a.components.grue,a.IsInLight=yes,nil,nil,yes
    PLAYER_CAMERA_SEE_DISTANCE=radius
end
TheWorld.state.iswinter=true
campRecipe.ingredients={{type="cutgrass",amount=3},{type="log",amount=2}}
assert(Survival.WinterCampGrass(a)==6,"carry grass for two extra field fires besides torch ingredients")
do
    local dark=require("wicker_dark")
    local before,refuge,forecast=bag,dark.RefugeAt,Survival.NightWindow
    Survival.NightWindow=function() return 120,60 end
    dark.RefugeAt=function(_,pt,seconds) return pt==home and seconds==180 end
    local hat=garment("minerhat","winter",0,60)
    local lamp=garment("lantern","winter",0,200)
    lamp.components.equippable.equipslot=EQUIPSLOTS.HANDS
    bag={lamp}
    assert(not Survival.WatchLit(a,pos),"hand lantern cannot keep a sword lit")
    do
        local leg,bright=dark.CoveredLeg,dark.BrightNightForecast
        local state=TheWorld.state
        local day,night=state.isday,state.isnight
        local known,mask=builder.KnowsRecipe,h.held
        local cost,floor,sanity=TUNING.SANITY_MEDLARGE,TUNING.SANITY_BECOME_SANE_THRESH,a.components.sanity
        local point,block,origin=h.point,TheWorld.Map.IsGroundTargetBlocked,pos
        local frames,get=FRAMES,V.Get
        FRAMES=1/30
        state.isday,state.isnight=false,true
        pos=Vector3(80,0,0)
        V.Get=function(p) return p.x,0,p.z end
        dark.BrightNightForecast=no
        local second,valid=false
        local savedOwner=TheWorld.components.wicker_survivor; TheWorld.components.wicker_survivor={actor=a}
        local worldPos=a.Transform.GetWorldPosition; a.Transform.GetWorldPosition=function() return pos:Get() end
        dark.CoveredLeg=function(_,from,to,seconds,slot)
            if slot==EQUIPSLOTS.HANDS then assert(seconds>=53*FRAMES);return second end
            return true
        end
        Survival.NightWindow=function()return 0,60 end
        builder.KnowsRecipe=no
        TUNING.SANITY_MEDLARGE,TUNING.SANITY_BECOME_SANE_THRESH=20,.2
        a.components.sanity={current=150,GetMaxWithPenalty=function() return 250 end}
        TheWorld.Map.IsGroundTargetBlocked=no
        local staff=entity("yellowstaff",80)
        staff.components.finiteuses={GetUses=function()return 2 end}
        h.held=function(_,name) if name=="yellowstaff" then return staff end end
        h.point=function(_,pt,item,wanted,check) assert(item==staff and check());valid=check;return true end
        local raid={kind="deerclops",choice="solo",home=home}
        assert(Survival.PostAccess(a,pos))
        assert(not Survival.StageFire(h,raid) and not valid,"do not drop the only light to cast")
        second=true
        assert(Survival.StageFire(h,raid) and valid())
        local radius,chosen=PLAYER_CAMERA_SEE_DISTANCE
        PLAYER_CAMERA_SEE_DISTANCE=40
        pos=Vector3(-41,0,0)
        raid.center=home
        h.point=function(_,pt,item,wanted,check) chosen=pt;valid=check;return true end
        assert(Survival.StageFire(h,raid) and chosen and valid())
        assert(require("wicker_raid").AllowsApproach(raid,pos,chosen),"skip the blocked side of the post before casting")
        raid.center=pos+(chosen-pos)*3
        assert(not valid(),"recheck the actual cast corridor")
        raid.center=home
        assert(valid())
        second=false
        assert(not valid(),"independent coverage lost while preparing to cast")
        PLAYER_CAMERA_SEE_DISTANCE=radius
        FRAMES,V.Get=frames,get
        TheWorld.components.wicker_survivor=savedOwner
        a.Transform.GetWorldPosition=worldPos
        h.point,TheWorld.Map.IsGroundTargetBlocked,pos=point,block,origin
        TUNING.SANITY_MEDLARGE,TUNING.SANITY_BECOME_SANE_THRESH,a.components.sanity=cost,floor,sanity
        builder.KnowsRecipe,h.held=known,mask
        state.isday,state.isnight=day,night
        dark.CoveredLeg,dark.BrightNightForecast=leg,bright
        Survival.NightWindow=function() return 120,60 end
    end
    assert(Survival.WatchLit(a,home) and not Survival.WatchLit(a),"a home fixture covers only its own site")
    bag={hat}
    assert(Survival.WatchLit(a),"leave the miner hat off until dark")
    hat.components.fueled.currentfuel=59
    assert(not Survival.WatchLit(a),"budget all the way to dawn")
    bag,dark.RefugeAt,Survival.NightWindow=before,refuge,forecast
end
do
    local before,counts,window=pos,h.counts,Survival.NightWindow
    pos=home
    -- A working home light and no torch recipe must not veto camp supplies.
    sources={entity("dragonflyfurnace",0)}
    assert(not Survival.TorchStock(h,home))
    local name,n=Survival.CampStock(h,home)
    assert(name=="cutgrass" and n==3,"leave two grass in shared reserves")
    h.counts=function() return {cutgrass=88} end
    name,n=Survival.CampStock(h,home)
    assert(name=="cutgrass" and n==6)
    local prep,proposal=require("robot/preparation"),require("robot/proposal")
    local selectRow,scene=prep.Select,proposal.Scene
    local rations=require("wicker_rations")
    local pack,wood,axe=rations.HomePack,Climate.CampWood,Climate.WinterAxe
    local api={DayTorch=nilfn,HomeLampDue=nilfn,DuskTorch=no,TorchStock=function() return "twigs",2 end,
        NeedsNightSupplies=no,FireKit=nilfn,CampStock=Survival.CampStock,PrepareOptions=nilfn}
    rations.HomePack,Climate.CampWood,Climate.WinterAxe=nilfn,function() return 18,"log" end,nilfn
    proposal.Scene=nilfn
    prep.Select=function(_,_,rows)
        local found
        for _,row in ipairs(rows) do
            assert(row.name~="twigs","only the emergency torch belongs in fallback")
            if row.name=="cutgrass" then found=row end
        end
        assert(found and found.amount==6)
        return found
    end
    assert(require("wicker_provisions").Work(api,h,home))
    assert(issued.name=="cutgrass" and issued.n==6 and issued.valid())
    do
        local before,prior=h.context,issued
        h.context={tripTorch=true,preparation="provision",explore={trip=true,material="rocks"}}
        prep.Select=function(_,_,rows)
            for _,r in ipairs(rows) do if r.kind=="stock" then return r end end
            error("torch supplies still in fallback at departure")
        end
        assert(require("wicker_provisions").Work(api,h,home))
        assert(issued.name=="twigs" and issued.n==2 and issued.valid())
        h.context=before
        api.NeedsNightSupplies=yes
        api.PrepareOptions=function(_,_,_,_,rows)
            rows[#rows+1]={kind="home",run=yes}
            return true
        end
        prep.Select=function(_,_,rows)
            local stock
            for _,r in ipairs(rows) do
                assert(r.kind~="home","ordinary return cannot undo the torch withdrawal")
                if r.kind=="stock" then stock=r end
            end
            return assert(stock)
        end
        assert(require("wicker_provisions").Work(api,h,home))
        api.Scorching=yes
        assert(require("wicker_provisions").Work(api,h,home),"the hot-furnace swap must still put stock ahead of a walk")
        api.NeedsNightSupplies,api.PrepareOptions,api.Scorching=no,nilfn,nil
        issued=prior
    end
    do
        local provision=require("wicker_provisions")
        local day=TheWorld.state.isday
        TheWorld.state.isday,api.Scorching=true,yes
        api.PrepareOptions=function(_,_,_,_,rows)
            rows[#rows+1]={kind="summer",run=yes}
        end
        prep.Select=function(_,_,rows)
            for _,r in ipairs(rows) do if r.kind=="summer" then return r end end
            error("a hot furnace in daylight must not prioritize spare torch supplies")
        end
        assert(provision.Work(api,h,home))
        TheWorld.state.isday,api.Scorching=day,nil
        local inPack,buffered,visits,drops=false,false,0,0
        api.FireKit=function() return not buffered and {kind=inPack and "craft" or "fetch"} end
        api.PackFireKit=function()
            if inPack then buffered=true;inPack=false
            else visits=visits+1;inPack=true end
            return true
        end
        api.PrepareOptions=function(_,_,_,_,rows)
            if inPack then rows[#rows+1]={kind="raid_gear",name="room",run=function()
                drops=drops+1;inPack=false;return true
            end} end
        end
        prep.Select=function(_,_,rows)
            local choice
            for _,row in ipairs(rows) do
                if row.kind=="raid_gear" then return row end
                if row.kind=="kit" then choice=row end
            end
            return choice
        end
        assert(provision.Work(api,h,home) and inPack)
        assert(provision.Work(api,h,home) and buffered and visits==1 and drops==0,
            "finish the ready field fire before making room for weapons")
        local attempted=false
        api.PrepareOptions=function(_,_,_,_,rows)
            for i=#rows,1,-1 do rows[i]=nil end
            rows[1]={kind="recipe",name="heatrock",run=function() attempted=true;return false end}
            rows[2]={kind="raid_gear",name="spear",run=function() drops=drops+1;return true end}
        end
        prep.Select=function(_,_,rows) return rows[1] end
        assert(not provision.Work(api,h,home) and attempted and drops==0,
            "a refused summer withdrawal cannot hand its materials to spare weapon preparation")
        local canTake,takes,builds=true,0,0
        api.PrepareOptions=function(_,_,_,_,rows)
            for i=#rows,1,-1 do rows[i]=nil end
            rows[1]={kind="recipe",name="umbrella",run=function() builds=builds+1;return true end}
            rows[2]={kind="summer",plan={kind="take"},run=function() takes=takes+1;return canTake end}
        end
        assert(provision.Work(api,h,home) and takes==1 and builds==0,
            "a cheap shade recipe cannot replace the trip to the fridge")
        canTake=false
        assert(provision.Work(api,h,home) and takes==2 and builds==1,
            "a blocked fridge still permits ordinary shade crafting")
    end
    h.counts=counts
    assert(not issued.valid(),"reassess shared reserves while walking to storage")
    h.counts=function() return {cutgrass=88} end
    prep.Select,proposal.Scene=selectRow,scene
    rations.HomePack,Climate.CampWood,Climate.WinterAxe=pack,wood,axe
    held.cutgrass=6
    assert(not Survival.CampStock(h,home))
    held.cutgrass=2
    Survival.NightWindow=function() return 10,120 end
    assert(not Survival.CampStock(h,home),"do not start a late chest trip")
    pos,h.counts,Survival.NightWindow=before,counts,window
    sources={}
    assert(not Survival.CampStock(h,home),"do not recall a fighter to storage")
end
do
    local state=TheWorld.state
    local day,dusk,ground=state.isday,state.isdusk,TheWorld.Map.CanDeployRecipeAtPoint
    state.isday,state.isdusk=false,true
    local worn=inv.equipslots
    inv.equipslots={}
    TheWorld.Map.CanDeployRecipeAtPoint=yes
    placed,building=nil,nil
    -- 60 seconds to nightfall. At this rate the post must be lit
    -- before the ordinary last-segment placement time.
    t.current,t.rate=4.2,-.2
    builder.IsBuildBuffered=no
    assert(not Survival.GuardLight(h) and not placed,"do not spend an unpaid kit ahead of time")
    builder.IsBuildBuffered=yes
    t.rate=0
    assert(not Survival.GuardLight(h) and not placed,"do not light a stable post early")
    local window,post,oldBag=Survival.NightWindow,Vector3(pos.x+25,0,pos.z),bag
    local light=require("wicker_dark")
    local refuge=light.RefugeAt
    bag={}
    do
        local spare={prefab="torch",components={equippable={IsEquipped=no},fueled={IsEmpty=no,currentfuel=75,rate=1}}}
        bag={spare}
        Survival.NightWindow=function() return 85,120 end
        builder.IsBuildBuffered=no
        assert(Survival.PostLight(h,post,false),"a spare stays packed until the last segment of dusk")
        spare.components.fueled.currentfuel=59
        assert(not Survival.PostLight(h,post,false),"cover both the last dusk segment and the start of night")
        builder.IsBuildBuffered=yes
        bag={}
    end
    Survival.NightWindow=function() return 5,120 end
    assert(not Survival.PostLight(h,post,false),"a paid kit cannot light the last part of a walk and its own deployment")
    Survival.NightWindow=function() return 9,120 end
    assert(Survival.PostLight(h,post,false) and not placed,"leave early with time to deploy, without spending on inspection")
    state.isnight,state.isdusk=true,false
    Survival.NightWindow=function() return 0,120 end
    light.RefugeAt=function(_,p) return p:Dist(post)<3 or p:Dist(pos)<3 end
    assert(not Survival.PostLight(h,post,false),"disconnected light pools do not make a corridor")
    light.RefugeAt=yes
    assert(Survival.PostLight(h,post,false),"overlapping fixed lights reach the post")
    state.isnight,state.isdusk=false,true
    local radius=PLAYER_CAMERA_SEE_DISTANCE
    PLAYER_CAMERA_SEE_DISTANCE=30
    local hold={center=Vector3(pos.x+30,0,pos.z)}
    TheWorld.Map.CanDeployRecipeAtPoint=function(_,point) return pos:DistSq(point)>=9^2 end
    light.RefugeAt=no
    Survival.NightWindow=function() return 9,120 end
    do
        local before=h.inventoryAction
        local lamp={prefab="torch",components={equippable={IsEquipped=no},fueled={IsEmpty=no,currentfuel=75,rate=1}}}
        bag={lamp}
        h.inventoryAction=function(_,item,action,needed,label)
            return item==lamp and action==ACTIONS.EQUIP and needed() and label=="EQUIP_NIGHT_LIGHT"
        end
        assert(Survival.GuardLight(h,false,false,{kind="hound",choice="solo"}) and not placed,
            "equip the carried torch on a blocked leg instead of leaving for a new fire")
        local summer,ground=state.issummer,TheWorld.Map.CanDeployRecipeAtPoint
        state.issummer,TheWorld.Map.CanDeployRecipeAtPoint=true,yes
        assert(Survival.GuardLight(h) and not placed,"use the ready summer torch even at an approved deployment site")
        state.issummer,TheWorld.Map.CanDeployRecipeAtPoint=summer,ground
        bag,h.inventoryAction={},before
        assert(not Survival.GuardLight(h,false,false,{hold=true}) and not placed,"a temporary pause has no fire site")
    end
    assert(Survival.GuardLight(h,false,false,hold) and placed and pos:Dist(placed)>=9
        and require("wicker_raid").AllowsApproach(hold,pos,placed),"start moving to open ground before dark")
    placed,building=nil,nil
    Survival.NightWindow=function() return 1,120 end
    assert(not Survival.GuardLight(h,false,false,hold) and not placed,"do not walk into darkness")
    PLAYER_CAMERA_SEE_DISTANCE=radius
    TheWorld.Map.CanDeployRecipeAtPoint=yes
    Survival.NightWindow,light.RefugeAt,bag=window,refuge,oldBag
    t.rate=-.2
    assert(Survival.GuardLight(h) and placed and pos:Dist(placed)<2,"light the paid post before freezing interrupts placement")
    inv.equipslots=worn
    state.isday,state.isdusk,TheWorld.Map.CanDeployRecipeAtPoint=day,dusk,ground
    t.current,t.rate=0,-.5
end
do
    local dark=require("wicker_dark")
    local oldBag,oldSources,oldSlots,oldWindow=bag,sources,inv.equipslots,Survival.NightWindow
    local state=TheWorld.state
    local day,night=state.isday,state.isnight
    state.isday,state.isnight=false,true
    local dawn=90
    Survival.NightWindow=function() return 0,dawn end
    local fire=entity("campfire",pos.x)
    local fx=entity("flame",pos.x)
    fx.IsAsleep=no
    fx.Light={IsEnabled=yes,GetCalculatedRadius=function() return 6 end}
    local burning=true
    fire.components.burnable={IsBurning=function() return burning end,fxchildren={fx}}
    FUELTYPE={BURNABLE="burnable"}
    local f={currentfuel=41,maxfuel=100,consuming=true,rate=3,rate_modifiers={Get=function() return 1 end},
        fueltype=FUELTYPE.BURNABLE,CanAcceptFuelItem=yes,IsEmpty=no}
    fire.components.fueled=f
    local log=entity("log",pos.x)
    log.components.inventoryitem={GetGrandOwner=function() return a end}
    log.components.fuel={fuelvalue=60}
    log.GetIsWet=no
    local actionsBefore=h.action
    local pending,confirmed
    function h:action(target,action,item,valid,settled)
        assert(target==fire and item==log and valid())
        pending,confirmed=valid,settled
        return true
    end
    sources,bag,inv.equipslots={fire},{log},{}
    assert(not dark.FixedLightAt(a,pos),"the dying fire cannot support a new watch")
    assert(Survival.GuardLight(h,true) and pending,"refuel at her feet even when no new post is viable")
    assert(not confirmed(),"unconfirmed placement cannot count as a refill")
    burning=false
    assert(not pending() and not Survival.GuardLight(h,true),"burnt out cannot be refueled or replaced during maintenance")
    burning=true
    f.currentfuel=90
    assert(confirmed() and not Survival.GuardLight(h,true),"a replenished fire needs no further action")
    f.currentfuel,dawn=41,5
    assert(Survival.GuardLight(h,true),"it draws in before it is out: a few seconds past dawn are not enough")
    local spare=Survival.DAWN_SPARE
    Survival.DAWN_SPARE=0
    assert(not Survival.GuardLight(h,true),"do not add a log when the fire covers dawn")
    -- A woodless camp still has rain-adjusted fuel. Fetch only the
    -- outstanding load and retain it until dawn, not the entire stack.
    -- Small fuel comes by the armful, as far as the reserve allows (E05).
    TUNING.SMALL_FUEL=15
    local fuel=require("wicker_fire_fuel")
    local recipe,each,stock,protect=GetValidRecipe,h.eachStock,h.counts,h.reserved
    local wet,free,needed=false,24,90
    local pile=entity("twigs",pos.x)
    pile.components.fuel={fuelvalue=15}
    pile.components.inventoryitem={owner=box}
    pile.components.stackable={StackSize=function() return 24 end}
    pile.GetIsWet=function() return wet end
    GetValidRecipe=function(name) if name=="torch" then return torchRecipe end end
    local has=builder.HasIngredients
    dawn=90
    log.prefab="twigs"
    builder.HasIngredients=yes
    assert(not Survival.GuardLight(h,true),"reserve a complete emergency recipe")
    builder.HasIngredients=no
    assert(Survival.GuardLight(h,true),"a twig cannot light a torch alone, tend the dying fire")
    builder.HasIngredients,log.prefab,dawn=has,"log",5
    h.eachStock=function(_,visit) visit(pile,false) end
    h.counts=function() return {twigs=24} end
    h.reserved=function() return 24-free end
    TUNING.WET_FUEL_PENALTY=.75
    local function budget() return needed end
    assert(not fuel.CarriesNight(h,fire,90),"stores cannot sustain a wayside pit")
    h.eachStock=function(_,visit) visit(pile,true) end
    assert(fuel.CarriesNight(h,fire,90) and not fuel.CarriesNight(h,fire,480))
    h.eachStock=function(_,visit) visit(pile,false) end
    assert(fuel.PackNight(h,fire,budget,90) and issued.name=="twigs" and issued.n==24,
        "an armful of dry twigs, no more than there are")
    do
        local fetch,counts=h.fetch,h.counts
        local spare=4
        h.counts=function() return {twigs=24,cutgrass=spare} end
        h.fetch=function(_,name,qty,valid,eligible,also,allowed)
            assert(name=="twigs" and qty==24 and valid() and eligible(pile))
            assert(also and also[1].prefab=="cutgrass" and also[1].total==2,"complete the torch from the same chest")
            assert(allowed("cutgrass",2))
            spare=1
            assert(not allowed("cutgrass",2),"respect changed reserves at the chest")
            return true
        end
        assert(fuel.PackNight(h,fire,budget,90))
        h.fetch,h.counts=fetch,counts
    end
    fuel.ARMFUL=0
    assert(fuel.PackNight(h,fire,budget,90) and issued.n==8,"six dry twigs plus the emergency reserve")
    assert(issued.valid() and issued.eligible(pile))
    free=3
    assert(not issued.valid(),"withdrawal cannot consume a new reserve")
    free,wet=24,true
    assert(fuel.PackNight(h,fire,budget,90) and issued.n==10,"wet fuel loses a quarter")
    local keep
    fuel.KeepNight(h,function(k,n) if k=="twigs" then keep=n end end)
    assert(keep==10,"storage must not undo provisioning")
    needed=nil
    assert(not issued.valid() and not fuel.PackNight(h,fire,budget,90),"a teammate already supplied the fire")
    keep=nil
    fuel.KeepNight(h,function() keep=true end)
    assert(not keep)
    do -- Spring D258: a wet load failed while crafting supplies remained.
        local each,counts,reserved=h.eachStock,h.counts,h.reserved
        local wool=entity("beefalowool",pos.x)
        wool.components={inventoryitem={owner=box},fuel={fuelvalue=45},stackable={StackSize=function()return 45 end}}
        wool.GetIsWet=no
        local stock={beefalowool=45,twigs=24}
        local floor=0
        h.counts=function()return stock end
        h.reserved=function(_,k)return k=="beefalowool" and floor or 0 end
        h.eachStock=function(_,visit) visit(wool,false);visit(pile,false) end
        needed,wet=90,false
        assert(fuel.PackNight(h,fire,budget,90) and issued.name=="twigs","ordinary kindling before wool")
        h.eachStock=function(_,visit)visit(wool,false)end
        assert(not fuel.CarriesNight(h,fire,90),"emergency stocks do not inflate travel estimates")
        assert(fuel.PackNight(h,fire,budget,90) and issued.name=="beefalowool" and issued.n==2)
        assert(issued.valid() and issued.eligible(wool))
        floor=36
        assert(not issued.valid(),"a new order invalidates the planned quantity")
        assert(fuel.PackNight(h,fire,budget,90) and issued.n==1,"save eight wool plus the order")
        floor=37
        assert(not fuel.PackNight(h,fire,budget,90))
        wool.prefab,wool.components.fuel.fuelvalue,stock.cutreeds="cutreeds",15,5
        assert(fuel.PackNight(h,fire,budget,90) and issued.name=="cutreeds" and issued.n==1)
        stock.cutreeds=4
        assert(not issued.valid() and not fuel.PackNight(h,fire,budget,90))
        h.eachStock,h.counts,h.reserved=each,counts,reserved
        needed,wet=nil,true
    end
    do
        local paid=builder.IsBuildBuffered
        local r={name="campfire",ingredients={{type="log",amount=2},{type="cutgrass",amount=3}}}
        TUNING.CAMPFIRE_RAIN_RATE=2.5
        TUNING.CAMPFIRE_FUEL_START=135
        TUNING.CAMPFIRE_FUEL_MAX=270
        local raining,intensity=state.israining,state.precipitationrate
        state.israining,state.precipitationrate=true,.4
        local count,allowed=3,true
        local function wood(n)
            local v=entity("log",pos.x)
            v.components.fuel={fueltype=FUELTYPE.BURNABLE,fuelvalue=45}
            v.components.inventoryitem={}
            v.components.stackable={StackSize=n}
            v.GetIsWet=function() return wet end
            return v
        end
        local held,stored=wood(function() return count end),wood(function() return 8 end)
        h.eachStock=function(_,visit) visit(held,true);visit(stored,false) end
        h.counts=function() return {log=count+8} end
        builder.IsBuildBuffered=no
        wet=false
        local function permitted() return allowed end
        local function request()
            return fuel.FieldLoad(h,r,120,permitted)
        end
        local ready,acted=request()
        assert(not ready and acted and issued.name=="log" and issued.n==6,
            "rain needs four extra logs after reserving two for the unpaid recipe")
        assert(issued.valid() and issued.eligible(stored))
        allowed=false
        assert(not issued.valid(),"an interrupted trip cannot take the extra fuel")
        allowed=true
        builder.IsBuildBuffered=yes
        assert(not request() and issued.n==4,"prepayment must not charge logs twice")
        count=4
        assert(request(),"carried logs are usable at the post")
        wet=true
        assert(not request() and issued.n==5,"wet stacks last less time")
        allowed=false
        assert(not request(),"the chest is not a portable reserve")
        state.israining=false
        assert(request(),"dry weather needs less fuel")
        local dusk,summer=state.isdusk,state.issummer
        local oldRecipe=GetValidRecipe
        GetValidRecipe=function(name) if name=="campfire" then return r end return oldRecipe(name) end
        state.isdusk,state.isnight,state.issummer,state.israining=true,false,false,true
        wet,count,allowed=false,3,true
        sources,bag={},{}
        Survival.NightWindow=function() return 9,111 end
        local post=Vector3(pos.x+25,0,pos.z)
        local function leave()
            return Survival.PostLight(h,post,true,permitted,pos)
        end
        issued=nil
        ready,acted=leave()
        assert(not ready and acted and issued.n==4,"fetch the missing fuel before leaving camp")
        allowed=false
        assert(not leave(),"inaccessible fuel cannot justify a voluntary departure")
        assert(Survival.PostLight(h,pos,true,permitted,pos),"deploy what is available if already at the post")
        count=4
        assert(leave(),"sufficient carried fuel releases the trip")
        state.isdusk,state.isnight,state.issummer=dusk,true,summer
        GetValidRecipe=oldRecipe
        state.israining,state.precipitationrate=raining,intensity
        builder.IsBuildBuffered=paid
    end
    GetValidRecipe,h.eachStock,h.counts,h.reserved=recipe,each,stock,protect
    h.action=actionsBefore
    state.isday,state.isnight=day,night
    bag,sources,inv.equipslots,Survival.NightWindow=oldBag,oldSources,oldSlots,oldWindow
end
local field=entity("campfire",60)
field.components.burnable={IsBurning=yes}
field.components.fueled={currentfuel=185,maxfuel=200}
function a:IsNear(v,r) return self:GetDistanceSqToInst(v)<=r*r end
local forage=package.loaded.wicker_field_safety
forage.SafeLeg=yes
forage.FieldRoute=function() error("a clear field-fire approach needs no detour") end
-- Seen only from the camp: she stood out a winter night with her own pit burning 69 away (E05).
do
    local find,was=TheSim.FindEntities,pos
    local pit=entity("firepit",2)
    pit.components.burnable,pit.components.fueled=field.components.burnable,field.components.fueled
    TheSim.FindEntities=function(_,x,_,z) return x==home.x and z==home.z and {pit} or {} end
    pos=Vector3(69,0,0)
    issued=nil
    assert(Survival.FieldWarmth(h,home) and issued.source==pit and issued.valid(),"freezing afield, she goes back to her own fire")
    TheSim.FindEntities,pos=find,was
end
sources={field}
assert(Survival.FieldWarmth(h,home) and issued.source==field and issued.valid(),
    "return to the still-burning field campfire on a clear direct leg")
assert(issued.label=="SEEK_FIELD_HEAT")
do
    local saved={t.current,t.rate,pos}
    t.current,t.rate,pos=11,.1,field:GetPosition()+Vector3(5,0,0)
    local allowed=true
    local function post() return allowed end
    assert(Survival.FieldWarmth(h,home,nil,post) and issued.source==field and issued.valid())
    allowed=false
    assert(not issued.valid() and not Survival.FieldWarmth(h,home,nil,post),"a closed corridor ends the approach")
    pos=field:GetPosition()+Vector3(1,0,0)
    assert(Survival.FieldWarmth(h,home,nil,yes)=="continue")
    t.rate=0
    assert(not Survival.FieldWarmth(h,home,nil,yes),"a dying fire must not hold the watch")
    sources={}
    assert(not Survival.FieldWarmth(h,home,nil,yes),"no new field fire or home trip for a warning")
    t.current,t.rate,pos=unpack(saved)
end
sources={}

-- A Deerclops warning is the time to warm up beside the burning pit.
do
    local saved={t.current,t.rate,pos,TheWorld.components.wicker_survivor,field.components.fueled.currentfuel,TheWorld.state.season}
    local q={}
    TheWorld.components.wicker_survivor={_raidQuestions={deerclops=q}}
    TheWorld.state.season="winter"
    local raid={kind="deerclops",choice="solo",warning=true,center=Vector3(500,0,0)}
    pos=field:GetPosition()+Vector3(1,0,0)
    sources={field}
    local state=TheWorld.state
    local cycles,time,length=state.cycles,state.time,TUNING.TOTAL_DAY_TIME
    state.cycles,state.time,TUNING.TOTAL_DAY_TIME=1,0,480
    t.current,t.rate,raid.leaveBy=39,1,481
    assert(Survival.FieldWarmth(h,pos,raid)=="continue" and q.warming)
    state.time=1/480
    assert(not Survival.FieldWarmth(h,pos,raid) and not q.warming,
        "the last departure ends optional warming at home")
    do
        local storage,budget=require("wicker_storage"),require("wicker_light_budget")
        local prior={bag,storage.ShedGear,budget.NightWindow,builder.IsBuildBuffered,state.isnight}
        local fuel={rate=1,currentfuel=75,IsEmpty=no}
        bag={{prefab="torch",components={fueled=fuel}}}
        state.isnight,builder.IsBuildBuffered=true,yes
        budget.NightWindow=function() return 0,60 end
        storage.ShedGear=function(_,short) return short() end
        local bear={kind="bearger",choice="solo",warning=true,leaveBy=481}
        budget.NightWindow=function() return 180,60 end
        assert(not Survival.PackRaidTorch(h,bear),"do not miss departure shopping for a second daytime torch")
        budget.NightWindow=function() return 0,120 end
        storage.ShedGear=function(_,short,_,_,arming)
            assert(arming and arming.cutgrass and arming.twigs)
            return short()
        end
        assert(Survival.PackRaidTorch(h,bear),"in the dark keep weapons and ingredients while making room")
        storage.ShedGear=function(_,short) return short() end
        budget.NightWindow=function() return 0,60 end
        assert(not Survival.PackRaidTorch(h,raid),"enough light through dawn and a paid post fire")
        fuel.currentfuel=74
        assert(Survival.PackRaidTorch(h,raid),"the night reserve still matters")
        fuel.currentfuel=75
        builder.IsBuildBuffered=no
        assert(Survival.PackRaidTorch(h,raid),"no paid fire, keep the longer reserve")
        local dark,knowledge,shade=require("wicker_dark"),require("wicker_knowledge"),require("wicker_brightshade")
        local reach,craft,near=dark.CanReachWithLight,knowledge.Craft,shade.Near
        local find,pick,base=TheSim.FindEntities,h.pickup,h.materialHome
        local point=Vector3(14,0,0)
        local torch={prefab="torch",components={inventoryitem={canbepickedup=true},fueled=fuel},
            GetPosition=function() return point end,IsValid=yes}
        TheSim.FindEntities=function()return {torch} end
        h.materialHome,storage.ShedGear,shade.Near=home,no,no
        local safe,made,taken=false,0,0
        dark.CanReachWithLight=function(actor,goal) assert(actor==a and goal==point) return safe end
        knowledge.Craft=function(_,name,_,needed)
            assert(name=="torch" and needed())
            made=made+1
            return true
        end
        h.pickup=function(_,item,needed)
            assert(item==torch and needed())
            taken=taken+1
            safe=false
            assert(not needed(),"the route darkened during pickup")
            return true
        end
        assert(Survival.PackRaidTorch(h,raid) and taken==0 and made==1,"craft instead of chasing an unreachable spare")
        safe=true
        assert(Survival.PackRaidTorch(h,raid) and taken==1 and made==1,"same spare on a lit route")
        local before,priorDusk=pos,state.isdusk
        pos,state.isdusk,safe=home,false,false
        local incoming={boss=entity("deerclops",63),home=home}
        assert(not Survival.PackRaidTorch(h,incoming),"one fighting torch is enough after the warning")
        bag={}
        assert(Survival.PackRaidTorch(h,incoming) and made==2,"an unannounced night raid still needs portable light")
        incoming.boss=entity("deerclops",20)
        assert(not Survival.PackRaidTorch(h,incoming),"no packing trip at contact")
        local group=require("wicker_combat_group")
        local can,has,recipe,frames=group.CanPause,builder.HasIngredients,GetValidRecipe,FRAMES
        state.isnight,state.isdusk,pos=false,true,Vector3(70,0,0)
        FRAMES=1/30
        local moving={boss=entity("spiderqueen",48),home=home}
        GetValidRecipe=function(name) if name=="torch" then return torchRecipe end end
        builder.HasIngredients=function(_,r) return r==torchRecipe end
        do
            local oldWave,oldCraft=TheWorld.components.hounded,knowledge.Craft
            local dog={kind="hound",warning=true,home=home}
            local left=45
            TheWorld.components.hounded={GetTimeToAttack=function() return left end,GetWarning=yes,GetAttacking=no}
            local permission
            knowledge.Craft=function(_,name,localOnly,valid)
                assert(name=="torch" and localOnly and valid())
                permission=valid
                return true
            end
            local giant={kind="deerclops",choice="solo",warning=true,home=home}
            local post=pos
            pos=home+Vector3(28.4,0,0)
            builder.HasIngredients=no
            assert(not Survival.PackRaidTorch(h,giant) and taken==1,"no return trip across the raid perimeter")
            builder.HasIngredients=function(_,r) return r==torchRecipe end
            assert(Survival.PackRaidTorch(h,giant) and permission,"make a torch locally beyond the yard")
            pos=home
            local shed=storage.ShedGear
            storage.ShedGear=function(_,short) permission=short;return short() end
            assert(Survival.PackRaidTorch(h,giant),"can still prepare at home")
            pos=post
            assert(not permission(),"leaving the yard invalidates the shopping trip")
            storage.ShedGear=shed
            permission=nil
            assert(Survival.PackRaidTorch(h,dog) and permission,"use carried ingredients at the post")
            TheWorld.components.hounded.GetAttacking=yes
            assert(not permission(),"the incoming pack cancels pending craft")
            TheWorld.components.hounded.GetAttacking=no
            builder.HasIngredients=no
            assert(not Survival.PackRaidTorch(h,dog) and taken==1,"never recall the guard for a spare or ingredients")
            builder.HasIngredients=function(_,r) return r==torchRecipe end
            TheWorld.components.hounded,knowledge.Craft=oldWave,oldCraft
        end
        group.CanPause=no
        assert(not Survival.PackRaidTorch(h,moving))
        group.CanPause=yes
        assert(Survival.PackRaidTorch(h,moving) and made==3 and taken==1,"craft on the retreat, never go shopping")
        bag={{prefab="torch",components={fueled=fuel}}}
        assert(not Survival.PackRaidTorch(h,moving),"enough mobile light")
        group.CanPause,builder.HasIngredients,GetValidRecipe,FRAMES=can,has,recipe,frames
        pos,state.isdusk=before,priorDusk
        TheSim.FindEntities,h.pickup,h.materialHome=find,pick,base
        dark.CanReachWithLight,knowledge.Craft,shade.Near=reach,craft,near
        bag,storage.ShedGear,budget.NightWindow,builder.IsBuildBuffered,state.isnight=unpack(prior,1,5)
    end
    state.cycles,state.time,TUNING.TOTAL_DAY_TIME,raid.leaveBy=cycles,time,length,nil
    t.current,t.rate=25,1
    assert(Survival.FieldWarmth(h,home,raid)=="continue","stay at the fire while it warms her")
    t.current=45
    assert(Survival.FieldWarmth(h,home,raid)=="continue","up to the full mark, not just past the start")
    t.current=50
    assert(not Survival.FieldWarmth(h,home,raid),"warm enough to leave")
    t.current=38
    assert(not Survival.FieldWarmth(h,home,raid),"a small loss does not call her back")
    q.warmed=nil;t.current,t.rate=32,0
    assert(not Survival.FieldWarmth(h,home,raid) and q.warmed==32,"a fire that no longer warms does not hold her")
    q.warmed=nil;t.current,t.rate=32,1
    raid.boss=field
    assert(not Survival.FieldWarmth(h,home,raid),"never with the giant at hand")
    t.current,t.rate,pos,TheWorld.components.wicker_survivor,field.components.fueled.currentfuel,TheWorld.state.season=unpack(saved,1,6)
    sources={}
end

-- Warm up to a high temperature before returning to work, and treat the
-- furnace's own heat as the goal rather than a heat exposure in winter.
do
    local saved={TheWorld.state.temperature,t.current,t.rate,t.delta,pos}
    TheWorld.state.temperature,TheWorld.state.issummer=-10,false
    pos=Vector3(0,0,0)
    t.current,t.rate,t.delta=20,1,40
    h.winterCharge={spot=Vector3(0,0,0),start=0,expires=100}
    local risk=Climate.Local(h)
    assert(risk and risk.direction=="cold","keeps warming below the target")
    t.current=Climate.WarmTarget(t)
    risk=Climate.Local(h)
    assert(h.winterCharge==nil,"the charge ends at the target")
    assert(not risk or risk.direction~="hot","furnace heat in winter is not a heat exposure")
    t.current=64
    risk=Climate.Local(h)
    assert(risk and risk.direction=="hot","close to overheating she still steps away")
    h.winterCharge={spot=Vector3(0,0,0),start=0,expires=100}
    t.current=20;pos=Vector3(20,0,0)
    Climate.Local(h)
    assert(h.winterCharge==nil,"walking away from the fire drops the charge")
    h.winterCharge={spot=Vector3(0,0,0),start=-30,expires=100}
    pos=Vector3(0,0,0);t.rate=0
    Climate.Local(h)
    assert(h.winterCharge==nil,"a fire that has stopped warming her ends the charge")
    do
        local w,mh,find,stationary,avail=TheWorld.state.iswinter,h.materialHome,TheSim.FindEntities,Climate.StationaryHeater,h.available
        local fires={{IsValid=yes}}
        TheSim.FindEntities=function() return fires end
        Climate.StationaryHeater=function() return {IsExothermic=yes,GetHeat=function() return 70 end} end
        h.available=yes
        TheWorld.state.temperature,TheWorld.state.iswinter,TheWorld.state.isday=20,true,nil
        h.materialHome,h.chargeStalled,h.winterCharge=Vector3(0,0,0),nil,nil
        t.current,t.rate,t.delta=25,-.2,-10
        risk=Climate.Local(h)
        assert(risk and risk.direction=="cold","on a winter night she goes back to the burning pit")
        TheWorld.state.isday=true
        assert(not Climate.Local(h),"by day 25 degrees is enough to work on")
        t.current=15
        assert(Climate.Local(h),"and 15 is not")
        fires={}
        assert(not Climate.Local(h),"no fire burning, no waiting for one")
        local nb,sf=h.nearby,h.strategyFuel
        h.nearby={{prefab="firepit",IsValid=yes,components={fueled={}},GetPosition=function() return Vector3(3,0,0) end}}
        assert(not Climate.Local(h),"little fuel stays for the nights")
        h.strategyFuel=Climate.RESERVE_FUEL
        assert(Climate.Local(h),"with plenty laid by she lights the pit")
        h.nearby,h.strategyFuel=nb,sf
        TheSim.FindEntities,Climate.StationaryHeater,h.available=find,stationary,avail
        TheWorld.state.iswinter,TheWorld.state.isday,h.materialHome=w,nil,mh
    end
    TheWorld.state.temperature,t.current,t.rate,t.delta,pos=saved[1],saved[2],saved[3],saved[4],saved[5]
end
do -- SV1 spring day 234: three logs for a five-minute fight in the cold.
    local world,real,range=TheWorld,GetTime,package.loaded.wicker_home_range
    -- World time 480100, server clock 100: the deadline is on the former.
    local day=TUNING.TOTAL_DAY_TIME
    TUNING.TOTAL_DAY_TIME=480
    TheWorld={state={iswinter=true,cycles=1000,time=100/480}}
    GetTime=function() return 100 end
    package.loaded.wicker_home_range={StorageRadius=28}
    local held,stock={log=1,cutgrass=2},{log=1,twigs=60,cutgrass=2}
    local asked,want
    local post=Vector3(3,0,0)
    local h={actor={GetPosition=function() return post end,components={inventory={Has=function(_,n,k) return (held[n] or 0)>=k,held[n] or 0 end}}},
        counts=function() return stock end,reserved=function() return 5 end,canReceive=function() return true end,
        fetch=function(_,n,k) asked,want=n,k;return true end}
    local plan={warning=true,kind="deerclops",home=Vector3(0,0,0),deadline=480190}
    assert(Survival.RaidFuel(h,plan) and asked=="twigs" and want==15)
    plan.leaveBy=480100
    assert(not Survival.RaidFuel(h,plan),"no spare fuel on the departure tick")
    plan.leaveBy=nil
    held.twigs,asked=15,nil
    assert(not Survival.RaidFuel(h,plan) and not asked,"enough is enough")
    held.twigs,plan.deadline=nil,480130
    assert(not Survival.RaidFuel(h,plan),"no time left for it")
    plan.deadline,post=480190,Vector3(60,0,0)
    assert(not Survival.RaidFuel(h,plan),"nor once she is out")
    post,stock.twigs=Vector3(3,0,0),20
    assert(not Survival.RaidFuel(h,plan),"the house keeps its own")
    TheWorld,GetTime,package.loaded.wicker_home_range=world,real,range
    TUNING.TOTAL_DAY_TIME=day
end
do
    local rank=require("wicker_decision").Rank
    local risk={direction="hot",reason="cool before departure"}
    for _,job in ipairs({"forage","resources"}) do
        local t={distance=36,woodShort=job=="resources",item="log",urgency=62}
        local s={home={},homeDistance=0,speed=6,foodSeconds=650,[job]=t,
            tripClimate=function(seconds,target) assert(seconds>=20 and target==t);return risk end}
        local list=rank(s)
        assert(#list==1 and list[1].id=="prepare_survival" and s.requiredClimate==risk,
            "priority supply trips still have to get back from the heat")
        t.distance=5
        assert(rank(s)[1].target==t and not s.requiredClimate,"nearby supplies remain available")
        t.distance,t.stage=36,"return"
        assert(rank(s)[1].target==t,"returning is not a new departure")
        if job=="forage" then
            t.stage=nil;s.foodUrgent=true
            assert(rank(s)[1].target==t and not s.requiredClimate,"immediate hunger cannot wait for gear")
        end
    end
end
print("climate trip ok")
