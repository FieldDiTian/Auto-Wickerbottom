-- The native pathfinder reports clear ground across both hazards.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local time=0
function GetTime() return time end
TUNING={LUNARTHRALL_PLANT_RANGE=12,LUNARTHRALL_PLANT_VINE_ATTACK_RANGE=4}
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p) return p.x,0,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end}
end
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
assert(nav.Leg(actor,garlic:GetPosition(),here,true),"can escape a newly appearing plant")
local nextLeg=assert(nav.Plan(actor,walk(pos(-112,326.8)),{}))
assert(nav.Leg(actor,here,nextLeg,true),"safe target beyond the danger gets a safe first leg")
root.components.freezable={IsFrozen=yes,IsThawing=no}
root.freeze()
assert(stock.available(house,garlic) and not stock.available(house,chest))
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
