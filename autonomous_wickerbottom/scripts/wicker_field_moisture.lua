local Moisture={}

local function key(x,z) return x..","..z end

-- farming_manager owns the numerical moisture grid. Observe the same
-- percentage it sends to the native soil overlay when that grid changes.
function Moisture.Track(overlay)
    if not TheWorld.ismastersim or not overlay.UpdateMoisture then return end
    local world=TheWorld
    local native=overlay.UpdateMoisture
    local index
    overlay.UpdateMoisture=function(inst,percent)
        native(inst,percent)
        if not index then
            local tx,tz=world.Map:GetTileCoordsAtPoint(inst.Transform:GetWorldPosition())
            index=key(tx,tz)
            world._wickerSoilLevels=world._wickerSoilLevels or {}
            world._wickerSoilLevels[index]=inst
        end
        local ground=(world.state.wetness or 0)/TUNING.SOIL_MAX_MOISTURE_VALUE
        inst._wickerSoilLevel=math.max(ground,math.max(0,math.min(1,percent)))
    end
    overlay:ListenForEvent("onremove",function()
        if index and world._wickerSoilLevels[index]==overlay then world._wickerSoilLevels[index]=nil end
    end)
end

function Moisture.Needs(tile)
    local world,map=TheWorld,TheWorld.Map
    local manager=world.components.farming_manager
    if not manager or map:GetTileAtPoint(tile:Get())~=WORLD_TILES.FARMING_SOIL then return false end
    local tx,tz=map:GetTileCoordsAtPoint(tile:Get())
    local growing,drink=false,0
    for _,entity in ipairs(map:GetEntitiesOnTileAtPoint(tile:Get())) do
        local drinker=entity.components.farmsoildrinker
        if drinker then drink=drink-drinker:GetMoistureRate() end
        if entity.plant_def and entity:HasTag("farm_plant") and not entity:HasTag("pickable")
            and not entity:HasTag("farm_plant_killjoy") then growing=true end
    end
    if not growing then return false end
    local rain=world.state.israining and (world.state.precipitationrate or 0)*(TUNING.SOIL_RAIN_MOD or 0) or 0
    local overlay=world._wickerSoilLevels and world._wickerSoilLevels[key(tx,tz)]
    if not overlay then
        local dry=manager.IsSoilMoistAtPoint and not manager:IsSoilMoistAtPoint(tile:Get()) or false
        return dry and rain<=drink,dry and rain>drink
    end
    local cap,dose=TUNING.SOIL_MAX_MOISTURE_VALUE,TUNING.WATERINGCAN_WATER_AMOUNT
    local level=math.max(overlay._wickerSoilLevel*cap,world.state.wetness or 0)
    local evaporation=0
    if rain==0 then
        local temp=GetTemperatureAtXZ(tile.x,tile.z)
        local fraction=(temp-TUNING.SOIL_MIN_DRYING_TEMP)/(TUNING.SOIL_MAX_DRYING_TEMP-TUNING.SOIL_MIN_DRYING_TEMP)
        fraction=math.max(0,math.min(1,fraction))
        evaporation=-(TUNING.SOIL_MIN_TEMP_DRY_RATE+(TUNING.SOIL_MAX_TEMP_DRY_RATE-TUNING.SOIL_MIN_TEMP_DRY_RATE)*fraction)
    end
    -- Stock cans add 25 out of 100. Cover at least two pours and half a
    -- day of net demand, leaving space for the next whole pour.
    local demand=(drink+evaporation-rain)*TUNING.TOTAL_DAY_TIME*.5
    local target=math.min(math.max(dose,cap-dose),math.max(2*dose,demand))
    return level<target and rain<=drink,level<target and rain>drink
end

return Moisture
