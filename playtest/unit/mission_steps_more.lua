-- E11, second batch: the work, craft and travel steps. Format checks,
-- the cursor of a step whose rule is read on the other shard, planning,
-- the longer backoff of a journey, a stage that is carried out by going
-- to the shard that can read it, and the live skill handing a craft to
-- the builder and a journey to the cave expedition.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Steps=require("robot/steps")
local Mission=require("robot/mission")
local Data=require("robot/mission_steps")

---------------------------------------------------------------- Format
local field={"biome","cave",{"LightPlantField"},{}}
local staff={"inventory",{"yellowstaff"},1}
local travel={op="travel",shard="cave",done=field}
local craft={op="craft",product="yellowstaff",target={prefab={"ancient_altar"},shard="cave"},done=staff}
local work={op="work",action="MINE",target={prefab={"moon_altar_rock_glass"}},done={"discover",{"moon_altar_glass"},nil}}
assert(Steps.Validate({travel}) and Steps.Validate({craft}) and Steps.Validate({work}))
assert(Steps.Validate({{op="craft",product="spear",done={"inventory",{"spear"},1}}}),"a craft needs no station of its own")
local function faults(step)
    local ok,errors=Steps.Validate({step})
    assert(not ok and #errors>0)
    return table.concat(errors,"; ")
end
assert(faults({op="travel",done=field}):find("shard must be surface or cave"))
assert(faults({op="travel",shard="moon",done=field}):find("shard must be surface or cave"))
assert(faults({op="travel",shard="cave",target={prefab={"cave_entrance"}},done=field}):find("has no target"))
assert(faults({op="travel",shard="cave",done={"observation","k"}}):find("cannot be read"))
assert(faults({op="craft",target={prefab={"ancient_altar"}},done=staff}):find("product is required"))
assert(faults({op="craft",product="yellowstaff",target={prefab={}},done=staff}):find("target.prefab"))
assert(faults({op="craft",product="yellowstaff",item="log",done=staff}):find("carries no item"))
assert(faults({op="find",product="spear",target={prefab={"x"}},done=staff}):find("makes no product"))
assert(faults({op="find",shard="cave",target={prefab={"x"}},done=staff}):find("takes no shard"))
assert(faults({op="work",action="NET",target={prefab={"x"}},done=staff}):find("not wired"))
assert(faults({op="work",action="MINE",done=staff}):find("target.prefab"))

-- The shipped data of this batch.
assert(Data.celestial_C004[1].op=="travel" and Data.shadow_S004==Data.celestial_C004)
assert(Data.celestial_C007[1].product=="yellowstaff" and Data.shadow_S050==Data.celestial_C007)
assert(Data.celestial_C008[1].product=="greenstaff" and Data.shadow_S051==Data.celestial_C008)
assert(#Data.celestial_C025==3 and #Data.shadow_S015==3 and Data.shadow_S035[1].item=="atrium_key")
-- Sightings that can come in any order: each rule includes the earlier
-- ones, so seeing only the last piece does not skip the first two.
local function sees(set)
    return function(rule) return Mission.Rule(rule,{discovered=function(prefabs) return set[prefabs[1]]==true end}) end
end
assert(Steps.Current(Data.celestial_C025,sees({moon_altar_idol=true}))==1)
assert(Steps.Current(Data.celestial_C025,sees({moon_altar_glass=true,moon_altar_idol=true}))==2)
assert(Steps.Current(Data.celestial_C025,sees({moon_altar_glass=true,moon_altar_seed=true}))==3)
assert(Steps.Current(Data.celestial_C025,sees({moon_altar_glass=true,moon_altar_seed=true,moon_altar_idol=true}))==nil)
assert(Steps.Current(Data.shadow_S015,sees({sculpture_rookbody=true}))==1)
-- The watch list skips steps without a target.
local watched=Steps.Prefabs({travel,craft,work})
assert(watched.ancient_altar and watched.moon_altar_rock_glass and next(Steps.Prefabs({travel}))==nil)

---------------------------------------------------------------- Cursor
-- A journey's rule cannot be read from the other shard. That is not a
-- reason to stop: going there is how it gets read.
local function unknown() return nil end
local index,status=Steps.Current({travel},unknown)
assert(index==1 and status=="active")
index,status=Steps.Current({craft},unknown)
assert(index==1 and status=="unreadable","every other step still stops on an unreadable rule")
assert(select(2,Steps.Current({travel},function() return true end))=="complete")
-- Raw materials of a product join what the steps want owned.
local needs=Steps.Needs({travel,craft},1,function(product)
    return product=="yellowstaff" and {nightmarefuel=4,livinglog=2,yellowgem=2} or nil
end)
assert(needs.nightmarefuel==4 and needs.livinglog==2 and needs.yellowgem==2)
assert(next(Steps.Needs({travel,craft},1))==nil,"no recipe reader, no guess")

---------------------------------------------------------------- Backoff
local memory={}
local m=Steps.Fail(memory,"k","the cave trip came back without it",1000,Steps.TRIP_BACKOFF)
assert(m.wait==240 and Steps.Blocked(memory,"k",1239) and not Steps.Blocked(memory,"k",1240))
m=Steps.Fail(memory,"k","again",2000,Steps.TRIP_BACKOFF)
assert(m.wait==480)
for _=1,6 do m=Steps.Fail(memory,"k","again",3000,Steps.TRIP_BACKOFF) end
assert(m.wait==1920,"four days at most")
assert(Steps.Fail({},"k","x",0).wait==10,"an ordinary step keeps the short wait")

---------------------------------------------------------------- Planning
local function view(o)
    o=o or {}
    return {shard=o.shard or "surface",has=function() return 0 end,
        seen=function() return o.seen or {} end,places=function() return o.places or {} end,
        craftable=function() return o.craftable==true,o.why end,
        short=function() return o.short end}
end
local intent=Steps.Plan(travel,view())
assert(intent.kind=="trip" and intent.shard=="cave")
assert(Steps.Plan(travel,view({shard="cave"})).kind=="seek")
-- Craft: on the surface the cave station is out of reach.
assert(Steps.Plan(craft,view()).kind=="blocked")
local here={op="craft",product="yellowstaff",target={prefab={"ancient_altar"}},done=staff}
intent=Steps.Plan(here,view({craftable=true}))
assert(intent.kind=="craft" and intent.product=="yellowstaff")
intent=Steps.Plan(here,view({short={yellowgem=2,livinglog=1}}))
assert(intent.kind=="need" and intent.reason=="needs livinglog x1, yellowgem x2 to make yellowstaff")
-- Materials in hand: the station is found like any other target.
assert(Steps.Plan(here,view({short={}})).kind=="explore")
intent=Steps.Plan(here,view({short={},places={{x=50,z=0,distance=50}}}))
assert(intent.kind=="walk")
assert(Steps.Plan(here,view({short={},places={{x=2,z=0,distance=2}}})).kind=="forget")
local altar={prefab="ancient_altar"}
intent=Steps.Plan(here,view({short={},seen={{entity=altar,distance=12}}}))
assert(intent.kind=="approach" and intent.candidates[1].entity==altar)
intent=Steps.Plan(here,view({short={},seen={{entity=altar,distance=2}},why="no_recipe:yellowstaff"}))
assert(intent.kind=="blocked" and intent.reason:find("beside ancient_altar: no_recipe:yellowstaff"))
-- The player said no to this product: nothing is gathered or sought.
intent=Steps.Plan(here,view({short={yellowgem=2},why="craft_not_allowed:yellowstaff"}))
assert(intent.kind=="blocked" and intent.reason=="the player has not allowed crafting yellowstaff")
-- No station named: the stations at home are all there is.
intent=Steps.Plan({op="craft",product="spear",done={"inventory",{"spear"},1}},view({short={},why="needs a science machine"}))
assert(intent.kind=="blocked" and intent.reason:find("cannot be made here: needs a science machine"))
-- Work plans like any action on a target.
intent=Steps.Plan(work,view({seen={{entity={prefab="moon_altar_rock_glass"},distance=9}}}))
assert(intent.kind=="act" and intent.reason=="MINE moon_altar_rock_glass")
assert(Steps.Plan(work,view()).kind=="explore")

---------------------------------------------------------------- Stage
-- After the sinkhole is seen the next node's criterion lives in the
-- cave. The stage is unreadable from the surface, and is carried out
-- all the same because its step is the journey.
local celestial=Mission.Lines[1]
local nodes=Mission.Nodes(celestial)
local C003,C004=nodes.byID.celestial_C003,nodes.byID.celestial_C004
assert(C004.skill==Steps.SKILL and C004.steps==Data.celestial_C004)
local function surface(c)
    for _,node in ipairs(nodes) do
        if node.done==c then
            if node.index<=C003.index then return node.id=="celestial_C003" end
            if node.id=="celestial_C004" then return nil end
            return false
        end
    end
    if c.rule==field then return nil end
    return false
end
local stage=Mission.Stage(celestial,nodes,surface)
assert(stage.node=="celestial_C004" and stage.status=="unreadable")
Mission.Carry(nodes,stage,surface)
assert(stage.status=="active" and stage.travel=="cave" and stage.focus=="celestial_C004"
    and stage.skill==Steps.SKILL and stage.step==1 and type(stage.targets)=="table")
-- A node that is unreadable and has no journey stays blocked.
stage=Mission.Carry(nodes,{line="celestial",node="celestial_C011",status="unreadable"},surface)
assert(stage.status=="unreadable" and stage.focus==nil)
-- A craft stage raises the product's raw materials through the recipe.
local C007=nodes.byID.celestial_C007
local function cave(c)
    for _,node in ipairs(nodes) do
        if node.done==c then return node.index<C007.index end
    end
    return false
end
stage=Mission.Stage(celestial,nodes,cave)
assert(stage.node=="celestial_C007" and stage.status=="active")
Mission.Carry(nodes,stage,cave,function(product) return product=="yellowstaff" and {nightmarefuel=4,yellowgem=3} or nil end)
assert(stage.skill==Steps.SKILL and stage.targets.nightmarefuel==4 and stage.targets.yellowgem==3,
    "the larger of the handbook's count and the recipe's")

-- The round trip a journey asked for ranks with the mission source.
local Goals=require("robot/goals")
local Tasks=require("robot/tasks")
local origin=Goals.For({},"bulb_expedition",{draft={mission={node="celestial_C004"}}},"seek lightbulbs in the connected caves")
assert(origin.source=="mission" and origin.exit=="cave trip returned")
assert(Tasks.RankTier({id="bulb_expedition",tier=1,origin=origin})==Mission.TIER)
origin=Goals.For({},"bulb_expedition",{tripActive=true,draft=nil},"x")
assert(origin.source=="local","a trip under way is finished whatever started it")

---------------------------------------------------------------- Live skill
local clock=0
function GetTime() return clock end
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},{__add=function(a,b) return {x=a.x+b.x,y=0,z=a.z+b.z} end}) end
DEGREES=math.pi/180
TUNING={RESEARCH_MACHINE_DIST=4}
ACTIONS={MINE={id="MINE"},WALKTO={id="WALKTO"}}
local offsets=true
function FindWalkableOffset() return offsets and Vector3(1,0,0) or nil end
local recipes={yellowstaff={ingredients={{type="nightmarefuel",amount=4},{type="livinglog",amount=2},{type="yellowgem",amount=2}}}}
function GetValidRecipe(name) return recipes[name] end
local submitted
function BufferedAction(actor,target,action,item,point)
    return {actor=actor,target=target,action=action,invobject=item,pos=point}
