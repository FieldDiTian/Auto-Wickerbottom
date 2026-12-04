-- A normal crock pot is always a valid planning option. Include additional
-- four-slot cookers the resident can actually operate in this home.
local Recipes = {}

function Recipes.Available()
    local registry = require("cooking").recipes
    local types = { cookpot = true }
    local world = TheWorld.components
    local home = world.wicker_hearth and world.wicker_hearth:GetHome()
    local actor = world.wicker_survivor and world.wicker_survivor.actor
    if home and actor then
        local meals = require("wicker_meals")
        local radius = require("wicker_storage").RADIUS
        for _,pot in ipairs(TheSim:FindEntities(home.x,0,home.z,radius,{"stewer"},{"INLIMBO","burnt","fire"})) do
            if meals.IsCooker(actor,pot) then types[pot.prefab] = true end
        end
    end
    local cookers = {}
    for cooker in pairs(types) do
        if cooker ~= "cookpot" then cookers[#cookers+1] = cooker end
    end
    table.sort(cookers)
    table.insert(cookers, 1, "cookpot")
    local ids = {}
    for _,cooker in ipairs(cookers) do
        for id,recipe in pairs(registry[cooker] or {}) do
            if not ids[id] and type(id)=="string" and id:match("^[%w_%-]+$") and type(recipe.test)=="function" then
                ids[id]=recipe
            end
        end
    end
    return ids
end

-- Include the game's cookbook (including chef specials) for browsing and for
-- eating dishes supplied by other players. Only the usable pots accept orders.
function Recipes.Catalog(available)
    local all={}
    for group,recipes in pairs(require("cooking").cookbook_recipes or {}) do
        for id,r in pairs(recipes) do
            if type(id)=="string" and id:match("^[%w_%-]+$") and type(r.test)=="function" then
                all[id]=r
            end
        end
    end
    for id,r in pairs(available) do all[id]=r end
    return all
end

-- Use the values registered on the server, including recipes added by mods.
function Recipes.CatalogPages(available, diet)
    local all=Recipes.Catalog(available)
    local names, preferred = {}, {}
    for id in pairs(all) do names[#names+1]=id end
    for _,id in ipairs(diet or {}) do preferred[id]=true end
    table.sort(names)
    local pages,page,bytes = {}, {ids={},diet={},stats={}}, 0
    local function stat(value)
        return type(value)=="number" and tostring(value) or ""
    end
    for _,id in ipairs(names) do
        local r=all[id]
        local stats=table.concat({stat(r.hunger),stat(r.health),stat(r.sanity),available[id] and "1" or "0"},"/")
        local size=#id+#stats+(preferred[id] and #id or 0)+3
        if bytes+size>800 and #page.ids>0 then
            pages[#pages+1]=page
            page,bytes={ids={},diet={},stats={}},0
        end
        page.ids[#page.ids+1]=id
        page.stats[#page.stats+1]=stats
        if preferred[id] then page.diet[#page.diet+1]=id end
        bytes=bytes+size
    end
    pages[#pages+1]=page
    return pages
end

function Recipes.Selection(dishes, available)
    if type(dishes) ~= "table" or #dishes == 0 then return end
    local allowed, selected, seen = available or Recipes.Available(), {}, {}
    for i,id in ipairs(dishes) do
        if not allowed[id] or seen[id] then return end
        selected[i],seen[id]=id,true
    end
    return selected
end

function Recipes.Decode(wire)
    if type(wire) ~= "string" or #wire == 0 or #wire > 65535 then return end
    local list={}
    for id in wire:gmatch("[^,]+") do list[#list+1]=id end
    if table.concat(list,",")==wire then return list end
end

return Recipes
