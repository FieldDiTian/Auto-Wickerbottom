-- With a giant loose near the camp she warms up before it chases her.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
for _,m in ipairs({"wicker_forage","wicker_land_navigation","wicker_hunger","wicker_meals","wicker_worn_out"}) do
    package.preload[m]=package.preload[m] or function() return {SafePoint=function() return true end,CRITICAL=.1,URGENT=.2} end
end
ACTIONS,EQUIPSLOTS,TUNING=setmetatable({},{__index=function(_,k) return k end}),{HANDS="hands"},setmetatable({},{__index=function() return 1 end})
local now,giants=0,{}
GetTime=function() return now end
Vector3=function(x,y,z) return {x=x,y=y,z=z,DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end,Dist=function(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end} end
TheSim={FindEntities=function(_,_,_,_,_,tags) return tags and tags[1]=="epic" and giants or {} end}
TheWorld={state={iswinter=true},Map={}}
local Cold=require("wicker_wetcold")
Cold.Risk=function() return false end
local t,at=20,Vector3(0,0,0)
local actor={components={temperature={GetCurrent=function() return t end}},GetPosition=function() return at end}
local h,home={actor=actor},Vector3(5,0,0)
assert(not Cold.Reason(h,home),"no giant, no fuss at 20 degrees")
giants={{components={health={IsDead=function() return false end}}}}
now=5
assert(Cold.Reason(h,home),"a loose giant: warm up at 20")
h.rewarming=true;t=40
assert(Cold.Reason(h,home),"stay until warm enough for a chase")
t=51
assert(not Cold.Reason(h,home) and not h.rewarming)
t=40
assert(not Cold.Reason(h,home),"and go back to work until 35")
t=20;h.chaseHeatFailed=now
assert(not Cold.Reason(h,home),"no fire to be had: carry on")
h.chaseHeatFailed=nil;at=Vector3(100,0,0)
assert(not Cold.Reason(h,home),"only at home")
do
    local foe=giants[1]
    foe.IsValid=function()return true end
    foe.components.combat={}
    actor._wickerColdBreak=foe
    TheWorld.components={wicker_survivor={retreat={raid={truce=true}}}}
    assert(Cold.Reason(h,home),"a break in an active raid is for warming up, even outside camp")
    foe.components.combat.target=actor
    assert(not Cold.Reason(h,home),"do not lead it home")
    TheWorld.components,actor._wickerColdBreak=nil,nil
end
at=Vector3(0,0,0);TheWorld.state.iswinter=false
assert(not Cold.Reason(h,home),"only in winter")
-- A pit too low to reach the mark is fed, and with nothing to feed it she goes back to work (E05).
do
    TheWorld.state.iswinter,TheWorld.state.israining=true,false
    now=100;h.chaseHeatFailed=nil;t=27
    local pit={prefab="firepit",IsValid=function() return true end,GetPosition=function() return at end,
        components={fueled={currentfuel=60,maxfuel=360},heater={GetHeat=function() return 70 end,IsExothermic=function() return true end}}}
    local find=TheSim.FindEntities
    TheSim.FindEntities=function(_,x,y,z,r,tags) return tags and tags[1]=="HASHEATER" and {pit} or tags and tags[1]=="epic" and giants or {} end
    actor.IsNear=function() return true end
    actor.GetDistanceSqToInst=function() return 1 end
    actor.components.temperature.rate,actor.components.temperature.delta=0,0
    actor.components.inventory={FindItems=function() return {} end,equipslots={},GetEquippedItem=function() end}
    local asked
    h.rewarming=true
    assert(Cold.Reason(h,home))
    assert(Cold.Work(h,home,function(_,v,_,_,need) asked=v==pit and need();return true end)==true and asked==210,"feed the pit")
    assert(not Cold.Work(h,home,function() return false end))
    now=105
    assert(not h.rewarming and not Cold.Reason(h,home),"no better heat to be had: let the day go on")
    TheSim.FindEntities=find
end
-- SV1 plant-demon day 243: let go at 16 she was cold again six seconds later.
do
    giants={};now=200;h.chaseHeat,h.waveHeat,h.riskHold=nil,nil,nil
    h.rewarming=true;t=20
    assert(Cold.Reason(h,home),"16 degrees do not last a trip across the yard in winter")
    t=36
    assert(not Cold.Reason(h,home) and not h.rewarming)
    TheWorld.state.iswinter=false;h.rewarming=true;t=20
    assert(not Cold.Reason(h,home),"in the other seasons 16 is enough")
end
print("chase heat ok")
