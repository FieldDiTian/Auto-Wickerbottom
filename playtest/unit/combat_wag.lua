package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local W=require("wicker_combat_wag")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function entity(name)
    local i={prefab=name,IsValid=yes,components={},Transform={GetWorldPosition=function() return 0,0,0 end}}
    function i:ListenForEvent(k,fn) self[k]=fn end
    function i:RemoveEventCallback(k,fn) if self[k]==fn then self[k]=nil end end
    return i
end
local a,robot=entity("wickerbottom"),entity("wagboss_robot")
local m={wagboss=robot,lever=entity("lever"),wagdrones={},state="CONSTRUCT",collision=true,playersdata={}}
function m:GetStateString() return self.state end
function robot:IsSocketed() return self.core end
local counts={bomb_lunarplant=100,gestalt_cage_filled1=3,gestalt_cage_filled2=3}
local uses=800
a.IsNear=yes
do
    local dog=entity("hound")
    local function no() return false end
    a.components.combat={IsAlly=no,CanTarget=yes}
    dog.components.health={IsDead=no}
    dog.components.combat={target=a}
    assert(W.Pursuer(a,dog))
    local prev=TheSim
    TheSim={FindEntities=function() return {dog} end}
    a.GetPosition=function() return {x=0,z=0} end
    assert(not W.RenewLight(a,12))
    assert(W.RenewLight(a,1.9))
    dog.components.follower={leader=robot}
    assert(W.RenewLight(a,12))
    assert(not W.RenewLight(a,14))
    assert(not W.RenewLight(a,12,{HasStateTag=yes}))
    TheSim=prev
    a.GetPosition=nil
    assert(not W.Pursuer(a,dog))
    dog.components.follower=nil
    dog.components.combat.target=robot
    assert(not W.Pursuer(a,dog))
    dog.components.combat.target=a
    a.components.combat.IsAlly=yes
    assert(not W.Pursuer(a,dog))
    a.components.combat=nil
end
EQUIPSLOTS=EQUIPSLOTS or {BODY="body"}
a.components.inventory={GetEquippedItem=function() end,Has=function(_,key,n)
    local count=counts[key] or 0
    return count>=n,count
end,FindItems=function() return {{components={finiteuses={GetUses=function() return uses end}}}} end}
TheWorld=entity("world")
TheWorld.Map={IsPointInWagPunkArena=yes}
GetTime=function() return 1 end
assert(not W.Plan(a,m))
counts.gestalt_cage_filled3=1
assert(W.Plan(a,m))
do
    local inv=a.components.inventory
    local extra=8
    inv.GetEquippedItem=function() return {components={container={NumItems=function() return extra end}}} end
    inv.NumItems=function() return 15 end
    inv.GetNumSlots=function() return 15 end
    counts.armor_lunarplant=1
    assert(W.Plan(a,m),"23 occupied slots minus seven trades and the robe fit")
    extra=9
    local plan,why=W.Plan(a,m)
    assert(not plan and why=="arena supplies exceed pockets after armor swap")
    extra=8
    robot.core=true
    assert(not W.Plan(a,m),"already installed cages cannot free a slot again")
    robot.core=nil
    counts.armor_lunarplant=nil
    inv.GetEquippedItem=function() end
