package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path

local vectors={}
function Vector3(x,y,z)
    return setmetatable({x=x,y=y,z=z,Get=function(p) return p.x,0,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.y-q.y)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt(p:DistSq(q)) end},vectors)
end
vectors.__add=function(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
vectors.__sub=function(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
vectors.__mul=function(a,b) return Vector3(a.x*b,0,a.z*b) end
local clock=0
function GetTime() return clock end
PLAYER_CAMERA_SEE_DISTANCE=40
TUNING={TOTAL_DAY_TIME=480,HOUND_TARGET_DIST=20,DEERCLOPS_ATTACK_RANGE=8,DEERCLOPS_AOE_RANGE=12,ANTLION_SINKHOLE={RADIUS=2.5}}
ACTIONS={WALKTO={id="WALKTO"}}
function BufferedAction(actor,target,act,item,point) return {action=act,point=point} end
local home=Vector3(0,0,0)
local pos=home
EQUIPSLOTS={HANDS="hands"}
local actor={GetPosition=function() return pos end,components={locomotor={GetRunSpeed=function() return 6 end},inventory={equipslots={},GetEquippedItem=function() end,FindItems=function() return {} end}}}
local fullness=1
actor.components.hunger={GetPercent=function() return fullness end}
local action
local house={actor=actor,submit=function(a) action=a end}
local assets={}
local passable=true
local function ent(name,x,z,tags)
    local v={prefab=name,pos=Vector3(x,0,z),tags=tags,components={}}
    function v:GetPosition() return self.pos end
    function v:HasTag(t) return self.tags[t] end
    function v:IsValid() return not self.removed end
    return v
end
TheSim={GetLightAtPoint=function() return .8 end,
    FindEntities=function(_,x,y,z,r,all,exclude,one)
        local p=Vector3(x,0,z)
        local found={}
        for _,v in ipairs(assets) do
            local match=v:IsValid() and v.pos:DistSq(p)<=r^2
            for _,t in ipairs(all or {}) do if not v:HasTag(t) then match=false end end
            if one then
                local any=false
                for _,t in ipairs(one) do if v:HasTag(t) then any=true end end
                match=match and any
            end
            if match then found[#found+1]=v end
        end
        return found
    end}
local state={wicker_survivor={},sinkholespawner={targets={}},worldsettingstimer={GetTimeLeft=function(_,t)
    return ({deerclops_timetoattack=28,bearger_timetospawn=32})[t]
end}}
TheWorld={ismastersim=true,state={cycles=2,time=0},components=state,Map={IsPassableAtPoint=function() return true end,IsPointNearHole=function() return false end},
    Pathfinder={IsClear=function() return passable end}}
local function advance(t)
    clock=clock+t
    TheWorld.state.time=clock/480
end
local D=require("wicker_decision")
local Raid=require("wicker_raid")
local R=require("wicker_retreat")
local hooks={}
Raid.RegisterWarnings(function(name,fn) hooks[name]=fn end)
local hear
TheWorld.PushEvent=function(_,event,data) assert(event=="wicker_giant_warning"); hear=data end
local fx=ent("sound",0,0,{})
function fx:DoTaskInTime(_,fn) self.afterPosition=fn end
hooks.deerclopswarning_lvl4(fx)
assert(not hear and fx.afterPosition)
fx.pos=Vector3(200,0,0); fx.afterPosition(fx)
assert(hear.kind=="deerclops" and not Raid.Hear(actor,home,hear))
fx.pos=home; fx.afterPosition(fx)
assert(Raid.Hear(actor,home,hear))
hooks.beargerwarning_lvl3(fx); fx.afterPosition(fx)
assert(hear.kind=="bearger")
assets={ent("cookpot",6,0,{structure=true}),ent("wilson",0,12,{player=true}),ent("beefalo",-8,0,{beefalo=true})}
local plan=Raid.Observe(actor,home)
assert(plan.id=="giant_raid" and plan.reason:find("warning"))
local options=D.Rank({raid=plan,crisisHunger=true,speed=6,homeDistance=0,foodSeconds=0,need="hunger",home=home})
assert(#options==2 and options[1].id=="giant_raid" and options[2].id=="emergency_ration")
assert(D.Preempt({id="self_meal",tier=4},options[1],"travel"))
assert(D.Rank({raid=plan,danger="fire",speed=6,homeDistance=0})[1].id=="survive_fire")
local forage=require("wicker_foraging")
local raidFood=forage.RaidRation
local checked=false
forage.RaidRation=function(h,raid) checked=h==house and raid==plan;return checked end
fullness=.10
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and checked,"look for a permitted food run before starving near the defended base")
forage.RaidRation,fullness=raidFood,1
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.action==ACTIONS.WALKTO and action.point:Dist(home)>15)
do
    local s=require("wicker_survival")
    local access,leave,guard,light=s.PostAccess,s.LeaveGlow,s.GuardLight,s.TravelLight
    local issued=false
    TheWorld.state.isnight=true
    s.PostAccess=function()return false end
    s.TravelLight=function()return false end
    s.LeaveGlow=function()issued=true;return true end
    s.GuardLight=function()return false end
    assert(R.Work(house,plan,s.RaidSupplies) and issued,"ambient light at departure cannot pay for the next retreat leg")
    TheWorld.state.isnight=nil
    s.PostAccess,s.LeaveGlow,s.GuardLight,s.TravelLight=access,leave,guard,light
end
for _,v in ipairs(assets) do assert(action.point:Dist(v.pos)>8) end
passable=false
assert(not action.validfn())
assert(not R.Work(house,plan,require("wicker_survival").RaidSupplies))
passable=true
-- Forty for its landing and forty more for the base it would then pick.
pos=Vector3(110,0,0)
assert(not R.Work(house,Raid.Observe(actor,home),require("wicker_survival").RaidSupplies) and not Raid.AllowsApproach(plan,pos,home))
do
    local survival=require("wicker_survival")
    local stage,watch=survival.StageFire,survival.WatchLit
    local ready,requests=false,0
    survival.StageFire=function() return false end
    survival.WatchLit=function(_,point) assert(point==pos); return ready end
    local function supply(_,which,only)
        assert(which==plan and only)
        requests=requests+1
        return true
    end
    plan.choice="solo"
    assert(R.Work(house,plan,supply) and requests==1,"safe separation alone supplies no light")
    ready=true
    assert(not R.Work(house,plan,supply) and requests==1,"leave a sustainable guard in place")
    plan.choice=nil
    local guard=survival.GuardLight
    survival.GuardLight=function(h,tend,inspect,hold)
        assert(h==house and not tend and not inspect and hold==plan)
        return true
    end
    assert(R.Work(house,plan,function() error("supply before lighting") end),
        "a retreat through dusk must not depend on consent to fight")
    survival.GuardLight=guard
    survival.StageFire,survival.WatchLit=stage,watch
end
local saved=state.wicker_survivor.retreat
state.wicker_survivor={retreat={raid={}}}
for k,v in pairs(saved.raid) do assert(type(v)~="table"); state.wicker_survivor.retreat.raid[k]=v end
advance(31)
assert(Raid.Observe(actor,nil))
local boss=ent("mutateddeerclops",6,3,{epic=true,_combat=true})
boss.components.health={IsDead=function() return false end}
boss.components.combat={}
assets={boss}
advance(40)
plan=Raid.Observe(actor,nil)
assert(plan.boss==boss and plan.center:DistSq(home)==0,"destruction of the firepit cannot erase an actual raid")
do
    local before,near=package.loaded.wicker_combat_duel,actor.IsNear
    local guarded
    package.loaded.wicker_combat_duel={Guard=function(h,v) guarded=v;return true end}
    actor.IsNear=function() return true end
    boss.components.combat.target=actor
    assert(R.Work(house,plan,function()error("supplies before dodge")end) and guarded==boss)
    package.loaded.wicker_combat_duel,actor.IsNear,boss.components.combat.target=before,near,nil
end
do
    local from,to=Vector3(28,0,0),Vector3(20,0,0)
    local queen=ent("spiderqueen",0,40,{epic=true})
    local passage={center=home,boss=queen,guardHome=false}
    assert(Raid.AllowsApproach(passage,from,to),"first contact in a cave is not a hearth")
    passage.guardHome=true
    assert(not Raid.AllowsApproach(passage,from,to),"the old hearth remains protected")
    passage.guardHome=false
    queen.pos=Vector3(17,0,0)
    assert(not Raid.AllowsApproach(passage,from,to),"still respect the live queen")
    local scene={encounter=true,protected={},inhabitants={},giants={Vector3(35,0,0)},cracks={}}
    assert(Raid.Exposure(scene,to,home)>Raid.Exposure(scene,from,home),
        "move away from the pursuer even if that means crossing the original point of contact")
    scene.stairs=Vector3(20,0,15)
    assert(Raid.Exposure(scene,Vector3(20,0,5),home)>Raid.Exposure(scene,Vector3(20,0,-5),home),
        "when equally clear of the giant, favor the side toward the stairs")
end
-- A giant between the actor and base remains unsafe after leaving both direct scan circles.
boss.pos=Vector3(45,0,0)
pos=Vector3(95,0,0)
assert(Raid.Observe(actor,home).boss==boss)
pos=Vector3(100,0,0)
boss.pos=Vector3(58,0,0)
assert(Raid.Observe(actor,home).boss==boss and not Raid.AllowsApproach(plan,pos,home))
boss.removed=true
assert(Raid.Observe(actor,home))
advance(13)
assert(not Raid.Observe(actor,home))
local calm=ent("friendlyfruitfly",0,0,{epic=true,_combat=true})
calm.components={health={IsDead=function() return false end},combat={}}
assets={calm}
assert(not Raid.Observe(actor,home))
local lord=ent("lordfruitfly",0,0,{epic=true,_combat=true})
lord.components={health={IsDead=function() return false end},combat={target=actor}}
assets={lord}
assert(not Raid.Observe(actor,home),"a farm pest is a pursuer, not a siege")
do
    local chick=ent("mossling",99,0,{mossling=true,_combat=true})
    chick.components={health={IsDead=function() return false end},combat={target=actor}}
    assets={chick}
    local raid={kind="moose",lastSeen=clock+960,originX=100,originZ=0}
    state.wicker_survivor.retreat.raid=raid
    assert(Raid.Observe(actor,home),"a live brood alone cannot clear a raid")
    chick.mother_dead=true
    raid.warnUntil=raid.lastSeen+5
    assert(Raid.Observe(actor,home),"pending warning still matters")
    raid.warnUntil=nil
    chick.components.combat.target=nil
    assert(Raid.Observe(actor,home),"no inherited aggro")
    chick.components.combat.target=actor
    assert(not Raid.Observe(actor,home) and not state.wicker_survivor.retreat.raid)
    local mother=ent("moose",99,0,{moose=true,epic=true})
    mother.components.health={IsDead=function() return true end}
    assets={mother}
    state.wicker_survivor.retreat.raid=raid
    raid.bossX,raid.bossZ=88,0
    assert(Raid.Observe(actor,home),"another nest")
    raid.bossX=99
    raid.warnUntil=raid.lastSeen+1
    assert(Raid.Observe(actor,home),"independent warning")
    raid.warnUntil=nil
    assert(not Raid.Observe(actor,home) and not state.wicker_survivor.retreat.raid,"confirmed close kill")
    assets={}
end
-- No hearth: first sound supplies a steady origin even as the survivor moves.
pos=Vector3(100,0,100)
assert(Raid.Hear(actor,nil,{kind="bearger",point=pos}))
local previous=pos
pos=Vector3(170,0,130)
assert(Raid.Observe(actor,nil).center:DistSq(previous)==0)
advance(46)
assert(Raid.Observe(actor,nil).warning,"the timer runs out as it lands, out of sight: still coming")
advance(46)
assert(not Raid.Observe(actor,nil))
-- A quake on another player elsewhere is not a local emergency. An active
-- targeted wave nearby and each still-collapsing fissure are tracked separately.
pos=home
state.sinkholespawner.targets={{next_warning=1,pos=Vector3(150,0,20)}}
assert(not Raid.Observe(actor,home))
state.sinkholespawner.targets[1].pos=Vector3(4,0,2)
plan=Raid.Observe(actor,home)
assert(plan.reason:find("Antlion") and R.Work(house,plan,require("wicker_survival").RaidSupplies))
assert(action.point:Dist(state.sinkholespawner.targets[1].pos)>14)
state.sinkholespawner.targets={}
local hole=ent("antlion_sinkhole",3,1,{NOCLICK=true})
function hole:ListenForEvent(_,fn) self.onCollapse=fn end
function hole:DoTaskInTime(_,fn) self.onLoad=fn end
hooks.antlion_sinkhole(hole)
hole.collapsetask={}
hole.onCollapse(hole)
advance(20)
assert(Raid.Observe(actor,home).reason:find("Antlion"))
hole.collapsetask=nil
advance(13)
assert(not Raid.Observe(actor,home) and not next(TheWorld._wickerCollapsingGround))
print("PASS native local raid warnings, protected retreat, no hearth, reload, living giant, cautious return and targeted Antlion fissures")

-- Brushing just completed inside a closed perimeter. Its only exit faces
-- the firepit; an outward-only radial route would keep trying the fence.
local gate=ent("fence_gate",12.5,3.5,{fence=true})
local opened,locked,activations=false,false,0
gate._isopen={value=function() return opened end}
gate._isunlocked={value=function() return not locked end}
assets={gate}
for x=12,18 do
    for z=0,6 do
        if (x==12 or x==18 or z==0 or z==6) and (x~=12 or z~=3) then
            assets[#assets+1]=ent("fence",x+.5,z+.5,{fence=true})
        end
    end
end
local function inside(p) return p.x>12.5 and p.x<18.5 and p.z>.5 and p.z<6.5 end
TheWorld.Pathfinder.IsClear=function(_,x,y,z,tx,ty,tz)
    if inside({x=x,z=z})==inside({x=tx,z=tz}) then return true end
    return opened and math.abs(z-3.5)<.6 and math.abs(tz-3.5)<.6 and tx<=18.5
end
house.available=function() return true end
state.wicker_hearth={SetPen=function(_,g) assert(g==gate); activations=activations+1 end}
ACTIONS.ACTIVATE={id="ACTIVATE"}
local switch
function house:action(g,native,item,valid,settled,label)
    assert(g==gate and native==ACTIONS.ACTIVATE and label=="OPEN_RAID_EXIT" and valid())
    switch=function() assert(not opened and valid()); opened=true; assert(settled()) end
    return true
end
pos=Vector3(17,0,3.5)
assert(Raid.Hear(actor,home,{kind="deerclops",point=home}))
do
    local state=TheWorld.state
    local was=state.time
    assert(Raid.Expected(),"a growl means a torch before dusk")
    state.time=was+.6;assert(Raid.Expected(),"the giant may come minutes after the last growl")
    state.time=was+1.01;assert(not Raid.Expected(),"not for good")
    state.time=was
end
plan=Raid.Observe(actor,home)
locked=true
assert(not R.Work(house,plan,require("wicker_survival").RaidSupplies) and not switch)
locked=false
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID_GATE")
pos=action.point; assert(pos.x<17 and inside(pos) and action.validfn())
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and switch and not opened and not house.openGate)
switch()
assert(house.openGate==gate and activations==1)
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID_EXIT" and action.validfn())
local exit=action.point
pos=gate.pos
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID_EXIT" and action.point:DistSq(exit)==0)
pos=exit
assert(not inside(pos) and opened and R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep:find("^RETREAT_RAID"))
assert(opened and activations==1)
-- When a teammate left the gate open, escape does not create a close receipt.
house.openGate,house.exitPoint=nil,nil
pos=Vector3(17,0,3.5)
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID_GATE")
pos=action.point
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID_EXIT")
pos=action.point
assert(not inside(pos) and opened and not house.openGate and activations==1)
-- Clear of the firepit, but a structure 35 units from the survivor can still
-- be selected by ReleaseHassler. The raid must keep moving.
TheWorld.Pathfinder.IsClear=function() return true end
assets={ent("treasurechest",26,0,{structure=true})}
pos=Vector3(61,0,0)
clock=clock+31;assert(Raid.Hear(actor,home,{kind="deerclops",point=home}))
plan=Raid.Observe(actor,home)
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep:find("^RETREAT_RAID"))
for _=1,4 do
    pos=action.point
    if not R.Work(house,plan,require("wicker_survival").RaidSupplies) then break end
end
assert(pos:Dist(assets[1].pos)>=56)
assert(not R.Work(house,plan,require("wicker_survival").RaidSupplies))
print("PASS confined raid departure, native owned or player-open gate, locked gate, interrupted crossing and 40-unit structure exclusion")

-- Outside a gate in a crowded compound, the first aisle leads toward home.
-- Only the stepped aisle is physically traversable. No radial candidate can
-- clear it and a native WALKTO through the walls would fail.
assets={}
pos=Vector3(12,0,0)
local aisle={pos,Vector3(9,0,0),Vector3(9,0,3),Vector3(9,0,6),Vector3(12,0,6),Vector3(15,0,6)}
local function stepInAisle(x,z)
    for i,p in ipairs(aisle) do if math.abs(x-p.x)<.01 and math.abs(z-p.z)<.01 then return i end end
end
TheWorld.Pathfinder.IsClear=function(_,x,y,z,tx,ty,tz)
    local a,b=stepInAisle(x,z),stepInAisle(tx,tz)
    return a and b and math.abs(a-b)<=1
end
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID_DETOUR" and action.point:DistSq(aisle[2])==0)
local start=pos
for i=2,#aisle do
    assert(action.validfn() and action.point:DistSq(aisle[i])==0)
    pos=action.point
    R.Result(house,action,true)
    if i<#aisle then assert(R.Work(house,plan,require("wicker_survival").RaidSupplies)) end
end
assert(pos:Dist(home)>start:Dist(home))
pos=start; state.wicker_survivor.retreat.raid.detour=nil
TheSim.GetLightAtPoint=function(_,x) return x<11 and 0 or .8 end
assert(not R.Work(house,plan,require("wicker_survival").RaidSupplies),"the only available aisle is dark")
TheSim.GetLightAtPoint=function() return .8 end
local hazard=ent("tentacle",9,0,{tentacle=true})
assets={hazard}
assert(not R.Work(house,plan,require("wicker_survival").RaidSupplies),"the only available aisle crosses a hostile")
print("PASS native multi-turn detour through a crowded base with temporary inward motion and hostile/dark aisle rejection")
do
    -- A giant that ignores her does not keep her from food and fire at home.
    local owner=state.wicker_survivor
    owner.retreat=nil
    local bear=ent("mutatedbearger",30,0,{epic=true,_combat=true})
    clock=clock+31
    assets={};Raid.BuildingGap(Vector3(0,0,0),home) -- survey the home of this case
    bear.components={health={IsDead=function() return false end},combat={}}
    assets,pos={bear},Vector3(66,0,0)
    fullness=.6
    assert(Raid.Observe(actor,home),"fed and warm, she keeps clear of it")
    fullness=.05
    assert(not Raid.Observe(actor,home),"starving, she may go home past an idle giant")
    fullness=.3
    assert(not Raid.Observe(actor,home),"one bite does not send her out again")
    -- In the yard among the chests it cannot be left to eat them.
    bear.pos=Vector3(4,0,0)
    fullness=.36
    assert(Raid.Observe(actor,home),"hungry, not starving, she turns it off the chests first")
    fullness=.05
    assert(not Raid.Observe(actor,home),"starving, she eats")
    fullness=.3
    bear.pos=Vector3(30,0,0)
    bear.components.combat.target=actor
    assert(Raid.Observe(actor,home),"a giant on her is still a raid")
    bear.components.combat.target=nil
    fullness=1
    assert(Raid.Observe(actor,home) and not owner.retreat.raid.truce)
    -- Not come yet: she eats before it does. Close by, a third is enough.
    owner.retreat=nil
    fullness=.35
    assert(Raid.Observe(actor,home),"36 paces off she stays on it")
    pos=Vector3(90,0,0)
    assert(not Raid.Observe(actor,home),"far off, she goes home to eat first")
    pos=Vector3(66,0,0)
    fullness=1
    assert(Raid.Observe(actor,home) and not owner.retreat.raid.truce)
    local heat=1
    actor.components.temperature={GetCurrent=function() return heat end}
    assert(not Raid.Observe(actor,home),"freezing, the hearth is allowed")
    heat=30
    assert(Raid.Observe(actor,home))
    -- Winter, and it is busy elsewhere: she warms up well before she draws it.
    TheWorld.state.iswinter=true
    heat=15
    assert(not Raid.Observe(actor,home),"cold, she leaves it alone and warms up")
    heat=25
    assert(not Raid.Observe(actor,home),"and not just to the edge of cold")
    heat=28
    assert(Raid.Observe(actor,home),"30 off and walking in, it is turned back before the yard")
    heat,owner.retreat.raid.chilled,owner.retreat.raid.chilledAt=15,nil,nil
    assert(not Raid.Observe(actor,home))
    heat=51
    assert(Raid.Observe(actor,home),"warm, she goes to meet it")
    heat=30
    assert(Raid.Observe(actor,home),"and is not called back at once")
    heat=15
    bear.components.combat.target=actor
    assert(Raid.Observe(actor,home),"once it is after her there is no choice")
    bear.components.combat.target=nil
    TheWorld.state.iswinter=nil
    heat=30
    owner.retreat=nil
    assert(Raid.Observe(actor,home))
    -- Night is coming, and what she carries does not last through it.
    local Budget,Dark=require("wicker_light_budget"),require("wicker_dark")
    local old={Budget.NightWindow,Budget.LightSupply,Dark.BrightNightForecast,Dark.FixedLightAt,TheWorld.state.isdusk}
    local light,lit=20,nil
    Budget.NightWindow=function() return 60,120 end
    Budget.LightSupply=function() return light end
    Dark.BrightNightForecast=function() return false end
    Dark.FixedLightAt=function() return lit end
    TheWorld.state.isdusk=true
    assert(not Raid.Observe(actor,home),"short of light at dusk, she goes home past an idle giant")
    local Survival=require("wicker_survival")
    local furnace=Survival.FurnaceNear
    bear.components.combat.target=actor
    Survival.FurnaceNear=function() end
    assert(Raid.Observe(actor,home),"chased, with no furnace to run to, it is still a raid")
    local furnaceAt=ent("dragonflyfurnace",0,0,{})
    Survival.FurnaceNear=function() return furnaceAt,pos:Dist(furnaceAt:GetPosition()) end
    assert(Raid.Observe(actor,home),"the furnace at home cannot draw a pursuing giant through the yard")
    furnaceAt.pos=Vector3(66,0,10)
    assert(not Raid.Observe(actor,home) and owner.retreat.raid.dying,"chased and unlit, she fights by the furnace")
    owner.retreat.raid.dying,Survival.FurnaceNear,bear.components.combat.target=nil,furnace,nil
    light=300
    assert(Raid.Observe(actor,home),"light for the whole night, she keeps clear")
    light,lit=20,bear
    assert(Raid.Observe(actor,home),"a light that outlasts the night will do")
    lit=nil
    assert(not Raid.Observe(actor,home))
    do
        local lamp,around=nil,Dark.LampAround
        Dark.LampAround=function() return lamp end
        light=100
        assert(not Raid.Observe(actor,home),"no lamp left at home to come back to")
        lamp=bear
        assert(Raid.Observe(actor,home),"a torch that brings her back to the home's lamps keeps her out")
        light=20
        assert(not Raid.Observe(actor,home),"burned down to the walk home, she goes")
        local spot=actor.GetPosition
        actor.GetPosition=function() return home+Vector3(-16,0,0) end
        assert(Raid.Observe(actor,home),"with the giant in the yard and the lamps beside her, half a torch will do")
        light=5
        assert(not Raid.Observe(actor,home),"an ember will not")
        actor.GetPosition=spot
        Dark.LampAround=around
    end
    do
        local burn=Raid.CanBurn
        local builder=actor.components.builder
        Raid.CanBurn=function() return true end
        actor.components.builder={IsBuildBuffered=function() return true end}
        assert(Raid.Observe(actor,home),"the campfire in her pack lights the post through the night")
        light=0
        Budget.NightWindow=function() return 60,400 end
        assert(not Raid.Observe(actor,home),"but not one longer than it burns")
        Raid.CanBurn,actor.components.builder=burn,builder
    end
    Budget.NightWindow,Budget.LightSupply,Dark.BrightNightForecast,Dark.FixedLightAt=old[1],old[2],old[3],old[4]
    TheWorld.state.isdusk=old[5]
    actor.components.temperature,assets=nil,{}
end
-- With a building 30 out, a giant that lands 40 from her must find none
-- within 40 of her: four homes were smashed because she waited nearer (SV1).
do
    local chest=ent("treasurechest",30,0,{structure=true})
    assets={chest}
    local centre=Vector3(0,0,0)
    state.wicker_survivor={retreat={raid={kind="deerclops",guardHome=true}}}
    clock=clock+40
    local far=Raid.StagingDistance(centre)
    assert(far>=30+40+TUNING.DEERCLOPS_AOE_RANGE,far)
    assert(not Raid.PostFits({kind="deerclops",home=centre,center=centre},Vector3(60,0,0)))
    assert(Raid.PostFits({kind="deerclops",home=centre,center=centre},Vector3(far,0,0)))
    state.wicker_survivor.retreat.raid.kind="moose"
    assert(Raid.StagingDistance(centre)<60,"a goose wrecks nothing")
end
print("PASS a giant is met where no building stands within its reach")
-- She knows the season's clock and sets out before the first growl (SV1).
do
    FRAMES=FRAMES or 1/30
    local clockwork=state.worldsettingstimer
    TheWorld.HasTag=TheWorld.HasTag or function() return false end
    local left=Raid.LEAD+20
    state.worldsettingstimer={IsPaused=function() return false end,
        GetTimeLeft=function(_,name) return name=="deerclops_timetoattack" and left or nil end}
    state.wicker_survivor={}
    assets={}
    local home,TOLD=Vector3(0,0,0),Raid.LEAD
    pos=Vector3(5,0,0)
    assert(not Raid.Observe(actor,home),"too early to leave")
    left=TOLD-1
    local plan=Raid.Observe(actor,home)
    assert(plan and plan.warning and plan.kind=="deerclops","on her way before the growl")
    state.wicker_survivor={}
    state.worldsettingstimer.IsPaused=function() return true end
    assert(not Raid.Observe(actor,home),"a stopped clock warns of nothing")
    state.worldsettingstimer=clockwork
end
do
    local a,b=Vector3(-51,0,54),Vector3(-27,0,54)
    assert(Raid.ExitLeg(a,b,home),"follow the turning road instead of undoing it in short steps")
    assert(not Raid.ExitLeg(Vector3(-12,0,49),Vector3(12,0,49),home),"the shortcut crosses the yard")
    assert(Raid.ExitLeg(Vector3(49,0,0),Vector3(39,0,0),home),"inside a gate the way out may start inward")
    local heat=43.5
    local h={actor={components={temperature={GetCurrent=function() return heat end}},GetPosition=function() return home end}}
    local fire,warning={},{deadline=clock+100}
    assert(Raid.Warming(h,warning,fire))
    heat=43.2;advance(5)
    assert(not Raid.Warming(h,warning,fire),"a stalled preheat must release departure")
    warning.deadline=clock+100
    assert(Raid.Warming(h,warning,fire))
    heat=44;advance(5)
    assert(Raid.Warming(h,warning,fire),"useful heat before departure")
    heat=18;advance(5)
    assert(Raid.Warming(h,warning,fire),"cold safety takes priority")
end
-- The sea lies east of her: the road out goes round it, never across.
do
    local Route=require("wicker_long_route")
    local walkable=Route.Walkable
    Route.Walkable=function(x,z) return not (x>12 and x<40 and z<60) and x<140 and x>-20 and z>-20 and z<140 end
    state.wicker_survivor={retreat={raid={kind="deerclops",guardHome=true}}}
    clock=clock+40
    assets={ent("treasurechest",0,0,{structure=true})}
    local path=Raid.Exit(Vector3(5,0,0),Vector3(0,0,0))
    assert(path and #path>0)
    for _,p in ipairs(path) do assert(Route.Walkable(p.x,p.z),"the road crosses water") end
    assert(Raid.BuildingGap(path[#path],Vector3(0,0,0))>=PLAYER_CAMERA_SEE_DISTANCE+TUNING.DEERCLOPS_AOE_RANGE)
    -- Landing 40 back towards the home it still finds no building (SV1).
    assert(Raid.BuildingGap(path[#path],Vector3(0,0,0))>=2*PLAYER_CAMERA_SEE_DISTANCE+10,"room for the landing")
    -- A pig house by the way out would be the giant's first stop, 40 from home.
    local stop=path[#path]
    assets[2]=ent("pighouse",stop.x+10,stop.z,{structure=true})
    local other=Raid.Exit(Vector3(5,0,0),Vector3(0,0,0))
    assert(other and other[#other]:Dist(assets[2]:GetPosition())>=40,"wait clear of the pigs as well")
    local scene={here=stop,protected={},inhabitants={},giants={},cracks={}}
    assert(Raid.Exposure(scene,stop,Vector3(0,0,0))<Raid.Exposure(scene,other[#other],Vector3(0,0,0))-.5,"and leave a post beside them")
    -- With pigs everywhere the nearest ground clear of the home still serves.
    for x=-20,140,40 do for z=-20,140,40 do
        if x*x+z*z>70*70 then assets[#assets+1]=ent("pighouse",x,z,{structure=true}) end
    end end
    local last=Raid.Exit(Vector3(5,0,0),Vector3(0,0,0))
    assert(last and #last>0,"no better ground")
    -- SV1 spring day 233: a wall 45 out, taken for open ground from afar.
    do
        local find=TheSim.FindEntities
        local wall=ent("wall_stone",0,60,{wall=true})
        TheSim.FindEntities=function(self,x,y,z,r,must,...)
            if must and must[1]=="wall" then return {wall} end
            return find(self,x,y,z,r,must,...)
        end
        local asked
        Raid.Exit(Vector3(0,0,0),Vector3(0,0,0),function(_,b)
            asked=asked or b:Dist(wall:GetPosition())<8
            return true
        end)
        TheSim.FindEntities=find
        assert(asked,"steps beside a wall are walked in thought, however far")
    end
    Route.Walkable=function(x,z) return math.abs(x)<30 and math.abs(z)<30 end
    assert(not Raid.Exit(Vector3(5,0,0),Vector3(0,0,0)),"no road off a small island")
    Route.Walkable=walkable
end
-- One landed long ago and walks in from eighty away: no timer tells of it.
do
    local kept,raid=assets,state.wicker_survivor.retreat
    state.wicker_survivor.retreat=nil
    local far=ent("deerclops",79,0,{epic=true})
    far.components.health={IsDead=function() return false end}
    far.components.combat={}
    assets={far}
    pos=home
    local timer=state.worldsettingstimer
    state.worldsettingstimer={GetTimeLeft=function() end}
    assert(not Raid.Observe(actor,home),"one look tells no direction")
    advance(3)
    assert(not Raid.Observe(actor,home),"it stands there")
    advance(3) far.pos=Vector3(71,0,0)
    local seen=Raid.Observe(actor,home)
    assert(seen and seen.boss==far,"on its way in")
    state.wicker_survivor.retreat,state.wicker_survivor._wickerInbound=nil,nil
    far.prefab="bearger"
    advance(3)
    assert(not Raid.Observe(actor,home),"a distant bear is not a raid")
    advance(3) far.pos=Vector3(76,0,0)
    assert(not Raid.Observe(actor,home),"moving away")
    advance(3) far.pos=Vector3(68,0,0)
    seen=Raid.Observe(actor,home)
    assert(seen and seen.boss==far and seen.approachingHome,"intercept a returning bear before the yard")
    far.prefab="deerclops"
    -- And one frozen past the waking ground, 65 off: out to a fire, then fetch it.
    state.wicker_survivor.retreat,state.wicker_survivor._wickerInbound=nil,nil
    far.pos=Vector3(65,0,0)
    local c,tag=actor.components,TheWorld.HasTag
    local kh,kt=c.health,c.temperature
    TheWorld.HasTag=function() return false end
    c.health={GetPercent=function() return 1 end,currenthealth=125}
    local warm=30
    c.temperature={GetCurrent=function() return warm end,IsFreezing=function() return false end}
    TheWorld.state.isday=true
    assert(not Raid.Observe(actor,home),"not cold")
    warm=50
    local was=package.loaded["wicker_raid_response"]
    package.loaded["wicker_raid_response"]={Armed=function() return false end}
    assert(not Raid.Observe(actor,home,{}),"nor with nothing to kill it with")
    package.loaded["wicker_raid_response"]=was
    local plan=Raid.Observe(actor,home)
    assert(plan and plan.warning and not plan.boss,"as if it had growled")
    for k,v in pairs(state.wicker_survivor.retreat.raid) do assert(type(v)~="table",k.." goes into the save") end
    pos=Vector3(0,0,-90)
    warm,far.pos=40,Vector3(75,0,0)
    plan=Raid.Observe(actor,home)
    assert(plan and not plan.boss,"she warms at the post while it keeps off")
    warm=50
    plan=Raid.Observe(actor,home)
    assert(plan and plan.boss==far,"warm, she fetches it at once")
    c.health,c.temperature,TheWorld.HasTag,TheWorld.state.isday=kh,kt,tag,nil
    state.worldsettingstimer,assets,state.wicker_survivor.retreat=timer,kept,raid
end
print("PASS she leaves before the growl, by land")

-- The inventory counts the active cursor. A full pack cannot keep a
-- picked ingredient through the next command.
do
    local survival=require("wicker_survival")
    local grass=ent("grass",1,0,{pickable=true})
    grass.components.pickable={product="cutgrass",caninteractwith=true,CanBePicked=function()return true end}
    TheSim.FindEntities=function()return {grass} end
    TheWorld.state={isday=true}
    survival.NightWindow=function()return 60,120 end
    survival.LightSupply=function()return 0 end
    GetValidRecipe=function()return {ingredients={{type="cutgrass",amount=2},{type="twigs",amount=2}}} end
    RoundBiasedUp=math.ceil
    require("wicker_raid").AllowsApproach=function()return true end
    require("wicker_field_safety").SafeLeg=function()return true end
    pos=home
    local full,cleared,picked=true,false,false
    actor.components.builder={ingredientmod=1}
    local count,cursor=0
    actor.components.inventory.Has=function() return count>0,count end
    actor.components.inventory.GetActiveItem=function()return cursor end
    house.available=function()return true end
    house.canReceive=function()return not full end
    require("wicker_storage").ShedGear=function(_,valid,product)
        assert(product=="cutgrass" and valid())
        cleared=true
        return true
    end
    house.action=function(_,v,_,_,valid,settled)
        assert(v==grass and valid() and not full,"do not pick to cursor")
        full=true
        assert(not valid(),"the free slot must still exist at arrival")
        count,cursor=1,{prefab="cutgrass",components={}}
        assert(not settled(),"one item on the cursor is not a supply")
        cursor=nil
        assert(settled(),"confirm after it is in the pack")
        picked=true
        return true
    end
    assert(survival.RaidSupplies(house,{center=home}) and cleared and not picked)
    full=false
    assert(survival.RaidSupplies(house,{center=home}) and picked)
end
