-- Lua 5.1. Duel director: profile classes, the windup reflex, dodge geometry,
-- the cost estimate and the stage chosen against each creature class.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"),"set DST_SCRIPTS")
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
FRAMES=1/30
local now=0
function GetTime() return now end
local function yes() return true end
local function no() return false end
ACTIONS={ATTACK={id="ATTACK"},WALKTO={id="WALKTO"},EQUIP={id="EQUIP"},UNEQUIP={id="UNEQUIP"}}
local blocked={}
TheWorld={Map={IsAboveGroundAtPoint=function(_,x,_,z) return not (blocked[1] and blocked[1](x,z)) end,IsPassableAtPoint=yes},
    Pathfinder={IsClear=yes}}
local world={}
TheSim={FindEntities=function() return world end}
function BufferedAction(doer,target,action,item,point)
    return {doer=doer,target=target,action=action,invobject=item,point=point}
end
package.loaded.wicker_amulet={Is=no}
package.loaded.wicker_land_navigation={Leg=yes}
package.loaded.wicker_keepout={Contains=no}

local Profiles=require("wicker_combat_profiles")
local Duel=require("wicker_combat_duel")

local function entity(name,x,z)
    local v={prefab=name,tags={},components={},listeners={},pos=Vector3(x or 0,0,z or 0)}
    function v:IsValid() return true end
    function v:HasTag(t) return self.tags[t] end
    function v:GetPosition() return Vector3(self.pos.x,0,self.pos.z) end
    function v:GetDistanceSqToInst(o) return self.pos:DistSq(o.pos) end
    function v:IsNear(o,r) return self:GetDistanceSqToInst(o)<=r*r end
    function v:ListenForEvent(e,fn) self.listeners[e]=fn end
    function v:RemoveEventCallback(e,fn) if self.listeners[e]==fn then self.listeners[e]=nil end end
    function v:DoTaskInTime(t,fn) self.delayed={t=t,fn=fn};return {Cancel=function() end} end
    return v
end

local actor=entity("wickerbottom",0,0)
local hp={currenthealth=125,maxhealth=125,IsDead=function(h) return h.currenthealth<=0 end}
local weapon={prefab="spear"}
local cool=0
local held=weapon
actor.components.health=hp
local herSpeed=6
actor.components.locomotor={GetRunSpeed=function() return herSpeed end}
actor.components.combat={GetWeapon=function() return held end,InCooldown=function() return cool>0 end,GetCooldown=function() return cool end}
actor.sg={HasStateTag=function() return false end}
actor.components.inventory={GetEquippedItem=function() return held end}
local pushed
function actor:PushBufferedAction(a) pushed=a;held=a.invobject end
EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands"}
actor.components.playeractionpicker={GetInventoryActions=function(_,item) return {{action=ACTIONS.EQUIP,invobject=item}} end}

