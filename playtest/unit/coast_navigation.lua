-- The visual overhang and pathfinder ray are deliberately permissive in this
-- fixture. Every actual WALKTO waypoint must still lie on connected land.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Nav=require("wicker_land_navigation")
local function pos(x,z)
    return {x=x,z=z,Get=function(p)return p.x,0,p.z end,
        DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end}
end
Vector3=function(x,_,z)return pos(x,z)end
local t,here,deck=0,pos(-6,2)
GetTime=function()return t end
local actor={GetPosition=function()return here end,GetCurrentPlatform=function()return deck end,
    GetPhysicsRadius=function()return .5 end,HasTag=function()return false end,components={locomotor={}}}
local shore=function(x,z)return x<0 or x>=8 or z>=18 end
local pass=function()return true end
local map={IsAboveGroundAtPoint=function(_,x,y,z)return shore(x,z) end,IsPassableAtPoint=pass,
    GetPlatformAtPoint=function()end,IsPointNearHole=function()return false end,
    GetTileCenterPoint=function(_,x,y,z)return 4*math.floor(x/4)+2,0,4*math.floor(z/4)+2 end}
TheWorld={Map=map,Pathfinder={IsClear=pass}}
local function walk(p)return {action={id="WALKTO"},GetActionPoint=function()return p end}end
local finish=pos(14,2)
local a=walk(finish)
local cache,legs={},0
while true do
    local p,refused=Nav.Plan(actor,a,cache)
    assert(not refused,"both banks connect at the head of this bay")
    if not p then assert(Nav.Leg(actor,here,finish,true),"native final leg crossed water");break end
    assert(Nav.Leg(actor,here,p,true))
    here=p
    legs=legs+1
    assert(legs<10,"loop at a shoreline waypoint")
end
assert(legs>0)
do
    local origin,goal=pos(-10,22),pos(22,22)
    here=origin
    TheWorld.Pathfinder.IsClear=function(_,x,_,z,xx,_,zz)
        return not (x<0 and xx>=0 and z<26 and zz<26)
    end
    local step=assert(Nav.Plan(actor,walk(goal),{}),"a long walk over land still needs a way past the fence")
    assert(step:DistSq(goal)>0 and Nav.Leg(actor,here,step,true))
    TheWorld.Pathfinder.IsClear=pass
    assert(not Nav.Plan(actor,walk(goal),{}),"allow native movement when the gate is clear")
end
here=pos(-3,2);a=walk(pos(4,2))
local _,why=Nav.Plan(actor,a,cache);assert(why==Nav.NoRoute)
assert(select(2,Nav.Plan(actor,a,cache))==why,"the same shoreline does not immediately retry")
local target={prefab="oceanvine",components={},IsValid=pass,GetPosition=function()return pos(.6,2)end,
    GetPhysicsRadius=function()return .2 end}
local pick={target=target,action={id="PICK",extra_arrive_dist=function()return .9 end}}
local bank=assert(Nav.Plan(actor,pick,{}))
assert(Nav.Leg(actor,here,bank,true) and bank.x<0 and bank:DistSq(target:GetPosition())<1.75^2)
here=pos(bank.x-.14,bank.z);local p,denied=Nav.Plan(actor,pick,{})
assert(not p and not denied,"a native WALKTO that stopped short must still allow the pending interaction")
here=bank;p,denied=Nav.Plan(actor,pick,{})
assert(not p and not denied,"use native PICK as soon as the vine is within reach")
-- The world pushes onterraform when a tile changes; the mock map does not.
here=pos(-6,2);shore=function(x,z)return x<0 or x>=8 end;require("robot/perception").TerrainChanged()
-- The long-range search runs over a few frames, then finds no land path.
local island,why={},nil
for _=1,3000 do
    why=select(2,Nav.Plan(actor,walk(finish),island))
    if why~=Nav.Searching then break end
    require("wicker_long_route").Pump()
end
assert(why==Nav.NoRoute,"disconnected island has no walking route")
shore=function(x,z)return x<0 end;require("robot/perception").TerrainChanged()
here=pos(.1,2)
assert(Nav.Leg(actor,here,pos(-2,2)) and not Nav.Leg(actor,here,pos(3,2)),"recover onto land from an overhang")
-- Knocked two paces out on the drawn shore, a giant at its edge: the
-- pathfinder refuses every line that starts on a sea tile.
local near=function(_,x) return x<2.6 end
map.IsPassableAtPoint=near;require("robot/perception").TerrainChanged()
TheWorld.Pathfinder.IsClear=function(_,ax,_,az,bx,_,bz) return shore(ax,az) and shore(bx,bz) end
local lip=pos(2,2)
assert(not TheWorld.Pathfinder:IsClear(2,0,2,-4,0,2) and Nav.Clear(lip,pos(-4,2),{}),"a line inland is read from the land")
assert(Nav.Clear(pos(-4,2),lip,{}),"and one out to her")
assert(Nav.Leg(actor,lip,pos(-4,2),true),"she can walk off it")
assert(not Nav.Clear(lip,pos(2,8),{}) and not Nav.Leg(actor,lip,pos(2,8),true),"along the lip stays closed")
print("PASS walk around a bay, reject open water/island, reach aquatic target from a dry bank, escape a visual overhang")
