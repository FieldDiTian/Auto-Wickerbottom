-- SetCanSleep(false) cannot restart the SG of a Guardian that already
-- hibernated. Only the private Caves test shard loads this server mod.
local function keepAwake(v)
    if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
        and GLOBAL.TheWorld.ismastersim and GLOBAL.TheWorld:HasTag("cave") then
        v.entity:SetCanSleep(false)
        if v.prefab=="minotaur" then GLOBAL.print("[Champion] GARDEN birth",v.GUID) end
    end
end
AddPrefabPostInit("minotaur",keepAwake)
AddPrefabPostInit("pillar_ruins",keepAwake)
