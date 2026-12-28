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
local inst={prefab="firesuppressor",components={fueled=fuel,machine=machine},IsValid=yes,HasOneOfTags=no,GetPosition=function()return origin end}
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
function h:action(target,action,_,valid,settled)
    assert(target==inst and action==ACTIONS.TURNOFF and valid())
    machine.on=false
    return settled()
end
assert(F.PauseForPit(h,pit,true) and machine.on)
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
do local r={};local q=F.Plan(h,origin,refuel,r);assert(q.kind=="on" and q.urgent,"the switch before the shelter") end
do -- The last hound is sent; it still has to be killed.
    TheWorld.components.hounded={GetWarning=no,GetAttacking=no}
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
    local Dark=require("wicker_dark");local ambient=Dark.AmbientLit;Dark.AmbientLit=yes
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
    TheSim.FindEntities,Dark.AmbientLit=all,ambient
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
