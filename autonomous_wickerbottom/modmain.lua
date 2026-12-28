local G = GLOBAL
PrefabFiles = {"wicker_singularity"}
RegisterInventoryItemAtlas("images/inventoryimages/wicker_command_book.xml", "wicker_command_book.tex")
RegisterInventoryItemAtlas("images/inventoryimages/wicker_command_book.xml", "wicker_command_book_open.tex")
for frame = 1, 8 do
    RegisterInventoryItemAtlas("images/inventoryimages/wicker_guide_turn.xml", "wicker_guide_turn_"..frame..".tex")
end
RegisterInventoryItemAtlas("images/inventoryimages/wicker_summoning_papyrus.xml", "wicker_summoning_papyrus.tex")
require("wicker_update_notice").Install(G, modinfo.name)
require("wicker_autopause").Install(G)
AddClassPostConstruct("screens/redux/pausescreen", function(screen) require("wicker_autopause").PauseMenu(screen, G) end)
local Ritual = require("wicker_summoning")
Ritual.Register(env)
local ShadowRitual=require("wicker_shadow_ritual")
ShadowRitual.Register(env)
require("wicker_command_area").Configure(GetModConfigData)
require("wicker_quill_ui").Register(env)
require("wicker_feedback").Register(env)
require("wicker_quill_dismiss").Register(env)
require("wicker_pack").Register(env)
local CraftPermission=require("wicker_craft_permission")
CraftPermission.Register(env,G)
local RaidResponse=require("wicker_raid_response")
RaidResponse.Register(env)
require("wicker_brightshade").Register(AddPrefabPostInit)
require("wicker_route_hazards").Register(AddPrefabPostInit)
require("wicker_keepout").Register(AddPrefabPostInit)
AddComponentPostInit("inventory", require("wicker_guide_inventory").RestoreLegacySlot)
AddComponentPostInit("migrationmanager", require("wicker_buzzard_guard").Install)
AddSimPostInit(function()
    if G.TheWorld and G.TheWorld.ismastersim then require("wicker_flingomatic").WatchSmoke() end
end)
for _,name in G.ipairs(require("wicker_corpse_guard").CORPSES) do
    AddPrefabPostInit(name.."corpse",require("wicker_corpse_guard").Install)
end
AddPrefabPostInit("nutrients_overlay",require("wicker_field_moisture").Track)
-- Every player body carries the status label: the robot can drive any
-- character while a player has swapped control with her.
AddPlayerPostInit(require("wicker_activity").Init)
AddPlayerPostInit(require("wicker_control_swap").Player)
AddComponentPostInit("playerhearing",require("wicker_control_swap").GuardHearing)
for _,name in G.ipairs({"boat","boat_grass","boat_ancient"}) do
    AddPrefabPostInit(name,function(inst)
        if G.TheWorld.ismastersim then require("wicker_boat_trip").Launched(inst) end
    end)
end
AddPlayerPostInit(require("wicker_book_lending").Player)
require("wicker_book_lending").PatchBuilders(G.require("components/builder"), G.require("components/builder_replica"))
local Driver = require("wicker_driver")
local mode = GetModConfigData("mode")
local testAutoSummon = GetModConfigData("test_auto_summon")
local learning = GetModConfigData("learning")
local autonomous = GetModConfigData("autonomous_missions")
local profileTest = GetModConfigData("perf_sampling")
local testObserver = GetModConfigData("test_observer")
local debugLog = GetModConfigData("debug_log")
local agentMode = GetModConfigData("agent")
require("wicker_raid").RegisterWarnings(AddPrefabPostInit)

