-- Swap control between the Guide holder and the robot. The player takes
-- over Wickerbottom's body and the robot drives the player's character.
--
-- The player's body change is the stock seamless swap (the one Wonkey uses):
-- the engine gives the client a new player entity. Everything else follows
-- WX-78's backup body: the real item entities move between bodies (no
-- copies), stats move as absolute values, and both sides trade places.
--
--   forward  player H (character P) -> new player body W (Wickerbottom)
--            robot  R (Wickerbottom) -> new robot body N (character P)
--   back     the same steps in reverse, with the same button.
--
-- Guides always stay with the player; a full inventory drops them at the
-- player's feet. Logging out while swapped hands Wickerbottom back to the
-- robot at once and stores the character's state with the player, who is
-- switched back on the next join.
local Swap = {}

local GUIDE = "wicker_command_quill"
local TAG = "wicker_control_swapped"
Swap.TAG = TAG

-- userid -> swap in flight, waiting for the engine's new player body.
local pending = {}

local function survivor() return TheWorld.components.wicker_survivor end
local function travel() return TheWorld.components.wicker_shard_travel end

-- Maxwell's shadow servants appear in this burst.
local function fx(pt)
    if not pt then return end
    local a = SpawnPrefab("statue_transition_2")
    if a then a.Transform:SetPosition(pt.x, 0, pt.z) end
    local b = SpawnPrefab("shadow_despawn")
    if b then b.Transform:SetPosition(pt.x, 0, pt.z) end
    local c = SpawnPrefab("shadow_glob_fx")
    if c then
        c.AnimState:SetScale(math.random() < .5 and -1.3 or 1.3, 1.3, 1.3)
        c.Transform:SetPosition(pt.x, 0, pt.z)
    end
end
Swap.Fx = fx

local function stats(e)
    local c = e.components
    return {
        health = c.health and c.health.currenthealth,
        penalty = c.health and c.health.penalty,
        hunger = c.hunger and c.hunger.current,
        sanity = c.sanity and c.sanity.current,
        temperature = c.temperature and c.temperature:GetCurrent(),
        moisture = c.moisture and c.moisture:GetMoisture(),
    }
end

local function applyStats(e, s)
    local c = e.components
    if not s then return end
    if s.penalty and c.health then c.health:SetPenalty(s.penalty) end
    if s.health and c.health and not c.health:IsDead() then
        c.health:SetCurrentHealth(math.max(1, s.health))
        c.health:ForceUpdateHUD(true)
    end
    if s.hunger and c.hunger then c.hunger:SetCurrent(s.hunger, true) end
    if s.sanity and c.sanity then c.sanity:SetCurrent(s.sanity) end
    if s.temperature and c.temperature then c.temperature:SetTemperature(s.temperature) end
    if s.moisture and c.moisture then c.moisture:SetMoistureLevel(s.moisture) end
end

