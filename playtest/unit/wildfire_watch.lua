-- Lua 5.1. While wildfires can start she works beside a field no machine
-- reaches, or out of its range, never 13 to 26 away from it.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local V={};V.__index=V
local function v3(x,z) return setmetatable({x=x,y=0,z=z},V) end
function V:DistSq(q) return (q.x-self.x)^2+(q.z-self.z)^2 end
function V:Dist(q) return math.sqrt(self:DistSq(q)) end
TUNING={FIRE_DETECTOR_RANGE=15,WILDFIRE_THRESHOLD=80,SEG_TIME=30}
local now=0
function GetTime() return now end
TheWorld={state={issummer=true,isday=true,temperature=90,wetness=0},components={},HasTag=no}
local actualRange=require("wicker_home_range")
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
do
    local twigs=add("twigs",48.18,{burnable={},inventoryitem={canbepickedup=true}})
    assert(not F.Loose({},home,twigs))
    local before=F.Exposed({},home,v3(30,0))
    TheWorld.components.wicker_hearth={areas={{x=51,z=0,r=4},{x=50,z=0,r=4}}}
    assert(F.Loose({},home,twigs))
    assert(F.Exposed({},home,v3(30,0))==before+1,"count the twigs once across overlapping plots")
    TheWorld.components.wicker_hearth=nil
    table.remove(things)
end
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
do
    local hound=add("hound",46,{burnable={},combat={}})
    hound.HasTag=function(_,tag) return tag=="_combat" or tag=="hostile" end
    hound.IsValid=yes
    local range=package.loaded.wicker_home_range
    range.InExtension=yes
    now,TheWorld.state.temperature=150,90
    local air=90
    GetTemperatureAtXZ=function() return air end
    local risky,clear=v3(23,0),v3(10,0)
    assert(F.WildfireReturn(h,home,risky) and not F.WildfireReturn(h,home,clear))
    assert(F.WildfireWatch(h,home)(risky))
    hound.components.combat.target={}
    assert(not F.WildfireReturn(h,home,risky),"never lure a pursuer back")
    hound.components.combat.target=nil
    air=-10
    assert(not F.WildfireReturn(h,home,risky),"the animal itself is protected")
    air=90
    range.InExtension=no
    assert(not F.WildfireReturn(h,home,risky),"outside the home")
end
do
    Vector3=function(x,y,z) return v3(x,z) end
    local insect=add("insect",13.48,{burnable={},combat={}},"_combat")
    insect.at,insect.IsValid=v3(13.48,22.62),yes
    local start,goal=v3(-1.35,10.47),v3(5.1,46.7)
    local observer={actor={GetPosition=function() return start end}}
    local machine=things[1]
    machine.at=v3(22.5,10.5)
    assert(F.WildfireWatch(observer,home)(goal),"sanity trip past the exposed side of a fence")
    assert(not F.WildfireReturn(observer,home,start),"no new recall for a passing insect")
    assert(not F.WildfireReturn(observer,home,home,start),"leaving the animal is safe")
    assert(F.WildfireReturn(observer,home,v3(48,22),v3(-20,22)),"clear endpoints can still cross the ignition circle")
    local tank=add("firesuppressor",-15,{machine={IsOn=function() return on end},fueled={IsEmpty=no,GetPercent=function() return .34 end}})
    local find=TheSim.FindEntities
    TheSim.FindEntities=function(self,x,y,z,r,must,avoid,one)
        if one and one[1]=="fire" then return {} end
        return find(self,x,y,z,r,must,avoid,one)
    end
    assert(F.SupplySafe(observer,home,tank),"tank alone is safe")
    assert(not F.SupplySafe(observer,home,tank,goal),"unsafe detour to supplies")
    tank.at=goal
    assert(not F.SupplySafe(observer,home,tank,home),"safe chest but unsafe delivery")
    assert(not F.SupplySafe(observer,home,tank),"unsafe with fuel in hand")
    tank.components.fueled.GetPercent=function() return .08 end
    assert(F.SupplySafe(observer,home,tank,goal),"emergency reserve")
    tank.components.fueled.GetPercent=function() return .34 end
    TheWorld.components.hounded={GetWarning=yes,GetAttacking=no}
    assert(F.SupplySafe(observer,home,tank,goal),"hound warning")
    TheWorld.components.hounded=nil
    TheSim.FindEntities=find
    table.remove(things)
    insect.at=v3(14,22)
    assert(not F.WildfireReturn(observer,home,goal,start),"moved into range of the running detector")
    insect.at=v3(13.48,22.62)
    insect.components.combat.target={}
    assert(not F.WildfireReturn(observer,home,goal,start),"do not turn pursuit into a recall")
    insect.components.combat.target=nil
    TheWorld.state.isday=false
    assert(not F.WildfireReturn(observer,home,goal,start))
    TheWorld.state.isday=true
end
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
-- A detector on the far side of a field still reaches the plants. Stored
-- marks at a distant outpost must not send her across the entire island.
package.loaded.wicker_home_range.FieldRadius=44
things[1].at=v3(49,0)
assert(not F.Plan(far,home,no),"a distant unmarked detector does not belong to the base")
package.loaded.wicker_home_range.InExtension=function(p,marked,r)
    return marked and p:Dist(v3(62,0))<=r
end
assert(F.Plan(far,home,no).target==things[1])
things[1].at=v3(1020,0)
assert(not F.Plan(far,home,no))

do
    ACTIONS={CHOP={}}
    local tree=add("evergreen_sparse",100,{growable={},burnable={},workable={GetWorkAction=function() return ACTIONS.CHOP end}},"tree")
    tree.IsValid=yes
    local from,to=v3(3,0),v3(88,0)
    local actor={GetPosition=function() return from end}
    package.loaded.wicker_home_range.InExtension=function(p) return p:Dist(tree.at)<16 end
    TheWorld.components.wicker_hearth={areas={{x=106,z=0,r=16}}}
    GetTemperatureAtXZ=function(x) return x>90 and 93 or -10 end
    assert(F.WildfireWatch({actor=actor},home)(to),"choppable trees can ignite during a remote pickup")
    assert(not F.WildfireReturn({},home,to),"no competing recall while near the tree")
    assert(not F.WildfireReturn({},home,from,to),"leaving the plot is safe")
    on,things[1].at=true,v3(106,0)
    assert(not F.WildfireWatch({actor=actor},home)(to),"running machine covers the tree")
    on=false
    GetTemperatureAtXZ=function() return -10 end
    assert(not F.WildfireWatch({actor=actor},home)(to),"local cooling protects the plot")
end
