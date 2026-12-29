-- Lua 5.1. Native action picker / damage-event doubles retain separate
-- preparation, stategraph cooldown, hit confirmation and target changes.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Combat=require("wicker_combat")
local function yes() return true end
local function no() return false end
local function zero() return 0 end
local one={Get=function() return 1 end}
local none={Get=zero}
local now=0
function GetTime() return now end
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
ACTIONS={ATTACK={id="ATTACK"},EQUIP={id="EQUIP"}}
TheWorld={state={},HasTag=no,Pathfinder={IsClear=yes}}
local visible,items={},{}
TheSim={GetLightAtPoint=function() return 1 end,FindEntities=function() return visible end}
local guid=0
local function entity(name,x)
    guid=guid+1
    local v={prefab=name,GUID=guid,x=x or 0,tags={},components={},listeners={},IsValid=yes}
    function v:HasTag(tag) return self.tags[tag] end
    function v:HasOneOfTags(...) for _,tag in ipairs({...}) do if self:HasTag(tag) then return true end end end
    function v:IsNear(other,r) return math.abs(self.x-other.x)<=r end
    function v:GetDistanceSqToInst(other) return (self.x-other.x)^2 end
    function v:GetPosition() return {x=self.x,z=0} end
    function v:GetPhysicsRadius() return .5 end
    -- The first listener of an event is callable directly (listeners.x);
    -- further ones (the group director watching the same creature) are kept.
    v.extra={}
    function v:ListenForEvent(event,fn)
        if self.listeners[event] and self.listeners[event]~=fn then
            self.extra[event]=self.extra[event] or {}
            self.extra[event][fn]=true
        else self.listeners[event]=fn end
    end
    function v:RemoveEventCallback(event,fn)
        if self.listeners[event]==fn then self.listeners[event]=nil return end
        assert(self.extra[event] and self.extra[event][fn]); self.extra[event][fn]=nil
    end
    return v
