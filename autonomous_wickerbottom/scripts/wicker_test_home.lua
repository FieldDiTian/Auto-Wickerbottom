local Home = {}
local layout = require("wicker_home_layout")
local CARDINAL = { {1, 0}, {0, 1}, {-1, 0}, {0, -1} }
local CLEARABLE = { grass=true, sapling=true, flower=true, evergreen=true, evergreen_sparse=true,
    deciduoustree=true, twiggytree=true, berrybush=true, berrybush2=true, berrybush_juicy=true,
    carrot_planted=true, flint=true, rocks=true, cutgrass=true, twigs=true, seeds=true }

local function point(f, x, z)
    return Vector3(f.x + x*f.dx - z*f.dz, 0, f.z + x*f.dz + z*f.dx)
end

local function safeGround(pt)
    return TheWorld.Map:IsAboveGroundAtPoint(pt:Get()) and not TheWorld.Map:IsPointNearHole(pt)
end

local function footprint(f)
    local scenery = {}
    for _, ent in ipairs(TheSim:FindEntities(f.x, 0, f.z, 34, nil, {"FX", "INLIMBO", "DECOR"})) do
        local x, _, z = ent.Transform:GetWorldPosition()
        local u = (x-f.x)*f.dx + (z-f.z)*f.dz
        local v = (z-f.z)*f.dx - (x-f.x)*f.dz
        if u >= -27 and u <= 16 and v >= -22 and v <= 15 then
            if CLEARABLE[ent.prefab] then
                table.insert(scenery, ent)
            elseif ent:HasOneOfTags("structure", "blocker", "boulder", "pond", "multiplayer_portal",
                    "epic", "beehive", "spiderden", "houndmound", "beefalo") then
                return nil
            end
        end
    end
    return scenery
end

local function inspectCoast(f, root)
    local map = TheWorld.Map
    for x = -24, 12, 4 do
        for z = -20, 12, 4 do
            if not safeGround(point(f, x, z)) then return end
        end
    end
    for _, entry in ipairs(layout.fixtures) do
        if not safeGround(point(f, entry.x, entry.z)) then return end
    end
    for _, field in ipairs(layout.fields) do
        if not map:CanPlowAtPoint(point(f, field.x, field.z):Get()) then return end
        -- Plowability accepts a whole tile even when a particular hoe hole
        -- intersects a worldgen object. Check every intended hole before
        -- changing turf or planting anything in this candidate footprint.
        for _,dx in ipairs({-1,1}) do
            for _,dz in ipairs({-1,1}) do
                local pt=point(f,field.x+dx,field.z+dz)
                if not map:CanTillSoilAtPoint(pt.x,0,pt.z,true) then return end
            end
        end
    end
    local scenery = footprint(f)
    if not scenery then return end

    local kelp = {}
    for z = -8, 8, 4 do
        for x = 16, 28, 4 do
            local pt = point(f, x, z)
            if map:IsOceanTileAtPoint(pt:Get()) and safeGround(point(f, x-4, z)) then
                -- A shore tile's centre can be too close to the visual overhang
                -- for a root. Walk out from the beach until native deployment fits.
                for offset = 0, 6 do
                    local water = point(f, x+offset, z)
                    if map:IsOceanAtPoint(water:Get()) and root.components.deployable:CanDeploy(water) then
                        table.insert(kelp, water)
                        break
                    end
                end
                break
            end
        end
        if #kelp == 4 then return f, kelp, scenery end
    end
end

local function findSite(actor, root)
    local map = TheWorld.Map
    local tx, tz = map:GetTileCoordsAtPoint(actor.Transform:GetWorldPosition())
    local w, h = map:GetSize()
    local function tryTile(ix, iz)
        if ix < 0 or iz < 0 or ix >= w or iz >= h then return end
        local x, _, z = map:GetTileCenterPoint(ix, iz)
        if not map:IsOceanTileAtPoint(x, 0, z) then return end
        for i, d in ipairs(CARDINAL) do
            if map:IsAboveGroundAtPoint(x-4*d[1], 0, z-4*d[2]) then
                local f = {x=x-20*d[1], z=z-20*d[2], dx=d[1], dz=d[2], rotation=-(i-1)*90}
                local frame, kelp, scenery = inspectCoast(f, root)
                if frame then return frame, kelp, scenery end
            end
        end
    end
    -- Visit the nearest coast first. Check each tile once, including concave shores.
    for radius = 1, math.max(w, h) do
        for step = -radius, radius do
            for _, side in ipairs({-1, 1}) do
                local f, kelp, scenery = tryTile(tx+step, tz+side*radius)
                if f then return f, kelp, scenery end
                if math.abs(step) < radius then
                    f, kelp, scenery = tryTile(tx+side*radius, tz+step)
                    if f then return f, kelp, scenery end
                end
            end
        end
    end
    error("No coast fits the isolated home and four legal kelp locations")
