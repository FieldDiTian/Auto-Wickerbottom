-- A cook order may pin up to four crock-pot ingredients per dish. Four pins
-- fix the whole pot; fewer pins must all go in and her search fills the rest
-- from home stock. Shared by the cookbook screen (client) and the order (server).
local Pins={}
Pins.MAX=4
-- cooking.lua keys three cooked meats under names that are not prefabs.
local toIngredient={cookedsmallmeat="smallmeat_cooked",cookedmonstermeat="monstermeat_cooked",cookedmeat="meat_cooked"}
local toPrefab={}
for prefab,name in pairs(toIngredient) do toPrefab[name]=prefab end
local COOKERS={"cookpot","portablecookpot","archive_cookpot"}

local function cooking() return require("cooking") end
local function dishName(id) return STRINGS.NAMES[string.upper(id)] or id end

function Pins.IsIngredient(prefab)
    return type(prefab)=="string" and prefab:match("^[%w_]+$")~=nil
        and cooking().ingredients[toIngredient[prefab] or prefab]~=nil
end

-- Every ingredient prefab the crock pot accepts, for the picker.
function Pins.Ingredients()
    local list={}
    for name in pairs(cooking().ingredients) do
        local prefab=toPrefab[name] or name
        if prefab:match("^[%w_]+$") then list[#list+1]=prefab end
    end
    table.sort(list)
    return list
end

-- The dishes the stock recipe tests allow for exactly these four ingredients.
function Pins.Outcomes(list)
    local found,seen={},{}
    if #list~=Pins.MAX then return found end
    local names,tags={},{}
    for _,prefab in ipairs(list) do
        local name=toIngredient[prefab] or prefab
        local info=cooking().ingredients[name]
        if not info then return found end
        names[name]=(names[name] or 0)+1
        for tag,v in pairs(info.tags) do tags[tag]=(tags[tag] or 0)+v end
    end
    for _,cooker in ipairs(COOKERS) do
        for _,r in ipairs(GetCandidateRecipes(cooker,{names=names,tags=tags})) do
            if (r.weight or 1)>0 and not seen[r.name] then
                seen[r.name]=true
                found[#found+1]=r.name
            end
        end
    end
    return found
end

function Pins.Makes(list,dish)
    for _,name in ipairs(Pins.Outcomes(list)) do if name==dish then return true end end
    return false
end

-- Wire tokens: "dish" or "dish=a+b+c".
function Pins.Encode(dish,list)
    return list and #list>0 and dish.."="..table.concat(list,"+") or dish
end

function Pins.Split(tokens)
    if type(tokens)~="table" then return end
    local dishes,pins={},{}
    for i,token in ipairs(tokens) do
        local dish,rest=token:match("^([^=]+)=(.+)$")
        dish=dish or token
        if not dish:match("^[%w_%-]+$") then return end
        dishes[i]=dish
        if rest then
            local list={}
            for p in rest:gmatch("[^+]+") do list[#list+1]=p end
            if #list==0 or #list>Pins.MAX or table.concat(list,"+")~=rest then return end
            pins[dish]=list
        end
    end
    return dishes,pins
end

-- Server check of pins for the ordered dishes.
function Pins.Validate(pins,dishes)
    if pins==nil then return {} end
    if type(pins)~="table" then return nil,"食材无效 / Invalid ingredients" end
    local ordered={}
    for _,d in ipairs(dishes or {}) do ordered[d]=true end
    local clean={}
    for dish,list in pairs(pins) do
        if not ordered[dish] or type(list)~="table" or #list==0 or #list>Pins.MAX then
            return nil,"食材无效 / Invalid ingredients"
        end
        for _,p in ipairs(list) do
            if not Pins.IsIngredient(p) then return nil,"不能下锅的食材 / Not a crock pot ingredient: "..tostring(p) end
        end
        if #list==Pins.MAX and not Pins.Makes(list,dish) then
            return nil,"这四样做不出"..dishName(dish).." / These four ingredients do not make "..dishName(dish)
        end
        clean[dish]={unpack(list)}
    end
    return clean
end

-- The pot holds every pinned ingredient of each dish it makes.
function Pins.Fits(batch,names,pins)
    if not pins then return true end
    for _,dish in ipairs(names) do
        local list=pins[dish]
        if list then
            local need={}
            for _,p in ipairs(list) do need[p]=(need[p] or 0)+1 end
            for _,p in ipairs(batch) do if need[p] then need[p]=need[p]-1 end end
            for _,n in pairs(need) do if n>0 then return false end end
        end
    end
    return true
end

-- Name the pinned ingredients missing from her reachable stock.
function Pins.Missing(list,stock)
    local need,rows={},{}
    for _,p in ipairs(list or {}) do need[p]=(need[p] or 0)+1 end
    for p,n in pairs(need) do
        local have=stock[p] and stock[p].available or 0
        if have<n then rows[#rows+1]=string.format("%s %d/%d",STRINGS.NAMES[string.upper(p)] or p,have,n) end
    end
    table.sort(rows)
    return table.concat(rows,", ")
end

return Pins