end
local actor=entity("wickerbottom"); actor.tags.player=true
actor.sg={HasStateTag=function() return false end}
actor.Transform=actor.Transform or {GetWorldPosition=function() return 0,0,0 end}
local c=actor.components
c.locomotor={pathcaps={}}
local inv={equipslots={}}
c.inventory=inv
function inv:GetEquippedItem(slot) return self.equipslots[slot] end
function inv:FindItems(fn) local result={}; for _,v in ipairs(items) do if fn(v) then result[#result+1]=v end end; return result end
local function health(hp,max)
    return {currenthealth=hp,maxhealth=max,GetPercentWithPenalty=function(h) return h.currenthealth/max end,
        IsDead=function(h) return h.currenthealth<=0 end,IsInvincible=no,
        externalabsorbmodifiers=none,externalreductionmodifiers=none}
end
local function enemy(name,x,hp,dmg)
    local v=entity(name,x)
    v.components.health=health(hp,hp)
    v.components.combat={target=actor,GetWeapon=zero,GetCooldown=function() return 1 end,min_attack_period=3,
        CalcDamage=function() return dmg end,CalcHitRangeSq=function() return 4 end,externaldamagetakenmultipliers=one}
    v.components.combat.GetWeapon=function() end
    return v
end
local function gear(name,slot)
    local v=entity(name)
    v.components.equippable={equipslot=slot,IsRestricted=no,ShouldPreventUnequipping=no,
        IsEquipped=function() return inv.equipslots[slot]==v end}
    v.components.inventoryitem={GetGrandOwner=function() return actor end}
    items[#items+1]=v
    return v
end
local function weapon(name,damage,range,uses)
    local v=gear(name,"hands")
    v.components.weapon={damage=damage,attackrange=range,attackwearmultipliers=one}
    v.components.finiteuses={GetUses=function() return uses end,IgnoresCombatDurabilityLoss=no}
    return v
end
-- Profiled creatures (a plain spider) go to the duel director, tested in
-- combat_duel.lua. The spitter has no profile and takes the general plan.
local target=enemy("spider_spitter",2.25,50,40)
target.tags.spider=true
visible={target}
c.combat={GetWeapon=function() return inv.equipslots.hands end,CanTarget=yes,IsAlly=no,min_attack_period=.5,
    attackrange=2,externaldamagetakenmultipliers=one,CalcDamage=function(_,v,w) return w.components.weapon.damage end,
    CalcHitRangeSq=function() return 3^2 end,CanAttack=yes}
c.health=health(100,100)
local axe=weapon("axe",12,0,30)
local cracked=weapon("spear",35,.5,1)
local spear=weapon("spear",35,.5,8)
local hat=gear("footballhat","head")
hat.components.armor={GetAbsorption=function() return .8 end,condition=100,conditionlossmultipliers=one}
local pack=gear("backpack","body"); pack.components.container={}; inv.equipslots.body=pack
local suit=gear("armorwood","body")
suit.components.armor={GetAbsorption=yes,condition=200,conditionlossmultipliers=one}
local function action(a,item) return {action=a,invobject=item} end
function BufferedAction(doer,v,a) local act=action(a); act.target=v; return act end
c.playeractionpicker={GetInventoryActions=function(_,item) return {action(ACTIONS.EQUIP,item)} end}
local proposed
local h={actor=actor,submit=function(a) proposed=a end,reserved=zero,counts=function() return {spear=2} end,
    findAction=function(actions,wanted) return actions[1].action==wanted and actions[1] end}
function h:eachStock(fn)
    for _,v in ipairs(items) do if not v.components.equippable:IsEquipped() then fn(v,true) end end
end
do
    local saved,available,season,constants=items,h.available,TheWorld.state.issummer,SEASONS
    h.available,TheWorld.state.issummer,SEASONS=yes,true,{SUMMER="summer"}
    local gear=require("wicker_combat_gear")
    local shade=entity("strawhat")
    shade.components.equippable={equipslot=EQUIPSLOTS.HEAD,IsRestricted=no,IsEquipped=no}
    shade.components.insulator={IsType=yes,GetInsulation=function() return 60,"summer" end}
    shade.components.inventoryitem={}
    items={shade}
    assert(gear.SummerHat(h)==shade)
    shade.components.inventoryitem.islockedinslot=true
    assert(not gear.SummerHat(h))
    shade.components.inventoryitem.islockedinslot=false
    h.reserved=function() return 1 end
    assert(not gear.SummerHat(h),"protect the player's last hat")
    h.reserved=zero
    items,h.available,TheWorld.state.issummer,SEASONS=saved,available,season,constants
end
local retreat=0
package.loaded.wicker_retreat={Escape=function() retreat=retreat+1; return true end}
local Survival=require("wicker_survival")
local function decide() proposed=nil; assert(Survival.Emergency(h,"pursuit",target)); return proposed end
assert(decide().invobject==hat and proposed.validfn(),"protect before arming; preserve the backpack")
inv.equipslots.head=hat
assert(decide().invobject==spear and proposed.validfn(),"enough uses for both hits, even from an equipped backpack")
inv.equipslots.hands=spear
local strike=assert(decide()); assert(strike.action==ACTIONS.ATTACK)
c.combat.CanAttack=no
assert(strike.validfn(),"the attack animation has started its own cooldown")
c.combat.CanAttack=yes
local detach=Combat.WatchHit(actor,strike)
c.health.currenthealth=20; assert(not strike.validfn()); c.health.currenthealth=100
target.x=7; assert(not strike.validfn()); target.x=2.25
target.components.health.currenthealth=120; assert(not strike.validfn()); target.components.health.currenthealth=50
local teammate=entity("wilson"); teammate.tags.player=true
target.components.combat.target=teammate
assert(not strike.validfn() and not decide()); target.components.combat.target=actor
local other=enemy("spider",5,40,15); other.components.combat.target=nil; other.tags.spider=true
visible={target,other}; assert(not strike.validfn() and not decide(),"a nearby pack can join even before it has a combat target")
visible={target}
actor.listeners.onhitother(actor,{target=other,weapon=spear,damageresolved=25,from_doattack=true})
target.components.health.currenthealth=30 -- another player's hit
actor.listeners.onhitother(actor,{target=target,weapon=spear,damageresolved=0,from_doattack=true})
assert(strike.wickerEffect==false)
actor.listeners.onhitother(actor,{target=target,weapon=spear,damageresolved=15,from_doattack=true})
assert(strike.wickerEffect); detach(); assert(not actor.listeners.onhitother)
Combat.Failed(h,strike); assert(not decide()); now=3
target.components.health.currenthealth=50
hat.components.armor.condition=1; assert(not decide(),"worn-out armor is insufficient")
hat.components.armor.condition=100
local torch=weapon("torch",17,0,10); torch.tags.lighter=true; inv.equipslots.hands=torch
TheWorld.state.isnight=true
assert(not Combat.Plan(h,target),"the only hand light must stay equipped")
TheWorld.state.isnight=false
inv.equipslots.hands=spear
target.components.follower={GetLeader=function() return teammate end}
assert(not decide()); target.components.follower=nil
-- A beefalo being tamed is never fought; a wild one that attacks her is.
target.tags.beefalo=true
local domestication=.2
target.components.domesticatable={IsDomesticated=function() return false end,GetDomestication=function() return domestication end}
assert(not decide(),"a beefalo with domestication is protected")
domestication=0
assert(Combat.TamedBeefalo(target)==false,"a wild beefalo is fair game")
target.components.rideable={IsBeingRidden=function() return false end,saddle={}}
assert(not decide(),"a saddled beefalo is protected"); target.components.rideable=nil
target.components.wicker_beefalo_training={goal="ornery"}
assert(not decide(),"the home training beefalo is protected"); target.components.wicker_beefalo_training=nil
target.tags.beefalo=nil; target.components.domesticatable=nil
h.reserved=function(_,name) return name=="spear" and 2 or 0 end
assert(not decide(),"do not spend the team's last reserved weapons")
assert(retreat>=6 and inv.equipslots.body==pack)
h.reserved=zero; target.x=6
local dart=weapon("blowdart_pipe",100,8,1)
dart.components.projectile={speed=60}
do
    local selectWeapon=require("wicker_combat_gear").Weapon
    local was,name=target.x,target.prefab
    local gear=require("wicker_combat_gear")
    for _,id in ipairs({"charlie_boss","hound","toadstool","wagboss_robot","shrouden_eye"}) do
        target.prefab=id
        assert(not gear.Allowed("blowdart_pipe",target))
        assert(not selectWeapon(actor,target,{dart},true,true,false,1,10,true,true,1))
    end
    target.prefab="shrouden"
    assert(not gear.Allowed("blowdart_pipe",target) and not gear.Allowed("blowdart_fire",target))
    local pipe=weapon("houndstooth_blowpipe",10,12,1)
    pipe.components.weapon.projectile="houndstooth_proj"
    local tooth={prefab="houndstooth"}
    pipe.components.container={GetItemInSlot=function() return tooth end}
    assert(gear.CanAttack(pipe,target))
    for _,id in ipairs({"charlie_boss","hound","toadstool","toadstool_dark","shrouden_eye","shadowthrall_hands"}) do
        assert(not gear.CanAttack(pipe,{prefab=id}))
    end
    local saved=TUNING
    TUNING={VOIDCLOTH_BOOMERANG_DAMAGE={max=27},VOIDCLOTH_BOOMERANG_PLANAR_DAMAGE={max=27},
        HOUNDSTOOTH_BLOWPIPE_DAMAGE=30,HOUNDSTOOTH_BLOWPIPE_PLANAR_DAMAGE=20}
    local q=enemy("charlie_boss",9,15000,80)
    q.sg={mem={},currentstate={name="idle"}}
    local boom=weapon("voidcloth_boomerang",0,10,85)
    boom.components.weapon.projectile="voidcloth_boomerang_proj"
    local teeth=11
    tooth.components={stackable={StackSize=function() return teeth end}}
    assert(gear.QueenRanged(actor,boom) and gear.QueenRanged(actor,pipe) and not gear.QueenRanged(actor,axe))
    assert(gear.QueenStrike(h,q,{weapon=axe}) and not gear.QueenShot(h,q))
    q.canvinecounter=true
    local shot=gear.QueenShot(h,q)
    assert(shot.returning and shot.weapon==boom and gear.QueenStrike(h,q,shot))
    assert(not gear.QueenStrike(h,q,{weapon=axe}))
    q.x=5
    assert(not gear.QueenStrike(h,q,shot))
    q.x=9
    q.sg.mem.forcetaunt=true
    assert(not gear.QueenStrike(h,q,shot))
    q.sg.mem.forcetaunt=nil
    q.sg.currentstate.name="taunt"
    assert(not gear.QueenShot(h,q))
    q.sg.currentstate.name="idle"
    q.isreflectingprojectiles=true
    assert(not gear.QueenStrike(h,q,shot) and not gear.QueenShot(h,q))
    q.canvinecounter,q.canreflectprojectiles=false,true
    assert(gear.QueenStrike(h,q,{weapon=axe}) and not gear.QueenStrike(h,q,shot))
    q.canvinecounter,q.canreflectprojectiles,q.isreflectingprojectiles=true,false,false
    boom.components.weapon.projectile=nil
    assert(not gear.CanAttack(boom,q) and gear.QueenShot(h,q).returning)
    boom.components.finiteuses.GetUses=zero
    shot=gear.QueenShot(h,q)
    assert(shot.pipe and shot.weapon==pipe and gear.QueenStrike(h,q,shot))
    h.reserved=function(_,name) return name=="houndstooth" and 1 or 0 end
    assert(not gear.QueenStrike(h,q,shot) and not gear.QueenShot(h,q))
    h.reserved=zero
    teeth=10
    assert(not gear.QueenRanged(actor,boom) and not gear.QueenRanged(actor,pipe))
    assert(not gear.QueenShot(h,q) and not gear.QueenStrike(h,q,shot) and gear.CanAttack(pipe,target))
    assert(table.remove(items)==boom)
    TUNING=saved
    tooth=nil
    assert(not gear.CanAttack(pipe,target))
    assert(not gear.CanAttack(dart,target))
    assert(not gear.CanAttack({prefab="unknown",components={weapon={projectile="bolt"}}},target))
    target.x,target.prefab=was,name
end
assert(not decide(),"no ordinary dart defense")
inv.equipslots.hands=dart
c.combat.CalcHitRangeSq=function() return 110 end
local shot={action=ACTIONS.ATTACK,wickerCombat={target=target,weapon=dart,dart=true}}
local woke=0
detach=Combat.WatchHit(actor,shot,function() woke=woke+1 end)
actor.listeners.onattackother(actor,{target=target,weapon=dart})
local split=entity("blowdart_pipe"); split.components.projectile={speed=60}
actor.listeners.dropitem(actor,{item=split})
assert(Combat.Awaiting(actor,shot,target) and not Combat.Awaiting(actor,shot,other))
do
    local Live=require("wicker_commitment_live")
    local before=TheWorld.components
    local window={key="beequeen"}
    TheWorld.components={wicker_survivor={commitment=window}}
    shot.wickerCombat.hive=true
    Live.Bind(window,target)
    assert(Combat.Awaiting(actor,shot,other),"a guard does not consume the queen's shot receipt")
    Live.Bind(window,other)
    assert(not Combat.Awaiting(actor,shot,target),"stop waiting when the hive target changes")
    Live.Unbind(window)
    shot.wickerCombat.hive=nil
    TheWorld.components=before
end
do
    local leader=entity("mutatedwarg")
    leader.components.health=health(3000,3000)
    shot.wickerCombat.varg=leader
    assert(Combat.Awaiting(actor,shot,leader) and Combat.Awaiting(actor,shot,target))
    assert(not Combat.Awaiting(actor,shot,other))
    leader.components.health.currenthealth=0
    assert(not Combat.Awaiting(actor,shot,target))
    shot.wickerCombat.varg=nil
end
shot.wickerCombat.twins,shot.wickerCombat.boss=true,true
assert(Combat.Awaiting(actor,shot,other),"nearer hatchling cannot cancel a twin's split projectile")
actor.listeners.onhitother(actor,{target=other,weapon=split,damageresolved=100,from_doattack=true})
assert(not shot.wickerEffect,"the wrong target cannot confirm a shot")
shot.wickerCombat.twins,shot.wickerCombat.boss=nil,nil
actor.listeners.onhitother(actor,{target=target,weapon=dart,damageresolved=100,from_doattack=true})
assert(not shot.wickerEffect,"equipped stack is not the projectile that caused the hit")
now=now+1; assert(not Combat.Awaiting(actor,shot,target),"unconfirmed miss expires")
actor.listeners.onhitother(actor,{target=target,weapon=split,damageresolved=50,from_doattack=true})
assert(shot.wickerEffect and woke==1 and not Combat.Awaiting(actor,shot,target))
detach(); assert(not next(actor.listeners))
do
    local boom=entity("houndstooth_blowpipe")
    local previous={_boomerang=boom}
    boom._projectiles={previous}
    local throw={wickerCombat={weapon=boom,target=target,pipe=true}}
    detach=Combat.WatchHit(actor,throw,function() woke=woke+1 end)
    actor.listeners.onattackother(actor,{target=target,weapon=boom})
    local function impact(projectile)
        actor.listeners.onhitother(actor,{target=target,weapon=projectile,damageresolved=26,from_doattack=true})
    end
    local issued={prefab="houndstooth_proj"}
    boom.listeners.weapononprojectilelaunched(boom,{attacker=actor,target=target,projectile=issued})
    impact(previous)
    impact({_boomerang=other})
    assert(not throw.wickerEffect,"another projectile cannot confirm this throw")
    impact(issued)
    assert(throw.wickerEffect and woke==2)
    detach()
    assert(not next(boom.listeners))
end
do
    local stack=entity("bomb_lunarplant")
    local bomb=entity("bomb_lunarplant")
    local throw={wickerCombat={weapon=stack,target=target,bomb=true}}
    detach=Combat.WatchHit(actor,throw,function() woke=woke+1 end)
    actor.listeners.onattackother(actor,{target=target,weapon=stack})
    actor.listeners.dropitem(actor,{item=bomb})
    bomb.components.explosive={pvpattacker=other}
    local fn=target.listeners.attacked
    fn(target,{attacker=bomb,damageresolved=220})
    bomb.components.explosive.pvpattacker=actor
    fn(target,{attacker=stack,damageresolved=220})
    fn(target,{attacker=bomb,damageresolved=0})
    assert(not throw.wickerEffect)
    fn(target,{attacker=bomb,damageresolved=220})
    assert(throw.wickerEffect and woke==3)
    detach()
    assert(not next(actor.listeners) and not target.listeners.attacked)
    local gear=require("wicker_combat_gear")
    bomb.IsInLimbo=no
    local start={x=target.x-7,z=0}
    assert(gear.BombPending(actor))
    assert(not gear.BlastPath(actor,start,{x=target.x+6,z=0}),"a reflex cannot run through a live bomb")
    assert(gear.BlastPath(actor,start,{x=start.x,z=10}))
    bomb.IsValid=no
    assert(not gear.BombPending(actor))
    assert(gear.BlastPath(actor,start,{x=target.x+6,z=0}),"a spent bomb no longer blocks movement")
    local boss=entity("shrouden")
    boss.IsInArena=yes
    boss.x=actor.x+9
    for _,name in ipairs({"gunpowder","bomb_lunarplant","mitegland","firegland"}) do
        assert(not gear.CanSpend({},entity(name)))
        assert(not gear.Swappable(actor,entity(name)))
    end
    boss.prefab="charlie_boss"
    assert(not gear.CanAttack(entity("voidcloth_boomerang"),boss))
    assert(not gear.CanAttack(entity("houndstooth_blowpipe"),boss))
end
print("PASS native melee and restricted blowpipe targeting, armor wear, pack/light reserves, range, allies, threat changes and attributed hits")

-- The same brain may be in the village resource task or its pursuit interrupt.
-- Both paths must use the same single-strike receipt and physical retreat.
local Hunt=require("wicker_werepig_hunt")
local Vec={}
Vec.__index=Vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},Vec) end
function Vec:Get() return self.x,self.y,self.z end
function Vec:LengthSq() return self.x^2+self.z^2 end
function Vec:DistSq(o) return (self-o):LengthSq() end
function Vec:Dist(o) return math.sqrt(self:DistSq(o)) end
function Vec:GetNormalized() return self*(1/math.sqrt(self:LengthSq())) end
function Vec.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function Vec.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function Vec.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function BufferedAction(_,v,a,_,pt) return {action=a,target=v,point=pt} end
TUNING={WEREPIG_HEALTH=525,WEREPIG_DAMAGE=40}
FRAMES=1/30
function GetTaskRemaining(task) return task.left end
TheWorld.state.isday=true
TheWorld.Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsPointNearHole=no}
ACTIONS.WALKTO={id="WALKTO"}
local pig=enemy("pigman",0,525,40)
pig.HasAnyTag=pig.HasOneOfTags
pig.tags.werepig=true
pig.components.combat.target=nil
pig.components.combat.min_attack_period=2
pig.components.werebeast={_reverttask={left=100}}
local elapsed,busy,lunge=.51,"eat",false
pig.components.combat.GetCooldown=function()return math.max(0,2-elapsed) end
pig.sg={currentstate={name=busy},GetTimeInState=function() return elapsed end,
    HasStateTag=function(sg,tag) return tag=="jumping" and lunge
        or tag=="moving" and sg.currentstate.name=="run_start" end}
