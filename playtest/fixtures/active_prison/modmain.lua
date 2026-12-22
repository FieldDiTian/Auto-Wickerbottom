-- A clientless shard has no wake bubble. Do not change the generated
-- prison, target selection, health, AI, loot or phase transitions.
local function keepAwake(v)
    if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
        and GLOBAL.TheWorld.ismastersim and GLOBAL.TheWorld:HasTag("cave") then
        v.entity:SetCanSleep(false)
    end
end
AddPrefabPostInit("daywalker",keepAwake)
AddPrefabPostInit("daywalker_pillar",keepAwake)
AddPrefabPostInit("shadow_leech",keepAwake)
AddPrefabPostInit("daywalker_sinkhole",keepAwake)
