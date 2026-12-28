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
print("cold_first ok")
