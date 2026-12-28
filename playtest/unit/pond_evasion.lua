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
EQUIPSLOTS={HANDS="hands"}
local actor={GetPosition=function() return position end,components={inventory={equipslots={},GetEquippedItem=function() end,FindItems=function() return {} end},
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
frog.pos=Vector3(2.5,0,0); barrier=1
assert(observe()==frog,"but its tongue reaches over the fence: standing there it bit her to death")
frog.pos=Vector3(7,0,0)
actor._wickerLastAttacker,actor._wickerHitTime=frog,t
assert(observe()==frog,"and one that has just bitten her is no safer for being out of reach")
actor._wickerLastAttacker,actor._wickerHitTime=nil,nil; barrier=3.25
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

barrier=nil
TheWorld.state.isspring=false
frog.asleep=false;frog.components.combat.target=nil
frog.pos=Vector3(8,0,0)
local home=Vector3(0,0,0)
assert(observe() and not Pond.Pressed(actor))
assert(R.PondEscape(h,home) and action.p:Dist(position)<=4.1,"stop just beyond the observation buffer")
frog.pos=Vector3(2,0,0)
assert(observe() and Pond.Pressed(actor))
assert(R.PondEscape(h,home) and action.p:Dist(position)<=10.01)
-- The lunar frog is close. The three farther animals block every strict
-- heading, but leave a passage with more than a full hit radius on each side.
other.frozen=false;other.pos=Vector3(-6,0,0)
local top=ent("frog",0,7)
local bottom=ent("frog",0,-7)
assert(observe() and R.PondEscape(h,home) and action.wickerRetreat.between=="gap")
assert(action.p:Dist(frog.pos)>3 and action.validfn())
local dest=action.p
assert(not Pond.Gain(Pond.Animals(actor),position,Vector3(-10,0,0),"gap"),"never cross the opposite frog")
top.pos=Vector3(dest.x/2,0,dest.z/2)
t=t+1
assert(not action.validfn(),"recheck a newly occupied gap")
frog.asleep,top.asleep,bottom.asleep,other.asleep=true,true,true,true
local pursuer=ent("spider",3,0)
pursuer.components.combat.target=actor
assert(not observe())
assert(R.Escape(h,pursuer,home) and action.p:Dist(position)<=10.01 and action.p.x<0)
print("PASS short exits, surrounding frogs, closing gaps and nearby pursuit")

-- After frog rain, three idle frogs on the fringe must not push a worker
-- across camp. A live pursuer at the very same position still interrupts.
pursuer.dead=true
position=Vector3(0,0,0)
actor._wickerAvoidingPond=nil
local passive=ent("frog",8,0)
ent("frog",-8,0)
ent("lunarfrog",0,8)
assert(not observe())
assert(not Pond.WorkRoute(actor,passive.pos))
passive.components.combat.target=actor
assert(observe()==passive and Pond.Pressed(actor))

local Pursuit=require("wicker_pursuit")
TUNING.YOTH_KNIGHT_FLEE_RADIUS=38.4
TUNING.YOTH_KNIGHT_TARGET_DIST=20
local knight=ent("knight_yoth",28,0)
knight.components.combat.target=actor
assert(Pursuit.Active(actor,knight),"the group can still close a 28-unit gap")
for i=1,4 do
    t=t+10
    knight.pos=Vector3(28,0,i*3)
    assert(Pursuit.Active(actor,knight),"a moving horseman is not a stalemate")
end
knight.pos=Vector3(40,0,0)
assert(not Pursuit.Active(actor,knight))
knight.pos=Vector3(29,0,0)
knight.components.combat.target=nil
assert(not Pursuit.Active(actor,knight))
print("PASS quiet frog groups, actual aggro, moving knight retention and disengagement")

-- A successful Varg blink hides her briefly. Hold only the moving
-- fight she came from, without keeping a Varg that changed targets.
function actor:IsNear(v,d) return position:DistSq(v.pos)<d*d end
local varg=ent("mutatedwarg",13.6,0)
assert(not Pursuit.Active(actor,varg))
actor._wickerVargLanding={boss=varg,expires=t+1.1}
assert(Pursuit.Active(actor,varg))
assert(not Pursuit.Active(actor,ent("mutatedwarg",6,0)))
local response=require("wicker_combat_response")
local acted,_,delay,signal=response.Boss(h,varg,nil)
assert(not acted and signal=="combat_cooldown" and delay>0)
varg.components.combat.target=knight
assert(not Pursuit.Active(actor,varg))
assert(not actor._wickerVargLanding)
varg.components.combat.target=nil
actor._wickerVargLanding={boss=varg,expires=t+1.1}
varg.pos=Vector3(16,0,0)
assert(not Pursuit.Active(actor,varg))
varg.pos=Vector3(3,0,0)
actor._wickerVargLanding={boss=varg,expires=t+1.1}
t=t+1.2
assert(not Pursuit.Active(actor,varg) and not actor._wickerVargLanding)
print("PASS blink transit, target identity, range, expiry and retarget")
