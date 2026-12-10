package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p) return p.x,p.y,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt(p:DistSq(q)) end}
end
local lit,barrier=true,nil
local t=0
function GetTime() return t end
TUNING={FROG_TARGET_DIST=4,LUNARFROG_TARGET_DIST=4,SPRING_COMBAT_MOD=1.5,HOUND_TARGET_DIST=20,TOTAL_DAY_TIME=480}
function SpringCombatMod(r) return TheWorld.state.isspring and r*TUNING.SPRING_COMBAT_MOD or r end
TheWorld={state={cycles=0,time=0},components={wicker_survivor={}},
    Map={IsPassableAtPoint=yes,IsPointNearHole=no},Pathfinder={IsClear=function(_,x,y,z,tx,ty,tz,caps)
        return not barrier or caps.ignorewalls or (x-barrier)*(tx-barrier)>0
    end}}
local position=Vector3(0,0,0)
local animals={}
local actor={GetPosition=function() return position end,components={inventory={equipslots={}},
    locomotor={GetRunSpeed=function() return 6 end}}}
local function ent(id,x,z)
    local v={GUID=#animals+1,prefab=id,pos=Vector3(x,0,z),
        components={combat={CalcHitRangeSq=function() return 4 end},inventoryitem={IsHeld=no}}}
    v.components.health={IsDead=function() return v.dead end}
    v.components.sleeper={IsAsleep=function() return v.asleep end}
    v.components.freezable={IsFrozen=function() return v.frozen end}
    function v:IsValid() return not self.removed end
    v.IsAsleep=no
    function v:GetPosition() return self.pos end
    function v:HasTag(tag) return tag==self.prefab or tag=="_combat" or tag=="hostile" or self.prefab=="lunarfrog" and tag=="frog" end
    animals[#animals+1]=v
    return v
end
TheSim={FindEntities=function(_,x,y,z,r,must,exclude,one)
    local found={}
    for _,v in ipairs(animals) do
        if v:IsValid() and (v.pos.x-x)^2+(v.pos.z-z)^2<=r*r then found[#found+1]=v end
    end
    return found
end,GetLightAtPoint=function() return lit and 1 or 0 end}
ACTIONS={WALKTO={id="WALKTO"}}
function BufferedAction(a,target,action,inv,p) return {action=action,p=p} end
local Pond=require("wicker_pond_threat")
local R=require("wicker_retreat")
local action
local h={actor=actor,submit=function(a) assert(a.action==ACTIONS.WALKTO);action=a end}
local function observe()
    t=t+1
    return Pond.Observe(actor)
end
local frog=ent("frog",7,0)
local m=ent("mosquito",-18,4)
assert(observe() and not frog.components.combat.target and not m.components.combat.target)
assert(R.PondEscape(h,nil) and action.wickerStep=="RETREAT_POND")
assert(action.p:Dist(frog.pos)>position:Dist(frog.pos) and action.p:Dist(m.pos)>position:Dist(m.pos))
local first=action
-- The original escape route becomes dangerous when a third animal arrives.
local offset=math.min(1,7/position:Dist(action.p))
local other=ent("lunarfrog",action.p.x*offset,action.p.z*offset)
t=t+1
assert(not first.validfn())
assert(R.PondEscape(h,nil) and action.p:Dist(other.pos)>position:Dist(other.pos))
assert(action.p:Dist(frog.pos)>position:Dist(frog.pos) and action.p:Dist(m.pos)>position:Dist(m.pos))
assert(not TheWorld.components.wicker_survivor.retreat,"pond avoidance should not order a full trip home")
position=action.p
frog.asleep,m.dead,other.frozen=true,true,true
assert(not observe())
position=Vector3(0,0,0); frog.asleep=false; frog.pos=Vector3(7,0,0)
barrier=3.25
assert(not observe(),"a fully fenced frog should not make her flee")
m.dead=false; m.pos=Vector3(10,0,1)
assert(observe()==m,"a fence is not cover from a flying mosquito")
m.dead=true
barrier=nil
assert(observe()==frog)
frog.components.combat.target=actor
assert(R.PondEscape(h,nil) and action.wickerStep=="RETREAT_POND","avoid rather than attack an aggro frog")
frog.asleep=true
m.dead=false; m.pos=Vector3(29,0,0)
assert(not observe())
TheWorld.state.isspring=true
assert(Pond.MaxRange()==32 and observe()==m)
assert(Pond.Range({prefab="pond_mos",components={childspawner={childname="mosquito"}}})==32)
assert(R.PondEscape(h,nil) and action.p:Dist(m.pos)>29)
assert(Pond.WorkRoute(actor,action.p) and not Pond.WorkRoute(actor,m.pos))
lit=false
assert(not R.PondEscape(h,nil),"no unlit route across the bank")
actor.components.inventory.equipslots.hands={prefab="torch",components={
    burnable={IsBurning=yes},equippable={IsEquipped=yes}}}
actor.IsInLight=no
assert(not R.PondEscape(h,nil),"a burning torch that provides no native light cannot protect the route")
actor.components.inventory.equipslots.hands=nil
lit=true
m.components.inventoryitem.IsHeld=yes
assert(not observe())
print("PASS spring mosquito, live pre-aggro frog, enclosure, held/dead/frozen/asleep animals, all-animal clearance, shifting route and night light")

-- Stock SGmosquito does the burst on splat frame 11, after Health:IsDead().
m.components.inventoryitem.IsHeld=no;m.dead=true;m.toofat=true;m.pos=Vector3(3,0,0)
FRAMES=1/30;TUNING.MOSQUITO_BURST_RANGE=3.5
local elapsed=0
m.sg={currentstate={name="death"},GetTimeInState=function()return elapsed end}
barrier=1
assert(Pond.Burst(m) and observe()==m,"a lethal last bite has a pending burst even across a fence")
m.sg.currentstate.name="splat";elapsed=10.99*FRAMES
assert(Pond.SegmentThreat(m,position,Vector3(0,0,1),0,6,{}))
elapsed=12*FRAMES
assert(not Pond.Burst(m) and not observe() and not Pond.SegmentThreat(m,position,Vector3(0,0,1),0,6,{}),
    "the dead mosquito clears only after the native burst frame")
m.toofat=false;m.sg.currentstate.name="death"
assert(not Pond.Burst(m) and not observe(),"normal kills have no burst")
print("PASS lethal mosquito overfeed, fence-independent blast, native splat frame, ordinary kill")
