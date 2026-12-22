-- Provide the wake bubble normally supplied by a client camera. No
-- prefab creation, cooldown changes, target selection or state changes.
for _,name in GLOBAL.ipairs({"batbosscave","bat_boss","bat_boss_shadow"}) do
    AddPrefabPostInit(name,function(v)
        if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
            and GLOBAL.TheWorld.ismastersim and GLOBAL.TheWorld:HasTag("cave") then
            v.entity:SetCanSleep(false)
        end
    end)
end