local function addWorldComponents(inst)
    if inst.ismastersim then
        -- Test-home mode places fixtures and smoke mode drives scripted actions.
        -- A hosted world must always use the normal summoning and foraging rules.
        if not (G.TheNet:IsDedicated() and G.TheNet:IsDedicatedOfflineCluster()) then
            mode,testAutoSummon="forage",false
        end
        require("wicker_werepig_hunt").TrackWorld(inst)
        local stackable=require("components/stackable")
        require("wicker_giant_harvest").WatchStackable(stackable)
        require("wicker_pig_claims").WatchStackable(stackable)
        require("wicker_light_fuel").TrackWorld(inst)
        inst:AddComponent("wicker_hearth")
        inst:AddComponent("wicker_guide_registry")
        inst.components.wicker_guide_registry.send=function(id,...)
            SendModRPCToShard(GetShardModRPC("wicker_unique_guide","registry"),id,...)
        end
        inst:AddComponent("wicker_survivor")
        inst.components.wicker_survivor._craftChat=CraftPermission.Send
        inst.components.wicker_survivor._raidDialog=RaidResponse.Send
        inst.components.wicker_survivor._developmentTest=testAutoSummon==true
        require("wicker_debug_log").Install(inst,modinfo.version,debugLog~=false)
        require("wicker_autonomy").Configure(autonomous,modinfo.version)
        require("wicker_agent").Install(inst,modinfo.version,agentMode)
        require("wicker_control_swap").Install(inst)
        require("wicker_book_lending").Install(inst)
        inst:AddComponent("wicker_experience")
        inst.components.wicker_experience.enabled=learning==true
        inst:AddComponent("wicker_shard_travel")
        if mode == "home" and not inst:HasTag("cave") then inst:AddComponent("wicker_test_site") end
    end
end
AddPrefabPostInit("forest",addWorldComponents)
AddPrefabPostInit("cave",addWorldComponents)

AddShardModRPCHandler("wicker_unique_guide","registry",function(sender,...)
    local registry=G.TheWorld and G.TheWorld.components.wicker_guide_registry
    if registry then registry:Receive(sender,...) end
end)
AddComponentPostInit("builder",function(builder)
    local native=builder.MakeRecipeFromMenu
    builder.MakeRecipeFromMenu=function(self,recipe,skin)
        if recipe and recipe.name=="wicker_guide" and not G.Shard_IsMaster() then
            local registry=G.TheWorld.components.wicker_guide_registry
            if registry then registry:RequestCraft(self,function() native(self,recipe,skin) end) end
            return
        end
        return native(self,recipe,skin)
    end
end)

local shardNS="autonomous_wickerbottom"
AddShardModRPCHandler(shardNS,"presence",function(id,...)
    local travel=G.TheWorld and G.TheWorld.components.wicker_shard_travel
    if travel then travel:Hear(id,...) end
end)
AddShardModRPCHandler(shardNS,"parcel",function(id,...)
    local travel=G.TheWorld and G.TheWorld.components.wicker_shard_travel
    if travel then travel:Delivered(id,...) end
end)
-- Only the shard that validated possession of the Guide can send this RPC.
-- Ground casts and material handovers still run beside their actual targets.
AddShardModRPCHandler(shardNS,"guide_control",function(id,kind,userid,session)
    if (kind~="status" and kind~="cancel" and kind~="report") or G.TheWorld.meta.session_identifier~=session then return end
    if kind=="report" and not G.TheWorld.components.wicker_shard_travel:OwnsPlayer() then
        SendModRPCToShard(GetShardModRPC(shardNS,"guide_reply"),G.tostring(id),userid,
            "奶奶正在切换分片，请稍后再试 / Shard changed, please retry")
        return
    end
    local orders=require("wicker_player_orders")
    local ok,message=orders.Control(kind)
    if ok==nil then ok,message=orders.NoOrder(kind) end
    if not ok then return require("wicker_feedback").Refused({userid=userid},kind,message) end
    SendModRPCToShard(GetShardModRPC(shardNS,"guide_reply"),G.tostring(id),userid,message)
end)
AddShardModRPCHandler(shardNS,"guide_reply",function(_,userid,message)
    SendModRPCToClient(GetClientModRPC("wicker_player_orders","feedback"),userid,message)
end)
-- Stock player actions, distance checks and the migrate stategraph still run.
-- Only this sessionless actor uses the world's persistent shard transfer.
for _,name in G.ipairs({"cave_entrance_open","cave_exit"}) do
    AddPrefabPostInit(name,function(inst)
        local m=inst.components.worldmigrator
        if not m then return end
        local native=m.Activate
        m.Activate=function(self,doer)
            local w=G.TheWorld.components
            if w.wicker_survivor and w.wicker_survivor.actor==doer then
                local a=doer:GetBufferedAction()
                if not a or a.action~=G.ACTIONS.MIGRATE or a.target~=inst then return false,"NODESTINATION" end
                return w.wicker_shard_travel:UsePortal(doer,inst,a.wickerExpedition)
            end
            -- A player who swapped control hands Wickerbottom back before
            -- leaving the shard, and is switched back on arrival.
            local swap=require("wicker_control_swap")
            local swapped=doer and doer:HasTag(swap.TAG)
            if swapped then swap.Leave(doer) end
            local ok,why=native(self,doer)
            if swapped and not ok then swap.Join(doer) end
            return ok,why
        end
    end)
