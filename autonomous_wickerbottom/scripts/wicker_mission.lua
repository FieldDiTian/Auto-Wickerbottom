-- Live side of the mission layer (robot/mission). Each brain step it reads
-- the criteria from vanilla components and the world events seen on this
-- shard, and publishes the current stage on the survivor component. The
-- stage's material targets reach the planners through robot/goals and
-- wicker_stock as the `mission` source. Nothing here starts an action.
local Mission=require("robot/mission")
local Runtime={}
local attached=setmetatable({},{__mode="k"})

local function survivor() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end

-- Record each criterion event once it actually fires on this shard.
local function attach(s)
    if attached[TheWorld] or not TheWorld.ListenForEvent then return end
    attached[TheWorld]=true
    for _,event in ipairs(Mission.Events()) do
        TheWorld:ListenForEvent(event,function()
            local owner=survivor()
            if not owner then return end
            owner.missionEvents=owner.missionEvents or {}
            if not owner.missionEvents[event] then
                owner.missionEvents[event]={day=TheWorld.state.cycles}
                print("[Wickerbot] MISSION event "..event.." day="..tostring(TheWorld.state.cycles))
            end
        end)
    end
end

local facts
function Runtime.Check(c)
    local s=survivor()
    return Mission.Read(c,function(name) return TheWorld.components[name] end,s and s.missionEvents,facts)
end

-- E11: the raw materials of what a craft step makes, expanded the same
-- way as the agenda's craft goals (robot/craft_goal), so the stage
-- targets carry them to the existing gathering chores.
function Runtime.Recipe(product)
    if not GetValidRecipe then return nil end
    return require("robot/craft_goal").Needs(product,{},function(prefab)
        local r=GetValidRecipe(prefab)
        return r and {ingredients=r.ingredients,numtogive=r.numtogive} or nil
    end)
end

-- E08 criteria scan entities and fact tables: judge the line every few
-- seconds, not every brain step.
Runtime.PERIOD=3
local last
function Runtime.Update(refresh)
    local s=survivor()
    if not s then return end
    attach(s)
    local now=GetTime and GetTime() or 0
    if not refresh and last and s.missionStage and GetTime and now-last<Runtime.PERIOD then return s.missionStage end
    last=now
    facts=require("wicker_mission_facts").Reader(s.actor)
    local stage=Mission.Current(Runtime.Check)
    -- E11: the node to carry out (a group's first unmet task), its skill
    -- and the items its remaining steps use.
    local nodes=Runtime.Nodes(stage)
    if nodes then Mission.Carry(nodes,stage,Runtime.Check,Runtime.Recipe) end
    facts=nil
    local old=s.missionStage
    if not old or old.node~=stage.node or old.status~=stage.status or old.focus~=stage.focus then
        print(string.format("[Wickerbot] MISSION %s %s %s%s",tostring(stage.line),tostring(stage.node),stage.status,
            stage.focus and stage.focus~=stage.node and " focus="..stage.focus.." skill="..tostring(stage.skill)
            or stage.skill and " skill="..stage.skill or ""))
    end
    -- E09: a node met in play is a relay point. The test harness
    -- (playtest/relay.py) saves the world when it reads this line.
    if old and old.node and old.node~=stage.node and old.line==stage.line and Runtime.Advanced(old,stage) then
        print(string.format("[Wickerbot] RELAY %s %s day=%d version=%s",tostring(old.line),old.node,
            TheWorld.state and TheWorld.state.cycles or 0,tostring(Runtime.VERSION)))
    end
    s.missionStage=stage
    Runtime.Explore(stage)
    return stage
end

-- E06: a stage waiting to find something on this shard (a discover rule
-- no sighting has met) asks for frontier exploration; any other stage
-- withdraws the mission's request (a Guide request stays).
local function wanted(rule,shard,out)
    local kind=rule[1]
    if kind=="any" or kind=="all" then
        for _,r in ipairs(rule[2]) do wanted(r,shard,out) end
    elseif kind=="discover" and (not rule[3] or rule[3]==shard) then
        for _,p in ipairs(rule[2]) do out[#out+1]=p end
    elseif kind=="biome" and (not rule[2] or rule[2]==shard) then
        out[#out+1]="biome"
    end
    return out
end
function Runtime.Explore(stage)
    local owner=survivor()
    if not owner or not TheWorld.HasTag then return end
    local shard=TheWorld:HasTag("cave") and "cave" or "surface"
    local nodes=Runtime.Nodes(stage)
    -- E11: the node being carried out is the stage's focus. A node with
    -- steps asks for exploration itself, step by step
    -- (wicker_mission_steps, reason "mission-step ..."); this request
    -- then stands down, and a leftover step request is withdrawn once
    -- the focus has no steps.
    local node=nodes and nodes.byID[stage.focus or stage.node]
    local stepped=stage.status=="active" and node and node.steps~=nil
    local targets=not stepped and stage.status=="active" and node and node.done and node.done.rule
        and wanted(node.done.rule,shard,{}) or {}
    local want=owner.exploreWant
    if #targets>0 then
        local reason="mission "..node.id..": find "..table.concat(targets,"/")
        if not want or want.reason~=reason then require("wicker_explore").Want(reason) end
    elseif want and want.reason and (want.reason:match("^mission ")
        or not stepped and want.reason:match("^mission%-step ")) then
        require("wicker_explore").Done()
    end
end

-- The node list of the stage's line, or nil (archived).
function Runtime.Nodes(stage)
    for _,line in ipairs(Mission.Lines) do
        if line.id==stage.line then return Mission.Nodes(line) end
    end
end

-- The mod version for relay records (set by modmain from modinfo).
Runtime.VERSION="unknown"

-- True when the new stage lies after the old one on its line (a node met,
-- not a reload or a stage that became unreadable).
function Runtime.Advanced(old,stage)
    if stage.status=="archived" then return true end
    for _,line in ipairs(Mission.Lines) do
        if line.id==old.line then
            local nodes=Mission.Nodes(line)
            local a,b=nodes.byID[old.node],nodes.byID[stage.node]
            return a~=nil and b~=nil and b.index>a.index
        end
    end
    return false
end

-- The stage's own count for a prefab, or nil.
function Runtime.Target(prefab)
    local s=survivor()
    local stage=s and s.missionStage
    return stage and stage.targets and stage.targets[prefab] or nil
end

return Runtime