end

local function findAt(prefab, pt)
    for _, inst in ipairs(TheSim:FindEntities(pt.x, 0, pt.z, 0.3, nil, {"INLIMBO"})) do
        if inst.prefab == prefab then return inst end
    end
end

local function setTile(pt, tile)
    local map = TheWorld.Map
    local tx, tz = map:GetTileCoordsAtPoint(pt:Get())
    map:SetTile(tx, tz, assert(WORLD_TILES[tile], tile))
    assert(map:GetTile(tx, tz) == WORLD_TILES[tile], tile .. " tile was not applied")
end

-- The coastal test kitchen faces salt water. Place a freshwater pond outside
-- the compound when world generation did not already provide a nearby one.
local function addTestPond(f)
    local existing=TheSim:FindEntities(f.x,0,f.z,44,{"pond"},{"INLIMBO"})
    if #existing>0 then return end
    for _,u in ipairs({-34,-30,-38,-26}) do
        for _,v in ipairs({18,22,14,-22,0}) do
            local pt=point(f,u,v)
            if safeGround(pt) and TheWorld.Map:IsPassableAtPoint(pt:Get()) and
                not TheWorld.Map:IsGroundTargetBlocked(pt) and
                #TheSim:FindEntities(pt.x,0,pt.z,3,nil,{"INLIMBO","FX","DECOR"},{"structure","blocker","tree","boulder","pond"})==0 then
                local pond=SpawnPrefab("pond")
                pond.Transform:SetPosition(pt:Get())
                return
            end
        end
    end
end

local function plantFields(f)
    local hoe = assert(SpawnPrefab("farm_hoe"))
    local planted, empty = 0, 0
    for _, field in ipairs(layout.fields) do
        setTile(point(f, field.x, field.z), "FARMING_SOIL")
        for _, dx in ipairs({-1, 1}) do
            for _, dz in ipairs({-1, 1}) do
                local pt = point(f, field.x+dx, field.z+dz)
                assert(hoe.components.farmtiller:Till(pt), "Farm hole blocked at " .. tostring(pt))
                local soil = assert(findAt("farm_soil", pt))
                if field.x == 8 then
                    local seed = SpawnPrefab("carrot_seeds")
                    assert(seed.components.farmplantable:Plant(soil))
                    assert(findAt("farm_plant_carrot", pt))
                    planted = planted + 1
                else
                    empty = empty + 1
                end
            end
        end
    end
    hoe:Remove()
    return planted, empty
end

