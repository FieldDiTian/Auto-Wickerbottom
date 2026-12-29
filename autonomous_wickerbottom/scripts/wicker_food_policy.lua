-- Dietary decisions shared by meal selection and recipe planning.
local SanityNeed=require("wicker_sanity_need")
local plantingSeed=require("wicker_ingredients").KeepsSeed
local Bands=require("robot/homeostasis")
local Hunger,Health=Bands.Hunger,Bands.Health
local Meals={}

local function needs(actor,house)
    local c = actor.components
    if c.hunger:GetPercent()<Hunger.NEED then return "hunger",.75*c.hunger.max-c.hunger.current end
    if c.health:GetPercentWithPenalty()<Health.NEED then return "health",.75*c.health:GetMaxWithPenalty()-c.health.currenthealth end
    -- A real sanity deficit before a top-up: always a little hungry, she let
    -- fifty pieces of jerky lie and sat at 0 for three days (E05).
    local deficit=SanityNeed.Deficit(actor,house)
    if deficit>0 and actor.components.sanity:GetPercentWithPenalty()<.55 then return "sanity",deficit end
    if c.hunger:GetPercent()<Hunger.TOPUP then return "hunger",.75*c.hunger.max-c.hunger.current end
    if deficit>0 then return "sanity",deficit end
    return nil,0
end

Meals.NeedsFood=needs

local function safeFood(actor,item)
    local e = item.components.edible
    if e and plantingSeed(actor,item) then return false end
    return e and actor.components.eater:PrefersToEat(item) and e:GetHealth(actor)>=0
        and e:GetHunger(actor)>=0 and e:GetSanity(actor)>=0
end
Meals.SafeFood=safeFood

function Meals.SanityFood(actor,item,h)
    local e=item.components.edible
    return e and actor.components.eater:PrefersToEat(item)
        and SanityNeed.Serving(actor,h,e:GetSanity(actor),e:GetHunger(actor))
        and SanityNeed.HealthBudget(actor,e:GetHealth(actor))
end

local function hungerSeconds(actor)
    local h=actor.components.hunger
    return h.current/math.max(.001,h.hungerrate*(h.burnrate or 1)*h.burnratemodifiers:Get())
end
Meals.HungerSeconds=hungerSeconds

local function suitable(actor,r)
    if not r or r.noprefab and not r.foodtype then return false end
    local foodtype=r.foodtype or FOODTYPE.GENERIC
    for _,diet in ipairs(actor.components.eater.preferseating) do
        for _,kind in ipairs(type(diet)=="table" and diet.types or {diet}) do
            if kind==foodtype or kind==r.secondaryfoodtype then return true end
        end
    end
    return false
end

local function gain(actor,recipe,stat,fresh,h)
    if not suitable(actor,recipe) then return end
    local health,hunger,sanity=recipe.health or 0,recipe.hunger or 0,recipe.sanity or 0
    if type(health)~="number" or type(hunger)~="number" or type(sanity)~="number"
        or hunger<0 or sanity<0 or health<0 and (stat~="sanity" or not SanityNeed.HealthBudget(actor,health)) then return end
    if (recipe.perishtime or 0)>0 and fresh<TUNING.PERISH_FRESH then
        local eater=actor.components.eater
        if not eater.ignoresspoilage then
            if fresh<=TUNING.PERISH_STALE then return end
            health=health*(eater.stale_health or TUNING.STALE_FOOD_HEALTH)
            hunger=hunger*(eater.stale_hunger or TUNING.STALE_FOOD_HUNGER)
            sanity=0
        end
    end
    if stat=="sanity" then return SanityNeed.Serving(actor,h,sanity,hunger) and sanity or 0 end
    return stat=="health" and health or hunger
end

Meals.PredictedGain=gain

-- A starving player can afford a sanity cost when a safe meal is unavailable.
-- Do not spend the last of her health or feed her an item she cannot digest.
local function emergencyFood(actor,item,packing)
    local c=actor.components
    local e=item.components.edible
    if not e or not c.eater:PrefersToEat(item) or not packing and c.hunger:GetPercent()>=Hunger.CRITICAL then return false end
    if plantingSeed(actor,item,packing) then return false end
    local hunger,health,sanity=e:GetHunger(actor),e:GetHealth(actor),e:GetSanity(actor)
    if hunger<=0 then return false end
    if health<0 then
        -- The meal alarm can leave almost two minutes to harvest or cook.
        -- Pay health only in the same last-resort window that releases
        -- planting seed. Both ground pickup and the bite use this check.
        if packing or c.hunger:GetPercent()>=Hunger.EMPTY or c.health.currenthealth+health<=20 then return false end
        local loss=c.hunger.hungerrate*(c.hunger.burnrate or 1)*c.hunger.burnratemodifiers:Get()
        local damageAvoided=hunger/math.max(.001,loss)*(c.hunger.hurtrate or 1)
        return damageAvoided>-health
    end
    -- A poor trade (Glommer's Goop: 9 hunger for 50 sanity) is for real
    -- starvation only. Three in a row cost 150 sanity for a quarter meal.
    if sanity<0 and hunger< -sanity*.5 and c.hunger:GetPercent()>=Hunger.EMPTY then
        return packing=="night_reserve"
    end
    return sanity>=0 or c.sanity.current<=c.sanity.max*.03 or c.sanity.current+sanity>c.sanity.max*.32 or packing or c.hunger.current<hunger*.75 or c.health.currenthealth<c.health:GetMaxWithPenalty()*.35 and c.hunger:GetPercent()<Hunger.REMEDY
end

Meals.EmergencyFood=emergencyFood

local function unlocked(item)
    return item.components.inventoryitem and not item.components.inventoryitem.islockedinslot
end

local function canWaitForPreference(actor)
    local c=actor.components
    return c.hunger:GetPercent()>=Hunger.CRISIS and c.health:GetPercentWithPenalty()>=.30
        and not (c.combat and c.combat.target) and hungerSeconds(actor)>30
end

local function fridgeOrder(actor)
    local state=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local order=state and state.playerOrder
    if order and order.kind=="cook" and order.cook and not order.cancel and canWaitForPreference(actor) then
        return order,state.meals and state.meals.pending
    end
end

local function promisedToFridge(actor,name)
    local order=fridgeOrder(actor)
    local row=order and order.cook[name]
    if row and row.phase=="carried" then
        local _,held=actor.components.inventory:Has(name,1)
        return held<=(row.due or 0)
    end
end
Meals.PromisedToFridge=promisedToFridge

function Meals.IsReady(actor,item)
    return unlocked(item) and item:HasTag("preparedfood") and safeFood(actor,item) and item.components.edible:GetHunger(actor)>0
end

Meals.Unlocked=unlocked
Meals.CanWaitForPreference=canWaitForPreference
return Meals
