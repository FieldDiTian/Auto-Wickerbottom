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
do
    local climate=require("wicker_climate")
    local air,old= -10,GetTemperatureAtXZ
    local find,tag=TheSim.FindEntities,TheWorld.HasTag
    TheWorld.HasTag=no
    GetTemperatureAtXZ=function() return air end
    TheSim.FindEntities=function() return {{prefab="dragonflyfurnace"}} end
    local t=a.components.temperature
    temp,t.overheattemp,t.rate,t.delta=60,70,-1,-50
    assert(climate.CoolingGround(a) and not climate.FurnaceHeat(h))
    assert(not climate.LeaveExposure(h,true,true),"cancel the old trip out of the cooling field")
    air=85
    assert(climate.FurnaceHeat(h),"the local cooler stopped")
    air,t.rate=-10,1
    assert(climate.FurnaceHeat(h),"the furnace outweighs the cooling")
    temp,t.rate,t.delta=72,-.1,-1
    assert(climate.FurnaceHeat(h),"cooling would plateau above the limit")
    do
        local wasDay,legs=TheWorld.state.isday,a.components.locomotor
        TheWorld.state.isday=false
        a.components.locomotor={GetRunSpeed=function() return 6 end}
        a._wickerLid={owner="dragonpie",step="WITHDRAW_rock_avocado_fruit",untilTime=clock+2.5}
        temp,t.rate,t.delta=56.8,1,25
        assert(not climate.FurnaceHeat(h),"finish an open withdrawal before leaving the furnace")
        assert(climate.FurnaceHeat(h,true),"never hide the alarm used to find an exit light")
        temp=65
        assert(climate.FurnaceHeat(h),"allow time to get away")
        temp,t.rate=56.8,3
        assert(climate.FurnaceHeat(h),"account for rapid heating")
        t.rate,a._wickerLid.untilTime=1,clock
        assert(climate.FurnaceHeat(h),"expired lid")
        a._wickerLid,a.components.locomotor,TheWorld.state.isday=nil,legs,wasDay
    end
    BufferedAction=function(_,_,_,_,pt) return {GetActionPoint=function() return pt end,AddFailAction=function() end} end
    h.submit=function(x) sent=x end
    GetTemperatureAtXZ=function(x) return x>33 and air or 85 end
    temp,t.rate,t.delta=56,1,29
    local base=Vector3(55,0,0)
    assert(S.BurningHome(h,base,yes) and sent.validfn(),"start home before heat damage")
    local field=require("wicker_field_trip")
    local distance,legs=field.Distance,a.components.locomotor
    a.components.locomotor={GetRunSpeed=function() return 6 end}
    field.Distance=function() return 49 end
    temp=44
    assert(S.BurningHome(h,base,yes,true) and sent.validfn(),"cool at home before paying for a fire")
    h.context={hounds=true}
    assert(not sent.validfn() and not S.BurningHome(h,base,yes,true),"no early return during a raid")
    h.context=nil
    temp=63
    assert(not S.BurningHome(h,base,yes,true),"keep emergency fire if she cannot arrive in time")
    field.Distance=no
    temp=44
    assert(not S.BurningHome(h,base,yes,true),"no route to the cold yard")
    field.Distance,a.components.locomotor=distance,legs
    temp=56
    a.components.combat={target={}}
    assert(not sent.validfn() and not S.BurningHome(h,base,yes),"do not lead an attacker home")
    a.components.combat=nil
    air=85
    assert(not sent.validfn() and not S.BurningHome(h,base,yes),"the cooler has stopped")
    BufferedAction,h.submit=BA,oldSubmit
    TheSim.FindEntities,TheWorld.HasTag,GetTemperatureAtXZ=find,tag,old
