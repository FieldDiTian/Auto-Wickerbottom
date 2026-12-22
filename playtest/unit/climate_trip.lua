-- Native temperature, inventory and action interfaces with no game process.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local function zero() return 0 end
local function nilfn() end
local V={};V.__index=V
function Vector3(x,y,z)return setmetatable({x=x,y=y,z=z},V)end
function V:Get()return self.x,self.y,self.z end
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
function h:walkOut(v,p,valid)issued={source=v,p=p,valid=valid};return true end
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
local kitPlan={kind="fetch",prefab="log",total=2}
package.loaded.wicker_knowledge.PlanPlacement=function(_,recipe) assert(recipe==campRecipe);return kitPlan end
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
local material,amount=Survival.TorchStock(h,home)
assert(material=="cutgrass" and amount==3)
held.cutgrass=3
material,amount=Survival.TorchStock(h,home)
assert(material=="twigs" and amount==4)
held.twigs=4
assert(not Survival.TorchStock(h,home))
held.twigs=nil;TheWorld.state.isnight=true
assert(not Survival.TorchStock(h,home),"at night the distant chest is no longer a safe place to get twigs")
print("PASS carry ingredients for two emergency torches, preserve shared reserves, stop fetching at night")
TheWorld.state.iswinter=true
TUNING.MED_FUEL=60
assert(Climate.WoodGoal()==18)
TheWorld.state.iswinter=false
assert(Climate.WoodGoal()==5)
print("PASS budget two winter days of fuel using the native log fuel value")

pos=Vector3(40,0,0);sources={};t.current=0;t.rate=-.5
TheWorld.state.isday=true;TheWorld.state.isnight=false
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
TheWorld.state.iswinter=true
campRecipe.ingredients={{type="cutgrass",amount=3},{type="log",amount=2}}
assert(Survival.WinterCampGrass(a)==6,"carry grass for two extra field fires besides torch ingredients")
local field=entity("campfire",60)
field.components.burnable={IsBurning=yes}
field.components.fueled={currentfuel=185,maxfuel=200}
h.fieldFire=field
sources={}
function a:IsNear(v,r) return self:GetDistanceSqToInst(v)<=r*r end
local forage=package.loaded.wicker_field_safety
forage.SafeLeg=yes
forage.FieldRoute=function() error("a clear field-fire approach needs no detour") end
assert(Survival.FieldWarmth(h,home) and issued.source==field and issued.valid(),
    "return to the still-burning field campfire on a clear direct leg")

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
    TheWorld.state.temperature,t.current,t.rate,t.delta,pos=saved[1],saved[2],saved[3],saved[4],saved[5]
end
print("climate trip ok")
