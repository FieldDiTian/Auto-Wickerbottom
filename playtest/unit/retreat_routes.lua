package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p) return p.x,0,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt(p:DistSq(q)) end}
end
local tick=0
function GetTime() return tick end
function Class(init)
    local c={}; c.__index=c
    return setmetatable(c,{__call=function(_,...) local x=setmetatable({},c); init(x,...); return x end})
end
TUNING={TOTAL_DAY_TIME=480,HOUND_TARGET_DIST=20}
ACTIONS={WALKTO={}}
function BufferedAction(actor,target,action,item,point) return {action=action,point=point} end
local preparations=0
package.loaded.wicker_village_gear={Prepare=function(_,intent,needed)
    assert(intent.kind=="hound" and intent.shelter and needed())
    preparations=preparations+1
    return false
end}
local K=require("wicker_retreat")
local Model=require("components/wicker_experience")
local model=Model()
model:SetLearning(true)
local warning,attacking,blocked=true,false,false
local hounds={GetWarning=function() return warning end,GetAttacking=function() return attacking end,
    GetTimeToAttack=function() return 25 end}
TheWorld={components={wicker_survivor={},wicker_experience=model,hounded=hounds},state={cycles=1,time=0,isnight=false},
    Map={IsPassableAtPoint=function() return true end,IsPointNearHole=function() return false end},
    Pathfinder={IsClear=function() return not blocked end}}
local home=Vector3(0,0,0)
local here=home
EQUIPSLOTS={HANDS="hands"}
local actor={components={locomotor={GetRunSpeed=function() return 6 end},inventory={equipslots={},GetEquippedItem=function() end,FindItems=function() return {} end}},GetPosition=function() return here end}
function actor:HasTag() return false end
local function ent(x,z,prefab,tags,c)
    return {prefab=prefab,components=c or {},IsValid=function() return true end,
        HasTag=function(_,tag) return tags[tag] end,GetPosition=function() return Vector3(x,0,z) end}
end
local trap=ent(18,0,"trap_teeth",{trap=true},{mine={alignment="player"}})
local assets={trap}
TheSim={FindEntities=function() return assets end,GetLightAtPoint=function() return TheWorld.state.isnight and 0 or .8 end}
local action
local h={actor=actor,submit=function(a) action=a end}
local function plan() return K.Observe(h,{home=home}) end
local function advance(dt)
    tick=tick+dt
    TheWorld.state.time=tick/TUNING.TOTAL_DAY_TIME
end
assert(plan().id=="hound_shelter")
assert(K.Work(h,plan()) and action.point:DistSq(trap:GetPosition())<25)
assert(preparations==1)
local first=action.wickerRetreat.key
advance(4)
here=action.point
K.Result(h,action,true,"observed arrival")
K.Result(h,action,true,"duplicate")
assert(model.models[first].seconds.n==1 and model:Predict(first,"seconds",100)==4)
local moved,reason,_,signal=K.Work(h,plan())
assert(not moved and signal=="retreat" and reason:find("staging"))
warning,attacking=false,true
assert(plan().id=="hound_shelter")
local beforeWave=preparations
K.Work(h,plan())
assert(preparations==beforeWave)
attacking=false
assert(plan().hold)
advance(9)
assert(plan().id=="retreat_recover")
local saved=TheWorld.components.wicker_survivor.retreat
local newModel=Model(); newModel:OnLoad(model:OnSave()); TheWorld.components.wicker_experience=newModel
TheWorld.components.wicker_survivor={retreat=saved}
assert(K.Work(h,plan()) and action.point:Dist(home)<here:Dist(home))
local failedKey=action.wickerRetreat.key
advance(12)
K.Result(h,action,false,"timeout")
assert(newModel:Predict(failedKey,"failure",0)==1 and not newModel.models[failedKey].seconds)
assert(K.Work(h,plan()) and action.wickerRetreat.key~=failedKey)
local cancelled=action
cancelled.wickerCancelled=true
K.Result(h,cancelled,false,"timeout")
assert(not newModel.models[cancelled.wickerRetreat.key])
local mob=ent(here.x-2,here.z,"hound",{hostile=true},{combat={target=actor}})
assets={trap,mob}
assert(K.Escape(h,mob,home))
assert(action.point:Dist(mob:GetPosition())>here:Dist(mob:GetPosition()))
local escape=action
blocked=true
assert(not action.validfn())
K.Result(h,escape,false,"timeout")
assert(not newModel.models[escape.wickerRetreat.key])
blocked=false
assets={trap}
TheWorld.state.isnight=true
local ok,why,_,watch=K.Work(h,{id="retreat_recover",home=home})
assert(not ok and watch=="retreat" and why:find("lit"))
local function lamp(on,fuel)
    return {prefab="lantern",components={machine={IsOn=function() return on end},
        fueled={IsEmpty=function() return fuel==0 end,currentfuel=fuel,rate=1,rate_modifiers={Get=function() return 1 end}}}}
end
actor.components.inventory.equipslots={lamp(false,40)}
assert(not K.Work(h,{id="retreat_recover",home=home}))
actor.components.inventory.equipslots={lamp(true,40)}
assert(K.Work(h,{id="retreat_recover",home=home}))
actor.components.inventory.equipslots={}
TheSim.GetLightAtPoint=function() return .8 end
assert(K.Work(h,{id="retreat_recover",home=home}))
TheWorld.state.isnight=false
advance(9)
for i=1,5 do
    local p=plan()
    if not p then break end
    assert(K.Work(h,p))
    advance(2)
    here=action.point
    K.Result(h,action,true)