end
local owner={}
local hasTag={}
TheWorld={components={wicker_survivor=owner},HasTag=function(_,tag) return hasTag[tag]==true end,state={cycles=3,time=.2}}
local sight,places,updated,refreshed={},{},0,0
local world,rooms={},nil
package.loaded["wicker_mission_facts"]={
    Reader=function() return {
        inventory=function(prefabs,n) return (world[prefabs[1]] or 0)>=n end,
        discovered=function(prefabs) return world["seen_"..prefabs[1]]==true end,
        biome=function() return rooms end,
        state=function() return false end} end,
    InSight=function() return sight end,
    Places=function() return places end,
    ForgetPlace=function() places={} end,
    Refresh=function() refreshed=refreshed+1 end}
package.loaded["wicker_mission"]={Update=function(force) if force then updated=updated+1 end end}
local planned,crafted={},{}
package.loaded["wicker_knowledge"]={
    Plan=function(_,name) planned[#planned+1]=name;return world.makeable and {kind="craft"} or nil,"no_station" end,
    Craft=function(_,name,onHand,needed) crafted[#crafted+1]={name=name,needed=needed};return world.builds~=false end}
local Skill=require("wicker_mission_steps")
local actor={components={inventory={Has=function(_,prefab) return (world[prefab] or 0)>0,world[prefab] or 0 end}},
    GetPosition=function() return {x=0,y=0,z=0} end,Transform={GetWorldPosition=function() return 0,0,0 end}}
local worked
local function house()
    worked={}
    local h={actor=actor}
    function h:counts() return {nightmarefuel=world.nightmarefuel or 0,livinglog=world.livinglog or 0,yellowgem=world.yellowgem or 0} end
    function h:work(target,wanted,tool,valid) worked[#worked+1]={target=target,wanted=wanted,tool=tool,valid=valid};return target.workable~=false end
    h.submit=function(act,onfail) submitted={act=act,onfail=onfail} end
    return h
end
local function staged(id)
    owner.missionStage={line="celestial",node=id,focus=id,status="active",skill=Steps.SKILL}
end
local s={home={x=0,z=0},homeDistance=0}
local h=house()

-- The journey: a standing request for the expedition, nothing submitted.
staged("celestial_C004")
local plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason=="go to the cave shard" and owner.missionStep.status=="trip" and owner.missionStep.shard=="cave")
local wanted=Skill.TripWanted("cave")
assert(wanted and wanted.line=="celestial" and wanted.node=="celestial_C004" and wanted.index==1)
assert(Skill.TripWanted("surface")==nil)
-- The expedition's reason for waiting is passed on.
h.missionTripWait="等到白天再走地表路段 / Waiting for daylight on the surface"
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(reason:find("Waiting for daylight") and owner.missionStep.reason:find("Waiting for daylight"))
assert(Skill.TripWanted("cave")==wanted,"the same request stands")
h.missionTripWait=nil
-- Danger or a Guide order: no new request is made, none is acted on.
clock=clock+2
assert(Skill.Observe(h,{home=s.home,playerOrder={id=1}})==nil)
-- She came home without the plains: half a day before the next trip.
clock=clock+2
Skill.TripEnded(h,{line="celestial",node="celestial_C004",index=1},"finished the safe search window")
assert(refreshed==1 and updated==1)
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("came back without it %(finished the safe search window%)")
    and owner.missionStep.status=="backoff" and Skill.TripWanted("cave")==nil,"held: the request is withdrawn")
clock=clock+239
assert(Skill.TripWanted("cave")==nil)
Skill.Observe(h,s)
assert(Skill.TripWanted("cave"),"asked again after the wait")
-- She came home having stood in the plains: nothing held, and with the
-- rule met the node has no step left.
rooms=true
Skill.TripEnded(h,{line="celestial",node="celestial_C004",index=1},"reached the planned bulb load")
assert(h.stepMemory["celestial_C004#1"]==nil and updated==2)
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason=="steps complete" and Skill.TripWanted("cave")==nil)
-- A stale report (the node no longer has that step) is ignored.
Skill.TripEnded(h,{line="celestial",node="celestial_C011",index=1},"x")
assert(updated==2)
-- Another node takes over: the request does not outlive its step.
rooms=false
clock=clock+2
Skill.Observe(h,s)
assert(Skill.TripWanted("cave"))
owner.missionStage={line="celestial",node="celestial_C011",focus="celestial_C011",status="active",skill="unassigned"}
assert(Skill.Observe(h,s)==nil and Skill.TripWanted("cave")==nil and owner.missionStep==nil)

-- The craft: on the surface the station's shard blocks it.
staged("celestial_C007")
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("cave shard") and owner.missionStep.status=="blocked" and owner.missionStep.product=="yellowstaff")
-- Living in the cave: materials first, read through the craft goals.
hasTag.cave=true
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason=="needs livinglog x2, nightmarefuel x4, yellowgem x2 to make yellowstaff"
    and owner.missionStep.status=="need")
