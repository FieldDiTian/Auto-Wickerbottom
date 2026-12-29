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
ACTIONS={REPAIR={id="REPAIR"},ATTACK={id="ATTACK"},WALKTO={id="WALKTO"},EQUIP={id="EQUIP"},UNEQUIP={id="UNEQUIP"}}
local blocked={}
TheWorld={Map={IsAboveGroundAtPoint=function(_,x,_,z) return not (blocked[1] and blocked[1](x,z)) end,IsPassableAtPoint=yes},
    Pathfinder={IsClear=yes}}
local world={}
TheSim={FindEntities=function() return world end}
function BufferedAction(doer,target,action,item,point)
    return {doer=doer,target=target,action=action,invobject=item,point=point,AddSuccessAction=function(self,fn) self.success=fn end}
end
package.loaded.wicker_amulet={Is=no}
package.loaded.wicker_land_navigation={Leg=yes,Inland=function(a) return a end,Clear=function(a,b,caps) return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,caps or {}) end}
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

-- Night in the desert: an equipped miner hat is safe to replace
-- only after the actual wormlight spell starts. Recheck on dispatch.
do
    local old=package.loaded.wicker_season_gear
    local prior=TheWorld.state
    package.loaded.wicker_season_gear={InStorm=yes}
    TheWorld.state={isnight=true}
    local saved=ACTIONS.EAT
    ACTIONS.EAT={id="EAT"}
    local ant,walker=entity("antlion"),entity("wickerbottom")
    local hat,glasses,berry=entity("minerhat"),entity("deserthat"),entity("wormlight")
    hat.components.equippable={ShouldPreventUnequipping=no}
    glasses.tags.goggles=true
    glasses.components.equippable={IsRestricted=no}
    glasses.components.inventoryitem={GetGrandOwner=function() return walker end}
    walker.sg={HasStateTag=no}
    walker.IsInLight=yes
    walker.components.inventory={GetEquippedItem=function() return hat end,
        FindItem=function(_,f) if f(berry) then return berry elseif f(glasses) then return glasses end end}
    walker.components.eater={PrefersToEat=yes}
    walker.components.playeractionpicker={GetInventoryActions=function(_,i) return {{invobject=i,action=ACTIONS.EQUIP}} end}
    local snack,change
    local house={actor=walker,reserved=function() return 0 end,findAction=h.findAction,
        submit=function(a) change=a end,
        inventoryAction=function(_,i,act,valid,label)
            assert(act==ACTIONS.EAT and i==berry and label=="DUEL_LIGHT")
            snack=valid
            return true
        end}
    assert(Duel.AntlionLight(house,ant,yes) and snack() and not change)
    local spell={active=true,duration=240,lifetime=1}
    walker.wormlight={IsValid=yes,components={spell=spell}}
    assert(not snack())
    assert(Duel.AntlionLight(house,ant,yes) and change.invobject==glasses and change.validfn(change))
    spell.lifetime=235
    assert(not change.validfn(change))
    package.loaded.wicker_season_gear=old
    TheWorld.state=prior
    ACTIONS.EAT=saved
end

-- A channel can be escaped only with a route back. Once outside,
-- wait for the end of the cast, then walk in before clearing more adds.
do
    local boss,gate=creature("stalker_atrium",2),entity("atrium_gate",0,0)
    boss.components.entitytracker={GetEntity=function()return gate end}
    local profile=Profiles.Get(boss)
    local saved=actor.components.sanity
    actor.components.sanity={GetPercent=function()return .12 end}
    actor.pos=Vector3(6,0,1)
    boss.enter("mindcontrol_loop")
    assert(not profile.escape(actor,boss,function(_,from,to)return from.x==6 and from.z==1 end))
    local out=profile.escape(actor,boss,yes)
    assert(out.x>14.55 and out.z==1)
    actor.pos=out
    assert(profile.escape(actor,boss,yes):DistSq(out)==0)
    boss.enter("walk_start")
    local inside=profile.escape(actor,boss,function(_,from,to)return to:Length()>10 end)
    assert(inside:Length()<13.5)
    actor.pos=inside
    assert(not profile.escape(actor,boss,yes))
    actor.components.sanity=saved
    reset()
end
-- A wall blocks the direct retreat at a gate. A side route still
-- has to be a complete, traversable twelve units.
do
    local facts=require("wicker_boss_commitment").Facts
    local inv=actor.components.inventory
    local boss=creature("stalker_atrium",3)
    local saved=inv.GetEquippedItem
    inv.GetEquippedItem=function() end
    inv.FindItems=function() return {} end
    TheWorld.HasTag=yes
    TheWorld.state={phase="night"}
    actor.IsInLight=no
    hp.GetPercent=function() return 1 end
    local check=TheWorld.Pathfinder.IsClear
    local mound=Vector3(7,0,0)
    TheWorld.Pathfinder.IsClear=function(_,x,y,z)return x==mound.x and z==mound.z end
    local fromMound=facts(actor,{fossilSite=mound},boss)
    assert(fromMound.exit and fromMound.exitPoint:Dist(mound)>=12)
    TheWorld.Pathfinder.IsClear=no
    assert(not facts(actor,{fossilSite=mound},boss).exit)
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,gx,gy,gz) return math.abs(gz)>3 end
    local f=facts(actor,{},boss)
    assert(f.exit and f.exitPoint.x<0 and math.abs(f.exitPoint:Length()-12)<.01)
    assert(not facts(actor,{exit={x=-12,z=0}},boss).exit,"do not replace a specified exit")
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,gx,gy,gz) return (x-gx)^2+(z-gz)^2<100 end
    local bent=facts(actor,{},boss)
    assert(bent.exitVia and bent.exitPoint:Length()>=12 and bent.exitPoint:Dist(boss.pos)>=12)
    -- The only opening turns back across the far side of the attacker.
    -- Keep the entire segment outside its swing.
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,gx,gy,gz)
        if math.abs(z)<.01 then return math.abs(gx)<.01 and math.abs(gz-6)<.01 end
        return gx>12 and math.abs(gz-6)<1
    end
    local corner=facts(actor,{},boss)
    assert(corner.exitVia and corner.exitPoint.x>12 and corner.exitPoint.z>5.5)
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,gx,gy,gz)
        if math.abs(z)<.01 then return math.abs(gx)<.01 and math.abs(gz-6)<.01 end
        return gx>12 and gz<4
    end
    assert(not facts(actor,{},boss).exit,"a long exit still cannot cut back into melee")
    TheWorld.Pathfinder.IsClear=no
    assert(not facts(actor,{},boss).exit,"fully trapped")
    TheWorld.Pathfinder.IsClear=check
    inv.GetEquippedItem=saved
    inv.FindItems=nil
    TheWorld.HasTag=nil
    TheWorld.state=nil
    hp.GetPercent=nil
    actor.IsInLight=nil
    reset()
end

-- Profiles: the classes the probe measured, and the explicit exclusions.
assert(Profiles.Get({prefab="spider",HasTag=no}).class=="lock")
assert(Profiles.Get({prefab="spider_warrior",HasTag=no}).class=="rhythm")
assert(Profiles.Get({prefab="merm",HasTag=no}).class=="kite")
assert(Profiles.Get({prefab="pigman",HasTag=no})==nil,"she outruns village pigs; werepigs keep their timed duel")
for _,name in ipairs({"warg","rook","pigman"}) do
    assert(Profiles.Get({prefab=name,HasTag=no})==nil,name.." stays with flight")
end
do
    local old=TheWorld.components
    local order={kind="hunt"}
    local warg=creature("warg",7)
    TheWorld.components={wicker_survivor={playerOrder=order}}
    require("wicker_combat_targets").Bind(order,warg)
    local p=assert(Profiles.Get(warg))
    assert(p.boss and not Profiles.Get(creature("warg",6)),"only the marked Warg")
    warg.enter("howl",{busy=true})
    assert(Profiles.Open(warg,p))
    warg.enter("attack",{attack=true})
    assert(Profiles.HitFrames(warg,p)==11)
    local dog=creature("hound",2)
    actor.components.combat.IsAlly=no
    actor.components.combat.CanTarget=yes
    assert(Profiles.PackIntruder(actor,warg,dog))
    assert(Profiles.Minions(warg,actor)[1]==dog)
    dog.components.follower={leader=actor}
    assert(not Profiles.PackIntruder(actor,warg,dog),"exclude owned hounds")
    dog.components.follower=nil
    dog.components.combat.target=nil
    assert(not Profiles.PackIntruder(actor,warg,dog),"exclude a neutral hound")
    dog.components.combat.target=actor
    actor.components.combat.IsAlly=yes
    assert(not Profiles.PackIntruder(actor,warg,dog))
    actor.components.combat.IsAlly=no
    order.cancel=true
    assert(not Profiles.PackIntruder(actor,warg,dog))
    actor.components.combat.IsAlly,actor.components.combat.CanTarget=nil,nil
    assert(not Profiles.Get(warg),"cancelled hunt restores default flight")
    TheWorld.components=old
    reset()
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

-- She does not back onto a moon storm's slow ground without goggles.
do
    local storm,goggled=function() return false end,false
    TheWorld.net={components={moonstorms={GetMoonstormNodes=function() return {[1]=true} end,
        IsPointInMoonstorm=function(_,q) return storm(q) end}}}
    local vision=actor.components.playervision
    actor.components.playervision={HasGoggleVision=function() return goggled end,HasGhostVision=no}
    TUNING=TUNING or {}
    -- Its edge lies 10.5 to the east: the slow ground starts close behind her.
    storm=function(q) return q.x<10.5 end
    goal=Duel.DodgePoint(actor,warrior,p,{})
    assert(goal and goal.x>=-1.6 and goal:Dist(warrior:GetPosition())>=4.1-1e-6,"round the slow ground "..tostring(goal and goal.x))
    goggled=true
    goal=Duel.DodgePoint(actor,warrior,p,{})
    assert(goal.x<-1.6 and math.abs(goal.z)<1e-6,"straight back with goggles on "..tostring(goal.x))
    goggled=false;storm=yes
    assert(Duel.DodgePoint(actor,warrior,p,{}),"with no edge in reach, any way out of the blow")
    actor.components.playervision=vision;TheWorld.net=nil
end

-- Estimate: lock costs one opening hit; rhythm adds the leak per opening.
assert(Duel.Estimate(Profiles.list.spider,{hits=4,hit=20},1)==20)
local loss,openings=Duel.Estimate({class="rhythm",hpw=2,leak=.5},{hits=6,hit=20},1)
assert(openings==3 and loss==20*(1+1.5))

-- Rhythm: strike when idle; the windup triggers the reflex and a dodge.
reset()
warrior=creature("spider_warrior",2.4)
assert(Duel.Work(h,warrior,kit())==true and submitted.action==ACTIONS.ATTACK)
local strike=submitted
do
    local combat=actor.components.combat
    local old=combat.CalcAttackRangeSq
    warrior.GUID=125
    h.noWayTo={guid=125,at=GetTime()}
    combat.CalcAttackRangeSq=function()return 1 end
    submitted=nil
    local worked,reason=Duel.Work(h,warrior,kit())
    assert(not worked and reason=="no land approach" and not submitted)
    h.noWayTo.at=GetTime()-2
    assert(Duel.Work(h,warrior,kit()),"retry when the obstruction may have cleared")
    h.noWayTo.at=GetTime()
    combat.CalcAttackRangeSq=function()return 9 end
    assert(Duel.Work(h,warrior,kit()),"strike if the target comes within reach")
    h.noWayTo=nil
    combat.CalcAttackRangeSq=old
