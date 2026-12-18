-- Manager identity, survivor handoff and actual dash geometry.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
FRAMES=1/30
DEGREES=math.pi/180
local function yes() return true end
local function no() return false end
local Twins=require("wicker_combat_twins")
assert(not Twins.NeedLull(4,0,.5) and not Twins.NeedLull(2,1,1))
assert(Twins.NeedLull(2,2,1) and Twins.NeedLull(4,1,1) and Twins.NeedLull(2,1,.7))
TheWorld={state={isnight=true}}
local actor={IsNear=yes,GetPosition=function(self) return self.at end,at=Vector3(8,0,0)}
local function eye()
    return {components={combat={target=actor},health={IsDead=no}},IsValid=yes,IsInLimbo=no,
        Transform={GetRotation=function() return 0 end},
        GetPosition=function() return Vector3(0,0,0) end,
        _chargedata={eyechargespeed=20,eyechargetimeout=1,mouthchargespeed=22,mouthchargetimeout=.7},
        sg={currentstate={name="charge_loop"},mem={},statemem={},GetTimeInState=function(s) return s.t or 0 end}}
end
local function manager(a,b)
    local ids={twin1=a,twin2=b}
    return {prefab="twinmanager",IsValid=yes,IsInLimbo=no,
        components={entitytracker={GetEntity=function(_,k) return ids[k] end}}}
end
local a,b,c=eye(),eye(),{}
local actual=manager(a,b)
TheSim={FindEntities=function() return {manager(eye(),eye()),actual} end}
assert(Twins.Find(a)==actual and Twins.Find(b)==actual and not Twins.Find(eye()))
assert(Twins.Start(c,actual,actor)==a)
assert(Twins.Other(c,a)==b)
a.components.health.IsDead=yes
assert(Twins.Other(c,a)==b)
a.IsValid=no
local departed,problem=Twins.Other(c,b)
assert(not departed and not problem)
a.IsValid=yes
assert(Twins.Start(c,actual,actor)==b)
assert(Twins.Pursuer(actor)==b)
TheWorld.state.isnight=false
assert(not Twins.Pursuer(actor))
TheWorld.state.isnight=true
b.components.combat.target={}
assert(not Twins.Pursuer(actor))
b.components.combat.target=actor
actual.IsInLimbo=yes
assert(not Twins.Pursuer(actor))
actual.IsInLimbo=no
local amulet={prefab="yellowamulet",components={fueled={IsEmpty=no}}}
local lights=require("wicker_light_gear")
local gear=require("wicker_combat_gear")
assert(not lights.Working(amulet) and gear.GlowAmulet(amulet))
amulet.components.fueled.IsEmpty=yes
assert(not lights.Working(amulet) and not gear.GlowAmulet(amulet))
local survivor,why=Twins.Other(c,b)
assert(not survivor and not why)
a.IsValid=no
survivor,why=Twins.Other(c,b)
assert(not survivor and why=="departure")
assert(Twins.Lane(actor,b))
b.sg.t=.91
assert(not Twins.Lane(actor,b))
b.sg.t=0
actor.at=Vector3(8,0,4)
assert(not Twins.Lane(actor,b))
b.sg.currentstate.name="charge_pre"
b.sg.statemem={steering=true,target=actor}
assert(Twins.Lane(actor,b))
b.sg.statemem.steering=false
assert(not Twins.Lane(actor,b))
b.sg.currentstate.name="charge_pst"
b.sg.statemem.mouthcharge=true
b.sg.mem.transformed=true
assert(Twins.Lane(actor,b))
b.sg.t=13*FRAMES
assert(not Twins.Lane(actor,b))
actor.at=Vector3(3,0,0)
b.sg.currentstate.name="chomp"
assert(Twins.Lane(actor,b))
b.sg.t=26*FRAMES
assert(not Twins.Lane(actor,b))
-- Shore directly ahead, rocks on both diagonals. A retreat into the
-- one passable direction must increase range and close on the origin.
actor.at=Vector3(5,0,0)
local origin=Vector3(15,0,0)
local inland=Twins.Inland(actor,origin,b,function(_,here,pt)
    return pt.x>here.x and math.abs(pt.z)<.1
end)
assert(inland and inland.x>actor.at.x and inland:Dist(origin)<actor.at:Dist(origin))
assert(not Twins.Inland(actor,origin,b,no))
local attackers={Vector3(4,0,1),Vector3(4,0,-1),Vector3(3,0,0)}
local away=Twins.Space(actor,origin,attackers,yes)
assert(away and away.x>actor.at.x)
for _,pt in ipairs(attackers) do assert(away:Dist(pt)>=7) end
assert(not Twins.Space(actor,origin,attackers,no))
local escape=Twins.Space(actor,origin,attackers,yes,12)
assert(math.abs(escape:Dist(actor.at)-12)<.01)
assert(not Twins.LullOpening({},escape,attackers,2))
local opening={lullUntil=4}
assert(Twins.LullOpening(opening,escape,attackers,3))
assert(not Twins.LullOpening(opening,actor.at,attackers,3))
assert(not Twins.LullOpening(opening,escape,attackers,4))
assert(not Twins.LullOpening(opening,escape,{attackers[1]},3))
-- Only a blocked side is available, so no move may be issued.
assert(not Twins.Space(actor,origin,attackers,function(_,_,goal) return goal.x<-2.9 end))
-- The day guard spends only a melee weapon, ends if the hatchling
-- loses its target and cannot attack a sleeper while the pair is away.
EQUIPSLOTS={HANDS="hands"}
ACTIONS={ATTACK={}}
local mini=eye()
mini.prefab="eyeofterror_mini"
mini.components.sleeper={IsAsleep=no}
local bat={prefab="hambat",HasOneOfTags=no,components={
    weapon={damage=59,onattack=yes},equippable={equipslot="hands",IsRestricted=no}}}
