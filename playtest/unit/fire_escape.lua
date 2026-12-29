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
TheWorld.components.wicker_survivor.commitment={moonStep="loot"}
assert(S.Danger(actor,h)=="boss_transition","keep the loot slots free before the orb binds")
TheWorld.components.wicker_survivor.commitment=nil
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
EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands",HEAD="head",BODY="body"}
require("wicker_combat_gear").Cane=function() end
-- Paths ending at a dead end (no second exit) are no planned leg. In the
-- flames she still runs out of them.
TheWorld.Pathfinder.IsClear=function(_,x,_,z)return x==here.x and z==here.z end
local acted,reason,_,signal=S.Emergency(h,"fire")
assert(acted and leg.wickerStep=="RETREAT_BREAKOUT" and leg.point:Dist(tree:GetPosition())>here:Dist(tree:GetPosition()))
-- The pathfinder accepts a straight line, but the final WALKTO also
-- checks every step for solid footing and walls, including the shoreline.
do
    local nav=require("wicker_land_navigation")
    local rejected=leg.point
    local function executable(a)
        a.GetActionPoint=function(self) return self.point end
        local _,why=nav.Plan(actor,a)
        return why==nil
    end
    local map=TheWorld.Map
    map.GetTileCenterPoint=yes
    map.IsAboveGroundAtPoint=function(_,x,_,z)
        return (x-rejected.x)^2+(z-rejected.z)^2>.5
    end
    assert(not executable(leg))
    assert(S.Emergency(h,"fire") and leg.wickerStep=="RETREAT_BREAKOUT"
        and leg.point:Dist(rejected)>.5 and executable(leg),"change direction before submitting a blocked escape")
    local previous=leg.point
    require("wicker_retreat").Result(h,leg,false,nav.NoRoute)
    assert(S.Emergency(h,"fire") and leg.point:Dist(previous)>.1 and executable(leg),
        "an actual refusal should retire that exit, not all fire exits")
    TheWorld.Pathfinder.IsClear=function(_,x,_,z,u,_,w)
        return x==here.x and z==here.z and (u-x)^2+(w-z)^2<4
    end
    assert(S.Emergency(h,"fire") and leg.point:Dist(here)<2 and executable(leg),
        "use a short exit if there is no long straight route")
    TheWorld.Pathfinder.IsClear=no
    leg=nil
    assert(not S.Emergency(h,"fire") and not leg,"do not dispatch a known impossible action")
    map.IsAboveGroundAtPoint,map.GetTileCenterPoint=nil,nil
end
-- A narrow sand ring permits two short lateral legs but no long exit.
actor.IsValid=yes
actor.HasTag=function(_,tag)return tag=="player" end
local lion=item("antlion",4,0,{epic=true,_combat=true})
lion.components.health={IsDead=no}
lion.components.combat={target=actor}
tree.components.propagator.spreading=false
houseFire.components.propagator.spreading=false
local ember=item("evergreen",0,-1,{fire=true},{spreading=true,damages=true,propagaterange=4,damagerange=1.6,heatoutput=5})
TheWorld.Pathfinder.IsClear=function(_,x,_,z,tx,_,tz)
    return math.abs(tx)<.1 and tz>z and tz-z<2.4
end
assert(S.Emergency(h,"fire") and leg.point.z>2 and leg.validfn(),"short exit with a second safe step")
lion.prefab="bearger"
assert(S.Emergency(h,"fire") and leg.wickerStep=="RETREAT_BREAKOUT","burning beside a giant, she still leaves the flames")
table.remove(entities)
table.remove(entities)
tree.components.propagator.spreading=true
houseFire.components.propagator.spreading=true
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
-- At four units this guard is within the contact envelope. The
-- distant-only case is covered by the same-world priority fixture.
health.GetPercentWithPenalty=function() return 1 end
guard.components.combat={target=actor,GetAttackRange=function()return 3 end}
do
    local vine=item("lunarthrall_plant_vine_end",5,0,{_combat=true},nil)
    vine.components.combat={target=actor}
    local danger,foe=S.Danger(actor)
    assert(danger=="pursuit" and foe==guard,"a closer vine does not hide an independent pursuer")
    guard.components.combat.target=nil
    danger,foe=S.Danger(actor)
    assert(danger=="brightshade" and foe==vine,"a pursuing vine has the same task as its body")
    local shade=require("wicker_brightshade")
    local near=shade.Near
    shade.Near=function() return vine end
    assert(S.Danger(actor,nil,nil,true)=="brightshade","contact must interrupt even a pending transfer")
    shade.Near=near
    guard.components.combat.target=actor
    vine.components.combat.target=nil
    table.remove(entities)
