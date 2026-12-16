local Driver = {}
local Brain = require("wicker_brain")
local PREFIX = "[Wickerbot] "

function Driver.EnablePerformance(world)
    if TheNet:IsDedicated() and TheNet:IsDedicatedOfflineCluster() then
        require("wicker_performance").Start(world)
    end
end

local function findAction(actions, wanted)
    for _, action in ipairs(actions) do
        if action.action == wanted and action:IsValid() then
            return action
        end
    end
end

local function inventoryAction(actor, item, wanted)
    local picker = actor.components.playeractionpicker
    return findAction(picker:GetInventoryActions(item, false), wanted)
        or findAction(picker:GetInventoryActions(item, true), wanted)
end

local function pickupAction(actor, item)
    return findAction(actor.components.playeractionpicker:GetSceneActions(item), ACTIONS.PICKUP)
end

local function walkAction(actor, position)
    return BufferedAction(actor, nil, ACTIONS.WALKTO, nil, position)
end

local function openPoint(actor, distance, heading)
    local origin = actor:GetPosition()
    local map = TheWorld.Map
    for step = 0, 11 do
        local angle = (heading or 0) + step * math.pi / 6
        local offset = Vector3(math.cos(angle), 0, math.sin(angle))
        local target = origin + offset * distance
        if map:IsPassableAtPoint(target.x, 0, target.z)
            and not require("wicker_land_navigation").NearHole(map,target)
            and TheWorld.Pathfinder:IsClear(origin.x, 0, origin.z, target.x, 0, target.z, {}) then
            return target
        end
    end
end

local function ready(actor)
    local controller = actor.components.playercontroller
    return not actor.components.health:IsDead() and not actor:HasTag("playerghost")
        and controller:IsEnabled() and not controller:IsBusy()
        and actor:GetBufferedAction() == nil
end

function Driver.StartForaging(actor, home)
    local brain=Brain.new(actor,home,findAction)
    actor._wickerBrain=brain -- read-only handle for observers and tests
    actor:DoPeriodicTask(1,function() brain:RunTick() end)
    -- Vanilla sends newcombattarget to the aggressor only. Spot a new
    -- approach between coarse heartbeats, before the first windup. The
    -- active director watches later swings on the creature itself.
    local seen=setmetatable({},{__mode="k"})
    actor:DoPeriodicTask(4*FRAMES,function()
        if actor.components.health:IsDead() then return end
        local x,_,z=actor.Transform:GetWorldPosition()
        local now=GetTime()
        for _,v in ipairs(TheSim:FindEntities(x,0,z,14,{"_combat"},{"INLIMBO","player","playerghost"})) do
            if v.components.combat and v.components.combat.target==actor and v.components.health and not v.components.health:IsDead() then
                if not seen[v] or now-seen[v]>6*FRAMES then brain:WakeForDecision() end
                seen[v]=now
            end
        end
    end)
end