end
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
deer.haslaserbeam=true
local dp=Profiles.Get(deer)
assert(Duel.Assess(h,deer,dp,kit()()).early)
deer.components.timer={GetTimeLeft=function(_,name) assert(name=="laserbeam_cd") return 3 end}
assert(Duel.Assess(h,deer,dp,kit()()).stage=="attack")
deer.enter("laserbeam",{busy=true},.3)
assert(Profiles.Danger(deer,dp) and Profiles.HitFrames(deer,dp)==30)
assert(Duel.Assess(h,deer,dp,kit()()).stage=="dodge")
herSpeed=6
reset()
-- The laser follows her until f18, then runs straight ahead faster than she
-- walks. Straight back is hit from every start inside 5 without a cane.
do
    local dc=creature("deerclops",4)
    local p=Profiles.Get(dc)
    dc.Transform={GetRotation=function() return 180 end}
    dc.enter("laserbeam",{busy=true},.1)
    dc.sg.statemem={target=actor}
    local back=Duel.DodgePoint(actor,dc,p)
    assert(back.x<-4 and math.abs(back.z)<.1,"back away while it still turns")
    actor.components.inventory.FindItems=function() return {} end
    assert(Duel.Guard(h,dc) and submitted.wickerStep=="DUEL_DODGE" and submitted.validfn())
    dc.state.t=18*FRAMES+.001
    assert(not submitted.validfn(),"the retreat ends at the lock")
    dc.sg.statemem={}
    local side=Duel.DodgePoint(actor,dc,p)
    assert(math.abs(side.z)>=1.8 and math.abs(side.x)<.1,"then cross out of the beam")
    actor.pos=Vector3(0,0,.5)
    assert(Duel.DodgePoint(actor,dc,p).z>1.8,"leave by the nearer edge")
    blocked[1]=function(x,z) return z>1 end
    assert(Duel.DodgePoint(actor,dc,p).z<-1.8,"or by the open one")
    blocked={}
    actor.components.inventory.FindItems=nil
end
reset()
-- A corner of the coast with the attacker in its only opening: no dodge
-- exists. Between swings she runs past its body, never while one is due.
do
    local dc=creature("deerclops",3)
    dc.GetPhysicsRadius=dc.GetPhysicsRadius or function() return .5 end
    local size=actor.GetPhysicsRadius
    actor.GetPhysicsRadius=size or function() return .5 end
    local p=Profiles.Get(dc)
    submitted=nil
    assert(not Duel.Cornered(actor,dc) and not Duel.BreakOut(h,dc) and not submitted,"open ground needs no break-out")
    blocked[1]=function(x,z) return x<-.3 or math.abs(z)>.5+.9*math.max(0,x) end
    assert(Duel.Cornered(actor,dc))
    assert(Duel.BreakOut(h,dc) and submitted.wickerStep=="DUEL_BREAK_OUT")
    assert(submitted.point.x>8 and math.abs(submitted.point.z)>1 and submitted.validfn(),"out through the opening, round the body")
    submitted=nil
    assert(not Duel.BreakOut(h,dc,function() return false end) and not submitted,"respect the caller's light check")
    dc.enter("attack",{busy=true,attack=true},.1)
    assert(not Duel.BreakOut(h,dc) and not submitted,"wait out a swing first")
    blocked={}
    actor.GetPhysicsRadius=size
end
reset()
-- Straight back is blocked at full length. A leg half round it is open but
-- too slow for the first spike, a shorter one near the radial is not.
do
    local dc=creature("deerclops",4)
    local p=Profiles.Get(dc)
    dc.enter("attack",{busy=true,attack=true},.03)
    local function atImpact(pt)
        local leg=pt-actor.pos
        local n=leg:Length()
        return (actor.pos+leg*(math.min(n,6*(34*FRAMES-.03))/n)):Dist(dc.pos)
    end
    blocked[1]=function(x,z) return x<-5.7 end
    local goal=Duel.DodgePoint(actor,dc,p)
    assert(goal and atImpact(goal)>=9.4,"out of the spikes by the first one, not after it")
    blocked={}
    goal=Duel.DodgePoint(actor,dc,p)
    assert(math.abs(goal.z)<.1 and goal.x<-6,"open ground keeps the straight dodge")
end
reset()
-- The laser is due and the way straight back is blocked: another bearing,
-- never one more swing at its feet. Waiting beside it gets clear as well.
do
    local dc=creature("deerclops",2.5)
    local p=Profiles.Get(dc)
    dc.haslaserbeam=true
    dc.recharge(.5)
    dc.enter("idle",{},1)
    blocked[1]=function(x,z) return x<-3 and math.abs(z)<1 end
    local plan=Duel.Assess(h,dc,p,kit()())
    assert(plan.stage=="dodge" and plan.early and math.abs(plan.point.z)>1,"leave round the obstacle")
    assert(plan.point:Dist(dc.pos)>7.5,"with room for the laser")
    submitted=nil
    assert(Duel.Space(h,dc) and submitted.wickerStep=="DUEL_SPACE" and submitted.validfn())
    dc.enter("attack",{attack=true,busy=true},0)
    assert(not submitted.validfn(),"a new swing takes over from the walk")
    blocked={}
    local far=creature("deerclops",9)
    assert(not Duel.Space(h,far),"already clear")
end
reset()
-- Boxed in: no leg leaves the whole reach, so step out of the spike arc.
do
    local dc=creature("deerclops",3)
    local p=Profiles.Get(dc)
    dc.enter("attack",{attack=true,busy=true},17*FRAMES)
    blocked[1]=function(x,z) return x*x+z*z>5*5 end
    dc.Transform={GetRotation=function() return 180 end}
    local goal=Duel.DodgePoint(h.actor,dc,p)
    assert(goal and goal:Dist(dc.pos)<9.5,"never stand still in the arc")
    blocked[1]=function() return true end
    assert(not Duel.DodgePoint(h.actor,dc,p))
    blocked={}
end
reset()
-- A retreat leg gives way only to a swing that began after it did.
do
    local dc=creature("deerclops",3)
    local old=h.duel
    dc.components.combat.target=actor
    h.duel={v=dc}
    assert(not Duel.SwingSince(h,GetTime()-1),"no swing yet")
    dc.enter("attack",{busy=true,attack=true},.1)
    assert(Duel.SwingSince(h,GetTime()-1) and not Duel.SwingSince(h,GetTime()-.05))
    dc.components.combat.target=nil
    assert(not Duel.SwingSince(h,GetTime()-1),"someone else's fight")
    h.duel=nil
    assert(not Duel.SwingSince(h,0))
    h.duel=old