local function makeHome(actor)
    local root = assert(SpawnPrefab("bullkelp_root"))
    local f, kelp, scenery = findSite(actor, root)
    for _, ent in ipairs(scenery) do ent:Remove() end
    for _, floor in ipairs(layout.floors) do setTile(point(f, floor.x, floor.z), floor.tile) end
    local planted, empty = plantFields(f)
    local counts, cattle, lick, supplyChest = {}, nil, nil, nil
    for _, entry in ipairs(layout.fixtures) do
        local pt = point(f, entry.x, entry.z)
        local inst = assert(SpawnPrefab(entry.prefab), entry.prefab)
        inst.Transform:SetPosition(pt:Get())
        if entry.rotation then inst:SetOrientation(entry.rotation + f.rotation) end
        if entry.prefab == "firesuppressor" then
            -- New test sites only. Preserve native fuel and saved machine states.
            inst.components.machine:TurnOff()
            assert(not inst.components.machine:IsOn() and not inst.components.fueled:IsEmpty())
        elseif entry.prefab == "birdcage" then
            local bird = assert(SpawnPrefab("crow"))
            assert(inst.components.occupiable:CanOccupy(bird) and inst.components.occupiable:Occupy(bird))
            assert(inst.components.occupiable:GetOccupant() == bird)
        elseif entry.prefab == "bookstation" then
            for _,title in ipairs({"book_silviculture","book_horticulture","book_horticulture_upgraded"}) do
                assert(inst.components.container:GiveItem(assert(SpawnPrefab(title))))
            end
        elseif entry.prefab == "treasurechest" and not supplyChest then
            supplyChest = inst
        elseif entry.prefab == "beefalo" then
            cattle = inst
        elseif entry.prefab == "saltlick" then
            lick = inst
        end
        counts[entry.prefab] = (counts[entry.prefab] or 0) + 1
    end
    for i, pt in ipairs(kelp) do
        local item = i == 1 and root or SpawnPrefab("bullkelp_root")
        assert(item.components.deployable:Deploy(pt, TheWorld), "Kelp root refused water placement")
        local plant = assert(findAt("bullkelp_plant", pt))
        if i == 1 then plant.components.pickable:FinishGrowing() end
    end
    local domestic = cattle.components.domesticatable
    domestic:DeltaDomestication(0.20)
    cattle.components.hunger:SetPercent(.10)
    local twigs = assert(SpawnPrefab("twigs"))
    twigs.components.stackable:SetStackSize(8)
    assert(supplyChest.components.container:GiveItem(twigs))
    local can=assert(SpawnPrefab("wateringcan"))
    can.components.finiteuses:SetUses(0)
    assert(supplyChest.components.container:GiveItem(can))
    addTestPond(f)
    lick:AlertNearbyCritters()
    assert(domestic:GetDomestication() > 0 and not domestic:IsDomesticated()
        and cattle.components.hunger.current > 0 and cattle:IsNear(lick, TUNING.SALTLICK_CHECK_DIST))
    local list = {}
    for prefab, n in pairs(counts) do table.insert(list, prefab .. "=" .. n) end
    table.sort(list)
    print("[Wickerbot] HOME_FIXTURES " .. table.concat(list, " "))
    print(string.format("[Wickerbot] HOME_STATE farm_tiles=%d carrot_plants=%d empty_holes=%d cage=crow ocean_kelp=%d domestication=%.3f obedience=%.3f beef_hunger=%.1f salt_uses=%d",
        #layout.fields, planted, empty, #kelp, domestic:GetDomestication(), domestic:GetObedience(),
        cattle.components.hunger.current, lick.components.finiteuses:GetUses()))
    return f
end

function Home.Build(actor, restoredActor)
    local state = assert(TheWorld.components.wicker_test_site)
    local restored = state.frame ~= nil
    local f = state.frame or makeHome(actor)
    state.frame = f
    -- The fixture spawns mature plants directly, bypassing the native transplant
    -- action. Identify those exact garden plants on new and restored test homes.
    for _,entry in ipairs(layout.fixtures) do
        if entry.zone=="garden" then
            local plant=findAt(entry.prefab,point(f,entry.x,entry.z))
            if plant then plant:AddTag("wicker_test_garden_plant") end
        end
    end
    local site = point(f, 0, 0)
    if not restoredActor or not restored then actor.Physics:Teleport(site:Get()) end
    actor:ListenForEvent("ms_playerjoined", function(_, visitor)
        if visitor == actor or not visitor.userid or visitor.userid == "" then return end
        visitor:DoTaskInTime(1, function()
            local pt = point(f, 3, 3)
            visitor.Physics:Teleport(pt:Get())
        end)
        visitor:DoTaskInTime(8, function()
            for _, entry in ipairs(layout.fixtures) do
                if entry.prefab == "berrybush" then
                    local bush = findAt("berrybush", point(f, entry.x, entry.z))
                    if bush then bush.components.pickable:FinishGrowing() end
                end
            end
        end)
    end, TheWorld)
    print(string.format("[Wickerbot] TEST_HOME position=%s fixtures=%d restored=%s coast_dx=%d coast_dz=%d",
        tostring(site), #layout.fixtures, tostring(restored), f.dx, f.dz))
    local hearth=TheWorld.components.wicker_hearth
    local fixturePit
    for _,entry in ipairs(layout.fixtures) do
        if entry.prefab=="firepit" then
            fixturePit=findAt(entry.prefab,point(f,entry.x,entry.z))
            break
        end
    end
    if not hearth:GetHome() then hearth:SetHome(site) end
    state.resolveHome=function()
        local trial=TheWorld._wickerScenario
        if trial and trial.active and trial.scratchPit and trial.scratchPit:IsValid() then
            return trial.scratchPit:GetPosition(),trial.scratchPit
        end
        return hearth:GetHome(),fixturePit and fixturePit:IsValid() and fixturePit or nil
    end
    return state.resolveHome
end

return Home
