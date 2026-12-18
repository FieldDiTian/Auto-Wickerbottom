-- The isolated server has no client to wake the desert. Keep the native
-- childspawner ticking. It still owns landing, targeting and respawn.
local function keepAwake(e)
    if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
        and GLOBAL.TheWorld.ismastersim and not GLOBAL.TheWorld:HasTag("cave") then
        e.entity:SetCanSleep(false)
        if e.prefab=="dragonfly" or e.prefab=="dragonfly_spawner" then
            GLOBAL.print("[Champion] LAVA birth",e.prefab,e.GUID)
        end
    end
end
AddPrefabPostInit("dragonfly_spawner",keepAwake)
AddPrefabPostInit("dragonfly",keepAwake)
AddPrefabPostInit("lava_pond",keepAwake)
AddPrefabPostInit("lavae",keepAwake)
