-- A cook order may pin up to four crock-pot ingredients per dish. Four pins
-- fix the whole pot; fewer pins must all go in and her search fills the rest
-- from home stock. Shared by the cookbook screen (client) and the order (server).
local Pins={}
Pins.MAX=4
local Oracle=require("wicker_recipe_oracle")

local function cooking() return require("cooking") end
local function dishName(id) return STRINGS.NAMES[string.upper(id)] or id end

function Pins.IsIngredient(prefab)
    return type(prefab)=="string" and prefab:match("^[%w_]+$")~=nil and Oracle.IsIngredient(prefab)
end

-- Every ingredient prefab the crock pot accepts, for the picker.
function Pins.Ingredients()
    local list={}
    for name in pairs(cooking().ingredients) do
        local prefab=Oracle.ToPrefab[name] or name
        if prefab:match("^[%w_]+$") then list[#list+1]=prefab end
    end
    table.sort(list)
    return list
end

-- The dishes the stock recipe tests allow for exactly these four ingredients.
function Pins.Outcomes(list,cookers)
    local found,seen={},{}
    if #list~=Pins.MAX then return found end
    for _,cooker in ipairs(cookers or Oracle.DefaultCookers) do
        for _,r in ipairs((Oracle.Outcomes(cooker,list))) do
            if not seen[r.name] then
                seen[r.name]=true
                found[#found+1]=r.name
            end
        end
    end
    return found
end

function Pins.Makes(list,dish,cookers)
    for _,name in ipairs(Pins.Outcomes(list,cookers)) do if name==dish then return true end end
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
function Pins.Validate(pins,dishes,cookers)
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
        if #list==Pins.MAX and not Pins.Makes(list,dish,cookers) then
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

-- Name the pinned ingredients missing from her spare stock (left[name]).
function Pins.Missing(list,left)
    local need,rows={},{}
    for _,p in ipairs(list or {}) do need[p]=(need[p] or 0)+1 end
    for p,n in pairs(need) do
        local have=left[p] or 0
        if have<n then rows[#rows+1]=string.format("%s %d/%d",STRINGS.NAMES[string.upper(p)] or p,have,n) end
    end
    table.sort(rows)
    return table.concat(rows,", ")
end

return Pins
