-- E05: logs for a whole night at the fire that is her only night light.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
Vector3=function(x,y,z) return setmetatable({x=x,y=y,z=z},{__index={DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end}}) end
TUNING={TOTAL_DAY_TIME=480,MED_FUEL=90}
local worn=0
package.loaded.wicker_dark={WornLightSeconds=function() return worn end}
local pits={}
TheSim={FindEntities=function() return pits end}
TheWorld={state={nightlen=.25},HasTag=function() return false end,components={}}
local Fuel=require("wicker_night_fuel")
local pit={prefab="coldfirepit",components={fueled={accepting=true,rate=1,currentfuel=30}},GetPosition=function() return Vector3(40,0,0) end}
local home=Vector3(0,0,0)
assert(Fuel.Logs({},home)==nil,"no fire near home: nothing to fuel")
pits={pit}
assert(Fuel.Logs({},home)==2,"120 s of night, 30 fuel: one log for the missing 90, plus one spare")
pit.components.fueled.currentfuel=150
assert(Fuel.Logs({},home)==nil,"a full fire needs no logs")
pit.components.fueled.currentfuel=0
worn=200
assert(Fuel.Logs({},home)==nil,"her own lamp lasts the night")
worn=0
TheWorld.state.nightlen=2
assert(Fuel.Logs({},home)==Fuel.MAX,"capped")
print("PASS night fuel keeps logs for the fire that lights her night")
