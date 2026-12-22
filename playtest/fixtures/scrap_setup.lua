-- Only the isolated surface fixture supplies a prior defeat. The linked
-- witness waits for the real cave entity to despawn and send the shard RPC.
assert(TheNet:IsDedicatedOfflineCluster() and Shard_IsMaster())
local cfg=assert(SCRAP_SETUP)
local forest=assert(TheWorld.components.forestdaywalkerspawner)
local network=assert(TheWorld.shard.components.shard_daywalkerspawner)
local pile=assert(TheWorld.components.wagpunk_manager:GetBigJunk(),"missing generated junk heap")
local function out(...) print("[ScrapSetup]",...) end
assert(not forest.daywalker and not pile.daywalker)
assert(network:GetLocationName()=="cavejail" and not forest:CanSpawnFromJunk())
local count=forest.days_to_spawn
local function ready()
    if network:GetLocationName()~="forestjunkpile" then return end
    assert(not forest:CanSpawnFromJunk() and count==TUNING.DAYWALKER_RESPAWN_DAYS_COUNT)
    local start=TheWorld.state.cycles
    -- A save or a shard sync may delay the world-state notification.
    -- Issue exactly one request per observed change of cycle.
    local sent=-1
    local function advance()
        local passed=TheWorld.state.cycles-start
        if passed==sent then
            TheWorld:DoTaskInTime(.25,advance)
            return
        end
        assert(passed==sent+1,"skipped surface cycle")
        sent=passed
        out("cycle",passed,forest.days_to_spawn,forest:CanSpawnFromJunk(),forest:ShouldShakeJunk())
        assert(forest.days_to_spawn==math.max(0,count-passed) or passed==count+1)
        if passed==count+1 then
            assert(forest.bigjunk==pile and forest:ShouldShakeJunk() and forest:CanSpawnFromJunk())
            if cfg.rifts then TheWorld:PushEvent("lunarrift_opened") end
            assert((TheWorld.components.riftspawner:GetLunarRiftsEnabled() or false)==cfg.rifts)
            out("READY",pile.GUID,passed,network:GetLocationName(),cfg.rifts)
            return
        end
        assert(forest:CanSpawnFromJunk()==(passed==count))
        TheWorld:PushEvent("ms_nextcycle")
        TheWorld:DoTaskInTime(.2,advance)
    end
    advance()
end
out("start",cfg.source,pile.GUID,count,network:GetLocationName())
TheWorld:ListenForEvent("master_shardbossdefeated",function(_,data)
    if data and data.bossprefab=="daywalker" then
        out("defeat",data.shardid,network:GetLocationName())
        if cfg.source=="linked" then assert(tostring(data.shardid)=="2") end
        TheWorld:DoTaskInTime(.1,ready)
    end
end)
if cfg.source=="fixture" then Shard_SyncBossDefeated("daywalker") end
