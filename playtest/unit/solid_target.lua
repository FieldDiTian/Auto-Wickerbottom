-- Run from the repository root with Lua 5.1. A route to a pot across a bay
-- never ends inside the pot's body, and the last half step is native.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Nav=require("wicker_land_navigation")
local function pos(x,z)
    return {x=x,z=z,Get=function(p)return p.x,0,p.z end,
        DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end}
end
Vector3=function(x,_,z)return pos(x,z)end
GetTime=function()return 0 end
local here=pos(-6,2)
local actor={GetPosition=function()return here end,GetCurrentPlatform=function()end,
    GetPhysicsRadius=function()return .5 end,HasTag=function()return false end,components={locomotor={}}}
-- Water fills 0<=x<8 below z=18: the direct leg fails, the route goes round.
local shore=function(x,z)return x<0 or x>=8 or z>=18 end
local pass=function()return true end
TheWorld={Map={IsAboveGroundAtPoint=function(_,x,y,z)return shore(x,z) end,IsPassableAtPoint=pass,
    GetPlatformAtPoint=function()end,IsPointNearHole=function()return false end,
    GetTileCenterPoint=function(_,x,y,z)return 4*math.floor(x/4)+2,0,4*math.floor(z/4)+2 end},
    Pathfinder={IsClear=pass}}
local potAt=pos(9.2,2)
local pot={prefab="cookpot",components={},IsValid=pass,GetPosition=function()return potAt end,
    GetPhysicsRadius=function()return .5 end}
local cook={target=pot,action={id="COOK"}}
local touch=Nav.Contact(actor,pot)
assert(touch==1)
local cache,legs={},0
while true do
    local p,refused=Nav.Plan(actor,cook,cache)
    assert(not refused,"the bay has a land route")
    if not p then break end
    assert(math.sqrt(p:DistSq(potAt))>=touch+.1,"a waypoint inside the pot cannot be reached")
    -- WALKTO stops up to .15 short of its point.
    local d=math.sqrt(here:DistSq(p))
    here=d>.15 and pos(p.x+(here.x-p.x)*.15/d,p.z+(here.z-p.z)*.15/d) or p
    legs=legs+1
    assert(legs<12,"loop beside the pot")
end
assert(legs>0 and Nav.Leg(actor,here,potAt),"the native final leg reaches the pot")

-- A pot on the water's edge: the leg to its centre fails footing even from
-- beside it. Every waypoint stays outside its body and the walk settles.
potAt=pos(8.3,2)
here=pos(12,2.4)
cache,legs={},0
while true do
    local p=Nav.Plan(actor,cook,cache)
    if not p then break end
    assert(math.sqrt(p:DistSq(potAt))>=touch+.1,"edge pot: waypoint inside the body")
    local d=math.sqrt(here:DistSq(p))
    here=d>.15 and pos(p.x+(here.x-p.x)*.15/d,p.z+(here.z-p.z)*.15/d) or p
    legs=legs+1
    assert(legs<12,"loop beside the edge pot")
end
assert(math.sqrt(here:DistSq(potAt))<=touch+.15+.5+.01,"settled within the native last step")
print("solid target ok")