actor.components={health={GetPercent=function() return 1 end},
    combat={CanTarget=yes,GetWeapon=function() return bat end,InCooldown=no}}
local action
function BufferedAction(_,target,verb) return {target=target,action=verb} end
local h={actor=actor,reserved=function() return 0 end,submit=function(a) action=a end}
package.loaded.wicker_combat_duel={Heal=no}
TheWorld.state={isday=true}
assert(not Twins.DayGuard(h,mini,no))
actual.IsInLimbo=yes
assert(Twins.DayGuard(h,mini,no))
assert(action.target==mini and action.wickerCombat.weapon==bat and action.validfn())
mini.components.combat.target={}
assert(not action.validfn() and not Twins.DayGuard(h,mini,no))
mini.components.combat.target=actor
mini.components.sleeper.IsAsleep=yes
assert(not Twins.DayGuard(h,mini,no))
mini.components.sleeper.IsAsleep=no
TheWorld.state.isday=false
assert(not Twins.DayGuard(h,mini,no))
TheWorld.state.isdusk=true
assert(Twins.DayGuard(h,mini,no) and action.validfn())
actual.IsInLimbo=no
assert(not action.validfn() and not Twins.DayGuard(h,mini,no))
actual.IsInLimbo=yes
local healthy=actor.components.health.GetPercent
actor.components.health.GetPercent=function() return .34 end
assert(not action.validfn() and not Twins.DayGuard(h,mini,no))
actor.components.health.GetPercent=healthy
TheWorld.state.isdusk=false
assert(not action.validfn())
-- Broken or damaged lunar gear requires a safe window, the right kit,
-- an actual charge spent and a restored equippable helmet.
local live=require("wicker_commitment_live")
live.Bound=function(v) return v==b end
b.sg.currentstate.name="idle"
b.sg.HasStateTag=no
local fight={second=b}
TheWorld.state.isnight=true
local nearby={}
TheSim.FindEntities=function() return nearby end
actor.sg={HasStateTag=no}
local owner={GetGrandOwner=function() return actor end}
local stock=3
local helm={prefab="lunarplanthat",IsValid=yes,components={
    inventoryitem=owner,armor={condition=250,GetPercent=function(o) return o.condition/830 end},
    forgerepairable={repairable=true,repairmaterial="lunar"},equippable={}}}
local kit={prefab="lunarplant_kit",IsValid=yes,components={
    inventoryitem=owner,stackable={StackSize=function() return stock end},
    forgerepair={repairmaterial="lunar"}}}
actor.components.inventory={Has=yes,GetEquippedItem=function() return helm end,
    FindItem=function(_,test) if test(kit) then return kit end end}
actor.components.playeractionpicker={GetUseItemActions=function(_,v,k,right)
    assert(v==helm and k==kit and right)
    return {{AddSuccessAction=function(a,fn) a.done=fn end}}
end}
h.findAction=function(list) return list[1] end
assert(Twins.Repair(h,b,fight) and action.validfn() and not action.wickerEffect)
nearby={mini}
assert(not action.validfn() and not Twins.Repair(h,b,fight))
mini.components.sleeper.IsAsleep=yes
assert(Twins.Repair(h,b,fight) and action.validfn())
helm.components.armor.condition=830
action.done()
assert(not action.wickerEffect,"no spent charge")
helm.components.armor.condition=250
assert(Twins.Repair(h,b,fight))
stock=2
helm.components.armor.condition=830
action.done()
assert(action.wickerEffect and not Twins.Repair(h,b,fight))
helm.components.armor.condition=180
kit.components.forgerepair.repairmaterial="cloth"
assert(not Twins.Repair(h,b,fight))
kit.components.forgerepair.repairmaterial="lunar"
h.reserved=function(_,name) return name=="lunarplanthat" and 1 or 0 end
assert(not Twins.Repair(h,b,fight))

