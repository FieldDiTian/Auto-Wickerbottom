-- Probe: how many ice-staff hits freeze a brightshade and how long it stays frozen.
assert(TheNet:IsDedicatedOfflineCluster())
local w=TheWorld
local a=assert(w.components.wicker_survivor.actor)
local f={x=a:GetPosition().x,z=a:GetPosition().z,dx=1,dz=0}

local function pt(x,z) return Vector3(f.x+x*f.dx-z*f.dz,0,f.z+x*f.dz+z*f.dx) end
local plant=SpawnPrefab("lunarthrall_plant")
plant.entity:SetCanSleep(false)
plant.Transform:SetPosition(pt(-30,0):Get())
local ice=plant.components.freezable
local t0=GetTime()
local function show(tag)
    print(string.format("[Duel] PROBE %s t=%.1f state=%s cold=%.2f resist=%.2f extra=%.2f wear=%s sg=%s",tag,GetTime()-t0,
        tostring(ice.state),ice.coldness,ice:ResolveResistance(),ice.extraresist or 0,tostring(ice:GetTimeToWearOff()),plant.sg.currentstate.name))
end
plant:DoTaskInTime(3,function()
    for k=1,6 do ice:AddColdness(1); show("hit"..k) end
end)
plant:DoPeriodicTask(2,function() show("tick") end)
plant:DoTaskInTime(70,function()
    -- Second round: refreeze after it thawed, to see the diminishing returns.
    for k=1,12 do ice:AddColdness(1); show("rehit"..k); if ice:IsFrozen() then break end end
end)
plant:DoTaskInTime(110,function() print("[Duel] ".."DONE") end)
