-- Mission layer (E02). One Boss line advances node by node. A node keeps
-- the stable guide ID (robot/guide_index), its parent and prerequisite,
-- the materials listed in the index, a completion criterion that reads
-- only vanilla persistent state or world events, the skill in charge,
-- the retry rule and whether the fight needs a commitment (E01).
-- Pure: criteria are data, and the caller supplies the reader.
local Mission={TIER=2.5}
local STEP_SKILL=require("robot/steps").SKILL

-- The lines in the order the endgame route takes them (DEVELOPMENT_PLAN).
Mission.Lines={
    {id="celestial",prefix="celestial_C",goal="B",final="celestial_C104"},
    {id="shadow",prefix="shadow_S",goal="C",final="shadow_S094"},
}

-- Facts the index does not carry. A node without a readable criterion
-- stays "unverified" and blocks the line rather than counting a submitted
-- action as completion.
--   done.world/call[/atLeast]  a TheWorld component query (persistent)
--   done.event                 a world event, recorded when observed
--   done.hermit=task           the Crabby Hermit's friendlevels task flag
--   done.hermitLevel=n         her friendship level
--   done.recipe=name           the recipe is known (a blueprint was read)
-- E08: every other node takes its rule from robot/mission_criteria
-- (generated from the handbook's completion data, references only).
-- Hermit task numbers are prefabs/hermitcrab.lua's TASKS enum.
local function hermit(task) return {done={hermit=task}} end
Mission.Overlay={
    celestial_C034={done={hermitLevel=10}},
    celestial_C035=hermit(4),  -- PLANT_FLOWERS
    celestial_C036=hermit(5),  -- REMOVE_JUNK
    celestial_C037=hermit(6),  -- PLANT_BERRIES
    celestial_C038=hermit(7),  -- FILL_MEATRACKS
    celestial_C039=hermit(8),  -- GIVE_HEAVY_FISH
    celestial_C040=hermit(9),  -- REMOVE_LUREPLANT
    celestial_C041=hermit(10), -- GIVE_UMBRELLA
    celestial_C042=hermit(11), -- GIVE_PUFFY_VEST
    celestial_C043=hermit(12), -- GIVE_FLOWER_SALAD
    celestial_C044=hermit(14), -- GIVE_BIG_WINTER (ice bream)
    celestial_C045=hermit(15), -- GIVE_BIG_SUMMER (scorching sunfish)
    celestial_C046=hermit(16), -- GIVE_BIG_SPRING (bloomfin tuna)
    celestial_C047=hermit(17), -- GIVE_BIG_AUTUM (fallounder)
    -- Either blueprint method ends with the recipe known.
    celestial_C050={done={recipe="ruinsrelic_chair"}},
    celestial_C053={done={recipe="ruinsrelic_chair"}},
    celestial_C106={done={recipe="winch"}},
    celestial_C073={done={world="moonstormmanager",call="GetCelestialChampionsKilled",atLeast=1},
        skill="boss_fight",retry="reengage",commit=true},
    celestial_C104={done={world="wagboss_tracker",call="IsWagbossDefeated"},
        skill="boss_fight",retry="reengage",commit=true},
    shadow_S094={done={event="ms_defeated_shrouden"},skill="boss_fight",retry="reengage",commit=true},
}

local function number(id) return tonumber(id:match("(%d+)$")) or 0 end

local cache={}
-- Ordered nodes of one line. Within a parent, each node waits for the one
-- before it; the first child waits for whatever its parent waits for.
function Mission.Nodes(line,index,overlay)
    local key=not index and line.id or nil
    if key and cache[key] then return cache[key] end
    local criteria=not index and require("robot/mission_criteria") or Mission.TestCriteria
    -- E11: step data (robot/mission_steps) says how a node is carried out.
    local stepData=not index and require("robot/mission_steps") or Mission.TestSteps or {}
    index=index or require("robot/guide_index")
    overlay=overlay or Mission.Overlay
    local ids={}
    for id,row in pairs(index) do
        if id:sub(1,#line.prefix)==line.prefix and id:sub(#line.prefix+1):match("^%d+$")
            and (row[2]=="task" or row[2]=="group") then ids[#ids+1]=id end
    end
    table.sort(ids,function(a,b) return number(a)<number(b) end)
    -- Tree order: a parent, then its children (appended sub-items such as
    -- C105 under C024 stay with their parent, not after the final node).
    local member,children,roots={},{},{}
    for _,id in ipairs(ids) do member[id]=true end
    for _,id in ipairs(ids) do
        local parent=index[id][3]
        if parent~="" and member[parent] then
            children[parent]=children[parent] or {}
            table.insert(children[parent],id)
        else
            roots[#roots+1]=id
        end
    end
    local nodes,byID,last={},{},{}
    local function visit(id,parent)
        local row=index[id]
        local extra=overlay[id] or {}
        -- Within a parent each node waits for the one before it; the first
        -- child waits for whatever its parent waits for.
        local prior=last[parent or ""]
        if not prior and parent then prior=byID[parent].prereq end
        local rule=criteria and criteria[id]
        local steps=extra.steps or stepData[id]
        local node={id=id,index=#nodes+1,kind=row[2],parent=parent,prereq=prior,materials=row[4] or {},
            rewards=row[5] or {},done=extra.done or rule and {rule=rule} or nil,
            skill=extra.skill or steps and STEP_SKILL or "unassigned",steps=steps,
            retry=extra.retry or "replan",commit=extra.commit or false}
        nodes[node.index],byID[id]=node,node
        last[parent or ""]=id
        for _,child in ipairs(children[id] or {}) do visit(child,id) end
    end
    for _,id in ipairs(roots) do visit(id,nil) end
    nodes.byID=byID
    if key then cache[key]=nodes end
    return nodes
end

-- The materials a node asks for, as {prefab=count}. Unquantified inputs
-- (false) and placeholder choices name no count and add nothing.
function Mission.Targets(node)
    local out={}
    for _,m in ipairs(node.materials or {}) do
        local prefab,n=m[1],m[2]
        local alt=m[4] and m[4][1]
        if prefab:match("^choice_") and alt then prefab,n=alt[1],alt[2] end
        if type(n)=="number" and n>0 and not prefab:match("^choice_") then
            out[prefab]=math.max(out[prefab] or 0,m[3] and 1 or n)
        end
    end
    return out
end

function Mission.Gaps(targets,counts)
    local gaps={}
    for prefab,n in pairs(targets) do
        local gap=n-((counts or {})[prefab] or 0)
        if gap>0 then gaps[prefab]=gap end
    end
    return gaps
end

local function actionable(node)
    return node.kind=="task" or next(Mission.Targets(node))~=nil
end

-- The current stage of a line. check(criterion) returns true, false, or
-- nil when it cannot be read here (another shard). A later node already
-- complete covers everything before it: a cleared world skips its past.
function Mission.Stage(line,nodes,check)
    local latest=0
    for i,node in ipairs(nodes) do
        if node.done and check(node.done)==true then latest=i end
    end
    local final=nodes.byID[line.final]
    if final and final.index<=latest then return {line=line.id,status="archived"} end
    for i=latest+1,#nodes do
        local node=nodes[i]
        if actionable(node) then
            if not node.done or node.done.rule and not Mission.Verifiable(node.done.rule) then
                return {line=line.id,node=node.id,status="unverified",commit=node.commit}
            end
            local state=check(node.done)
            if state==nil then return {line=line.id,node=node.id,status="unreadable",commit=node.commit} end
            if state==false then
                return {line=line.id,node=node.id,status="active",targets=Mission.Targets(node),
                    skill=node.skill,retry=node.retry,commit=node.commit}
            end
        end
    end
    return {line=line.id,status="archived"}
end

-- One line at a time: the first not archived. No scheduling between lines.
function Mission.Current(check,index)
    for _,line in ipairs(Mission.Lines) do
        local stage=Mission.Stage(line,Mission.Nodes(line,index),check)
        if stage.status~="archived" then return stage end
    end
    return {status="archived"}
end

-- E11: the node to carry out for an active stage. A group is a stage for
-- its materials, but it is done through its tasks: the focus is the first
-- task below it that is not met. A task stage is its own focus.
function Mission.Focus(nodes,stage,check)
    local node=stage.status=="active" and stage.node and nodes.byID[stage.node]
    if not node then return nil end
    if node.kind~="group" then return node end
    for i=node.index+1,#nodes do
        local n=nodes[i]
        local inside,p=false,n.parent
        while p do
            if p==node.id then inside=true break end
            p=nodes.byID[p].parent
        end
        if not inside then break end
        if n.kind=="task" and not (n.done and check(n.done)==true) then return n end
    end
    return node
end

-- Fill an active stage with what carrying it out takes: the focus node,
-- its skill, the focus node's own materials and the items its remaining
-- steps use. The materials still reach the planners as stage targets.
-- recipe(product) -> {prefab=n} expands what a craft step makes into raw
-- materials (optional). A node whose criterion cannot be read on this
-- shard is still carried out when its current step is a journey there:
-- going is how the criterion gets read.
function Mission.Carry(nodes,stage,check,recipe)
    local Steps=require("robot/steps")
    local function rule(r) return check({rule=r}) end
    if stage.status=="unreadable" and stage.node then
        local node=nodes.byID[stage.node]
        local index=node and node.steps and Steps.Current(node.steps,rule)
        if index and node.steps[index].op=="travel" then
            stage.status,stage.travel="active",node.steps[index].shard
            stage.targets,stage.retry=Mission.Targets(node),node.retry
        end
    end
    local focus=Mission.Focus(nodes,stage,check)
    if not focus then return stage end
    stage.focus,stage.skill=focus.id,focus.skill
    local targets=stage.targets
    local function raise(list)
        for prefab,n in pairs(list) do targets[prefab]=math.max(targets[prefab] or 0,n) end
    end
    if focus.id~=stage.node then raise(Mission.Targets(focus)) end
    if focus.steps then
        local index=Steps.Current(focus.steps,rule)
        stage.step=index
        if index then raise(Steps.Needs(focus.steps,index,recipe)) end
    end
    return stage
end

-- Rules no reader can judge from vanilla state.
local OPAQUE={observation=true,unsupported=true,deconstruct=true}
function Mission.Verifiable(rule)
    local kind=rule[1]
    if kind=="any" or kind=="all" then
        for _,r in ipairs(rule[2]) do
            if Mission.Verifiable(r) then return true end
        end
        return false
    end
    return not OPAQUE[kind]
end

-- Judge a generated rule. facts answers each kind with true, false or nil
-- (cannot be read here: another shard, or no vanilla state). any: true
-- when one part is true, false when all are false; all: false when one
-- part is false, true when all are true; otherwise nil.
function Mission.Rule(rule,facts)
    local kind=rule[1]
    if kind=="any" or kind=="all" then
        local unknown=false
        for _,r in ipairs(rule[2]) do
            local v=Mission.Rule(r,facts)
            if v==nil then unknown=true
            elseif kind=="any" and v then return true
            elseif kind=="all" and not v then return false end
        end
        if unknown then return nil end
        return kind=="all"
    end
    if OPAQUE[kind] or not facts then return nil end
    if kind=="inventory" then return facts.inventory(rule[2],rule[3] or 1) end
    if kind=="discover" then return facts.discovered(rule[2],rule[3]) end
    if kind=="state" then return facts.state(rule[2],rule[3] or {}) end
    if kind=="biome" then return facts.biome(rule[2],rule[3] or {},rule[4] or {}) end
    if kind=="killed" then return facts.killed(rule[2]) end
    if kind=="sanity_below" then return facts.sanityBelow(rule[2]) end
    if kind=="recipe" then return facts.recipe(rule[2]) end
    if kind=="event" then return facts.event(rule[2],rule[3]) end
    return nil
end

-- Read a criterion. world(name) returns a TheWorld component or nil;
-- events is the record of observed world events; facts reads rules.
function Mission.Read(c,world,events,facts)
    if c.rule then return Mission.Rule(c.rule,facts) end
    if c.hermit or c.hermitLevel then return facts and facts.hermit(c.hermit,c.hermitLevel) end
    if c.recipe then return facts and facts.recipe(c.recipe) end
    if c.event then return (events or {})[c.event]~=nil end
    local comp=world(c.world)
    local f=comp and comp[c.call]
    if not f then return nil end
    local v=f(comp)
    if c.atLeast then return (v or 0)>=c.atLeast end
    return v==true
end

-- The world events any criterion waits for.
function Mission.Events()
    local out={}
    for _,extra in pairs(Mission.Overlay) do
        if extra.done and extra.done.event then out[#out+1]=extra.done.event end
    end
    table.sort(out)
    return out
end

return Mission
