-- The native pathfinder reports clear ground across both hazards.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local time=0
function GetTime() return time end
TUNING={LUNARTHRALL_PLANT_RANGE=12,LUNARTHRALL_PLANT_VINE_ATTACK_RANGE=4}
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local function pos(x,z) return Vector3(x,0,z) end
local function yes() return true end
local function no() return false end
local owner={}
TheWorld={ismastersim=true,components={wicker_survivor=owner},Pathfinder={IsClear=yes},
    Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsPointNearHole=no,GetPlatformAtPoint=function() end,
        GetTileCenterPoint=function(_,x,y,z) return math.floor(x/4)*4+2,0,math.floor(z/4)*4+2 end}}
local hazard=require("wicker_route_hazards")
local shade=require("wicker_brightshade")
local nav=require("wicker_land_navigation")
local route=require("wicker_long_route")
local hooks={}
local function post(name,fn) hooks[name]=fn end
hazard.Register(post)
shade.Register(post)
local function entity(name,id,x,z,components)
    local p=pos(x,z)
    local v={GUID=id,prefab=name,components=components or {},GetPosition=function() return p end,
        HasTag=function(_,tag) return tag==name end,IsValid=yes,IsInLimbo=no,
        ListenForEvent=function(self,event,fn) self[event]=fn;if event=="onremove" then self.remove=fn end end}
    if hooks[name] then hooks[name](v) end
    return v
end

-- All three actions were cancelled at the same point in the farm log.
local here=pos(-195.8,323.3)
local actor={GetPosition=function()return here end,GetCurrentPlatform=function()end,
    HasTag=no,GetPhysicsRadius=function()return .5 end,components={locomotor={}}}
local function walk(dest) return {action={id="WALKTO"},GetActionPoint=function() return dest end} end
local root=entity("lunarthrall_plant",1,-138,334)
local vine=entity("lunarthrall_plant_vine_end",2,-180.5,309.2)
vine.HasTag=function(_,tag) return tag=="lunarthrall_plant_end" end
local garlic=entity("farm_plant_garlic",3,-129.4,344.6,{farmplanttendable={}})
local chest=entity("dragonflychest",4,-178,314,{container={}})
local stock=require("wicker_stock")
local house={retry={}}
assert(hazard.At(-138,347.3) and not hazard.At(-138,347.3,true))
assert(hazard.At(-138,346.85,true) and not hazard.At(-138,346.85,"contact"))
assert(hazard.At(-138,346.6,"contact") and hazard.At(-180.5,314.8,"contact"))
assert(not stock.available(house,garlic) and not stock.available(house,chest))
for _,dest in ipairs({pos(-132.8,326.8),garlic:GetPosition(),chest:GetPosition()}) do
    local leg,why=nav.Plan(actor,walk(dest),{})
    assert(not leg and why:find("unsafe destination",1,true))
end
assert(not nav.Leg(actor,garlic:GetPosition(),here,true),"the way out never leads on through the plant")
do
    local home,edge=here,pos(-138,347.3)
    here=edge
    local function let(id,p) return {action={id=id},GetActionPoint=function() return p end} end
    local leg,why=nav.Plan(actor,let("DROP",edge),{})
    assert(leg==nil and why==nil,"she can let a thing go where she stands")
    leg,why=nav.Plan(actor,let("DROP",pos(-138,342)),{})
    assert(not leg and why,"but not carry it farther in")
    here=home