pig.AnimState={GetCurrentAnimationLength=function()return 1.45 end,GetCurrentAnimationTime=function()return elapsed end}
function actor:GetPosition() return Vector3(self.x,0,0) end
function pig:GetPosition() return Vector3(self.x,0,0) end
function c.locomotor:GetRunSpeed() return 6 end
c.combat.InCooldown=no
c.combat.CalcHitRangeSq=function()return 2.5^2 end
local regular=weapon("spear",34,0,150)
inv.equipslots.hands,inv.equipslots.head=regular,hat
items={regular,hat}
visible={pig}
actor.x=2.3
local allowed,food,finish=true,true,false
local hits,withdraw=0,0
local ctx={allowed=function()return allowed end,hasBait=function()return food end,
    canFinish=function()return finish end,exit=function()return Vector3(22,0,0) end,
    onHit=function(data)assert(data.from_doattack);hits=hits+1 end,onWithdraw=function()withdraw=withdraw+1 end}
assert(require("wicker_combat_gear").HuntWeapon(h,regular)==34 and require("wicker_combat_gear").HuntArmor(h,hat)==.8)
local kit=assert(Combat.FedKit(h,pig));assert(kit.hits==16 and not kit.equip)
pig.components.werebeast._reverttask.left=14;assert(not Combat.FedKit(h,pig))
pig.components.werebeast._reverttask.left=100
pig._wickerPigCustody="protected";assert(not Hunt.FeedingStrike(h,pig,ctx));pig._wickerPigCustody="wild"
hat.components.armor.condition=4;assert(not Hunt.FeedingStrike(h,pig,ctx));hat.components.armor.condition=100
assert(Hunt.WorkFeedingStrike(h,pig,ctx)); local paid=proposed
assert(paid.action==ACTIONS.ATTACK and paid.validfn())
allowed=false;assert(not paid.validfn());allowed=true
pig.components.health.currenthealth=20;assert(not paid.validfn(),"leave the animal alive for its final paid bite")
actor.x=4.8
local staging=Hunt.FeedingStrike(h,pig,ctx)
assert(staging.stage=="stage" and staging.point.x>2 and staging.point.x<actor.x,"wait outside hit range for the last bite")
actor.x=2.3
pig.components.health.currenthealth=525
pig.sg.currentstate.name="attack";lunge=true;assert(not paid.validfn())
pig.sg.currentstate.name="eat";lunge=false
local unwatch=Combat.WatchHit(actor,paid)
actor.listeners.onhitother(actor,{target=pig,weapon=regular,from_doattack=true,damageresolved=0})
actor.listeners.onhitother(actor,{target=pig,weapon=regular,from_doattack=true,damageresolved=34,redirected=true})
assert(hits==0 and not paid.wickerEffect)
local receipt={target=pig,weapon=regular,from_doattack=true,damageresolved=34}
actor.listeners.onhitother(actor,receipt);actor.listeners.onhitother(actor,receipt);unwatch()
assert(hits==1 and not paid.validfn())
pig.components.combat.target=actor
assert(Combat.Work(h,pig) and proposed.action==ACTIONS.WALKTO and proposed.wickerStep=="WITHDRAW_FROM_WEREPIG")
assert(withdraw==0 and proposed.point.x>actor.x,"walking was requested; no withdrawal credited yet")
actor.x=proposed.point.x
pig.sg.currentstate.name="attack";elapsed=.75
local wait=Hunt.FeedingStrike(h,pig,ctx)
assert(withdraw==1 and wait and wait.stage~="strike","live bait limits combat to actual feeding windows")
assert(withdraw==1)
food,finish=false,true
assert(Hunt.FeedingStrike(h,pig,ctx).stage=="strike","after all food, use a spent lunge and remaining cooldown")
lunge=true;assert(Hunt.FeedingStrike(h,pig,ctx).stage~="strike","never trade into a live lunge")
lunge=false
c.health.currenthealth=20;assert(not Hunt.FeedingStrike(h,pig,ctx));c.health.currenthealth=100
allowed=false
assert(not Combat.Work(h,pig) and not h.feedingHunt,"revoked custody hands the pursuit back to ordinary retreat")
print("PASS 525-HP expedition werepig, timed meal and recovery, protected final portion, exact native hit and measured one-hit withdrawal")

