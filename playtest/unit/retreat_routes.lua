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
TUNING={TOTAL_DAY_TIME=480,HOUND_TARGET_DIST=20,SEG_TIME=30,NIGHT_SEGS_DEFAULT=2,DUSK_SEGS_DEFAULT=4,DAY_SEGS_DEFAULT=10}
ACTIONS={WALKTO={}}
function BufferedAction(actor,target,action,item,point) return {action=action,point=point} end
local preparations=0
package.loaded.wicker_medicine={PackForRaid=function() return false end}
package.loaded.wicker_village_gear={RaidStock=function() return false end,Prepare=function(_,intent,needed)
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
do
    local foe={IsValid=function() return true end,GetPosition=function() return Vector3(-3,0,0) end}
    local leg={mode="escape",point=Vector3(6,0,0)}
    local act={wickerRetreat=leg,validfn=function() return true end}
    assert(K.Covers(actor,act,foe),"same escape gains distance from a second threat")
    leg.point=Vector3(-10,0,0)
    assert(not K.Covers(actor,act,foe),"do not cross an enemy even if the endpoint is farther")
    leg.point=Vector3(6,0,0)
    act.validfn=function() return false end
    assert(not K.Covers(actor,act,foe),"an unsafe corridor must still interrupt")
    assert(not K.Covers(actor,{},foe),"an approach is not an escape")
end
function actor:IsInLight() return not TheWorld.state.isnight end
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
do
    local hazards=require("wicker_route_hazards")
    local original=hazards.Shadows
    local points={here,Vector3(3,0,0)}
    hazards.Shadows=function() return points end
    assert(K.Debris(h) and action.wickerStep=="RETREAT_DEBRIS")
    assert(here:Dist(action.point)>2 and here:Dist(action.point)<=4)
    assert(action.point:Dist(points[2])>2 and action.validfn())
    points[#points+1]=action.point
    advance(.5)
    assert(not action.validfn(),"a later impact can close a previously safe exit")
    points={}
    assert(not K.Debris(h),"resume the trip when shadows are gone")
    hazards.Shadows=original
    advance(-.5)
    action=nil
end
assert(plan().id=="hound_shelter")
assert(K.Work(h,plan()) and action.point:DistSq(trap:GetPosition())<25)
assert(preparations==1)
do -- SV1 spring day 248: at 7 degrees she went from the pit to the post and back.
    local Cold=require("wicker_wetcold")
    local work,survival,submitted=Cold.Work,package.loaded.wicker_survival,action
    local degrees=7
    package.loaded.wicker_survival={UseFuel=function() end,PackRaidTorch=function() return false end}
    actor.components.temperature={GetCurrent=function() return degrees end}
    local remaining=hounds.GetTimeToAttack
    assert(not K.HoundArmorDue(actor))
    hounds.GetTimeToAttack=function() return K.DRESS_TIME end
    assert(K.HoundArmorDue(actor),"the armor window includes its first instant")
    degrees=0
    assert(not K.HoundArmorDue(actor),"allow a coat when actually freezing before contact")
    attacking=true
    assert(K.HoundArmorDue(actor),"keep defense during a live attack")
    attacking,degrees,hounds.GetTimeToAttack=false,7,remaining
    Cold.Work=function() return false,"warming",1,"temperature","warming" end
    local function awaits() local _,why=K.Work(h,plan());return why=="awaiting the hounds beside the fire" end
    assert(awaits(),"cold, she awaits the hounds by the fire")
    degrees=30;assert(awaits(),"until she is warm enough for the fight")
    degrees=36;assert(not awaits() and not h.waveHeat)
    degrees=30;assert(not awaits(),"no turning back for a few degrees")
    degrees=7;h.waveHeat=nil
    Cold.Work=function() return false,"no fire" end
    assert(not awaits(),"without a fire the post stands")
    local before=here
    here=Vector3(98,0,0)
    local function fieldWait()
        local _,why=K.Work(h,plan())
        return why=="warming at the field post"
    end
    package.loaded.wicker_survival.GuardLight=function() return false end
    package.loaded.wicker_survival.FieldWarmth=function(_,anchor,raid,post)
        assert(anchor==home and not raid and post)
        return "continue"
    end
    Cold.Work=function() error("no home trip from a field watch") end
    degrees=11;assert(fieldWait())
    degrees=21;assert(fieldWait(),"one positive temperature sample cannot end the field hold")
    degrees=35;assert(not fieldWait() and not h.waveHeat)
    here=before
    Cold.Work,package.loaded.wicker_survival,action=work,survival,submitted
    actor.components.temperature,h.waveHeat=nil,nil
    preparations=1
end
local first=action.wickerRetreat.key
advance(4)
here=action.point
K.Result(h,action,true,"observed arrival")
K.Result(h,action,true,"duplicate")
assert(model.models[first].seconds.n==1 and model:Predict(first,"seconds",100)==4)
local moved,reason,_,signal=K.Work(h,plan())
assert(not moved and signal=="retreat" and reason:find("staging"))
do -- The trap field is clear, but a pack can spawn on the far side of a fence.
    local saved,prep,original=here,preparations,action
    local owner=TheWorld.components.wicker_survivor
    local post=owner.retreat
    owner.retreat={shelterX=here.x,shelterZ=here.z}
    local fence=ent(here.x-10,here.z,"fence",{wall=true,fence=true})
    assets={trap,fence}
    assert(K.Work(h,plan()) and action.wickerStep=="RETREAT_SHELTER")
    assert(action.point:Dist(fence:GetPosition())>=35 and action.validfn())
    local q=action.point
    assets[3]=ent(q.x,q.z+18,"wall_stone",{wall=true})
    advance(.5)
    assert(not action.validfn(),"a newly exposed approach invalidates the post")
    advance(-.5)
    assets={trap,ent(here.x-8,here.z,"fence",{wall=true,fence=true})}
    assert(K.Work(h,plan()) and action.wickerStep=="RETREAT_DEPART")
    assert(action.point:Dist(assets[2]:GetPosition())>8)
    here=action.point
    assert(K.Work(h,plan()) and action.point:Dist(assets[2]:GetPosition())>=35)
    here,preparations,action=saved,prep,original
    assets,owner.retreat={trap},post
end
do -- bare at the post with 25 s to go, and grass at home (E05)
    local response=require("wicker_raid_response")
    local old,dressed=response.Sidearm,nil
    response.Sidearm=function() return {kind="craft",name="armorgrass"},function() dressed=true;return true end end
    assert(K.Work(h,plan()) and dressed,"dress before the hounds arrive")
    local left=hounds.GetTimeToAttack
    hounds.GetTimeToAttack=function() return 5 end
    dressed=nil;K.Work(h,plan())
    assert(not dressed,"no longer with five seconds left")
    -- What is in the pack goes on her back in those last seconds.
    EQUIPSLOTS.BODY=EQUIPSLOTS.BODY or "body"
    local suit={prefab="armorgrass",components={equippable={equipslot=EQUIPSLOTS.BODY},armor={condition=200,absorb_percent=.6},
        inventoryitem={GetGrandOwner=function() return actor end}}}
    local inv,put=actor.components.inventory,h.inventoryAction
    local find,slots,on=inv.FindItems,inv.equipslots,nil
    inv.equipslots={};inv.FindItems=function(_,f) return f(suit) and {suit} or {} end
    h.inventoryAction=function(_,i,_,valid) assert(valid());on=i;return true end
    assert(K.Work(h,plan()) and on==suit,"the suit is worn when they come")
    on=nil;inv.equipslots={[EQUIPSLOTS.BODY]=suit};K.Work(h,plan());assert(not on,"once is enough")
    inv.FindItems,inv.equipslots,h.inventoryAction=find,slots,put
    hounds.GetTimeToAttack,response.Sidearm=left,old
end
do
    local response=require("wicker_raid_response")
    local dark=require("wicker_dark")
    local owner=TheWorld.components.wicker_survivor
    owner._raidQuestions={hound={choice="solo",id=123,actor=actor}}
    owner.actor=actor
    local saved,refuge=response.PostLight,dark.RefugeAt
    response.PostLight=function() return false,nil,45 end
    dark.RefugeAt=function(_,_,minimum) assert(minimum==45) end
    local acted,why=K.Work(h,plan())
    assert(not acted and why=="no sustained light at the hound post","dusk alone is not a refuge")
    -- A crowded compound can offer a first leg but no final post.
    local oldHere,open,oldAction=here,TheWorld.Map.IsPassableAtPoint,action
    here,action=home,nil
    TheWorld.Map.IsPassableAtPoint=function(_,x,_,z) return x*x+z*z<=13^2 end
    acted,why=K.Work(h,plan())
    assert(not acted and not action and why=="no sustained light at the hound post",
        "a partial departure must not bypass the post's light check")
    -- Twenty seconds by the fire with the makings in her pack, and no torch
    -- when the pack drove her out of its light (E05).
    local kit,packed=require("wicker_survival"),0
    local oldGuard=kit.GuardLight
    kit.GuardLight=function(_,_,_,watch) return watch.kind=="hound" and watch.event==123 end
    assert(K.Work(h,plan()) and not action,"check light before waiting on a blocked leg")
    kit.GuardLight=oldGuard
    local oldPack=kit.PackRaidTorch
    kit.PackRaidTorch=function(_,raid) assert(raid.warning);packed=packed+1;return true end
    TheWorld.state.isnight=true
    assert(K.Work(h,plan()) and packed==1 and not action,"a torch first, while there is time")
    kit.PackRaidTorch=function() return false end
    local before=response.Intercept
    response.Intercept=function(_,_,tendOnly) assert(tendOnly);return true end
    assert(K.Work(h,plan()) and not action,"service the current night light before abandoning an unlit route")
    response.Intercept,TheWorld.state.isnight=before,false
    kit.PackRaidTorch=function(_,raid) assert(raid.home==home and raid.kind=="hound") end
    response.PostLight=function() return true end
    assert(K.Work(h,plan()) and action.wickerRetreat.mode=="depart","a supplied first leg remains possible")
    -- One short exit remains before a turn in the path. Neither the
    -- main circle nor an overlapping plot may strand the watch here.
    local oldHearth=TheWorld.components.wicker_hearth
    TheWorld.state.isautumn=true
    TheWorld.Map.IsPassableAtPoint=function(_,x,_,z) return (x-here.x)^2+z^2<=5^2 end
    here,action=Vector3(38.56,0,0),nil
    assert(K.Work(h,plan()) and action.wickerRetreat.mode=="depart" and action.point.x>39,
        "accept the last fraction of a unit across the alarm boundary")
    TheWorld.components.wicker_hearth={areas={{x=24,z=0,r=16}}}
    here,action=Vector3(43,0,0),nil
    assert(K.Work(h,plan()) and action.wickerRetreat.mode=="depart" and action.point.x>here.x,
        "continue making progress out of a secondary plot")
    -- This aisle leads sideways first. Going straight is impossible,
    -- and no single legal first leg gains a whole unit of clearance.
    TheWorld.components.wicker_hearth.areas={{x=30,z=0,r=16}}
    here,action=Vector3(40,0,0),nil
    local clear=TheWorld.Pathfinder.IsClear
    TheWorld.Map.IsPassableAtPoint=open
    TheWorld.Pathfinder.IsClear=function(_,x,_,z,qx,_,qz)
        return (x-qx)^2+(z-qz)^2<=16 and (math.abs(z)>2 or math.abs(qx-x)<.01)
    end
    assert(K.Work(h,plan()) and action and action.wickerRetreat.mode=="depart" and math.abs(action.point.z)>2,
        "take a verified side leg to a safer point before the hounds arrive")
    TheWorld.Pathfinder.IsClear=clear
    TheWorld.state.isautumn,TheWorld.components.wicker_hearth=nil,oldHearth
    here,TheWorld.Map.IsPassableAtPoint,action=oldHere,open,oldAction
    assert(plan().choice=="solo" and plan().event==123,"the same watch owns deployment and post supplies")
    -- The field starts lit. Prove the actual departure, then let the
    -- clock pass the point where BUILD could still complete safely.
    local sur=require("wicker_survival")
    local oldWindow,oldBuilder,oldRecipe,oldCover=sur.NightWindow,actor.components.builder,GetValidRecipe,dark.CoveredLeg
    local remaining=9
    sur.NightWindow=function() return remaining,90 end
    TUNING.SEG_TIME=30
    TUNING.CAMPFIRE_FUEL_MAX,TUNING.CAMPFIRE_FUEL_START=270,135
    TheWorld.state.isdusk=true
    dark.CoveredLeg=function() return false end
    dark.RefugeAt=function() end
    response.PostLight=saved
    actor.components.builder={KnowsRecipe=function()return true end,IsBuildBuffered=function()return true end}
    GetValidRecipe=function(name) return {name=name} end
    here,action=home,nil
    assert(K.Work(h,plan()) and action and action.validfn(),"leave while the paid fire can still be placed")
    advance(1)
    remaining=1
    assert(not action.validfn(),"a delayed walk must not run out of light before placement")
    action=nil
    assert(not K.Work(h,plan()) and not action,"replan in light rather than starting the same unsafe walk")
    remaining=9
    assert(K.Work(h,plan()) and action,"resume departure once the route is covered again")
    here,action=oldHere,oldAction
    sur.NightWindow,actor.components.builder,GetValidRecipe,dark.CoveredLeg=oldWindow,oldBuilder,oldRecipe,oldCover
    TheWorld.state.isdusk=nil
    owner._raidQuestions=nil
    assert(not plan().event and not plan().choice,"do not retain the post when the event changes")
    response.PostLight,dark.RefugeAt=saved,refuge
end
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
do
    local origin=here
    here=Vector3(36,0,0)
    local ordinary=ent(36,-3,"hound",{hound=true,hostile=true},{combat={target=actor}})
    local fire=ent(36,-6,"firehound",{hound=true,hostile=true},{combat={target=actor}})
    assets={ordinary,fire}
    assert(K.Escape(h,ordinary,home))
    assert(action.point:Dist(home)>39,"a fire hound behind the current target also threatens the home")
    local savedTemp,day,summer=actor.components.temperature,TheWorld.state.isday,TheWorld.state.issummer
    TheWorld.state.isday,TheWorld.state.issummer=true,true
    actor.components.temperature={GetCurrent=function()return 65 end,overheattemp=70,rate=.33,delta=20}
    local pit=ent(55,0,"coldfire",{campfire=true},{burnable={IsBurning=function()return true end},
        fueled={currentfuel=50,rate=1,rate_modifiers={Get=function()return 1 end}}})
    assets={ordinary,pit}
    assert(K.Escape(h,ordinary,home) and action.point.x>here.x and action.point:Dist(ordinary:GetPosition())>3,
        "open a gap on the side of the burning cold fire")
    pit.components.fueled.currentfuel=1
    assert(K.Escape(h,ordinary,home) and action.point.x<=here.x,"ignore embers that expire on the way")
    pit.components.fueled.currentfuel=50
    pit.GetPosition=function() return home end
    assets={ordinary,fire,pit}
    assert(K.Escape(h,ordinary,home) and action.point:Dist(home)>39,"no lure through camp for cooling")
    actor.components.temperature,TheWorld.state.isday,TheWorld.state.issummer=savedTemp,day,summer
    here=origin
end
assets={trap}
TheWorld.state.isnight=true
local ok,why,_,watch=K.Work(h,{id="retreat_recover",home=home})
assert(not ok and watch=="retreat" and why:find("lit"))
local function lamp(on,fuel)
    local emitter={IsValid=function() return true end,IsAsleep=function() return false end,
        entity={GetParent=function() return actor end},
        Light={IsEnabled=function() return on end,GetRadius=function() return 3 end}}
    return {prefab="lantern",_light=emitter,components={machine={IsOn=function() return on end},
        equippable={IsEquipped=function() return true end},
        fueled={IsEmpty=function() return fuel==0 end,currentfuel=fuel,rate=1,rate_modifiers={Get=function() return 1 end}}}}
end
local previousLight=actor.IsInLight
actor.IsInLight=function()return true end
actor.components.inventory.equipslots={lamp(false,40)}
assert(not K.Work(h,{id="retreat_recover",home=home}))
actor.components.inventory.equipslots={lamp(true,40)}
actor.IsInLight=function()return false end
assert(not K.Work(h,{id="retreat_recover",home=home}),"a lit switch alone cannot prove coverage")
actor.IsInLight=function()return true end
assert(K.Work(h,{id="retreat_recover",home=home}))
do
    local dark=require("wicker_dark")
    local fixed,one,net,forecast=dark.FixedLightAt,dark.OneWay,TheWorld.net,dark.BrightNightForecast
    local remaining=72
    TheWorld.net={components={clock={GetTimeUntilPhase=function() return remaining end}}}
    dark.BrightNightForecast=function() return false end
    dark.FixedLightAt=function(_,_,minimum) return minimum and minimum<=144 end
    dark.OneWay=function(_,point,leaving)
        assert(point==home and leaving)
        return nil
    end
    actor.components.inventory.equipslots={lamp(true,17)}
    local moved,reason=K.Work(h,{id="retreat_recover",home=home})
    assert(not moved and reason:find("lasting light"),"keep the paid campfire")
    remaining=8
    assert(K.Work(h,{id="retreat_recover",home=home}),"dawn covers the rest")
    dark.FixedLightAt,dark.OneWay,TheWorld.net,dark.BrightNightForecast=fixed,one,net,forecast
end
actor.IsInLight=previousLight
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
do
    local P=require("wicker_pursuit")
    local watch,enemy={},ent(34,0,"leif",{hostile=true},{combat={target=actor}})
    local at=Vector3(34,0,0)
    enemy.GetPosition=function() return at end
    assert(P.Progress(actor,enemy,watch,4,0,0))
    here=Vector3(16,0,0)
    assert(not P.Progress(actor,enemy,watch,18,32,0))
    here=Vector3(30,0,0)
    assert(not P.Progress(actor,enemy,watch,4,33,0),"walking back to an idle enemy is not renewed pursuit")
    here=Vector3(16,0,0)
    at=Vector3(29,0,0)
    assert(P.Progress(actor,enemy,watch,13,34,0),"the pursuer closed five units after we broke away")
    here=Vector3(30,0,0)
end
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

-- A narrow, clear lane between the parent and an unengaged outer plant.
here=Vector3(100,0,0)
TheWorld.components.wicker_survivor={actor=actor}
TUNING.EYEPLANT_ATTACK_DIST,TUNING.EYEPLANT_STOPATTACK_DIST=2.5,4
function actor:GetPhysicsRadius() return .5 end
local biting=ent(101,0,"eyeplant",{hostile=true,eyeplant=true},{combat={target=actor}})
local edge=ent(96,3.45,"eyeplant",{hostile=true,eyeplant=true},{combat={}})
local parent=ent(96,-3.45,"lureplant",{hostile=true},{combat={}})
for _,v in ipairs({biting,edge,parent}) do v.entity={IsVisible=function() return true end} end
assets={biting,edge,parent}
TheWorld.Pathfinder.IsClear=function(_,x,_,z,u,_,w) return u<x and math.abs(w-z)<.1 end
advance(1)
assert(K.Escape(h,biting,home) and action.point.x<here.x,"the parent cannot close a safe lane")

-- Deerclops behind her, a six-unit pocket straight ahead and open country to
-- the side: the pocket gives the best distance and leaves no dodge.
do
    here=Vector3(200,0,0)
    local boss=ent(192,0,"deerclops",{epic=true,hostile=true},{combat={target=actor},health={IsDead=function() return false end}})
    boss.entity={IsVisible=function() return true end}
    assets={boss}
    TheWorld.Map.IsPassableAtPoint=function(_,x,_,z) return x<=201 or x<=208 and math.abs(z)<=2 end
    TheWorld.Pathfinder.IsClear=function() return true end
    advance(30)
    assert(K.Escape(h,boss,nil) and action.point.x<=201,"do not run into a pocket with a giant behind")
    TheWorld.Map.IsPassableAtPoint=function() return true end
    advance(30)
    assert(K.Escape(h,boss,nil) and action.point.x>203,"open ground straight ahead stays the first choice")
end
print("PASS a giant never chases her into a dead end")

-- Two warglets took 40 a bite from her on the run with a grass suit in the
-- pack (E05): what bites hard is met in armor, a frog is not.
do
    local inv=h.actor.components.inventory
    local suit={prefab="armorgrass",IsValid=function() return true end,components={armor={condition=100},
        inventoryitem={GetGrandOwner=function() return h.actor end},equippable={equipslot="body"}}}
    local Gear=require("wicker_combat_gear")
    local saved={inv.FindItems,inv.GetEquippedItem,h.inventoryAction,Gear.ArmorBySlot,package.loaded.wicker_combat_movement}
    inv.FindItems=function(_,fn) return fn(suit) and {suit} or {} end
    inv.GetEquippedItem=function() return nil end
    local step
    h.inventoryAction=function(_,item,_,valid,name) step=valid() and item==suit and name;return true end
    Gear.ArmorBySlot=function(_,_,list,raw) return #list>0 and {body={item=suit,n=raw*.6}} or {} end
    package.loaded.wicker_combat_movement={Snaps=function() return false end}
    here=Vector3(300,0,0)
    local dog=ent(306,0,"warglet",{hostile=true},{combat={target=actor,defaultdamage=40}})
    assert(K.Escape(h,dog,nil) and step=="BRACE_FOR_BITE","the suit goes on before she runs")
    step=nil;dog.components.combat.defaultdamage=10
    K.Escape(h,dog,nil)
    assert(not step,"a small bite is not worth the change")
    inv.FindItems,inv.GetEquippedItem,h.inventoryAction,Gear.ArmorBySlot,package.loaded.wicker_combat_movement=unpack(saved,1,5)
end
print("PASS armor goes on for hard bites on the run")
