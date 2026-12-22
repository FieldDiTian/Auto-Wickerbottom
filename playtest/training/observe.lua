-- Trial observer: deaths, damage by cause, orders and a daily farm census.
-- resident.lua summons her first; the shard owns her survival rules,
-- controller, task policy and save record.
local world = TheWorld
local survivor = world.components.wicker_survivor
local model = world.components.wicker_experience
assert(TheNet:IsDedicatedOfflineCluster() and model.enabled, "offline learning required")


world:WatchWorldState("cycles", function(_, cycles)
    print("[Training] DAY " .. tostring(cycles+1))
end)

-- Health lost per cause since the last report, and since the start of this
-- life. healthdelta names the native cause: a prefab for an attacker, or
-- "hunger", "cold", "hot", "darkness", "fire" and similar for the rest.
local losses, lifeLosses = {}, {}
local function vitals(actor)
    local c = actor.components
    local x, _, z = actor.Transform:GetWorldPosition()
    return {hp=c.health.currenthealth, hunger=c.hunger.current, sanity=c.sanity.current,
        temperature=c.temperature:GetCurrent(), wetness=c.moisture and c.moisture:GetMoisture(),
        ambient=GetTemperatureAtXZ(x,z), phase=world.state.phase, season=world.state.season,
        in_light=actor:IsInLight(), x=x, z=z,
        task=survivor.machine and survivor.machine.current and survivor.machine.current.id,
        order=survivor.playerOrder and survivor.playerOrder.kind, move=survivor.moveOrder~=nil}
end

local deaths, watched = 0, nil
local function watch(actor)
    if actor and actor ~= watched then
        watched = actor
        lifeLosses = {}
        world:ListenForEvent("healthdelta", function(inst, data)
            local amount = data and data.amount
            if amount and amount < 0 then
                local cause = tostring(data.cause or "unknown")
                losses[cause] = (losses[cause] or 0) - amount
                lifeLosses[cause] = (lifeLosses[cause] or 0) - amount
            end
        end, actor)
        world:ListenForEvent("death", function(inst, data)
            deaths = deaths + 1
            local detail = vitals(inst)
            detail.cause = data and data.cause
            detail.afflicter = data and data.afflicter and data.afflicter.prefab
            detail.losses = lifeLosses
            detail.last_order = survivor.lastPlayerOrder
            print("[Training] DEATH day=" .. tostring(world.state.cycles+1) .. " " .. json.encode(detail))
        end, actor)
    end
end

local function reportLosses()
    if next(losses) then
        print("[Training] DAMAGE day=" .. tostring(world.state.cycles+1) .. " " .. json.encode(losses))
        losses = {}
    end
end
world:WatchWorldState("cycles", reportLosses)