end
assert(nav.Leg(actor,garlic:GetPosition(),pos(-118,356),true),"can walk out from a newly appearing plant")
local nextLeg=assert(nav.Plan(actor,walk(pos(-112,326.8)),{}))
assert(nav.Leg(actor,here,nextLeg,true),"safe target beyond the danger gets a safe first leg")
root.components.freezable={IsFrozen=yes,IsThawing=no}
root.freeze()
assert(stock.available(house,garlic) and not stock.available(house,chest))
local frozenAt=root:GetPosition()
assert(shade.Near(Vector3(frozenAt.x+5,0,frozenAt.z))==root,"a thawing body strikes everything within 4")
assert(shade.Near(Vector3(frozenAt.x+8,0,frozenAt.z))~=root,"the rest of its zone opens while frozen")
local segment=entity("lunarthrall_plant_vine",7,-178,314)
segment.HasTag=function(_,tag) return tag=="lunarthrall_plant_segment" or tag=="hostile" end
segment.headplant,vine.parentplant=vine,root
root.components.freezable.IsThawing=yes
assert(shade.Frozen(segment) and shade.Frozen(vine))
assert(stock.available(house,garlic) and stock.available(house,chest),"native THAWING is still frozen")
local field=require("wicker_field_safety")
segment.components.combat={target=actor}
actor.components.combat={IsAlly=no}
local other
TheSim={FindEntities=function() return {segment,other} end}
assert(field.SafeAt(actor,chest:GetPosition()),"hostile vine tag cannot override a frozen root")
other=entity("hound",8,-178,314,{combat={}})
other.HasTag=function(_,tag) return tag=="hostile" end
assert(not field.SafeAt(actor,chest:GetPosition()),"unrelated enemies are still dangerous")
other=nil
root.components.freezable.IsFrozen=no
root.unfreeze()
assert(not stock.available(house,garlic) and not stock.available(house,chest),"unfreeze restores danger immediately")
assert(not field.SafeAt(actor,chest:GetPosition()))
assert(nav.Leg(actor,here,garlic:GetPosition(),true,nil,true),"a Brightshade fight can cross the plant radius")
assert(not nav.Leg(actor,here,garlic:GetPosition(),true),"the next ordinary job still avoids it")
-- An ice box 12.2 from a plant that strikes within 12: 230 seeds in it, and
-- she starved. The box may stand there, she may not.
local icebox=entity("icebox",9,-138,346.2,{container={}})
assert(hazard.At(-138,346.2,true) and not hazard.At(-138,346.2,"box"))
assert(stock.available(house,icebox),"a chest beyond the reach of the plant opens from its far side")
local loose=entity("bee",12,-138,346.2,{inventoryitem={}})
assert(not stock.available(house,loose) and stock.available(house,loose,"DOUSE_FIRE"),
    "a watering can reaches from the safe side, ordinary pickup does not")
assert(not stock.available(house,entity("bee",13,-138,345.8,{inventoryitem={}}),"DOUSE_FIRE"))
assert(hazard.At(-138,345.8,"box"),"one within reach stays shut")
do
    local saved=here
    local machine=entity("firesuppressor",14,-138,346.08)
    assert(stock.available(house,machine))
    assert(not stock.available(house,entity("firesuppressor",15,-138,343.62)))
    for _,id in ipairs({"ADDFUEL","ADDWETFUEL","TURNON","TURNOFF"}) do
        here=pos(-138,349)
        local a={target=machine,action={id=id},arrivedist=1.25}
        local leg,why=nav.Plan(actor,a,{})
        assert(not leg and not why and a.wickerBoxSide=="box")
        assert(not nav.ApproachHazard(actor,a,machine:GetPosition()))
        here=pos(-138,346.4)
        assert(nav.ApproachHazard(actor,a,machine:GetPosition()),"reject an unsafe final position")
    end
    here=saved
end
segment.remove()
owner.moveOrder=garlic:GetPosition()
assert(nav.Leg(actor,here,owner.moveOrder,true),"a direct player mark can open its own zone")
owner.moveOrder=nil
assert(not stock.available(house,garlic))
root.remove()
vine.remove()
time=time+1
assert(stock.available(house,garlic) and stock.available(house,chest))

