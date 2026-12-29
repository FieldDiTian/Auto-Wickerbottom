-- Lua 5.1. Group director: the dodge that leaves several windups at once,
-- the cane for steps the walk cannot finish, the safe-swing test, target
-- choice, armor first and the leave rule for groups she can or cannot outrun.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"),"set DST_SCRIPTS")
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
FRAMES=1/30
TUNING={CANE_SPEED_MULT=1.25}
local now=0
function GetTime() return now end
local function yes() return true end
local function no() return false end
ACTIONS={ATTACK={id="ATTACK"},WALKTO={id="WALKTO"},EQUIP={id="EQUIP"},UNEQUIP={id="UNEQUIP"},READ={id="READ"}}
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
TheWorld={Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes},Pathfinder={IsClear=yes}}
local world={}
TheSim={FindEntities=function() return world end}
function BufferedAction(doer,target,action,item,point)
    return {doer=doer,target=target,action=action,invobject=item,point=point}
end
package.loaded.wicker_amulet={Is=no}
package.loaded.wicker_land_navigation={Leg=yes,Inland=function(a) return a end,Clear=function(a,b,caps) return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,caps or {}) end}
package.loaded.wicker_keepout={Contains=no}

local Group=require("wicker_combat_group")

local function entity(name,x,z)
    local v={prefab=name,tags={},components={},listeners={},pos=Vector3(x or 0,0,z or 0)}
    function v:IsValid() return true end
    function v:HasTag(t) return self.tags[t] end
    function v:GetPosition() return Vector3(self.pos.x,0,self.pos.z) end
    function v:GetDistanceSqToInst(o) return self.pos:DistSq(o.pos) end
    function v:IsNear(o,r) return self:GetDistanceSqToInst(o)<=r*r end
    function v:ListenForEvent(e,fn) self.listeners[e]=self.listeners[e] or {};self.listeners[e][fn]=true end
    function v:RemoveEventCallback(e,fn) if self.listeners[e] then self.listeners[e][fn]=nil end end
    function v:Fire(e) for fn in pairs(self.listeners[e] or {}) do fn(self) end end
    function v:DoTaskInTime(t,fn) self.delayed={t=t,fn=fn};return {Cancel=function() end} end
    return v
end

local actor=entity("wickerbottom",0,0)
local hp={currenthealth=125,maxhealth=125,IsDead=function(h) return h.currenthealth<=0 end}
local weapon={prefab="spear"}
local cane={prefab="cane"}
local held=weapon
local cool=0
local herSpeed=6
actor.components.health=hp
actor.components.locomotor={GetRunSpeed=function() return herSpeed end}
actor.components.combat={GetWeapon=function() return held end,InCooldown=function() return cool>0 end,GetCooldown=function() return cool end}
actor.sg={HasStateTag=function() return false end}
actor.components.inventory={GetEquippedItem=function() return held end}
local pushed
function actor:PushBufferedAction(a) pushed=a;held=a.invobject;herSpeed=held==cane and 7.5 or 6 end
actor.components.playeractionpicker={GetInventoryActions=function(_,item) return {{action=ACTIONS.EQUIP,invobject=item}} end}

