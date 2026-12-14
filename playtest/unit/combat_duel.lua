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
ACTIONS={ATTACK={id="ATTACK"},WALKTO={id="WALKTO"},EQUIP={id="EQUIP"}}
local blocked={}
TheWorld={Map={IsAboveGroundAtPoint=function(_,x,_,z) return not (blocked[1] and blocked[1](x,z)) end,IsPassableAtPoint=yes},
    Pathfinder={IsClear=yes}}
local world={}
TheSim={FindEntities=function() return world end}
function BufferedAction(doer,target,action,item,point)
    return {doer=doer,target=target,action=action,invobject=item,point=point}
end
package.loaded.wicker_amulet={Is=no}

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
    function v:DoTaskInTime(t,fn) self.delayed={t=t,fn=fn} end
    return v
end

local actor=entity("wickerbottom",0,0)
local hp={currenthealth=125,maxhealth=125,IsDead=function(h) return h.currenthealth<=0 end}
local weapon={prefab="spear"}
local cool=0
actor.components.health=hp
actor.components.combat={GetWeapon=function() return weapon end,InCooldown=function() return cool>0 end,GetCooldown=function() return cool end}
actor.sg={HasStateTag=function() return false end}
actor.components.playeractionpicker={GetInventoryActions=function(_,item) return {{action=ACTIONS.EQUIP,invobject=item}} end}

local function creature(name,x)
    local v=entity(name,x,0)
    v.state={name="idle",tags={},t=0}
    v.sg={currentstate=v.state,HasStateTag=function(sg,t) return v.state.tags[t] end,GetTimeInState=function() return v.state.t end}
    local recharge=0
    v.components.combat={target=actor,CalcHitRangeSq=function() return 3.5^2 end,InCooldown=function() return recharge>0 end}
    v.components.health={IsDead=no}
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
    world={} submitted=nil h.duel=nil reflexes=0 cool=0
    hp.currenthealth=125 actor.pos=Vector3(0,0,0)
end

-- Profiles: the classes the probe measured, and the explicit exclusions.
assert(Profiles.Get({prefab="spider",HasTag=no}).class=="lock")
assert(Profiles.Get({prefab="spider_warrior",HasTag=no}).class=="rhythm")
assert(Profiles.Get({prefab="merm",HasTag=no}).class=="kite")
assert(Profiles.Get({prefab="pigman",HasTag=no})==nil,"she outruns village pigs; werepigs keep their timed duel")
for _,name in ipairs({"dragonfly","deerclops","bearger","moose","warg","rook","pigman","firehound"}) do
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
hp.currenthealth=60
assert(Duel.Work(h,warrior,kit({hits=12}))==false,"estimate leaves too little health")
hp.currenthealth=125
assert(Duel.Work(h,warrior,kit({hits=12,hit=50}))==true,"a tallbird-sized hit still fits a full health bar")
h.duel.close()
hp.currenthealth=40
assert(Duel.Work(h,warrior,kit())==false,"below the floor")
reset()
warrior=creature("spider_warrior",2.4)
assert(Duel.Work(h,warrior,kit({hit=50}))==true)
hp.currenthealth=90
assert(Duel.Work(h,warrior,kit({hit=50}))==false,"one more hit would cross the floor mid-fight")

-- Armor before the fight, never during a windup in reach.
reset()
warrior=creature("spider_warrior",2.4)
local armor={prefab="armorwood"}
assert(Duel.Work(h,warrior,kit({armor=armor,armored=4}))==true and submitted.action==ACTIONS.EQUIP and submitted.invobject==armor)
warrior.enter("attack",{attack=true},0)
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

print("combat_duel ok")