-- A paid trip can leave a positive residue even when the displayed HP
-- matches the damage. Only the native death receipt ends the encounter.
do
    allowed=true
    local enemy=pig.components.combat
    local previousCooldown=enemy.GetCooldown
    enemy.GetCooldown=function(v) return math.max(0,v.laststartattacktime+v.min_attack_period-now) end
    enemy.laststartattacktime=now-elapsed
    pig.components.health.currenthealth=34+1.4210854715202e-13
    actor.x=2.3
    assert(Hunt.WorkFeedingStrike(h,pig,ctx) and proposed.action==ACTIONS.ATTACK)
    local release=Combat.WatchHit(actor,proposed)
    pig.components.health.currenthealth=pig.components.health.currenthealth-34
    actor.listeners.onhitother(actor,receipt);release()
    assert(not pig.components.health:IsDead() and h.feedingHunt.withdraw)
    assert(Combat.Work(h,pig) and proposed.wickerStep=="WITHDRAW_FROM_WEREPIG")
    local endPoint=proposed.point
    actor.x=actor.x+1.5
    assert(Combat.Work(h,pig) and proposed.point:Dist(endPoint)<.001,"a partial withdrawal cannot move the goalposts")
    actor.x=endPoint.x
    now=now+2
    enemy.laststartattacktime=now-elapsed
    assert(Combat.Work(h,pig) and proposed.action==ACTIONS.ATTACK and proposed.validfn())
    local follow=proposed
    now=enemy.laststartattacktime+1.1
    elapsed=.03
    pig.sg.laststate={name="attack"}
    pig.sg.currentstate.name="idle"
    assert(follow.validfn(),"a spent lunge can finish animating before the buffered hit")
    actor.x=2.3
    assert(Hunt.FeedingStrike(h,pig,ctx).stage=="strike","withdrawal can finish just after the animation")
    pig.sg.laststate=nil
    assert(Hunt.FeedingStrike(h,pig,ctx).stage~="strike","unrelated idle is not an opening")
    pig.sg.currentstate.name="run_start"
    assert(follow.validfn(),"native movement after idle belongs to the same cooldown")
    food=true;assert(not follow.validfn());food=false
    allowed=false;assert(not follow.validfn());allowed=true
    now=enemy.laststartattacktime+1.7
    assert(not follow.validfn(),"insufficient cooldown to withdraw")
    elapsed=.75;now=now+2;enemy.laststartattacktime=now-elapsed
    pig.sg.currentstate.name="attack"
    assert(not follow.validfn(),"a later lunge cannot authorize a stale action")
    assert(Combat.Work(h,pig) and proposed.action==ACTIONS.ATTACK)
    release=Combat.WatchHit(actor,proposed)
    pig.components.health.currenthealth=0
    actor.listeners.onhitother(actor,receipt);release()
    assert(not h.feedingHunt and not pig._wickerFeedingHouse and not Hunt.FeedingStrike(h,pig,ctx))
    enemy.GetCooldown,enemy.laststartattacktime=previousCooldown,nil
