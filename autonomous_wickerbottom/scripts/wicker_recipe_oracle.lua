-- What a cooker makes from four ingredients, by the game's own recipe tests.
-- Check the active registry once per tick on demand. Never roll a product.
local function cooking() return require("cooking") end
local Oracle={}

-- cooking.lua keys three cooked meats under names that are not prefabs.
local toIngredient={cookedsmallmeat="smallmeat_cooked",cookedmonstermeat="monstermeat_cooked",cookedmeat="meat_cooked"}
local toPrefab={}
for prefab,name in pairs(toIngredient) do toPrefab[name]=prefab end
Oracle.ToIngredient,Oracle.ToPrefab=toIngredient,toPrefab

local memo,size={},0
local LIMIT=60000

local registries,tags,checked={},{},nil

local function changed(a,b)
    for k,v in pairs(a) do if b[k]~=v then return true end end
    for k in pairs(b) do if a[k]==nil then return true end end
end

local function refresh(cooker)
    local tick=GetTime and GetTime()
    local registry=cooking()
    if not tick or tick~=checked then
        checked=tick
        local current={}
        for name,info in pairs(registry.ingredients or {}) do
            local values={}
            for k,v in pairs(info.tags or {}) do values[k]=v end
            if not tags[name] or changed(values,tags[name]) then
                if size>0 then Oracle.Invalidate(nil,toPrefab[name] or name) end
            end
            current[name]=values
        end
        for name in pairs(tags) do
            if not current[name] then Oracle.Invalidate(nil,toPrefab[name] or name) end
        end
        tags=current
    end
    local old=registries[cooker]
    if tick and old and old.tick==tick then return end
    local current={}
    for id,r in pairs((registry.recipes or {})[cooker] or {}) do
        current[id]=table.concat({tostring(r),tostring(r.name),tostring(r.test),r.priority or 0,r.weight or 1},"/")
    end
    if old and changed(current,old.rows) then Oracle.Invalidate(cooker) end
    registries[cooker]={tick=tick,rows=current}
end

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
    refresh(cooker)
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
    refresh(cooker)
    if #prefabs~=4 then return {} end
    local sorted={prefabs[1],prefabs[2],prefabs[3],prefabs[4]}
    table.sort(sorted)
    return memo[cooker.."|"..table.concat(sorted,",")]
end

function Oracle.Predicted(cooker,names)
    local results=Oracle.Outcomes(cooker,names)
    local weight=0
    for _,r in ipairs(results) do weight=weight+(r.weight or 1) end
    local rows={}
    for _,r in ipairs(results) do
        rows[#rows+1]={product=r.name,priority=r.priority or 0,seconds=(r.cooktime or 1)*TUNING.BASE_COOK_TIME,
            probability=weight>0 and (r.weight or 1)/weight or nil,health=r.health,hunger=r.hunger,sanity=r.sanity}
    end
    return rows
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

function Oracle.Reset()
    memo,size,registries,tags,checked={},0,{},{},nil
end
return Oracle
