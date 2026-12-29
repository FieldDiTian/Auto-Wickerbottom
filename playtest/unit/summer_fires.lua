package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function GetTime() return 0 end
local function yes() return true end
local function no() return false end
local function v3(x,y,z)
    return {x=x,y=y,z=z,Get=function()return x,y,z end,DistSq=function(_,q)return (q.x-x)^2+(q.z-z)^2 end}
end
Vector3=v3
TUNING={FIRE_DETECTOR_RANGE=15,LUNARTHRALL_PLANT_RANGE=12,LUNARTHRALL_PLANT_VINE_ATTACK_RANGE=4}
local origin=v3(0,0,0)
local robot={GetPosition=function()return origin end}
local shade=require("wicker_brightshade")
local hooks={}
shade.Register(function(name,cb)hooks[name]=cb end)
TheWorld={ismastersim=true}
local function plant(prefab,tag,x)
    local ent={IsValid=yes,IsInLimbo=no,components={},HasTag=function(_,t)return t==tag end,
        GetPosition=function()return v3(x,0,0) end,ListenForEvent=function(self,_,fn)self.remove=fn end}
    hooks[prefab](ent)
    return ent
end
local root=plant("lunarthrall_plant","lunarthrall_plant",20)
assert(not shade.Near(origin) and not shade.ClearLeg(robot,v3(40,0,0)))
assert(shade.Near(v3(7,0,0))==root and shade.ClearLeg(robot,v3(0,0,8)))
root.remove();local vine=plant("lunarthrall_plant_vine_end","lunarthrall_plant_end",5)
assert(shade.Near(origin)==vine);vine.remove();assert(shade.ClearLeg(robot,v3(40,0,0)))
local F=require("wicker_flingomatic")
local existing={}
TheSim={FindEntities=function()return existing end}
TheWorld={state={issummer=true,isday=true,temperature=90,wetness=0},components={},HasTag=no,Map={CanDeployRecipeAtPoint=yes,IsPointNearHole=no}}
local recipe={name="firesuppressor"}
function GetValidRecipe(n) assert(n==recipe.name);return recipe end
ACTIONS={TURNON={}}
local h={actor=robot,available=yes}
local fuel={n=.1,GetPercent=function(c)return c.n end,IsEmpty=function(c)return c.n<=0 end}
local machine={IsOn=function(m)return m.on end,CanInteract=yes}
local inst={prefab="firesuppressor",components={fueled=fuel,machine=machine},IsValid=yes,HasTag=no,HasOneOfTags=no,GetPosition=function()return origin end}
local function refuel(_,v,stores,_,needed,inspect)
    assert(v==inst and stores)
    if inspect then return true end
    if needed() then fuel.n=.6;return true end
end
local p=F.Plan(h,origin,refuel)
assert(not p,"do not build a missing flinger")
assert(not F.Work(h,origin,{kind="build",recipe=recipe},refuel))
existing={inst}
function h:action(v,action,_,valid,settled)
    assert(v==inst and action==ACTIONS.TURNON and valid());machine.on=true;return settled()
end
assert(F.Work(h,origin,F.Plan(h,origin,refuel),refuel) and machine.on)
p=F.Plan(h,origin,refuel);assert(p.kind=="fuel" and F.Work(h,origin,p,refuel) and fuel.n==.6)
assert(not F.Plan(h,origin,refuel));fuel.n=0
p=F.Plan(h,origin,refuel);TheWorld.state.issummer=false
assert(not F.Work(h,origin,p,refuel) and fuel.n==0)
do
    local w=TheWorld.state
    w.isspring,w.remainingdaysinseason=true,1
    local heat=48
    robot.components={temperature={GetCurrent=function() return heat end}}
    machine.on=false
    local row=F.Plan(h,origin,refuel,{})
    assert(row and row.kind=="fuel" and row.urgent and not F.Urgent(h,origin),"prepare the empty tank before chores without a fire alarm")
    assert(not F.Plan(h,origin,refuel,{},true).urgent,"a meal is already urgent")
    heat=9
    assert(not F.Plan(h,origin,refuel,{}),"keep fuel and warmth for the cold first")
    heat=48
    w.isday,w.isdusk=false,true
    local dark=require("wicker_dark")
    dark.WorkAccess=function(a,v,_,_,check,house)
        assert(a==robot and v==inst and check and house==h)
        return false
    end
    assert(not F.Plan(h,origin,refuel,{}),"a dark outward leg without a lamp blocks the visit")
    dark.WorkAccess=function()return false,{} end
    assert(not F.Plan(h,origin,refuel,{}).urgent,"do not outrank evening light")
    local at=inst.GetPosition
    inst.GetPosition=function()return v3(23,0,0) end
    local options={}
    assert(not F.Plan(h,origin,refuel,options,false,true) and #options==0,
        "do not leave the inaccessible tank in the maintenance candidates")
    dark.WorkAccess=yes
    assert(F.Plan(h,origin,refuel,{},false,true),"a covered route can still supply the machine")
    inst.GetPosition=at
    dark.WorkAccess=yes
    w.isday,w.isdusk,w.remainingdaysinseason=true,nil,2
    assert(not F.Plan(h,origin,refuel,{}),"no early spring fuel waste")
    w.isspring,w.remainingdaysinseason,robot.components=nil,nil,nil