end

AddPrefabPostInit("fireflies",function(inst)
    if G.TheWorld.ismastersim then require("wicker_light_fuel").TrackFireflies(inst) end
end)

AddPrefabPostInit("pigman",function(inst)
    if G.TheWorld.ismastersim then require("wicker_werepig_hunt").TrackPig(inst) end
end)
AddPrefabPostInit("beefalo",function(inst)
    if G.TheWorld.ismastersim then inst:AddComponent("wicker_beefalo_training") end
end)
AddPrefabPostInit("poop",function(inst)
    if G.TheWorld.ismastersim then require("wicker_pig_village").SpawnedManure(inst) end
end)
AddPrefabPostInit("pighouse",function(inst)
    if G.TheWorld.ismastersim then require("wicker_werepig_hunt").TrackHut(inst) end
end)

local function gateReplication(actor, world)
    -- A stock player constructor reads TheWorld.net on clients. A bot already
    -- in the world can replicate before that field exists during a cold join.
    local audience = actor
    local pending = {}
    actor.Network:SetClassifiedTarget(actor)
    actor.player_classified.Network:SetClassifiedTarget(actor)

    local function publish(target)
        if audience~=target then
            actor.Network:SetClassifiedTarget(target)
            audience=target
            if target==nil then G.print("[Wickerbot] REPLICATION enabled for active players") end
        end
    end

    local function refresh()
        local clients = G.GetPlayerClientTable()
        if #clients == 0 then
            publish(actor)
            return
        end
        local first, loading
        for _, client in G.ipairs(clients) do
            local player = client.userid and client.userid ~= "" and G.LookupPlayerInstByUserID(client.userid)
            if player and player:IsValid() then
                pending[client.userid]=nil
                if not first or audience==player then first=player end
            else
                loading=true
            end
        end
        -- A classified target can be one client or everyone. Preserve an
        -- established observer while a new client is still constructing its
        -- world. Authentication can precede its appearance in the client list.
        if loading or G.next(pending) then publish(first or actor)
        else publish(nil) end
    end
    actor:ListenForEvent("ms_clientauthenticationcomplete",function(_,data)
        if data and data.userid and data.userid~="" then
            pending[data.userid]=true
            refresh()
        else
            publish(actor)
        end
    end,world)
    actor:ListenForEvent("ms_clientdisconnected",function(_,data)
        if data and data.userid then pending[data.userid]=nil end
    end,world)
    actor:DoPeriodicTask(.5,refresh)
    return refresh
end