local function creature(name,x,z,speed)
    local v=entity(name,x,z)
    v.state={name="idle",tags={},t=0}
    v.sg={HasStateTag=function(_,t) return v.state.tags[t] end,GetTimeInState=function() return v.state.t end}
    v.sg.currentstate=v.state
    local recharge=0
    v.components.combat={target=actor,CalcHitRangeSq=function() return 3.5^2 end,GetCooldown=function() return recharge end,
        InCooldown=function() return recharge>0 end}
    v.components.health={currenthealth=150,IsDead=no}
    v.components.locomotor={GetRunSpeed=function() return speed or 10 end,walkspeed=1}
    function v.enter(state,tags,t) v.state={name=state,tags=tags or {},t=t or 0};v.sg.currentstate=v.state end
    function v.recharge(n) recharge=n end
    world[#world+1]=v
    return v
end

local submitted
local reflexes=0
local h={actor=actor,submit=function(a) submitted=a end,findAction=function(list,action)
    for _,a in ipairs(list) do if a.action==action then return a end end
end}
h.reflex=function() reflexes=reflexes+1 end
h.wakeForDecision=function() end
local armor
local function kitFor(extra)
    return function()
        local k={weapon=weapon,reach=2.5,damage=34,hit=20,armor={},hits={},cane=nil}
        for key,value in pairs(extra or {}) do k[key]=value end
        return k
    end
end
local function reset()
    world={} submitted=nil pushed=nil reflexes=0 cool=0 held=weapon herSpeed=6
    hp.currenthealth=125 actor.pos=Vector3(0,0,0)
    if h.group then h.group.close() end
end
local function engaged() return (Group.Engaged(actor)) end
do
    creature("shadow_knight",3,0)
    creature("shadow_rook",0,5)
    creature("shadow_bishop",0,-5)
    local group,unknown=Group.Engaged(actor)
    assert(#group==3 and not unknown)
    creature("hound",4,4)
    assert(select(2,Group.Engaged(actor)),"an unrelated pack changes the fight")
    reset()
    creature("twinofterror1",3,0)
    creature("twinofterror2",4,0)
    assert(#engaged()==2)
    creature("eyeofterror",4,1)
    assert(select(2,Group.Engaged(actor)),"sharing a profile does not confer membership")
    reset()
end

-- Two hounds beside her, ready and never striking: after two seconds of
-- standing in place she opens the exchange.
do
    reset()
    creature("hound",2.2,0);creature("hound",0,2.3)
    local t0,clock=GetTime(),GetTime
    local kit=kitFor()()
    local first=Group.Assess(h,engaged(),kit)
    local struck
    for i=1,40 do
        GetTime=function() return t0+i*.1 end
        local plan=Group.Assess(h,engaged(),kit)
        if plan and plan.stage=="attack" then struck=i*.1 break end
    end
    GetTime=clock
    assert(struck and struck<=2.3,"a stand-off ends with her blow: "..tostring(struck).." first="..tostring(first and first.why or first and first.stage))
    h.groupHold=nil;reset()
end

-- Even through armor, move across a spin. With one chick still
-- spinning outside reach, close on the dizzy one instead.
do
    reset()
    local a=creature("mossling",2,0,8)
    local b=creature("mossling",2.4,0,8)
    a.enter("spin_loop",{busy=true,spinning=true})
    b.enter("spin_pre",{busy=true})
    local kit=kitFor({hit=5,cane=cane})()
    local plan=Group.Assess(h,engaged(),kit)
    assert(plan.stage=="dodge" and math.abs(plan.point.z)>math.abs(plan.point.x))
    a.enter("spin_pst_loop",{busy=true})
    b.pos=Vector3(12,0,0)
    plan=Group.Assess(h,engaged(),kit)
    assert(plan.stage=="attack" and plan.target==a)
    b.enter("spin_pst_loop",{busy=true})
    b.pos=Vector3(-2,0,0)
    assert(Group.Assess(h,engaged(),kit).stage=="attack")
    reset()
end

-- Known, hostile birds can finish their spin together outside
-- normal pursuit. No stale targets after disengagement or timeout.
do
    reset()
    local a,b=creature("mossling",2,0,8),creature("mossling",3,0,8)
    a.mother_dead,b.mother_dead=true,true
    a.enter("spin_pre",{busy=true})
    b.enter("spin_pre",{busy=true})
    assert(Group.Work(h,engaged(),kitFor({cane=cane})))
    local opening=require("wicker_combat_duel").Opening
    a.pos=Vector3(26,0,0)
    b.pos=Vector3(27,0,0)
    assert(not opening(h))
    a.enter("spin_pst_loop",{busy=true})
    b.enter("spin_pst_loop",{busy=true})
    assert(opening(h)==a)
    a.components.combat.target=nil
    assert(opening(h)==b)
    b.pos=Vector3(31,0,0)
    assert(not opening(h))
    b.pos=Vector3(25,0,0)
    now=now+7
    assert(not opening(h))
    now=now-7
    reset()
    a,b=creature("mossling",8,0,8),creature("mossling",9,0,8)
    a.mother_dead,b.mother_dead=true,true
    a.enter("spin_loop",{busy=true})
    b.enter("spin_pre",{busy=true})
    local list=engaged()
    world={entity("lightning_rod",-29,0)}
    local plan=Group.Assess(h,list,kitFor({cane=cane})())
    assert(plan.stage=="space" and plan.point.x<0 and plan.cane==cane)
    world={}
    assert(Group.Assess(h,list,kitFor()()).stage=="wait")
    reset()
end

-- Two hounds on either side winding up together: no single step at her own
-- speed clears both 4.1 radii in 16 frames; the cane makes it.
reset()
local a=creature("hound",2.5,0)
local b=creature("hound",-2.5,0)
a.enter("attack",{attack=true},0) b.enter("attack",{attack=true},0)
local list=engaged()
assert(#list==2)
local plan=Group.Assess(h,list,kitFor()())
assert(plan.stage=="dodge" and plan.cane==nil,"without a cane she still takes the least-bad step")
plan=Group.Assess(h,engaged(),kitFor({cane=cane})())
assert(plan.stage=="dodge" and plan.cane==cane,"the cane step clears both")
assert(Group.Work(h,engaged(),kitFor({cane=cane})))
assert(held==cane and submitted.wickerStep=="GROUP_DODGE")
plan.point=submitted.point
assert(plan.point:Dist(a.pos)>=4.1-1e-6 and plan.point:Dist(b.pos)>=4.1-1e-6,"outside both radii")
assert(math.abs(plan.point.z)>3,"perpendicular to the pair")

-- One winding up, another standing ready: the step leaves the first and does
-- not walk into the second.
reset()
a=creature("hound",2,0)
b=creature("hound",-3,3)
a.enter("attack",{attack=true},0)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="dodge" and plan.point:Dist(a.pos)>=4.1-1e-6)
assert(plan.point:Dist(b.pos)>actor.pos:Dist(b.pos)-1,"does not close on the ready hound")

-- Swings: the fewest hits first, and a stun-locked spider before anything.
reset()
local s1=creature("spider",2,0,5) s1.components.health.currenthealth=100
local s2=creature("spider",0,2,5) s2.components.health.currenthealth=30
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack" and plan.target==s2,"the one that dies in one hit")
s2.components.health.currenthealth=60
s1.enter("hit",{hit=true})
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack" and plan.target==s1,"keep the stun-lock going")

-- No swing while another can reach her and bite before it lands.
reset()
a=creature("hound",2,0) a.recharge(1.5)
b=creature("hound",-3.6,0) b.recharge(0)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack","a ready hound at its own edge leaves time to step out after the swing")
b.pos=Vector3(-2,0,0)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage~="attack","a ready hound 2 m away does not")
b.recharge(1.2)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack" and plan.target==a)
-- Nor at a rhythm creature about to wind up with her in its radius.
a.recharge(.1)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage~="attack")

-- Armor is on before the group is assessed (Combat.Dress), windup or not: two
-- grass suits stayed in the pack while twelve hounds took 90 health (SV1).
do
    reset()
    a=creature("hound",2,0) b=creature("hound",-2,0)
    a.enter("attack",{attack=true},0)
    local worn={}
    local function piece(slot) return {components={armor={},equippable={equipslot=slot}}} end
    local vest,hat=piece("body"),piece("head")
    local kept={}
    for _,id in ipairs({"wicker_combat_gear","wicker_combat_movement"}) do kept[id]=package.loaded[id] end
    local source=assert(io.open("autonomous_wickerbottom/scripts/wicker_combat.lua")):read("*a")
    local body=source:match("(local function dress%(h,list%).-\nend)\nCombat%.Dress")
    package.loaded.wicker_combat_movement={Equip=function(_,i) worn[i.components.equippable.equipslot]=i return true end}
    local shade=piece("head")
    local armor={body={item=vest,n=12},head={item=hat,n=12}}
    local dress=assert(loadstring("local received,Gear,EQUIPSLOTS=... ;"..body.." return dress"))(
        function(_,_,_,n) return n end,
        {Items=function() return {vest,hat} end,ArmorBySlot=function() return armor end,SummerHat=function() return shade end},
        {BODY="body",HEAD="head"})
    local list={{v={components={combat={GetWeapon=no,CalcDamage=function() return 20 end}}}}}
    local d2=9
    local who={actor={components={inventory={GetEquippedItem=function(_,slot) return worn[slot] end}},GetDistanceSqToInst=function() return d2 end}}
    d2=400;dress(who,list);assert(not worn.body,"not for a pack still far off")
    d2=9;dress(who,list);assert(worn.body==vest and worn.head==hat,"both pieces at once, with a bite on the way")
    local state=TheWorld.state
    who.actor.components.temperature={rate=1}
    TheWorld.state={issummer=true}
    armor.head=nil
    dress(who,list)
    assert(worn.head==hat,"never remove a worn helmet for shade")
    worn.head=nil
    dress(who,list)
    assert(worn.head==shade and worn.body==vest,"shade the empty slot while fighting in summer")
    TheWorld.state=state
    for id,v in pairs(kept) do package.loaded[id]=v end
end

do
    reset()
    local state=TheWorld.state
    TheWorld.state={issummer=true}
    local umbrella={prefab="umbrella",components={insulator={GetInsulation=function() return 120,"summer" end}}}
    held=umbrella
    creature("hound",9,0) creature("hound",10,0)
    local step=assert(Group.Assess(h,engaged(),kitFor()()))
    assert(step.stage~="equip","keep shade while spacing for the next swing")
    reset()
    held=umbrella
    creature("hound",2,0).recharge(1.5) creature("hound",10,0)
    step=assert(Group.Assess(h,engaged(),kitFor()()))
    assert(step.stage=="equip" and step.item==weapon,"draw for an actual swing")
    TheWorld.state=state
end

-- Leaving: spiders (5) are outrun, hounds (10) are not.
reset()
hp.currenthealth=40
creature("spider",2,0,5) creature("spider",-2,0,5)
local _,why=Group.Assess(h,engaged(),kitFor()())
assert(why=="estimate","low health against a group she outruns")
-- A suit about to break is priced as what it can still stop (E05).
reset()
hp.currenthealth=100
for i=1,8 do local s=creature("spider",3+i*.1,(i-4.5)*.3,5) s.recharge(3) end
local list=engaged()
for _,e in ipairs(list) do e.speed=5 end
local whole=Group.Estimate(h.actor,list,{hit=4,damage=34,absorbed=.8,armorLeft=1000})
local worn=Group.Estimate(h.actor,list,{hit=4,damage=34,absorbed=.8,armorLeft=11})
assert(worn>whole*3,"a worn-out suit does not discount the bites")
-- Hit first, step after: a frog tongue that just started (25 frames) leaves
-- room for her swing and the walk out; late in the windup it does not.
reset()
local f1=creature("frog",2.5,0,8) f1.recharge(0)
local f2=creature("frog",-2.5,0,8) f2.recharge(.9)
f1.enter("attack",{attack=true},0)
f1.listeners.newstate=nil
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack","swing while a fresh 25-frame windup leaves room")
f1.enter("attack",{attack=true},18*FRAMES)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="dodge","seven frames left: step out now")
-- A hound's 16-frame bite at the edge of its radius leaves no such room.
reset()
a=creature("hound",3,0) a.enter("attack",{attack=true},0)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="dodge")

