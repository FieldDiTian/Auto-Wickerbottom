-- Lua 5.1. Stock action prerequisites, delayed dismount and the native brush
-- event order. Every inventory, hunger or domestication change comes from the
-- fixture's game side after the planner has actually submitted its action.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.cooking={}
local Care=require("wicker_beefalo_care")
local Feed=require("wicker_beefalo_feed")
local Decision=require("wicker_decision")
local Knowledge=require("wicker_knowledge")
local yes=function() return true end
local no=function() return false end
local id=0
local function entity(name,x)
    id=id+1
    local v={prefab=name,GUID=id,x=x,components={},IsValid=yes,HasTag=no}
    function v:GetPosition()
        return {x=self.x,y=0,z=0,Get=function(p)return p.x,0,0 end,DistSq=function(p,q)return (p.x-q.x)^2 end}
    end
    function v:GetDistanceSqToInst(other)return (self.x-other.x)^2 end
    function v:IsNear(other,r)return self:GetDistanceSqToInst(other)<=r*r end
    function v:ListenForEvent(name,cb) self[name]=cb end
    return v
end
local t=0;function GetTime()return t end
ACTIONS={BRUSH={},SADDLE={},MOUNT={},DISMOUNT={},GIVE={}}
EQUIPSLOTS={HANDS="hands"};TUNING={SALTLICK_CHECK_DIST=15,SEG_TIME=30}
TheWorld={state={cycles=2,time=0,isday=true},components={wicker_survivor={}},Map={IsAboveGroundAtPoint=yes,IsPointNearHole=no}}
TheSim={FindEntities=function()return {} end}
local actor,cow,lick,teammate=entity("wickerbottom",1),entity("beefalo",2),entity("saltlick",3),entity("wilson",2)
local steer=cow.components
local progress,obedience,appetite,finished=.3,.7,.65,false
local ready=1
steer.domesticatable={IsDomesticated=function()return finished end,GetDomestication=function()return progress end}
steer.hunger={GetPercent=function()return appetite end,current=appetite}
steer.health={IsDead=no}
steer.combat={}
steer.follower={}
function cow:GetBeefBellOwner() return self.bellOwner end
steer.brushable={brushable=true,CalculateNumPrizes=function()return ready end}
local ride={saddleable=true,canride=false}
steer.rideable=ride
function ride:IsBeingRidden() return self.rider~=nil end
function ride:GetRider()return self.rider end
function ride:IsSaddled()return self.saddle~=nil end
function ride:TestRider(a)return not cow.bellOwner or cow.bellOwner==a end
function ride:TestObedience()return obedience>=.5 end
local rider={}
function rider:IsRiding()return self.mount~=nil end
function rider:GetMount()return self.mount end
actor.components.rider=rider
local bag,store,reserves={},{},{}
local function item(name,owner)
    local v=entity(name,1)
    v.components.inventoryitem={owner=owner,GetGrandOwner=function(c)return c.owner end}
    return v
end
local brush,saddle=item("brush",actor),item("saddle_basic",actor)
brush.components.brush={};brush.components.finiteuses={GetUses=function()return 7 end,GetPercent=function()return .7 end}
saddle.components.saddler={}
bag.brush=brush
local inv={GetEquippedItem=function()end,Has=function(_,name,n)local count=bag[name] and 1 or 0;return count>=n,count end,
    FindItem=function(_,check)for _,v in pairs(bag)do if check(v)then return v end end end}
actor.components.inventory=inv
local h={actor=actor,materialHome=actor:GetPosition(),nearby={cow,lick},available=yes}
function h:eachStock(fn)for _,v in pairs(bag)do fn(v,true) end;for _,v in pairs(store)do fn(v,false) end end
function h:counts()local counts={};self:eachStock(function(v)counts[v.prefab]=(counts[v.prefab] or 0)+1 end);return counts end
function h:reserved(id)return reserves[id] or 0 end
function h:held(name)return bag[name] end
local pending
function h:action(target,id,tool,allowed,settled,label)
    assert(not pending)
    if not allowed() then return false end
    pending={target=target,id=id,tool=tool,allowed=allowed,settled=settled,label=label}
    return true
end
function h:fetch(name,n,valid,eligible)
    assert(n==1)
    if not eligible(store[name]) or not valid() then return false end
    pending={target=store[name],allowed=valid}
    return true
end
Knowledge.Plan=function()end -- no unreserved recipe ingredients in this enclosure
local function state()
    return {home=h.materialHome,counts=h:counts(),need=nil,speed=6,homeDistance=0,foodSeconds=300,feedSeconds=4}
end
local function plan()
    local s=state()
    return Care.Observe(h,s),s
end
local function run(p)
    assert(Care.Work(h,state(),p) and pending)
    local action=pending;pending=nil
    return action
end
local function brushing(actor,delta)
    cow:brushed({doer=actor,numprizes=ready})
    ready=0;progress=progress+delta
