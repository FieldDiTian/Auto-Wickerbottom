local Kitchen = require("wicker_kitchen")
local Pen = require("wicker_beefalo_pen")
local Care = require("wicker_beefalo_care")
local Meals = require("wicker_meals")
local Materials = require("wicker_materials")
local Training = require("wicker_beefalo_training")
local Feed = {}
local MEAL = "beefalofeed"
local INGREDIENT = "twigs"
local PORTIONS = 4
local batch = {INGREDIENT, INGREDIENT, INGREDIENT, INGREDIENT}

local function hungry(cow,house)
    return Care.Resident(house,cow) and Training.WantsMeal(cow)
end

local function feedOnly(outcomes)
    return #outcomes == 1 and outcomes[1].name == MEAL
end

local function spare(house,prefab)
    return (house:counts()[prefab] or 0)-house:reserved(prefab)
end

local function give(house, cow, meal)
    local actor = house.actor
    local function allowed()
        return hungry(cow,house) and meal:IsValid() and Training.CanFeed(cow,meal) and meal.components.inventoryitem:GetGrandOwner()==actor
            and spare(house,MEAL)>0 and cow.components.trader:AbleToAccept(meal, actor, 1)
            and cow.components.trader:WantsToAccept(meal, actor, 1)
    end
    if not allowed() then return false end
    local pen,blocked=Pen.Find(house,cow)
    if blocked then return false end
    local moving=Pen.Enter(house,pen,allowed)
    if moving~=nil then return moving end
    local before = cow.components.hunger.current
    local _,carried=actor.components.inventory:Has(MEAL,1)
    return house:action(cow, ACTIONS.GIVE, meal, function()
        return allowed() and (not pen or Pen.Safe(house,pen) and Pen.Contains(pen,cow) and Pen.Inside(house,pen))
    end, function()
        local _,after=actor.components.inventory:Has(MEAL,1)
        local fed=cow:IsValid() and cow.components.hunger.current>before and after<carried
        if fed and pen and not house.openGate then house.penVisit={pen=pen,leaving=true} end
        return fed
    end)
end

function Feed.CloseGate(house)
    local gate, pt = house.openGate, house.exitPoint
    if not gate then return false end
    if not gate:IsValid() or not gate._isopen:value() then
        house.openGate, house.exitPoint = nil, nil
        TheWorld.components.wicker_hearth:SetPen(nil,nil)
        return false
    end
    if house.actor:GetPosition():DistSq(pt) > 2.25 then
        if house:walkOut(gate, pt) then return true end
        return false
    end
    return house:action(gate, ACTIONS.ACTIVATE, nil, function() return gate._isopen:value() end,
        function()
            house.openGate, house.exitPoint = nil, nil
            TheWorld.components.wicker_hearth:SetPen(nil,nil)
            return not gate._isopen:value()
        end)
end

function Feed.Work(house,chosen)
    local cow, pots, sapling = nil, {}, nil
    for _, ent in ipairs(house.nearby) do
        if ent.prefab == "beefalo" and not cow and (not chosen or chosen==ent) and hungry(ent,house) then cow = ent
        elseif Meals.IsCooker(house.actor,ent) then table.insert(pots, ent)
        elseif ent.prefab == "sapling" and not sapling and ent:HasTag("pickable") and house:available(ent) then sapling = ent end
    end
    house.needsFodder = cow ~= nil
    if not cow then return false end
    local inv = house.actor.components.inventory
    local meal = inv:FindItem(function(item) return item.prefab == MEAL end)
    if meal and spare(house,MEAL)>0 then return give(house, cow, meal) end
    if spare(house,MEAL)>0 and house:fetch(MEAL, 1, function()
        return hungry(cow,house) and spare(house,MEAL)>0
    end) then return true end

    local empty, cookingFeed = nil, nil
    for _, pot in ipairs(pots) do
        local stew, container = pot.components.stewer, pot.components.container
        if stew.product == MEAL then
            local _,before=inv:Has(MEAL,1)
            if stew:IsDone() and house:canReceive(MEAL) and house:action(pot, ACTIONS.HARVEST, nil,
                function() return hungry(cow,house) and stew:IsDone() and stew.product == MEAL end,
                function() local _,n=inv:Has(MEAL,1); return n>before end) then return true end
            if stew:IsDone() then return false,"finished pot temporarily unavailable",3,"cow_pot" end
            cookingFeed = math.min(cookingFeed or math.huge,math.max(1,stew:GetTimeToCook()))
        elseif not empty and container:IsEmpty() and not container:IsOpenedByOthers(house.actor)
            and not stew:IsCooking() and not stew:IsDone() and house:available(pot)
            and feedOnly(Kitchen.outcomes(pot.prefab,batch)) then
            empty = pot
        end
    end
    if cookingFeed then return false,"steamed twigs cooking",cookingFeed,"cow_pot" end
    if not empty then return false end
    local function needsBatch()
        if not hungry(cow,house) or spare(house,MEAL)>0 then return false end
        for _,pot in ipairs(pots) do
            if pot:IsValid() and pot.components.stewer.product==MEAL then return false end
        end
        return true
    end
    local function canSpendTwigs() return spare(house,INGREDIENT)>=PORTIONS end
    if inv:Has(INGREDIENT, PORTIONS) and canSpendTwigs() then
        return house:atContainer(empty, function() return Kitchen.cook(house.actor, empty, batch, function(outcomes)
            return needsBatch() and spare(house,INGREDIENT)>=0 and feedOnly(outcomes)
        end) end,function()
            return needsBatch() and canSpendTwigs() and inv:Has(INGREDIENT, PORTIONS) and empty.components.container:IsEmpty()
        end,"COOK")
    end
    if canSpendTwigs() and house:fetch(INGREDIENT, PORTIONS,function() return needsBatch() and canSpendTwigs() end) then return true end
    if house.materialSources then
        local source=house:materialSources(INGREDIENT)
        if source and Materials.Take(house,source,function()
            return needsBatch() and (not inv:Has(INGREDIENT,PORTIONS) or not canSpendTwigs())
        end) then return true end
    end
    return sapling and house:canReceive(INGREDIENT) and house:action(sapling, ACTIONS.PICK, nil, function()
        return needsBatch() and sapling:HasTag("pickable") and (not inv:Has(INGREDIENT, PORTIONS) or not canSpendTwigs())
    end)
end

Feed.Hungry = hungry
return Feed
