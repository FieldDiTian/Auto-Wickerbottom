-- SV1 spring day 264: a hound 15 away hid the frogs biting her, and the way
-- out was cut to a step the walker refuses.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local pressed,animal=true,{prefab="frog"}
package.preload.wicker_pond_threat=function() return {Pressed=function() return pressed end,Observe=function() return animal end} end
local Encounter=require("robot/encounter")
assert(Encounter.Beneath({}, "pursuit")==animal,"the frog on her is still the danger")
assert(not Encounter.Beneath({}, "mutant_bird"))
pressed=false
assert(not Encounter.Beneath({}, "pursuit"),"a quiet frog is not")

local V={}
V.__index=V
function V.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function V.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function V.__mul(a,k) return Vector3(a.x*k,0,a.z*k) end
function V:Get() return self.x,0,self.z end
function V:DistSq(q) return (self.x-q.x)^2+(self.z-q.z)^2 end
function V:Dist(q) return math.sqrt(self:DistSq(q)) end
function Vector3(x,_,z) return setmetatable({x=x,y=0,z=z},V) end
FRAMES=1/30
ACTIONS=setmetatable({},{__index=function(_,k) return {id=k} end})
EQUIPSLOTS={HANDS="hands"}
TUNING=setmetatable({},{__index=function() return 1 end})
function GetTime() return 10 end
TheSim={GetLightAtPoint=function() return 1 end,FindEntities=function() return {} end}
TheWorld={state={isday=true},components={},Map={IsPassableAtPoint=function() return true end}}
local bad=function() return false end
package.preload.wicker_land_navigation=function() return {NoRoute="no walkable land route",NearHole=function() return false end,
    Leg=function(_,_,p) return not bad(p) end,Itinerary=function() end} end
local Retreat=require("wicker_retreat")
local function up(f,name) for i=1,60 do local n,v=debug.getupvalue(f,i);if n==name then return v end end end
local wayOut=assert(up(Retreat.Escape,"wayOut"))
local actor={IsInLight=function() return true end}
local function scene() return {here=Vector3(0,0,0),actor=actor,chasers={Vector3(-9,0,0)},hazards={},light=math.huge,speed=6,protected={},fires={}} end
local leg=assert(wayOut({},scene()),"open ground")
assert(math.abs(leg.point:Dist(Vector3(0,0,0))-12)<.01)
bad=function(p) local d=p:Dist(Vector3(0,0,0));return d>11 and d<13 end
leg=assert(wayOut({},scene()),"a shorter step is taken instead")
assert(leg.point:Dist(Vector3(0,0,0))<4.1)
bad=function(p) return p:Dist(Vector3(0,0,0))<13 end
assert(not wayOut({},scene()),"no step the walker would refuse")
print("PASS frogs under a hound and a way out she can walk")
