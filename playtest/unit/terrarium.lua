-- A Terrarium on the marked turf can change while a native action is buffered.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local box,red,closed,ready,spend
local actor={components={eater={PrefersToEat=yes}},IsNear=yes}
local fuel={prefab="nightmarefuel",components={inventoryitem={GetGrandOwner=function()return actor end}},IsValid=yes}
local gear={components={edible={GetHealth=function()return 210 end}}}
actor.components.inventory={FindItems=function()return {gear} end,
    FindItem=function(_,f)return f(fuel) and fuel end}
local s={}
TheWorld={components={wicker_survivor=s},state={isnight=true},HasTag=no,
    Map={GetTileCenterPoint=function(_,x,y,z)return x,y,z end}}
TILE_SCALE=4
TheSim={FindEntities=function()return {box} end}
ACTIONS={GIVE={},ACTIVATE={}}
package.loaded.wicker_combat_gear={DarkHelm=yes,BossWeapon=yes,HuntArmor=yes,
    CanSpend=function(_,i) return i~=fuel or spend end}
package.loaded.wicker_boss_commitment={Spec=function()return {heal=200} end,
    Facts=function()return {phase="night",lit=true,exit=true,heal=210,weapon=ready} end}
local command=require("wicker_command_terrarium")
local h={actor=actor}
local step,valid,settled
function h:action(v,a,i,test,done,label)
    assert(v==box and test())
    assert(a==ACTIONS.GIVE and i==fuel or a==ACTIONS.ACTIVATE and not i)
    step,valid,settled=label,test,done
    return true
end
local function reset(kind)
    red,closed,ready,spend=false,false,true,true
    box={prefab="terrarium",IsValid=yes,GetPosition=function()return {x=1,z=1} end,
        _iscrimson={value=function()return red end},
        components={trader={AbleToAccept=yes,WantsToAccept=yes},activatable={CanActivate=yes},
            worldsettingstimer={ActiveTimerExists=function()return closed end}}}
    s.playerOrder={kind=kind,x=1,z=1,id=1}
    return s.playerOrder