end
do
    local storms={GetMoonstormNodes=function()return {1} end,IsPointInMoonstorm=yes}
    TheWorld.net={components={moonstorms=storms}}
    robot.components={}
    machine.on=false
    assert(not F.Plan(h,origin,refuel),"no infested plants in the storm")
    TheWorld.ismastersim=true
    local plantInYard=plant("lunarthrall_plant","lunarthrall_plant",20)
    p=F.Plan(h,origin,refuel)
    assert(p and p.kind=="fuel" and F.Urgent(h,origin),"dry machine before moonstorm sparks")
    storms.IsPointInMoonstorm=no
    assert(not F.Work(h,origin,p,refuel) and fuel.n==0,"storm moved away before refueling")
    storms.IsPointInMoonstorm=yes
    fuel.n=.6
    p=F.Plan(h,origin,refuel)
    assert(p and p.kind=="on" and F.Work(h,origin,p,refuel),"start a fueled machine before the first fire")
    plantInYard.remove()
    h.stormWatch=nil
    TheWorld.net=nil
    fuel.n=0
end
-- In autumn too, the machine that holds off a fire is filled while it runs.
do
    local find=TheSim.FindEntities
    local flame={components={burnable={IsBurning=yes,IsSmoldering=no}}}
    TheSim.FindEntities=function(_,_,_,_,_,must) return must and existing or {flame} end
    robot.components={}
    machine.on,fuel.n=true,.1
    p=F.Plan(h,origin,refuel)
    assert(p and p.kind=="fuel","a running machine beside a fire is filled in autumn")
    TheSim.FindEntities=function(_,_,_,_,_,must) return must and existing or {} end
    assert(not F.Plan(h,origin,refuel),"nothing burns: no autumn fuel")
    TheSim.FindEntities,robot.components=find,nil
end
TheWorld.state.issummer=true
TUNING.FIRE_DETECTOR_RANGE=15
ACTIONS.TURNOFF={}
local pit={prefab="coldfirepit",IsValid=yes,GetPosition=function()return origin end,components={burnable={IsBurning=yes}}}
local burningCrop={components={burnable={IsBurning=yes}}}
local fires={pit}
TheSim.FindEntities=function(_,x,y,z,radius,must) return must and existing or fires end
h.summerPit=pit
robot.IsNear=yes
robot.components={temperature={GetCurrent=function() return 71 end}}
inst.IsNear=yes
inst.GetPosition=pit.GetPosition
inst.components.firedetector={IsEmergency=no,range=15}
machine.on,fuel.n=true,1
TheWorld.state.isday,TheWorld.state.temperature=true,90
assert(F.Suppresses(pit) and not F.PauseForPit(h,pit,true),"keep protection while wildfires can start")
TheWorld.state.temperature=76
assert(F.Suppresses(pit) and not F.PauseForPit(h,pit,true),"do not switch off inside the startup window")
machine.on=false
local startup=F.Plan(h,origin,refuel,{})
assert(startup and startup.kind=="on" and startup.urgent,"restart before the next trip or fight")
machine.on=true
TheWorld.state.temperature=70
assert(not F.Suppresses(pit),"a mild day still allows standby")
inst.components.firedetector.IsEmergency=yes
assert(F.Suppresses(pit) and not F.PauseForPit(h,pit,true),"an emergency machine cannot be stopped")
inst.components.firedetector.IsEmergency=no
function h:action(target,action,_,valid,settled)
    assert(target==inst and action==ACTIONS.TURNOFF and valid())
    machine.on=false
    return settled()