local function creature(name,x)
    local v=entity(name,x,0)
    v.state={name="idle",tags={},t=0}
    v.sg={currentstate=v.state,HasStateTag=function(sg,t) return v.state.tags[t] end,GetTimeInState=function() return v.state.t end}
    local recharge=0
    v.components.combat={target=actor,CalcHitRangeSq=function() return 3.5^2 end,InCooldown=function() return recharge>0 end,
        GetCooldown=function() return recharge end}
    v.components.health={IsDead=no}
    v.components.locomotor={GetRunSpeed=function() return v.speed or 4 end,walkspeed=1}
    function v.enter(name,tags,t) v.state={name=name,tags=tags or {},t=t or 0};v.sg.currentstate=v.state end
    function v.recharge(n) recharge=n end
    world[#world+1]=v
    return v
end

local submitted
local h={actor=actor,submit=function(a) submitted=a end,findAction=function(list,action)
    for _,a in ipairs(list) do if a.action==action then return a end end
end}
local reflexes=0
h.reflex=function() reflexes=reflexes+1 end
h.wakeForDecision=function() end
local function kit(extra)
    local k={weapon=weapon,hits=4,reach=2.5,hit=20}
    for key,value in pairs(extra or {}) do k[key]=value end
    return function() return k end
end
local function reset()
    world={} submitted=nil h.duel=nil reflexes=0 cool=0 held=weapon pushed=nil
    hp.currenthealth=125 actor.pos=Vector3(0,0,0)
end

-- Profiles: the classes the probe measured, and the explicit exclusions.
assert(Profiles.Get({prefab="spider",HasTag=no}).class=="lock")
assert(Profiles.Get({prefab="spider_warrior",HasTag=no}).class=="rhythm")
assert(Profiles.Get({prefab="merm",HasTag=no}).class=="kite")
assert(Profiles.Get({prefab="pigman",HasTag=no})==nil,"she outruns village pigs; werepigs keep their timed duel")
for _,name in ipairs({"warg","rook","pigman"}) do
    assert(Profiles.Get({prefab=name,HasTag=no})==nil,name.." stays with flight")
end
for name,p in pairs(Profiles.list) do
    assert(p.hit and p.hit>0,name.." has a damage frame")
    assert(p.class=="lock" or p.hpw and p.leak,name.." has measured openings")
end

-- Danger, recovery and extra states.
reset()
local worm=creature("worm",3)
local wp=Profiles.Get(worm)
worm.enter("attack_pre",{})
assert(Profiles.Danger(worm,wp),"listed state counts as danger")
worm.enter("attack",{attack=true},10*FRAMES)
assert(Profiles.Danger(worm,wp) and not Profiles.Recovering(worm,wp))
worm.enter("attack",{attack=true},(wp.hit+3)*FRAMES)
assert(Profiles.Recovering(worm,wp),"past its damage frame")

-- Inside the newstate callback the stock clock still measures the previous
-- state; the duel's own mark wins.
reset()
worm=creature("worm",3)
worm.enter("attack",{attack=true},5)   -- stale: 5 s of the previous idle
assert(Profiles.Recovering(worm,wp),"stale clock alone looks like recovery")
Profiles.Mark(worm)
assert(not Profiles.Recovering(worm,wp) and Profiles.TimeInState(worm)==0,"a fresh windup is not a recovery")
now=now+(wp.hit+3)*FRAMES
assert(Profiles.Recovering(worm,wp))
worm.enter("idle",{},0)
assert(Profiles.TimeInState(worm)==0,"a new state falls back to the stock clock")

-- Dodge geometry: straight back, ending outside radius + margin.
reset()
local warrior=creature("spider_warrior",2.4)
local p=Profiles.Get(warrior)
local goal=Duel.DodgePoint(actor,warrior,p,{})
assert(goal.x<0 and math.abs(goal.z)<1e-6,"straight back")
assert(goal:Dist(warrior:GetPosition())>=3.5+.6-1e-6,"clears the threat radius")
-- Blocked behind: fans out to the side but still clears the radius.
blocked[1]=function(x) return x<-.5 end
goal=Duel.DodgePoint(actor,warrior,p,{})
assert(goal and goal:Dist(warrior:GetPosition())>=4.1-1e-6 and goal.x>=-.5,"side step when the back is blocked")
blocked[1]=nil
-- A leg the actuator's land navigation refuses is not a dodge either.
package.loaded.wicker_land_navigation.Leg=function(_,_,b) return b.x>=-.5 end
goal=Duel.DodgePoint(actor,warrior,p,{})
assert(goal and goal.x>=-.5 and goal:Dist(warrior:GetPosition())>=4.1-1e-6,"navigation-refused leg skipped")
package.loaded.wicker_land_navigation.Leg=yes

-- Estimate: lock costs one opening hit; rhythm adds the leak per opening.
assert(Duel.Estimate(Profiles.list.spider,{hits=4,hit=20},1)==20)
local loss,openings=Duel.Estimate({class="rhythm",hpw=2,leak=.5},{hits=6,hit=20},1)
assert(openings==3 and loss==20*(1+1.5))

-- Rhythm: strike when idle; the windup triggers the reflex and a dodge.
reset()
warrior=creature("spider_warrior",2.4)
assert(Duel.Work(h,warrior,kit())==true and submitted.action==ACTIONS.ATTACK)
local strike=submitted
assert(strike.validfn(strike),"strike valid while it idles")
warrior.enter("attack",{attack=true},0)
assert(not strike.validfn(strike),"windup cancels the strike")
warrior.listeners.newstate()
assert(reflexes==1,"windup in reach decides in the same frame")
assert(warrior.delayed and math.abs(warrior.delayed.t-(p.hit+3)*FRAMES)<1e-9,"wakes again after the damage frame")
local moved,why=Duel.Work(h,warrior,kit())
assert(not moved and why=="timing the dodge" and actor.delayed.t==FRAMES)
now=now+12*FRAMES
actor.delayed.fn()
assert(Duel.Work(h,warrior,kit())==true and submitted.action==ACTIONS.WALKTO and submitted.wickerStep=="DUEL_DODGE")
assert(submitted.point:Dist(warrior:GetPosition())>=4.1-1e-6)
-- Outside the radius during the windup: wait there.
actor.pos=Vector3(-3,0,0)
local acted,_,_,signal=Duel.Work(h,warrior,kit())
assert(acted==false and signal=="combat_cooldown")
-- Recovery after the damage frame: counter-attack.
warrior.enter("attack",{attack=true},(p.hit+4)*FRAMES)
assert(Duel.Work(h,warrior,kit())==true and submitted.action==ACTIONS.ATTACK,"punish the recovery")

-- Lock: keep swinging through its windup once in reach.
reset()
local spider=creature("spider",2.2)
spider.enter("attack",{attack=true},2*FRAMES)
assert(Duel.Work(h,spider,kit())==true and submitted.action==ACTIONS.ATTACK,"her swing lands first")
-- Late in its windup and she is too far to land first: step out.
spider.pos=Vector3(3.2,0,0)
spider.enter("attack",{attack=true},20*FRAMES)
assert(Duel.Work(h,spider,kit())==true and submitted.action==ACTIONS.WALKTO)

-- Kite: a merm recharging out of reach is left to come back.
reset()
local pig=creature("merm",5)
pig.recharge(2)
acted,_,_,signal=Duel.Work(h,pig,kit())
assert(acted==false and signal=="combat_cooldown","hold ground while it runs off")
pig.pos=Vector3(2.4,0,0)
assert(Duel.Work(h,pig,kit())==true and submitted.action==ACTIONS.ATTACK,"strike when it is back in reach")

-- She cannot start the next counter on the inbound leg. A guard's last
-- damage frame is 31, so a reply after its first strike is still unsafe.
pig.recharge(0)
assert(not Duel.Work(h,pig,kit()),"a ready merm must swing before she commits")
pig.enter("attack",{attack=true},0)
assert(Duel.Assess(h,pig,Profiles.Get(pig),kit()()).stage=="dodge")
pig.recharge(2)
pig.enter("attack",{attack=true},16*FRAMES)
assert(Duel.Assess(h,pig,Profiles.Get(pig),kit()()).counter)
pig.prefab="mermguard"
pig.enter("tri_attack",{attack=true},20*FRAMES)
assert(Profiles.Impact(pig,Profiles.Get(pig))==12*FRAMES and Profiles.HitFrames(pig,Profiles.Get(pig))==31)
assert(Duel.Assess(h,pig,Profiles.Get(pig),kit()()).stage=="dodge")
pig.enter("tri_attack",{attack=true},34*FRAMES)
assert(Duel.Assess(h,pig,Profiles.Get(pig),kit()()).counter)

-- Leaving: a second rhythm attacker, or too little health for the estimate.
reset()
warrior=creature("spider_warrior",2.4)
creature("spider_warrior",-3)
assert(Duel.Work(h,warrior,kit())==false,"groups are a later phase")
reset()
spider=creature("spider",2.4)
creature("spider",-3)
assert(Duel.Work(h,spider,kit())==true,"two stun-lockable spiders are fine")
reset()
warrior=creature("spider_warrior",2.4)
hp.currenthealth=29
assert(Duel.Work(h,warrior,kit({hits=12}))==false,"estimate leaves too little health")
hp.currenthealth=125
assert(Duel.Work(h,warrior,kit({hits=12,hit=50}))==true,"a tallbird-sized hit still fits a full health bar")
h.duel.close()
hp.currenthealth=25
assert(Duel.Work(h,warrior,kit())==false,"at 20%")
reset()
warrior=creature("spider_warrior",2.4)
assert(Duel.Work(h,warrior,kit({hit=50}))==true)
hp.currenthealth=90
assert(Duel.Work(h,warrior,kit({hit=50}))==true,"above 20% mid-fight")
-- A faster creature: she stays and keeps dodging instead of turning her back.
reset()
warrior=creature("spider_warrior",2.4)
warrior.speed=7
hp.currenthealth=80
assert(Duel.Work(h,warrior,kit({hit=50}))==true,"no flight from what outruns her")
hp.currenthealth=24
assert(Duel.Work(h,warrior,kit({hit=50}))==false,"below 20% even against a fast pursuer")

-- Armor before the fight, never during a windup in reach.
reset()
warrior=creature("spider_warrior",2.4)
local armor={prefab="armorwood"}
assert(Duel.Work(h,warrior,kit({armor=armor,armored=4}))==true and submitted.action==ACTIONS.EQUIP and submitted.invobject==armor)
warrior.enter("attack",{attack=true},12*FRAMES)
assert(Duel.Work(h,warrior,kit({armor=armor,armored=4}))==true and submitted.action==ACTIONS.WALKTO)

-- Cooldown waits for the native period.
reset()
warrior=creature("spider_warrior",2.4)
cool=.3
acted,_,_,signal=Duel.Work(h,warrior,kit())
assert(acted==false and signal=="combat_cooldown")

-- Too close and idle: back off to the edge of her reach before striking.
reset()
warrior=creature("spider_warrior",1.2)
assert(Duel.Work(h,warrior,kit())==true and submitted.wickerStep=="DUEL_SPACE")
assert(math.abs(submitted.point:Dist(warrior:GetPosition())-2.25)<1e-6)
-- Lock class never backs off.
reset()
spider=creature("spider",1.2)
assert(Duel.Work(h,spider,kit())==true and submitted.action==ACTIONS.ATTACK)

-- Anticipation: a tallbird-fast windup (12 frames) due in a moment while she
-- stands 1 m from it: leave now. Due later: keep fighting.
reset()
local bird=creature("tallbird",1.0)
bird.recharge(.15)
assert(Duel.Work(h,bird,kit())==true and submitted.wickerStep=="DUEL_DODGE","leave before a windup she could not outrun")
reset()
bird=creature("tallbird",2.3)
bird.recharge(.2)
local acted2,why2=Duel.Work(h,bird,kit())
assert(acted2==false and why2:find("next attack"),"no swing the windup would cut off")
reset()
bird=creature("tallbird",2.3)
bird.recharge(1.5)
assert(Duel.Work(h,bird,kit())==true and submitted.action==ACTIONS.ATTACK,"plenty of time: strike")

-- Cane: a dodge from 1 m at a tallbird's windup (2.9 m in 0.4 s at run
-- speed 6) is walked with the cane in hand; the spear goes back on after.
reset()
local cane={prefab="cane"}
bird=creature("tallbird",1.0)
bird.enter("attack",{attack=true},0)
Duel.Work(h,bird,kit({cane=cane}))
assert(pushed and pushed.invobject==cane and submitted.wickerStep=="DUEL_DODGE","cane for a step too long for the windup")
bird.enter("idle",{},0)
actor.pos=Vector3(-3.4,0,0)
bird.recharge(2)
Duel.Work(h,bird,kit({cane=cane}))
assert(submitted.wickerStep=="DUEL_EQUIP" and submitted.invobject==weapon,"weapon back on once safe")
-- A short step fits: no swap.
reset()
bird=creature("tallbird",2.6)
bird.enter("attack",{attack=true},0)
Duel.Work(h,bird,kit({cane=cane}))
assert(not pushed and submitted.wickerStep=="DUEL_DODGE","no swap for a step that fits")

