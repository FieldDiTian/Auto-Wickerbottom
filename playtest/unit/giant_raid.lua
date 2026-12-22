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
TUNING={TOTAL_DAY_TIME=480,HOUND_TARGET_DIST=20,ANTLION_SINKHOLE={RADIUS=2.5}}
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
for _,v in ipairs(assets) do assert(action.point:Dist(v.pos)>8) end
passable=false
assert(not action.validfn())
assert(not R.Work(house,plan,require("wicker_survival").RaidSupplies))
passable=true
pos=Vector3(65,0,0)
assert(not R.Work(house,Raid.Observe(actor,home),require("wicker_survival").RaidSupplies) and not Raid.AllowsApproach(plan,pos,home))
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
-- A giant between the actor and base remains unsafe after leaving both direct scan circles.
boss.pos=Vector3(45,0,0)
pos=Vector3(65,0,0)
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
assert(not inside(pos) and opened and R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID")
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
assert(R.Work(house,plan,require("wicker_survival").RaidSupplies) and action.wickerStep=="RETREAT_RAID" and action.point:Dist(assets[1].pos)>=45)
pos=action.point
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