end

assert(not Feed.Hungry(cow,h))
local p,s=plan();assert(p.kind=="brush" and p.item==brush)
s.beefaloCare=p;assert(Decision.Rank(s)[1].id=="care_beefalo")
local a=run(p);assert(a.id==ACTIONS.BRUSH and a.target==cow and a.tool==brush)
brushing(actor,.02);assert(a.settled())
local saved=TheWorld.components.wicker_survivor.lastBeefaloCare
assert(saved.kind=="brushing" and saved.before==.3 and saved.after==progress and not plan())
ready=1;a=run(plan());brushing(teammate,.02)
assert(not a.allowed() and not a.settled() and TheWorld.components.wicker_survivor.lastBeefaloCare==saved)
ready=1;a=run(plan());brushing(actor,0)
assert(not a.settled() and TheWorld.components.wicker_survivor.lastBeefaloCare==saved)
bag.brush=nil;store.brush=brush;ready=1
p=plan();assert(p.method=="fetch");a=run(p)
reserves.brush=1;assert(not a.allowed() and not plan())
reserves.brush=0;store.brush=nil

appetite=.2;assert(Feed.Hungry(cow,h) and not plan(),"digesting and no daily brush: no riding gain")
finished=true;assert(not Feed.Hungry(cow,h) and not plan())
finished=false;cow.bellOwner=teammate;steer.follower.leader=item("beef_bell",teammate)
assert(not Feed.Hungry(cow,h) and not plan())
cow.bellOwner=nil;assert(not Feed.Hungry(cow,h),"a player's parked bell is still a bond")
steer.follower.leader=nil
lick.x=45;assert(not Feed.Hungry(cow,h) and not plan(),"a passing wild herd is not a home training pen")
lick.x=3;steer.combat.target=actor;assert(not Feed.Hungry(cow,h) and not plan());steer.combat.target=nil

appetite=0;bag.saddle_basic=saddle;ready=0
obedience=.4;assert(not plan());obedience=.7
p,s=plan();assert(p.kind=="saddle")
s.beefaloCare=p;s.cow={entity=cow,hunger=0,distance=1}
assert(Decision.Rank(s)[1].id=="feed_beefalo","food for a hungry trainee comes first")
a=run(p);assert(a.id==ACTIONS.SADDLE and a.tool==saddle)
ride.saddle=saddle;ride.canride=true;bag.saddle_basic=nil;assert(a.settled())
p=plan();assert(p.kind=="mount")
a=run(p);assert(a.id==ACTIONS.MOUNT)
ride.rider=teammate;assert(not a.allowed() and not a.settled());ride.rider=nil
a=run(plan());ride.rider=actor;rider.mount=cow;assert(a.settled())
assert(TheWorld.components.wicker_survivor.lastBeefaloCare==saved,"mounting itself is not a domestication gain")
p,s=plan();assert(p.kind=="ride_wait")
s.beefaloCare=p;s.kitchen=true;assert(Decision.Rank(s)[1].id=="care_beefalo")
assert(not Care.Work(h,s,p) and not pending)
s.danger="pursuit";assert(Decision.Rank(s)[1].id=="survive_pursuit")
t=10;progress=progress+.001
p=plan();assert(p.kind=="dismount")
a=run(p);assert(a.id==ACTIONS.DISMOUNT and a.target==actor and a.settled(a))
assert(a.wickerRideAdvanced and a.wickerDismountUntil>GetTime())
assert(TheWorld.components.wicker_survivor.lastBeefaloCare.kind=="riding")
ride.rider=nil;rider.mount=nil
assert(not plan(),"leave time for other household work after dismount")
t=45;a=run(plan());ride.rider=actor;rider.mount=cow;assert(a.settled())
t=58;p=plan();assert(p.kind=="dismount")
a=run(p);assert(a.settled(a) and not a.wickerRideAdvanced,"a timed-out ride is not credited")
h.careRide=nil;p=plan();assert(p.kind=="dismount","an existing mount after reload must be released without claiming training")
ride.rider=nil;rider.mount=nil
finished=true;assert(not plan() and not Feed.Hungry(cow,h))
print("PASS hungry steamed-twig eligibility, verified brush gain, home and bell ownership, saddle and short native riding, interruption and reload")

-- Preference persistence belongs to the actual animal. Starvation never
-- makes a different, irreversible final tendency eligible for a GIVE.
local Training=require("wicker_beefalo_training")
local oldClass=Class
Class=function(init)
    local c={};c.__index=c
    return setmetatable(c,{__call=function(_,...) local self=setmetatable({},c);init(self,...);return self end})
