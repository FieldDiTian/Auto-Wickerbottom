-- Fixture setup only. Use the normal shard grant and the generated gate.
assert(TheWorld:HasTag("cave") and not Shard_IsMaster(), "expected the Caves shard")
local travel=TheWorld.components.wicker_shard_travel
local gate
for _,e in pairs(Ents) do
    if e.prefab=="atrium_gate" then gate=e break end
end
assert(gate,"world generated without an Atrium Gate")
gate.entity:SetCanSleep(false)
local origin=gate:GetPosition()+Vector3(10,0,0)
assert(TheWorld.Map:IsPassableAtPoint(origin:Get()),"Atrium starting point blocked")
TheWorld._wickerFixtureGate=gate
local requested=false
local check
check=TheWorld:DoPeriodicTask(.25,function()
    if not requested and travel.initialReady then
        local ok,why=travel:TrySummon({x=origin.x,z=origin.z})
        assert(ok or why=="pending","could not request cave resident")
        requested=true
    end
    local actor=TheWorld.components.wicker_survivor.actor
    if actor and actor._wickerBrain and travel:OwnsPlayer() then
        check:Cancel()
        print("[Champion] CAVE_READY",TheShard:GetShardId(),gate.GUID,actor.GUID,travel.epoch)
    end
end)
