-- Summon the resident at an imported save's busiest camp, the way a player
-- would bring her home. Sent by train.py for --fresh trials and by
-- launch.py --real-home. Safe to send to every shard: only the owner
-- master summons, and a saved resident is brought back online instead.
local prepareHome = ...
local world = TheWorld
local travel = world.components.wicker_shard_travel
local survivor = world.components.wicker_survivor

local solo=WICKER_TRAINING_SOLO==true
if solo then
    assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
    assert(not survivor.record and not survivor.actor and not survivor.playerOrder)
    -- One independent player owns all decisions in this isolated world.
    -- No synthetic holder, approval responses, supplies or preset camp.
    survivor.soloPlayer=true
end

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
            -- A lone worldgen piece (an abandoned crock pot with recipe
            -- cards) is not a camp: a camp has two base structures.
            local kinds = 0
            for _, v in ipairs(nearby) do if weights[v.prefab] then kinds = kinds + 1 end end
            if kinds >= 2 and (not score or points > score or points == score and (x < bestX or x == bestX and z < bestZ)) then
                best, score, bestX, bestZ = entity, points, x, z
            end
        end
    end
    if solo then
        assert(world.state.cycles==0 and not best,"expected day zero without an inherited base")
        return assert(portal,"missing starting portal")
    end
    return assert(best or portal, "No camp or Florid Postern in imported world")
end

-- Imported games may have already used the summoning item. Use the same
-- recovery eligibility as the resident's guide, without duplicating a
-- traveler or replacing a saved character and their inventory.
local function startResident()
    if not travel.initialReady then
        world:DoTaskInTime(.25, startResident)
        return
    end
    if not travel:OwnsPlayer() then return end
    if survivor.offline and survivor.record then
        assert(travel:SetOnline(true))
        return
    end
    local missing=travel.MissingResident or travel.MissingOriginal
    if not Shard_IsMaster() then return end
    if travel:HasSummoned() and not (missing and missing(travel)) then
        if travel.lossProbe then world:DoTaskInTime(.5,startResident) end
        return
    end
    local anchor = camp()
    local home = anchor:GetPosition()
    local offset = FindWalkableOffset(home, 0, 3, 16, true, false)
    local point = home + assert(offset, "No walkable spawn point next to camp")
    -- Select the same camp and spawn as the unmodified source before a test
    -- fixture adds a structure, but include it in the very first inventory.
    if prepareHome then prepareHome() end
    assert(travel:TrySummon({x=point.x,z=point.z,origin={x=home.x,z=home.z}}))
    print("[Training] CAMP " .. anchor.prefab .. " " .. tostring(home))
end
startResident()
