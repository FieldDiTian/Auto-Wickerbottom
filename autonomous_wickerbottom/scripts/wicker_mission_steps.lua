-- Generic mission-step skill (E11). The current mission node's steps
-- (robot/steps, data in robot/mission_steps) become one vanilla action at
-- a time through the usual path: this module observes and offers the
-- mission_step option, wicker_decision ranks it with the mission source
-- (tier 2.5: above chores, below needs, danger and the Guide), and the
-- worker submits the action through the house helpers, which use the
-- player's own action picker. A step counts as done only when its rule
-- reads true from vanilla state.
--
-- Where the target is comes from what she has seen: entities in sight
-- now, then places remembered in the atlas (wicker_mission_facts places
-- and the atlas's named points). With neither she asks for exploration
-- (wicker_explore) instead of waiting where she stands.
--
-- Two kinds of step are handed to an existing entry instead of being
-- walked here. A craft step is made by wicker_knowledge (the vanilla
-- builder), which also fetches from the stores and uses a station at
-- home; this skill only brings her beside a station that is elsewhere. A
-- travel step asks the cave expedition (wicker_bulb_expedition) for a
-- round trip: it owns the sinkhole, the light and food budget, the cave
-- walking and the way back, and what she sees down there comes home in
-- the atlas, where the step's rule can then be read.
local Steps=require("robot/steps")
local Mission=require("robot/mission")
local Facts=require("wicker_mission_facts")
local CraftGoal=require("robot/craft_goal")
local Skill={}
Skill.PERIOD=1                  -- seconds an observation is reused
Skill.PREFIX="mission-step "    -- marks this skill's exploration request
Skill.TOOL={MINE="pickaxe",CHOP="axe",HAMMER="hammer",DIG="shovel"}

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end
local function shard() return TheWorld:HasTag("cave") and "cave" or "surface" end

local function nodeByID(line,id)
    for _,l in ipairs(Mission.Lines) do
        if not line or l.id==line then
            local node=Mission.Nodes(l).byID[id]
            if node then return node end
        end
    end
end

-- The node being carried out: the stage's focus (robot/mission.Carry).
function Skill.Node(stage)
    if type(stage)~="table" or stage.status~="active" or stage.skill~=Steps.SKILL then return nil end
    local node=nodeByID(stage.line,stage.focus or stage.node)
    return node and node.steps and node or nil
end

local function memory(h)
    h.stepMemory=h.stepMemory or {}
    return h.stepMemory
end

local function say(h,text)
    if text~=h.stepSaid then
        h.stepSaid=text
        print("[Wickerbot] STEP "..text)
    end
end

-- Exploration: asked once per reason, withdrawn when the step no longer
-- needs it. A request from the Guide, the adviser or the opening stays:
-- she is already walking to new ground.
local function want(reason)
    local o=owner()
    local text=Skill.PREFIX..reason
    local w=o.exploreWant
    if w and w.reason==text then return end
    if w and w.reason and not w.reason:match("^mission") then return end
    require("wicker_explore").Want(text)
end
local function unwant()
    local o=owner()
    local w=o and o.exploreWant
    if w and w.reason and w.reason:sub(1,#Skill.PREFIX)==Skill.PREFIX then require("wicker_explore").Done() end
end

-- A journey to the other shard: a standing request the expedition reads.
-- Recomputed at every observation and never saved, like the step cursor.
local function wantTrip(node,index,step,reason)
    local o=owner()
    local t=o.missionTrip
    if t and t.node==node.id and t.index==index then t.reason=reason return end
    o.missionTrip={line=o.missionStage and o.missionStage.line,node=node.id,index=index,shard=step.shard,reason=reason}
end
local function unwantTrip()
    local o=owner()
    if o then o.missionTrip=nil end
end
-- For the expedition: the journey wanted to `where`, or nil.
function Skill.TripWanted(where)
    local o=owner()
    local t=o and o.missionTrip
    return t and t.shard==where and t or nil
end

local function carried(actor,prefab)
    local _,n=actor.components.inventory:Has(prefab,1,true)
    return n or 0
end

local function recipeOf(prefab)
    local r=GetValidRecipe(prefab)
    return r and {ingredients=r.ingredients,numtogive=r.numtogive} or nil
end

local function view(h,s)
    local actor=h.actor
    local pos=actor:GetPosition()
    return {shard=shard(),
        has=function(prefab) return carried(actor,prefab) end,
        -- Stock counts what she carries too: only the rest is in a store.
        stock=function(prefab)
            if not (s.home and h.counts) then return 0 end
            return (h:counts()[prefab] or 0)-carried(actor,prefab)
        end,
        seen=function(t) return Facts.InSight(actor,t.prefab) end,
        places=function(t) return Facts.Places(t.prefab,pos) end,
        -- The same planner the agenda's crafts use: a fetch from the
        -- stores, a walk to a station at home or the craft itself.
        craftable=function(product)
            local step,why=require("wicker_knowledge").Plan(h,product,false)
            return step~=nil,why
        end,
        short=function(product)
            local counts=h.counts and h:counts() or {}
            local needs=CraftGoal.Needs(product,counts,recipeOf)
            if not needs then return nil end
            return (CraftGoal.Short(needs,counts))
        end}
end

local function record(node,index,status,reason)
    local o=owner()
    if not o then return end
    local step=index and node.steps[index]
    o.missionStep={node=node.id,index=index,of=#node.steps,op=step and step.op,action=step and step.action,
        product=step and step.product,shard=step and step.shard,status=status,reason=reason}
end

local function observe(h,s,node)
    local reader=Facts.Reader(h.actor)
    if not reader then return nil,"no atlas" end
    local function check(rule) return Mission.Rule(rule,reader) end
    local index,status=Steps.Current(node.steps,check)
    if not index then
        unwant();unwantTrip()
        record(node,nil,"complete","every step is met; the node's own criterion decides")
        return nil,"steps complete"
    end
    local step,key=node.steps[index],Steps.Key(node.id,index)
    local tag=string.format("%s#%d %s",node.id,index,step.action or step.op)
    if status=="unreadable" then
        unwant();unwantTrip()
        record(node,index,"blocked","the step's criterion cannot be read on this shard")
        say(h,tag.." blocked: criterion unreadable here")
        return nil,"step criterion unreadable here"
    end
    local held,left,failures=Steps.Blocked(memory(h),key,GetTime())
    if held then
        unwant();unwantTrip()
        record(node,index,"backoff",held)
        say(h,string.format("%s held: %s (failures=%d)",tag,held,failures or 0))
        return nil,string.format("%s; retry in %ds",held,math.ceil(left))
    end
    if s.danger or s.playerOrder or s.moveOrder then return nil,"busy" end
    local intent=Steps.Plan(step,view(h,s))
    if intent.kind~="trip" then unwantTrip() end
    if intent.kind=="trip" then
        unwant()
        -- Only the cave round trip from a surface home exists so far.
        if intent.shard~="cave" then
            record(node,index,"blocked","no journey to the "..intent.shard.." shard from here yet")
            say(h,tag.." blocked: no journey to the "..intent.shard.." shard from here yet")
            return nil,"no journey to the "..intent.shard.." shard from here yet"
        end
        local reason=intent.reason..(h.missionTripWait and ": "..tostring(h.missionTripWait) or "")
        wantTrip(node,index,step,intent.reason)
        record(node,index,"trip",reason)
        say(h,tag.." trip: "..reason)
        return nil,reason
    end
    record(node,index,intent.kind,intent.reason)
    if intent.kind=="explore" then
        want(node.id..": "..intent.reason)
        say(h,tag.." explore: "..intent.reason)
        return nil,"exploring to "..intent.reason
    end
    unwant()
    if intent.kind=="forget" then
        Facts.ForgetPlace(step.target.prefab,intent.place)
        say(h,tag.." forget: "..intent.reason)
        return nil,intent.reason
    end
    if intent.kind=="need" or intent.kind=="blocked" or intent.kind=="watch" or intent.kind=="seek" then
        say(h,tag.." "..intent.kind..": "..intent.reason)
        return nil,intent.reason
    end
    local plan={kind=intent.kind,node=node.id,index=index,key=key,step=step,tag=tag,reason=intent.reason}
    if intent.kind=="act" or intent.kind=="approach" then
        plan.candidates=intent.candidates
        plan.entity,plan.distance=intent.candidates[1].entity,intent.candidates[1].distance
    elseif intent.kind=="walk" then
        local x,z=Steps.Approach(h.actor:GetPosition(),intent.place)
        plan.point,plan.distance=Vector3(x,0,z),intent.place.distance
    elseif intent.kind=="craft" then
        plan.product,plan.distance=intent.product,0
    else -- fetch
        plan.distance=s.homeDistance or 0
    end
    say(h,tag.." "..intent.kind..": "..intent.reason)
    return plan
end

-- Observation: the next executable move of the current node's step, or
-- nil and why (complete, held by backoff, needs an item, exploring).
function Skill.Observe(h,s)
    local o=owner()
    local node=o and Skill.Node(o.missionStage)
    if not node then
        unwant();unwantTrip()
        if o then o.missionStep=nil end
        h.stepCache=nil
        return nil
    end
    local now=GetTime()
    local c=h.stepCache
    if c and c.node==node.id and c.home==s.home and now-c.at<Skill.PERIOD and now>=c.at then return c.plan,c.why end
    local plan,why=observe(h,s,node)
    h.stepCache={at=now,node=node.id,home=s.home,plan=plan,why=why}
    return plan,why
end
function Skill.Forget(h) h.stepCache=nil end

-- The expedition reports a finished round trip (mission is the request it
-- left with). A trip that came home without the step's rule holding backs
-- the step off, so she does not turn round at the hearth and go again.
function Skill.TripEnded(h,mission,reason)
    Skill.Forget(h)
    local node=mission and nodeByID(mission.line,mission.node)
    local step=node and node.steps and node.steps[mission.index]
    if not step then return end
    Facts.Refresh()
    local reader=Facts.Reader(h.actor)
    local met=reader and Mission.Rule(step.done,reader)==true
    local tag=string.format("%s#%d %s",node.id,mission.index,step.op)
    if met then
        Steps.Clear(memory(h),Steps.Key(node.id,mission.index))
        print(string.format("[Wickerbot] STEP %s %s done=true",tag,tostring(step.shard)))
    else
        local m=Steps.Fail(memory(h),Steps.Key(node.id,mission.index),
            "the "..tostring(step.shard).." trip came back without it ("..tostring(reason)..")",GetTime(),Steps.TRIP_BACKOFF)
        print(string.format("[Wickerbot] STEP %s failed: %s (retry in %ds, failures=%d)",tag,m.reason,m.wait,m.n))
    end
    require("wicker_mission").Update(true)
end

-- Worker: submit the plan's vanilla action and read its outcome.
function Skill.Work(h,plan)
    Skill.Forget(h)
    local actor=h.actor
    local step,key,mem=plan.step,plan.key,memory(h)
    local function check(rule)
        local reader=Facts.Reader(actor)
        return reader and Mission.Rule(rule,reader)
    end
    -- Still this node, and the step's rule is not met yet.
    local function open()
        local o=owner()
        local stage=o and o.missionStage
        return stage~=nil and stage.status=="active" and (stage.focus or stage.node)==plan.node
            and check(step.done)~=true
    end
    local function fail(reason)
        local m=Steps.Fail(mem,key,reason,GetTime())
        print(string.format("[Wickerbot] STEP %s failed: %s (retry in %ds, failures=%d)",plan.tag,reason,m.wait,m.n))
    end
    if not open() then return false end
    if plan.kind=="walk" then
        local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.wickerStep="STEP_WALK"
        -- The walk runs to its end even with the target in sight: a walk
        -- cut short reads as a failed action and hands her to another
        -- task (first server run, 2026-12-18). It ends a few steps short
        -- of the place; the next observation acts on what she sees there.
        act.validfn=open
        h.submit(act,function() fail("could not walk to where it was seen") end)
        return true
    end
    if plan.kind=="approach" then
        -- Close enough for the vanilla builder to take the station as its
        -- prototyper; the next observation then finds the recipe makeable.
        local station=plan.entity
        if not station:IsValid() then return false end
        local position=station:GetPosition()
        local heading=station:GetAngleToPoint(actor.Transform:GetWorldPosition())*DEGREES
        local offset=FindWalkableOffset(position,heading,math.min(1.5,TUNING.RESEARCH_MACHINE_DIST/2),12,false,false)
        if not offset then
            fail("no place to stand beside "..station.prefab)
            return false,"no place to stand beside the station"
        end
        local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,position+offset)
        act.wickerStep="STEP_WALK"
        act.validfn=function() return open() and station:IsValid() end
        h.submit(act,function() fail("could not reach "..station.prefab) end)
        return true
    end
    if plan.kind=="craft" then
        local result,reason,delay,signal=require("wicker_knowledge").Craft(h,step.product,false,open)
        if result then return result,reason,delay,signal end
        -- Her craft question is out: the brain parks the task until the
        -- player answers. Asking is not a failed step.
        if h.awaitCraft then return false,"waiting for crafting permission" end
        fail("the builder could not make "..step.product)
        return false,"the step's product could not be made"
    end
    if plan.kind=="fetch" then
        local result=h:fetch(step.item,step.count or 1,open)
        if result then return result end
        fail("could not take "..step.item.." from the stores")
        return false,"step item not reachable in the stores"
    end
    local wanted=ACTIONS[step.action]
    if step.op=="work" then
        -- The house helper finds, fetches or makes the tool and works the
        -- target; the step's rule decides when the work is done.
        for _,c in ipairs(plan.candidates or {}) do
            local target=c.entity
            if target:IsValid() then
                local acted,reason,delay,signal=h:work(target,wanted,Skill.TOOL[step.action],open)
                if acted then return acted,reason,delay,signal end
            end
        end
        fail("could not "..step.action.." "..table.concat(step.target.prefab,"/"))
        return false,"the step's work is not available"
    end
    local item=step.item and h:held(step.item) or nil
    if step.item and not item then return false end
    local before=step.item and carried(actor,step.item) or nil
    for _,c in ipairs(plan.candidates or {}) do
        local target=c.entity
        if target:IsValid() and h:action(target,wanted,item,open,function()
            -- The outcome, from vanilla state: the step's rule now reads
            -- true, or the item was taken. A fresh read, not the cache.
            Facts.Refresh()
            local met=check(step.done)==true
            local used=before~=nil and carried(actor,step.item)<before
            if met or used then
                Steps.Clear(mem,key)
                print(string.format("[Wickerbot] STEP %s %s done=%s",plan.tag,target.prefab,tostring(met)))
                require("wicker_mission").Update(true)
                return true
            end
            if step.op=="interact" then
                local m=Steps.Await(mem,key,step.action.." on "..target.prefab,GetTime())
                print(string.format("[Wickerbot] STEP %s %s: %s",plan.tag,target.prefab,m.reason))
                return m.awaits~=0
            end
            fail(step.action.." on "..target.prefab.." changed nothing")
            return false
        end,"STEP_"..step.action) then
            return true
        end
    end
    fail("no "..step.action.." offered by "..table.concat(step.target.prefab,"/"))
    return false,"the step's action is not available"
end

return Skill