end
do
    local dark=require("wicker_dark")
    local worn,other,action=dark.WornLightSeconds,dark.OtherFixedLight,h.action
    TheWorld.state.isnight=true
    local seconds=0
    dark.WornLightSeconds=function() return seconds end
    dark.OtherFixedLight=function(_,except) assert(except==inst) return false end
    assert(not F.PauseForPit(h,pit,true,true) and not F.PauseForPit(h,pit,false,true) and machine.on)
    seconds=68
    local net,day,kind=TheWorld.net,TheWorld.state.isday,pit.prefab
    TheWorld.state.isday=false
    pit.prefab="firepit"
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase) assert(phase=="day");return 118 end}}}
    assert(F.PauseForPit(h,pit,true,true),"a torch with 68 seconds cannot cover 118 seconds to dawn")
    seconds=130
    assert(not F.PauseForPit(h,pit,true,true),"do not switch off a machine for redundant light")
    TheWorld.net,TheWorld.state.isday,pit.prefab=net,day,kind
    seconds=15
    assert(F.PauseForPit(h,pit,true,true))
    function h:action(_,_,_,valid)
        seconds=0
        assert(not valid(),"lamp ran out en route")
        return false
    end
    assert(not F.PauseForPit(h,pit,false,true) and machine.on and seconds==0)
    dark.OtherFixedLight=yes
    assert(F.PauseForPit(h,pit,true,true))
    dark.WornLightSeconds,dark.OtherFixedLight,h.action=worn,other,action
    TheWorld.state.isnight=nil
end
assert(F.PauseForPit(h,pit,true) and machine.on)
assert(F.CanFuel(h,pit) and machine.on,"legal standby remains plannable and has no side effects")
assert(F.PauseForPit(h,pit,false) and not machine.on and not F.Plan(h,origin,refuel))
fires={pit,burningCrop}
assert(F.Plan(h,origin,refuel).kind=="on","resume protecting a burning crop even during cooling")
machine.on=true
assert(not F.PauseForPit(h,pit,false),"leave the flinger active near a burning crop")
-- No wildfire starts at night, in rain or on a mild day: the machine rests.
fires,machine.on,fuel.n={},true,1
TheWorld.state.isday=false
p=F.Plan(h,origin,refuel);assert(p.kind=="off" and F.Work(h,origin,p,refuel) and not machine.on)
assert(not F.Plan(h,origin,refuel),"stays off at night")
TheWorld.state.isday,TheWorld.state.temperature=true,72
assert(not F.Plan(h,origin,refuel),"still too cool to start")
machine.on=true;assert(not F.Plan(h,origin,refuel),"no toggling near the threshold")
machine.on=false;TheWorld.state.temperature=80
h.summerPit=nil
assert(F.Plan(h,origin,refuel).kind=="on","on again before anything can ignite")
TheWorld.state.isday=false;TheWorld.components.hounded={GetWarning=yes,GetAttacking=no}
assert(F.Plan(h,origin,refuel).kind=="on","fire hounds are coming")
h.summerPit=pit
assert(F.Plan(h,origin,refuel).kind=="on","the wave ends cooling standby")
machine.on=true
assert(not F.PauseForPit(h,pit,true) and not F.PauseForPit(h,pit,false) and machine.on,
    "cooling cannot switch protection off during a warning")