end
print("PASS positive fractional HP, same-lunge recovery across idle and movement, stale action rejection and native death")

local Timing=require("wicker_combat_timing")
local function plain(name,hp,dmg)
    local v=enemy(name,0,hp,dmg)
    v.HasAnyTag=v.HasOneOfTags
    v.IsAsleep=no
    v.tags[name]=true
    v.Transform={GetRotation=zero}
    v.GetPosition=pig.GetPosition
    v.sg={currentstate={name="idle"},time=0}
    function v.sg:GetTimeInState() return self.time end
    function v.sg:HasStateTag(tag) return self.currentstate.name==tag end
    v.components.combat.min_attack_period=2
    v.components.combat.GetCooldown=function()return .8 end
    v.components.locomotor={GetRunSpeed=function()return 10 end}
    return v
end
function SpringCombatMod(n)return n end
actor.IsInLight=yes
TheWorld.components={}
local blocker=plain("frog",100,10)
blocker.components.combat.target=nil
visible={blocker};actor.x=2.2;items={regular,hat};inv.equipslots.hands=regular
local water=true
local pond={kind="clear_pond",allowed=function()return water end}
assert(not Combat.Assess(h,blocker),"a frog quietly sitting near an errand does not authorize attack")
local can=weapon("wateringcan",10,0,80)
inv.equipslots.hands=can
actor.x=4.4
blocker.sg.currentstate.name="attack";blocker.sg.time=10*FRAMES
assert(Combat.Assess(h,blocker,pond).item==regular,"swap the weak watering can for the carried spear safely outside tongue reach")
inv.equipslots.hands=regular
blocker.sg.time=22*FRAMES
assert(Combat.Assess(h,blocker,pond).stage=="strike","run back from outside reach when the tongue must land before we can enter its hit radius")
blocker.sg.currentstate.name="idle";actor.x=2.2
assert(Combat.Assess(h,blocker,pond).stage=="strike")
assert(Combat.Encounter(h,blocker,pond))
local tongue=proposed
assert(tongue.action==ACTIONS.ATTACK and tongue.wickerDuelTarget==blocker and tongue.validfn())
water=false;assert(not tongue.validfn());water=true
blocker.sg.currentstate.name="attack";blocker.sg.time=24*FRAMES
assert(not tongue.validfn() and Combat.Assess(h,blocker,pond).stage=="dodge")
assert(Combat.Encounter(h,blocker,pond) and proposed.action==ACTIONS.WALKTO and proposed.wickerDuelTarget==blocker)
blocker.sg.time=26*FRAMES
blocker.components.combat.GetCooldown=function()return .06 end
assert(Combat.Assess(h,blocker,pond).stage=="strike","a spent frog tongue has another 25-frame windup even with near-zero cooldown")
local kin=plain("frog",100,10);kin.x=28;kin.components.combat.target=nil
visible={blocker,kin};assert(not Combat.Assess(h,blocker,pond),"an idle helper is within native target-sharing distance")
local side=plain("hound",150,20);side.x=8;side.tags.hostile=true;side.components.combat.target=nil
visible={blocker,side};assert(not Combat.Assess(h,blocker,pond),"a different unengaged hostile covers the approach")
visible={blocker}
actor.IsInLight=no;assert(not Combat.Assess(h,blocker,pond));actor.IsInLight=yes
TheWorld.Map.IsAboveGroundAtPoint=no;assert(not Combat.Assess(h,blocker,pond),"no viable exit beside a cliff");TheWorld.Map.IsAboveGroundAtPoint=yes
blocker.sg.currentstate.name="idle"
local mosquito=plain("mosquito",100,3);mosquito.drinks,mosquito.maxdrinks=1,4
visible={mosquito}
mosquito.sg.currentstate.name="attack";mosquito.sg.time=14*FRAMES
assert(Combat.Assess(h,mosquito).stage=="dodge")
mosquito.sg.time=16*FRAMES;assert(Combat.Assess(h,mosquito).stage=="strike")
mosquito.drinks=4;assert(not Combat.Assess(h,mosquito));mosquito.drinks=1
mosquito.toofat=true;assert(not Combat.Assess(h,mosquito));mosquito.toofat=nil
mosquito.sg.currentstate.name="moving";mosquito.Transform.GetRotation=function()return 180 end
mosquito.components.combat.InCooldown=yes;actor.x=5
assert(Combat.Assess(h,mosquito).stage=="wait","hold ground instead of chasing a faster mosquito on its native cooldown")
actor.x=2.2
local dog=plain("hound",150,20)
dog.sg.currentstate.name="attack";dog.sg.time=15*FRAMES
visible={dog}
assert(Combat.Work(h,dog) and proposed.wickerStep=="DODGE_HOUND")
do
    local hazard,keep=require("wicker_route_hazards"),require("wicker_keepout")
    local crossing,contains=hazard.Crossing,keep.Contains
    local clear=assert(Combat.Assess(h,dog)).point
    hazard.Crossing=function(x,z,u,w)
        if math.abs(w-clear.z)<.1 then return "brightshade" end
    end
    assert(not proposed.validfn(),"a new danger invalidates a queued dodge")
    local side=assert(Combat.Assess(h,dog)).point
    assert(math.abs(side.z-clear.z)>.1,"step sideways instead of repeating an illegal retreat")
    hazard.Crossing=function() return "electric fence" end
    assert(not Combat.Assess(h,dog),"no timed duel through the wire")
    hazard.Crossing=crossing
    keep.Contains=function() return true end
    assert(not Combat.Assess(h,dog),"no landing inside a player exclusion")
    keep.Contains=contains
    assert(Combat.Assess(h,dog).point:DistSq(clear)<.01,"the original direction reopens once safe")
