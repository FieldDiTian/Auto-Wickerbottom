-- Keep the original worldgen spawner and its child awake on a clientless server.
for _,name in GLOBAL.ipairs({"crabking_spawner","crabking"}) do
    AddPrefabPostInit(name,function(v)
        if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
            and GLOBAL.TheWorld.ismastersim and not GLOBAL.TheWorld:HasTag("cave") then
            v.entity:SetCanSleep(false)
        end
    end)
end
