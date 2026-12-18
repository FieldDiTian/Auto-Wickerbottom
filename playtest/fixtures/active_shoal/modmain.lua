-- Mark at construction, before the initial sleep. Changing CanSleep on an
-- already dormant shoal does not wake the native child spawner.
for _,name in GLOBAL.ipairs({"oceanfish_shoalspawner","oceanfish_medium_2"}) do
    AddPrefabPostInit(name,function(v)
        if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
            and GLOBAL.TheWorld.ismastersim and not GLOBAL.TheWorld:HasTag("cave") then
            v.entity:SetCanSleep(false)
        end
    end)
end