-- Same cooldown, different runway. A slow approach would still be inside
-- the first spikes. A fast one has room for a swing and the return leg.
reset()
local deer=creature("deerclops",3)
deer.recharge(.5)
local slow=Duel.Assess(h,deer,Profiles.Get(deer),kit()())
assert(slow.early and slow.stage=="dodge")
herSpeed=8
local fast=Duel.Assess(h,deer,Profiles.Get(deer),kit()())
assert(fast.stage=="attack")
herSpeed=6
reset()
-- Bosses: per-move hit frames and radii.
local bearger=creature("bearger",3.4)
local bp=Profiles.Get(bearger)
assert(bp and bp.boss and bp.cane)
bearger.enter("pound",{attack=true,busy=true},0)
assert(Profiles.HitFrames(bearger,bp)==32 and Profiles.ThreatRadius(actor,bearger,bp)==7,"pound rings")
bearger.enter("run",{moving=true,running=true},0)
assert(Profiles.Danger(bearger,bp),"a charge ends in a pound")
bearger.enter("idle",{},0)
assert(not Profiles.Danger(bearger,bp) and Profiles.ThreatRadius(actor,bearger,bp)==7.5,"idle: widest move")
bearger.tags.hibernation=true
bearger.components.timer={TimerExists=function() return false end}
reset()
world[#world+1]=bearger
local plan3,why3=Duel.Assess(h,bearger,bp,kit({hit=30})())
assert(plan3==nil and why3=="yawn","a sleepy bearger's yawn reaches 25")
bearger.tags.hibernation=nil
local fly=creature("dragonfly",3.2)
local fp=Profiles.Get(fly)
fly.enter("pound_pre",{busy=true},0)
assert(Profiles.Danger(fly,fp) and Profiles.ThreatRadius(actor,fly,fp)==6 and not Profiles.Recovering(fly,fp))
-- Its swing slides: every dodge takes the cane.
reset()
fly=creature("dragonfly",3.2)
fly.enter("attack",{attack=true},0)
Duel.Work(h,fly,kit({cane=cane,hit=30}))
assert(pushed and pushed.invobject==cane and submitted.wickerStep=="DUEL_DODGE","cane against the dragonfly")

-- Cane-measured leak: a tallbird duel is declined without a cane, taken with one.
reset()
bird=creature("tallbird",2.3)
local tk={hit=50,hits=20}
local _,whyNo=Duel.Assess(h,bird,Profiles.Get(bird),kit(tk)())
tk.cane=cane
assert(not Duel.Assess(h,bird,Profiles.Get(bird),kit(tk)()),"a packed cane grants no speed")
held=cane
local planCane=Duel.Assess(h,bird,Profiles.Get(bird),kit(tk)())
assert(whyNo=="estimate" and planCane,"the cane changes the tallbird estimate")

-- A mossling's spin is left sideways.
reset()
local moss=creature("mossling",2)
moss.enter("spin_loop",{busy=true,spinning=true},0)
Duel.Work(h,moss,kit())
local step=submitted.point
assert(submitted.wickerStep=="DUEL_DODGE" and math.abs(step.z)>math.abs(step.x),"side step from the spin")
assert(Profiles.Get(creature("deerclops",5)).moves.attack.radius==9.5 and Profiles.Get(creature("moose",5)))

-- Moose disarm: it reaches her hands from any distance and deals no damage.
-- Empty the hands before frame 15, close in, then take the weapon back.
reset()
local moose=creature("moose",3)
local mp=Profiles.Get(moose)
Duel.Work(h,moose,kit())
actor.pos=Vector3(-7,0,0)
moose.enter("disarm",{busy=true},0)
moose.listeners.newstate()
assert(reflexes==1,"the disarm wakes her at any distance")
assert(actor._wickerWindupBy==moose,"a windup aimed at her keeps the chase alive")
Duel.Work(h,moose,kit())
assert(submitted.wickerStep=="DUEL_UNEQUIP" and submitted.invobject==weapon,"hands emptied before the honk")
held=nil
Duel.Work(h,moose,kit({cane=cane}))
assert(submitted.wickerStep=="DUEL_APPROACH" and not pushed,"closes in empty-handed, no cane to lose")
assert(submitted.validfn(),"the disarm does not cancel the approach")
actor.pos=Vector3(1,0,0)
local actedD,whyD=Duel.Work(h,moose,kit())
assert(actedD==false and whyD:find("disarm"),"waits out the frame in reach")
now=now+(mp.moves.disarm.hit+3)*FRAMES
Duel.Work(h,moose,kit())
assert(submitted.wickerStep=="DUEL_EQUIP" and submitted.invobject==weapon,"weapon back after the frame")

-- Bearger recovery: back from the dodge with the cane in hand, she walks in
-- with it; inside its swipe radius she swaps to the spear (the trace had her
-- striking with the cane in hand, refused every frame of the recovery).
reset()
bearger=creature("bearger",8.1)
bearger.enter("attack",{attack=true,busy=true},40*FRAMES)
held=cane
bearger.recharge(2)
Duel.Work(h,bearger,kit({cane=cane,hit=30}))
assert(submitted.wickerStep=="DUEL_APPROACH" and not pushed,"walks back in with the cane")
assert(math.abs(submitted.point:Dist(bearger:GetPosition())-2.25)<1e-6)
actor.pos=Vector3(5.8,0,0)
Duel.Work(h,bearger,kit({cane=cane,hit=30}))
assert(submitted.wickerStep=="DUEL_EQUIP" and submitted.invobject==weapon,"spear on inside its recovery")
-- Out of the cane: the walk back takes the cane from the pack.
reset()
bearger=creature("bearger",8.1)
bearger.recharge(2)
Duel.Work(h,bearger,kit({cane=cane,hit=30}))
assert(submitted.wickerStep=="DUEL_APPROACH" and pushed and pushed.invobject==cane)

-- A dizzy mossling far away is the opening: she keeps it as her pursuer and
-- runs to it with the cane.
reset()
moss=creature("mossling",3)
Duel.Work(h,moss,kit({cane=cane}))
moss.pos=Vector3(20,0,0)
moss.enter("spin_pst_loop",{busy=true},0)
assert(not Profiles.Danger(moss,Profiles.Get(moss)) and Duel.Opening(h)==moss,"dizzy: no danger, still the duel")
Duel.Work(h,moss,kit({cane=cane}))
assert(submitted.wickerStep=="DUEL_APPROACH" and pushed and pushed.invobject==cane,"runs to it with the cane")
moss.enter("idle",{},0)
assert(Duel.Opening(h)==nil,"awake again: the normal pursuit rules apply")

-- Bishop beam: the aim chases her, so the dodge is a sideways walk sized to
-- last until the shot, with the speed she has (no cane swap mid-plan).
reset()
local bishop=creature("bishop",3)
bishop.enter("attack",{attack=true,busy=true},0)
Duel.Work(h,bishop,kit({cane=cane}))
local bstep=submitted.point
assert(submitted.wickerStep=="DUEL_DODGE" and not pushed,"aimed dodge keeps her speed")
assert(math.abs(bstep.x)<.05 and math.abs(bstep:Length()-6*(31+3)*FRAMES)<1e-6,"sideways, as long as the windup")
bishop.enter("attack_shoot",{attack=true,busy=true},0)
assert(Profiles.ThreatRadius(actor,bishop,Profiles.Get(bishop))==14.5 and not Profiles.Recovering(bishop,Profiles.Get(bishop)),"the burn lasts 18 frames, 12+2.5 out")

print("combat_duel ok")
