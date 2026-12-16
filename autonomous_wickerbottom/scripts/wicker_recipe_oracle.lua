-- What a cooker makes from four ingredients, by the game's own recipe tests.
-- The answer for one cooker and one multiset of names never changes during a
-- session, so it is remembered: a planner may ask the same question thousands
-- of times while the pantry changes and only pays for each set once.
-- The game's cooking module, read at call time (it is loaded with the world).
local function cooking() return require("cooking") end
local Oracle={}

-- cooking.lua keys three cooked meats under names that are not prefabs.
local toIngredient={cookedsmallmeat="smallmeat_cooked",cookedmonstermeat="monstermeat_cooked",cookedmeat="meat_cooked"}
local toPrefab={}
for prefab,name in pairs(toIngredient) do toPrefab[name]=prefab end
Oracle.ToIngredient,Oracle.ToPrefab=toIngredient,toPrefab

local memo,size={},0
local LIMIT=60000

function Oracle.IsIngredient(prefab)
    return type(prefab)=="string" and cooking().ingredients[toIngredient[prefab] or prefab]~=nil
end

-- The recipes the stewer can pick from. Like vanilla CalculateRecipe, a
-- zero-weight candidate is never chosen while another candidate exists.
local function compute(cooker,prefabs)
    local names,tags={},{}
    local ingredients=cooking().ingredients
    for _,prefab in ipairs(prefabs) do
        local name=toIngredient[prefab] or prefab
        local info=ingredients[name]
        if not info then return {} end
        names[name]=(names[name] or 0)+1
        for tag,value in pairs(info.tags) do tags[tag]=(tags[tag] or 0)+value end
    end
    local candidates=GetCandidateRecipes(cooker,{names=names,tags=tags})
    local outcomes={}
    for _,recipe in ipairs(candidates) do
        if (recipe.weight or 1)>0 then outcomes[#outcomes+1]=recipe end
    end
    return #outcomes>0 and outcomes or candidates
end

-- Returns the list of possible recipes (empty when nothing can be made) and
-- whether the answer was already known.
function Oracle.Outcomes(cooker,prefabs)
    if #prefabs~=4 then return {},true end
    local sorted={prefabs[1],prefabs[2],prefabs[3],prefabs[4]}
    table.sort(sorted)
    local key=cooker.."|"..table.concat(sorted,",")
    local hit=memo[key]
    if hit then return hit,true end
    hit=compute(cooker,sorted)
    if size>=LIMIT then memo,size={},0 end
    memo[key],size=hit,size+1
    return hit,false
end

-- The remembered answer, or nil when it would have to be worked out.
function Oracle.Known(cooker,prefabs)
    if #prefabs~=4 then return {} end
    local sorted={prefabs[1],prefabs[2],prefabs[3],prefabs[4]}
    table.sort(sorted)
    return memo[cooker.."|"..table.concat(sorted,",")]
end

function Oracle.Names(outcomes)
    local names={}
    for i,r in ipairs(outcomes) do names[i]=r.name end
    return names
end

-- A four-slot cooker she can operate. Warly's master cookware is his alone.
function Oracle.IsCooker(actor,pot)
    return pot.components.stewer and pot.components.container and (cooking().recipes or {})[pot.prefab]
        and pot.components.container:GetNumSlots()==4 and (not pot:HasTag("mastercookware") or actor:HasTag("masterchef"))
end

-- Only used by standalone previews and older clients without a server catalog.
Oracle.DefaultCookers={"cookpot","archive_cookpot"}

-- Recipe changes can alter competition for every combination in one
-- cooker. An ingredient definition change affects only sets containing it.
function Oracle.Invalidate(cooker,ingredient)
    for key in pairs(memo) do
        local pot,items=key:match("^([^|]+)|(.+)$")
        if (not cooker or cooker==pot) and
            (not ingredient or (","..items..","):find(","..ingredient..",",1,true)) then
            memo[key],size=nil,size-1
        end
    end
end

function Oracle.Reset() memo,size={},0 end
return Oracle