end
local Preference=require("components/wicker_beefalo_training")
Class=oldClass
finished=false
steer.wicker_beefalo_training=Preference(cow)
progress=0;steer.domesticatable.tendencies={}
for _,mode in ipairs({"default","pudgy","ornery","rider"}) do
    assert(Training.Valid(mode) and Training.Name(mode))
    assert(Training.Assign(h,state(),mode)=="done" and Training.Goal(cow)==mode)
    local snapshot=steer.wicker_beefalo_training:OnSave()
    local restored=Preference(cow);restored:OnLoad(snapshot);steer.wicker_beefalo_training=restored
    assert(Training.Goal(cow)==mode)
    appetite=.35;steer.domesticatable.domestication_latch=false
    assert(Feed.Hungry(cow,h)==(mode=="pudgy"),mode)
    progress=1;appetite=0;steer.domesticatable.domestication_latch=true
    cow.tendency=mode=="default" and "RIDER" or "DEFAULT"
    assert(not Feed.Hungry(cow,h) and not Training.CanFeed(cow,bag.twigs),mode.." wrong final bite")
    cow.tendency=mode:upper()
    assert(Feed.Hungry(cow,h) and Training.CanFeed(cow) and Training.Method(cow)=="rest",mode.." matching final bite")
    cow:domesticated()
    assert(not Training.Goal(cow) and not restored:OnSave())
    progress=.35
end
assert(not Training.Name("random") and Training.Assign(h,state(),"random")=="failed")
assert(Training.Assign(h,state(),"default")=="done")
steer.domesticatable.domestication_latch=false
steer.domesticatable.tendencies={RIDER=.15,ORNERY=.01,PUDGY=.005}
assert(Training.Method(cow)=="pudgy" and Training.MealThreshold(cow)>.5)
steer.domesticatable.tendencies.PUDGY=.09
assert(Training.Method(cow)=="ornery")
steer.domesticatable.tendencies.ORNERY=.08
assert(Training.Method(cow)=="default" and Training.MealThreshold(cow)<.5)
steer.domesticatable.tendencies={RIDER=.3}
steer.domesticatable.domestication_latch=true;cow.tendency="DEFAULT"
assert(Training.Assign(h,state(),"rider")=="done" and Training.Method(cow)=="rest" and not Training.CanFeed(cow))
cow:domesticated();finished=true
assert(Training.Assign(h,state(),"ornery")=="done" and not Training.Goal(cow))
finished=false;steer.follower.leader=item("beef_bell",teammate);cow.bellOwner=teammate
assert(not Training.Assign(h,state(),"rider") and not Training.Goal(cow))
steer.follower.leader=nil;cow.bellOwner=nil
steer.domesticatable.domestication_latch=false
print("PASS four Guide preferences, resident save/load, neutral balancing, native tendency lock, teammate bond and finished animals")

-- A healthy Wickerbottom sees the cow through the ordinary House scan. The
-- real Brain, decision ranking, action picker, effect check and task journal
-- must agree that the confirmed BRUSH finished the job exactly once.
package.loaded.wicker_meals,package.loaded.wicker_kitchen=nil,nil
local context=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
local bot=context.actor
TUNING.SALTLICK_CHECK_DIST=20
EQUIPSLOTS={HANDS="hands"}
ACTIONS.BRUSH={id="BRUSH"}
TheWorld.Map.IsAboveGroundAtPoint=yes
context.chest.components.container.slots={}
bot.components.hunger.current=100
function bot.components.inventory:GetEquippedItem(slot) return self.equipslots[slot] end
bot.components.inventory:put(brush)
cow.Transform={GetWorldPosition=function()return cow.x,0,0 end}
finished,ready,appetite=false,1,.7
steer.hunger.current=.7
function cow:GetPosition()return Vector3(cow.x,0,0) end
function lick:GetPosition()return Vector3(lick.x,0,0) end
local find=TheSim.FindEntities
function TheSim:FindEntities(x,y,z,r,tags,omit,any)
    local result=find(self,x,y,z,r,tags,omit,any)
    if not tags and not any then
        for _,v in ipairs({cow,lick}) do if (v.x-x)^2+z^2<=r^2 then result[#result+1]=v end end
    end
    return result
end
function bot.components.playeractionpicker:GetUseItemActions(target,tool,right)
    if target==cow and tool==brush and not right then return {BufferedAction(bot,cow,ACTIONS.BRUSH,brush)} end
    return {}
end
context.tick()
local action=assert(bot.buffered)
assert(context.brain.machine.current.id=="care_beefalo" and action.action==ACTIONS.BRUSH and action:IsValid())
local old=progress
brushing(bot,.02);bot.buffered=nil
for _,cb in ipairs(action.succ) do cb() end
context.tick()
local count=0
for _,ev in ipairs(TheWorld.components.wicker_survivor.history) do
    if ev.task=="care_beefalo" and ev.event=="completed" then count=count+1;assert(ev.confirmed==1) end
end
assert(count==1 and TheWorld.components.wicker_survivor.lastBeefaloCare.before==old)
print("PASS normal Brain:Tick selects home brushing and completes the job only on native progress")