function Driver.SmokeTest(actor)
    local inventory = actor.components.inventory
    local controller = actor.components.playercontroller
    local initial = actor:GetPosition()
    local destination = assert(openPoint(actor, 4), "No clear smoke-test walking destination")
    local clientCount = #GetPlayerClientTable()
    print(PREFIX .. string.format(
        "SPAWN prefab=%s userid=%q network_userid=%q clients=%d player=%s state=%s max_health=%g max_hunger=%g max_sanity=%g",
        actor.prefab, actor.userid or "", actor.Network:GetUserID() or "", clientCount,
        tostring(table.contains(AllPlayers, actor)), tostring(actor.sg.sg.name), actor.components.health.maxhealth,
        actor.components.hunger.max, actor.components.sanity.max))
    assert(actor.prefab == "wickerbottom" and table.contains(AllPlayers, actor))
    assert(actor.sg.sg.name == "wilson" and actor.components.reader and actor.player_classified)
    assert((actor.userid or "") == "" and (actor.Network:GetUserID() or "") == "" and clientCount == 0)
    local count = inventory:NumStackedItems()
    local hasPapyrus = inventory:Has("papyrus", 2)
    print(PREFIX .. string.format("STARTING_INVENTORY occupied_slots=%d units=%d papyrus2=%s",
        inventory:NumItems(), count, tostring(hasPapyrus)))
    assert(hasPapyrus and count == 2, "Expected two stock Survival starting papyrus")

    local stage = "walk"
    local submitted = false
    local deadline = GetTime() + 10
    local item, hungerBefore, sanityBefore, usesBefore
    local function advance(nextStage)
        print(PREFIX .. "PASS " .. stage)
        stage = nextStage
        submitted = false
        deadline = GetTime() + 10
    end

    local function submit(action)
        if submitted or not ready(actor) then
            return
        end
        assert(action, "Stock action picker did not offer " .. stage)
        submitted = true
        local actionStage = stage
        local actionID = action.action.id
        print(PREFIX .. string.format("ACTION stage=%s id=%s result=submitted", actionStage, actionID))
        action:AddFailAction(function()
            print(PREFIX .. string.format("ACTION stage=%s id=%s result=failed reason=%s",
                actionStage, actionID, tostring(action.reason)))
        end)
        action:AddSuccessAction(function()
            print(PREFIX .. string.format("ACTION stage=%s id=%s result=succeeded", actionStage, actionID))
        end)
        controller:DoAction(action)
    end

    local function dropFixture(prefab)
        local fixture = assert(SpawnPrefab(prefab), "Missing test fixture " .. prefab)
        local point = assert(openPoint(actor, 1.5), "No clear fixture position")
        fixture.Transform:SetPosition(point.x, point.y, point.z)
        return fixture
    end

    local task
    task = actor:DoPeriodicTask(0.1, function()
        if GetTime() > deadline then
            task:Cancel()
            print(PREFIX .. string.format("FAIL timeout stage=%s asleep=%s submitted=%s state=%s",
                stage, tostring(actor:IsAsleep()), tostring(submitted), actor.sg.currentstate.name))
            return
        end

        if stage == "walk" then
            local moved = actor:GetPosition():Dist(initial)
            if moved > 2 and actor:GetPosition():Dist(destination) < 0.8 then
                print(PREFIX .. string.format("MOVED distance=%.2f", moved))
                item = dropFixture("berries")
                advance("pickup_food")
            else
                submit(walkAction(actor, destination))
            end
        elseif stage == "pickup_food" or stage == "pickup_axe" or stage == "pickup_book" then
            if item.components.inventoryitem:IsHeldBy(actor) then
                local nextStage = ({ pickup_food = "eat", pickup_axe = "unequip", pickup_book = "read" })[stage]
                advance(nextStage)
            else
                submit(pickupAction(actor, item))
            end
        elseif stage == "eat" then
            if not item:IsValid() then
                local hungerAfter = actor.components.hunger.current
                assert(hungerAfter > hungerBefore, "Eating did not restore naturally depleted hunger")
                print(PREFIX .. string.format("HUNGER %.3f -> %.3f", hungerBefore, hungerAfter))
                item = dropFixture("axe")
                advance("pickup_axe")
            elseif not submitted and ready(actor) then
                hungerBefore = actor.components.hunger.current
                submit(inventoryAction(actor, item, ACTIONS.EAT))
            end
        elseif stage == "unequip" then
            if submitted and inventory:GetEquippedItem(EQUIPSLOTS.HANDS) == nil then
                assert(item.components.inventoryitem:IsHeldBy(actor), "Unequipped axe left inventory")
                advance("equip")
            else
                submit(inventoryAction(actor, item, ACTIONS.UNEQUIP))
            end
        elseif stage == "equip" then
            if inventory:GetEquippedItem(EQUIPSLOTS.HANDS) == item then
                item = dropFixture("book_gardening")
                advance("pickup_book")
            else
                submit(inventoryAction(actor, item, ACTIONS.EQUIP))
            end
        elseif stage == "read" then
            local uses = item.components.finiteuses:GetUses()
            if usesBefore and uses < usesBefore then
                local sanityAfter = actor.components.sanity.current
                assert(sanityAfter < sanityBefore, "Reading did not spend sanity")
                print(PREFIX .. string.format("BOOK uses=%g->%g sanity=%.2f->%.2f",
                    usesBefore, uses, sanityBefore, sanityAfter))
                advance("finished")
                task:Cancel()
                print(PREFIX .. "SMOKE PASS")
                Driver.StartForaging(actor)
            elseif not submitted and ready(actor) then
                usesBefore = uses
                sanityBefore = actor.components.sanity.current
                submit(inventoryAction(actor, item, ACTIONS.READ))
            end
        end
    end)
end

return Driver