-- Daily farm and pantry census: why crops do or do not become food.
-- Plants by native growth stage, dry soil, empty nutrients, out-of-season
-- plants, stress, ripe crops, empty tilled slots, seeds, and the hunger value
-- stored in containers.
local humanFood = {}
for _, t in ipairs({"VEGGIE","MEAT","GOODIES","GENERIC","SEEDS","BERRY"}) do humanFood[FOODTYPE[t]] = true end
local function census()
    local fm = world.components.farming_manager
    local map = world.Map
    local season = world.state.season
    local out = {day=world.state.cycles+1, season=season, stages={}, plants=0, ripe=0, dry=0, starved=0,
        offseason=0, stressed=0, soil=0, seeds=0, seedItems={}, stockHunger=0, stockItems=0, crops={}, pantry={}}
    for _, v in pairs(Ents) do
        if v:IsValid() and v.prefab then
            local def = v.plant_def
            if v.prefab:sub(1,11) == "farm_plant_" and v.components.growable then
                out.plants = out.plants + 1
                local g = v.components.growable
                local stage = g.stages and g.stages[g.stage] and g.stages[g.stage].name or tostring(g.stage)
                out.stages[stage] = (out.stages[stage] or 0) + 1
                out.crops[v.prefab] = (out.crops[v.prefab] or 0) + 1
                local x, _, z = v.Transform:GetWorldPosition()
                if fm and not fm:IsSoilMoistAtPoint(x, 0, z) then out.dry = out.dry + 1 end
                if fm and map then
                    local tx, ty = map:GetTileCoordsAtPoint(x, 0, z)
                    local n1, n2, n3 = fm:GetTileNutrients(tx, ty)
                    if (n1 or 1) == 0 or (n2 or 1) == 0 or (n3 or 1) == 0 then out.starved = out.starved + 1 end
                end
                if def and def.good_seasons and not def.good_seasons[season] then out.offseason = out.offseason + 1 end
                local st = v.components.farmplantstress
                if st and (st.stress_points or 0) > 0 then out.stressed = out.stressed + 1 end
                if v.components.pickable and v.components.pickable:CanBePicked() then out.ripe = out.ripe + 1 end
            elseif v.prefab == "farm_soil" then
                out.soil = out.soil + 1
            elseif v.components.inventoryitem and (v.prefab == "seeds" or v.prefab:sub(-6) == "_seeds") then
                local n = v.components.stackable and v.components.stackable:StackSize() or 1
                out.seeds = out.seeds + n
                out.seedItems[v.prefab] = (out.seedItems[v.prefab] or 0) + n
            end
            local c = v.components.container
            if c and v:HasTag("structure") then
                for i = 1, c:GetNumSlots() do
                    local item = c:GetItemInSlot(i)
                    local e = item and item.components.edible
                    if e and (e.hungervalue or 0) > 0 and humanFood[e.foodtype] then
                        local n = item.components.stackable and item.components.stackable:StackSize() or 1
                        out.stockItems = out.stockItems + n
                        out.stockHunger = out.stockHunger + n * e.hungervalue
                        local key = item.prefab .. "@" .. v.prefab
                        local actor = survivor.actor
                        if actor and actor:IsValid() then
                            key = key .. "/" .. math.floor(math.sqrt(actor:GetDistanceSqToInst(v)))
                            local house = actor._wickerBrain and actor._wickerBrain.house
                            if house then
                                local Meals = require("wicker_meals")
                                key = key .. (require("wicker_storage").AtHome(house, v) and "/home" or "/away")
                                    .. (Meals.SafeFood(actor, item) and "/safe" or Meals.EmergencyFood(actor, item, true) and "/emergency" or "/refused")
                            end
                        end
                        out.pantry[key] = (out.pantry[key] or 0) + n
                    end
                end
            end
        end
    end
    out.stockHunger = math.floor(out.stockHunger)
    print("[Training] FARM " .. json.encode(out))
end
if Shard_IsMaster() then
    world:DoTaskInTime(20, function() pcall(census) end)
    world:WatchWorldState("cycles", function() pcall(census) end)
end

-- Guide orders as the resident sees them: the head, the forced move and the
-- queue, with the native completion message each time the head changes.
local orderKey
local function watchOrders()
    local o, move, q = survivor.playerOrder, survivor.moveOrder, survivor.orderQueue or {}
    local key = (o and (o.kind .. "#" .. o.id) or "-") .. "|" .. (move and "move" or "-") .. "|" .. #q
    if key ~= orderKey then
        orderKey = key
        print("[Training] ORDER " .. json.encode({sim=GetTime(), day=world.state.cycles+1,
            head=o and o.kind, id=o and o.id, move=move~=nil, queued=#q, message=o and o.message,
            last=survivor.lastPlayerOrder}))
    end
end
world:DoPeriodicTask(1, watchOrders)

-- A scripted Guide holder for headless trials: gear up, then chop and mine
-- near home, with a forced move part-way through the first job. The orders
-- go through the same queue, pre-emption and workers as the Guide.
if rawget(_G, "WICKER_TRAINING_ORDERS") and Shard_IsMaster() then
    local Orders = require("wicker_player_orders")
    local function say(step, ok, message)
        print("[Training] ISSUE " .. json.encode({sim=GetTime(), day=world.state.cycles+1, step=step, ok=ok and true or false, message=message}))
    end
    local function nearest(actor, must, oneof, test)
        local x, _, z = actor.Transform:GetWorldPosition()
        for _, v in ipairs(TheSim:FindEntities(x, 0, z, 40, must, {"INLIMBO", "FX", "NOCLICK", "burnt"}, oneof)) do
            if not test or test(v) then return v end
        end
    end
    local plan
    local function start()
        local actor = survivor.actor
        if not actor or not actor:IsValid() or actor:HasTag("playerghost") then
            world:DoTaskInTime(10, start)
            return
        end
        local tree = nearest(actor, {"tree"}, nil, function(v) return v.components.workable and v.components.workable:CanBeWorked() and not v:HasTag("stump") end)
        local rock = nearest(actor, {"boulder"}, nil, function(v) return v.components.workable and v.components.workable:CanBeWorked() end)
        plan = {}
        say("battle", Orders.Scripted("training", "battle", {}))
        if tree then
            local p = tree:GetPosition()
            say("chop " .. tree.prefab, Orders.Scripted("training", "chop", {x=p.x, z=p.z}))
        else say("chop", false, "no tree within 40") end
        if rock then
            local p = rock:GetPosition()
            say("mine " .. rock.prefab, Orders.Scripted("training", "mine", {x=p.x, z=p.z}))
        else say("mine", false, "no boulder within 40") end
        say("status", Orders.Scripted("training", "status", {}))
        -- Force a move while the queue is busy, then check that the queue resumes.
        world:DoTaskInTime(45, function()
            local a = survivor.actor
            if not a or not a:IsValid() then return end
            local here = a:GetPosition()
            local offset = FindWalkableOffset(here, math.random() * 2 * PI, 10, 12, true, false)
            if offset then
                local p = here + offset
                say("move", Orders.Scripted("training", "move", {x=p.x, z=p.z}))
            else say("move", false, "no walkable point") end
        end)
        -- Status reports carry the vitals line; log one each half day.
        world:DoPeriodicTask(TUNING.TOTAL_DAY_TIME * .5, function()
            say("status", Orders.Scripted("training", "status", {}))
        end)
    end
    world:DoTaskInTime(30, start)