-- Frog rain: every hit on a frog calls up to five idle frogs within 30. With
-- one idle frog near, two frogs on her are walked away from (a frog hops at
-- about 4 m/s over a chase, she runs 6); with none near they are fought.
reset()
f1=creature("frog",2.5,0,8) f1.recharge(.5)
f2=creature("frog",-2.5,1,8) f2.recharge(.5)
local idle=creature("frog",12,0,8) idle.components.combat.target=nil
local why
plan,why=Group.Assess(h,engaged(),kitFor()())
assert(plan==nil and why=="recruits","an idle frog nearby: walk away, "..tostring(why))
assert(Group.Recruits(f1)==1)
idle.components.combat.target=actor
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan and plan.stage~=nil,"no idle frog left to call: fight")
-- With no lane out (the pond retreat found none) she stays for a while.
idle.components.combat.target=nil
h.groupStayUntil=GetTime()+8
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan~=nil,"no lane out: fight the frogs on her")
h.groupStayUntil=nil
-- Walking out of a frog rain: the leg passes no frog within 4.5.
reset()
for _,q in ipairs({{5,0},{-5,0},{0,-5},{4,4},{-4,4}}) do local f=creature("frog",q[1],q[2],8) f.components.combat.target=nil end
local goal=Group.Evade(actor,"frog")
assert(goal and goal.z>4,"leaves through the open side")
for _,f in ipairs(world) do assert(goal:Dist(f.pos)>3,"does not end beside a frog") end
-- Surrounded by frogs she stays and fights even with idle ones about.
reset()
for k=0,3 do local f=creature("frog",2.5*math.cos(k*math.pi/2),2.5*math.sin(k*math.pi/2),8) f.recharge(.5) end
idle=creature("frog",12,0,8) idle.components.combat.target=nil
plan,why=Group.Assess(h,engaged(),kitFor()())
assert(plan~=nil,"surrounded: no walking out, "..tostring(why))

