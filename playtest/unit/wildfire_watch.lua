-- Lua 5.1. While wildfires can start she works beside a field no machine
-- reaches, or out of its range, never 13 to 26 away from it.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local V={};V.__index=V
local function v3(x,z) return setmetatable({x=x,y=0,z=z},V) end
function V:DistSq(q) return (q.x-self.x)^2+(q.z-self.z)^2 end
function V:Dist(q) return math.sqrt(self:DistSq(q)) end
TUNING={FIRE_DETECTOR_RANGE=15,WILDFIRE_THRESHOLD=80}
local now=0
function GetTime() return now end
TheWorld={state={issummer=true,isday=true,temperature=90,wetness=0},components={},HasTag=no}
package.loaded.wicker_home_range={StorageRadius=28}
local things={}
TheSim={FindEntities=function(_,x,_,z,r,must)
    local out={}
    for _,v in ipairs(things) do
        if v.at:Dist(v3(x,z))<=r and (must~=nil)==(v.prefab=="firesuppressor") then out[#out+1]=v end
    end
    return out
end}
local function add(name,x,c,tag)
    local v={prefab=name,at=v3(x,0),components=c,HasTag=function(_,t) return t==tag end}
    v.GetPosition=function() return v.at end
    things[#things+1]=v
    return v
end
local on,empty=true,false
add("firesuppressor",0,{machine={IsOn=function() return on end},fueled={IsEmpty=function() return empty end}})
for i=0,2 do add("treasurechest",i,{burnable={}},"structure") end
for i=0,4 do add("grass",40+i*.5,{burnable={},pickable={}},"withered") end
add("rocks",20,{inventoryitem={}})
local F=require("wicker_flingomatic")
local h,home={},v3(0,0)
local bad=F.WildfireWatch(h,home)
assert(F.Exposed(h,home,home)==0,"chests under the machine, the field out of range")
assert(not bad(v3(5,0)) and bad(v3(20,0)) and not bad(v3(38,0)),"only the ground between")
now=30;on=false
bad=F.WildfireWatch(h,home)
assert(F.Exposed(h,home,v3(20,0))==8,"with the machine off the chests count too")
now=60;on,empty=true,true
assert(F.Exposed(h,home,v3(20,0))==8,"or with it dry")
local dry,green,near=things[5],add("grass",41,{burnable={},pickable={protected_cycles=.5}}),add("grass",5,{burnable={},pickable={}},"withered")
now=90
assert(F.Exposed(h,home,v3(20,0))==9,"a green tuft starts nothing, a dry one does")
empty=false;now=120
assert(F.Tinder(h,home,dry) and not F.Tinder(h,home,green) and not F.Tinder(h,home,near),"fed: dry and out of the machine's reach")
assert(F.Keep(h,home,green) and not F.Keep(h,home,dry),"fed ones are not picked")
local rot={prefab="spoiled_food",at=v3(38,0),HasTag=no,components={burnable={},inventoryitem={canbepickedup=true}}}
rot.GetPosition=function() return rot.at end
assert(F.Loose(h,home,rot));rot.at=v3(5,0);assert(not F.Loose(h,home,rot),"the machine sees to that one")
TheWorld.state.issummer=false;assert(not F.Tinder(h,home,dry) and not F.Keep(h,home,green));TheWorld.state.issummer=true
TheWorld.state.isday=false;assert(not F.WildfireWatch(h,home))
TheWorld.state.isday,TheWorld.state.wetness=true,3;assert(not F.WildfireWatch(h,home),"wet ground")
TheWorld.state.wetness,TheWorld.state.temperature=0,60;assert(not F.WildfireWatch(h,home))
assert(F.Overtakes({kind="smother"},{wickerStep="FUEL"}) and F.Overtakes({kind="douse"},{}))
assert(not F.Overtakes({kind="smother"},{wickerStep="SMOTHER_SMOKE"}) and not F.Overtakes({kind="fuel"},{}) and not F.Overtakes(nil,{}))
print("PASS wildfire watch: covered goods, field range, machine state, hours")

-- The fourth machine of the winter home stood 31 from its middle: past the
-- storage line, never fed and never on.
for i=#things,1,-1 do things[i]=nil end
now=200;on=false
TheWorld.state.temperature,TheWorld.state.wetness=90,0
add("firesuppressor",31,{machine={IsOn=function() return on end,CanInteract=yes},fueled={IsEmpty=no,GetPercent=function() return 1 end}})
local far={available=yes,actor={components={},GetPosition=function() return home end,HasTag=no}}
F.ByHand=function() end
local plan=F.Plan(far,home,no)
assert(plan and plan.kind=="on" and plan.target==things[1],"a machine just past the storage line is switched on")
