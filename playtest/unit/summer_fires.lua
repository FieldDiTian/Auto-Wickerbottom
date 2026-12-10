package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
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
local planable=true
local placing
package.loaded.wicker_knowledge={PlanPlacement=function()return planable end,
    Place=function(_,_,point,needed) placing=needed;return needed() end}
package.loaded.wicker_foraging={SafePoint=yes}
local F=require("wicker_flingomatic")
local existing={}
TheSim={FindEntities=function()return existing end}
TheWorld={state={issummer=true},HasTag=no,Map={CanDeployRecipeAtPoint=yes,IsPointNearHole=no}}
local recipe={name="firesuppressor"}
function GetValidRecipe(n) assert(n==recipe.name);return recipe end
ACTIONS={TURNON={}}
local h={actor=robot,available=yes}
local fuel={n=.1,GetPercent=function(c)return c.n end,IsEmpty=function(c)return c.n<=0 end}
local machine={IsOn=function(m)return m.on end,CanInteract=yes}
local inst={prefab="firesuppressor",components={fueled=fuel,machine=machine},IsValid=yes,HasOneOfTags=no}
local function refuel(_,v,stores,_,needed,inspect)
    assert(v==inst and stores)
    if inspect then return true end
    if needed() then fuel.n=.6;return true end
end
local p=F.Plan(h,origin,refuel)
assert(p.kind=="build" and F.Work(h,origin,p,refuel))
planable=false;assert(not F.Plan(h,origin,refuel))
existing={inst};assert(not placing(),"a teammate's new machine cancels placement")
function h:action(v,action,_,valid,settled)
    assert(v==inst and action==ACTIONS.TURNON and valid());machine.on=true;return settled()
end
assert(F.Work(h,origin,F.Plan(h,origin,refuel),refuel) and machine.on)
p=F.Plan(h,origin,refuel);assert(p.kind=="fuel" and F.Work(h,origin,p,refuel) and fuel.n==.6)
assert(not F.Plan(h,origin,refuel));fuel.n=0
p=F.Plan(h,origin,refuel);TheWorld.state.issummer=false
assert(not F.Work(h,origin,p,refuel) and fuel.n==0)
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
print("PASS mature Brightshade and vine avoidance, single summer machine, turn on, refuel and season recheck")