-- Brawl: an armored hound bite (4 of 125) is taken while she is above 70%
-- and keeps swinging; below it, the windup is dodged again.
reset()
a=creature("hound",2,0) a.recharge(1.5)
b=creature("hound",-2.6,0) b.enter("attack",{attack=true},0)
local hits={[a]=4,[b]=4}
plan=Group.Assess(h,engaged(),kitFor({hits=hits})())
assert(plan.stage=="attack" and plan.target==a,"swing through a 4-damage bite at full health")
hp.currenthealth=80
plan=Group.Assess(h,engaged(),kitFor({hits=hits})())
assert(plan.stage=="dodge","dodge again below 70%")
hp.currenthealth=80
hits={[a]=2,[b]=2}
plan=Group.Assess(h,engaged(),kitFor({hits=hits})())
assert(plan.stage=="attack","a 2-damage frog bite is still taken at 64%")

-- Surrounded, there is no corridor to leave by: fight.
reset()
hp.currenthealth=40
for i=0,5 do local t=i*math.pi/3 creature("spider",2.5*math.cos(t),2.5*math.sin(t),5) end
assert(Group.Surrounded(actor,engaged()))
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan,"six spiders around her: no way out, so fight")
reset()
hp.currenthealth=40
creature("hound",2,0) creature("hound",-6,0)
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan,"turning her back on hounds takes every bite: fight on")

