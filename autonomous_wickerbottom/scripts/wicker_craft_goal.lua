-- Gather to craft (strategy S2). The agenda's goals (wicker_strategy) are
-- items to own; the first one not owned is the current goal. Its raw
-- materials (robot/craft_goal) are added on top of the other stock targets
-- (wicker_stock), so the gathering chores collect them, and are claimed
-- against fuel: a fire only burns claimed logs, grass or twigs when it is
-- nearly out at night or she is freezing (wicker_fire_fuel). The first
-- base's next structure (wicker_settle) claims its materials the same way.
-- Once everything is in hand the craft_goal option makes the item.
local CraftGoal=require("robot/craft_goal")
local Goal={}
Goal.PERIOD=5

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end

local function recipeOf(prefab)
    local r=GetValidRecipe(prefab)
    return r and {ingredients=r.ingredients,numtogive=r.numtogive} or nil
end

local function owns(h,name)
    if h.strategyAgenda and h.strategyAgenda.hunt and (name=="spear" or name=="armorwood") then
        return require("wicker_spider_hunt").Supply(h,name)~=nil
    end
    local rain=require("wicker_rain_kit").Owns(h,name)
    if rain~=nil then return rain end
    return h:held(name)~=nil or (h:counts()[name] or 0)>0
end

Goal.Owns=owns

-- The current goal {name=,needs={prefab=n}} or nil, re-read every PERIOD.
function Goal.Current(h)
    local now=GetTime()
    local c=h.craftGoalMemo
    if c and now-c.at<Goal.PERIOD then return c.goal end
    local agenda=h.strategyAgenda
    local goal
    local name=agenda and CraftGoal.Pick(agenda.goals,function(n) return owns(h,n) end)
    if name then
        local needs=CraftGoal.Needs(name,h:counts(),recipeOf)
        if needs then goal={name=name,needs=needs} end
    end
    h.craftGoalMemo={at=now,goal=goal}
    local o=owner()
    if o then o.craftGoal=goal end
    return goal
end

function Goal.Forget(h) h.craftGoalMemo=nil end

-- Stock targets and fire claims read owner.craftGoal through
-- robot/craft_goal (Target, Claimed), which keeps those callers free of
-- this module's crafting imports.
local function say(h,text)
    if text~=h.craftGoalSaid then
        h.craftGoalSaid=text
        print("[Wickerbot] CRAFTGOAL "..text)
    end
end

-- A craft plan when the current goal can be made now, else nil and why.
function Goal.Observe(h,s)
    if not h.actor or not h.counts then return end
    local g=Goal.Current(h)
    if not g then return end
    if s.danger or s.playerOrder or s.moveOrder then return end
    -- She walked between the chests and the fire for four nights to make a
    -- thermal stone, and her mind went from 75 to 10 (E05). It waits for day.
    local mind=h.actor.components.sanity
    if TheWorld.state and TheWorld.state.isnight and mind and mind.GetPercent and mind:GetPercent()<.6 then return nil,g.name..": waiting for daylight" end
    local counts=h:counts()
    local short,any=CraftGoal.Short(g.needs,counts)
    local K=require("wicker_knowledge")
    local step,blocked=K.Plan(h,g.name,false)
    if step then
        say(h,"make "..g.name)
        return {kind="craft",name=g.name,reason="make "..g.name.." for the agenda"}
    end
    local why=g.name..": "..CraftGoal.Describe(g.needs,counts)..(any and "" or "; "..tostring(blocked or "no recipe access"))
    say(h,"gathering for "..why)
    return nil,why
end

function Goal.Work(h,plan)
    local name=plan.name
    local g=Goal.Current(h)
    if g and g.name==name then h.craftHold={at=GetTime(),needs=g.needs} end
    Goal.Forget(h)
    return require("wicker_knowledge").Craft(h,name,false,function()
        require("wicker_rain_kit").Forget(h)
        return not owns(h,name)
    end)
end

return Goal