end
local o=reset("summon_twins")
local function run()return command.Work(h,{},o) end
ready=false
assert(run()=="failed","equipment check before conversion")
ready=true
closed=true
assert(run()=="failed","cooldown")
closed=false
spend=false
assert(run()=="failed","no reserved fuel")
spend=true
assert(run() and step=="TERRARIUM_FUEL")
o.cancel=true
assert(not valid())
o.cancel=nil
local original=box
box=setmetatable({},{__index=original})
assert(not valid(),"a replacement box cannot inherit the order")
box=original
red=true
assert(not valid() and settled())
assert(run() and step=="TERRARIUM_ON")
box.is_on=true
assert(not valid() and settled())
assert(run()==false,"wait for actual arrival")
box.eyeofterror={IsValid=yes,IsInLimbo=no,prefab="twinmanager"}
local manager=box.eyeofterror
local other={IsValid=yes,IsInLimbo=no,components={health={IsDead=no},combat={target={}}}}
local focused={IsValid=yes,IsInLimbo=no,components={health={IsDead=no},combat={target=actor}}}
manager.components={entitytracker={GetEntity=function(_,slot) return slot=="twin1" and other or focused end}}
assert(command.Arrival(o)==manager and command.Attacker(actor,manager)==focused)
focused.components.combat.target=nil
assert(not command.Attacker(actor,manager),"do not commit to a bystander's Twins")
focused.components.combat.target=actor
focused.IsInLimbo=yes
assert(not command.Attacker(actor,manager),"wait for the original twin to land")
o.cancel=true
assert(not command.Arrival(o))
o.cancel=nil
s.playerOrder={kind="summon_twins",id=2}
assert(not command.Arrival(o),"a later order must not inherit this arrival")
s.playerOrder=o
assert(run()=="done" and o.summoned)
o=reset("summon_eye")
red=true
assert(run()=="failed","never convert an Eye request to Twins")
red=false
assert(run() and step=="TERRARIUM_ON")
o=reset("summon_twins")
box.eyeofterror={IsValid=yes,IsInLimbo=yes,prefab="eyeofterror"}
assert(run()=="failed","do not erase a prior Eye on daybreak")
red=true
box.eyeofterror.prefab="twinmanager"
assert(run() and step=="TERRARIUM_ON","resume without a second gift")
box.is_on=true
assert(settled() and not command.Arrival(o),"the manager is still in limbo")
TheWorld.state={isdusk=true}
local acted,_,notice=run()
assert(not acted and notice.signal=="player_order" and notice.delay==3)
TheWorld.state={isnight=true}
assert(select(3,run())==nil,"ordinary timeout resumes at night")
box.eyeofterror.IsInLimbo=no
assert(command.Arrival(o)==box.eyeofterror)
box.eyeofterror.prefab="eyeofterror"
assert(not command.Arrival(o) and run()=="failed","do not confirm an unrelated Eye")
print("PASS Terrarium order checks, fuel, native switch, interruption and return")
o=reset("hunt_eye")
box.GUID=100
assert(run() and step=="TERRARIUM_ON")
box.is_on=true
assert(settled())
local source={GUID=101,prefab="eyeofterror",IsValid=yes,IsInLimbo=no}
box.eyeofterror=source
assert(command.Matches(o,source) and not command.Matches(o,{}))
assert(run()==false,"arrival alone does not finish a hunt")
command.Engaged(o)
assert(o.boxNights==1 and o.summoned)
local c={waiting={}}
assert(not command.Depart(s,o,c,"withdraw: departure"),"do not resummon at night")
TheWorld.state={isday=true}
assert(not command.Depart(s,o,c,"withdraw"))
assert(not command.Depart(s,o,c,"victory"))
assert(not command.Depart(s,o,{waiting={{id=3}}},"withdraw: departure"))
assert(command.Depart(s,o,c,"withdraw: departure") and not o.switched)
source.IsInLimbo=yes
box.is_on=false
assert(select(3,run()).signal=="player_order","wait for dusk")
TheWorld.state={isdusk=true}
assert(run() and step=="TERRARIUM_ON" and valid())
box.eyeofterror={prefab="eyeofterror",IsValid=yes,IsInLimbo=yes}
assert(not valid() and run()=="failed","replacement Eye must not inherit a hunt")
box.eyeofterror=source
box.is_on=true
assert(settled() and not command.Arrival(o))
TheWorld.state={isnight=true}
source.IsInLimbo=no
assert(command.Matches(o,source))
command.Engaged(o)
assert(o.boxNights==2)
TheWorld.state={isday=true}
assert(command.Depart(s,o,c,"withdraw: departure"))
box.is_on=false
source.IsInLimbo=yes
local hotMeal={prefab="firenettles_dried"}
local meal=hotMeal
package.loaded.wicker_combat_champion={WarmingFood=function() return meal end}
package.loaded.wicker_combat_duel={ClimateDish=function() end}
actor.sg={HasStateTag=no}
actor.components.temperature={current=7,rate=-.3}
actor.components.health={GetPercent=function()return .9 end,maxhealth=125}
ACTIONS.EAT={}
local canEat
function h:inventoryAction(i,verb,test,label)
    assert(i==hotMeal and verb==ACTIONS.EAT and label=="DUEL_TEMP")
    canEat=test
    return test()
end
assert(command.RestingEye(s)==source and command.Rest(h,s))
meal=nil
assert(not canEat() and not command.Rest(h,s))
meal=hotMeal
o.cancel=true
assert(not canEat() and not command.Rest(h,s))
o.cancel=nil
source.IsInLimbo=no
assert(not canEat() and not command.Rest(h,s))
source.IsInLimbo=yes
meal=nil
actor.components.health.GetPercent=function()return .8 end
package.loaded.wicker_meals={TryHealingDish=function(_,goal,carried) return goal==125 and carried end}
assert(command.Rest(h,s),"restore health before another nettle")