-- Losing to hounds: the sleep book, but only once no bite can land during
-- the read.
reset()
hp.currenthealth=40
a=creature("hound",2,0) a.recharge(.2) a.components.sleeper={IsAsleep=no}
b=creature("hound",-6,0) b.recharge(1.8) b.components.sleeper={IsAsleep=no}
local book={prefab="book_sleep"}
plan=Group.Assess(h,engaged(),kitFor({sleep=book})())
assert(plan.stage~="read","the close hound bites before the read ends")
a.recharge(1.9)
a.pos=Vector3(5,0,0)
plan=Group.Assess(h,engaged(),kitFor({sleep=book})())
assert(plan.stage=="read" and plan.item==book)
hp.currenthealth=125
plan=Group.Assess(h,engaged(),kitFor({sleep=book})())
assert(plan.stage~="read","a fight she is winning keeps the book")
-- A pack of four running in is put to sleep at full health.
for k=1,2 do local c=creature("hound",19+k,k) c.recharge(0) c.components.sleeper={IsAsleep=no} end
plan=Group.Assess(h,engaged(),kitFor({sleep=book})())
assert(plan.stage=="read","four hounds arriving: read before they land")

do
    reset()
    for i=1,4 do
        local c=creature("mossling",12+i,i,8)
        c.components.sleeper={IsAsleep=no}
        c.mother_dead=true
        c.recharge(2)
    end
    hp.currenthealth=83
    local safe=Group.Assess(h,engaged(),kitFor({sleep=book,hit=3})())
    assert(safe and safe.stage~="read","keep the brood engaged at 83 hp with armor")
    local risky=Group.Assess(h,engaged(),kitFor({sleep=book,hit=30})())
    assert(risky and risky.stage=="read","keep the escape if expected losses cross the floor")
end

-- Ice hounds: no killing blow while her coldness would add up to a freeze;
-- a full-health one is still hit, and so is any once the cold wears off.
reset()
local ice=creature("icehound",2,0) ice.recharge(1.5) ice.components.health.currenthealth=20
local other=creature("hound",-9,0) other.recharge(1.5)
actor.components.freezable={coldness=2,ResolveResistance=function() return 4 end}
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage~="attack","the second chill would freeze her")
ice.components.health.currenthealth=100
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack" and plan.target==ice,"not a killing blow")
ice.components.health.currenthealth=20
actor.components.freezable.coldness=0
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="attack" and plan.target==ice)
actor.components.freezable=nil

