-- Camp provisioning and proactive weather preparation. The public survival
-- API passes its native light, shelter and fuel operations explicitly.
local Summer=require("wicker_summer")
local Supplies={}

function Supplies.Reason(survival,h,home)
    require("wicker_climate").RememberSummerPit(h,home)
    local cooling=Summer.CoolingNow(h,home)
    if cooling then return cooling.reason,true,cooling.preparation end
    if survival.HomeLampDue(h,home) then return "take the lantern or miner hat from home before dark",true end
    if survival.DuskTorch(h) then return "make a torch from the pack before dark",true end
    if home and survival.DayTorch(h) and h.actor.components.hunger:GetPercent()>=.18 then return "save the lit torch for nightfall",true,"provision" end
    if survival.TorchStock(h,home) then return "pack grass and twigs for two emergency torches",true,"provision" end
    if survival.NeedsNightSupplies(h,home) then return "insufficient light for the return trip",true end
    if require("wicker_climate").SummerCover(h,home) then return "prepare summer shade",true end
    local plan=Summer.Plan(h,home)
    if plan then return plan.reason,true,plan.preparation end
    local recipe=Summer.Recipe(h,home)
    if recipe then return "prepare "..recipe.." for summer heat",true end
    if require("wicker_rations").HomePack(h,home) then return "pack food for half a day before leaving the pantry",true,"provision" end
    if require("wicker_climate").CampWood(h,home) then return "pack wood for the next cold or dark spell",true,"provision" end
    if require("wicker_climate").WinterAxe(h,home) then return "carry an axe for winter firewood",true,"provision" end
    if survival.BackupLamp(h,home) then return "make a spare torch while daylight and supplies are available",true,"provision" end
    if survival.FireKit(h,home) then return "prebuild a seasonal fire for the next trip",true,"provision" end
    return survival.BaseReason(h,home)
end
function Supplies.Work(survival,h,home,requiredLight,requiredClimate)
    local climate=require("wicker_climate")
    local cooling=Summer.CoolingNow(h,home)
    if cooling then return Summer.Work(h,home,cooling) end
    if survival.TakeHomeLamp(h,home) then return true end
    if survival.DuskTorch(h) and require("wicker_knowledge").Craft(h,"torch",true) then return true end
    local torch=home and survival.DayTorch(h)
    if torch and h.actor.components.hunger:GetPercent()<.18 then torch=nil end
    if torch and h:inventoryAction(torch,ACTIONS.UNEQUIP,function() return survival.DayTorch(h)==torch end,"STOW_DAY_TORCH") then return true end
    local material,amount=survival.TorchStock(h,home)
    if material and h:fetch(material,amount,function()
        return survival.TorchStock(h,home)==material
    end) then return true end
    if home and h.nightHearth and h.nightHearth:IsValid() and h.actor:IsNear(h.nightHearth,5) and h.actor:IsInLight() then
        local meals=require("wicker_meals")
        local hp=h.actor.components.hunger:GetPercent()
        if hp<.26 and meals.CampRation(h) then return true end
        if TheWorld.state.isday and meals.PackCampRation(h) then return true end
    end
    if survival.NeedsNightSupplies(h,home) then
        local sheltered=climate.CampNightFire(h,home,survival)
        if sheltered then return sheltered end
    elseif not requiredLight then
        local gear,request=climate.SummerCover(h,home)
        if gear then return climate.WearSummerCover(h,home,gear,request) end
        local plan=Summer.Plan(h,home)
        if plan then return Summer.Work(h,home,plan) end
        local recipe=Summer.Recipe(h,home)
        if recipe then
            return require("wicker_knowledge").Craft(h,recipe,false,function() return Summer.Recipe(h,home)==recipe end)
        end
        local rations=require("wicker_rations")
        local food=rations.HomePack(h,home)
        if food then return rations.Work(h,food) end
        local wood,fuel=climate.CampWood(h,home)
        if wood and h:fetch(fuel,wood,function()
            local _,needed=climate.CampWood(h,home)
            return needed==fuel
        end) then return true end
        local axe=climate.WinterAxe(h,home)
        if axe then
            local function needed() return climate.WinterAxe(h,home)==axe end
            if axe=="craft" then return h:craft("axe",needed) end
            return h:fetch(axe,1,needed)
        end
        if survival.MakeBackupLamp(h,home) then return true end
        if survival.PackFireKit(h,home) then return true end
    end
    return survival.BasePrepare(h,home,requiredLight,requiredClimate)
end
return Supplies
