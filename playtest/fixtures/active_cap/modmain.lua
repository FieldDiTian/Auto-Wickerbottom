-- Wait for the original world timer and cap animation before summoning a
-- resident. No client wake bubble is present on these offline shards.
AddPrefabPostInit("toadstool_cap",function(v)
    if GLOBAL.TheNet:IsDedicated() and GLOBAL.TheNet:IsDedicatedOfflineCluster()
        and GLOBAL.TheWorld.ismastersim and GLOBAL.TheWorld:HasTag("cave") then
        v.entity:SetCanSleep(false)
        local poll
        poll=v:DoPeriodicTask(.5,function()
            if v:HasToadstool() and v.components.workable and v.components.workable:CanBeWorked() and not v:IsAsleep() then
                poll:Cancel()
                GLOBAL.print("[Champion] CAP_READY",v.GUID,v.components.workable:GetWorkLeft())
            elseif v:GetTimeAlive()>60 then poll:Cancel() end
        end)
    end
end)
