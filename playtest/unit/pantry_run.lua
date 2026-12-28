-- lua playtest/unit/pantry_run.lua from project root. No game process.
-- SV1 plant-demon day 244: she starved twelve steps from a saltbox that stood
-- inside a Brightshade's reach.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local V={};V.__index=V
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
V.__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function V:DistSq(b) return (self.x-b.x)^2+(self.z-b.z)^2 end
function V:Dist(b) return math.sqrt(self:DistSq(b)) end
local clock=100
function GetTime() return clock end
EQUIPSLOTS={BODY="body",HANDS="hands",HEAD="head"}
ACTIONS={WALKTO="walk",RUMMAGE="rummage",EQUIP="equip"}
TheWorld={state={isday=true},components={}}
local plant={prefab="lunarthrall_plant",GetPosition=function() return Vector3(9,0,0) end}
local present=true
package.loaded.wicker_brightshade={Present=function() return present end,
    Near=function(p) return p:Dist(plant:GetPosition())<=12 end,VisitNearby=function(_,_,fn) fn(plant) end}
package.loaded.wicker_land_navigation={Leg=yes,Clearance=yes}
package.loaded.wicker_amulet={Is=no}
local slots={{prefab="potato",components={edible={healthvalue=0,GetHunger=function() return 12 end},stackable={StackSize=function() return 40 end},inventoryitem={}}}}
local opened,moved=true,nil
local box={prefab="saltbox",IsValid=yes,GetPosition=function() return Vector3(0,0,0) end}
box.components={container={IsOpenedByOthers=no,GetNumSlots=function() return 1 end,GetItemInSlot=function(_,i) return slots[i] end,
    IsOpenedBy=function() return opened end,Close=function() opened=false end,MoveItemFromCountOfSlot=function(_,_,_,n) moved=n end}}
local vines={}
TheSim={FindEntities=function(_,_,_,_,_,must,_,any) return must and vines or any and {} or {box} end}
local fed,at,room=.1,Vector3(-8,0,0),20
local suit={components={armor={},equippable={IsRestricted=no}}}
local inv={itemslots={},GetEquippedItem=function(_,s) return s=="body" and suit or nil end,CanAcceptCount=function(_,_,n) return math.min(n,room) end}
local actor={components={hunger={GetPercent=function() return fed end},eater={PrefersToEat=yes},inventory=inv,
    health={currenthealth=100},combat={IsAlly=no}},GetPosition=function() return at end}
function BufferedAction(_,target,action,_,pt)
    return {target=target,action=action,pt=pt,AddFailAction=function() end,AddSuccessAction=function(self,fn) self.done=fn end}
end
local act
local h={actor=actor,submit=function(a) act=a end}
local home=Vector3(-5,0,0)
local Stolen=require("wicker_stolen")
assert(Stolen.PantryRun(h,home) and act.action==ACTIONS.RUMMAGE and act.wickerShadeFight and act.validfn())
assert(actor._wickerHeapDash==104,"the plant does not call her off for these four seconds")
act.done();assert(moved==20 and act.wickerEffect and not opened and not actor._wickerHeapDash)
act=nil;assert(not Stolen.PantryRun(h,home) and not act,"not twice in a row")
clock=200;fed=.4;assert(not Stolen.PantryRun(h,home),"not hungry enough for a run past vines")
fed=.1;vines={{}};assert(not Stolen.PantryRun(h,home),"a vine already waits there")
vines={};actor.components.health.currenthealth=40;assert(not Stolen.PantryRun(h,home),"too hurt")
actor.components.health.currenthealth=100;TheWorld.state.isday=false;assert(not Stolen.PantryRun(h,home),"by day only")
TheWorld.state.isday=true;present=false;assert(not Stolen.PantryRun(h,home),"no plant: the ordinary withdrawal does it")
present=true;at=Vector3(-20,0,0);assert(Stolen.PantryRun(h,home) and act.action==ACTIONS.WALKTO,"first to the edge of its reach")
room=0;local shed;package.loaded.wicker_storage={ShedGear=function(_,need) shed=need();return true end}
assert(Stolen.PantryRun(h,home) and shed,"a full pack makes room first")
print("pantry run OK")