-- Character state the body keeps (recipes, Wolfgang's might, Woodie's curse,
-- Warly's food memory and so on). Save records inside would spawn copies,
-- so components holding entities move separately or not at all.
local SKIP = {
    inventory=true, petleash=true, leader=true, follower=true, seamlessplayerswapper=true,
    skilltreeupdater=true, playercontroller=true, playeractionpicker=true,
    health=true, hunger=true, sanity=true, temperature=true, moisture=true,
    debuffable=true, locomotor=true, rider=true, socketholder=true,
}

local function holdsRecord(t, depth)
    if type(t) ~= "table" or depth > 6 then return false end
    if t.prefab ~= nil then return true end
    for _, v in pairs(t) do
        if holdsRecord(v, depth + 1) then return true end
    end
    return false
end

-- Crafted structures waiting to be placed (a chest made from the crafting
-- menu, not yet put down) belong to whoever made them. The stock swap
-- already carries the player's to their new body, so the builder data
-- copied between bodies leaves them out; the robot's own kits move
-- separately.
local function withoutKits(name, data)
    if name ~= "builder" or type(data) ~= "table" or data.buffered_builds == nil then return data end
    local copy = shallowcopy(data)
    copy.buffered_builds = nil
    return copy
end

local function componentData(src, forPlayer)
    local out = {}
    if not (src and src:IsValid()) then return out end
    for name, cmp in pairs(src.components) do
        if not SKIP[name] and cmp.OnSave and not (forPlayer and name == "skinner") then
            local ok, data, refs = pcall(cmp.OnSave, cmp)
            if ok and data ~= nil and refs == nil and not holdsRecord(data, 0) then
                out[name] = withoutKits(name, data)
            end
        end
    end
    return out
end

local function kits(e)
    local b = e and e:IsValid() and e.components.builder
    return b and shallowcopy(b.buffered_builds or {}) or {}
end

local function giveKits(e, list)
    local b = e and e.components.builder
    if not b then return end
    for name in pairs(list or {}) do
        if IsRecipeValid == nil or IsRecipeValid(name) then b:SetBuildBuffered(name, true) end
    end
end

local function loadComponents(dst, data)
    for name, saved in pairs(data or {}) do
        local cmp = dst.components[name]
        if cmp and cmp.OnLoad then
            local ok, err = pcall(cmp.OnLoad, cmp, deepcopy(saved))
            if not ok then print("[Wickerbot] SWAP component", name, err) end
        end
    end
end

local function copyComponents(src, dst)
    if src and dst and src:IsValid() and src.prefab == dst.prefab then
        loadComponents(dst, componentData(src, dst.userid ~= nil and dst.userid ~= ""))
    end
end

local function isGuide(item) return item and item.prefab == GUIDE end

local function settle(inv, item, slot)
    if not item:IsValid() then return end
    inv:GiveItem(item, slot)
    local ii = item.components.inventoryitem
    if ii and not ii:IsHeld() then
        local x, y, z = inv.inst.Transform:GetWorldPosition()
        item.Transform:SetPosition(x, 0, z)
        ii:OnDropped(true)
    end
end

-- Heavy things the player is hauling in the body slot (a packed building
-- from the Moving Box mod, a statue, a suspicious marble piece) are the
-- player's own errand: they stay on the player's body like the Guide.
local function hauled(item) return item ~= nil and item:HasTag("heavy") end

local function wear(inv, item)
    local ok = not (item.components.equippable and item.components.equippable:IsRestricted(inv.inst))
        and inv:Equip(item)
    if not ok then settle(inv, item) end
end

-- Move every persistent item from src to dst, keeping slots (or the slots
-- recorded before the stock swap shuffled them). Guides are set aside for
-- the player. opts.keep: src is the player's body, which keeps what it
-- hauls. opts.overflow: dst is the player's body; gear for a slot it is
-- hauling with goes to this other inventory instead.
local function moveItems(src, dst, guides, slots, opts)
    local si, di = src.components.inventory, dst.components.inventory
    if not si or not di then return end
    opts = opts or {}
    si:ReturnActiveItem()
    for _, item in ipairs(si:FindItems(isGuide)) do
        local owner = item.components.inventoryitem.owner
        local box = owner and (owner.components.inventory or owner.components.container)
        local taken = box and box:RemoveItem(item, true)
        if taken then guides[#guides + 1] = taken end
    end
    di.ignoresound, di.silentfull = true, true
    for slot, worn in pairs(shallowcopy(si.equipslots)) do
        if not (opts.keep and hauled(worn)) then
            local equip = si:Unequip(slot)
            if equip and equip.persists then
                local busy = opts.overflow and hauled(di.equipslots[slot])
                if busy then wear(opts.overflow.components.inventory, equip) else wear(di, equip) end
            end
        end
    end
    for slot in pairs(shallowcopy(si.itemslots)) do
        local item = si:RemoveItemBySlot(slot)
        if item and item.persists then settle(di, item, slots and slots[item] or slot) end
    end
    di.ignoresound, di.silentfull = false, false
end

local function detachPets(e)
    local leash, list = e.components.petleash, {}
    if leash then
        for pet in pairs(shallowcopy(leash:GetPets())) do
            leash:DetachPet(pet)
            list[#list + 1] = pet
        end
    end
    return list
end

local function attachPets(e, list)
    local leash, leader = e.components.petleash, e.components.leader
    for _, pet in ipairs(list or {}) do
        if pet:IsValid() then
            local follower = pet.components.follower
            if follower and follower.leader ~= e and leader then
                if follower.leader and follower.leader.components.leader then
                    follower.leader.components.leader:RemoveFollower(pet)
                end
                leader:AddFollower(pet)
            end
            if leash then leash:AttachPet(pet) end
        end
    end
end

local function moveFollowers(src, dst)
    local a, b = src.components.leader, dst.components.leader
    if not a or not b then return end
    for f in pairs(shallowcopy(a.followers)) do
        if f:IsValid() then
            a:RemoveFollower(f)
            b:AddFollower(f)
        end
    end
end

local function moveDebuffs(src, dst)
    local d = dst.components.debuffable
    if d then
        for name in pairs(shallowcopy(d.debuffs)) do d:RemoveDebuff(name) end
    end
    if src:IsValid() and src.components.debuffable then src.components.debuffable:TransferComponent(dst) end
end

-- Skill trees travel by skill name: the engine's selection bitfield holds
-- only the first 32 skills.
local function skills(e)
    local s = e.components.skilltreeupdater
    local names = s and s:GetActivatedSkills()
    if not names then return nil end
    local copy = {}
    for name in pairs(names) do copy[name] = true end
    return {prefab=e.prefab, names=copy}
end

local function valid(e, saved)
    return saved and saved.prefab == e.prefab and e.components.skilltreeupdater ~= nil
end

-- The robot has no client to network to, so record each skill and run its
-- server effects directly (tags, recipes, stat changes), as a load would.
local function setSkills(e, saved)
    if not valid(e, saved) then return end
    local s = e.components.skilltreeupdater
    s:SetSkipValidation(true)
    for name in pairs(saved.names) do
        if s.skilltree:ActivateSkill(name, e.prefab) then
            local ok, err = pcall(s.ActivateSkill_Server, s, name)
            if not ok then print("[Wickerbot] SWAP skill", name, err) end
        end
    end
    s:SetSkipValidation(false)
end

-- A player body gets its tree through the stock handshake: the server
-- applies the stored blob once the client reports in, validates it against
-- the client's experience and networks every skill. The stock swap left the
-- previous character's blob here, which this character would ignore.
local function giveSkills(body, saved)
    if not valid(body, saved) then return end
    local list = {}
    for name in pairs(saved.names) do list[#list + 1] = name end
    table.sort(list)
    local s = body.components.skilltreeupdater
    s.skilltreeblob = (#list > 0 and table.concat(list, ",") or "!") .. "|0"
    s.skilltreeblobprefab = body.prefab
end

local function dismount(e)
    local rider = e.components.rider
    if rider and rider:IsRiding() then rider:ActualDismount() end
    if e.components.locomotor then e.components.locomotor:Stop() end
end

local function pause(e)
    local inv = e.components.inventory
    if inv then inv:CloseAllChestContainers() end
    dismount(e)
end

-- Put the robot in a new body of another character, through the same
-- restore path as logging her back in.
local function rebody(prefab, pt)
    local s, t = survivor(), travel()
    local shelf = require("wicker_book_shelf")
    s.savedBookLoans = shelf.Save(s)
    s.savedFaunaHeld = require("wicker_fauna_claims").Save(s).held
    s.taskState = s.machine and s.machine:Save() or s.taskState
    local old, machine = s.actor, s.machine
    s.record = {prefab=prefab, x=pt.x, y=0, z=pt.z, data={}}
    s.worldEntities, s.pendingRefs = {}, nil
    s.actor, s.machine = nil, nil
    local ok, err = pcall(t.spawn)
    if ok and s.actor and s.actor:IsValid() and s.actor ~= old then return s.actor end
    print("[Wickerbot] SWAP robot body failed", err)
    s.record, s.worldEntities = nil, nil
    s.actor, s.machine = old, machine
end

local function teleport(e, pt, rot)
    if e.Physics then e.Physics:Teleport(pt.x, 0, pt.z) else e.Transform:SetPosition(pt.x, 0, pt.z) end
    if rot then e.Transform:SetRotation(rot) end
    if e.SnapCamera then e:SnapCamera() end
    e:PushEvent("teleported")
end

local function giveGuides(player, guides)
    for _, guide in ipairs(guides) do settle(player.components.inventory, guide) end
end

local function markSwapped(player, on)
    if on then
        player:AddTag(TAG)
        -- The stock swap speaks with the main character's lines; she is
        -- Wickerbottom now.
        if player.components.talker then player.components.talker.speechproxy = nil end
    else
        player:RemoveTag(TAG)
    end
end

local function tell(player, message)
    if player and player.userid and player.userid ~= "" and SendModRPCToClient then
        SendModRPCToClient(GetClientModRPC("wicker_player_orders", "feedback"), player.userid, message)
    end
end

local function blocked(player)
    local s, t = survivor(), travel()
    if not s or not t then return "本分片不可用 / Shard unavailable" end
    local bot = s.actor
    if not t:OwnsPlayer() or s.offline or not bot or not bot:IsValid() or t.trip or t.leaving or t.dismissing then
        return "请等奶奶在本分片上线 / Wait until she is online on this shard"
    end
    if IsEntityDeadOrGhost(player) or IsEntityDeadOrGhost(bot) then
        return "鬼魂不能交换，先复活 / A ghost can't swap; revive first"
    end
    local swapper = player.components.seamlessplayerswapper
    if not swapper or not player.userid or player.userid == "" then return "无法交换 / Can't swap" end
    if s.swap then
        if s.swap.userid ~= player.userid then
            return "只有交换的玩家能换回 / Only the player who swapped can swap back"
        end
    elseif next(swapper.main_data) ~= nil then
        return "请先解除你当前的变身 / End your current transformation first"
    end
    if pending[player.userid] then return "正在交换 / Already swapping" end
end

function Swap.Swapped(userid)
    local s = survivor()
    return s and s.swap and s.swap.userid == userid or false
end

function Swap.Request(player)
    local why = blocked(player)
    if why then return false, why end
    local s = survivor()
    local bot, back = s.actor, s.swap ~= nil
    local p = {old=player, back=back, pets=detachPets(player), slots={}}
    for slot, item in pairs(player.components.inventory.itemslots) do p.slots[item] = slot end
    p.skills = back and s.swap.robotSkills or skills(player)
    pending[player.userid] = p
    pause(player)
    fx(player:GetPosition())
    fx(bot:GetPosition())
    local swapper = player.components.seamlessplayerswapper
    if back then swapper:SwapBackToMainCharacter() else swapper:_StartSwap(bot.prefab) end
    TheWorld:DoTaskInTime(10, function()
        -- The engine never sent the new body: leave both as they were.
        if pending[player.userid] == p then
            pending[player.userid] = nil
            require("wicker_feedback").Refused(player,"swap","等待新角色超时，交换已取消 / Timed out waiting for the new character")
            if player:IsValid() then attachPets(player, p.pets) end
        end
    end)
    return true, back and "正在换回控制权 / Swapping back" or "正在交换控制权 / Swapping control"
end

-- The engine's new player body has arrived (stock swap already moved the old
-- body's items and stat percentages into it).
local function complete(body, p)
    local s = survivor()
    local old, bot = p.old, s.actor
    if not bot or not bot:IsValid() then
        attachPets(body, p.pets)
        require("wicker_feedback").Refused(body,"swap","交换时没有找到奶奶 / Wickerbottom disappeared during the swap")
        return
    end
    local here, there, rot = body:GetPosition(), bot:GetPosition(), bot.Transform:GetRotation()
    local mine = stats(old:IsValid() and old or body)
    local hers = stats(bot)
    local robotSkills = not p.back and skills(bot) or nil
    -- Swapping back, the robot's body carries the player's tree.
    -- The tree recorded at the swap wins: a reloaded robot body keeps only
    -- the stored blob, not live skills.
    local returning = p.back and (s.swap.playerSkills or skills(bot)) or nil
    pause(bot)
    local robot = rebody(old.prefab, here)
    if not robot then
        attachPets(body, p.pets)
        require("wicker_feedback").Refused(body,"swap","奶奶的新身体生成失败，已保持原状 / Could not make her new body, nothing else changed")
        return
    end
    local guides = {}
    -- Player's character -> robot.
    moveItems(body, robot, guides, p.slots, {keep=true})
    moveFollowers(old:IsValid() and old or body, robot)
    attachPets(robot, p.pets)
    moveDebuffs(body, robot)
    copyComponents(old, robot)
    giveKits(robot, kits(bot))
    applyStats(robot, mine)
    setSkills(robot, p.skills)
    -- Robot's body -> player.
    moveItems(bot, body, guides, nil, {overflow=robot})
    moveFollowers(bot, body)
    attachPets(body, detachPets(bot))
    moveDebuffs(bot, body)
    copyComponents(bot, body)
    applyStats(body, hers)
    if returning then giveSkills(body, returning) end
    teleport(body, there, rot)
    giveGuides(body, guides)
    bot:Remove()
    if p.back then
        s.swap = nil
        markSwapped(body, false)
    else
        s.swap = {userid=body.userid, robotSkills=robotSkills, playerSkills=p.skills}
        markSwapped(body, true)
    end
    fx(here)
    fx(there)
    print(string.format("[Wickerbot] CONTROL_SWAP %s player=%s robot=%s", p.back and "back" or "forward", body.prefab, robot.prefab))
    tell(body, p.back and "已换回控制权 / Control swapped back"
        or "你现在操控奶奶，机器人接管你的角色；再点一次换回 / You now play Wickerbottom and she plays your character; press again to swap back")
end

-- A player who logged out while swapped comes back as Wickerbottom carrying
-- their own character's things: switch them back to their character.
local function restore(body, p)
    giveSkills(body, p.restore.skills)
    loadComponents(body, p.restore.comps)
    applyStats(body, p.restore.stats)
    markSwapped(body, false)
    print("[Wickerbot] CONTROL_SWAP restored", body.prefab)
end

function Swap.OnSwapped(body)
    local p = body.userid and pending[body.userid]
    if not p then return end
    pending[body.userid] = nil
    if p.restore then restore(body, p) else complete(body, p) end
end

-- Logging out, or leaving through a portal, while swapped: Wickerbottom goes
-- back to the robot now, and the player's session keeps their character's
-- things until they join again.
function Swap.Leave(player)
    local s = survivor()
    if not s or not s.swap or not player or s.swap.userid ~= player.userid then return end
    pending[player.userid] = nil
    local bot = s.actor
    local store = {}
    if bot and bot:IsValid() then
        local here = player:GetPosition()
        store.stats = stats(bot)
        store.comps = componentData(bot, true)
        store.skills = s.swap.playerSkills or skills(bot)
        local mine = stats(player)
        pause(bot)
        pause(player)
        local robot = rebody(player.prefab, here)
        if robot then
            local guides = {}
            moveItems(player, robot, guides, nil, {keep=true})
            moveFollowers(player, robot)
            attachPets(robot, detachPets(player))
            moveDebuffs(player, robot)
            copyComponents(player, robot)
            giveKits(robot, kits(bot))
            applyStats(robot, mine)
            setSkills(robot, s.swap.robotSkills)
            moveItems(bot, player, guides, nil, {overflow=robot})
            moveFollowers(bot, player)
            attachPets(player, detachPets(bot))
            moveDebuffs(bot, player)
            giveGuides(player, guides)
            bot:Remove()
            fx(here)
        end
    end
    local swapper = player.components.seamlessplayerswapper
    if swapper then swapper.main_data.wicker_swap = store end
    s.swap = nil
    markSwapped(player, false)
    print("[Wickerbot] CONTROL_SWAP left", player.userid)
end

-- A joining player: keep the swap mark, or finish a swap-back left from a
-- logout.
function Swap.Join(player)
    if not player.userid or player.userid == "" then return end
    local swapper = player.components.seamlessplayerswapper
    if not swapper then return end
    if Swap.Swapped(player.userid) then
        markSwapped(player, true)
        return
    end
    local store = swapper.main_data.wicker_swap
    if store and swapper.main_data.prefab and swapper.main_data.prefab ~= player.prefab then
        pending[player.userid] = {restore=store}
        swapper:SwapBackToMainCharacter()
    end
end

-- Client fix for the stock hearing component. A swap removes it from the
-- old body (UnregisterHUD) but leaves its equip listeners and its pending
-- first update behind; the old body's gear then changes as items move out,
-- and the listener indexes the missing component (playerhearing.lua:43).
local HEARING_EVENTS = {"equip", "unequip", "inventoryclosed"}
local function fromHearing(fn)
    local info = type(fn) == "function" and debug and debug.getinfo and debug.getinfo(fn, "S")
    return info and info.source and info.source:find("playerhearing", 1, true) ~= nil
end
function Swap.GuardHearing(self, inst)
    local remove = self.OnRemoveFromEntity
    function self:OnRemoveFromEntity()
        local listeners = inst.event_listeners
        for _, event in ipairs(HEARING_EVENTS) do
            local fns = listeners and listeners[event] and listeners[event][inst]
            if fns then
                for i = #fns, 1, -1 do
                    if fromHearing(fns[i]) then inst:RemoveEventCallback(event, fns[i]) end
                end
            end
        end
        for task in pairs(inst.pendingtasks or {}) do
            if fromHearing(task.fn) then task:Cancel() end
        end
        if remove then return remove(self) end
    end
end

function Swap.Install(world)
    world:ListenForEvent("ms_playerdisconnected", function(_, data)
        if data and data.player then Swap.Leave(data.player) end
    end)
end

function Swap.Player(inst)
    if not TheWorld.ismastersim then return end
    inst:ListenForEvent("ms_playerseamlessswaped", Swap.OnSwapped)
    inst:DoTaskInTime(1, function(player) Swap.Join(player) end)
end

return Swap