end

local function sample()
    local actor = survivor.actor
    watch(actor)
    local row = {sim=GetTime(), dayFraction=world.state.time,
        daySeconds=TUNING.TOTAL_DAY_TIME, scale=TheSim:GetTimeScale(), deaths=deaths, day=world.state.cycles+1, season=world.state.season, clients=#GetPlayerClientTable(),
        learning=model.enabled, updates=model.serial, tick=GetTick(), resident=actor~=nil}
    if actor then
        row.prefab = actor.prefab
        if WICKER_TRAINING_SOLO then
            row.cycle = world.state.cycles
            row.sanity_rate = actor.components.sanity.rate
            row.wetness = actor.components.moisture:GetMoisture()
            row.gear = {}
            for slot, item in pairs(actor.components.inventory.equipslots) do
                row.gear[slot]={name=item.prefab, wet=item:GetIsWet(),
                    rate=require("wicker_sanity").WornRate(actor,item)}
            end
            row.solo = survivor.soloPlayer==true
            row.player = actor:HasTag("player") and actor.components.playercontroller~=nil and actor.sg.sg.name=="wilson"
            row.invincible = actor.components.health.invincible==true
            row.directed = survivor.playerOrder~=nil or survivor.moveOrder~=nil or survivor._craftQuestion~=nil
            row.guid = actor.GUID
            row.gold = select(2,actor.components.inventory:Has("goldnugget",1))
            row.rocks = select(2,actor.components.inventory:Has("rocks",1))
            row.flint = select(2,actor.components.inventory:Has("flint",1))
        end
        row.hp = actor.components.health.currenthealth
        row.temperature = actor.components.temperature:GetCurrent()
        row.stategraph = actor.sg.currentstate.name
        local native = actor:GetBufferedAction()
        row.native_action = native and native.action.id
        row.in_light = actor:IsInLight()
        row.phase = world.state.phase
        local inv = actor.components.inventory
        local hand, hat = inv:GetEquippedItem(EQUIPSLOTS.HANDS), inv:GetEquippedItem(EQUIPSLOTS.HEAD)
        row.hand, row.head = hand and hand.prefab, hat and hat.prefab
        row.light_seconds = require("wicker_survival").LightSupply(actor)
        row.grass = select(2,inv:Has("cutgrass",1))
        row.twigs = select(2,inv:Has("twigs",1))
        row.buffered_campfire = actor.components.builder:IsBuildBuffered("campfire")
        local grue=actor.components.grue
        if grue and grue.nextHitTime then row.dark_hit_in = grue.nextHitTime end
        row.buffered_coldfire = actor.components.builder:IsBuildBuffered("coldfire")
        local rock = inv:FindItem(function(v) return v.prefab == "heatrock" end)
        row.stone_temperature = rock and rock.components.temperature:GetCurrent()
        row.stone_guid = rock and rock.GUID
        row.stone_durability = rock and rock.components.fueled and rock.components.fueled:GetPercent()
        row.hunger = actor.components.hunger.current
        row.sanity = actor.components.sanity.current
        row.ghost = actor:HasTag("playerghost")
        local x, _, z = actor.Transform:GetWorldPosition()
        row.x, row.z = x, z
        row.ambient = GetTemperatureAtXZ(x,z)
        row.task = survivor.machine and survivor.machine.current and survivor.machine.current.id
        local pursuer=actor._wickerPursuer
        if pursuer and pursuer:IsValid() then
            row.pursuer=pursuer.prefab
            row.pursuer_distance=math.sqrt(actor:GetDistanceSqToInst(pursuer))
        end
    end
    print("[Training] SAMPLE " .. json.encode(row))
end
sample()
world:DoPeriodicTask(5, sample)
