-- Her feet can end up inside a fence's path cell, where no search finds a way
-- out. She steps off by direction, and only then.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local V={}
V.__index=V
V.__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function V:DistSq(o) return (self.x-o.x)^2+(self.z-o.z)^2 end
function V:Get() return self.x,self.y,self.z end
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
local clock=0
function GetTime() return clock end
local wall=function(x,z) return x>=0 and x<1 and z>=0 and z<1 end
TheWorld={Pathfinder={HasWall=function(_,x,_,z) return wall(x,z) end}}
package.loaded.wicker_land_navigation={Ground=function() return true end,Clearance=function() return true end}
local pos,runs,stops,wakes,tick=Vector3(-1,0,.5),0,0,0,nil
local actor={components={health={IsDead=function() return false end},locomotor={
    RunInDirection=function() runs=runs+1 end,Stop=function() stops=stops+1 end}},
    _wickerBrain={WakeForDecision=function() wakes=wakes+1 end}}
function actor:GetPosition() return Vector3(pos.x,0,pos.z) end
function actor:GetAngleToPoint() return 180 end
function actor:DoPeriodicTask(_,fn) tick=fn;return {Cancel=function() tick=nil end} end
local Unpin=require("wicker_unpin")
assert(not Unpin.Work(actor) and not tick,"open ground needs no step")
pos=Vector3(.4,0,.5)
assert(Unpin.Work(actor) and tick,"inside the fence cell she steps off")
tick();assert(runs==1 and Unpin.Work(actor),"one step at a time")
pos=Vector3(-1,0,.5);tick()
assert(not tick and stops==1 and wakes==1,"stops on the side she came from")
assert(not Unpin.Work(actor))
pos=Vector3(.4,0,.5);assert(Unpin.Work(actor));clock=2;tick()
assert(not tick and actor._wickerUnpin.tried==1,"a blocked step ends")
assert(Unpin.Work(actor) and actor._wickerUnpin.tried==2,"and the next side is tried")
print("PASS steps out of a fence cell")
