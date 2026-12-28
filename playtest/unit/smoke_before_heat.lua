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
local env=setmetatable({Survival={},Dark={Unsafe=function() return false end},kindling=function() end,arming=function() end,bossChill=function() end},{__index=_G})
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
