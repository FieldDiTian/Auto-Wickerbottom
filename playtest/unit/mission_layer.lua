-- E02 mission layer: node format from the guide index, tree order, stage
-- selection from vanilla criteria only, material gaps, and the `mission`
-- goal source between chores and survival.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Mission=require("robot/mission")
local index=require("robot/guide_index")
local celestial,shadow=Mission.Lines[1],Mission.Lines[2]

-- Node format: every celestial task or group, stable IDs, in tree order.
local nodes=Mission.Nodes(celestial)
local count=0
for id,row in pairs(index) do
    if id:match("^celestial_C%d+$") and (row[2]=="task" or row[2]=="group") then count=count+1 end
end
assert(#nodes==count and count==107,"all 107 celestial nodes: "..#nodes)
for i,node in ipairs(nodes) do
    assert(node.index==i and nodes.byID[node.id]==node and node.skill and node.retry and node.commit~=nil)
    if node.parent then assert(nodes.byID[node.parent].index<i,"a parent precedes its children: "..node.id) end
    if node.prereq then assert(nodes.byID[node.prereq].index<i,"a prerequisite precedes: "..node.id) end
end
assert(nodes.byID.celestial_C105.index<nodes.byID.celestial_C104.index,"appended sub-items stay with their parent")
assert(nodes.byID.celestial_C105.parent=="celestial_C024")
assert(nodes.byID.celestial_C104.commit and nodes.byID.celestial_C104.skill=="boss_fight")
assert(nodes.byID.celestial_C003.prereq==nil and nodes.byID.celestial_C004.prereq=="celestial_C003","siblings in order")
assert(#Mission.Nodes(shadow)==93)

-- Materials: quantities from the index; unquantified inputs add nothing;
-- reusable tools count once.
local t=Mission.Targets(nodes.byID.celestial_C007)
assert(t.yellowgem==2 and t.livinglog==2 and t.nightmarefuel==4)
assert(next(Mission.Targets(nodes.byID.celestial_C010))==nil,"moon rock without a count")
assert(Mission.Targets({materials={{"hammer",3,true}}}).hammer==1)
assert(Mission.Targets({materials={{"choice_x",3,false,{{"gears",3,false},{"wagpunk_bits",3,false}}}}}).gears==3)
local gaps=Mission.Gaps({yellowgem=2,livinglog=2},{yellowgem=1,livinglog=5})
assert(gaps.yellowgem==1 and gaps.livinglog==nil)

-- E08: every celestial node has a criterion (generated rule or overlay).
local verifiable,opaque=0,{}
for _,node in ipairs(nodes) do
    assert(node.done,"criterion for "..node.id)
    if node.done.rule and not Mission.Verifiable(node.done.rule) then opaque[#opaque+1]=node.id else verifiable=verifiable+1 end
end
assert(verifiable+#opaque==107 and #opaque<=20,"opaque nodes: "..#opaque)
assert(nodes.byID.celestial_C034.done.hermitLevel==10 and nodes.byID.celestial_C044.done.hermit==14)
assert(nodes.byID.celestial_C106.done.recipe=="winch")
-- Stage selection: nothing met yet, the first node is active.
local function never() return false end
local stage=Mission.Stage(celestial,nodes,never)
assert(stage.status=="active" and stage.node=="celestial_C001")
-- An opaque node (the handbook's own observation) blocks as unverified.
local function upto(limit)
    return function(c)
        for _,node in ipairs(nodes) do
            if node.done==c then return node.index<limit end
        end
        return false
    end
end
local orchestrina=nodes.byID.celestial_C019
stage=Mission.Stage(celestial,nodes,upto(orchestrina.index))
assert(stage.status=="unverified" and stage.node=="celestial_C019","an observation-only node: "..tostring(stage.node))
-- A later node met covers it (the resonator beam proves the puzzle).
stage=Mission.Stage(celestial,nodes,upto(orchestrina.index+2))
assert(stage.node~="celestial_C019")

-- Rule semantics: any/all with unknown parts.
local facts={inventory=function(p,n) return p[1]=="gem" end,discovered=function() return nil end,
    killed=function(p) return p=="boss" end,recipe=function() return false end,
    hermit=function(task,level) return task==4 or (level~=nil and level<=3) end}
assert(Mission.Rule({"inventory",{"gem"},1},facts)==true)
assert(Mission.Rule({"any",{{"discover",{"x"}},{"inventory",{"gem"},1}}},facts)==true)
assert(Mission.Rule({"any",{{"discover",{"x"}},{"recipe","y"}}},facts)==nil,"unknown, not false")
assert(Mission.Rule({"all",{{"discover",{"x"}},{"recipe","y"}}},facts)==false)
assert(Mission.Rule({"all",{{"inventory",{"gem"},1},{"killed","boss"}}},facts)==true)
assert(Mission.Rule({"observation","k"},facts)==nil and not Mission.Verifiable({"observation","k"}))
assert(Mission.Verifiable({"any",{{"observation","k"},{"inventory",{"gem"},1}}}))
assert(Mission.Read({hermit=4},nil,nil,facts)==true and Mission.Read({hermit=5},nil,nil,facts)==false)
assert(Mission.Read({hermitLevel=10},nil,nil,facts)==false and Mission.Read({recipe="winch"},nil,nil,facts)==false)
-- E09 relay points: only a move forward along the line counts.
local Runtime=require("wicker_mission")
assert(Runtime.Advanced({line="celestial",node="celestial_C003"},{line="celestial",node="celestial_C004"}))
assert(not Runtime.Advanced({line="celestial",node="celestial_C004"},{line="celestial",node="celestial_C003"}))
assert(Runtime.Advanced({line="celestial",node="celestial_C104"},{status="archived"}))
-- Fixture overlay: criteria for the first nodes.
local done={}
local overlay={celestial_C001={done={event="c1"}},celestial_C002={done={event="c2"}},celestial_C003={done={event="c3"}},
    celestial_C007={done={event="c7"}},celestial_C104={done={world="wagboss_tracker",call="IsWagbossDefeated"}}}
local small={}
for _,id in ipairs({"celestial_C001","celestial_C002","celestial_C003","celestial_C007","celestial_C104"}) do small[id]=index[id] end
local fixture=Mission.Nodes(celestial,small,overlay)
local defeated=false
local function check(c)
    return Mission.Read(c,function(name) return name=="wagboss_tracker" and {IsWagbossDefeated=function() return defeated end} or nil end,done)
end
stage=Mission.Stage(celestial,fixture,check)
assert(stage.status=="active" and stage.node=="celestial_C001" and stage.targets.archive_resonator_item==1)
done.c1={day=3}
stage=Mission.Stage(celestial,fixture,check)
-- C002 is a group with no materials of its own: the stage is its first task.
assert(stage.node=="celestial_C003" and next(stage.targets)==nil,"a bare group is not a stage")
done.c3={day=4}
stage=Mission.Stage(celestial,fixture,check)
assert(stage.node=="celestial_C007" and stage.targets.yellowgem==2)
-- A later criterion met covers what came before (a cleared world).
defeated=true
assert(Mission.Stage(celestial,fixture,check).status=="archived")
-- Unreadable here (another shard): reported, not guessed.
defeated=false
stage=Mission.Stage(celestial,Mission.Nodes(celestial,{celestial_C104=index.celestial_C104},overlay),function() return nil end)
assert(stage.status=="unreadable" and stage.node=="celestial_C104")
assert(Mission.Read({world="none",call="x"},function() end,{})==nil)
assert(Mission.Read({world="moonstormmanager",call="GetCelestialChampionsKilled",atLeast=1},
    function() return {GetCelestialChampionsKilled=function() return 1 end} end)==true)
assert(table.concat(Mission.Events(),",")=="ms_defeated_shrouden")

-- Goal source: the stage's gap is a `mission` request with its quantity;
-- the local stock target still applies when the stage needs nothing.
local Goals=require("robot/goals")
local s={counts={yellowgem=1,log=2},targets={log=5},missionStage={node="celestial_C007",status="active",targets={yellowgem=2}}}
local r=Goals.Stock(s,"yellowgem")
assert(r.source=="mission" and r.quantity==1 and r.exit=="stage materials met")
r=Goals.Stock(s,"log")
assert(r.source=="local" and r.quantity==3)
s.counts.yellowgem=2
assert(Goals.Stock(s,"yellowgem")==nil,"a met stage gap stops gathering")
-- Scope changes with the stage, so searches replan.
local a=Goals.Scope({missionStage={node="celestial_C007",status="active"}})
local b=Goals.Scope({missionStage={node="celestial_C008",status="active"}})
assert(a~=b and Goals.Scope({missionStage={status="unverified",node="celestial_C001"}})=="free")

-- Rank: mission work above chores (tiers 1-2), below needs (3+).
local Tasks=require("robot/tasks")
assert(Tasks.RankTier({id="gather",tier=1,origin={source="mission"}})==Mission.TIER)
assert(Tasks.RankTier({id="gather",tier=1,origin={source="local"}})==1)
assert(Tasks.RankTier({id="self_meal",tier=4,origin={source="survival"}})==4)
assert(Tasks.RankTier({id="harvest",tier=3,origin={source="mission"}})==3)
print("mission_layer ok")