end
dog.sg.time=17*FRAMES
do
    local m=plain("mossling",525,50)
    m.x=actor.x+21
    local kit=assert(Combat.GroupKit(h,{{v=m}}),"dizzy target after spin is still approachable")
    assert(kit.reach<5,"never extend melee range")
    m.x=actor.x+25
    assert(not Combat.GroupKit(h,{{v=m}}))
end
local nextDog=plain("hound",150,20)
nextDog.x=30
visible={dog,nextDog}
assert(Combat.Assess(h,dog).stage=="strike","the first dog offers a real counter before the more distant second dog could intercept")
nextDog.x=10
assert(Combat.Work(h,dog) and tostring(proposed.wickerStep):find("^GROUP_"),"two dogs on her go to the group director")
require("wicker_combat_group").Release(h)
nextDog.x=30
assert(Combat.Work(h,dog) and proposed.validfn())
nextDog.x=8
assert(not proposed.validfn(),"an arriving second dog interrupts an already queued swing")
visible={dog}
assert(Combat.Work(h,dog) and proposed.action==ACTIONS.ATTACK)
dog.components.combat.target=nil;dog.sg.currentstate.name="taunt"
assert(Combat.Lingering(h)==dog and Combat.Assess(h,dog),"keep sight of the same dog during its momentary native taunt")
dog.components.combat.target=teammate;assert(not Combat.Lingering(h))
dog.components.combat.target=actor;dog.sg.currentstate.name="attack"
local paw=proposed
local stop=Combat.WatchHit(actor,paw)
actor.listeners.onhitother(actor,{target=dog,weapon=regular,from_doattack=true,damageresolved=34})
stop()
assert(Combat.Work(h,dog) and proposed.wickerStep=="DODGE_HOUND")
local x=actor.x
actor.x=proposed.point.x
assert(actor.x>x+1.6 and Combat.Assess(h,dog).stage~="dodge")
actor.x=x
dog.prefab="firehound"
do
    local c,old=dog.components.combat,actor._wickerPursuitWatch
    local recent=c.IsRecentTarget
    c.target,c.IsRecentTarget,dog.sg.currentstate.name=nil,yes,"taunt"
    actor._wickerPursuitWatch={[dog]={focus=GetTime()}}
    local row={{v=dog}}
    assert(Combat.GroupKit(h,row),"recent elemental hound still needs the group kit")
    c.target=teammate
    assert(not Combat.GroupKit(h,row),"retargeted hound must not be pursued")
    c.target=nil
    actor._wickerPursuitWatch[dog].focus=GetTime()-3
    assert(not Combat.GroupKit(h,row),"barking cannot renew pursuit")
    actor._wickerPursuitWatch=old
    c.target,c.IsRecentTarget,dog.sg.currentstate.name=actor,recent,"attack"