-- Reproduce the grass run through the linked posts north of the field.
local left=entity("fence_electric",5,-188.5,350.5,{electricconnector={fields={}}})
local right=entity("fence_electric",6,-179.5,350.5,{electricconnector={fields={}}})
local field={IsValid=yes}
here=pos(-186.8,341.4)
local grass=pos(-186.9,406.8)
assert(nav.Leg(actor,here,grass,true))
left.components.electricconnector.fields[right]=field
right.components.electricconnector.fields[left]=field
time=time+1
assert(not nav.Leg(actor,here,grass,true))
assert(hazard.At(-184.6,350.3,"contact"),"spring tolerance never weakens a live fence")
assert(hazard.At(-184.6,350.3,nil,true),"a Brightshade fight never ignores a live fence")
assert(not nav.Leg(actor,pos(-186.8,341.4),grass,true,nil,true),"a dodge cannot cross the fence")
assert(nav.Leg(actor,pos(-184.6,350.3),pos(-184.6,344),true))
local dest=walk(grass)
local cache={}
for i=1,10 do
    local p,why=nav.Plan(actor,dest,cache)
    assert(not why)
    if not p then break end
    assert(nav.Leg(actor,here,p,true) and i<10)
    here=p
end
assert(nav.Leg(actor,here,grass,true))
local s=route.NewSearch(pos(-184,324),grass,{cost=function() return 1 end})
assert(s:Step(nil,1000)==1)
for i=2,#s.steps do
    assert(nav.Leg(actor,s.steps[i-1],s.steps[i],true),"long route must not cut a beam between nodes")
end
left.components.electricconnector.fields[right]=nil
right.components.electricconnector.fields[left]=nil
time=time+1
assert(nav.Leg(actor,pos(-186.8,341.4),grass,true),"disconnected posts reopen the crossing")
print("PASS farm crop, chest, irrigation waypoint, thaw, explicit move, electric fence and escape")

-- The native pathfinder does not see a gel blob's contact area.
owner.actor=actor
TheWorld.HasTag=function(_,tag) return tag=="cave" end
here=pos(0,0)
local trap=entity("gelblob",31,5,.4,{combat={},health={IsDead=no}})
trap._contact_radius,trap._uncontact_radius=1.2,1.35
trap.entity={IsVisible=yes}
local nearby={trap}
TheSim.FindEntities=function()return nearby end
time=time+1
assert(not nav.Leg(actor,here,pos(11,0),true),"a detour must not cross the contact radius")
assert(not nav.Leg(actor,pos(11,0),here,true),"same check covers the way back")
assert(nav.Leg(actor,here,pos(0,11),true))
assert(not nav.Leg(actor,pos(4,0),pos(11,0),true),"escape cannot run through the centre")
assert(nav.Leg(actor,pos(4,0),here,true),"step away from a newly discovered hazard")
actor.HasTag=function(_,k) return k=="nogelblob" end
time=time+1
assert(nav.Leg(actor,here,pos(11,0),true))
actor.HasTag=no
trap.entity.IsVisible=no
time=time+1
assert(nav.Leg(actor,here,pos(11,0),true),"do not see hidden spawns")
trap.entity.IsVisible=yes
time=time+1
assert(not nav.Leg(actor,here,pos(11,0),true),"recheck when the native spawn becomes visible")
nearby={}
time=time+1
assert(nav.Leg(actor,here,pos(11,0),true))
print("PASS contact hazard on outbound, detour and return legs")