end
assert(W.Next(0,0,true,true,false)==1)
assert(W.Next(1,0,true,true,false)==2)
assert(W.Next(1,1,true,true,false)==3)
assert(W.Next(2,2,false,true,true)==2)
assert(W.Next(2,3,true,false,true)==1)
assert(W.CrossAt(2.6)+8/30<2 and W.CrossAt(9)>W.CrossAt(2.6))
assert(W.TakeoffWindow("leap_pre",.7,2.3))
assert(W.TakeoffWindow("leap_pre",.1,4.2))
assert(not W.TakeoffWindow("leap_pre",.9,4.2))
assert(not W.TakeoffWindow("leap_pre",1.08,1))
assert(not W.TakeoffWindow("leap",.1,1))
assert(W.Danger("leap_pst",.2) and not W.Danger("leap_pst",.3))
assert(W.Danger("stomp",.99) and not W.Danger("stomp",1.1))
counts.gestalt_cage_filled2=0
counts.gestalt_cage_filled1=6
assert(not W.Plan(a,m))
m.state="LEVER"
robot.core=true
for n=1,6 do m.wagdrones[entity("wagdrone_rolling")]=true end
assert(not W.Plan(a,m))
next(m.wagdrones).prefab="wagdrone_flying"
assert(W.Plan(a,m))
uses=699
counts.bomb_lunarplant=200
assert(not W.Plan(a,m))
uses,counts.bomb_lunarplant=700,0
assert(W.Plan(a,m))
local c={}
TheWorld.components.lunaralterguardianspawner={HasGuardianOrIsPending=yes}
assert(not W.Plan(a,m))
TheWorld.components.lunaralterguardianspawner=nil
W.Start(c,a,m)
robot.death(robot,{afflicter=a})
assert(W.Update(c,a)=="unconfirmed kill")
Live.Unbind(c)
W.Start(c,a,m)
local d={afflicter=a,oldpercent=1,newpercent=0}
robot.healthdelta(robot,d)
robot.death(robot,d)
assert(not W.Update(c,a) and Live.Get(c)==m.lever)
local nextboss=entity("alterguardian_phase4_lunarrift")
m.wagboss=nextboss
assert(not W.Update(c,a) and Live.Get(c)==nextboss and c.stage==2)
d.afflicter=a
nextboss.healthdelta(nextboss,d)
nextboss.death(nextboss,d)
TheWorld.ms_wagboss_alter_defeated(TheWorld,robot)
assert(not W.Update(c,a))
TheWorld.ms_wagboss_alter_defeated(TheWorld,nextboss)
assert(not W.Update(c,a))
m.collision,m.playersdata,m.state=false,nil,"BOSSCOOLDOWN"
assert(not W.Update(c,a))
m.state="CONSTRUCT"
assert(not W.Update(c,a))
TheWorld.components.wagboss_tracker={IsWagbossDefeated=yes}
assert(W.Update(c,a)=="victory")
Live.Unbind(c)
assert(not nextboss.death and not robot.healthdelta)
m.workstation=entity("workstation")
assert(not W.Prepared(a,m),"the previous Scion is not a constructible robot")
m.wagboss=robot
AllPlayers={a}
local kit={{prefab="armor_voidcloth",components={armor={condition=830}}}}
local function add(name,n)
    for i=1,n do kit[#kit+1]={prefab=name,components={armor={condition=830},finiteuses={GetUses=function() return name=="sword_lunarplant" and 200 or 20 end}}} end
end
function a.components.inventory:FindItems(fn)
    local items={}
    for _,i in ipairs(kit) do if fn(i) then items[#items+1]=i end end
    return items
end
counts.cane,counts.voidcloth_kit,counts.dragonpie,counts.vegstinger=1,10,20,20
add("voidclothhat",1)
add("orangestaff",3)
add("sword_lunarplant",3)
assert(not W.Prepared(a,m))
counts.dragonpie=40
assert(not W.Prepared(a,m))
add("sword_lunarplant",1)
assert(W.Prepared(a,m))
AllPlayers[2]=entity("wilson")
assert(not W.Prepared(a,m))
AllPlayers[2]=nil
counts.voidcloth_kit=5
assert(not W.Prepared(a,m))
counts.voidcloth_kit=10
assert(W.Prepared(a,m))
assert(W.Arrived(a,m) and not W.Arrived(a,m))
a.IsNear=function() return false end
assert(not W.Arrived(a,m))
a.IsNear=yes
assert(W.Arrived(a,m))
-- Positive, already cracked (0) and absent (false) are distinct.
do
    local function testcell(x,z)
        assert(x==math.floor(x) and z==math.floor(z))
        if math.abs(x)>3 or math.abs(z)>3 then return false end
        if x==2 and z==0 then return 0 end
        return x==1 and z==0 and 5 or 1
    end
    local cost,n=W.FanCost(testcell,1,0)
    assert(n==3+6+7 and cost==n+4)
    local _,back=W.FanCost(testcell,-1,0)
    assert(back==3+7+7)
    local diag,k=W.FanCost(testcell,1,1)
    assert(diag==k+4)
    local _,edge=W.FanCost(function(x,z) return x<=1 and x>=-1 and z==0 and 1 end,1,0)
    assert(edge==2)
end
counts.cane=0
assert(not W.Prepared(a,m))
a.components.eater={CanEat=yes}
local lit={prefab="wormlight",components={edible={},stackable={StackSize=function() return 8 end}}}
kit[#kit+1]=lit
assert(W.HasLight(a) and W.Prepared(a,m))
lit.components.perishable={IsSpoiled=yes}
assert(not W.HasLight(a) and not W.Prepared(a,m))
kit[#kit]=nil
a.components.eater=nil
add("orangestaff",1)
assert(W.Prepared(a,m))
counts.voidcloth_kit=0
assert(not W.Prepared(a,m))
assert(W.Next(1,1,false,true,true)==2)
assert(W.Next(1,4,false,true,true)==2)

-- Enter the orbital warning before any blast is visible. Even with all
-- paths closed it must reach the normal wait branch, never read globals.
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local function no() return false end
local controller={}
m.wagboss,m.state=robot,"BOSS"
robot.hostile,robot.canorbitalstrike=true,true
robot.sg={currentstate={name="signal_pre"},GetTimeInState=function() return .2 end}
robot.components.health={IsDead=no}
robot.components.timer={TimerExists=no}
a.sg={HasStateTag=no}
function robot:GetPosition() return Vector3(9,0,0) end
function a:GetPosition() return Vector3(1,0,0) end
function TheWorld.Map:GetWagPunkArenaCenterXZ() return 0,0 end
TheWorld.Map.IsPointInWagPunkArena=no
W.Start(controller,a,m)
local used,reason=W.Work({actor=a},controller)
assert(not used and reason=="waiting for clear arena lane")
Live.Unbind(controller)
-- A side landing is still inside the nearest fist. Directly behind
-- the boss, a landing must also clear her collision radius.
local forward=Vector3(1,0,0)
assert(W.Behind(Vector3(-4.8,0,0),forward))
assert(not W.Behind(Vector3(-2,0,0),forward))
assert(not W.Behind(Vector3(0,0,8),forward))
assert(not W.Behind(Vector3(10,0,0),forward))

-- On a sealed island two clear endpoints do not make a clear sprint.
-- Escape from an already burning tile must remain possible.
local Duel=require("wicker_combat_duel")
TheWorld.Pathfinder={IsClear=yes}
local map=TheWorld.Map
map.IsPointInWagPunkArenaAndBarrierIsUp=yes
map.IsPointInWagPunkArena=yes
map.IsAboveGroundAtPoint=yes
map.IsPassableAtPoint=yes
function map:GetTileCoordsAtPoint(x,y,z) return math.floor(x/4),0 end
package.loaded["prefabs/wagboss_util"]={
    TileCoordsToId=function(tx) return tx end,
    HasFissure=function(id) return id==1 end,
}
package.loaded.wicker_land_navigation={Leg=yes,Inland=function(a) return a end,Clear=function(a,b,caps) return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,caps or {}) end}
package.loaded.wicker_keepout={Contains=no}
local left,hot,right=Vector3(2,0,0),Vector3(6,0,0),Vector3(10,0,0)
map.IsXZWithThicknessInWagPunkArena=no
map.IsGroundTargetBlocked=no
assert(W.LegBetween(left,right,hot,.9))
assert(W.LegBetween(left,right,Vector3(3,0,1.1),.9))
assert(not W.LegBetween(left,right,Vector3(3,0,1.8),.9))
assert(not W.LegBetween(left,right,Vector3(-1,0,0),.9))
local previous=TheSim
TheSim={FindEntities=function() return {} end}
local landing=W.RejoinPoint(hot,left)
assert(landing and landing:Dist(left)>=5.8 and landing:Dist(hot)<34 and math.floor(landing.x/4)~=1)
map.IsGroundTargetBlocked=yes
assert(not W.RejoinPoint(hot,left))
TheSim=previous
map.IsGroundTargetBlocked=no
assert(not Duel.ClearLeg(a,left,right))
assert(not Duel.ClearLeg(a,left,hot))
assert(Duel.ClearLeg(a,hot,right))
map.IsPointInWagPunkArenaAndBarrierIsUp=no
assert(Duel.ClearLeg(a,left,right))

-- The lethal beam in trial 44 outlived its emitter. During the handoff
-- no boss is attackable and the lever anchors the movement action.
local emitter=entity("wagboss_beam_fx")
function emitter:GetPosition() return Vector3(1,0,0) end
TheSim={FindEntities=function() return {emitter} end}
function a.components.inventory:GetEquippedItem() return nil end
function a.components.inventory:FindItems() return {} end
a.components.health={GetPercent=function() return .9 end}
EQUIPSLOTS={HANDS="hands"}
ACTIONS={WALKTO="walk"}
function BufferedAction(actor,target,action,item,pt) return {action=action,pt=pt} end
local transit={}
TheWorld.components.wicker_survivor={commitment=transit}
W.Start(transit,a,m)
robot.healthdelta(robot,d)
robot.death(robot,d)
local request
local h={actor=a,submit=function(action) request=action end}
assert(Live.Get(transit)==m.lever)
assert(W.Work(h,transit))
assert(request.wickerDuelTarget==m.lever and request.wickerStep=="WAG_DODGE")
assert(request.pt:Dist(emitter:GetPosition())>4.6 and request.validfn())
TheSim.FindEntities=function() return {} end
local _,why=W.Work(h,transit)
assert(why=="native transition")
Live.Unbind(transit)
assert(not request.validfn())

-- 160 bombs leave no pocket for the final supply stack. The active
-- cursor is used once, never overwriting an existing held item.
local robe=entity("armor_voidcloth")
local supplies=entity("voidcloth_kit")
local bag=entity("backpack")
local inv,pack=a.components.inventory,{}
bag.components.container=pack
EQUIPSLOTS.BODY="body"
m.state="LEVER"
function h:reserved() return 0 end
function inv:GetEquippedItem(slot) if slot=="body" then return self.body end end
function inv:FindItems(fn) return fn(robe) and {robe} or {} end
function inv:GetItemSlot(item) if item==self.pocket then return 3 end end
function inv:GetActiveItem() return self.cursor end
inv.IsFull=yes
function inv:SwapActiveItemWithSlot(slot)
    assert(slot==3)
    self.cursor,self.pocket=self.pocket,self.cursor
end
function inv:SwapEquipWithActiveItem()
    assert(pack:NumItems()==0 and self.cursor==robe)
    self.body,self.cursor=self.cursor,nil
end
function pack:GetNumSlots() return 8 end
function pack:GetItemInSlot(slot) if slot==6 then return self.last end end
function pack:NumItems() return self.last and 1 or 0 end
function pack:TakeActiveItemFromAllOfSlot(slot,who)
    assert(slot==6 and who==a and not inv.cursor)
    inv.cursor,self.last=self.last,nil
end
for _,occupied in ipairs({true,false}) do
    inv.body,inv.pocket,pack.last,inv.cursor=bag,robe,supplies,occupied and robot or nil
    W.Start(transit,a,m)
    W.Work(h,transit)
    if occupied then
        assert(inv.body==bag and inv.cursor==robot and inv.pocket==robe and pack.last==supplies)
    else
        assert(inv.body==robe and not inv.cursor and inv.pocket==supplies and not pack.last)
    end
    Live.Unbind(transit)
end
local beam={prefab="wagboss_beam_fx",target=a,trackinglen=1.1,trackingt=.81}
assert(W.BeamThreat(beam,a) and not W.BeamThreat(beam,robot))
beam.trackingt=1.1
assert(not W.BeamThreat(beam,a))
beam.trackingt,beam.targets=.9,{}
assert(not W.BeamThreat(beam,a))
assert(W.CloseOut(.60))
assert(not W.CloseOut(.48))
assert(W.FinishWindow("dash_pst",.5,328))
assert(not W.FinishWindow("dash_pst",.33,328))
assert(W.FinishWindow("supernova_burst_pst",1,400))
assert(not W.FinishWindow("supernova_burst_pst",.8,400))
assert(not W.FinishWindow("slam",2.4,200))
assert(not W.FinishWindow("dash_pre",.4,200))
assert(W.FinishWindow("idle",0,1296))
assert(not W.FinishWindow("idle",0,1501))
assert(W.CrossAt(3)+.15+8/30+.25<2.1)
assert(W.CrossAt(3)<W.CrossAt(5) and W.CrossAt(5)<W.CrossAt(8))

-- The robot may open the dedicated package only when all four
-- entries can fit and the payload is exact. Never spend a reserved stack.
do
    local S=require("wicker_combat_wag_supply")
    local bomb={prefab="bomb_lunarplant",data={stackable={stack=20}}}
    local staff={prefab="orangestaff"}
    local u={canbeunwrapped=true,itemdata={bomb,staff,bomb,staff}}
    local parcel={prefab="bundle",components={unwrappable=u}}
    assert(S.Matches(parcel))
    bomb.data.stackable.stack=19
    assert(not S.Matches(parcel))
    bomb.data.stackable.stack=20
    staff.data={finiteuses={uses=8}}
    assert(not S.Matches(parcel))
    staff.data=nil
    u.canbeunwrapped=false
    assert(not S.Matches(parcel))
    u.canbeunwrapped=true
    local pack={slots={}}
    function pack:GetNumSlots() return 15 end
    function pack:GetItemInSlot(i) return self.slots[i] end
    function pack:GetOverflowContainer() end
    function pack:GetActiveItem() return self.active end
    function pack:Has(name,n) return name=="bomb_lunarplant" and n==180 end
    local helper={reserved=function(self,key) return key==self.keep and 1 or 0 end}
    for k=1,14 do
        local q=entity(k<=9 and "bomb_lunarplant" or "orangestaff")
        q.components.inventoryitem={}
        q.components.stackable={StackSize=function() return 20 end}
        q.components.finiteuses={GetPercent=function() return 1 end}
        pack.slots[k]=q
    end
    local rows=S.Select(pack,helper)
    assert(#rows==4 and rows[1].slot==1 and rows[4].slot==11)
    helper.keep="orangestaff"
    assert(not S.Select(pack,helper))
    helper.keep=nil
    assert(not S.Room(pack))
    function pack:Has(name,n) return name=="bomb_lunarplant" and n==160 end
    local ninth=pack.slots[9]
    pack.slots[9]=nil
    assert(#S.Select(pack,helper)==4)
    pack.slots[14]=nil
    assert(not S.Select(pack,helper))
    pack.slots[9]=ninth
    function pack:Has(name,n) return name=="bomb_lunarplant" and n<=180 end
    assert(#S.Select(pack,helper)==4 and not S.Room(pack))
    pack.slots[13]=nil
    assert(S.Room(pack) and not S.Select(pack,helper))
    pack.active=staff
    assert(not S.Room(pack))
end

-- A hound in melee reach does not override dash, slam or shelter.
do
    local t=.1
    local enemy={prefab="alterguardian_phase4_lunarrift",sg={currentstate={},GetTimeInState=function() return t end,
        HasStateTag=function(_,tag) return tag=="attack" and t<.2 end}}
    local state=enemy.sg.currentstate
    for _,s in ipairs({"dash_pre","dash_loop","dash_pst","slam","supernova","supernova_burst_loop"}) do
        state.name=s
        assert(not W.GuardWindow(enemy))
    end
    t=.6
    for _,s in ipairs({"idle","walk","walk_start","hit","taunt","dash_pst","supernova_burst_pst"}) do
        state.name=s
        assert(W.GuardWindow(enemy))
    end
    state.name="dash_pre"
    assert(not W.GuardWindow(enemy))
    t=.44
    assert(not W.GuardWindow(enemy),"even early dash preparation is unsafe for melee")
    t=.45
    assert(not W.GuardWindow(enemy))
    state.name="slam"
    assert(not W.GuardWindow(enemy))
    t=.7
    state.name="taunt"
    assert(not W.GuardWindow(enemy))
    enemy.prefab="wagboss_robot"
    state.name="tantrum_loop"
    assert(not W.GuardWindow(enemy))
    for _,s in ipairs({"signal_pre","signal_loop","leap","stomp"}) do
        state.name=s
        assert(not W.GuardWindow(enemy))
    end
    state.name="walk"
    assert(W.GuardWindow(enemy))
    t=.1
    assert(not W.GuardWindow(enemy))
end

assert(W.FissureMeal("walk",.3,.1))
assert(W.FissureMeal("taunt",.49,.7))
assert(not W.FissureMeal("walk",.6,.2))
assert(not W.FissureMeal("taunt",.49,1.3))
assert(not W.FissureMeal("supernova_charging",.1,.7))
assert(not W.FissureMeal("dash_pre",.2,.7))
do
    local here,there,aim=Vector3(4,0,0),Vector3(0,0,0),Vector3(7,0,0)
    assert(W.WalkLure(here,there,aim,.9,6))
    assert(not W.WalkLure(here,there,aim,1.5,6))
    assert(not W.WalkLure(here,there,Vector3(-5,0,0),0,7.5))
    assert(not W.WalkLure(here,there,here,0,6))
end
assert(W.SaveLure(12,5000,7))
assert(not W.SaveLure(13,5000,7))
assert(W.SaveLure(12,5100,7))
assert(W.SaveLure(15,15000,7))
assert(not W.SaveLure(35,15000,7))
assert(not W.SaveLure(12,5000,5))
assert(not W.SaveLure(12,5000,10))

do
    local name="sword_lunarplant"
    local left=1
    local item={prefab=name,components={weapon={},equippable={},finiteuses={GetUses=function()return left end}}}
    assert(W.ReadyItem(item,name))
    left=0
    assert(not W.ReadyItem(item,name))
    left=200
    item.components.equippable=nil
    assert(not W.ReadyItem(item,name))
    assert(not W.ReadyItem(nil,name))
end

-- A stationary sword swing must clear both slam circles including
-- player radius. Exercise all eight snapped facings and both fists.
for k=0,7 do
    local dir=Vector3(math.cos(k*math.pi/4),0,math.sin(k*math.pi/4))
    local side=Vector3(-dir.z,0,dir.x)
    assert(W.RearStrike(dir*(-3.75),dir,.5,16))
    assert(not W.RearStrike(dir*(-3.75),dir,.5,13))
    assert(not W.RearStrike(dir*3.75,dir,.5,16))
    assert(not W.RearStrike(dir*(-3),dir,.5,16))
    for _,sign in ipairs({-1,1}) do
        assert(not W.RearStrike(dir*(-3.1)+side*(sign*2),dir,.5,16))
    end
end
assert(not W.LeapClear("leap_pre",0,21.5,.5))
assert(W.LeapClear("leap_pre",1.28,25.8,.5))
assert(not W.LeapClear("leap_pre",1.85,15,.5))
assert(not W.LeapClear("leap",.1,5,.5))
assert(W.LeapClear("leap",.1,14,.5))
assert(not W.LeapClear("leap_pst",1,21,.5))
assert(not W.LeapClear("leap",2.0667,11,.5),"stale previous-state clock")

for k=0,7 do
    for _,offset in ipairs({-22,0,22}) do
        local theta=math.rad(45*k+offset)
        assert(W.FanIndex(Vector3(math.cos(theta),0,math.sin(theta)))==k)
    end
end
local sectors={[0]=17,31,6,5,4,3,1,2}
assert(W.KeepSector(sectors,6,false))
assert(not W.KeepSector(sectors,3,false))
assert(W.KeepSector(sectors,3,true))
assert(not W.KeepSector(sectors,1,true))

do
    local boss,leg=Vector3(0,0,0),Vector3(10,0,0)
    local near,goal=Vector3(5,0,0),Vector3(12.2,0,0)
    local after=Vector3(15,0,0)
    assert(W.CoverPath(after,goal,leg,.9,boss,4,yes)==goal)
    assert(not W.CoverPath(near,goal,leg,.9,boss,7,yes))
    assert(not W.CoverPath(near,goal,leg,.9,boss,20,no))
    local turn=W.CoverPath(near,goal,leg,.9,boss,12,function(_,to)return to.z>=0 end)
    assert(turn and turn.z>1.5 and not W.LegBetween(near,turn,leg,.9))
    assert(not W.LegBetween(turn,goal,leg,.9))
    assert(W.CoverTime("supernova",.9)>3.6)
    assert(W.CoverTime("supernova_charging",.3,2)<1.05)
    assert(W.CoverTime("supernova_burst_pre",0)==0)
end
assert(W.CanCrossFissure(12,.9,true,2))
assert(not W.CanCrossFissure(8,1,true,2))
assert(not W.CanCrossFissure(13,.85,true,2))
assert(not W.CanCrossFissure(13,1,false,2))
assert(not W.CanCrossFissure(13,1,true,1))
