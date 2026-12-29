-- Live case spring day 183: a wild lureplant's eyeplants covered the firepit,
-- every ADDFUEL was refused as a contact hazard and she froze beside it.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local function yes() return true end
local function no() return false end
local now=1
function GetTime() return now end
TUNING={EYEPLANT_ATTACK_DIST=2.5,EYEPLANT_STOPATTACK_DIST=4,EYEPLANT_HEALTH=30,EYEPLANT_DAMAGE=20}
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
FRAMES=1/30
ACTIONS={ATTACK="attack",EQUIP="equip"}
local owner={}
TheWorld={components={wicker_survivor=owner},HasTag=no}
local world={}
local function thing(prefab,x,z,tags)
    local v={prefab=prefab,tags=tags or {},components={health={IsDead=function(s) return s.dead end},combat={}}}
    v.entity={IsVisible=yes}
    v.IsValid,v.IsInLimbo=yes,no
    function v:HasTag(t) return self.tags[t]==true end
    function v:GetPosition() return Vector3(x,0,z) end
    function v:GetPhysicsRadius() return prefab=="lureplant" and .7 or .1 end
    world[#world+1]=v
    return v
end
local plants={}
TheSim={FindEntities=function(_,x,_,z,r,must,_,any)
    local out={}
    for _,v in ipairs(world) do
        local want=(must or any)[1]
        if v.prefab==want and v:GetPosition():DistSq(Vector3(x,0,z))<=r*r then out[#out+1]=v end
    end
    return out
end}
local fightLight=true
package.loaded.wicker_dark={Unsafe=no,FightLight=function() return fightLight end}
package.loaded.wicker_keepout={Contains=no}
package.loaded.wicker_brightshade={Revision=function() return 0 end,VisitActive=function() end}
package.loaded.wicker_combat_movement={Wait=function() end,Equip=yes,SameSwing=require("wicker_combat_movement").SameSwing}
package.loaded.wicker_home_range={StorageRadius=28,Contains=function(home,p,r) return home:Dist(p)<=r end}
local sword,helmet={},{components={equippable={IsEquipped=yes}}}
local armor={head={item=helmet,n=16}}
package.loaded.wicker_combat_gear={Items=function() return {sword} end,Melee=yes,
    Weapon=function() return {weapon=sword,damage=68} end,ArmorBySlot=function() return armor end}
local Hazard=require("wicker_route_hazards")
package.loaded.wicker_land_navigation={Leg=function(_,a,b,walls,_,fight)
    return walls and not Hazard.Crossing(a.x,a.z,b.x,b.z,nil,fight)
end}
local at,health,cooldown=Vector3(0,0,0),1,false
local actor={HasTag=no,GetPhysicsRadius=function() return .5 end,GetPosition=function() return at end,
    components={health={GetPercent=function() return health end,IsDead=no},hunger={GetPercent=yes and function() return 1 end},
        temperature={IsFreezing=no,IsOverheating=no},combat={attackrange=2,InCooldown=function() return cooldown end,GetWeapon=function() return sword end}}}
owner.actor=actor
local home=Vector3(5,0,0)
local action
local h={actor=actor,currentHome=function() return home end,submit=function(a) action=a end}
function BufferedAction(_,v,kind) return {target=v,action=kind} end
local Fight=require("wicker_combat_lureplant")
local function seen() return Fight.AtHome(h,home,TheSim:FindEntities(at.x,0,at.z,20,{"lureplant"})) end

local bulb=thing("lureplant",10,0)
local near,cover,side=thing("eyeplant",5,0),thing("eyeplant",8,1),thing("eyeplant",10,8)
for _,v in ipairs({near,cover,side}) do v.minionlord=bulb end
assert(Hazard.At(5,0)=="contact hazard" and not Hazard.At(5,0,nil,"contact hazard"),"only this fight may enter their reach")
assert(Hazard.At(5,0,nil,true)=="contact hazard","the Brightshade fight gains nothing here")
assert(Hazard.Crossing(4,0,6,0) and not Hazard.Crossing(4,0,6,0,nil,"contact hazard"))
assert(seen()==bulb)
assert(Fight.Work(h,bulb) and action.target==near and action.wickerStep=="LURE_EYE" and action.validfn(action))
do
    local state=TheWorld.state
    TheWorld.state={wetness=100}
    actor.components.moisture={GetSegs=function() return 4 end}
    sword.GetIsWet,sword.HasTag=yes,no
    assert(not action.validfn(action) and not seen(),"never feed the bulb a slippery weapon")
    sword.HasTag=function(_,tag) return tag=="stickygrip" end
    assert(seen()==bulb,"sticky grip prevents the native slip")
    sword.HasTag=no
    sword.GetIsWet=no
    assert(seen()==bulb and action.validfn(action),"a dry weapon is safe in rain")
    sword.GetIsWet=yes
    actor.components.moisture.GetSegs=function() return 3 end
    assert(seen()==bulb,"below the native drop threshold")
    actor.components.moisture,TheWorld.state=nil,state
end
near.components.health.dead=true
assert(not action.validfn(action),"a fallen eyeplant is not swung at again")
at=Vector3(5,0,0)
assert(Fight.Work(h,bulb) and action.target==cover,"cut the one that covers the way in")
cover.components.health.dead=true
assert(Fight.Work(h,bulb) and action.target==bulb and action.wickerStep=="LURE_BULB","the far eyeplant falls with its bulb")
action.wickerCombat.onConfirmed()
cooldown=true
local ok,_,_,signal=Fight.Work(h,bulb)
assert(not ok and signal=="combat_cooldown")
cooldown=false
actor.sg={statemem={attacktarget=bulb},HasStateTag=function(_,tag) return tag=="attack" end}
local before=action
local sent,_,_,pending=Fight.Work(h,bulb)
assert(not sent and pending=="combat_cooldown" and before==action,"wait for the same target's attack tag")
actor.sg.statemem.attacktarget=near
assert(Fight.Work(h,bulb) and action~=before,"changing targets does not have to wait")
actor.sg=nil
-- Bites are only worth taking in armor and in good health.
armor={}
assert(not seen())
side.components.health.dead=true
assert(seen()==bulb,"a dormant bulb needs no armor")
health=.4
assert(not action.validfn(action) and not seen())
health=1
bulb.tags.planted=true
assert(not seen(),"leave a bulb the player planted")
bulb.tags.planted=nil
owner.playerOrder={}
assert(not seen(),"orders come first")
owner.playerOrder=nil
home=Vector3(60,0,0)
assert(not seen(),"wild bulbs away from home are not hers to clear")
-- SV1: the bulb outside her reach, its garden inside it.
home=Vector3(-40,0,0)
assert(not seen(),"dormant at 50 it does no harm")
side.components.health.dead=false
side.minionlord=nil
assert(not seen())
side.minionlord=bulb
armor={head={item=helmet,n=16}}
do local was=side.GetPosition
    side.GetPosition=function() return Vector3(7,0,0) end
    assert(seen()==bulb,"an eye 47 from the hearth makes the bulb hers")
    side.GetPosition=was end
side.components.health.dead=true
armor={}
home=Vector3(5,0,0)
now=20
h.lureFight={root=bulb,progress=1,last=19}
assert(not Fight.Work(h,bulb) and not seen(),"stop after fourteen seconds without a hit")
now=90
assert(seen()==bulb)
do
    -- Bitten below half health: walk out of their reach, never swing.
    local plain=BufferedAction
    BufferedAction=function(_,v,kind,_,pt) return {target=v,action=kind,pt=pt} end
    local was,where=health,at
    health,at,action=.4,near:GetPosition()+Vector3(-1,0,0),nil
    for _,v in ipairs({near,cover,side}) do v.components.health.dead=false end
    assert(Fight.Leave(h,near) and action.wickerStep=="LEAVE_EYEPLANTS" and not action.target)
    for _,v in ipairs({near,cover,side}) do
        assert(action.pt:Dist(v:GetPosition())>TUNING.EYEPLANT_STOPATTACK_DIST,"she stops outside every reach")
    end
    assert(not Fight.Leave(h,bulb),"only for eyeplants")
    -- Two ways out of the same reach: the one that leads home.
    cover.components.health.dead,side.components.health.dead=true,true
    at=near:GetPosition()+Vector3(-.5,0,0)
    home=Vector3(60,0,0)
    assert(Fight.Leave(h,near) and action.pt.x>9,"past the eye when home is behind it")
    home=Vector3(-60,0,0)
    assert(Fight.Leave(h,near) and action.pt.x<1)
    home=Vector3(5,0,0)
    BufferedAction,health,at=plain,was,where
end
do
    -- Spring D195. The gate is outside the yard. A scouting walk can
    -- observe a garden without volunteering to clear it.
    home,at,health,now=Vector3(70,0,0),Vector3(0,0,0),1,100
    h.lureFight,h.lureRetry=nil,nil
    armor={head={item=helmet,n=16}}
    near.components.health.dead=false
    local reason,root=Hazard.Crossing(0,0,70,0)
    assert(reason=="contact hazard" and root==bulb and not seen())
    at,now=Vector3(0,0,35),110
    assert(Hazard.Crossing(0,0,70,0),"a detour must not forget the gate")
    at,now=Vector3(0,0,0),111
    Fight.Blocked(h,home,root)
    bulb.tags.planted=true
    assert(not seen(),"even an obstructing planted bulb is protected")
    bulb.tags.planted=nil
    fightLight=false
    assert(not seen())
    fightLight=true
    assert(seen()==bulb and Fight.Work(h,bulb) and action.target==near)
    now=130
    assert(not seen(),"a stale homeward leg is not a clearing order")
    at,now=Vector3(0,0,35),131
    near.components.health.dead=true
    assert(not Hazard.Crossing(0,0,70,0),"death opens the route immediately")
end
do
    -- The end of a long waypoint can be bitten by an unseen eye.
    now,at=200,Vector3(0,0,0)
    local eye=thing("eyeplant",Hazard.LOOKAHEAD+1.2,0)
    eye.minionlord=bulb
    assert(Hazard.Crossing(0,0,Hazard.LOOKAHEAD,0)=="contact hazard")
    owner.moveOrder={x=Hazard.LOOKAHEAD,z=0}
    assert(not Hazard.Crossing(0,0,Hazard.LOOKAHEAD,0),"leave explicit marks inside a zone under player control")
end
print("PASS clears a wild lureplant at home, eyeplants in the way first")