end
reset()
-- Re-aim from the vanilla lock position. A radial step intersects the
-- second arc, and an approach along the punch can never clear its edge.
do
    local final=creature("alterguardian_phase3",3)
    local fp=Profiles.Get(final)
    final.enter("atk_sweep",{attack=true},.75)
    final.sg.statemem={target_pos=actor:GetPosition()}
    local side=Duel.DodgePoint(actor,final,fp)
    assert(math.abs(side.z)>=4,"cross the edge of the sweep")
    blocked[1]=function(x,z) return z<0 end
    side=Duel.DodgePoint(actor,final,fp)
    assert(side.z>0,"take the open flank")
    blocked={}
    final.enter("atk_beam",{attack=true},.75)
    assert(math.abs(Duel.DodgePoint(actor,final,fp).z)>=4)
    local abom=creature("shrouden",5)
    abom.Transform={GetRotation=function() return 180 end}
    abom.enter("attack",{attack=true},.17)
    local goal=Duel.DodgePoint(actor,abom,Profiles.Get(abom))
    assert(math.abs(goal.z)>4 and math.abs(goal.x)<.1,"walk perpendicular to the punch")
    abom.pos.x=6.5
    goal=Duel.DodgePoint(actor,abom,Profiles.Get(abom))
    assert(goal.x<0 and goal:Dist(abom.pos)>=9.1 and goal:Length()<3.5,"clear the rounded end first")
    abom.pos.x=9.5
    abom.enter("attack_loop",{attack=true},.2)
    goal=Duel.DodgePoint(actor,abom,Profiles.Get(abom))
    assert(math.abs(goal.x)<.01 and math.abs(goal.z)>=5,"stay tangent during the live punch")
    local Shadow=require("wicker_combat_shadow")
    do
        local queen=creature("charlie_boss",0)
        queen.sg.statemem={rot=0}
        local here=actor.pos
        actor.pos=Vector3(2,0,0)
        local pt=Shadow.QueenExit(actor,queen,yes)
        assert(pt.x<0 and math.abs(pt.z)>3,"get behind the three casts")
        local q=Profiles.Get(queen)
        actor.pos=pt
        queen.enter("attack",{attack=true},20*FRAMES)
        assert(not Profiles.AimedAway(actor,queen,q))
        queen.enter("attack",{attack=true},23*FRAMES)
        assert(Profiles.AimedAway(actor,queen,q),"counter after the lanes lock")
        actor.pos=Vector3(2,0,3)
        local cut=Shadow.QueenExit(actor,queen,yes)
        assert(cut.x < -3 and cut.z<2,"cut behind the locked side spawn")
        queen.enter("hit",{busy=true},0)
        queen.canvinecounter=true
        assert(not Profiles.Danger(queen,q))
        queen.sg.statemem.should_counter=true
        assert(Profiles.Danger(queen,q) and Profiles.Impact(queen,q)==27*FRAMES)
        queen.sg.mem={forcetaunt=true}
        assert(not Profiles.Danger(queen,q),"forced taunt overrides the counter")
        queen.enter("taunt",{busy=true},0)
        assert(not Profiles.Danger(queen,q))
        queen.ismodeswitching=true
        assert(Profiles.Danger(queen,q))
        actor.pos=Vector3(8,0,0)
        pt=Shadow.QueenExit(actor,queen,yes)
        assert(pt.x==8 and math.abs(pt.z)>7,"leave the outer lane")
        assert(not Shadow.QueenExit(actor,queen,no),"no straight leg through a wall")
        local Queen=require("wicker_combat_queen")
        local saved=world
        queen.enter("idle")
        do
            world={}
            local runner=creature("charlie_boss_runner",3)
            runner.Physics={GetVelocity=function() return 0,0,0 end,GetMotorVel=function() return 15 end}
            runner.Transform={GetRotation=function() return 0 end}
            runner.enter("pounce",{},6*FRAMES)
            runner.sg.statemem={target=actor,far=true}
            world={runner}
            local path,hazard=Queen.Route(actor,queen,q,yes,false)
            assert(hazard==runner.prefab and path and path:Dist(actor.pos)>5)
            assert(not Queen.Landing(actor,queen,q)(actor.pos))
            runner.sg.statemem.far=false
            assert(not Queen.Unsafe(actor,queen,q,false),"short pounce falls two units short")
            runner.pos.x=5.5
            assert(Queen.Unsafe(actor,queen,q,false))
            runner.enter("pounce",{},11*FRAMES)
            assert(not Queen.Unsafe(actor,queen,q,false),"spent pounce has no contact damage")
            runner.enter("idle")
            assert(not Queen.Unsafe(actor,queen,q,false))
            runner.enter("pounce",{},0)
            runner.sg.statemem={target=actor,far=true,tracking=true}
            runner.pos.x=0
            runner.Transform.GetRotation=function() return 18 end
            assert(Queen.Unsafe(actor,queen,q,false),"runner can still turn toward her")
        end
        do
            world={}
            actor.pos=Vector3(4.1,0,0)
            queen.enter("vine_counterattack",{attack=true},0)
            local path,hazard=Queen.Route(actor,queen,q,yes,false)
            assert(hazard=="vine_counterattack" and path and path.x>9,"reach safety before f19")
            local _,_,trapped=Queen.Route(actor,queen,q,function(_,_,pt)return pt.x<4.5 end,false)
            assert(trapped,"sideways is outside at destination but still inside at impact")
            queen.enter("vine_counterattack",{attack=true},23*FRAMES)
            assert(Queen.Unsafe(actor,queen,q,false),"counter still active after first frame")
            queen.enter("vine_counterattack",{attack=true},39*FRAMES)
            assert(not Queen.Unsafe(actor,queen,q,false))
            queen.enter("hit",{busy=true},0)
            queen.sg.statemem.should_counter=true
            queen.sg.mem.forcetaunt=false
            assert(Queen.Unsafe(actor,queen,q,false))
            queen.sg.mem.forcetaunt=true
            assert(not Queen.Unsafe(actor,queen,q,false))
            queen.enter("idle")
            actor.pos=Vector3(8,0,0)
        end
        local vine=entity("charlie_boss_vines",3,0)
        vine.Physics={GetVelocity=function() return 8,0,0 end}
        vine.Transform={GetRotation=function() return 0 end}
        vine._t=.5
        vine._numloops={value=function() return 3 end}
        world={vine}
        assert(Queen.Unsafe(actor,queen,q,false),"a vine will pin her during the throw")
        local route,source=Queen.Route(actor,queen,q,yes,false)
        assert(source==vine.prefab and (math.abs(route.z)>2 or route.x>13),"leave the track before it arrives")
        local blocked,_,trapped=Queen.Route(actor,queen,q,no,false)
        assert(not blocked and trapped,"no walk left and enough time to escape a pin")
        local safe=Queen.Landing(actor,queen,q)
        assert(not safe(actor.pos) and safe(Vector3(-8,0,0)),"never blink into a vine")
        vine.pos.x=7
        local _,_,tooLate=Queen.Route(actor,queen,q,no,false)
        assert(not tooLate,"the vine will land before quicktele")
        vine.pos.x=3
        vine._emerged={value=yes}
        assert(not Queen.Unsafe(actor,queen,q,false),"a spent vine cannot hit again")
        vine._emerged=nil
        vine._t=3.31
        assert(not Queen.Unsafe(actor,queen,q,false),"the final animation no longer detects")
        local minion=entity("charlie_boss_minion1",4,-5)
        minion.Physics={GetVelocity=function() return 0,0,9 end}
        minion.Transform={GetRotation=function() return -90 end}
        world={minion}
        assert(not Queen.Unsafe(actor,queen,q,false))
        assert(Queen.Unsafe(actor,queen,q,true),"the approach crosses a passing minion")
        minion._targets={[actor]=true}
        assert(not Queen.Unsafe(actor,queen,q,true),"same volley cannot hit twice")
        world={}
        queen.enter("attack",{attack=true},21*FRAMES)
        queen.sg.statemem={rot=0}
        actor.pos=Vector3(4,0,0)
        assert(Queen.Unsafe(actor,queen,q,false),"predict the central hit before the minion exists")
        assert(Queen.Route(actor,queen,q,yes,false))
        assert(not Queen.Route(actor,queen,q,no,false))
        actor.pos=Vector3(-3,0,0)
        assert(not Queen.Unsafe(actor,queen,q,false),"behind the caster")
        queen.enter("attack",{attack=true},38*FRAMES)
        queen.sg.statemem.sideoffs=4
        actor.pos=Vector3(2,0,4)
        assert(not Queen.Unsafe(actor,queen,q,false),"the earlier lane now belongs to the live entity")
        actor.pos=Vector3(2,0,-4)
        assert(Queen.Unsafe(actor,queen,q,false),"the last spawn is opposite the first")
        queen.sg.statemem.rot=90
        actor.pos=Vector3(-4,0,-2)
        assert(Queen.Unsafe(actor,queen,q,false))
        queen.sg.statemem.targets={[actor]=true}
        assert(not Queen.Unsafe(actor,queen,q,false),"a shared victim cannot be hit again")
        world=saved
        actor.pos=here
    end
    abom.IsInArena=yes
    TheWorld.Map.GetCharlieBossArenaCenterXZ=function() return 0,0 end
    do
        local saved,tune,here,there=world,TUNING,actor.pos,abom.pos
        TUNING={SHADOWTHRALL_HANDS_RUNSPEED=8}
        actor.pos,abom.pos=Vector3(0,0,0),Vector3(4.5,0,0)
        abom.enter("attack",{attack=true},3*FRAMES)
        assert(Profiles.TracksHer(actor,abom,Profiles.Get(abom).moves.attack))
        assert(not Shadow.PunchRisk(actor,abom))
        abom.enter("attack",{attack=true},5*FRAMES)
        assert(not Profiles.TracksHer(actor,abom,Profiles.Get(abom).moves.attack))
        assert(Shadow.PunchRisk(actor,abom))
        actor.pos.z=4.7
        assert(not Shadow.PunchRisk(actor,abom))
        actor.pos.z=0
        abom.enter("attack",{attack=true},12*FRAMES)
        assert(not Shadow.PunchRisk(actor,abom),"too late to start a blink")
        abom.enter("idle",{},0)
        world={}
        local hand=creature("shadowthrall_hands",6)
        hand.Transform={GetRotation=function() return 180 end}
        hand.enter("shrouden_run",{attack=true},0)
        assert(Shadow.HandDanger(actor,abom,.58) and not Shadow.HandDanger(actor,abom,.1))
        local step
        local hh={actor=actor,submit=function(a) step=a end}
        assert(not Shadow.HandEscape(hh,abom,no,no,nil))
        assert(Shadow.HandEscape(hh,abom,yes,no,nil) and step.validfn())
        assert(step.wickerStep=="DUEL_HAND_ESCAPE" and math.abs(step.point.z)>2)
        hand.pos.x=-3
        assert(not Shadow.HandDanger(actor,abom,.58),"do not flee a passing hand")
        hand.pos.x=4
        hand.enter("shrouden_run_stop",{},0)
        assert(not Shadow.HandDanger(actor,abom,.58))
        abom.enter("attack",{attack=true},0)
        assert(not step.validfn())
        world,TUNING,actor.pos,abom.pos=saved,tune,here,there
    end
    do
        local old,angle=TheWorld.Map.IsValidTileAtPoint,DEGREES
        DEGREES=math.pi/180
        actor.pos.x=0
        abom.pos.x=10
        abom.enter("teleport_loop",{attack=true},1.2)
        abom.sg.statemem={target=actor,t=1.2}
        abom.pos.x=1
        assert(not Shadow.Braking(actor,abom))
        abom.sg.statemem.t=2.7
        assert(Shadow.Braking(actor,abom))
        assert(Shadow.RecheckWalk({actor=actor,brakeAt=now},abom,Profiles.Get(abom).moves,nil,now-.1))
        abom.sg.statemem.targetpos=Vector3(0,0,0)
        assert(not Shadow.Braking(actor,abom))
        abom.pos.x=10
        assert(not Shadow.Braking(actor,abom))
        abom.enter("teleport_loop",{attack=true},.61)
        abom.sg.statemem={targetpos=Vector3(-2,0,0)}
        local lane=assert(Shadow.FixedLane(actor,abom,yes))
        assert(lane:Dist(abom.sg.statemem.targetpos)>=7 and math.abs(lane.z)>2)
        assert(not Shadow.FixedLane(actor,abom,no))
        assert(not Shadow.BurrowLane(actor,abom,yes),"fixed emergence must use its own exit")
        abom.sg.statemem={target=actor}
        assert(not Shadow.FixedLane(actor,abom,yes),"a chase cannot use the fixed-point dodge")
        local original=actor.Transform
        actor.Transform={GetRotation=function() return 180 end}
        assert(Shadow.BurrowLane(actor,abom,yes).x<0,"run away from the pursuing boss")
        assert(not Shadow.BurrowLane(actor,abom,no),"respect blocked exits")
        abom.enter("teleport_pre",{attack=true},0)
        actor.pos.x,abom.pos.x=10,3
        local away=Shadow.Lane(actor,abom,yes)-actor.pos
        local nearest=math.max(0,math.min(1,(abom.pos-actor.pos):Dot(away)/away:LengthSq()))
        assert((actor.pos+away*nearest):Dist(abom.pos)>4,"the shortcut through gel slows the escape")
        actor.pos.x,abom.pos.x=0,10
        actor.Transform=original
        local inv,hp=actor.components.inventory,abom.components.health
        local function staff(uses)
            return {prefab="orangestaff",components={blinkstaff={},inventoryitem={},
                finiteuses={GetUses=function() return uses end},equippable={IsRestricted=no}}}
        end
        local hand,spare=staff(20),staff(16)
        actor.components.inventory={GetEquippedItem=function() return hand end,
            FindItems=function() return {hand,spare} end}
        abom.components.health={currenthealth=16000}
        assert(not Shadow.SpareBlink(actor,abom),"count the equipped staff once")
        abom.components.health.currenthealth=15750
        assert(Shadow.SpareBlink(actor,abom),"only spend the surplus")
        assert(not Shadow.SpareBlink(actor,abom,40),"reserve two staves during the Queen fight")
        spare.components.inventoryitem.islockedinslot=true
        assert(not Shadow.SpareBlink(actor,abom),"locked charges are unavailable")
        hand=staff(5)
        abom.components.health.currenthealth=50
        assert(not Shadow.SpareBlink(actor,abom),"keep a minimum for the last blast")
        actor.components.inventory,abom.components.health=inv,hp
        abom.sg.statemem=nil
        abom.enter("walk",{})
        abom.canteleport=true
        abom.components.timer={GetTimeLeft=function() return .5 end}
        assert(Shadow.DiveDue(actor,abom),"bomb would land underground")
        abom.components.timer.GetTimeLeft=function() return 4 end
        TheWorld.Map.IsValidTileAtPoint=yes
        assert(not Shadow.DiveDue(actor,abom))
        TheWorld.Map.IsValidTileAtPoint=no
        assert(Shadow.DiveDue(actor,abom),"the edge overrides the burrow timer")
        abom.recharge(2)
        assert(not Shadow.DiveDue(actor,abom),"the attack cooldown still applies")
        abom.recharge(0)
        abom.canteleport,abom.components.timer=nil,nil
        TheWorld.Map.IsValidTileAtPoint,DEGREES=old,angle
    end
    actor.pos.x=15
    abom.pos.x=15
    abom.enter("optic_blast_appear",{attack=true},0)
    assert(Shadow.Lane(actor,abom,yes).x<2,"use the long lane when the beam lands at the edge")
    assert(not Shadow.Lane(actor,abom,no),"no route through obstacles")
    actor.pos.x=0
    abom.enter("idle",{},0)
    world={entity("charliearena_spike",1,0),entity("charliearena_spike",-1,0)}
    local step
    local h={actor=actor,submit=function(a) step=a end}
    do
        local queen=creature("charlie_boss",0)
        queen.IsInArena=yes
        queen.enter("idle",{},0)
        actor.pos.z=-14.5
        assert(Shadow.QueenReturn(h,queen,yes,no,nil) and step.wickerStep=="DUEL_RETURN")
        assert(step.point:Length()<12 and step.validfn())
        queen.enter("attack",{attack=true},0)
        assert(not step.validfn(),"do not cross an incoming cast")
        actor.pos.z=0
        assert(not Shadow.QueenReturn(h,queen,yes,no,nil))
    end
    do
        local saved,angle=world,DEGREES
        DEGREES=math.pi/180
        world={}
        local mouth=creature("shadowthrall_mouth",3.5)
        mouth.Transform={GetRotation=function() return 180 end}
        mouth.enter("shrouden_bite_loop",{},12*FRAMES)
        assert(Shadow.Bite(actor,abom,yes).x<0,"open a gap during the pause before a retarget")
        assert(not Shadow.Bite(actor,abom,no),"reject a blocked lane")
        mouth.enter("shrouden_bite_final",{},0)
        assert(Shadow.Bite(actor,abom,yes).x<0,"dodge the last lunge")
        mouth.enter("shrouden_bite_final",{},7*FRAMES)
        assert(not Shadow.Bite(actor,abom,yes),"the disappearing mouth has spent its last hit")
        world,DEGREES=saved,angle
    end
    abom.pos.x=4
    assert(Shadow.Space(h,abom,yes,no,nil) and step.wickerStep=="DUEL_RANGE")
    assert(step.point:Dist(abom.pos)>10 and step.validfn())
    abom.enter("attack",{attack=true},0)
    assert(not step.validfn(),"a new windup takes precedence over spacing")
    abom.enter("idle",{},0)
    assert(not Shadow.Space(h,abom,no,no,nil),"no unchecked point at an edge")
    assert(not Shadow.Spikes(h,abom,yes),"a spent spike is not an incoming hit")
    world[1].task=true
    world[2].flash=true
    assert(Shadow.Spikes(h,abom,yes) and step.validfn())
    assert(step.point:Dist(world[1].pos)>2 and step.point:Dist(world[2].pos)>4)
    abom.enter("attack",{attack=true},0)
    assert(not step.validfn(),"new attack interrupts spike movement")
    assert(not Shadow.Grab(actor,abom))
    world={entity("shadowthrall_mouth",1,0)}
    assert(Shadow.Grab(actor,abom))
    world={}
    local spell={active=true,lifetime=1,duration=240}
    actor.wormlight={IsValid=yes,components={spell=spell}}
    actor.IsInLight=yes
    assert(Shadow.Lit(actor))
    spell.lifetime=225
    assert(not Shadow.Lit(actor),"restore dark protection before expiry")
    actor.wormlight=nil
    do
        local berry=entity("wormlight")
        local hat=entity("voidclothhat")
        hat.components.armor={condition=300}
        hat.components.equippable={IsRestricted=no}
        local eater=entity("wickerbottom",1)
        eater.sg={HasStateTag=no}
        eater.HasDebuff=yes
        eater.IsInLight=yes
        eater.components.health={GetPercent=function() return 1 end}
        eater.components.eater={CanEat=yes}
        eater.components.inventory={GetEquippedItem=function() return hat end,
            FindItem=function(_,test) if test(berry) then return berry end end}
        eater.components.playeractionpicker={GetInventoryActions=function() return {{invobject=berry}} end}
        local house={actor=eater,reserved=function() return 0 end,findAction=function(list) return list[1] end,
            submit=function(a) step=a end}
        local queen=creature("charlie_boss",0)
        queen.IsInArena=yes
        queen.recharge(2)
        assert(Shadow.Ration(house,queen) and step.wickerStep=="DUEL_LIGHT","worn hat still needs light")
        eater.components.grue={immunity={lunarplanthat=true}}
        assert(not Shadow.Ration(house,queen),"keep berries during actual immunity")
        local bright=entity("lunarplanthat")
        bright.components.armor={GetPercent=function() return .25 end}
        eater.components.inventory.GetEquippedItem=function() return bright end
        eater.components.inventory.FindItem=function(_,test)
            if test(hat) then return hat end
            if test(berry) then return berry end
        end
        assert(Shadow.Ration(house,queen,true) and step.wickerStep=="DUEL_LIGHT","pre-light a failing helm")
        eater.components.grue=nil
        house.reserved=function(_,name) return name=="wormlight" and 1 or 0 end
        assert(not Shadow.Ration(house,queen),"honor a reserved berry")
        world={}
    end
    do
        local queen=creature("charlie_boss",0)
        queen.IsInArena=yes
        queen.recharge(2)
        local life=.29
        queen.components.health.GetPercent=function()return life end
        local wearer=entity("wickerbottom",0)
        local cloak=entity("armor_voidcloth")
        local kits=entity("voidcloth_kit")
        local count=3
        kits.components.stackable={StackSize=function() return count end}
        kits.components.forgerepair={repairmaterial="cloth"}
        cloak.components.forgerepairable={repairable=true,repairmaterial="cloth"}
        cloak.components.armor={condition=200,GetPercent=function(c) return c.condition/800 end}
        cloak.components.equippable={}
        kits.components.inventoryitem={GetGrandOwner=function() return wearer end}
        cloak.components.inventoryitem=kits.components.inventoryitem
        wearer.sg={HasStateTag=no}
        wearer.components.health={GetPercent=function() return 1 end}
        wearer.components.inventory={Has=yes,equipslots={},FindItem=function(_,test) return test(kits) and kits end,
            FindItems=function(_,test) return test(cloak) and {cloak} or {} end}
        wearer.components.playeractionpicker={GetUseItemActions=function(_,target,item,right)
            assert(target==cloak and item==kits and right)
            return {BufferedAction(wearer,target,ACTIONS.REPAIR,item)}
        end}
        local reserve=0
        local house={actor=wearer,reserved=function(_,n) return n=="voidcloth_kit" and reserve or 0 end,
            eachStock=function(_,f) f(kits) end,findAction=function(list) return list[1] end,
            submit=function(a) step=a end}
        cloak.components.armor.condition=450
        local spend=require("wicker_combat_gear").CanSpend
        assert(not Shadow.Repair(house,queen,spend))
        life=.28
        assert(Shadow.Repair(house,queen,spend) and step.validfn())
        local runner=creature("charlie_boss_runner",1)
        world={runner}
        assert(not step.validfn() and not Shadow.Repair(house,queen,spend),"runner interrupts a planned repair")
        world={}
        cloak.components.armor.condition=200
        abom.enter("spawn_loop",{spawning=true})
        assert(Shadow.Repair(house,abom,require("wicker_combat_gear").CanSpend) and step.validfn() and not step.wickerEffect)
        reserve=3
        assert(not step.validfn(),"a reservation added mid-repair wins")
        assert(not Shadow.Repair(house,abom,require("wicker_combat_gear").CanSpend))
        reserve=0
        abom.enter("attack",{attack=true})
        assert(not step.validfn() and not Shadow.Repair(house,abom,require("wicker_combat_gear").CanSpend),"cancel at the next attack")
        abom.enter("idle")
        abom.recharge(2)
        assert(Shadow.Repair(house,abom,require("wicker_combat_gear").CanSpend))
        step.success()
        assert(not step.wickerEffect,"a callback alone proves nothing")
        assert(Shadow.Repair(house,abom,require("wicker_combat_gear").CanSpend))
        cloak.components.armor.condition=800
        count=2
        step.success()
        assert(step.wickerEffect and not Shadow.Repair(house,abom,require("wicker_combat_gear").CanSpend),"native repair consumed exactly one kit")
        abom.recharge(0)
    end
    actor.IsInLight=nil
    do
        local oldMap,oldSanity,oldTuning=TheWorld.Map,actor.components.sanity,TUNING
        local oldHeld=held
        local oldPoint=actor.components.playeractionpicker.GetPointActions
        local reserve=0
        TUNING={SANITY_MED=15}
        actor.components.sanity={current=150}
        held={prefab="orangestaff",components={finiteuses={GetUses=function() return 2 end},blinkstaff={}}}
        actor.components.playeractionpicker.GetPointActions=function()
            return {{action=ACTIONS.BLINK,AddSuccessAction=function(a,fn) a.success=fn end}}
        end
        ACTIONS.BLINK={id="BLINK"}
        TheWorld.Map={GetCharlieBossArenaCenterXZ=oldMap.GetCharlieBossArenaCenterXZ,
            IsPointInCharlieBossArena=yes,IsPassableAtPoint=yes,IsAboveGroundAtPoint=yes,IsGroundTargetBlocked=yes}
        h.reserved=function() return reserve end
        h.findAction=function(list) return list[1] end
        abom.pos.x=0
        assert(not Shadow.Blink(h,abom,no),"no legal landing")
        local saved=world
        abom.enter("optic_blast_appear",{attack=true},0)
        assert(Shadow.BeamRun(actor,abom,yes) and not Shadow.BeamRun(actor,abom,no))
        abom.enter("optic_blast_appear",{attack=true},14*FRAMES)
        assert(not Shadow.BeamRun(actor,abom,yes),"cannot cover the initial gap late")
        abom.enter("optic_blast_loop",{attack=true},0)
        assert(not Shadow.BeamRun(actor,abom,yes),"do not wait in the active sweep")
        local pillar=entity("charliearena_spike",10,13)
        world={pillar}
        TheWorld.Map.IsGroundTargetBlocked=function(_,pt) return pt.x~=13 or pt.z~=13 end
        abom.enter("optic_blast_appear",{attack=true})
        assert(Shadow.Blink(h,abom,no) and step.wickerLanding.x==13 and step.validfn())
        pillar.flash=.01
        assert(not step.validfn(),"a quiet landing can become unsafe before the cast")
        h.blinkAfter=0
        assert(not Shadow.Blink(h,abom,no),"do not land beside an exploding spike")
        world=saved
        TheWorld.Map.IsGroundTargetBlocked=no
        local find=actor.components.inventory.FindItem
        local spare={prefab="orangestaff",components={finiteuses={GetUses=function() return 20 end},
            blinkstaff={},equippable={IsRestricted=no},inventoryitem={}}}
        actor.components.inventory.FindItem=function(_,test) return test(spare) and spare end
        actor.pos.x=11
        abom.canopticblast=true
        abom.enter("attack_loop",{attack=true},.2)
        abom.sg.statemem={summonprefab="shadowthrall_mouth"}
        abom.components.timer={GetTimeLeft=function() return 7 end}
        assert(not Shadow.MouthVolley(actor,abom))
        abom.components.timer.GetTimeLeft=function() return 1.5 end
        assert(Shadow.MouthVolley(actor,abom))
        abom.sg.statemem.summonprefab="shadowthrall_hands"
        assert(not Shadow.MouthVolley(actor,abom))
        abom.sg.statemem.summonprefab="shadowthrall_mouth"
        local from,initial=actor.pos,world
        actor.pos,world=Vector3(-4,0,0),{}
        abom.enter("attack",{attack=true},5*FRAMES)
        assert(Shadow.PunchBlink(h,abom,no,true))
        assert(step.wickerStep=="DUEL_PUNCH_BLINK" and step.wickerLanding.x>5.9
            and step.wickerLanding:Dist(actor.pos)<12,"stay near the back of the locked portal")
        h.blinkAfter=0
        TheWorld.Map.IsGroundTargetBlocked=function(_,pt) return pt:Dist(abom.pos)<7 end
        assert(Shadow.PunchBlink(h,abom,no,true) and step.wickerLanding:Dist(actor.pos)>=12,"fall back at a wall")
        h.blinkAfter=0
        TheWorld.Map.IsGroundTargetBlocked=no
        actor.pos,world=from,initial
        abom.enter("attack_loop",{attack=true},.2)
        abom.sg.statemem={summonprefab="shadowthrall_mouth"}
        local caster=entity("charlie_boss",0,0)
        caster.IsInArena=yes
        assert(not Shadow.Blink(h,caster,no,false,true,false,no),"all destinations unsafe")
        assert(Shadow.Blink(h,caster,no,false,true,false,function(pt) return pt.z<0 end))
        assert(step.wickerStep=="DUEL_VINE_BLINK" and step.wickerLanding.z<0)
        h.blinkAfter=0
        assert(Shadow.Blink(h,abom,no,false,true,true) and step.wickerLanding.x<0)
        assert(step.wickerStep=="DUEL_MOUTH_BLINK")
        step.success()
        assert(h.blinkAfter>now+1 and h.blinkAfter<now+1.2)
        actor.pos.x,h.blinkAfter=0,0
        abom.enter("idle",{})
        abom.canopticblast,abom.sg.statemem,abom.components.timer=nil,nil,nil
        assert(Shadow.Blink(h,abom,no,true) and step.wickerStep=="DUEL_BURROW_BLINK","20 spare charges")
        h.blinkAfter=0
        abom.enter("teleport_loop",{attack=true},1.3)
        abom.sg.statemem={target=actor,t=2.7}
        assert(Shadow.Blink(h,abom,no,true) and math.abs(step.wickerLanding:Dist(abom.pos)-7.5)<.01)
        h.blinkAfter=0
        abom.enter("teleport_pst",{attack=true},.1)
        local emerge=Profiles.Get(abom)
        assert(Shadow.RecheckWalk(h,abom,emerge.moves,emerge.moves.teleport_loop,now))
        assert(Profiles.ThreatRadius(actor,abom,emerge)==6)
        abom.sg.statemem=nil
        abom.enter("idle",{})
        spare.components.inventoryitem.islockedinslot=true
        assert(not Shadow.Blink(h,abom,no,true),"save the last five usable charges for the wide beam")
        actor.components.inventory.FindItem=find
        assert(Shadow.Blink(h,abom,no) and step.wickerLanding:Length()>=12 and step.validfn())
        assert(h.blinkAfter<=GetTime()+.5,"an interrupted blink leaves time to react to the next beam")
        reserve=1
        assert(not step.validfn(),"honour a new reservation before casting")
        reserve=0
        h.blinkAfter=0
        actor.pos.z=12
        abom.enter("optic_blast_loop",{attack=true},.9)
        abom.canwideblast=true
        abom.sg.statemem={speedmult=.85}
        assert(not Shadow.Blink(h,abom,no),"do not spend a second cast before the beam can catch up")
        actor.pos.z=10
        abom.enter("optic_blast_loop",{attack=true},1.9)
        abom.sg.statemem={speedmult=.68}
        assert(Shadow.RecheckWalk(h,abom,Profiles.Get(abom).moves,Profiles.Get(abom).moves.optic_blast_loop,now-.2),
            "make room before the beam widens")
        abom.enter("optic_blast_loop",{attack=true},81*FRAMES)
        abom.sg.statemem={wide=true,speedmult=.37}
        actor.pos.z=11.5
        assert(Shadow.Blink(h,abom,no),"speed resets in the middle of the cast window")
        h.blinkAfter=0
        abom.enter("optic_blast_loop",{attack=true},113*FRAMES)
        assert(not Shadow.Blink(h,abom,no),"too little time left for a second crossing")
        abom.canwideblast,abom.sg.statemem=nil,nil
        actor.pos.z=11
        abom.enter("optic_blast_loop",{attack=true},2.3)
        assert(not Shadow.Blink(h,abom,no),"keep the charge when the narrow sweep is nearly over")
        abom.canwideblast=true
        assert(Shadow.RecheckWalk(h,abom,Profiles.Get(abom).moves,Profiles.Get(abom).moves.optic_blast_loop,now-.4),
            "an extended beam still has time to close in")
        abom.canwideblast=nil
        abom.enter("optic_blast_loop",{attack=true},1.8)
        local moves=Profiles.Get(abom).moves
        assert(Shadow.RecheckWalk(h,abom,moves,moves.optic_blast_appear,now),"the beam has started sweeping")
        assert(not Shadow.RecheckWalk(h,abom,moves,moves.optic_blast_loop,now))
        assert(Shadow.RecheckWalk(h,abom,moves,moves.optic_blast_loop,now-.4),"retry across a long walking leg")
        assert(Shadow.Blink(h,abom,no))
        step.success()
        assert(h.blinkAfter>GetTime()+1 and h.blinkAfter<GetTime()+1.5,"space the second crossing before contact")
        assert(not Shadow.Blink(h,abom,no),"do not recast while crossing")
        assert(not Shadow.RecheckWalk(h,abom,moves,moves.optic_blast_loop,now-.4),"keep moving during cooldown")
        h.blinkAfter=0
        actor.pos.z=18.5
        assert(Shadow.AtEdge(actor,abom) and not Shadow.Blink(h,abom,no),"edge is far from the beam")
        assert(Shadow.Blink(h,abom,no,false,true) and step.wickerStep=="DUEL_EDGE_BLINK")
        assert(step.wickerLanding:Dist(abom.pos)>8)
        actor.pos.z=0
        assert(not Shadow.AtEdge(actor,abom))
        held=oldHeld
        actor.components.playeractionpicker.GetPointActions=oldPoint
        TheWorld.Map,actor.components.sanity,TUNING=oldMap,oldSanity,oldTuning
    end
    TheWorld.Map.GetCharlieBossArenaCenterXZ=nil
    reset()
    local scion=creature("alterguardian_phase4_lunarrift",7)
    local sp=Profiles.Get(scion)
    scion.enter("dash_pre",{attack=true},1.3)
    local radial=Duel.DodgePoint(actor,scion,sp)
    assert(radial.x<0 and math.abs(radial.z)<.1)
    scion.enter("dash_pre",{attack=true},1.91)
    local dodge=Duel.DodgePoint(actor,scion,sp)
    assert(math.abs(dodge.z)>math.abs(dodge.x),"break across the dash at frame 57")
    reset()