end
assert(S.Danger(actor)=="pursuit","a targeting creature is a chase at first")
t=t+20
assert(S.Danger(actor)=="pursuit")
t=t+11
assert(not S.Danger(actor),"no hit and no approach for 30 s is a stalemate")
local oldprefab,oldsg=guard.prefab,guard.sg
guard.prefab="eyeofterror"
guard.sg={currentstate={name="taunt"}}
local pursuit=require("wicker_pursuit")
assert(not pursuit.Active(actor,guard))
guard.sg.currentstate.name="flyback"
assert(pursuit.Active(actor,guard),"same Eye coming back on the next night is a fresh pursuit")
guard.prefab,guard.sg=oldprefab,oldsg
t=t+31
assert(not pursuit.Active(actor,guard))
actor.components.combat={IsAlly=no}
actor.events.attacked(nil,{attacker=guard})
assert(S.Danger(actor)=="pursuit","a landed hit restores the chase at once")
t=t+31
assert(not S.Danger(actor))
guard.GetPosition=function() return Vector3(4,0,0) end
assert(S.Danger(actor)=="pursuit","closing in restores the chase")
print("PASS a pursuer that neither hits nor closes in for 30 s stops pinning her")

-- Drive the real brain after a stale, still-targeting attacker. No second
-- combat lookup may turn that same stalemate back into an emergency.
actor._wickerPursuitWatch,actor._wickerPursuer,actor._wickerLastAttacker=nil,nil,nil
local function noop() end
package.loaded.cooking={}
package.loaded.wicker_raid={Observe=noop}
for _,name in ipairs({"work_travel","pig_presence","equipped_light","resources","bulb_expedition","trade","farm","housework","worker_dispatch","books","book_harvest","dragonpie","gear_repair","walking_cane","season_gear","timber","flingomatic"}) do
    package.loaded['wicker_'..name]=setmetatable({},{__index=function() return noop end})
end
local selected
S.LightSupply=function() return 100,1 end
S.NightWindow=function() return 300,0 end
S.PreparationReason=noop
S.ObserveSanity=noop
S.HoldNightLight=noop
S.HoldShelter=noop
S.ObserveForage=noop
require("wicker_meals").NeedsFood=noop
require("wicker_retreat").Observe=noop
TheWorld.state.season="autumn"
TheWorld.components.wicker_experience={Predict=function(_,_,_,default) return default end}
actor.components.hunger={current=100,GetPercent=function() return 1 end}
actor.components.moisture={GetMoisture=function()return 0 end}
actor.components.sanity={current=100}
actor.components.temperature.GetCurrent=function()return 30 end
actor.components.inventory.ForEachItem=noop
actor.GetBufferedAction=noop
function h:observe()return {speed=6,homeDistance=0,foodSeconds=400,counts={}} end
local Brain=require("wicker_brain")
local m=require("wicker_task_state").new(GetTime,noop)
local b=setmetatable({actor=actor,house=h,machine=m,Home=noop,UpdateStep=noop},Brain)
local stop={}
function m:Consider(o) selected=o.id;error(stop) end
for _,elapsed in ipairs({0,20,31,65,66}) do
    t=200+elapsed
    if elapsed==66 then actor.events.attacked(nil,{attacker=guard}) end
    selected=nil
    local ok,msg=pcall(b.Step,b)
    if not ok and msg~=stop then error(msg) end
    local chasing=elapsed<30 or elapsed==66
    assert((b.observation.danger=="pursuit")==chasing and (selected=="survive_pursuit")==chasing,
        "the planner must respect the pursuit watch at "..elapsed)
end
print("PASS stale pursuit stays cleared through planning until a fresh hit")
