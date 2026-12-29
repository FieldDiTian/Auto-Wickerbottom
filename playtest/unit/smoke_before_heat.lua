package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
-- Lua 5.1. Smoke in reach is put out before she goes to cool down; too hot,
-- too hurt, too long or no smoke, and the heat comes first.
local f=assert(io.open("autonomous_wickerbottom/scripts/wicker_survival.lua")):read("*a")
local a=assert(f:find("Survival.SMOKE_REACH",1,true))
local b=assert(f:find("\n-- Five times in fifteen seconds",a,true))
local now,temp,hp,smoke,overheats=100,71,.9,true,true
GetTime=function() return now end
TheWorld={HasTag=function() return false end}
local item={components={burnable={IsSmoldering=function() return true end}}}
TheSim={FindEntities=function() return smoke and {item} or {} end}
local env=setmetatable({Survival={},Climate=require("wicker_climate"),Dark={Unsafe=function() return false end},kindling=function() end,arming=function() end,bossChill=function() end},{__index=_G})
local S=setfenv(assert(loadstring(f:sub(a,b).." return Survival")),env)()
local actor={Transform={GetWorldPosition=function() return 0,0,0 end},components={health={GetPercent=function() return hp end},
    temperature={overheattemp=70,rate=-1,GetCurrent=function() return temp end,IsOverheating=function() return overheats end,IsFreezing=function() return false end}}}
assert(S.Exposure(actor)==nil,"smoke first")
now=109;assert(S.Exposure(actor)==nil)
now=111;assert(S.Exposure(actor)=="hot","no longer than ten seconds")
now=140;assert(S.Exposure(actor)==nil,"a later fire counts afresh")
now=200;temp=80;assert(S.Exposure(actor)=="hot")
temp=71;hp=.4;assert(S.Exposure(actor)=="hot")
hp=.9;smoke=false;assert(S.Exposure(actor)=="hot")
overheats,temp,smoke=false,65,true;assert(S.Exposure(actor)==nil,"resting in the cool she goes as well")
smoke=false;assert(S.Exposure(actor)=="hot","and rests on once it is out")
print("PASS smoke before heat")
actor.components.temperature.rate=0
temp=69
assert(S.Exposure(actor)=="hot","do not return to a hot storage route from barely safe shade")
temp=60
assert(not S.Exposure(actor),"safe to resume chores")
TheWorld.state={issummer=true}
local t=actor.components.temperature
temp,t.rate,t.delta=62,1,5
assert(not S.Exposure(actor),"the ambient equilibrium is safe")
t.delta=16
assert(S.Exposure(actor)=="hot","seek cooling before eight seconds of walking will burn her")
TUNING={WARM_DEGREES_PER_SEC=1}
actor._wickerLid={owner="prepare_survival",step="WITHDRAW_nitre",untilTime=now+3}
assert(not S.Exposure(actor),"finish an open withdrawal inside the heat budget")
temp=66
assert(S.Exposure(actor)=="hot","not enough time to complete the transfer")
temp,t.rate=62,2
assert(S.Exposure(actor)=="hot","use a higher observed warming rate")
temp,t.rate=58,1
actor._wickerLid.owner="survive_hot"
assert(S.Exposure(actor)=="hot","do not retire an active cooling transfer")
actor._wickerLid.owner="prepare_survival"
actor._wickerLid.untilTime=now
assert(S.Exposure(actor)=="hot","an expired lid cannot postpone the alarm")
actor._wickerLid.untilTime=now+3
temp,overheats=71,true
assert(S.Exposure(actor)=="hot","actual overheating always wins")

actor._wickerLid=nil
temp,overheats,t.rate,t.delta=58.5,false,1,20
assert(S.Exposure(actor)=="hot")
temp,t.rate,t.delta=59.4,-1,-30
assert(S.Exposure(actor)=="hot","crossing into cool air cannot release a still hot errand")
temp=57.9
assert(S.Exposure(actor)=="hot","leave room for more than one stride")
temp=50
assert(not S.Exposure(actor),"release with the work margin")
temp,t.rate,t.delta=51,1,25
assert(not S.Exposure(actor),"the next step stays outside the alarm")
temp=59
assert(S.Exposure(actor)=="hot")
t.rate,t.delta=0,0
assert(not S.Exposure(actor),"do not wait for impossible cooling in mild air")

-- The tree smoked again after two successful pours. At the third approach
-- the general smoke window was spent, but there was still time to retreat.
do
    local valid,speed=true,6
    local pour={wickerStep="DOUSE_FIRE",target=item,validfn=function() return valid end}
    actor.GetBufferedAction=function() return pour end
    actor.GetPosition=function() return {Dist=function() return 4.36 end} end
    actor.components.locomotor={GetRunSpeed=function() return speed end}
    item.GetPosition=function() return {} end
    now,temp,t.rate,t.delta,smoke=300,62.2,.3,24,true
    actor._wickerSmokeFirst={start=289,seen=297}
    assert(not S.Exposure(actor),"finish the renewed pour while there is time to get clear")
    valid=false
    assert(S.Exposure(actor)=="hot","an invalid pour cannot delay cooling")
    valid,speed=true,0
    assert(S.Exposure(actor)=="hot","no walk or escape")
    speed,temp=6,67
    assert(S.Exposure(actor)=="hot","no retreat margin")
    temp,t.rate=62.2,2
    assert(S.Exposure(actor)=="hot","rapid heating")
    t.rate,pour.target=.3,{}
    assert(S.Exposure(actor)=="hot","the current pour must target this smoke")
    pour.target,temp,overheats=item,71,true
    assert(S.Exposure(actor)=="hot","do not extend actual overheating")
    now,temp,overheats=311,62.2,false
    assert(S.Exposure(actor)=="hot","a stalled action cannot renew its own window")
end