-- A resumed pick has a different approach than the one that was interrupted.
TheWorld.HasTag=no
TUNING.EYEPLANT_ATTACK_DIST,TUNING.EYEPLANT_STOPATTACK_DIST=2.5,4
local function eye(id,x,z)
    local v=entity("eyeplant",id,x,z,{combat={},health={IsDead=no}})
    v.entity={IsVisible=yes}
    nearby[#nearby+1]=v
    return v
end
local one=eye(50,0,0)
time=time+1
here=pos(-8,3.13)
assert(nav.Leg(actor,here,pos(8,3.13),true),"allow nearby work on a clear route")
assert(not nav.Leg(actor,pos(-8,2.47),pos(8,2.47),true),"safe endpoints can hide a crossing")
assert(nav.Leg(actor,pos(0,2.46),here,true),"allow a step out after interruption")
here=pos(-8,0)
local pick=walk(pos(8,0))
pick.action.id="PICK"
local waypoint,blocked=nav.Plan(actor,pick,{})
assert(waypoint and not blocked and nav.Leg(actor,here,waypoint,true),"route a resumed harvest around the plant")
local two=eye(51,7,0)
time=time+1
assert(not nav.Leg(actor,pos(1,0),pos(12,0),true),"escaping one eye must not cross another")
two.components.health.IsDead=yes
time=time+1
assert(nav.Leg(actor,pos(1,0),pos(12,0),true))
actor.HasTag=function(_,tag) return tag=="plantkin" end
time=time+1
assert(nav.Leg(actor,here,pos(8,0),true))
actor.HasTag=no
time=time+1
assert(not nav.Leg(actor,here,pos(8,0),true))
one.entity.IsVisible=no
time=time+1
assert(nav.Leg(actor,here,pos(8,0),true))

-- The eyeplants leave room on both sides of the player, but the first
-- whole-tile centres are inside the contact rings. The exit is around a bend.
nearby={}
for i=-2,2 do
    eye(70+i,4*i,3.6)
    eye(80+i,4*i,-3.6)
end
time=time+1
here=pos(0,0)
local goal=pos(14,9)
local supply=walk(goal)
local routeCache={}
assert(not nav.Leg(actor,here,goal,true))
for i=1,10 do
    local p,why=nav.Plan(actor,supply,routeCache,true)
    assert(not why,"a safe narrow exit between rooted hazards must remain usable")
    if not p then break end
    assert(nav.Leg(actor,here,p,true) and i<10)
    here=p
end
assert(nav.Leg(actor,here,goal,true))
here=pos(0,0)
eye(99,4,0)
time=time+1
local p=nav.Plan(actor,supply,routeCache,true)
assert(not p or nav.Leg(actor,here,p,true),"a new eye closes the saved leg")
print("PASS safe exit around a bend between contact hazards")

-- The shadow prefab is created at the origin before Quaker places it.
do
    local late,woke
    TheWorld.HasTag=function(_,tag) return tag=="cave" end
    TheWorld.components.wicker_shard_travel={trip={kind="bulbs"}}
    here=pos(40,51)
    local q=pos(0,0)
    local shadow={IsValid=yes,GetPosition=function() return q end,
        DoTaskInTime=function(_,_,fn) late=fn end,
        ListenForEvent=function(self,_,fn) self.remove=fn end}
    actor.IsValid=yes
    actor.PushEvent=function(_,name) woke=name end
    hooks.warningshadow(shadow)
    assert(not woke)
    q=pos(41,51)
    late(shadow)
    assert(woke=="wicker_falling_debris" and hazard.Debris(actor))
    assert(not nav.Leg(actor,pos(35,51),pos(48,51),true))
    assert(nav.Leg(actor,here,pos(36,51),true),"walk out of an active impact zone")
    shadow.remove(shadow)
    assert(not hazard.Debris(actor) and nav.Leg(actor,pos(35,51),pos(48,51),true))
    print("PASS cave warning position after placement and expiry without a blocked tile")

    -- A blob that comes up under her is stepped off at once.
    here=pos(0,0)
    time=time+1
    local blob=entity("gelblob",77,.3,.2,{health={IsDead=no}})
    local hidden=true
    blob.entity={IsVisible=function() return not hidden end}
    blob._suspend_radius,blob._contact_radius,blob._uncontact_radius=.5,1.2,1.35
    local listen
    blob.ListenForEvent=function(_,name,fn) assert(name=="newstate");listen=fn end
    TheWorld.ismastersim=true
    hooks.gelblob(blob)
    TheSim.FindEntities=function(_,x,_,z,r)
        return blob:GetPosition():DistSq(pos(x,z))<=r*r and {blob} or {}
    end
    assert(not hazard.Underfoot(actor),"nobody sees it before it shows")
    hidden,woke=false,nil
    listen(blob,{statename="idle"})
    assert(not woke)
    listen(blob,{statename="spawn"})
    assert(woke=="wicker_falling_debris" and hazard.Underfoot(actor) and hazard.Debris(actor))
    assert(#hazard.StepClear(actor)==1)
    here=pos(2.5,0)
    assert(not hazard.Underfoot(actor) and not hazard.Debris(actor),"its rim only slows her")
    TheWorld.HasTag=no
    here=pos(0,0)
    assert(not hazard.Debris(actor))
    print("PASS stepping off a gel blob that comes up underfoot")
end
