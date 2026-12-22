-- A dedicated Caves shard with no camera puts new entities to sleep.
-- Register before the engine resolves sleep state, never change aggro.
AddPrefabPostInit("vault_pillar_guard",function(v)
    if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
        and GLOBAL.TheWorld.ismastersim and GLOBAL.TheWorld:HasTag("cave") then
        -- SetCanSleep synchronously wakes even a half-built prefab.
        -- Defer its first brain update until ReplacePrefab has returned
        -- and TrackGuard has attached .trial (still in "activate").
        v:StopBrain("headless_spawn")
        v.entity:SetCanSleep(false)
        v:DoTaskInTime(0,function(guard)
            guard:RestartBrain("headless_spawn")
            GLOBAL.print("[Champion] TOWER init",guard.GUID,guard.trial~=nil,guard.sg.currentstate.name)
        end)
    end
end)