end
assert(here:Dist(home)<=5 and not plan())
-- Burning buildings, other players and a training beefalo are poor staging
-- locations even when a tooth trap is available there.
here=home
assets={trap,ent(18,2,"beefalo",{beefalo=true}),ent(18,-2,"wilson",{player=true})}
warning=true
assert(K.Work(h,plan()) and action.point:Dist(assets[2]:GetPosition())>TUNING.HOUND_TARGET_DIST)
warning=false
TheWorld.components.wicker_survivor.retreat={}
assert(K.Observe(h,{}).hold)
advance(9)
assert(not K.Observe(h,{}) and not TheWorld.components.wicker_survivor.retreat)
here=Vector3(22,0,0)
TheWorld.components.wicker_survivor.retreat={}
assert(K.Observe(h,{home=home,foodUrgent=true}).hold)
advance(9)
assert(not K.Observe(h,{home=home,foodUrgent=true}) and TheWorld.components.wicker_survivor.retreat)
assert(plan().id=="retreat_recover","resume the walk home after eating")
h.stores={{IsValid=function() return true end,GetPosition=function() return Vector3(21,0,0) end}}
assert(not plan() and not TheWorld.components.wicker_survivor.retreat,
    "arrival at a home chest releases the survivor to eat, warm up or prepare for night")
h.stores=nil
here=home
assert(not plan())
-- A far combat lock used to reverse every return leg as soon as it entered
-- the 48-unit scan. Check both planning and the native action validator.
here=Vector3(42,0,0)
TheWorld.components.wicker_survivor.retreat={lastDanger=0}
local bird=ent(0,18,"bird_mutant",{hostile=true},{combat={target=actor}})
local guard=ent(0,-18,"pigguard",{hostile=true},{combat={target=actor}})
assets={bird,guard}
for i=1,6 do
    local p=plan()
    if not p then break end
    assert(not p.hold and K.Work(h,p) and action.wickerStep=="RETREAT_RETURN" and action.validfn())
    assert(action.point:Dist(home)<here:Dist(home))
    here=action.point
    advance(2)
    K.Result(h,action,true)
end
assert(here:Dist(home)<=5 and not plan())
here=Vector3(30,0,0)
TheWorld.components.wicker_survivor.retreat={lastDanger=0}
assets={ent(30,10,"pigguard",{hostile=true},{combat={target=actor}})}
assert(K.Work(h,plan()) and action.wickerStep=="RETREAT_ESCAPE","a fresh nearby pursuer is still dangerous")
advance(31)
assert(K.Work(h,plan()) and action.wickerStep=="RETREAT_RETURN" and action.validfn(),"a stalemate is not a new chase")
actor._wickerLastAttacker,actor._wickerHitTime=assets[1],tick
advance(1)
assert(not action.validfn(),"a fresh hit stops the return immediately")
-- The return has no long route. When it stops closing on home the episode
-- ends, so the ordinary trip home can take over (fresh trial 2026-12-18).
here=Vector3(90,0,0)
assets={}
TheWorld.components.wicker_survivor.retreat={lastDanger=0}
local function watch(seconds)
    local p
    for _=1,seconds/2 do advance(2);p=plan() end
    return p
end
advance(9)
local back=plan()
assert(back and back.id=="retreat_recover" and not back.hold,"the return is offered while it may progress")
assert(watch(K.RETURN_STALL-2),"a short pause keeps the return")
here=Vector3(90-K.RETURN_GAIN-1,0,0)
assert(watch(K.RETURN_STALL),"closing on home keeps the return")
assert(watch(K.RETURN_STALL)==nil and TheWorld.components.wicker_survivor.retreat==nil,"a stalled return lets go")
-- A gap in the observations (an order, an urgent meal) is not a stall.
TheWorld.components.wicker_survivor.retreat={lastDanger=0}
advance(9)
assert(plan())
advance(3*K.RETURN_STALL)
assert(plan(),"time away from the return does not count")
-- A fresh escape restarts the measure.
local st=TheWorld.components.wicker_survivor.retreat
st.lastDanger=(TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
assert(plan().hold and st.returnBest==nil)
here=home
assets={}
TheWorld.components.wicker_survivor.retreat=nil
-- A NOCLICK vine between the resident and her work is absent from the
-- normal combat search. Its registered prefab still supplies an escape vector.
local hooks={}
require("wicker_brightshade").Register(function(name,fn) hooks[name]=fn end)
TUNING.LUNARTHRALL_PLANT_VINE_ATTACK_RANGE=4
TheWorld.ismastersim=true
local vine=ent(here.x+2,here.z,"lunarthrall_plant_vine",{lunarthrall_plant_segment=true,NOCLICK=true})
vine.IsInLimbo=function() return false end
vine.ListenForEvent=function() end
hooks[vine.prefab](vine)
assets={}
assert(K.Escape(h,vine,home) and action.point:Dist(vine:GetPosition())>6)
print("PASS warning through wave release, shelter hold, attribution, reload, safe return, darkness and herd protection")
