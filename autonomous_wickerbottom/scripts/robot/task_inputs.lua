local EmergencyObservation = require("wicker_emergency_observation")
local Survival = require("wicker_survival")
local Meals = require("wicker_meals")
local Tasks = require("robot/tasks")
local Hunger=require("robot/homeostasis").Hunger

-- Only observable state and stable task codes wake a parked task.
local function signature(option,s,signal,house)
    -- After a refused night leg, eating or sorting the pack does not
    -- illuminate the path. WorkAccess still validates the actual round trip.
    if signal=="work_light" then
        if s.playerOrder or s.danger or (option.priority or 0)>=4 or (option.tier or 0)>=4 then return "urgent" end
        local actor=house.actor
        local vision=actor.components.playervision
        local light=require("wicker_equipped_light")
        local gear=actor.components.inventory.equipslots
        local function lamp(slot)
            local item=gear and gear[slot]
            return item and light.Active(actor,item) and item.GUID or 0
        end
        local pos=actor:GetPosition()
        local target=type(option.target)=="table" and option.target or {}
        return table.concat({option.subject or "",target.entity and target.entity.GUID or target.plot or "",
            TheWorld.state.phase or "",s.needsCover and 1 or 0,s.holdNightLight and 1 or 0,
            vision and vision:HasNightVision() and 1 or 0,light.Glow(actor) and 1 or 0,
            lamp(EQUIPSLOTS.HEAD),lamp(EQUIPSLOTS.HANDS),lamp(EQUIPSLOTS.BODY),
            math.floor(pos.x/4),math.floor(pos.z/4)},"/")
    end
    -- Normal waits use the task's own signature first.
    local own=Tasks.Inputs(option,s,signal)
    if own~=nil then return own end
    local state=TheWorld.components.wicker_survivor
    if signal=="resource_pickup" then
        local v=type(option.target)=="table" and option.target.entity
        return table.concat({v and v.GUID or 0,s.stockVersion or 0,s.packSlots or 0,
            TheWorld.state.phase or "",s.resourcePlanFacts and s.resourcePlanFacts.signature or ""},"/")
    end
    if signal=="book_stock" then return s.stockVersion end
    if signal=="dragonpie_pot" then return s.potAccess end
    if signal=="farm_inputs" then
        local field=s.field
        return table.concat({house.farmStatus or "",field and field.plot or "",field and field.action or "",
            s.stockVersion or "",s.storageVersion or "",s.packSlots or 0,TheWorld.state.phase},"/")
    end
    if signal=="fishing_line" then
        local plan=option and option.target
        return plan and (plan.kind.."/"..tostring(plan.stage).."/"..tostring(plan.targetFish and plan.targetFish.GUID)) or "absent"
    end
    if signal=="pig_activity" then
        local pig=option.target and option.target.entity
        if not pig or not pig:IsValid() or not pig.components.werebeast then return "gone" end
        return table.concat({pig.GUID,pig:IsAsleep() and 1 or 0,pig.components.werebeast.triggeramount or 0,
            pig.components.werebeast:IsInWereState() and 1 or 0,option.target.kind},"/")
    elseif signal=="ghost_recovery" then
        return Survival.GhostSignal(state.actor)
    elseif s.danger and (option.tier==5 or option.id=="emergency_ration") then
        return EmergencyObservation.Signal(state.actor,s)
    elseif signal=="retreat" then
        local t=house.actor.components.temperature
        local cold=t and t:GetCurrent() or 36
        return table.concat({option.id,s.danger or "-",s.threat and s.threat.GUID or 0,s.hounds and 1 or 0,
            s.retreat and s.retreat.hold and 1 or 0,TheWorld.state.phase or "",math.floor(cold/5)}, "/")
    elseif signal=="book_effect" then
        return state.reading and state.reading.phase or "absent"
    elseif signal=="cow_pot" then
        return table.concat({s.cow and s.cow.entity.GUID or 0,s.feedPotState or "empty",
            s.packSlots or 0,(s.counts or {}).beefalofeed or 0,s.potAccess or ""},"/")
    elseif signal=="meal_pot" or signal=="meal_shortage" then
        s.mealInputs=s.mealInputs or Meals.Inputs(house)
        return table.concat({s.potAccess or "",s.need or "-",s.mealInputs,house.actor.components.hunger:GetPercent()<Hunger.CRITICAL and "critical" or "normal",s.full and "full" or "space"},"/")
    elseif signal=="rations" then
        -- A cave trip started by a mission travel step waits for rations
        -- with a trip target that has no ration kind (server crash in the
        -- wild trials of 2026-12-19).
        local p=option.target or {}
        return table.concat({p.kind or p.stage or "trip",p.prefab or "",p.quantity or 0,s.potAccess or "",s.stockVersion or "",s.storageVersion or ""},"/")
    elseif signal=="exchange_reward" then
        return table.concat({s.exchange and s.exchange.signal or "absent",s.packSlots or 0,s.storageVersion or ""},"/")
    end
    local t=option.target and option.target.entity
    local stock=s.counts or {}
    return table.concat({option.id,option.preparation or "",option.subject or "",option.target and (option.target.plot or option.target.kind) or "",t and t.GUID or 0,s.full and 1 or 0,
        s.feedPotState or "-",stock.twigs or 0,stock.beefalofeed or 0,stock.preparedfood or 0,s.stockVersion or 0,
        (option.id=="store" or option.id=="food_storage") and s.storageVersion or "",s.packSlots or 0}, "/")
end

return signature
