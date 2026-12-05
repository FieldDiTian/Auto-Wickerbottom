-- The new resident begins at an existing player base. The shard owns her
-- normal spawn, survival rules, controller, task policy and save record.
local world = TheWorld
local travel = world.components.wicker_shard_travel
local survivor = world.components.wicker_survivor
local model = world.components.wicker_experience
assert(TheNet:IsDedicatedOfflineCluster() and model.enabled, "offline learning required")

local function camp()
    local weights = {researchlab2=5, cookpot=4, icebox=3, treasurechest=2, firepit=1}
    local best, score, bestX, bestZ
    local portal
    for _, entity in pairs(Ents) do
        if entity.prefab == "multiplayer_portal" then portal = entity end
        if weights[entity.prefab] then
            local x, _, z = entity.Transform:GetWorldPosition()
            local nearby = TheSim:FindEntities(x, 0, z, 18, {"structure"}, {"INLIMBO"})
            local points = weights[entity.prefab] + #nearby
            if not score or points > score or points == score and (x < bestX or x == bestX and z < bestZ) then
                best, score, bestX, bestZ = entity, points, x, z
            end
        end
    end
    return assert(best or portal, "No camp or Florid Postern in imported world")
end

if WICKER_TRAINING_FIRST and Shard_IsMaster() and not travel:HasSummoned() then
    local anchor = camp()
    local home = anchor:GetPosition()
    local offset = FindWalkableOffset(home, 0, 3, 16, true, false)
    local point = home + assert(offset, "No walkable spawn point next to camp")
    assert(travel:TrySummon({x=point.x,z=point.z,origin={x=home.x,z=home.z}}))
    print("[Training] CAMP " .. anchor.prefab .. " " .. tostring(home))
end

local deaths, watched = 0, nil
local function watch(actor)
    if actor and actor ~= watched then
        watched = actor
        world:ListenForEvent("death", function()
            deaths = deaths + 1
            print("[Training] DEATH day=" .. tostring(world.state.cycles+1))
        end, actor)
    end
end

local function sample()
    local actor = survivor.actor
    watch(actor)
    local row = {sim=GetTime(), dayFraction=world.state.time,
        daySeconds=TUNING.TOTAL_DAY_TIME, scale=TheSim:GetTimeScale(), deaths=deaths, day=world.state.cycles+1, season=world.state.season, clients=#GetPlayerClientTable(),
        learning=model.enabled, updates=model.serial, tick=GetTick(), resident=actor~=nil}
    if actor then
        row.prefab = actor.prefab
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
    end
    print("[Training] SAMPLE " .. json.encode(row))
end
sample()
world:DoPeriodicTask(5, sample)
