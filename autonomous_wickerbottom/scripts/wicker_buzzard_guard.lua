-- Let a gestalt buzzard drop fall back to vanilla's removal when its circling
-- shadow cannot stay in the world.
--
-- During a drop, vanilla TryDropBuzzard picks a player from migrationmanager,
-- spawns a circling shadow over them, then indexes ent.shadow without a check.
-- circler:Start() moves the new shadow next to the player. When no client is
-- near the player, the engine puts the shadow to sleep inside that
-- SetPosition call; OnEntitySleep stores it back in the migration node and
-- removes it, so ent.shadow stays nil and the server crashes. Wickerbottom is
-- a player with no client, so this happens whenever the human players are
-- away from her (or none is connected). A stale cached migration node has the
-- same effect.
--
-- In that case vanilla's own answer for "no player to drop on" applies: the
-- buzzard is removed. Any other error is raised unchanged.
local Guard={}

local function guarded(cb)
    return function(ent,population)
        local hadShadow=ent.shadow~=nil and ent.shadow:IsValid()
        local ok,result=pcall(cb,ent,population)
        if ok then return result end
        if not hadShadow and ent.shadow==nil and ent:IsValid()
            and tostring(result):find("field 'shadow'",1,true) then
            print("[Wickerbot] BUZZARD_DROP shadow unavailable, buzzard removed",tostring(ent))
            ent:Remove()
            return true -- stop iteration, as vanilla does after one drop
        end
        error(result,0)
    end
end

function Guard.Install(manager)
    local forEach=manager.ForEachEntityInMigration
    if not forEach or manager._wickerBuzzardGuard then return end
    manager._wickerBuzzardGuard=true
    manager.ForEachEntityInMigration=function(self,migrator_type,cb,...)
        if cb and MIGRATION_TYPES and migrator_type==MIGRATION_TYPES.MUTATED_BUZZARD_GESTALT then
            cb=guarded(cb)
        end
        return forEach(self,migrator_type,cb,...)
    end
end

return Guard
