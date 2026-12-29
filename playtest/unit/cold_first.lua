-- Freezing with something weak after her, she goes to light the pit and stays
-- until she is warm (wicker_survival ColdFirst).
package.path=package.path..";autonomous_wickerbottom/scripts/?.lua"
local src=assert(io.open("autonomous_wickerbottom/scripts/wicker_survival.lua")):read("*a")
local body=assert(src:match("(Survival%.COLD_DONE=20.-\nend)\n"))
local now,heat,dark,pit=100,-1,false,nil
local Survival={PitInCold=function() return pit end}
local env=setmetatable({Survival=Survival,GetTime=function() return now end,Dark={Unsafe=function() return dark end}},{__index=_G})
local chunk=assert(loadstring(body)); setfenv(chunk,env)(); 
local actor={components={temperature={IsFreezing=function() return heat<0 end,GetCurrent=function() return heat end}},IsNear=function() return false end}
local epic=false
local foe={prefab="icehound",HasTag=function() return epic end}
assert(Survival.ColdFirst(actor,foe))
heat=12; now=now+1
assert(Survival.ColdFirst(actor,foe),"stays until warm")
heat=21
assert(not Survival.ColdFirst(actor,foe),"warm again")
heat=12; now=now+10
assert(not Survival.ColdFirst(actor,foe),"cool is not freezing")
heat=-1; pit={}
assert(not Survival.ColdFirst(actor,foe),"a burning pit is fought beside")
pit=nil; epic=true; foe.prefab="deerclops"
assert(not Survival.ColdFirst(actor,foe),"not with a giant behind her")
foe.prefab="lordfruitfly"
assert(Survival.ColdFirst(actor,foe))
dark=true
assert(not Survival.ColdFirst(actor,foe))
dark=false; now=now+10; heat=7
actor.components.moisture={GetMoisturePercent=function() return 1 end}
actor.components.temperature.rate=-1
actor.components.temperature.delta=-1
foe.prefab,epic="hound",false
assert(Survival.ColdFirst(actor,foe),"get warm before a wet chase takes the last few degrees")
now=now+10;heat=4
actor.components.moisture.GetMoisturePercent=function() return 0 end
actor.components.temperature.rate=-.2
actor.components.temperature.delta=-2
assert(not Survival.ColdFirst(actor,foe),"dry and cooling toward a positive equilibrium")
actor.components.temperature.delta=-5
assert(Survival.ColdFirst(actor,foe),"a dry chase can also cool below freezing before the next hit")
actor.IsNear=function() return true end
foe.sg={HasStateTag=function(_,tag) return tag=="attack" end}
assert(not Survival.ColdFirst(actor,foe),"an incoming swing still comes first")
do
    FRAMES=1/30
    local distance,elapsed=4.2,.3
    actor.IsNear=function(_,_,r) return distance<=r end
    actor.components.locomotor={GetRunSpeed=function()return 6 end}
    foe.prefab="terrorbeak"
    foe.components={combat={CalcHitRangeSq=function()return 3.5^2 end}}
    foe.sg.currentstate={name="attack"}
    foe.sg.GetTimeInState=function()return elapsed end
    assert(not Survival.ColdFirst(actor,foe),"do not turn back into a pending hit after dodging past four")
    distance=9
    assert(Survival.ColdFirst(actor,foe),"a distant swing need not delay heating")
    distance,elapsed=3,.7
    assert(Survival.ColdFirst(actor,foe),"resume before the recovery animation ends")
end
do
    local tree={prefab="leif",HasTag=function()return true end}
    local distance,others=14,{tree}
    local a={components=actor.components,GetPosition=function()return {x=0,z=0}end,
        IsNear=function(_,_,r)return distance<=r end}
    local old=TheSim
    TheSim={FindEntities=function()return others end}
    local t=a.components.temperature
    now=now+20;heat=10;t.rate=1
    assert(not Survival.ColdFirst(a,tree),"no voluntary warming in a chase")
    assert(Survival.ColdFirst(a,tree,{rewarming=true}),"stay at the lit pit across a distant treeguard alert")
    distance=6
    assert(not Survival.ColdFirst(a,tree),"leave room to dodge")
    distance=14;others[2]={prefab="bearger"}
    assert(not Survival.ColdFirst(a,tree),"never draw a wrecker through camp")
    others[2]=nil;heat=20
    assert(not Survival.ColdFirst(a,tree,{rewarming=true}),"give the fight back after warming")
    now=now+10;heat=-1;t.rate=-.2
    assert(Survival.ColdFirst(a,tree),"resume a freezing return outside attack range")
    TheSim=old
end
do
    local scans,dist=0,0
    local home={}
    local h={actor={GetPosition=function()return {DistSq=function()return dist end} end}}
    function h:scan(at) assert(at==home);scans=scans+1;self.materialHome=at end
    local env={Survival={},Policy={Emergency=function()return true end},restBetweenNights=function()end,
        require=function(name)assert(name=="wicker_home_range");return {StorageRadius=28} end}
    local loadEmergency=assert(loadstring(assert(src:match("(function Survival%.Emergency%(.+%s+end)%s+return Survival"))))
    setfenv(loadEmergency,env)()
    local work=env.Survival.Emergency
    work(h,"dark",nil,home)
    dist=40^2;work(h,"cold",nil,home)
    assert(scans==0,"no full scan in the field or during light rescue")
    dist=6^2;work(h,"hot",nil,home);work(h,"hot",nil,home)
    assert(scans==1,"first emergency has access to the fridge")
    h.materialHome=nil;work(h,"cold",nil,home)
    assert(scans==2,"also find fuel on a freezing start")
end
print("cold_first ok")