-- The point at the end of a move can be clear while the actual walk
-- goes straight through the other eye. Use synchronous positions.
do
    local Dodge=require("wicker_combat_twin_dodge")
    local right=Vector3(1,0,0)
    local up=Vector3(0,0,1)
    local function ray(delta,dir,windup)
        return {delta=delta,dir=dir,track=0,windup=windup or 0,left=1,speed=20}
    end
    local along=ray(right*11.25,right)
    local crossing=ray(right*11.25-up*3.75,right)
    assert(Dodge.Threat(along) and not Dodge.Threat(crossing))
    assert(Dodge.Gap(crossing,up*7.5,1)<.001)
    assert(Dodge.Gap(crossing,-up*7.5,1)>6)
    assert(Dodge.Gap(ray(right*11.25-up*2,right),up*7.5,2/7.5)<.001,"stopped in path")
    actor.at=Vector3(0,0,0)
    local pair={origin=actor.at}
    local pt,margin=Dodge.Point(actor,pair,along,crossing,7.5,yes,0)
    assert(pt.z<0 and margin>3,"must avoid crossing the second lane")
    assert(not Dodge.Point(actor,pair,along,crossing,7.5,no,.1))
    local other=ray(up*11.25,up)
    pt,margin=Dodge.Point(actor,pair,along,other,7.5,yes,1)
    assert(margin>2.5 and pt.x>0 and pt.z>0,"clear both perpendicular dashes")
    pt=Dodge.Point(actor,pair,along,other,7.5,function(_,_,p) return p:Length()<3 end,1)
    assert(pt and math.abs(pt:Length()-2.5)<.01)
    local chain=eye()
    chain.sg.currentstate.name="charge_pst"
    chain.sg.mem.transformed=true
    chain.sg.statemem={mouthcharge=true,target=actor}
    actor.at=right*9
    local first=Dodge.Read(actor,chain)
    assert(math.abs(first.track-13*FRAMES)<.001 and math.abs(first.windup-17*FRAMES)<.001)
    chain.sg.t=13*FRAMES
    local locked=Dodge.Read(actor,chain)
    assert(locked.track==0 and math.abs(locked.windup-4*FRAMES)<.001)
    assert(Dodge.Gap(first,up*7.5,1)<Dodge.Gap(ray(right*9,right,17*FRAMES),up*7.5,1))
    chain.sg.currentstate.name="mouthcharge_loop"
    chain.sg.t=.71
    assert(not Dodge.Read(actor,chain))
end
-- Combat has been released at dawn. Retreat must still dodge a
-- surviving burst and stop doing so when the charging Twin leaves.
do
    local lead,other=eye(),eye()
    local pair=manager(lead,other)
    actor.at=Vector3(8,0,0)
    Twins.Start({},pair,actor)
    lead.sg.currentstate.name="flyaway"
    other.sg.currentstate.name="charge_pst"
    other.sg.mem.transformed=true
    other.sg.statemem={mouthcharge=true,target=actor}
    TheWorld.state={isnight=true}
    assert(not Twins.Departing(actor))
    TheWorld.state={isday=true}
    assert(Twins.Departing(actor)==pair)
    local now=12
    function GetTime() return now end
    actor.components.locomotor={GetRunSpeed=function() return 7.5 end}
    actor.components.inventory={GetEquippedItem=function() end,FindItems=function() return {} end}
    package.loaded.wicker_combat_duel.ClearLeg=yes
    ACTIONS.WALKTO={}
    assert(Twins.ExitStep(h) and action.action==ACTIONS.WALKTO and action.wickerStep=="RETREAT_TWIN")
    assert(action.validfn() and not action.wickerCombat)
    now=12.4
    assert(not action.validfn())
    other.sg.currentstate.name="flyaway"
    assert(not Twins.ExitStep(h))
    other.sg.currentstate.name="mouthcharge_loop"
    assert(Twins.ExitStep(h))
    pair.IsInLimbo=yes
    assert(not action.validfn() and not Twins.ExitStep(h))
end
print("combat_twins ok")