end
do -- One on its own goes to the pack's director. Refused, it chased her for half a day (E05).
    local real,asked=Combat.Group,{}
    function Combat.Group(_,min) asked[#asked+1]=min or 2; if min==1 then return true,true end return false end
    assert(Combat.Work(h,dog)==true and asked[#asked]==1,"a lone fire hound is fought")
    function Combat.Group() return false end
    assert(not Combat.Work(h,dog),"an elemental hound must not fall through to generic defense")
    Combat.Group=real
end
pig.IsAsleep=no;pig.Transform={GetRotation=zero};pig.components.health.currenthealth=525
pig.components.combat.target=actor;pig.sg.currentstate.name="attack";lunge=true;elapsed=.4
visible={pig};assert(Timing.Kind(pig)=="werepig" and Combat.Work(h,pig) and proposed.wickerStep=="DODGE_WEREPIG")
lunge=false;elapsed=.76;assert(Combat.Assess(h,pig).stage=="strike")
pig._wickerPigCustody="protected";assert(not Combat.Assess(h,pig))
dog.prefab="hound";dog.components.health.currenthealth=50;dog.sg.currentstate.name="idle"
visible={dog};inv.equipslots.hands=dart;items={dart,hat};actor.x=6
assert(not Combat.Plan(h,dog), "no ordinary dart for a hound even if already in hand")
do
    -- Sanity ran out in a long duel: the horror must not end it.
    local raid=require("wicker_raid")
    local was=raid.Destructive
    local boss=enemy("deerclops",4,75,4000)
    local horror=enemy("crawlinghorror",5,20,300)
    local plain=boss.HasTag
    boss.components.combat.target,horror.components.combat.target=actor,actor
    horror.HasTag=function(_,t) return t=="shadowcreature" end
    raid.Destructive=function(v) return v==boss end
    visible={boss,horror}
    local Duel=require("wicker_combat_duel")
    local work=Duel.Work
    local why
    Duel.Work=function(_,v,kit)
        local _,refused=kit(h,v,require("wicker_combat_profiles").Get(v))
        why=refused
        return false,"probe"
    end
    Combat.Work(h,boss)
    assert(not (why and why:find("^not isolated")),"a sanity horror does not end the duel with a giant")
    raid.Destructive=no
    Combat.Work(h,boss)
    assert(why:find("^not isolated"),"other fights still wait")
    Duel.Work=work
    raid.Destructive=was
end
print("PASS isolated frog, mosquito, hound and aggressive werepig native attack frames, crowd refusal, farm authority and safe withdrawals")

-- Day 273. Two hostile mutant birds can be dispatched without provisions,
-- without waiting for isolation, and without recording an escape.
do
    local before=retreat
    local crow=enemy("bird_mutant",5,10,20)
    local spitter=enemy("bird_mutant_spitter",7,10,20)
    crow.GetPosition,spitter.GetPosition=pig.GetPosition,pig.GetPosition
    actor.x=0
    visible={crow,spitter}
    inv.equipslots.hands=nil
    c.combat.InCooldown=no
    c.combat.GetCooldown=function() return .3 end
    local function attack(v)
        proposed=nil
        assert(Survival.Emergency(h,"mutant_bird",v))
        assert(proposed.action==ACTIONS.ATTACK and proposed.target==v and proposed.validfn())
        return proposed
    end
    local a=attack(crow)
    do
        local hp,aggro,lock=c.health.currenthealth,crow.components.combat.target,spitter.components.combat.target
        crow.components.combat.target,spitter.components.combat.target=actor,actor
        local _,_,melee=Combat.BirdTarget(actor,crow)
        local _,_,ranged=Combat.BirdTarget(actor,spitter)
        assert(ranged>melee,"an active shooter before an idle melee bird")
        crow.x,c.health.currenthealth=14,5
        assert(not Combat.BirdTarget(actor,crow) and Combat.BirdTarget(actor,spitter),"do not abandon treatment for distant melee aggro")
        crow.x,c.health.currenthealth=5,hp
        assert(Combat.Replan(h,a,false,require("wicker_land_navigation").NoRoute))
        assert(not Combat.BirdTarget(actor,crow) and Combat.BirdTarget(actor,spitter),"a route refusal releases the other targets")
        now=now+4
        crow.components.combat.target,spitter.components.combat.target=aggro,lock
        assert(Combat.BirdTarget(actor,crow),"retry a previously blocked bird")
    end
    local release=Combat.WatchHit(actor,a)
    actor.listeners.onhitother(actor,{target=spitter,from_doattack=true,damageresolved=10})
    assert(not a.wickerEffect)
    actor.listeners.onhitother(actor,{target=crow,from_doattack=true,damageresolved=10})
    assert(a.wickerEffect,"unarmed hits also require a real damage receipt")
    release()
    crow.components.health.currenthealth=0
    assert(not a.validfn() and not Combat.BirdTarget(actor,crow))
    c.combat.InCooldown=yes
    local ok,_,delay,signal=Survival.Emergency(h,"mutant_bird",spitter)
    assert(not ok and delay==.3 and signal=="combat_cooldown")
    c.combat.InCooldown=no
    inv.equipslots.hands=regular
    spitter.components.combat.target=nil
    local b=attack(spitter)
    assert(b.wickerCombat.weapon==regular)
    spitter.x=12
    assert(not b.validfn(),"do not chase a departing bird")
    spitter.components.combat.target=actor
    assert(b.validfn())
    spitter.x=40
    assert(not b.validfn(),"long-range aggro does not trigger a trip")
    spitter.x=5
    spitter.components.inventoryitem={owner=teammate}
    assert(not b.validfn(),"leave captured birds alone")
    spitter.components.inventoryitem.owner=nil
    TheWorld.Pathfinder.IsClear=no
    assert(not b.validfn(),"do not pursue through walls")
    TheWorld.Pathfinder.IsClear=yes
    Combat.Failed(h,b)
    assert(not Combat.BirdTarget(actor,spitter))
    now=now+4
    assert(Combat.BirdTarget(actor,spitter))
    assert(not Combat.BirdTarget(actor,enemy("crow",1,25,0)) and retreat==before)
    do
        local world,find,hunger=TheWorld.components,TheSim.FindEntities,c.hunger
        local heaters={}
        local bone=entity("skeleton_player",10)
        bone.GetPosition=pig.GetPosition
        local home=Vector3(0,0,0)
        TheWorld.components={wicker_hearth={GetHome=function() return home end}}
        TheSim.FindEntities=function(_,x,_,z,r,tags)
            if tags and tags[1]=="HASHEATER" then return heaters end
            if tags and tags[1]=="playerskeleton" and tags[2]=="HAMMER_workable"
                and (x-bone.x)^2+z^2<=r*r then return {bone} end
            return {}
        end
        c.hunger={current=90}
        spitter.x,spitter.components.combat.target=12,nil
        local reachable,guard=Combat.BirdTarget(actor,spitter)
        assert(reachable and guard==bone and not Combat.HailGuard(actor))
        assert(Survival.Emergency(h,"guard_flock",spitter) and proposed.target==spitter)
        TheWorld.state.islunarhailing=true
        assert(Combat.HailGuard(actor)==bone and Survival.Emergency(h,"lunar_hail",bone))
        assert(proposed.action==ACTIONS.WALKTO and proposed.point.x<0 and proposed.validfn())
        actor.x=-13
        assert(not Combat.DrawFlock(h,bone),"do not walk back into the drop ring")
        do
            local field,dark=require("wicker_field_safety"),require("wicker_dark")
            local leg,point,access=field.SafeLeg,field.SafePoint,dark.WorkAccess
            local temp,available,walk=c.temperature,h.available,h.walkOut
            local function furnace(x,z)
                local v=entity("dragonflyfurnace",x)
                v.components.heater={}
                function v:GetPosition() return Vector3(x,0,z) end
                return v
            end
            local outer=furnace(-14,-10.5)
            heaters={furnace(-5,3.5),outer}
            field.SafeLeg,field.SafePoint,dark.WorkAccess=yes,yes,yes
            actor.x=-14
            c.temperature={GetCurrent=function() return 6 end,rate=-1,delta=-16}
            local valid
            h.available=yes
            h.walkOut=function(_,v,stand,check)
                assert(v==outer and stand:Dist(v:GetPosition())<3.5 and stand:Dist(bone:GetPosition())>=22)
                valid=check
                return true
            end
            assert(Survival.Emergency(h,"lunar_hail",bone) and valid())
            dark.WorkAccess=no
            assert(not valid() and not Survival.Emergency(h,"lunar_hail",bone))
            dark.WorkAccess=yes
            heaters={furnace(10,23),furnace(34,0)}
            assert(not Survival.Emergency(h,"lunar_hail",bone),"reject an inner stand or a path crossing the ring")
            heaters={outer}
            c.temperature.rate=1
            assert(not Survival.Emergency(h,"lunar_hail",bone),"stay still when warming")
            TheWorld.state.islunarhailing=false
            assert(not valid())
            TheWorld.state.islunarhailing=true
            c.temperature,h.available,h.walkOut=temp,available,walk
            field.SafeLeg,field.SafePoint,dark.WorkAccess=leg,point,access
        end
        actor.x=0
        c.hunger.current=5
        assert(not Combat.HailGuard(actor))
        c.hunger.current=90
        home=Vector3(100,0,0)
        assert(not Combat.HailGuard(actor) and not Combat.BirdTarget(actor,spitter))
        TheWorld.state.islunarhailing=nil
        assert(not proposed.validfn())
        spitter.x,spitter.components.combat.target=5,actor
        TheWorld.components,TheSim.FindEntities,c.hunger=world,find,hunger
    end
    do -- beside the player's own Brightshade: in and out, never past the plant (E05)
        local V={}
        V.__index=V
        local function vec(x,z) return setmetatable({x=x,y=0,z=z},V) end
        V.__add=function(p,q) return vec(p.x+q.x,p.z+q.z) end
        V.__sub=function(p,q) return vec(p.x-q.x,p.z-q.z) end
        V.__mul=function(p,n) return vec(p.x*n,p.z*n) end
        function V:DistSq(q) return (self.x-q.x)^2+(self.z-q.z)^2 end
        function V:Dist(q) return math.sqrt(self:DistSq(q)) end
        local Shade,Nav=require("wicker_brightshade"),require("wicker_land_navigation")
        local near,visit,leg,me,it,hp=Shade.Near,Shade.VisitNearby,Nav.Leg,actor.GetPosition,spitter.GetPosition,c.health.currenthealth
        local find,vines,plantX=TheSim.FindEntities,{},0
        TheSim.FindEntities=function(_,_,_,_,_,tags) return tags and tags[1]=="lunarthrall_plant_vine_end" and vines or {} end
        local plant={prefab="lunarthrall_plant",GetPosition=function() return vec(plantX,0) end}
        actor.GetPosition=function() return vec(11,0) end
        spitter.GetPosition=function() return vec(3.2,0) end
        Shade.Near=function(p) return p.x<8 and plant or nil end
        Shade.VisitNearby=function(_,_,fn) fn(plant,8) end
        Nav.Leg=function(_,_,_,_,_,fighting) return fighting==true end
        c.health.currenthealth=70
        assert(Combat.BirdTarget(actor,spitter),"a dash from the far side of the bird")
        plantX=6
        assert(not Combat.BirdTarget(actor,spitter),"not up against the plant")
        plantX,vines=0,{plant}
        assert(not Combat.BirdTarget(actor,spitter),"not with a vine out")
        vines={}
        c.health.currenthealth=40
        assert(not Combat.BirdTarget(actor,spitter),"not when one vine would kill her")
        Shade.Near,Shade.VisitNearby,Nav.Leg,actor.GetPosition,spitter.GetPosition,c.health.currenthealth=near,visit,leg,me,it,hp
        TheSim.FindEntities=find
    end
    print("PASS close mutant birds, unarmed native hit, cooldown, path, range, captive and ordinary bird exclusions")
end

-- Only an explicitly directed target without a playbook gets a stock opener.
do
    local Targets=require("wicker_combat_targets")
    local duel=require("wicker_combat_duel")
    local owner={}
    TheWorld.components.wicker_survivor=owner
    local foe=enemy("pigman",1,100,20)
    foe.GetPosition=pig.GetPosition
    foe.components.combat.defaultdamage=20
    visible={foe}
    c.health.currenthealth=c.health.maxhealth
    inv.equipslots.hands=regular
    items={regular}
    proposed=nil
    c.health.currenthealth=.2*c.health.maxhealth
    Targets.Assist(foe,2)
    local acted,why=Combat.Work(h,foe)
    assert(not acted and why=="health floor" and not proposed)
    owner.playerOrder={kind="hunt",id=73}
    Targets.Bind(owner.playerOrder,foe)
    acted,why=Combat.Work(h,foe)
    assert(not acted and why=="health floor" and not proposed)
    c.health.currenthealth=.28*c.health.maxhealth
    local profile,work=duel.Profile,duel.Work
    duel.Profile=yes
    duel.Work=no
    assert(not Combat.Work(h,foe) and not proposed,"an unnamed refusal cannot reopen the hunt")
    duel.Work=function() return false,"wait",.2,"combat_cooldown" end
    local _,_,delay,signal=Combat.Work(h,foe)
    assert(delay==.2 and signal=="combat_cooldown" and not proposed)
    duel.Profile,duel.Work=profile,work
    assert(duel.Profile(foe).class=="kite","a marked pig that retaliates needs its dodge")
    foe.tags.werepig=true
    assert(not duel.Profile(foe),"never intercept the werepig feeding encounter")
    foe.tags.werepig=nil
    foe.components.combat.target=nil
    assert(not duel.Profile(foe),"a neutral village pig has no reactive duel yet")
    c.combat.InCooldown=yes
    _,_,delay,signal=Combat.Work(h,foe)
    assert(signal=="combat_cooldown" and not proposed)
    c.combat.InCooldown=no
    assert(Combat.Work(h,foe) and proposed.wickerStep=="HUNT_STRIKE" and proposed.validfn())
    owner.playerOrder.cancel=true
    assert(not proposed.validfn(),"cancelling the hunt revokes the opening even during assist")
    -- A fruit fly, faster than she is, chased her until she froze (E05).
    owner.playerOrder=nil
    local fly=enemy("fruitfly",1,100,5)
    fly.GetPosition=pig.GetPosition
    fly.components.combat.defaultdamage=5
    fly.components.combat.target=actor
    fly.components.health.maxhealth=100
    visible={fly}
    c.health.currenthealth=.1*c.health.maxhealth
    proposed=nil
    assert(Combat.Work(h,fly) and proposed.wickerStep=="HUNT_STRIKE" and proposed.validfn(),"a pest is struck at any health")
    items,inv.equipslots.hands={},nil
    local old=c.combat.GetWeapon
    c.combat.GetWeapon=function() end
    proposed=nil
    assert(Combat.Work(h,fly) and proposed.wickerStep=="HUNT_STRIKE","with bare hands if need be")
    c.combat.GetWeapon=old
    local hound=enemy("clayhound",3,150,20)
    hound.components.combat.defaultdamage=20
    hound.components.combat.target=actor
    visible={fly,hound}
    assert(not Combat.Petty(actor,fly),"not with a real attacker beside it")
    visible={fly}
    fly.components.combat.target=nil
    assert(not Combat.Petty(actor,fly),"nor one that is leaving her alone")
    print("PASS one combat decision owns refusal, wait, health floor and opening attack")
end
