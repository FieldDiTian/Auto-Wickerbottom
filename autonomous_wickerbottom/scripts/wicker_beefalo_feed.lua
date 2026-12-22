local Reasons=require("robot/reasons")
local Spend=require("robot/resource_spend")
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
    return (house:counts()[prefab] or 0)-Spend.Hold(house,prefab)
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
            if gate:IsValid() and gate._isopen:value() then return false end
            house.openGate, house.exitPoint = nil, nil
            TheWorld.components.wicker_hearth:SetPen(nil,nil)
            return true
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
    local step
    if house.context and house.context.world then
        local options,sources={},{}
        local boiling=false
        for _,v in ipairs(pots) do
            local stew,c=v.components.stewer,v.components.container
            if stew.product==MEAL then
                boiling=true
                options[#options+1]={entity=v,pending=true,ready=stew:IsDone(),wait=math.max(1,stew:GetTimeToCook() or 0)}
            elseif c:IsEmpty() and not c:IsOpenedByOthers(house.actor) and not stew:IsCooking()
                and not stew:IsDone() and house:available(v) then
                local outcomes=Kitchen.outcomes(v.prefab,batch)
                if feedOnly(outcomes) then
                    options[#options+1]={entity=v,wait=(outcomes[1].cooktime or 1)*(TUNING.BASE_COOK_TIME or 20)}
                end
            end
        end
        if spare(house,MEAL)<=0 and not boiling and spare(house,INGREDIENT)<PORTIONS then
            if not options[1] then Reasons.Block("no_free_pot","cookpot",{pots=#pots}); return false end
            house:materialSources(INGREDIENT,sources)
        end
        local status
        step,status=require("robot/husbandry").Feed(house,house.context,cow,options,
            function(name) return spare(house,name) end,sources)
        if not step then
            if status=="budget" then return "continue" end
            Reasons.Lead("feed_short",MEAL,{twigs=spare(house,INGREDIENT),need=PORTIONS,meals=spare(house,MEAL),
                pots=#pots,usable_pots=#options,status=status})
            return false,"等候饲料、树枝或可用锅 / Waiting for feed, twigs or a free pot",2,"cow_pot"
        end
        if step.kind=="material" then
            return Materials.Take(house,step.source,function()
                return hungry(cow,house) and spare(house,MEAL)<=0 and spare(house,INGREDIENT)<PORTIONS
            end)
        end
        if step.kind=="twigs" then
            return house:fetch(INGREDIENT,PORTIONS,function()
                return hungry(cow,house) and spare(house,MEAL)<=0 and spare(house,INGREDIENT)>=PORTIONS
            end)
        end
        if step.kind=="cook" or step.kind=="harvest" or step.kind=="wait" then pots={step.entity} end
    end
    local meal = inv:FindItem(function(item) return item.prefab == MEAL end)
    if meal and spare(house,MEAL)>0 then return give(house, cow, meal) end
    if spare(house,MEAL)>0 and house:fetch(MEAL, 1, function()
        return hungry(cow,house) and spare(house,MEAL)>0
    end) then return true end

    if step and (step.kind=="give" or step.kind=="meal") then return false end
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
    if not empty then Reasons.Block("no_free_pot","cookpot",{pots=#pots}); return false end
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
        end,nil,nil,house) end,function()
            return needsBatch() and canSpendTwigs() and inv:Has(INGREDIENT, PORTIONS) and empty.components.container:IsEmpty()
        end,"COOK")
    end
    if step then return false end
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