local wave=TheWorld.components.hounded
wave.GetTimeToAttack=function()return 55 end
assert(F.PauseForPit(h,pit,true),"time to cool before leaving for the shelter")
wave.GetTimeToAttack=function()return 20 end
assert(not F.PauseForPit(h,pit,true),"keep protection for the approaching pack")
assert(not F.CanFuel(h,pit),"a live detector protecting against hounds rules out a refuel trip")
do
    local position=robot.GetPosition
    h.summerPit=nil
    machine.on=false
    robot.components.locomotor={GetRunSpeed=function() return 6 end}
    robot.GetPosition=function()return v3(54,0,0) end
    TheWorld.components.wicker_survivor={retreat={shelterX=54,shelterZ=0}}
    wave.GetTimeToAttack=function()return 45 end
    local first=F.Plan(h,origin,refuel,{})
    assert(first and first.kind=="on","switch on with time to return")
    wave.GetTimeToAttack=function()return 16 end
    assert(not F.Plan(h,origin,refuel,{}),"do not run home for another switch just before release")
    assert(not F.Work(h,origin,first,refuel),"an old switch proposal is no longer safe")
    local owner=TheWorld.components.wicker_survivor
    owner._raidQuestions={hound={choice="solo"}}
    wave.GetWarning=no
    assert(not F.Plan(h,origin,refuel,{}),"the pack is still inbound after the last spawn")
    fires={burningCrop}
    assert(F.Plan(h,origin,refuel,{}).kind=="on","an actual fire is still an emergency")
    fires={}
    owner._raidQuestions=nil
    wave.GetWarning=yes
    robot.GetPosition=position
    h.summerPit=pit
    assert(F.Plan(h,origin,refuel,{}).kind=="on","a switch within reach still works")
    TheWorld.components.wicker_survivor=nil
    robot.components.locomotor=nil
    machine.on=true
    wave.GetTimeToAttack=function()return 20 end
end
machine.on=false
do local r={};local q=F.Plan(h,origin,refuel,r);assert(q.kind=="on" and q.urgent,"the switch before the shelter") end
do -- The last hound is sent; it still has to be killed.
    TheWorld.components.hounded={GetWarning=no,GetAttacking=no}
    h.summerPit=nil
    assert(F.Plan(h,origin,refuel).kind=="on","stragglers are on the way")
    F.PACK_HOLD=0;assert(not F.Plan(h,origin,refuel),"and then it rests");F.PACK_HOLD=150