world.nightmarefuel,world.livinglog,world.yellowgem=4,2,2
-- Then the station: unknown, remembered, in sight, beside it.
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("exploring to find ancient_altar") and owner.exploreWant.reason:find("^mission%-step celestial_C007"))
places={{x=60,z=0,distance=60}}
clock=clock+2
plan=Skill.Observe(h,s)
assert(plan.kind=="walk" and owner.exploreWant==nil)
places={}
local station={prefab="ancient_altar_broken",IsValid=function() return true end,
    GetPosition=function() return Vector3(20,0,0) end,GetAngleToPoint=function() return 0 end}
sight={{entity=station,distance=20}}
clock=clock+2
plan=Skill.Observe(h,s)
assert(plan.kind=="approach" and plan.entity==station and plan.distance==20)
assert(Skill.Work(h,plan)==true and submitted.act.action==ACTIONS.WALKTO and submitted.act.wickerStep=="STEP_WALK"
    and submitted.act.pos.x==21 and submitted.act.validfn()==true)
offsets=false
local ok,note=Skill.Work(h,plan)
assert(ok==false and note:find("no place to stand") and h.stepMemory[plan.key].reason:find("no place to stand beside"))
offsets=true
-- Beside it the vanilla builder has the recipe: the builder makes it.
sight={{entity=station,distance=1.5}}
world.makeable=true
clock=clock+20
plan=Skill.Observe(h,s)
assert(plan.kind=="craft" and plan.product=="yellowstaff" and plan.tag=="celestial_C007#1 craft")
assert(Skill.Work(h,plan)==true and crafted[#crafted].name=="yellowstaff" and crafted[#crafted].needed()==true)
world.yellowstaff=1
assert(crafted[#crafted].needed()==false,"made: the craft is no longer wanted")
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason=="steps complete")
-- The builder refuses: a failure with its reason, then the usual wait.
world.yellowstaff,world.builds=0,false
clock=clock+2
plan=Skill.Observe(h,s)
ok,note=Skill.Work(h,plan)
assert(ok==false and note:find("could not be made") and h.stepMemory[plan.key].reason:find("could not make yellowstaff"))
world.builds=nil
-- Her craft question is out: not a failure, no backoff; the brain parks
-- the task until the player answers.
clock=clock+60
plan=Skill.Observe(h,s)
world.builds=false
h.awaitCraft={id=1}
h.stepMemory[plan.key]=nil
ok,note=Skill.Work(h,plan)
assert(ok==false and note=="waiting for crafting permission" and h.stepMemory[plan.key]==nil)
h.awaitCraft,world.builds=nil,nil
hasTag.cave=nil

-- The work: the house helper takes the tool and the target.
staged("celestial_C025")
local rock={prefab="moon_altar_rock_glass",IsValid=function() return true end}
sight={{entity=rock,distance=7}}
clock=clock+50
h=house()
plan=Skill.Observe(h,s)
assert(plan.kind=="act" and plan.step.op=="work" and plan.tag=="celestial_C025#1 MINE")
assert(Skill.Work(h,plan)==true and worked[1].target==rock and worked[1].wanted==ACTIONS.MINE and worked[1].tool=="pickaxe")
assert(worked[1].valid()==true)
world.seen_moon_altar_glass=true
assert(worked[1].valid()==false,"the piece is out: the rock is no longer wanted")
clock=clock+2
plan=Skill.Observe(h,s)
assert(plan==nil or plan.index==2,"on to the next formation")
world.seen_moon_altar_glass=nil
rock.workable=false
clock=clock+2
plan=Skill.Observe(h,s)
ok,note=Skill.Work(h,plan)
assert(ok==false and note:find("not available") and h.stepMemory[plan.key].reason:find("could not MINE moon_altar_rock_glass"))

-- The adviser's brief names the product or the shard of a held step.
local Brief=require("robot/brief")
local brief=Brief.Build({clock={day=4},mission={line="celestial",node="celestial_C004",focus="celestial_C004",status="active",
    skill=Steps.SKILL,travel="cave",targets={}},missionStep={node="celestial_C004",index=1,of=1,op="travel",shard="cave",status="backoff",
    reason="the cave trip came back without it"}})
assert(brief.mission.step.op=="travel" and brief.mission.step.status=="backoff" and brief.mission.step.shard=="cave"
    and brief.mission.travel=="cave")
print("mission_steps_more ok")