end
-- Klaus uses its native hit range. firstHit alone does not make an
-- attack an ice-spike ring with a fixed radius.
do
    local klaus=creature("klaus",4)
    local kp=Profiles.Get(klaus)
    assert(kp.moves.attack.firstHit==16)
    Duel.Assess(h,klaus,kp,kit()())
    local gem=creature("deer_red",2)
    klaus.components.commander={IsSoldier=function(_,e) return e==gem end}
    assert(Profiles.Own(klaus,gem))
    assert(not Profiles.Own(klaus,creature("deer_blue",3)))
    assert(not Duel.Minion(h,klaus,kit()()))
    local eye=creature("eyeofterror",8)
    eye.enter("arrive",{busy=true},.4)
    eye.components.health.IsInvincible=yes
    local acted,why=Duel.Work(h,eye,kit())
    assert(not acted and why=="waiting for landing")
    local isClear=TheWorld.Pathfinder.IsClear
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,gx,gy,gz)
        -- The straight approach is blocked but both flanks are walkable.
        return math.abs(z)>1 or math.abs(gz)>1
    end
    local flank=assert(Duel.EyeRejoin(actor,eye))
    assert(math.abs(flank.z)>1 and flank:Dist(eye:GetPosition())<8)
    TheWorld.Pathfinder.IsClear=function(_,x,y,z,gx) return gx<=0 end
    assert(not Duel.EyeRejoin(actor,eye),"do not walk away forever when the shore is blocked")
    TheWorld.Pathfinder.IsClear=isClear
    local ep=Profiles.Get(eye)
    assert(ep.commit.phases.night and not ep.commit.phases.day)
    assert(Profiles.Get(creature("twinofterror1",8)).commit.key=="twins")
    eye.IsInLimbo=no
    local saved=TheWorld.state
    TheWorld.state={isnight=true}
    eye.enter("charge_pst",{busy=true})
    assert(not Profiles.Danger(eye,ep) and not ep.commit.withdraw(actor,eye))
    eye.sg.statemem={mouthcharge=true}
    assert(Profiles.Danger(eye,ep))
    eye.enter("flyaway",{leaving=true})
    assert(ep.commit.withdraw(actor,eye)=="departure")
    eye.enter("idle")
    TheWorld.state.isnight=false
    assert(ep.commit.withdraw(actor,eye)=="departure")
    TheWorld.state=saved
    local egg=creature("eyeofterror_mini_grounded",1)
    egg.components.combat.target=nil
    local mini=creature("eyeofterror_mini",2)
    local soldier=egg
    eye.components.commander={IsSoldier=function(_,e) return e==soldier end,
        GetAllSoldiers=function() return {mini,egg} end}
    local combat=actor.components.combat
    local old=combat.CalcAttackRangeSq
    combat.CalcAttackRangeSq=function() return 2.5^2 end
    combat.CanTarget,combat.IsAlly=yes,no
    assert(not Profiles.Own(eye,mini) and #Profiles.Minions(eye,actor)==1)
    assert(Duel.Minion(h,eye,kit()()) and submitted.target==egg and submitted.validfn())
    soldier=mini
    assert(not submitted.validfn(),"egg hatched before the buffered hit")
    assert(Duel.Minion(h,eye,kit()()) and submitted.target==mini and submitted.validfn())
    combat.IsAlly=yes
    assert(not submitted.validfn())
    local live=require("wicker_commitment_live")
    local before=TheWorld.components
    local c={boss="eyeofterror"}
    TheWorld.components={wicker_survivor={commitment=c}}
    live.Bind(c,eye)
    combat.IsAlly=no
    soldier=nil
    assert(not Profiles.Own(eye,mini) and Profiles.PackIntruder(actor,eye,mini))
    assert(Duel.Minion(h,eye,kit()()) and submitted.target==mini and submitted.validfn())
    mini.components.combat.target=nil
    assert(not submitted.validfn(),"stop when a detached mini no longer attacks")
    local dog=creature("hound",3)
    assert(Profiles.PackIntruder(actor,eye,dog))
    dog.components.follower={leader=actor}
    assert(not Profiles.PackIntruder(actor,eye,dog))
    dog.components.follower=nil
    live.Unbind(c)
    assert(not Profiles.PackIntruder(actor,eye,dog))
    local guardian=creature("alterguardian_phase3",6)
    c.boss="celestial_champion"
    live.Bind(c,guardian)
    assert(Profiles.PackIntruder(actor,guardian,dog))
    local find=TheSim.FindEntities
    TheSim.FindEntities=function() return {dog} end
    assert(Duel.Minion(h,guardian,kit()()) and submitted.target==dog and submitted.validfn())
    dog.components.combat.target=guardian
    assert(not submitted.validfn() and not Profiles.PackIntruder(actor,guardian,dog))
    dog.components.combat.target=actor
    dog.components.follower={leader=actor}
    assert(not submitted.validfn())
    dog.components.follower=nil
    combat.IsAlly=yes
    assert(not submitted.validfn())
    combat.IsAlly=no
    live.Unbind(c)
    assert(not submitted.validfn())
    TheSim.FindEntities=find
    TheWorld.components=before
    combat.CalcAttackRangeSq,combat.IsAlly,combat.CanTarget=old,nil,nil
    reset()
end
-- A landed leg blocks a straight ray from actor to destination. Go
-- around the collider before waiting in the actual vanilla shadow.
do
    local savedUtil=package.loaded["prefabs/wagboss_util"]
    local savedFind=TheSim.FindEntities
    local savedTuning=TUNING
    TUNING={ALTERGUARDIAN_PHASE4_LUNARRIFT_DEAGGRO_DIST=24}
    local leg=entity("wagboss_robot_leg",5,0)
    local scion=creature("alterguardian_phase4_lunarrift",-4)
    scion.enter("supernova",{busy=true},0)
    package.loaded["prefabs/wagboss_util"]={
        IsSupernovaBlockedAtXZ=function(_,_,x,z) return x>5 and math.abs(z)<1 end,
        FindSupernovaBlockersNearXZ=function()return {leg} end}
    TheSim.FindEntities=function()return {leg} end
    local profile=Profiles.Get(scion)
    assert(Duel.Escape(h,scion,profile))
    assert(math.abs(submitted.point.z)>2,"do not walk through a leg")
    actor.pos=Vector3(7,0,0)
    local act,why=Duel.Escape(h,scion,profile)
    assert(not act and why=="out of its reach")
    TheSim.FindEntities=savedFind
    TUNING=savedTuning
    package.loaded["prefabs/wagboss_util"]=savedUtil
    reset()
end
do
    local old=actor.components.combat.CanTarget
    actor.components.combat.CanTarget=yes
    local boss=creature("stalker_atrium",5)
    local food=creature("stalker_minion1",2)
    local channel=creature("shadowchanneler",1)
    food.tags.stalkerminion=true
    food.replica={} channel.replica={}
    local profile={hit=32,clear=function() return {channel,food} end,only=no}
    assert(Duel.Clear(h,boss,profile,kit()()))
    assert(submitted.target==food and submitted.action==ACTIONS.ATTACK)
    local staff=entity("staff_lunarplant")
    local uses=4
    staff.components={weapon={},equippable={},finiteuses={GetUses=function() return uses end}}
    local inv=actor.components.inventory
    inv.FindItems=function(_,fn) return fn(staff) and {staff} or {} end
    h.reserved=function()return 0 end
    food.pos.x=6
    local acted=Duel.Clear(h,boss,profile,kit()())
    assert(not acted or submitted.invobject~=staff,"no ranged attacks on woven shadows")
    food.components.health.IsInvincible=yes
    channel.replica.combat={CanBeAttacked=no}
    assert(not Duel.Clear(h,boss,profile,kit()()),"an immune minion and an invisible channeler cannot be attacked")
    food.components.health.IsInvincible=no
    local leg=TheWorld.Pathfinder.IsClear
    TheWorld.Pathfinder.IsClear=no
    food.pos.x=12
    assert(not Duel.Clear(h,boss,profile,kit()()),"no chase through a wall")
    TheWorld.Pathfinder.IsClear=leg
    inv.FindItems=nil
    h.reserved=nil
    actor.components.combat.CanTarget=old
    reset()
end
-- Temperature meals use real residual heat, no reserved supplies,
-- no overlapping belly effects and no eating through an attack.
do
    local v=creature("stalker_atrium",12)
    local profile={commit={},hit=32}
    local c=actor.components
    local inv=c.inventory
    local food=entity("pepperpopper")
    local e={temperaturedelta=40,temperatureduration=15,chill=.1,GetHealth=function()return 30 end}
    food.components.edible=e
    local oldState=TheWorld.state
    TheWorld.state={temperature=10}
    local oldPicker=c.playeractionpicker
    ACTIONS.EAT={id="EAT"}
    c.playeractionpicker={GetInventoryActions=function()return {{action=ACTIONS.EAT}} end}
    c.eater={CanEat=yes}
    c.temperature={current=3,rate=-1}
    inv.FindItems=function(_,fn) return fn(food) and {food} or {} end
    h.reserved=function()return 0 end
    assert(Duel.Heal(h,v,profile) and submitted.wickerStep=="DUEL_TEMP")
    c.temperature.bellytemperaturedelta=20
    assert(not Duel.Heal(h,v,profile))
    c.temperature.bellytemperaturedelta=nil
    e.chill=1
    assert(not Duel.Heal(h,v,profile))
    e.chill=0
    c.temperature.current=68
    c.temperature.rate=1
    assert(not Duel.Heal(h,v,profile))
    e.temperaturedelta=-40
    assert(Duel.Heal(h,v,profile))
    do
        local ant=creature("antlion",3)
        food.prefab="frozenbananadaiquiri"
        ant.enter("summonspikes",{attack=true},0)
        assert(not Duel.Heal(h,ant,Profiles.Get(ant)))
        ant.enter("summonspikes_pst",{attack=true},.1)
        assert(Duel.Heal(h,ant,Profiles.Get(ant)) and submitted.validfn(submitted))
        c.temperature.bellytemperaturedelta=-40
        assert(not submitted.validfn(submitted))
        c.temperature.bellytemperaturedelta=nil
        ant.enter("summonspikes",{attack=true},0)
        assert(not submitted.validfn(submitted))
        world[#world]=nil
        food.prefab="pepperpopper"
    end
    h.reserved=function()return 1 end
    inv.equipslots={}
    h.eachStock=function(_,fn)fn(food)end
    assert(not Duel.Heal(h,v,profile))
    h.reserved=function()return 0 end
    v.enter("attack",{attack=true},0)
    assert(not Duel.Heal(h,v,profile))
    local giant=creature("deerclops",12)
    local oldDebuff=actor.HasDebuff
    actor.HasDebuff=no
    TheWorld.state.temperature=-5
    c.temperature.current,c.temperature.rate=9,-1
    local healthPct,sanity=c.health.GetPercent,c.sanity
    c.health.GetPercent=function() return 1 end
    c.sanity={current=70}
    food.prefab="mitegland"
    e.temperaturedelta=0
    assert(not Duel.Heal(h,giant,Profiles.Get(giant)))
    food.prefab="firenettles_dried"
    local prior,hunt=h.duel,{v=giant}
    h.duel=hunt
    assert(Duel.Heal(h,giant,Profiles.Get(giant)) and submitted.wickerStep=="DUEL_TEMP")
    assert(submitted.validfn(submitted),"a regular Deerclops fight has no commitment")
    h.duel={v=giant}
    assert(not submitted.validfn(submitted),"abandon a meal from an interrupted duel")
    h.duel=hunt
    h.reserved=function()return 1 end
    assert(not submitted.validfn(submitted),"do not consume newly reserved food")
    h.reserved=function()return 0 end
    c.temperature.current=18
    assert(not submitted.validfn(submitted),"no longer cold")
    c.temperature.current=9
    local bear=creature("bearger",12)
    bear.tags.hibernation=true
    h.duel={v=bear}
    local immunity=false
    actor.HasDebuff=function(_,tag) return tag=="shroomsleepimmunity" and immunity end
    assert(not Duel.Heal(h,bear,Profiles.Get(bear)),"cake before nettles")
    immunity=true
    assert(Duel.Heal(h,bear,Profiles.Get(bear)) and submitted.wickerStep=="DUEL_TEMP" and submitted.validfn(submitted))
    immunity=false
    assert(not submitted.validfn(submitted),"lost sleep protection before the bite")
    world[#world]=nil
    h.duel=prior
    actor.HasDebuff=yes
    assert(not Duel.Heal(h,giant,Profiles.Get(giant)))
    actor.HasDebuff=no
    local varg=creature("mutatedwarg",3)
    local left=3
    varg.components.timer={GetTimeLeft=function(_,name) return name=="stagger" and left or 6 end}
    varg.enter("stagger_idle",{staggered=true,busy=true},.1)
    TheWorld.state.temperature=32
    assert(not Duel.Heal(h,varg,Profiles.Get(varg)))
    c.temperature.current=1
    assert(Duel.Heal(h,varg,Profiles.Get(varg)) and submitted.wickerStep=="DUEL_TEMP")
    left=.2
    assert(not Duel.Heal(h,varg,Profiles.Get(varg)))
    left=3
    actor.HasDebuff=yes
    assert(not Duel.Heal(h,varg,Profiles.Get(varg)))
    actor.HasDebuff=no
    TheWorld.state.temperature=-5
    c.temperature.current=9
    giant.enter("laserbeam",{busy=true},.3)
    assert(not Duel.Heal(h,giant,Profiles.Get(giant)))
    actor.HasDebuff=oldDebuff
    c.health.GetPercent,c.sanity=healthPct,sanity
    inv.FindItems=nil
    inv.equipslots=nil
    h.reserved,h.eachStock=nil,nil
    c.temperature,c.eater=nil,nil
    TheWorld.state=oldState
    c.playeractionpicker=oldPicker
    reset()
end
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
actor.HasDebuff=function(_,name)return name=="shroomsleepimmunity" end
assert(not bp.refuse(bearger,actor),"actual immunity permits the duel")
bearger.enter("yawn",{yawn=true,busy=true},0)
assert(Profiles.Danger(bearger,bp) and Profiles.HitFrames(bearger,bp)==50)
assert(Profiles.ThreatRadius(actor,bearger,bp)==9)
actor.HasDebuff=nil
bearger.enter("idle",{},0)
bearger.tags.hibernation=nil
do
    local queen=creature("spiderqueen",9)
    local profile=Profiles.Get(queen)
    for _,name in ipairs({"birth","poop_pre","poop_loop","poop_pst"}) do
        queen.enter(name,{busy=true,nointerrupt=true},.1)
        assert(Profiles.Open(queen,profile) and not Profiles.Danger(queen,profile))
    end
    queen.enter("attack",{attack=true},0)
    assert(Profiles.Danger(queen,profile) and not Profiles.Open(queen,profile))
    queen.enter("idle",{},0)
    local c=queen.components.combat
    h.duel={v=queen}
    c.target=nil
    c.lastattacker=actor
    c.lastwasattackedtime=now
    assert(Duel.QueenGap(h,queen))
    c.target=entity("another_player")
    assert(not Duel.QueenGap(h,queen))
    c.target=nil
    c.lastwasattackedtime=now-5
    assert(not Duel.QueenGap(h,queen))
    actor._wickerWindupBy,actor._wickerWindupTime=queen,now
    assert(Duel.QueenGap(h,queen),"the recent swing is still live even after a successful dodge")
    actor._wickerWindupBy,actor._wickerWindupTime=nil,nil
    c.lastwasattackedtime=now
    c.lastattacker=nil
    assert(not Duel.QueenGap(h,queen))
    h.duel=nil
    world[#world]=nil
end
do
    local boss,dog=creature("deerclops",5),creature("hound",6)
    local combat=actor.components.combat
    local ally,target,reach,hand=combat.IsAlly,combat.CanTarget,combat.CalcAttackRangeSq,held
    combat.IsAlly,combat.CanTarget,combat.CalcAttackRangeSq=no,yes,function() return 2.5^2 end
    held=weapon
    local origin=actor.pos
    actor.pos=Vector3(0,0,0)
    boss.recharge(.45)
    assert(not Duel.Minion(h,boss,kit()()),"no long intercept near the next swing")
    boss.recharge(2)
    assert(Duel.Minion(h,boss,kit()()) and submitted.target==dog and submitted.validfn())
    boss.enter("attack",{attack=true},.1)
    assert(not submitted.validfn() and not Duel.Minion(h,boss,kit()()),"cancel the intercept on a swing")
    dog.pos.x=2
    dog.enter("attack",{attack=true},.7)
    local bite=dog.components.combat
    bite.target=nil
    bite.IsRecentTarget=function(_,v) return v==actor end
    bite.lastdoattacktime=now-.3
    assert(not Profiles.PackIntruder(actor,boss,dog))
    bite.lastattacker,bite.lastwasattackedtime=actor,now-.2
    assert(Profiles.PackIntruder(actor,boss,dog))
    bite.target=boss
    assert(not Profiles.PackIntruder(actor,boss,dog))
    combat.IsAlly,combat.CanTarget,combat.CalcAttackRangeSq,held=ally,target,reach,hand
    actor.pos=origin
    world[#world]=nil
    world[#world]=nil
end
do
    local boss,dog=creature("moose",5),creature("hound",2)
    local combat=actor.components.combat
    local ally,target=combat.IsAlly,combat.CanTarget
    combat.IsAlly,combat.CanTarget=no,yes
    assert(Profiles.PackIntruder(actor,boss,dog))
    dog.prefab="icehound"
    assert(not Profiles.PackIntruder(actor,boss,dog),"beside a giant that hurts, its chill does too")
    boss.prefab="lordfruitfly"
    assert(Profiles.PackIntruder(actor,boss,dog),"an ice hound belongs to the fruit fly's fight")
    dog.prefab,boss.prefab="hound","moose"
    dog.pos.x=16
    assert(not Profiles.PackIntruder(actor,boss,dog) and Profiles.PackIntruder(actor,boss,dog,true))
    dog.pos.x=23
    assert(not Profiles.PackIntruder(actor,boss,dog,true))
    dog.pos.x=2
    dog.components.follower={leader=boss}
    assert(not Profiles.PackIntruder(actor,boss,dog))
    dog.components.follower=nil
    boss.components.combat.target=nil
    assert(not Profiles.PackIntruder(actor,boss,dog))
    boss.components.combat.target=actor
    dog.components.combat.target=nil
    assert(not Profiles.PackIntruder(actor,boss,dog))
    dog.enter("taunt",{busy=true},.2)
    local c=dog.components.combat
    c.lastdoattacktime=now-1
    c.IsRecentTarget=function(_,target) return target==actor end
    assert(Profiles.PackIntruder(actor,boss,dog))
    c.target=boss
    assert(not Profiles.PackIntruder(actor,boss,dog))
    boss.prefab="antlion"
    assert(not Profiles.PackIntruder(actor,boss,dog))
    c.lastattacker,c.lastwasattackedtime=actor,now-1
    assert(Profiles.PackIntruder(actor,boss,dog))
    dog.pos.x=5
    assert(not Profiles.PackIntruder(actor,boss,dog))
    dog.pos.x=2
    c.lastwasattackedtime=now-5
    assert(not Profiles.PackIntruder(actor,boss,dog))
    c.lastwasattackedtime=now-1
    c.target=dog
    assert(not Profiles.PackIntruder(actor,boss,dog))
    c.target=nil
    c.lastdoattacktime=now-4
    assert(not Profiles.PackIntruder(actor,boss,dog))
    c.lastdoattacktime=now-1
    c.IsRecentTarget=no
    assert(not Profiles.PackIntruder(actor,boss,dog))
    combat.IsAlly,combat.CanTarget=ally,target
    world[#world]=nil
    world[#world]=nil
end
do
    local Varg=require("wicker_combat_varg")
    assert(Varg.BreathWindow("flamethrower_pre",9*FRAMES))
    assert(not Varg.BreathWindow("flamethrower_pre",10*FRAMES))
    assert(not Varg.BreathWindow("flamethrower_loop",0))
    assert(Varg.CanRead(.9,13.6,5.5))
    assert(not Varg.CanRead(.2,3,5.5) and not Varg.CanRead(1.5,14,5.5))
    local origin,here=Vector3(0,0,0),Vector3(3,0,0)
    local pack={Vector3(30,0,0),Vector3(-30,0,0)}
    local incoming={Vector3(12,0,1)}
    local draw=Varg.Draw(origin,here,incoming,yes)
    assert(draw and draw.x>here.x and draw:Dist(incoming[1])<here:Dist(incoming[1]))
    assert(not Varg.Draw(origin,here,incoming,no))
    assert(not Varg.Draw(origin,Vector3(7,0,0),incoming,yes))
    assert(not Varg.Draw(origin,here,pack,yes))
    assert(not Varg.Draw(origin,here,{},yes))
    local turn=Varg.Turn(origin,here,incoming,4,yes)
    assert(turn and turn.z<0 and math.abs(turn:Length()-4)<.01)
    assert(Varg.Turn(origin,here,incoming,4,function(q) return q.z>0 end).z>0)
    assert(not Varg.Turn(origin,here,incoming,4,no))
    assert(not Varg.Turn(origin,here,{Vector3(-8,0,0)},4,yes))
    assert(not Varg.Turn(origin,here,{},4,yes))
    assert(not Varg.Turn(origin,Vector3(1,0,0),incoming,4,yes))
    local landing=Varg.Space(origin,here,pack,yes)
    assert(landing and math.abs(landing.x)<1 and math.abs(landing:Length()-13.6)<.01)
    assert(not Varg.Space(origin,here,pack,no))
    assert(not Varg.Space(origin,here,{},yes))
    local meal=assert(Varg.MealPoint(origin,here,{Vector3(5,0,0),Vector3(3,0,1)},yes))
    assert(meal.x<0 and meal:Length()<10 and meal:Dist(here)>8)
    assert(not Varg.MealPoint(origin,here,pack,no))
    assert(not Varg.MealPoint(origin,here,{},yes))
    local boss,dog=creature("mutatedwarg",3),creature("hound",6)
    do
        local original=TUNING
        TUNING={WARG_TARGETRANGE=10}
        local reader=entity("wickerbottom",16.6,0)
        reader.sg={HasStateTag=no}
        reader.components.health={GetPercent=function() return 1 end}
        reader._wickerVargLanding={boss=boss,expires=now+2.5,spaced=true}
        local step
        local house={actor=reader,submit=function(a) step=a end}
        assert(not Varg.Refocus(house,boss,yes),"never chase a new target")
        boss.components.combat.target=nil
        assert(not Varg.Refocus(house,boss,no),"blocked lane")
        assert(Varg.Refocus(house,boss,yes) and step.wickerStep=="DUEL_VARG_REFOCUS" and step.validfn())
        assert(step.point:Dist(boss.pos)<10 and not Varg.Refocus(house,boss,yes),"do not spam a pending approach")
        local prior=now
        now=now+.3
        reader.sg.currentstate={name="quicktele"}
        assert(not Varg.Refocus(house,boss,yes),"wait for the landing animation")
        reader.sg.currentstate.name="idle"
        assert(Varg.Refocus(house,boss,yes),"retry a canceled walk after landing")
        step.success()
        now=now+.3
        assert(not Varg.Refocus(house,boss,yes),"one completed approach per cast")
        now=prior
        boss.components.combat.target=dog
        assert(not step.validfn(),"leave a retargeted Varg alone")
        boss.components.combat.target=actor
        TUNING=original
    end
    local before=now
    local hold={}
    local cd=2.5
    boss.components.timer={GetTimeLeft=function(_,name) assert(name=="flamethrower_cd") return cd end}
    assert(Varg.LeadWindow(actor,boss))
    cd=1.5
    assert(not Varg.LeadWindow(actor,boss))
    cd=4
    assert(not Varg.LeadWindow(actor,boss))
    cd=2.5
    boss.enter("attack",{attack=true})
    assert(not Varg.LeadWindow(actor,boss))
    boss.enter("idle")
    assert(not Varg.Hold(hold,boss,nil))
    assert(Varg.Hold(hold,boss,dog))
    now=before+.4
    assert(Varg.Hold(hold,boss,dog))
    now=before+.5
    assert(not Varg.Hold(hold,boss,dog))
    assert(not Varg.Hold(hold,boss,{}))
    now=before+1.6
    assert(Varg.Hold(hold,boss,{}))
    now=before
    local combat=actor.components.combat
    local ally,target=combat.IsAlly,combat.CanTarget
    combat.IsAlly,combat.CanTarget=no,yes
    dog.components.follower={leader=boss}
    dog.components.combat.target=boss
    assert(Profiles.VargHound(actor,boss,dog))
    dog.components.sleeper={IsAsleep=yes}
    assert(not Profiles.VargHound(actor,boss,dog))
    dog.components.sleeper=nil
    dog.components.follower.leader=actor
    assert(not Profiles.VargHound(actor,boss,dog))
    dog.components.follower=nil
    dog.prefab="mutatedhound"
    assert(Profiles.VargHound(actor,boss,dog))
    do
        local saved,oldPos,oldSG=world,actor.pos,actor.sg
        world={dog}
        dog.components.combat.target=actor
        dog.IsInLimbo=no
        dog.entity={IsVisible=yes}
        dog.pos.x=14
        boss.Transform={GetWorldPosition=function() return boss.pos:Get() end}
        boss.components.leader={followers={}}
        actor.pos,actor.sg=Vector3(6,0,0),{HasStateTag=no}
        local step
        local house={actor=actor,submit=function(a) step=a end}
        assert(not Varg.Steer(house,boss,nil,no),"respect blocked approaches")
        assert(Varg.Steer(house,boss,nil,yes),"include a revived hound not listed by the leader")
        assert(step.wickerStep=="DUEL_VARG_LEAD" and step.validfn() and math.abs(step.point.z)>3)
        cd=1.4
        assert(not step.validfn(),"hand over to the final turn")
        assert(Varg.Steer(house,boss,3.6,yes) and step.wickerStep=="DUEL_VARG_TURN")
        boss.enter("flamethrower_pre",{attack=true})
        assert(not step.validfn(),"react to the actual locked heading")
        boss.enter("idle")
        dog.components.sleeper={IsAsleep=yes}
        assert(not Varg.Steer(house,boss,3.6,yes))
        dog.components.sleeper=nil
        world,actor.pos,actor.sg=saved,oldPos,oldSG
        dog.pos.x,cd=6,2.5
    end
    combat.IsAlly=yes
    assert(not Profiles.VargHound(actor,boss,dog))
    combat.IsAlly,combat.CanTarget=ally,target
    local items={entity("blowdart_pipe"),entity("sword_lunarplant")}
    for _,item in ipairs(items) do item.components.weapon={} end
    local inv=actor.components.inventory
    local saved,keep=inv.FindItems,h.reserved
    h.reserved=function() return 0 end
    function inv:FindItems(fn)
        local list={}
        for _,e in ipairs(items) do if fn(e) then list[#list+1]=e end end
        return list
    end
    local Gear=require("wicker_combat_gear")
    assert(#Gear.Items(h)==1 and #Gear.Items(h,false,boss)==1)
    assert(#Gear.Items(h,false,{prefab="shrouden"})==1)
    assert(#Gear.Items(h,true)==1 and Gear.Items(h,true)[1]==items[2])
    items[1].prefab="voidcloth_boomerang"
    items[1].components.weapon.projectile="voidcloth_boomerang_proj"
    items[1].components.equippable={}
    items[1].components.finiteuses={GetUses=function() return 30 end}
    -- Keep a distant hound outside melee reach even if a ranged item is held.
    local oldrange,oldhand=combat.CalcAttackRangeSq,held
    combat.IsAlly,combat.CanTarget,combat.CalcAttackRangeSq=no,yes,function() return 2.5^2 end
    items[1].components.projectile={}
    held=items[1]
    dog.prefab="hound"
    dog.components.health.currenthealth=100
    dog.components.follower={leader=boss}
    boss.components.leader={followers={[dog]=true}}
    boss.Transform={GetWorldPosition=function()return boss.pos:Get()end}
    dog.pos=actor.pos+Vector3(11,0,0)
    local acted,waitFor=Duel.Minion(h,boss,kit()())
    assert(not acted and not waitFor)
    dog.pos=actor.pos+Vector3(8,0,0)
    assert(not Duel.Minion(h,boss,kit()()))
    combat.IsAlly,combat.CanTarget,combat.CalcAttackRangeSq=ally,target,oldrange
    held,h.vargHold=oldhand,nil
    inv.FindItems,h.reserved=saved,keep
    world[#world]=nil
    world[#world]=nil
end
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

-- The egg must actually bind this mother. Idle siblings with a
-- different guardian and orphaned attackers still interrupt isolation.
do
    reset()
    local mother=creature("moose",3)
    local child=creature("mossling",3)
    local link={guardian=mother}
    child.components.herdmember={herd={components={guardian=link}}}
    assert(Profiles.Own(mother,child))
    assert(not Profiles.Own(creature("moose",5),child))
    child.mother_dead=true
    assert(not Profiles.Own(mother,child))
    child.mother_dead=nil
    child.enter("attack",{attack=true})
    assert(not Profiles.Own(mother,child))
end

-- A mossling's spin is left sideways.
reset()
local moss=creature("mossling",2)
moss.enter("spin_loop",{busy=true,spinning=true},0)
Duel.Work(h,moss,kit())
local step=submitted.point
assert(submitted.wickerStep=="DUEL_DODGE" and math.abs(step.z)>math.abs(step.x),"side step from the spin")
assert(Profiles.Get(creature("deerclops",5)).moves.attack.radius==9.5 and Profiles.Get(creature("moose",5)))

-- A solo raid chooses the short safe bend toward its own outdoor fire.
-- A vanished fire needs a separate rally. A different order cancels both.
do
    reset()
    local boss=creature("deerclops",3)
    boss.enter("attack",{attack=true})
    local post=entity("campfire",0,14)
    post.components.fueled={IsEmpty=no}
    post.components.burnable={IsBurning=yes}
    local old=TheWorld.components
    local q={actor=actor,choice="solo",foe=boss,site=post}
    local s={actor=actor,_raidQuestions={deerclops=q}}
    TheWorld.components={wicker_survivor=s}
    local function step()
        local pt=Duel.DodgePoint(actor,boss,Profiles.Get(boss))
        assert(pt:Dist(boss.pos)>=10.1-1e-6 and pt:Dist(actor.pos)<=7.3+1e-6)
        return pt.z
    end
    assert(step()>0)
    post.pos.z=-14
    assert(step()<0)
    boss.enter("idle")
    boss.recharge(.5)
    local function early()
        local p=Profiles.Get(boss)
        local move=Duel.Assess(h,boss,p,kit()())
        local safe=p.moves.attack.radius+.6-herSpeed*(p.moves.attack.firstHit-3)*FRAMES
        assert(move.early and move.stage=="dodge")
        assert(move.point:Dist(boss.pos)>=safe-1e-6 and move.point:Dist(actor.pos)<=safe+.5-3+1e-6)
        return move.point.z
    end
    assert(early()<0,"early dodge also turns toward the fire")
    post.pos.z=14
    assert(early()>0)
    do
        boss.recharge(5)
        local function spacing()
            return Duel.Assess(h,boss,Profiles.Get(boss),kit({reach=4})())
        end
        local move=spacing()
        assert(move.stage=="space",move.stage)
        assert(move.point.z>0 and math.abs(move.point:Dist(boss.pos)-3.75)<1e-5,"space toward the post within weapon reach")
        post.pos.z=-14
        assert(spacing().point.z<0)
        post.pos.z=14
        local context=h.context
        h.context={raid={home=Vector3(-28.1,0,0),boss=boss,choice="solo"}}
        assert(spacing().stage~="space","do not space through the base when already in range")
        h.context=context
        s.playerOrder={}
        assert(math.abs(spacing().point.z)<1e-6)
        s.playerOrder=nil
        boss.recharge(.5)
    end
    s.playerOrder={}
    assert(math.abs(early())<1e-6)
    boss.enter("attack",{attack=true})
    assert(math.abs(step())<1e-6)
    s.playerOrder=nil
    post.components.burnable.IsBurning=no
    assert(math.abs(step())<1e-6)
    q.rally=post.pos
    assert(step()>1e-6)
    s.standby=true
    assert(math.abs(step())<1e-6)
    TheWorld.components=old
end

-- Moose disarm: it reaches her hands from any distance and deals no damage.
-- Empty the hands before frame 15, close in, then take the weapon back.
reset()
local moose=creature("moose",3)
local mp=Profiles.Get(moose)
do
    local rod=entity("lightning_rod",0,23)
    world={moose,rod}
    local bend=Duel.DodgePoint(actor,moose,mp)
    assert(bend.z>0 and bend:Dist(moose.pos)>=4.1-1e-6)
    rod.pos.z=-23
    assert(Duel.DodgePoint(actor,moose,mp).z<0)
    rod.pos.z=-5
    assert(math.abs(Duel.DodgePoint(actor,moose,mp).z)<1e-6)
    world={moose}
end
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
moss.pos=Vector3(26,0,0)
moss.mother_dead=true
moss.enter("spin_loop",{busy=true,spinning=true},0)
assert(Duel.Opening(h)==moss)
moss.Physics={GetVelocity=function() return 12,0,0 end}
assert(Duel.AfterSpin(actor,moss).x==4)
moss.Physics.GetVelocity=function() return -12,0,0 end
assert(not Duel.AfterSpin(actor,moss))
moss.Physics=nil
moss.components.combat.target=nil
assert(not Duel.Opening(h))
moss.components.combat.target=actor
moss.pos=Vector3(42,0,0)
assert(not Duel.Opening(h))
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

reset()
do
    local phase=creature("alterguardian_phase2",4)
    local p=Profiles.Get(phase)
    phase.enter("spin_pre",{},32*FRAMES)
    held=weapon
    local point=Vector3(-10,0,0)
    assert(not Duel.NeedsCane(actor,phase,p,{cane=cane},point))
    phase.enter("spin_pre",{},33*FRAMES)
    assert(Duel.NeedsCane(actor,phase,p,{cane=cane},point)==cane)
    phase.enter("atk_summon")
    assert(Duel.DodgePoint(actor,phase,p).x<0,"continue past the entire row")
    local late=creature("alterguardian_phase3",8.5)
    late.enter("atk_summon_loop",{attack=true})
    local profile=Profiles.Get(late)
    assert(Profiles.ThreatRadius(actor,late,profile)>20)
    assert(Duel.DodgePoint(actor,late,profile).x<0)
end
print("combat_duel ok")

-- A blast can trigger a windup from inside the native component iterator.
-- The deferred decision must belong to the same duel one frame later.
do
    reset()
    local v=creature("shrouden",8)
    local Gear=require("wicker_combat_gear")
    local shot=entity("bomb_lunarplant",3)
    shot.IsInLimbo=no
    Gear.TrackBomb(actor,shot,v)
    Duel.Guard(h,v)
    v.enter("teleport_pre",{attack=true})
    v.listeners.newstate()
    assert(reflexes==0 and actor.delayed.t==FRAMES)
    actor.delayed.fn()
    assert(reflexes==1)
    v.listeners.newstate()
    Duel.Release(h,v)
    actor.delayed.fn()
    assert(reflexes==1,"a released duel cannot wake from a stale bomb")
end

-- Trial 63: blocked melee repeatedly chose a radial exit, 3.5 to 63.5.
do
    local champion=require("wicker_combat_champion")
    local old,ray=Duel.ClearLeg,TheWorld.Pathfinder.IsClear
    local boss=Vector3(0,0,0)
    local near=Vector3(3.5,0,0)
    local far=Vector3(24,0,0)
    Duel.ClearLeg=function(_,from,q)return q.x>from.x end
    TheWorld.Pathfinder.IsClear=no
    assert(not champion.UnblockGoal(actor,far,boss),"do not keep walking away")
    for i=1,24 do
        local nextPos=champion.UnblockGoal(actor,near,boss)
        if not nextPos then break end
        assert(nextPos:DistSq(boss)<=144)
        near=nextPos
    end
    Duel.ClearLeg=yes
    TheWorld.Pathfinder.IsClear=function(_,x,_,z)return z>1 end
    local side=champion.UnblockGoal(actor,Vector3(4,0,0),boss)
    assert(side and side.z>1 and side:DistSq(boss)>=2.5^2)
    assert(champion.UnblockGoal(actor,far,boss):DistSq(boss)<24^2)
    Duel.ClearLeg,TheWorld.Pathfinder.IsClear=old,ray
end
do
    local champion=require("wicker_combat_champion")
    local old,slick=Duel.ClearLeg,champion.SlickLeg
    local landing=Vector3(23,0,0)
    Duel.ClearLeg=function(_,from,q)
        assert(from==landing and math.abs(q:DistSq(from)-196)<.001)
        return q.z>4 and q.x>23
    end
    champion.SlickLeg=yes
    assert(not champion.SpinExit(actor,landing,0))
    champion.SlickLeg=no
    assert(champion.SpinExit(actor,landing,0),"take the dry exit past a blocked straight leg")
    assert(not champion.SpinExit(actor,landing,math.pi))
    Duel.ClearLeg,champion.SlickLeg=old,slick
end

-- The food tag alone stays valid after spoilage (#72). Test with the
-- game's two methods, including Wickerbottom's refusal of spoiled meat.
do
    local Eater=dofile(native.."/components/eater.lua")
    local eater=setmetatable({caneat={"MEAT"},preferseating={"MEAT"},nospoiledfood=true},{__index=Eater})
    local spoiled=false
    local food={prefab="mitegland",HasTag=function(_,t)return t=="edible_MEAT" end,
        components={edible={},perishable={IsSpoiled=function()return spoiled end}}}
    assert(eater:CanEat(food) and eater:PrefersToEat(food))
    spoiled=true
    assert(eater:CanEat(food) and not eater:PrefersToEat(food))
end

-- The player's set teeth traps: she leads a giant over them, by land, until
-- few are left set or it is nearly dead.
do
    local savedFind=TheSim.FindEntities
    -- Shots an earlier case left in the air are no part of this one.
    local Gear=require("wicker_combat_gear")
    local savedPath=Gear.BlastPath
    Gear.BlastPath=yes
    blocked[1]=nil
    local traps={}
    for i=1,6 do
        local b=entity("trap_teeth",40+i*.5,0)
        b.components.mine={alignment="player"}
        traps[i]=b
    end
    TheSim.FindEntities=function(_,x,y,z,r,must) return must and must[1]=="mineactive" and traps or {} end
    local boss=entity("deerclops",-4,0)
    boss.components.health={currenthealth=4000}
    local here,there=Vector3(0,0,0),Vector3(-4,0,0)
    local savedState,savedDark,savedLight=TheWorld.state,package.loaded.wicker_dark,TheSim.GetLightAtPoint
    package.loaded.wicker_dark={WornLightSeconds=function() return 60 end}
    TheWorld.state={isday=true}
    assert(not Duel.TrapLead(actor,boss,here,there),"by day she strikes")
    TheWorld.state={isnight=true}
    local goal=assert(Duel.TrapLead(actor,boss,here,there),"a step toward the traps")
    assert(goal.x>5 and math.abs(goal.z)<1)
    -- A torch that lasts lets her strike at night as by day (E05).
    local M=require("wicker_combat_movement")
    local savedTorch=M.Torch
    M.Torch=function() return {prefab="torch"} end
    assert(not Duel.TrapLead(actor,boss,here,there),"torch and weapon change hands: strike")
    assert(Duel.TrapLead(actor,boss,here,there,true),"with bare hands the traps do more")
    M.Torch=savedTorch
    local far=assert(Duel.TrapLead(actor,boss,Vector3(41.7,0,0),Vector3(37,0,0)),"among them: on past the last one")
    assert(far.x>41.7)
    boss.components.health.currenthealth=300
    assert(not Duel.TrapLead(actor,boss,here,there),"nearly dead: strike")
    boss.components.health.currenthealth=4000
    traps[1].components.mine.issprung=true;traps[2].components.mine.alignment="nobody";traps[3].components.mine.inactive=true
    assert(not Duel.TrapLead(actor,boss,here,there),"three set traps are not worth the walk")
    TheWorld.state,package.loaded.wicker_dark,TheSim.GetLightAtPoint=savedState,savedDark,savedLight
    TheSim.FindEntities,Gear.BlastPath=savedFind,savedPath
end

-- A spider queen's brood is left before the health floor (E05).
do
    local savedMinions,savedOut=Profiles.Minions,Duel.Outruns
    local health={currenthealth=80,maxhealth=125}
    local her={components={health=health},IsNear=function(_,v) return v.near end}
    local brood={}
    for i=1,3 do
        brood[i]={near=true,IsValid=function() return true end,
            components={combat={target=her},health={IsDead=function() return false end}}}
    end
    Profiles.Minions=function() return brood end
    Duel.Outruns=function() return true end
    local queen={prefab="spiderqueen"}
    assert(Duel.Swarmed(her,queen),"three on her and a third of her health gone")
    assert(not Duel.Swarmed(her,{prefab="deerclops"}))
    brood[1].near=false
    assert(Duel.Swarmed(her,queen),"one dropping behind does not turn her back to the queen")
    brood[1].near,her._wickerSwarm=true,nil
    health.currenthealth=120
    assert(not Duel.Swarmed(her,queen),"unhurt she fights on")
    for i=4,6 do brood[i]=brood[1] end
    assert(Duel.Swarmed(her,queen),"six at once are too many at any health")
    her._wickerSwarm=nil
    for i=4,6 do brood[i]=nil end
    health.currenthealth=80;brood[1].near=false
    assert(not Duel.Swarmed(her,queen),"two are a fight")
    brood[1].near=true;Duel.Outruns=function() return false end
    assert(not Duel.Swarmed(her,queen),"nowhere to go when she is slower")
    Profiles.Minions,Duel.Outruns=savedMinions,savedOut
end

-- The torch blow on a crystal Deerclops: beside it during the second throw,
-- struck once the ice is spent, never during the first throw.
do
    reset()
    local savedSpeed=herSpeed;herSpeed=7.5
    local Gear=require("wicker_combat_gear")
    local savedBlast=Gear.BlastPath;Gear.BlastPath=yes
    local savedIgniter,savedTags,savedAvoid=Gear.Igniter,actor.HasTag,actor.components.combat.CalcAttackRangeSq
    Gear.Igniter=function(i) return i and i.staff or false end
    actor.components.combat.CalcAttackRangeSq=function() return 2.5^2 end
    local torch={prefab="torch",components={lighter={},fueled={currentfuel=60}}}
    local pack={torch}
    actor.components.inventory.FindItem=function(_,f) for _,i in ipairs(pack) do if f(i) then return i end end end
    local v=creature("mutateddeerclops",7)
    v.Transform={GetRotation=function() return 180 end,GetWorldPosition=function() return v.pos.x,0,v.pos.z end}
    v.components.burnable={IsBurning=function() return v.lit or false end}
    v.sg.mem,v.sg.statemem={},{}
    local p=Profiles.Get and Profiles.Get(v) or Duel.Profile(v)
    now=now+10
    v.enter("icelance",{attack=true,busy=true},0);v.sg.mem.noice=nil
    assert(not Duel.TorchBlow(h,v,p),"the first throw is only dodged")
    now=now+10
    v.enter("icelance",{attack=true,busy=true},0);v.sg.mem.noice=0
    assert(Duel.TorchBlow(h,v,p) and submitted.wickerStep=="TORCH_BESIDE","she sets out as the second begins")
    assert(submitted.point:Dist(v.pos)<2.5 and submitted.point.x>7,"behind it, out of the throw")
    actor.pos=Vector3(9,0,0);now=now+36*FRAMES;v.state.t=36*FRAMES
    v.sg.statemem.ping={IsValid=yes,Transform={GetWorldPosition=function() return 0,0,0 end}}
    submitted=nil
    Duel.TorchBlow(h,v,p)
    assert(not submitted or submitted.wickerStep~="TORCH_BLOW","the ice is not spent yet")
    v.sg.mem.noice=1;submitted=nil
    assert(Duel.TorchBlow(h,v,p) and submitted.wickerStep=="TORCH_BLOW" and submitted.action==ACTIONS.ATTACK)
    assert(held==torch and submitted.validfn(),"torch in hand for the blow")
    v.lit=true;assert(not submitted.validfn() and not Duel.TorchBlow(h,v,p),"alight, the blade takes over")
    v.lit=nil;held=weapon;torch.components.fueled.currentfuel=3
    assert(not Duel.TorchBlow(h,v,p),"a dying torch is no plan")
    torch.components.fueled.currentfuel=60;pack[2]={staff=true}
    assert(not Duel.TorchBlow(h,v,p),"a charged staff does it from afar")
    Gear.Igniter,actor.HasTag,actor.components.combat.CalcAttackRangeSq=savedIgniter,savedTags,savedAvoid
    herSpeed,Gear.BlastPath=savedSpeed,savedBlast
    reset()
end
print("combat_duel torch ok")
do -- its beam reaches eleven paces: the garden is a yard too (SV1)
    reset()
    local Gear=require("wicker_combat_gear")
    local savedFind,savedBlast=TheSim.FindEntities,Gear.BlastPath
    Gear.BlastPath=yes
    local bush={IsValid=yes,HasTag=function(_,t) return t=="DIG_workable" or t=="bush" end,GetPosition=function() return Vector3(0,0,11) end,
        components={workable={},pickable={transplanted=true}}}
    TheSim.FindEntities=function(_,x,y,z,r,must,omit,any)
        if r==30 then assert(not must and any[3]=="DIG_workable");return {bush} end
        return {}
    end
    local here,there=Vector3(4,0,-3),Vector3(0,0,0)
    actor.pos=here
    assert(not Duel.YardExit(actor,here,there,{}),"a plain Deerclops at eleven paces breaks no bush")
    local goal=Duel.YardExit(actor,here,there,{haslaserbeam=true})
    assert(goal and goal:Dist(bush:GetPosition())>here:Dist(bush:GetPosition()),"the beam reaches it: lead on, away from the bush")
    bush.components.pickable.transplanted=nil
    assert(not Duel.YardExit(actor,here,there,{haslaserbeam=true}),"wild bushes are nobody's garden")
    TheSim.FindEntities,Gear.BlastPath=savedFind,savedBlast
    reset()
end
print("combat_duel garden ok")