end
R.Walkable=no;assert(not S.HomeSide(h,home))
print("rain cool ok")
-- Freezing in a fight far from any furnace, she lights her own fire (E05).
do
    local made,inlist,built=nil,{},true
    V.__add=function(p,q) return Vector3(p.x+q.x,0,p.z+q.z) end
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
    local center=Vector3(-56,0,0)
    local bear={prefab="mutatedbearger",IsValid=yes,components={combat={target=a}}}
    local furnace={prefab="dragonflyfurnace",IsValid=yes,GetPosition=function() return center end,components={heater={}}}
    TheWorld.components.wicker_survivor={retreat={raid={dying=true}}}
    TheWorld.state.issummer=false
    temp=.63
    a.components.temperature.rate=1
    local old=S.FurnaceNear
    S.FurnaceNear=function() return furnace,56 end
    fire.IsValid=yes
    inlist={fire}
    assert(not S.WarmRetreat(h,bear,center),"use the ordinary emergency fire at her feet")
    inlist={}
    assert(not S.WarmRetreat(h,bear,center),"a low temperature does not make a chase through the camp safe")
    site=Vector3(0,0,12)
    inlist={fire}
    local nav=require("wicker_land_navigation")
    nav.Leg=yes
    BufferedAction=function(_,_,_,_,point) return {point=point} end
    h.submit=function(act) sent=act end
    TheSim.FindEntities=function(_,_,_,_,_,must) return must[1]=="campfire" and inlist or {} end
    assert(S.WarmRetreat(h,bear,center) and sent.point.z>0 and sent.validfn())
    fire.components.burnable.IsBurning=no
    assert(not sent.validfn(),"a fire that has gone out is no destination")
    bear.components.combat.target=nil
    assert(S.WarmRetreat(h,bear,center) and sent.point.x<0,"the furnace is reachable after losing aggro")
    bear.components.combat.target=a
    assert(not sent.validfn(),"stop if it resumes pursuit")
    S.FurnaceNear=old
    TheWorld.components.wicker_survivor.retreat=nil
    TheWorld.state.issummer=true
    temp=61
    a.components.temperature.IsOverheating=function() return temp>70 end
    fire.prefab="coldfire"
    fire.components.burnable.IsBurning=yes
    local dog={prefab="hound",components={combat={target=a}}}
    local red={prefab="firehound",components={combat={target=a}}}
    local pack={dog}
    TheSim.FindEntities=function(_,_,_,_,_,must)
        if must and must[1]=="campfire" then return {fire} end
        if must and must[1]=="_combat" then return pack end
        return {}
    end
    TheWorld.components.wicker_hearth={GetHome=function() return Vector3(0,0,0) end}
    assert(S.WarmRetreat(h,dog,center) and sent.validfn())
    local oldsite,combat=site,a.components.combat
    site=Vector3(0,0,2)
    a.components.temperature.rate=-1
    local retreat,post=S.WarmRetreat(h,dog,center)
    assert(not retreat and post==fire,"fight beside the live cold source")
    local M=require("wicker_combat_movement")
    a.components.combat={CalcAttackRangeSq=function() return 4 end}
    local distance=14
    dog.GetPosition=function() return Vector3(distance,0,0) end
    local plan={stage="attack",target=dog}
    local nearby={{v=dog,d=14,R=3,p={}}}
    local function choose() return M.LitPlan(a,plan,nil,nil,nearby,post) end
    assert(choose().stage=="wait","do not undo the return by chasing")
    nearby[1].p.deathFire=true
    assert(choose()==plan,"fire pack keeps its separation plan")
    nearby[1].p.deathFire=nil
    distance=8
    assert(choose()==plan,"contact stays inside the cool area")
    distance=1
    assert(choose()==plan,"melee remains available")
    a.components.temperature.rate=1
    assert(not select(2,S.WarmRetreat(h,dog,center)),"a fire with no cooling cannot hold the defender")
    site,a.components.combat=oldsite,combat
    pack[2]=red
    clock=clock+.25
    assert(not sent.validfn(),"the fire hound joined during the walk")
    assert(not S.WarmRetreat(h,dog,center),"do not lead a mixed pack back inside to cool early")
    temp=71
    assert(S.WarmRetreat(h,dog,center),"keep emergency cooling")
    temp=61
    TheWorld.components.wicker_hearth.GetHome=function() return center end
    assert(S.WarmRetreat(h,dog,center),"safe outlying cold fire")
    dog.sg={currentstate={name="attack"},HasStateTag=yes}
    clock=clock+.25
    assert(not sent.validfn(),"a bite started on the way")
    TheWorld.components.wicker_hearth=nil
    local response=require("wicker_raid_response")
    local wave=response.Wave
    response.Wave=yes
    a.components.temperature.overheattemp=70
    temp=59
    assert(S.CoolingPostReach(a,a:GetPosition(),6)>=28,"a safe site beyond the first three rings")
    temp=66
    assert(S.CoolingPostReach(a,a:GetPosition(),6)==6)
    temp=71
    assert(S.CoolingPostReach(a,a:GetPosition(),6)==0)
    temp=59
    TheSim.FindEntities=function() return pack end
    assert(S.CoolingPostReach(a,a:GetPosition(),6)==0)
    response.Wave=wave
end
print("fight fire ok")

-- No space for nitre, but five lights. Keep recipe parts and working backups.
do
    local function torch(n)
        return {prefab="torch",IsValid=yes,components={fueled={currentfuel=n},inventoryitem={}}}
    end
    local items={torch(33),torch(5),torch(20)}
    local item={prefab="nitre",IsValid=yes}
    local inv={itemslots=items,CanAcceptCount=function()return 0 end,GetItemSlot=function() return 2 end}
    local h={actor={components={inventory=inv},GetPosition=function() return Vector3(0,0,0) end},
        reserved=function() return 0 end}
    GetValidRecipe=function() return {ingredients={{type="nitre"},{type="cutgrass"}}} end
    local home=h.actor:GetPosition()
    function h:point(_,v,_,valid)
        assert(v==items[2] and valid())
        items[3]=nil
        assert(not valid(),"no longer a spare")
        return true
    end
    assert(S.ThermalRoom(h,home,true,item))
    assert(not S.ThermalRoom(h,home,true,item),"keep both remaining lights")
end
