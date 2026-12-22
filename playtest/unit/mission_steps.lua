-- E11 mission steps: the data format and its checks, the step cursor
-- derived from vanilla-state rules, backoff, planning from what she
-- knows, the focus node of a group stage, the mission source and tier,
-- and the live skill's observation and worker against stubbed helpers.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Steps=require("robot/steps")
local Mission=require("robot/mission")
local Data=require("robot/mission_steps")

---------------------------------------------------------------- Format
local find={op="find",target={prefab={"moonbase"},shard="surface"},done={"discover",{"moonbase"},"surface"}}
local full={"state",{"moonbase"},{animation="full"}}
local use={op="use",action="REPAIR",item="moonrocknugget",count=1,target={prefab={"moonbase"}},done=full}
assert(Steps.Validate({find,use}))
local function faults(step)
    local ok,errors=Steps.Validate({step})
    assert(not ok and #errors>0)
    return table.concat(errors,"; ")
end
assert(select(2,Steps.Validate({}))[1]=="no steps" and not Steps.Validate(nil))
assert(faults({op="dance",target={prefab={"x"}},done=full}):find("unknown op"))
assert(faults({op="find",target={prefab={}},done=full}):find("target.prefab"))
assert(faults({op="find",target={prefab={"x"},shard="moon"},done=full}):find("surface or cave"))
assert(faults({op="find",action="GIVE",target={prefab={"x"}},done=full}):find("takes no action"))
assert(faults({op="find",item="log",target={prefab={"x"}},done=full}):find("carries no item"))
assert(faults({op="use",action="EAT",item="log",target={prefab={"x"}},done=full}):find("not wired"))
assert(faults({op="use",action="GIVE",target={prefab={"x"}},done=full}):find("item is required"))
assert(faults({op="use",action="GIVE",item="log",count=0,target={prefab={"x"}},done=full}):find("count"))
assert(faults({op="interact",action="GIVE",target={prefab={"x"}},done=full}):find("not wired"))
assert(faults({op="find",target={prefab={"x"}}}):find("not a rule"))
-- A step never ends on something vanilla state cannot show, even as one
-- branch of any/all, and never on "the action was submitted".
assert(faults({op="find",target={prefab={"x"}},done={"observation","k"}}):find("cannot be read"))
assert(faults({op="find",target={prefab={"x"}},done={"any",{full,{"deconstruct","a","b","c"}}}}):find("cannot be read"))
assert(faults({op="find",target={prefab={"x"}},done={"all",{}}}):find("empty all"))

-- Every shipped node validates, exists on its line and carries the skill.
local lines={celestial=Mission.Nodes(Mission.Lines[1]),shadow=Mission.Nodes(Mission.Lines[2])}
local listed=0
for id,steps in pairs(Data) do
    listed=listed+1
    local ok,errors=Steps.Validate(steps)
    assert(ok,id..": "..table.concat(errors or {},"; "))
    local node=lines[id:match("^(%a+)_")].byID[id]
    assert(node and node.kind=="task","step data for a task node: "..id)
    assert(node.skill==Steps.SKILL and node.steps==steps)
    assert(node.done and node.done.rule and Mission.Verifiable(node.done.rule),"a judged node: "..id)
end
assert(listed==21 and Data.shadow_S053==Data.celestial_C010,"the shadow line shares the lunar steps")
local unassigned,stepped,boss=0,0,0
for _,nodes in pairs(lines) do
    for _,node in ipairs(nodes) do
        if node.skill=="unassigned" then unassigned=unassigned+1
        elseif node.skill==Steps.SKILL then stepped=stepped+1
        elseif node.skill=="boss_fight" then boss=boss+1 end
    end
end
assert(stepped==21 and boss==3 and unassigned==200-21-3,"skills: "..stepped.."/"..boss.."/"..unassigned)
assert(lines.celestial.byID.celestial_C011.skill=="unassigned" and lines.celestial.byID.celestial_C011.steps==nil)

---------------------------------------------------------------- Cursor
-- The current step comes from the rules alone: no stored position.
local world={}
local reader={
    inventory=function(prefabs,n) return (world[prefabs[1]] or 0)>=n end,
    discovered=function(prefabs,where)
        if where=="cave" and world.shard~="cave" and not world.caveKnown then return nil end
        for _,p in ipairs(prefabs) do if world["seen_"..p] then return true end end
        return false
    end,
    state=function(prefabs,o) return world[prefabs[1].."_"..tostring(o.animation)]==true end,
}
local function check(rule) return Mission.Rule(rule,reader) end
local two={find,use}
local i,status=Steps.Current(two,check)
assert(i==1 and status=="active")
world.seen_moonbase=true
i,status=Steps.Current(two,check)
assert(i==2 and status=="active")
-- A later step already met covers the earlier one (the altar was mended
-- before she ever recorded seeing it).
world.seen_moonbase=nil
world.moonbase_full=true
i,status=Steps.Current(two,check)
assert(i==nil and status=="complete")
world.moonbase_full=nil
-- Unreadable here (the rule names the other shard): reported, not guessed.
world.shard="surface"
i,status=Steps.Current(Data.celestial_C018,check)
assert(i==1 and status=="unreadable")
world.shard="cave"
i,status=Steps.Current(Data.celestial_C018,check)
assert(i==1 and status=="active")
-- A reload in the middle: the fountain already dropped the lockbox, so
-- the fresh cursor is the pickup, with nothing remembered.
world.seen_archive_lockbox=true
i,status=Steps.Current(Data.celestial_C018,check)
assert(i==2 and status=="active" and Data.celestial_C018[2].action=="PICKUP")
world.archive_lockbox=1
assert(select(2,Steps.Current(Data.celestial_C018,check))=="complete")
world={}

local needs=Steps.Needs({find,use,{op="use",action="GIVE",item="moonrocknugget",count=3,target={prefab={"x"}},done=full}})
assert(needs.moonrocknugget==3 and next(Steps.Needs({find}))==nil)
assert(next(Steps.Needs({use,find},2))==nil,"only the steps still ahead ask for items")
local prefabs=Steps.Prefabs(Data.celestial_C003)
assert(prefabs.cave_entrance and prefabs.cave_entrance_open)
assert(Steps.Key("celestial_C010",1)=="celestial_C010#1")

---------------------------------------------------------------- Backoff
local mem={}
local m=Steps.Fail(mem,"k","no route",100)
assert(m.n==1 and m.wait==10 and m.until_==110)
local why,left,n=Steps.Blocked(mem,"k",104)
assert(why=="no route" and left==6 and n==1)
assert(Steps.Blocked(mem,"k",110)==nil,"free again when the wait is over")
assert(Steps.Fail(mem,"k","no route",110).wait==20 and Steps.Fail(mem,"k","no route",130).wait==40)
for _=1,10 do m=Steps.Fail(mem,"k","no route",200) end
assert(m.wait==Steps.BACKOFF.cap and m.n==13,"capped at one game day")
assert(Steps.Blocked(mem,"other",0)==nil)
Steps.Clear(mem,"k")
assert(mem.k==nil and Steps.Blocked(mem,"k",200)==nil)
-- An action whose effect takes a moment: two short waits, then a failure.
m=Steps.Await(mem,"a","ACTIVATE on fountain",0)
assert(m.awaits==1 and m.until_==Steps.SETTLE and m.n==0 and m.reason:find("waiting for the effect"))
assert(Steps.Await(mem,"a","ACTIVATE on fountain",5).awaits==2)
m=Steps.Await(mem,"a","ACTIVATE on fountain",10)
assert(m.awaits==0 and m.n==1 and m.wait==10 and m.reason=="ACTIVATE on fountain changed nothing")

---------------------------------------------------------------- Planning
local function view(o)
    return {shard=o.shard or "surface",has=function(p) return (o.has or {})[p] or 0 end,
        stock=o.stock and function(p) return o.stock[p] or 0 end or nil,
        seen=function() return o.seen or {} end,places=function() return o.places or {} end}
end
local base={entity={prefab="moonbase"},distance=12}
assert(Steps.Plan(find,view({shard="cave"})).kind=="blocked")
local p=Steps.Plan(find,view({}))
assert(p.kind=="explore" and p.reason=="find moonbase","nothing known: explore, never wait in place")
p=Steps.Plan(find,view({places={{x=90,z=0,distance=90}}}))
assert(p.kind=="walk" and p.place.x==90)
assert(Steps.Plan(find,view({seen={base}})).kind=="watch")
p=Steps.Plan(use,view({seen={base}}))
assert(p.kind=="need" and p.item=="moonrocknugget" and p.count==1,"the item comes before the walk")
p=Steps.Plan(use,view({seen={base},stock={moonrocknugget=2}}))
assert(p.kind=="fetch" and p.item=="moonrocknugget")
p=Steps.Plan(use,view({seen={base},has={moonrocknugget=1}}))
assert(p.kind=="act" and p.candidates[1]==base and p.reason=="REPAIR moonbase")
p=Steps.Plan(use,view({has={moonrocknugget=1},places={{x=90,z=0,distance=90}}}))
assert(p.kind=="walk")
p=Steps.Plan(use,view({has={moonrocknugget=1},places={{x=3,z=0,distance=3}}}))
assert(p.kind=="forget","standing where it was and not seeing it: the lead is stale")
assert(Steps.Plan(use,view({has={moonrocknugget=1}})).kind=="explore")

---------------------------------------------------------------- Focus
-- A group with materials is the stage, and is carried out through its
-- first unmet task; that task's skill and step items join the stage.
local celestial=Mission.Lines[1]
local nodes=lines.celestial
local function never() return false end
local stage=Mission.Stage(celestial,nodes,never)
assert(stage.node=="celestial_C001" and stage.status=="active")
assert(Mission.Focus(nodes,stage,never).id=="celestial_C003","C001 > C002 > C003")
Mission.Carry(nodes,stage,never)
assert(stage.focus=="celestial_C003" and stage.skill==Steps.SKILL and stage.step==1)
assert(stage.targets.archive_resonator_item==1,"the group's own materials stay")
-- A task stage is its own focus; its remaining steps add their item.
local function upto(limit)
    return function(c)
        for _,node in ipairs(nodes) do
            if node.done==c then return node.index<limit end
        end
        return false
    end
end
local repair=nodes.byID.celestial_C010
stage=Mission.Stage(celestial,nodes,upto(repair.index))
assert(stage.node=="celestial_C010" and next(stage.targets)==nil,"the index names no count for the moon rock")
Mission.Carry(nodes,stage,upto(repair.index))
assert(stage.focus=="celestial_C010" and stage.skill==Steps.SKILL and stage.targets.moonrocknugget==1)
-- A node without steps keeps reporting unassigned.
stage=Mission.Carry(nodes,Mission.Stage(celestial,nodes,upto(repair.index+1)),upto(repair.index+1))
assert(stage.node=="celestial_C011" and stage.skill=="unassigned" and stage.step==nil)
-- Stages that are not active are left alone.
stage=Mission.Carry(nodes,{line="celestial",node="celestial_C019",status="unverified"},never)
assert(stage.focus==nil and stage.skill==nil)
-- Test nodes take steps from the overlay.
local index=require("robot/guide_index")
local small=Mission.Nodes(celestial,{celestial_C009=index.celestial_C009},
    {celestial_C009={done={event="seen"},steps={find}}})
assert(small.byID.celestial_C009.skill==Steps.SKILL)

-- The mission source: tier 2.5, below needs, danger and the Guide.
local Goals=require("robot/goals")
local Tasks=require("robot/tasks")
local origin=Goals.For({missionStep={node="celestial_C010"}},"mission_step",{},"REPAIR moonbase")
assert(origin.source=="mission" and origin.exit=="step criterion met")
assert(Goals.For({},"mission_step",{},"x")==nil,"no observed step, no source")
assert(Tasks.RankTier({id="mission_step",tier=2,origin=origin})==Mission.TIER)
assert(Tasks.RankTier({id="mission_step",tier=2,origin=origin})<Tasks.RankTier({id="self_meal",tier=4,origin={source="survival"}}))
assert(Tasks.Flag("mission_step","trackWorkApproach"))
local a=Goals.Scope({missionStage={node="celestial_C001",focus="celestial_C003",status="active"}})
local b=Goals.Scope({missionStage={node="celestial_C001",focus="celestial_C004",status="active"}})
assert(a~=b,"a new focus replans")
-- The worker catalog ends the task on the step's own confirmed action.
ACTIONS={REPAIR={id="REPAIR"},GIVE={id="GIVE"},ACTIVATE={id="ACTIVATE"},PICKUP={id="PICKUP"},WALKTO={id="WALKTO"}}

---------------------------------------------------------------- Live skill
local clock=0
function GetTime() return clock end
function Vector3(x,y,z) return {x=x,y=y,z=z} end
local submitted
function BufferedAction(actor,target,action,item,point)
    return {actor=actor,target=target,action=action,invobject=item,pos=point}
end
local owner={}
local hasTag={}
TheWorld={components={wicker_survivor=owner},HasTag=function(_,tag) return hasTag[tag]==true end,
    state={cycles=3,time=.2}}
local sight,places,refreshed,forgotten,updated={},{},0,0,0
local met={}
package.loaded["wicker_mission_facts"]={
    Reader=function() return {
        inventory=function(prefabs,n2) return (world[prefabs[1]] or 0)>=n2 end,
        discovered=function(prefabs) for _,q in ipairs(prefabs) do if met["seen_"..q] then return true end end return false end,
        state=function(prefabs,o) return met[prefabs[1].."_"..tostring(o.animation)]==true end} end,
    InSight=function() return sight end,
    Places=function() return places end,
    ForgetPlace=function() forgotten=forgotten+1;places={} end,
    Refresh=function() refreshed=refreshed+1 end}
package.loaded["wicker_mission"]={Update=function(force) if force then updated=updated+1 end end}
local Skill=require("wicker_mission_steps")
local Explore=require("wicker_explore")
local actor={components={inventory={Has=function(_,prefab) return (world[prefab] or 0)>0,world[prefab] or 0 end}},
    GetPosition=function() return {x=0,y=0,z=0} end}
local calls
local function house()
    calls={}
    local h={actor=actor,retry={}}
    function h:counts() return {moonrocknugget=(world.moonrocknugget or 0)+(world.chest or 0)} end
    function h:held(name) return (world[name] or 0)>0 and {prefab=name} or nil end
    function h:action(target,wanted,item,valid,settled,label)
        calls[#calls+1]={kind="action",target=target,wanted=wanted,item=item,valid=valid,settled=settled,label=label}
        return target.offers~=false
    end
    function h:fetch(prefab,total,valid) calls[#calls+1]={kind="fetch",prefab=prefab,total=total,valid=valid};return true end
    h.submit=function(act,onfail) submitted={act=act,onfail=onfail} end
    return h
end
local function staged(id,focus)
    owner.missionStage={line="celestial",node=id,focus=focus or id,status="active",skill=nodes.byID[focus or id].skill}
end
local s={home={x=0,z=0},homeDistance=0}
local h=house()

-- Nothing known about a cave entrance: she asks for exploration.
world={}
staged("celestial_C001","celestial_C003")
local plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("exploring to find cave_entrance"))
assert(owner.exploreWant.reason=="mission-step celestial_C003: find cave_entrance/cave_entrance_open")
assert(owner.missionStep.status=="explore" and owner.missionStep.op=="find" and owner.missionStep.of==1)
-- A remembered place is walked to instead.
clock=clock+2
places={{x=80,z=0,distance=80,prefab="cave_entrance"}}
plan=Skill.Observe(h,s)
assert(plan.kind=="walk" and plan.point.x==80-Steps.SHORT and plan.point.z==0 and plan.distance==80
    and owner.exploreWant==nil,"the walk ends short of the place and the request is withdrawn")
assert(Skill.Work(h,plan)==true and submitted.act.action==ACTIONS.WALKTO and submitted.act.wickerStep=="STEP_WALK")
assert(submitted.act.validfn()==true)
sight={{entity={prefab="cave_entrance"},distance=20}}
assert(submitted.act.validfn()==true,"in sight: the walk still runs to its end, or it would read as a failure")
sight={}
-- The walk fails: the step backs off, with the reason on record.
submitted.onfail()
clock=clock+2
sight={}
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("could not walk") and owner.missionStep.status=="backoff")
clock=clock+10
assert(Skill.Observe(h,s).kind=="walk","free again after the wait")
-- Standing there and seeing nothing drops the stale lead and explores.
places={{x=2,z=0,distance=2,prefab="cave_entrance"}}
clock=clock+2
assert(Skill.Observe(h,s)==nil and forgotten==1)
clock=clock+2
assert(Skill.Observe(h,s)==nil and owner.exploreWant.reason:find("^mission%-step "))

-- A request someone else made is left alone and never withdrawn here.
Explore.Want("guide: look around")
clock=clock+2
Skill.Observe(h,s)
assert(owner.exploreWant.reason=="guide: look around")
places={{x=80,z=0,distance=80}}
clock=clock+2
assert(Skill.Observe(h,s).kind=="walk" and owner.exploreWant.reason=="guide: look around")
Explore.Done()

-- Repairing the Moon Stone: the item first, then the vanilla action.
places={}
met.seen_moonbase=true
staged("celestial_C010")
local stone={prefab="moonbase",IsValid=function() return true end}
sight={{entity=stone,distance=14}}
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("needs moonrocknugget") and owner.missionStep.status=="need")
world.chest=1
clock=clock+2
plan=Skill.Observe(h,s)
assert(plan.kind=="fetch" and Skill.Work(h,plan)==true and calls[1].kind=="fetch" and calls[1].prefab=="moonrocknugget")
world.chest,world.moonrocknugget=0,1
clock=clock+2
plan=Skill.Observe(h,s)
assert(plan.kind=="act" and plan.entity==stone and plan.distance==14 and plan.node=="celestial_C010")
-- A Guide order or danger keeps the step from being offered at all.
clock=clock+2
assert(Skill.Observe(h,{home=s.home,playerOrder={id=1}})==nil)
assert(Skill.Observe(h,{home={x=1,z=1},danger="fire"})==nil)
h=house()
assert(Skill.Work(h,plan)==true)
local call=calls[1]
assert(call.wanted==ACTIONS.REPAIR and call.item.prefab=="moonrocknugget" and call.label=="STEP_REPAIR" and call.target==stone)
assert(call.valid()==true)
-- The action changed nothing: a failure with backoff, not a completion.
assert(call.settled()==false and refreshed==1 and updated==0)
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("changed nothing") and owner.missionStep.reason:find("changed nothing"))
-- After the wait it is tried again; this time the rock is used and the
-- stone reads whole. The mission is re-judged at once.
clock=clock+10
plan=Skill.Observe(h,s)
assert(plan.kind=="act" and Skill.Work(h,plan)==true)
call=calls[#calls]
world.moonrocknugget=0
met.moonbase_full=true
assert(call.settled()==true and updated==1 and h.stepMemory[plan.key]==nil)
assert(call.valid()==false,"the rule is met: the same action is no longer valid")
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason=="steps complete" and owner.missionStep.status=="complete")
-- Used but not yet whole (a badly broken stone): progress, no backoff.
met.moonbase_full=nil
world.moonrocknugget=2
clock=clock+2
plan=Skill.Observe(h,s)
assert(Skill.Work(h,plan)==true)
world.moonrocknugget=1
assert(calls[#calls].settled()==true and h.stepMemory[plan.key]==nil)
-- No entity offers the action (the vanilla picker says no): backoff.
stone.offers=false
clock=clock+2
plan=Skill.Observe(h,s)
local acted,note=Skill.Work(h,plan)
assert(acted==false and note:find("not available") and h.stepMemory[plan.key].reason:find("no REPAIR offered"))
stone.offers=nil

-- An interaction whose effect comes later waits instead of failing.
hasTag.cave=true
met={}
world={}
staged("celestial_C018")
local fountain={prefab="archive_lockbox_dispencer",IsValid=function() return true end}
sight={{entity=fountain,distance=5}}
clock=clock+500
h=house()
plan=Skill.Observe(h,s)
assert(plan.kind=="act" and plan.index==1 and plan.step.action=="ACTIVATE")
assert(Skill.Work(h,plan)==true and calls[1].item==nil and calls[1].label=="STEP_ACTIVATE")
assert(calls[1].settled()==true,"performed; the effect is awaited")
clock=clock+1.5
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("waiting for the effect"))
-- A new session (no memory) with the lockbox already on the floor
-- continues at the pickup.
met.seen_archive_lockbox=true
h=house()
sight={{entity={prefab="archive_lockbox",IsValid=function() return true end},distance=3}}
plan=Skill.Observe(h,s)
assert(plan.index==2 and plan.step.action=="PICKUP" and plan.tag=="celestial_C018#2 PICKUP")
-- On the surface the cave step reports where it stands and does nothing.
hasTag.cave=nil
met={}
clock=clock+2
plan,reason=Skill.Observe(h,s)
assert(plan==nil and reason:find("cave shard") and owner.missionStep.status=="blocked")

-- A node without steps: nothing offered, the skill's own request goes.
Explore.Want("mission-step celestial_C003: find cave_entrance")
staged("celestial_C011")
assert(Skill.Observe(h,s)==nil and owner.exploreWant==nil and owner.missionStep==nil)

-- The worker catalog and the adviser's brief.
local Brief=require("robot/brief")
local brief=Brief.Build({clock={day=4},mission={line="celestial",node="celestial_C001",focus="celestial_C003",status="active",
    skill=Steps.SKILL,targets={}},missionStep={node="celestial_C003",index=1,of=1,op="find",status="backoff",reason="could not walk"}})
assert(brief.mission.focus=="celestial_C003" and brief.mission.step.status=="backoff")
local kinds={}
for _,item in ipairs(brief.attention) do kinds[item.kind]=item.id end
assert(kinds.mission_step_held=="mission/celestial_C003/step1/backoff" and not kinds.mission_unassigned)
brief=Brief.Build({clock={day=4},mission={line="celestial",node="celestial_C001",focus="celestial_C004",status="active",
    skill="unassigned",targets={}}})
kinds={}
for _,item in ipairs(brief.attention) do kinds[item.kind]=item.id end
assert(kinds.mission_unassigned=="mission/celestial_C004/unassigned","the adviser hears about the focus node")
print("mission_steps ok")