AddSimPostInit(function()
    local world = G.TheWorld
    if world == nil or not world.ismastersim or not world.components.wicker_shard_travel then
        return
    end
    if profileTest then Driver.EnablePerformance(world) end
    if testObserver then require("wicker_test_observer").Install(world) end
    local travel=world.components.wicker_shard_travel
    travel.forwardGuide=function(player,kind)
        if travel:OwnsPlayer() then return false end
        local peer=travel:Peer(travel.owner)
        if not peer then return false end
        SendModRPCToShard(GetShardModRPC(shardNS,"guide_control"),travel.owner,kind,player.userid,peer.session)
        return true
    end
    local survivor=world.components.wicker_survivor
    -- Keep the complete native new-player sequence (loadout, stats, skin,
    -- skill tree), changing its first spawn point for this actor alone.
    local spawner=world.components.playerspawner
    local defaultSpawn=spawner.SpawnAtNextLocation
    local ritualActor,ritualPosition
    spawner.SpawnAtNextLocation=function(self,inst,player)
        if player==ritualActor then
            local point=ritualPosition
            ritualActor,ritualPosition=nil,nil
            return self:SpawnAtLocation(inst,player,point.x,0,point.z,true)
        end
        return defaultSpawn(self,inst,player)
    end
    local function spawn(record,portal,migration,point)
        if survivor.actor and survivor.actor:IsValid() then return end
        -- While a player has swapped control, she drives their character.
        local saved=record or survivor.record
        local prefab=saved and saved.prefab or "wickerbottom"
        local actor = G.assert(G.SpawnPrefab(prefab), "Stock player prefab unavailable: "..G.tostring(prefab))
        actor:AddTag("wicker_autonomous_survivor")
        local function activity() require("wicker_activity").Update(actor,survivor) end
        activity()
        actor:DoPeriodicTask(.2,activity)
        ShadowRitual.WatchDeath(actor)
        require("wicker_recovery").Track(actor)
        require("wicker_stolen").Track(actor)
        require("wicker_light_gear").Watch(actor)
        -- With no client nearby the engine otherwise suspends entity updates.
        actor.entity:SetCanSleep(false)
        local Carried=require("wicker_carried")
        actor:DoPeriodicTask(Carried.EVERY,Carried.Update)
        local refreshAudience=gateReplication(actor, world)
        -- The stock prefab installs these in its native setowner handler.
        -- Attach the input components without assigning a client to the entity.
        actor:AddComponent("playeractionpicker")
        actor:AddComponent("playercontroller")
        actor.components.playeractionpicker:PushActionFilter(function(_, action)
            if actor:HasTag("playerghost") then return action.ghost_valid end
            return not action.ghost_exclusive
        end, G.ACTION_FILTER_PRIORITIES.default)
        -- Finish the stock Lua spawn sequence. The prefab has an empty userid,
        -- so the game's serializer has no network user session to write.
        if record then
            -- SpawnAtLocation resolves migrationdata and plays the arrival
            -- effect itself. Seed the restore at the paired mouth only once.
            local x,y,z=portal.Transform:GetWorldPosition()
            record.x,record.y,record.z=x,y,z
            record.puid,record.rx,record.ry,record.rz=nil,nil,nil,nil
            record.data.migration=migration
            survivor.record,survivor.worldEntities,survivor.pendingRefs=record,nil,nil
        end
        local restored = survivor:Attach(actor)
        if restored and record and travel.trip and travel.trip.kind=="bulbs" then
            -- Register the restored native emitter before the delayed brain
            -- startup. The normal LightWatcher still measures the result.
            local light=require("wicker_equipped_light")
            light.Attach(actor)
            light.Sync(actor,true)
        end
        CraftPermission.Attach(survivor,actor)
        if not restored then
            if point then ritualActor,ritualPosition=actor,point end
            G.SpawnNewPlayerOnServerFromSim(actor.GUID, "wickerbottom_none", "", "", "", "", nil, { 0 })
        end
        travel.summoned=true
        if point and not restored then
            -- Publish the first frames and spawn sound to clients already in
            -- the world, using the same cold-join gate as normal replication.
            refreshAudience()
            Ritual.Appear(actor)
        end

        if not actor:HasTag("playerghost") then actor.components.inventory:Open() end
        actor:DoTaskInTime(2, function()
            if mode == "smoke" and not restored then
                Driver.SmokeTest(actor)
            else
                local home = mode == "home" and not world:HasTag("cave") and require("wicker_test_home").Build(actor, restored) or nil
                Driver.StartForaging(actor, home)
            end
        end)
    end
    travel:Start(spawn,function(id,...)
        SendModRPCToShard(GetShardModRPC(shardNS,"presence"),id,...)
    end,Ritual.Dismiss,function(point,accepted)
        return Ritual.ResolveRequest(world,point,accepted)
    end,Ritual.GroundBurn,function(id,...)
        SendModRPCToShard(GetShardModRPC(shardNS,"parcel"),id,...)
    end)
    world:DoTaskInTime(2,function()
        travel.initialReady=true
        if not travel:OwnsPlayer() then return end
        if travel.incoming or travel.firstSpawn then travel:Land()
        else
            local fixture=mode=="smoke" or mode=="home" or testAutoSummon
            if not survivor.offline and (survivor.record or fixture and travel:AllowTestSpawn()) then spawn() end
        end
    end)
end)
