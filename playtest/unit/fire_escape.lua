-- Vanilla DoFireDamage sets takingfiredamage and dispatches firedamage, whereas
-- a normal hearth heater only changes temperature. Exercise both observations.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p)return p.x,p.y,p.z end,
        DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q)return math.sqrt(p:DistSq(q)) end}
end
local t=0
function GetTime()return t end
TUNING={TOTAL_DAY_TIME=480,HOUND_TARGET_DIST=20,SPRING_FIRE_RANGE_MOD=1.25}
ACTIONS={WALKTO={id="WALKTO"}}
function BufferedAction(_,_,action,_,point) return {action=action,point=point} end
local S=require("wicker_survival")
local here=Vector3(0,0,0)
local warmth=true
local actor={events={},components={},sg={HasStateTag=no},HasTag=no,IsInLight=yes}
function actor:ListenForEvent(name,fn)self.events[name]=fn end
function actor:GetPosition()return here end
function actor:GetDistanceSqToInst(v)return here:DistSq(v:GetPosition()) end
actor.Transform={GetWorldPosition=function()return here:Get() end}
actor.components.health={GetFireDamageScale=function(self)return self.scale or 1 end,IsInvincible=no,IsDead=no}
actor.components.temperature={IsFreezing=function()return warmth end,IsOverheating=no}
actor.components.playercontroller={IsEnabled=yes,IsBusy=no}
actor.components.inventory={equipslots={}}
actor.components.locomotor={GetRunSpeed=function()return 6 end}
local entities={}
local function item(name,x,z,tags,prop)
    local v={prefab=name,tags=tags,components={propagator=prop},IsValid=yes}
    function v:HasTag(tag)return self.tags[tag] end
    function v:GetPosition()return Vector3(x,0,z) end
    entities[#entities+1]=v
    return v
end
local camp=item("firepit",2,0,{fire=true,structure=true},nil)
local tree=item("evergreen",-1,0,{fire=true},{spreading=false,damages=true,propagaterange=6,damagerange=3,heatoutput=5})
local fx=item("deer_fire_circle",3,1,{FX=true,NOCLICK=true},{spreading=false,damages=true,propagaterange=2,damagerange=4,heatoutput=5})
TheWorld={components={wicker_survivor={}},state={time=0,cycles=0,isspring=true},
    Map={IsPassableAtPoint=yes,IsPointNearHole=no},Pathfinder={IsClear=yes}}
TheSim={GetLightAtPoint=function()return 1 end,FindEntities=function(_,x,y,z,r,must,omit,any)
    local found={}
    for _,v in ipairs(entities) do
        local ok=true
        for _,tag in ipairs(omit or {}) do if v:HasTag(tag) then ok=false end end
        for _,tag in ipairs(must or {}) do if not v:HasTag(tag) then ok=false end end
        if any then
            local has=false
            for _,tag in ipairs(any) do if v:HasTag(tag) then has=true end end
            ok=ok and has
        end
        if ok and v:GetPosition():Dist(Vector3(x,0,z))<=r then found[#found+1]=v end
    end
    return found
end}
local leg
local h={actor=actor,submit=function(a)leg=a end}
assert(S.Danger(actor)=="cold","a heater can warm a freezing player without dealing fire damage")
warmth=false
assert(not S.Danger(actor),"a burning campfire is no reason to flee")
tree.components.propagator.spreading=true
fx.components.propagator.spreading=true
local health=actor.components.health
health.takingfiredamage=true;health.scale=0
assert(not S.Danger(actor),"native fire immunity suppresses fire damage")
health.scale=1
assert(S.Danger(actor)=="fire")
assert(S.Emergency(h,"fire"))
assert(leg.wickerStep=="RETREAT_FIRE" and leg.point:Dist(tree:GetPosition())>=3.75)
assert(leg.point:Dist(fx:GetPosition())>=2.5,"escape must account for an unclickable fire circle")
assert(leg.validfn())
-- A newly ignited building blocks the destination mid-walk; promptly replan.
local q=leg.point
local houseFire=item("treasurechest",q.x,q.z,{fire=true,structure=true},
    {spreading=true,damages=true,propagaterange=6,damagerange=3,heatoutput=5})
t=1
assert(not leg.validfn())
assert(S.Emergency(h,"fire") and leg.point:DistSq(q)>1)
local arrival=leg.point
-- Paths ending at a dead end (no second exit) must not be issued.
TheWorld.Pathfinder.IsClear=function(_,x,_,z)return x==here.x and z==here.z end
local acted,reason,_,signal=S.Emergency(h,"fire")
assert(not acted and signal=="retreat" and reason:find("route"))
TheWorld.Pathfinder.IsClear=yes
here=arrival
acted,reason,_,signal=S.Emergency(h,"fire")
assert(not acted and reason:find("clear of external flames"),"no extra leg once clear of a damaging source")
-- A burning tree can light the actor while every exit is dark. Equip the lamp
-- before stepping out or sprint far enough to escape within the Grue countdown.
here=Vector3(0,0,0)
TheWorld.state.isnight=true
TheSim.GetLightAtPoint=function()return 0 end
local torch={prefab="torch",components={equippable={IsEquipped=no},fueled={
    IsEmpty=no,currentfuel=25,rate=1,rate_modifiers={Get=function()return 1 end}}}}
function actor.components.inventory:FindItems(fn)return fn(torch) and {torch} or {} end
function h:inventoryAction(v)assert(v==torch);self.lit=true;return true end
assert(S.Emergency(h,"fire") and h.lit)
actor.components.inventory.FindItems=function()return {} end
assert(S.Emergency(h,"fire") and leg.wickerRetreat.darkUntil>t)
actor.IsInLight=no
actor.components.grue={nextHitTime=.5}
acted,reason=S.Emergency(h,"fire")
assert(not acted and reason:find("route"))
TheWorld.state.isnight=false
health.takingfiredamage=false
actor.events.firedamage(actor)
assert(S.Danger(actor)=="fire","an instant native fire hit between planner ticks is observed")
t=2
assert(not S.Danger(actor))
entities={}
here=Vector3(0,0,0)
TheSim.GetLightAtPoint=function()return 1 end
actor.IsInLight=yes
for i=0,3 do
    local angle=i*math.pi/2
    item("evergreen",math.cos(angle)*2,math.sin(angle)*2,{fire=true},
        {spreading=true,damages=true,propagaterange=6,damagerange=4,heatoutput=5})
end
assert(S.Emergency(h,"fire") and leg.wickerRetreat.leavingFlames and leg.validfn(),
    "run out of overlapping fires even when every initial direction approaches a burning tree")
for _,v in ipairs(entities) do assert(leg.point:Dist(v:GetPosition())>5) end
print("PASS safe hearth warmth, actual fire damage, immunity, spring damage radius, FX fire, fire spreading mid-route, dead end and recovery")

-- A creature that keeps her targeted from behind a wall never closes in or
-- hits. After half a minute it stops pinning her in the escape routine.
entities={}
health.takingfiredamage=false
actor._wickerFireHit=nil
t=100
local guard=item("pigguard",8,0,{_combat=true},nil)
guard.components.combat={target=actor}
assert(S.Danger(actor)=="pursuit","a targeting creature is a chase at first")
t=t+20
assert(S.Danger(actor)=="pursuit")
t=t+11
assert(not S.Danger(actor),"no hit and no approach for 30 s is a stalemate")
actor.components.combat={IsAlly=no}
actor.events.attacked(nil,{attacker=guard})
assert(S.Danger(actor)=="pursuit","a landed hit restores the chase at once")
t=t+31
assert(not S.Danger(actor))
guard.GetPosition=function() return Vector3(4,0,0) end
assert(S.Danger(actor)=="pursuit","closing in restores the chase")
print("PASS a pursuer that neither hits nor closes in for 30 s stops pinning her")