do
    reset()
    creature("hound",20,0)
    assert(Group.CanPause(actor,47*FRAMES))
    local closer=creature("hound",9,0)
    assert(not Group.CanPause(actor,47*FRAMES),"a second pursuer closes during crafting")
    closer.pos=Vector3(4.2,0,0)
    closer.enter("attack",{attack=true},.2)
    local tinder=require("wicker_combat_tinder")
    local lead=tinder.Lead
    tinder.Lead=function() return Vector3(12,0,0) end
    assert(Group.Assess(h,engaged(),kitFor()()).stage=="wait","a clear endpoint beyond the attacker is unsafe")
    tinder.Lead=function() return Vector3(-12,0,0) end
    assert(Group.Assess(h,engaged(),kitFor()()).stage=="space","can keep leading away")
    tinder.Lead=lead
end

-- Group combat and arbitration cannot disagree between two native bites.
do
    local Pursuit=require("wicker_pursuit")
    local start=now
    for _,name in ipairs({"firehound","icehound"}) do
        reset()
        local dog=creature(name,7.7,0)
        local c=dog.components.combat
        c.IsRecentTarget=yes
        dog.enter("taunt")
        c.target=nil
        assert(not Pursuit.Active(actor,dog) and #engaged()==0,"unseen dog")
        c.target=actor
        assert(Pursuit.Active(actor,dog))
        c.target=nil
        now=now+.5
        assert(Pursuit.Active(actor,dog) and #engaged()==1,"one fight across a taunt")
        assert(Group.Assess(h,engaged(),kitFor()()).stage=="wait","stay in sight while the hound barks")
        c.target=dog
        assert(not Pursuit.Active(actor,dog) and #engaged()==0,"retargeted")
        c.target=nil;c.IsRecentTarget=no
        assert(not Pursuit.Active(actor,dog) and #engaged()==0,"last target changed")
        c.IsRecentTarget=yes;dog.pos.x=11
        assert(not Pursuit.Active(actor,dog) and #engaged()==0,"no long chase")
        dog.pos.x=4;dog.enter("idle")
        assert(not Pursuit.Active(actor,dog) and #engaged()==0,"animation ended")
        dog.enter("taunt")
        assert(Pursuit.Active(actor,dog) and #engaged()==1)
        now=now+2.5
        assert(not Pursuit.Active(actor,dog) and #engaged()==0,"movement cannot extend the wait")
    end
    now=start;actor._wickerPursuitWatch=nil
end

-- Fire hounds: led off the grass, round the fence, and killed on bare ground.
do
    reset()
    local T=require("wicker_combat_tinder")
    local fire=creature("firehound",2,0) fire.recharge(1.5)
    local stock=TheSim.FindEntities
    local tufts,machine={Vector3(1,0,2),Vector3(-2,0,0)},nil
    TheSim.FindEntities=function(_,x,y,z,r,must)
        if must and must[1]=="canlight" then
            local out={}
            for _,p in ipairs(tufts) do if p:DistSq(Vector3(x,0,z))<=r*r then out[#out+1]={GetPosition=function() return p end} end end
            return out
        end
        if machine and not must and r==12 then return {machine} end
        return world
    end
    local fence=TheWorld.Pathfinder.IsClear
    TheWorld.state={isnight=false}
    h.tinderLead=nil
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(plan.stage=="space" and plan.why:find("bare ground"),"not beside the grass")
    local path=h.tinderLead.path
    local goal=path[#path]
    for _,p in ipairs(tufts) do assert(goal:Dist(p)>=T.CLEAR) end
    actor.pos=goal;fire.pos=goal+Vector3(2,0,0)
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(plan.stage=="attack" and plan.target==fire,"and killed there")
    actor.pos,fire.pos,h.tinderLead=Vector3(0,0,0),Vector3(2,0,0),nil
    TheWorld.Pathfinder.IsClear=no
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(h.tinderLead.refused and not (plan.why or ""):find("bare ground"),"shut in: she fights where she is")
    -- Every step of four shut by a fence near her; steps of two go round it.
    TheWorld.Pathfinder.IsClear=function(_,x,_,z,x2,_,z2) return (x2-x)^2+(z2-z)^2<9 end
    h.tinderLead=nil
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(plan.stage=="space" and plan.why:find("bare ground") and not h.tinderLead.refused,"a finer look finds the way")
    TheWorld.Pathfinder.IsClear=fence
    h.tinderLead=nil
    machine={prefab="firesuppressor",components={machine={IsOn=yes},fueled={IsEmpty=no}}}
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(plan.stage~="attack","a running machine is no reason to burn a pot")
    machine,h.tinderLead=nil,nil
    local old,field=package.loaded.wicker_dark,TheSim.GetLightAtPoint
    TheWorld.state.isnight=true
    TheSim.GetLightAtPoint=function()return 0 end
    local fuel=0
    package.loaded.wicker_dark={WornLightSeconds=function()return fuel end}
    local threat={{p={deathFire=true},pos=fire.pos,d=2}}
    assert(not T.Lead(h,threat),"unlit ground is not an escape with an empty lamp")
    fuel=T.PATIENCE+1
    assert(not T.Lead(h,threat),"one second cannot cover a trip out and back")
    fuel=70
    h.tinderLead=nil
    plan=Group.Assess(h,engaged(),kitFor({cane=cane})())
    assert(plan.stage=="space" and not plan.cane and plan.why:find("bare ground"),
        "carry the light beyond its current reach, without changing to a cane")
    fuel=0
    assert(not T.Lead(h,threat),"a cached route cannot outlive the light")
    package.loaded.wicker_dark,TheSim.GetLightAtPoint=old,field
    -- Empty ground just inside the home still fails on the very first
    -- flame. The lance can reach a dog that has not yet left the perimeter.
    local components,origin=TheWorld.components,Vector3(0,0,0)
    TheWorld.components={wicker_hearth={GetHome=function() return origin end,areas={}}}
    TheWorld.state.isnight=false
    tufts={}
    actor.pos,fire.pos=Vector3(28,0,0),Vector3(27,0,0)
    h.tinderLead={seen=now,since=now-T.PATIENCE-1}
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(plan.stage=="space" and plan.why:find("bare ground"),"a timeout cannot authorize a home fire")
    path=h.tinderLead.path
    assert(not T.InHome(path[#path],T.CLEAR),"leave the flung fire outside the compound")
    actor.pos,fire.pos=Vector3(38,0,0),Vector3(36,0,0)
    h.tinderLead=nil
    assert(Group.Assess(h,engaged(),kitFor()()).stage~="attack","the fighter is clear, the hound is not")
    actor.pos,fire.pos=Vector3(43,0,0),Vector3(41,0,0)
    assert(Group.Assess(h,engaged(),kitFor()()).stage=="attack")
    do
        actor.pos=Vector3(39,0,0)
        h.tinderLead=nil
        local outside={p={deathFire=true},pos=Vector3(40,0,0),d=1}
        local inside={p={deathFire=true},pos=Vector3(36,0,0),d=3}
        assert(T.Lead(h,{outside,inside}),"the first fire hound is clear but the second is still inside")
        actor.pos,fire.pos,h.tinderLead=Vector3(40,0,0),Vector3(30,0,0),nil
        local ice=creature("icehound",34,0)
        ice.enter("taunt")
        local mixed=Group.Assess(h,engaged(),kitFor()())
        assert(mixed and (mixed.stage~="space" or T.Bare(mixed.point)),
            "do not return to the fire zone to chase another hound")
        table.remove(world)
        actor.pos,fire.pos=Vector3(43,0,0),Vector3(41,0,0)
    end
    TheWorld.components.wicker_hearth.areas={{x=45,z=0,r=3}}
    assert(T.InHome(fire.pos),"a separate home plot is protected too")
    TheWorld.components,h.tinderLead=components,nil
    TheSim.FindEntities=stock;TheWorld.state=nil
end

-- An unprofiled attacker leaves the group to the retreat.
reset()
creature("hound",2,0) creature("hound",-2,0)
local stranger=creature("pigman",0,3)
local _,unknown=Group.Engaged(actor)
assert(unknown==stranger)

-- Work: the reflex wakes on any engaged windup, the strike carries the
-- target, and a windup on her cancels a queued swing.
do
    reset()
    local dog=creature("icehound",3.4,0)
    dog.recharge(1.5)
    local other=creature("hound",-8,0)
    other.recharge(1.5)
    local combat=actor.components.combat
    local range,clear=combat.CalcAttackRangeSq,TheWorld.Pathfinder.IsClear
    combat.CalcAttackRangeSq=function(_,v) return v==dog and 2.5^2 or 3.5^2 end
    local plan=Group.Assess(h,engaged(),kitFor({reach=3.5})())
    assert(plan.stage~="attack","do not borrow the larger target's reach")
    dog.pos=Vector3(2.6,0,0)
    TheWorld.Pathfinder.IsClear=no
    plan=Group.Assess(h,engaged(),kitFor()())
    assert(plan.stage~="attack","a blocked last step is not a melee opening")
    combat.CalcAttackRangeSq,TheWorld.Pathfinder.IsClear=range,clear
end
reset()
a=creature("hound",2,0) a.recharge(1.5)
b=creature("hound",-8,0) b.recharge(1.5)
assert(Group.Work(h,engaged(),kitFor()))
assert(submitted.action==ACTIONS.ATTACK and submitted.target==a and submitted.validfn())
actor.pos=Vector3(-1,0,0)
assert(not submitted.validfn(),"cancel a detour before it carries her into another pack")
actor.pos=Vector3(0,0,0)
b.pos=Vector3(-2.8,0,0)
b.enter("attack",{attack=true},0)
b:Fire("newstate")
assert(reflexes==1,"the second hound's windup wakes her")
assert(not submitted.validfn(),"the queued swing gives way to the dodge")
assert(actor._wickerWindupBy==b,"a dodged windup keeps the pursuit alive")
plan=Group.Assess(h,engaged(),kitFor()())
assert(plan.stage=="dodge")
Group.Release(h)
assert(next(b.listeners.newstate)==nil,"release detaches every watcher")

-- The same floor applies to an ordinary fight and either tile command.
local Targets=require("wicker_combat_targets")
local owner={}
TheWorld.components={wicker_survivor=owner}
reset()
local sp1=creature("spider",2,0,5) creature("spider",-1,2,5)
for _,kind in ipairs({"ambient","hunt","hold"}) do
    owner.playerOrder=kind=="hunt" and {kind="hunt",id=7} or nil
    owner.standby=kind=="hold" and {defend=true} or nil
    if kind~="ambient" then Targets.Bind(Targets.Active(),sp1) end
    assert(Targets.Hunted(sp1)==(kind~="ambient"))
    hp.currenthealth=125
    assert(Group.Assess(h,engaged(),kitFor()()))
    hp.currenthealth=25
    plan,why=Group.Assess(h,engaged(),kitFor()())
    assert(plan==nil and why=="health floor")
end

-- Reproduce the D456 decision without relying on a random frog rain.
-- The combat cooldown signal keeps Response.Pond from looking for a lane.
do
    reset()
    owner.standby=nil
    TheWorld.state={isnight=true}
    package.loaded.wicker_dark={Moonlit=no,CoveredLeg=no,StrikeAccess=no,Dip=no}
    local frog=creature("lunarfrog",3.6,0,8)
    local gear=kitFor({hits={[frog]=5.5}})
    local lanes=0
    package.loaded.wicker_combat={Group=function(house,min)
        assert(min==1)
        return true,Group.Work(house,engaged(),gear)
    end}
    package.loaded.wicker_pond_threat={Pressed=yes,RainFrog=yes}
    package.loaded.wicker_retreat={PondEscape=function() lanes=lanes+1 return true end}
    local response=require("wicker_combat_response")
    local acted,reason,_,signal=response.Pond(h,frog)
    assert(not acted and signal=="combat_cooldown" and lanes==0 and h.group,reason)
    frog.pos=Vector3(3.3,0,0)
    assert(response.Pond(h,frog) and lanes==1 and not h.group and not submitted,
        "inside tongue range the retreat must get control without a swing into darkness")
end

print("PASS group: double windup with cane, ready-company step, fewest-hits and stun-lock targets, safe swing, armor, leave rule, reflex and release")
