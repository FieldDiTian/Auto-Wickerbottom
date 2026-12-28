-- lua playtest/unit/rain_cool.lua from project root. No game process.
-- Without nitre or ice she calls the rain at 66 degrees and lets it soak
-- her (E05).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local V={};V.__index=V
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function V:DistSq(b) return (self.x-b.x)^2+(self.z-b.z)^2 end
function V:Dist(b) return math.sqrt(self:DistSq(b)) end
local clock=100
function GetTime() return clock end
EQUIPSLOTS={HEAD="head",HANDS="hand",BODY="body"}
SEASONS={SUMMER="summer",WINTER="winter"}
ACTIONS={READ={id="READ"},UNEQUIP={id="UNEQUIP"},EQUIP={id="EQUIP"}}
TUNING=setmetatable({},{__index=function() return 1 end})
TheWorld={components={},state={israining=false,precipitation="none",isday=true,issummer=true}}
TheSim={GetLightAtPoint=function() return 1 end,FindEntities=function() return {} end}
local S=require("wicker_survival")
local Dark=require("wicker_dark")
Dark.Unsafe=no;Dark.NeedsEquippedLight=no
local temp,wet,mind=71,0,190
local worn={}
local a={components={temperature={GetCurrent=function() return temp end},moisture={GetMoisturePercent=function() return wet end},
    sanity={current=mind},inventory={GetEquippedItem=function(_,s) return worn[s] end}},GetPosition=function() return Vector3(0,0,0) end}
local uses=3
local book={prefab="book_rain",components={finiteuses={GetUses=function() return uses end}}}
local held,stock,did=true,1,nil
local h={actor=a}
function h:held(n) return held and n=="book_rain" and book or nil end
function h:counts() return {book_rain=stock} end
function h:fetch(n) did="fetch "..n;return true end
function h:inventoryAction(v,act,valid,label) assert(valid());did=label.." "..v.prefab;return true end
local function step() did=nil;return S.Soak(h) end

temp=60;assert(step()==nil and not did,"cool enough")
temp=71;assert(step()==true and did=="CALL_COOLING_RAIN book_rain")
local r,why=step();assert(r==false and why and not did,"one reading brings the rain; never a second that stops it")
clock=clock+30
TheWorld.state.precipitation="rain";assert(step()==nil and not did,"a reading now would stop the weather")
TheWorld.state.precipitation="none"
a.components.sanity.current=60;assert(step()==nil and not did,"the mind is worth more");a.components.sanity.current=190
uses=0;assert(step()==nil);uses=3
held=false;assert(step()==true and did=="fetch book_rain");stock=0;assert(step()==nil and not did);held,stock=true,1

-- In the rain the umbrella and hat come off, the armour stays.
TheWorld.state.israining,TheWorld.state.precipitation=true,"rain"
local function gear(name,proof) return {prefab=name,IsValid=yes,components={equippable={IsEquipped=yes},
    waterproofer=proof and {GetEffectiveness=function() return proof end}}} end
worn.hand,worn.body=gear("umbrella",.9),gear("armorwood")
assert(step()==true and did=="TAKE_OFF_RAIN_COVER umbrella");worn.hand=nil
assert(step()==false and not did and a._wickerSoak>clock,"she waits in the rain")
wet=1;assert(step()==nil,"soaked through: other cooling is next")

-- The middle of home is in a Brightshade's reach: a side of it will do, and
-- a side that could not be reached is not tried again at once.
local H,R,Fd=require("wicker_route_hazards"),require("wicker_long_route"),require("wicker_field_safety")
local home=Vector3(20,0,0)
H.At=function(x,z) return home:DistSq(Vector3(x,0,z))<4 end
R.Walkable=yes;Fd.SafePoint=yes
local q=S.HomeSide(h,home)
assert(q and home:Dist(q)>2 and home:Dist(q)<=9.01,"a reachable side of home")
h.thermalMiss={[math.floor(q.x)..","..math.floor(q.z)]=clock}
local other=S.HomeSide(h,home)
assert(other and other:DistSq(q)>1,"not the way that just failed")
local sent,oldSubmit
oldSubmit,h.submit=h.submit,function(x) sent=x end
local BA,AP=BufferedAction,nil
BufferedAction=function(_,_,_,_,pt) return {GetActionPoint=function() return pt end,AddFailAction=function() end} end
assert(S.ThermalReturn(h,Vector3(140,0,0),yes,24,240) and sent.wickerStep=="THERMAL_RETURN","burning far out she walks home")
assert(not S.ThermalReturn(h,Vector3(300,0,0),yes,24,240),"too far to make it")
-- SV1 day257 day 273: 90 degrees in the rain, 66 from home and its nitre.
do
    local body,hot=a.components.temperature,true
    body.IsOverheating=function() return hot end
    body.rate,sent=1,nil
    assert(S.BurningHome(h,Vector3(66,0,0),yes) and sent.wickerStep=="THERMAL_RETURN","rain or not, she walks home")
    sent,body.rate=nil,-.5;assert(not S.BurningHome(h,Vector3(66,0,0),yes) and not sent,"the rain is cooling her")
    hot,body.rate=false,1;assert(not S.BurningHome(h,Vector3(66,0,0),yes),"not burning yet")
end
BufferedAction,h.submit=BA,oldSubmit
R.Walkable=no;assert(not S.HomeSide(h,home))
print("rain cool ok")
-- Freezing in a fight far from any furnace, she lights her own fire (E05).
do
    local made,inlist,built=nil,{},true
    V.__sub=function(p,q) return Vector3(p.x-q.x,0,p.z-q.z) end
    V.__mul=function(p,n) return Vector3(p.x*n,0,p.z*n) end
    GetValidRecipe=function(n) return {name=n,ingredients={}} end
    ACTIONS.BUILD={id="BUILD"}
    require("wicker_land_navigation").NearHole=no
    TheWorld.Map={CanDeployRecipeAtPoint=yes}
    TheSim.FindEntities=function() return inlist end
    package.loaded.wicker_craft_permission={Buffer=yes}
    a.GetPosition=function() return Vector3(0,0,0) end
    a.components.locomotor={GetRunSpeed=function() return 6 end}
    a.components.builder={KnowsRecipe=yes,IsBuildBuffered=no,HasIngredients=function() return built end,
        MakeRecipeAtPoint=function(_,_,p) made=p end}
    a.GetBufferedAction=function() return {action=ACTIONS.BUILD} end
    h.submit=function() end
    local far=12
    local deer={GetPosition=function() return Vector3(far,0,0) end}
    assert(not S.FightFire(h,deer) and not made,"not with the giant a stride away")
    far=16
    assert(S.FightFire(h,deer) and made and made.x<0,"behind her, away from it")
    local site=made
    local fire={prefab="campfire",components={burnable={IsBurning=yes}},GetPosition=function() return site end}
    inlist={fire};made=nil
    assert(not S.FightFire(h,deer) and not made,"one fire at a time")
    inlist={};a._wickerFightFire,built=nil,false
    assert(not S.FightFire(h,deer) and not made,"nothing to burn")
end
print("fight fire ok")
