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

-- The target lies just beyond the electric fence's margin. The walk must
-- end on this side, then the native pour can reach the smoking item.
do
    package.path=os.getenv("DST_SCRIPTS").."/?.lua;"..package.path
    require("vector3")
    local hazard=require("wicker_route_hazards")
    local hooks={}
    TheWorld.ismastersim=true
    GetTime=function()return 12 end
    hazard.Register(function(name,fn)hooks[name]=fn end)
    local function post(id,z)
        local v={GUID=id,GetPosition=function()return Vector3(-128.5,0,z) end,IsValid=pass,
            ListenForEvent=function()end,components={electricconnector={fields={}}}}
        hooks.fence_electric(v)
        return v
    end
    local a,b=post(1,-4.5),post(2,.5)
    a.components.electricconnector.fields[b]={IsValid=pass}
    local at=Vector3(-127.221,0,-2.025)
    local bee={IsValid=pass,GetPhysicsRadius=function()return .5 end,components={},
        GetPosition=function()return at end}
    local pour={action={id="POUR_WATER",extra_arrive_dist=function()return 1.5 end},
        target=bee,wickerStep="DOUSE_FIRE"}
    -- The target lies .852 from the wire. SMOTHER
    -- can reach it from the near side without the watering can's bonus.
    local spot=Vector3(-129.352,0,-2.025)
    local pouch={prefab="redpouch_yoth",IsValid=pass,GetPhysicsRadius=function()return .5 end,
        GetPosition=function()return spot end,components={inventoryitem={GetGrandOwner=function() end}}}
    local smother={action={id="SMOTHER"},target=pouch,wickerStep="SMOTHER_SMOKE"}
    local stock=require("wicker_stock")
    local h={retry={}}
    assert(not stock.available(h,pouch) and stock.available(h,pouch,smother.wickerStep))
    here=Vector3(-132,0,-2.025)
    local leg,err=Nav.Plan(actor,smother,{})
    assert(not leg and not err and not Nav.ApproachHazard(actor,smother,spot))
    here=Vector3(-125,0,-2.025)
    assert(Nav.ApproachHazard(actor,smother,spot)=="electric fence","no crossing to the far side")
    h.retry[pouch]=20
    assert(not stock.available(h,pouch,smother.wickerStep),"retain native route failure backoff")
    here=Vector3(-132,0,-4.04)
    assert(not hazard.At(at.x,at.z) and hazard.Crossing(here.x,here.z,at.x,at.z)=="electric fence")
    local stand=assert(Nav.Plan(actor,pour,{}))
    assert(stand.x<-129.75 and Nav.Leg(actor,here,stand,true))
    here=stand
    local walk,why=Nav.Plan(actor,pour,{})
    assert(not walk and not why and not Nav.ApproachHazard(actor,pour,at))
    here=Vector3(-129.6,0,-2.8)
    assert(not Nav.ApproachHazard(actor,pour,at),"already within native range, no additional step")
    here=Vector3(-132,0,-2.025)
    at=Vector3(-126,0,-2.025)
    assert(Nav.ApproachHazard(actor,pour,at)=="electric fence","a moving target still cannot lead her across")
end
