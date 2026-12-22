-- Gather-to-craft goals (strategy S2). The agenda names items to own (a
-- spear and a log suit for spider hunting, a thermal stone before winter);
-- this module picks the first one not yet owned and expands its recipe into
-- raw materials. The glue (wicker_craft_goal) raises stock targets by those
-- materials so the gathering chores collect them, and claims them so fuel
-- and other crafts leave them alone until the item is made. Pure: recipes
-- and counts are passed in.
local CraftGoal={}

-- Made on the way from raw materials; everything else is gathered.
CraftGoal.INTERMEDIATE={rope=true,boards=true,cutstone=true,papyrus=true}

-- Raw materials for one `name`: {prefab=n}. Intermediates already held
-- (counts) are used first; the rest expand into their own recipes.
-- recipeOf(prefab) returns {ingredients={{type=,amount=}},numtogive=} or nil.
function CraftGoal.Needs(name,counts,recipeOf,intermediate)
    local plan=require("robot/resource_plan").Expand({{id=name,name=name}},counts,recipeOf,
        intermediate or CraftGoal.INTERMEDIATE)
    return plan.bills[1] and plan.due or nil
end

-- The first goal not owned. owned(name) is true when held or stored.
function CraftGoal.Pick(goals,owned)
    for _,name in ipairs(goals or {}) do
        if not owned(name) then return name end
    end
end

-- Still short: {prefab=missing}, and whether anything is short.
function CraftGoal.Short(needs,counts)
    local out,any={},false
    for prefab,n in pairs(needs or {}) do
        local m=n-(counts[prefab] or 0)
        if m>0 then out[prefab]=m;any=true end
    end
    return out,any
end

function CraftGoal.Describe(needs,counts)
    local have={}
    for prefab,n in pairs(needs or {}) do
        have[#have+1]=string.format("%s %d/%d",prefab,math.min(n,counts[prefab] or 0),n)
    end
    table.sort(have)
    return table.concat(have,", ")
end

-- Read from the survivor component (o): the current goal's count for a
-- prefab (o.craftGoal, written by wicker_craft_goal), or nil.
function CraftGoal.Target(o,prefab)
    local g=o and o.craftGoal
    return g and g.needs and g.needs[prefab] or nil
end

-- Units a fire must leave alone: the current goal's and the next base
-- structure's (o.settleTargets) materials. None in an emergency.
function CraftGoal.Claimed(o,prefab,urgent)
    if urgent or not o then return 0 end
    return (CraftGoal.Target(o,prefab) or 0)+(o.settleTargets and o.settleTargets[prefab] or 0)
end

return CraftGoal
