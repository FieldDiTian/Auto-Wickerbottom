-- On reload a marked trip starts from the current platform. A live boat,
-- old shoreline, detour and row cooldown must never enter the next session.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Move=require("wicker_move_state")
local t=30
function GetTime() return t end
function Vector3(x,y,z) return {x=x,y=y,z=z} end
TUNING={BOAT={MAX_FORCE_VELOCITY=5}}
local Boat=require("wicker_boat_trip")
EQUIPSLOTS={HANDS="hands"}
ACTIONS={ROW="ROW",WALKTO="WALKTO"}
function BufferedAction(actor,target,action,item,point) return {action=action,point=point} end
TheWorld={Map={IsOceanAtPoint=function(_,x) return x<18 end}}
TheSim={FindEntities=function() return {} end}
local oar={components={oar={}}}
local x,sleep=0,true
local function position() return Vector3(x,0,0) end
local boat={components={boatphysics={}},entity={SetCanSleep=function(_,v)sleep=v end},
    IsValid=function()return true end,HasTag=function(_,tag)return tag=="boat" end,
    GetPosition=position,GetPhysicsRadius=function()return 4 end}
local actor={components={inventory={GetEquippedItem=function()return oar end}},
    GetPosition=position,GetCurrentPlatform=function()return boat end}
local sent
local h={actor=actor,submit=function(act)sent=act end}
local dest=Vector3(25,0,0)
local old={x=25,z=0,user="issuer"}
local owner={moveOrder=old}
assert(Boat.Step(h,old,dest) and sent.action=="ROW" and not sleep)
assert(sent.validfn())
oar.components.finiteuses={GetUses=function() return 0 end}
assert(not sent.validfn(),"a depleted oar cannot submit another stroke")
oar.components.finiteuses=nil
local runtime=Move.Runtime(old).boat
runtime.landing=Vector3(-20,0,0)
runtime.detourUntil=100
assert(not Boat.Step(h,old,dest),"same session must respect stroke cooldown")
local loaded=Move.Intent(old)
Move.Replace(owner,loaded)
assert(not loaded.boat and not Move.Runtime(loaded).boat)
x=6
assert(Boat.Step(h,loaded,dest) and sent.action=="ROW" and sent.point.x>x)
local fresh=Move.Runtime(loaded).boat
assert(fresh~=runtime and fresh.landing.x==18 and not fresh.detourUntil)
x,t=14,31
assert(Boat.Step(h,loaded,dest) and sent.wickerStep=="DISEMBARK" and sent.point.x==18 and sleep)
print("PASS boat restore replans from the current platform and issues a fresh stroke and disembark")
