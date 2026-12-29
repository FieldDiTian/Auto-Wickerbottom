-- SV1: while lightning can strike she keeps to ground a rod covers.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=100
function GetTime() return now end
function Vector3(x,y,z) return {x=x,y=y,z=z} end
ACTIONS={WALKTO={}}
function BufferedAction(_,_,action,_,pos) return {action=action,pos=pos} end
package.loaded.wicker_home_range={StorageRadius=28}
local rate,rods,cave=.9,{{GetPosition=function() return Vector3(29,0,0) end}},false
TheWorld={state={israining=true},HasTag=function() return cave end}
setmetatable(TheWorld.state,{__index=function(_,k) if k=="precipitationrate" then return rate end end})
TheSim={FindEntities=function() return rods end}
local L=require("wicker_lightning")
local here,sent=Vector3(-10,0,0)
local h={actor={GetPosition=function() return here end},submit=function(a) sent=a end}
local s={home=Vector3(0,0,0)}
local g=L.Guard(h,s)
assert(g and g.kind=="leave","39 from the rod among the bushes: out of cover")
assert(L.Shelter(h,g)==true and sent.wickerStep=="ROD_COVER" and sent.validfn())
assert(not L.Exposes(g,sent.pos),"she stops where the rod takes every strike")
assert(not L.Allows(h,Vector3(-1,0,0)) and L.Allows(h,Vector3(1,0,0)),"check the side she works from")
here=Vector3(0,0,0)
g=L.Guard(h,s)
assert(g.kind=="hold" and sent.validfn(),"crossing into cover must not cancel the walk")
here=sent.pos
assert(sent.validfn(),"the final native WALKTO check must pass")
h.stormGuard={rods={Vector3(-40,0,0)}}
assert(not sent.validfn(),"a replacement rod too far away cannot protect the destination")
h.stormGuard=g
local acted,why=L.Shelter(h,g)
assert(acted==false and why)
now=now+L.HOLD+1
g=L.Guard(h,s)
assert(g and not g.kind,"then she works on under the rod")
assert(L.Exposes(g,L.Where({entity={IsValid=function() return true end,GetPosition=function() return Vector3(-12,0,0) end}})),"a bush out of cover waits")
assert(not L.Exposes(g,L.Where({point=Vector3(10,0,0)})),"one under the rod does not")
assert(not L.Exposes(g,Vector3(-60,0,0)),"far from home nothing of hers burns")
assert(not L.Exposes(g,L.Where("hunger")) and not L.Exposes(g,L.Where({})))
rate=.62
assert(L.Guard(h,s),"it is not called off on a wobble")
rate=.5
assert(not L.Guard(h,s))
rate=.62
assert(not L.Guard(h,s),"nor begun on one")
rate=.9 rods={} now=now+100
assert(not L.Guard(h,s),"without a rod no ground is better")
print("storm_cover OK")
