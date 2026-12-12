-- A map mark across a river: the engine's land-only search (allowocean=false)
-- walks around it; only a search that finds no land path allows a boat.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local mt={};mt.__index=mt
function Vector3(x,y,z) return setmetatable({x=x,y=y or 0,z=z},mt) end
function mt:DistSq(p) return (self.x-p.x)^2+(self.z-p.z)^2 end
local now=0;function GetTime() return now end
local submitted,status,killed
TheWorld={Pathfinder={
    SubmitSearch=function(_,x0,_,z0,x1,_,z1,caps) submitted={x0=x0,z0=z0,x1=x1,z1=z1,caps=caps};return 7 end,
    GetSearchStatus=function(_,h) assert(h==7);return status end,
    GetSearchResult=function() return {steps={{x=0,z=0},{x=20,z=0},{x=40,z=0},{x=40,z=40}}} end,
    KillSearch=function(_,h) killed=h end}}
local legs={}
package.loaded.wicker_land_navigation={Leg=function(_,a,b) return not legs.blocked or b.x<=20 end}
local Route=require("wicker_long_route")
local pos=Vector3(0,0,0)
local actor={components={locomotor={pathcaps={allowocean=true}}},GetPosition=function() return pos end}
local move={}
local dest=Vector3(10,0,40)
status=0
assert(Route.Status(actor,move,dest)=="searching" and submitted.caps.allowocean==false and submitted.caps.player)
assert(Route.Status(actor,move,dest)=="searching","the engine search runs over several ticks")
status=1
assert(Route.Status(actor,move,dest)=="found" and killed==7)
legs.blocked=true
local p=Route.Next(actor,move)
assert(p.x==20 and p.z==0,"the farthest visible step within reach comes next")
pos=Vector3(20,0,0);legs.blocked=false
p=Route.Next(actor,move)
assert(p.x==40 and p.z==0)
-- No land path: the order may take a boat.
move={};status=0;Route.Status(actor,move,dest);status=2
assert(Route.Status(actor,move,dest)=="none")
-- A new mark starts a new search.
status=0
assert(Route.Status(actor,move,Vector3(99,0,99))=="searching" and submitted.x1==99)
print("PASS map marks search a land route first and take a boat only without one")