end
TheWorld.components.hounded=nil;fires={burningCrop}
assert(F.Plan(h,origin,refuel).kind=="on","something is already burning")
local rows={}
p=F.Plan(h,origin,refuel,rows);assert(p.kind=="on" and p.urgent and F.Urgent(h,origin),"off beside a fire: before meals")
machine.on=true;assert(not F.Urgent(h,origin))
fires={};TheWorld.state.isday=true;fuel.n=.2
assert(not F.Urgent(h,origin));fuel.n=0
rows={};p=F.Plan(h,origin,refuel,rows);assert(p.kind=="fuel" and p.urgent,"dry in the fire season")
do
    local w=TheWorld.state
    local net=TheWorld.net
    TUNING.SEG_TIME,TUNING.TOTAL_DAY_TIME=30,480
    do
        local old=TheWorld.components.hounded
        local wave={GetWarning=yes,GetAttacking=no,GetTimeToAttack=function() return 50 end}
        fuel.n,fuel.maxfuel=253/2400,2400
        local ordinary=F.Plan(h,origin,refuel,{})
        assert(ordinary.urgent)
        TheWorld.components.hounded=wave
        assert(not F.Urgent(h,origin) and not F.Plan(h,origin,refuel,{}),"keep a running machine through the watch")
        assert(not F.Work(h,origin,ordinary,refuel),"recheck a daytime withdrawal when the warning starts")
        fuel.rate=2
        assert(F.Plan(h,origin,refuel,{}).urgent,"effective burn rate no longer covers the warning")
        fuel.rate=nil
        fires={burningCrop}
        assert(F.Plan(h,origin,refuel,{}).urgent,"a live fire still requires coverage")
        fires={}
        wave.GetWarning,wave.GetAttacking=no,yes
        fuel.n=80/2400
        assert(F.Plan(h,origin,refuel,{}).urgent,"do not wait to run dry during the pack")
        fuel.n=253/2400
        assert(not F.Plan(h,origin,refuel,{}),"a sustained tank does not recall her between bites")
        TheWorld.components.hounded=old
        assert(F.Plan(h,origin,refuel,{}).urgent,"resume daytime reserve after the pack")
        fuel.maxfuel=nil
    end
    fuel.n=127/2400
    assert(F.Plan(h,origin,refuel,{},true).urgent,"use the daytime reserve before a long fight")
    do
        local hand=F.ByHand
        local smoke={kind="douse",closeSmoke=false}
        F.ByHand=function()return smoke end
        h.flingerLoad,h.held={name="spoiled_food",fire=inst},yes
        fires={burningCrop,burningCrop}
        fuel.n,fuel.maxfuel=40/2400,2400
        assert(F.Plan(h,origin,yes,{}).kind=="fuel","keep coverage through a spreading perimeter fire")
        assert(F.Plan(h,origin,no,{})==smoke,"no errand to storage during a blaze")
        smoke.closeSmoke=true
        assert(F.Plan(h,origin,yes,{})==smoke,"save nearby smoke first")
        F.ByHand,fires,h.flingerLoad,h.held=hand,{},nil,nil
        fuel.n,fuel.maxfuel=127/2400,nil
    end
    assert(not F.Plan(h,origin,no,{},true),"no trip without a usable fuel source")
    fuel.n=F.RESERVE
    assert(not F.Plan(h,origin,refuel,{},true),"release at the reserve")
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase) assert(phase=="day");return 148 end}}}
    w.isday,w.isdusk=false,true
    fuel.n,fuel.maxfuel=133/2400,2400
    local top=F.Plan(h,origin,refuel,{})
    assert(top.kind=="fuel" and top.urgent,"an active unit cannot last through dusk and night")
    local lower={n=88/2400,maxfuel=2400,GetPercent=fuel.GetPercent,IsEmpty=fuel.IsEmpty}
    existing[2]=setmetatable({components={fueled=lower,machine=machine}},{__index=inst})
    local choices={}
    assert(F.Plan(h,origin,yes,choices).target==existing[2] and #choices==1,"first to run dry before the nearest")
    existing[2].GetPosition=function()return v3(15,0,0) end
    assert(F.Plan(h,origin,yes,{}).target==inst,"finish nearby tank before another walk")
    lower.n=49/2400
    assert(F.Plan(h,origin,yes,{}).target==existing[2],"switch when the remote tank is about to stop")
    lower.n=163/2400
    assert(F.Plan(h,origin,yes,{}).target==inst,"select again after an actual charge")
    existing[2]=nil
    machine.on=false
    assert(not F.Work(h,origin,top,refuel) and not F.Plan(h,origin,refuel),"no wake-up from standby")
    machine.on=true
    fuel.n=180/2400
    assert(not F.Work(h,origin,top,refuel) and not F.Urgent(h,origin),"already lasts through the first trip")
    fuel.n=133/2400
    assert(F.Work(h,origin,top,refuel))
    w.isday,w.isdusk=true,nil
    TheWorld.net=net
    fuel.n,fuel.maxfuel=0,nil
end
-- The last day of spring: the hearth comes before the machine.
TheWorld.state.issummer,TheWorld.state.isspring,TheWorld.state.remainingdaysinseason=false,true,1
local stock,body={log=2,cutgrass=10},30
robot.components={temperature={GetCurrent=function() return body end}}
function h:counts() return stock end
rows={};p=F.Plan(h,origin,refuel,rows);assert(not p,"a home short of firewood keeps it for the pit")
stock={log=30};rows={};p=F.Plan(h,origin,refuel,rows);assert(p and p.kind=="fuel","enough for both")
body=7;assert(not F.Work(h,origin,p,refuel) and fuel.n==0,"freezing: the pit first")
robot.components=nil;h.counts=nil
TheWorld.state.issummer,TheWorld.state.isspring=true,nil
fuel.n=1
-- A spring thunderstorm at dusk. The machine's first snowball emptied the full
-- hearth, and she froze (E05).
do
    local w=TheWorld.state
    w.issummer,w.isspring,w.remainingdaysinseason,w.isday,w.isdusk,w.israining=false,true,1,false,true,true
    robot.components={temperature={GetCurrent=function() return 56 end}}
    machine.on,fuel.n=false,.2
    local hearth={prefab="firepit",IsValid=yes,components={burnable={IsBurning=yes}}}
    local flames,all={},TheSim.FindEntities
    TheSim.FindEntities=function(_,_,_,_,_,must)
        if must and must[1]=="hasemergencymode" then return {inst} end
        if must and must[1]=="campfire" then return {hearth} end
        return flames
    end
    local function flame() return {IsValid=yes,HasTag=no,components={burnable={IsBurning=yes,IsSmoldering=no}}} end
    assert(not F.Plan(h,origin,refuel),"neither fuelled nor started beside a burning hearth")
    flames={flame()}
    assert(not F.Plan(h,origin,refuel),"one bush lit by lightning in the rain")
    flames={flame(),flame(),flame()}
    assert(F.Plan(h,origin,refuel),"a real blaze is worth the hearth")
    flames={};machine.on=true;w.isdusk,w.isnight=false,true
    local Dark=require("wicker_dark")
    local worn,other=Dark.WornLightSeconds,Dark.OtherFixedLight
    Dark.WornLightSeconds,Dark.OtherFixedLight=function() return 0 end,no
    assert(not F.Plan(h,origin,refuel),"a distant hearth cannot replace the glow here")
    Dark.OtherFixedLight=yes
    assert(F.Plan(h,origin,refuel).kind=="off","off again at night while the hearth still burns")
    hearth.components.burnable.IsBurning=no
    assert(not F.Plan(h,origin,refuel),"with the hearth out she stands by its glow")
    -- Dry winter dusk, a corpse burning among the pots: the season is no excuse.
    w.isspring,w.iswinter,w.isdusk,w.isnight,w.israining,w.remainingdaysinseason=false,true,true,false,false,9
    machine.on,fuel.n,h.stormWatch=false,1,nil
    hearth.components.burnable.IsBurning=yes
    flames={flame()}
    assert(not F.Urgent(h,origin) and not F.Plan(h,origin,refuel),"the hearth outlives a single flame")
    flames={flame(),flame(),flame()}
    assert(F.Urgent(h,origin) and F.Plan(h,origin,refuel).kind=="on","three things alight in winter wake the machine")
    fuel.n=0
    assert(not F.Urgent(h,origin),"an empty one is no alarm")
    fuel.n,w.iswinter=1,nil
    Dark.WornLightSeconds,Dark.OtherFixedLight=worn,other
    TheSim.FindEntities=all
    w.issummer,w.isspring,w.remainingdaysinseason,w.isday,w.isnight,w.israining=true,nil,nil,true,nil,nil
    robot.components=nil
end
-- SV1 love-lxx day 458: one fire hound about the yard in spring, no pack due.
do
    local w,find=TheWorld.state,TheSim.FindEntities
    local hearth=TheWorld.components.wicker_hearth
    local hound={prefab="firehound",IsValid=yes,HasTag=no,GetPosition=function() return origin end,components={health={IsDead=no}}}
    TheSim.FindEntities=function(_,_,_,_,_,must)
        if must and must[1]=="hasemergencymode" then return {inst} end
        if must and must[1]=="hound" then return hound and {hound} or {} end
        return {}
    end
    TheWorld.components.wicker_hearth={GetHome=function() return origin end}
    w.issummer,w.isspring,w.remainingdaysinseason,w.isday=false,true,12,true
    machine.on,fuel.n,h.stormWatch=false,1,nil
    robot.components={temperature={GetCurrent=function() return 40 end}}
    local clock,time=GetTime,1e6
    GetTime=function() return time end
    assert(F.Plan(h,origin,refuel).kind=="on","on while the hound lives")
    -- SV1 spring day 251: three idle ones in the grove, and she froze by the pit.
    local function again() time=time+F.HOUND_HOLD+3 end
    local far=setmetatable({DistSq=function() return 34^2 end},{__index=origin})
    local at=origin
    hound.GetPosition=function() return at end
    at=far;again();assert(not F.Plan(h,origin,refuel),"an idle one in the grove is no alarm")
    hound.components.combat={target={}};again();assert(F.Plan(h,origin,refuel).kind=="on","one in a fight is")
    w.israining=true;again();assert(not F.Plan(h,origin,refuel),"nothing burns in the rain")
    w.israining,hound.components.combat,at=nil,nil,origin;again()
    assert(F.Plan(h,origin,refuel).kind=="on")
    w.isspring,w.iswinter=false,true
    assert(not F.Plan(h,origin,refuel),"in winter the pit comes first")
    w.isspring,w.iswinter,hound=true,false,nil
    time=time+F.HOUND_HOLD+3
    assert(not F.Plan(h,origin,refuel),"and rests once it is gone")
    GetTime,TheSim.FindEntities,TheWorld.components.wicker_hearth=clock,find,hearth
    w.issummer,w.isspring,w.remainingdaysinseason,h.stormWatch=true,nil,nil,nil
    robot.components=nil
end
print("PASS mature Brightshade and vine avoidance, single summer machine, turn on, refuel and season recheck")
