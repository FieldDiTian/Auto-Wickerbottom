-- Permanent counterpart of wicker_control_swap. Use the same engine handoff
-- as a seamless transformation without setting a temporary main character.
local Transfer = {}
local Skills = require("permanent_swap_skills")

-- The two bursts used by the Guide swap, once at each survivor's feet.
function Transfer.Shadow(pt)
    for _, name in ipairs({"statue_transition_2", "shadow_despawn", "shadow_glob_fx"}) do
        local fx = SpawnPrefab(name)
        if fx then
            fx.Transform:SetPosition(pt.x, 0, pt.z)
            if name == "shadow_glob_fx" then
                fx.AnimState:SetScale(math.random() < .5 and -1.3 or 1.3, 1.3, 1.3)
            end
        end
    end
end

function Transfer.Capture(p)
    local old = p.old
    local inv = old.components.inventory
    inv:CloseAllChestContainers()
    old.components.locomotor:Stop()
    p.record = deepcopy(old:GetSaveRecord())
    p.skills = Skills.Record(old)
    p.rotation = old.Transform:GetRotation()
    p.clothes = old.components.skinner:GetClothing()
    local explorer = old.player_classified and old.player_classified.MapExplorer
    p.maps = explorer and explorer:RecordAllMaps()
end

function Transfer.Replace(p, prefab)
    local wear = p.clothes
    local skin = prefab == p.record.prefab and wear.base or prefab.."_none"
    TheNet:SpawnSeamlessPlayerReplacement(p.id, prefab, skin, wear.body, wear.hand, wear.legs, wear.feet)
end

function Transfer.Stage(p, body, old)
    p.new = body
    -- DST serializes immediately after each callback, even while the second
    -- request has not run. Keep the original save readable until commit.
    p.getsave = body.GetSaveRecord
    body.GetSaveRecord = function() return p.record end
    if body.components.playercontroller then body.components.playercontroller:Enable(false) end
    -- Character-specific despawn hooks handle Abigail, shadow minions and
    -- Wurt's world modifier. The generic reroll also ejects socketed gear.
    if (old.prefab == "wendy" or old.prefab == "waxwell" or old.prefab == "wurt") and old._OnDespawn then
        old:_OnDespawn()
    elseif old.prefab == "walter" and old.woby and old.woby:IsValid() then
        -- OnLoad recreates Woby and the bag from the record. Rerolling here
        -- would also drop everything from the original bag in the world.
        old.woby:Remove()
    end
    old.Physics:SetActive(false)
    old:Hide()
    old.DynamicShadow:Enable(false)
    old.MiniMapEntity:SetEnabled(false)
    old.Network:SetClassifiedTarget(body)
    if old.components.attuner then old.components.attuner:TransferComponent(body) end
    local explorer = body.player_classified and body.player_classified.MapExplorer
    if explorer and p.maps then explorer:LearnAllMaps(p.maps) end
    body.Physics:Teleport(p.record.x, 0, p.record.z)
    body.sg:GoToState("idle")
end

-- Keep the real item entities and backpack contents. A normal load is only
-- needed when an old entity has already been removed by a network tick.
local function carry(old, body)
    local src, dst = old.components.inventory, body.components.inventory
    dst.ignoresound, dst.silentfull = true, true
    for slot, item in pairs(shallowcopy(src.itemslots)) do
        if item.persists then dst:GiveItem(src:RemoveItemBySlot(slot), slot) end
    end
    for slot, item in pairs(shallowcopy(src.equipslots)) do
        if item.persists then
            local gear = src:Unequip(slot)
            if gear and not dst:Equip(gear) then dst:GiveItem(gear) end
        end
    end
    dst.ignoresound, dst.silentfull = false, false
    local leader = old.components.leader
    if leader and body.components.leader then
        for follower in pairs(shallowcopy(leader.followers)) do
            local leash = old.components.petleash
            if follower:IsValid() and not (leash and leash:GetPets()[follower]) then
                leader:RemoveFollower(follower)
                body.components.leader:AddFollower(follower)
            end
        end
    end
end

function Transfer.Apply(p, donor)
    local body = p.new
    local record = donor.record
    local data = deepcopy(record.data)
    -- Skin and apparel have already been validated for the receiving account.
    -- A stale portal destination or transformation must never follow a body.
    data.skinner, data.migration, data.playeravatardata = nil, nil, nil
    data.skilltreeupdater = deepcopy(donor.skills)
    -- SetPersistData loads only the incoming body's builder on a fresh player.
    -- SaveForReroll/LoadForReroll would merge the former owner's unlocks and
    -- buffered buildings, so neither is called here.
    data.seamlessplayerswapper = deepcopy(p.record.data.seamlessplayerswapper)
    local live = not p.recovering and donor.old:IsValid()
    if live then data.inventory = nil end
    body.Physics:Teleport(record.x, record.y or 0, record.z)
    body.Transform:SetRotation(donor.rotation)
    body:SetPersistData(data)
    if live then carry(donor.old, body) end
    if body.SnapCamera then body:SnapCamera() end
    body:PushEvent("teleported")
end

function Transfer.Save(p)
    p.new.GetSaveRecord = p.getsave
    if p.new.components.playercontroller then p.new.components.playercontroller:Enable(true) end
    SerializeUserSession(p.new, true)
end

function Transfer.Recover(p, pending)
    p.recovering = true
    p.old, p.new = p.new, nil
    pending[p.id] = p
    TheWorld:DoTaskInTime(3, function()
        if pending[p.id] == p then
            pending[p.id] = nil
            print("[PermanentSwap] recovery timed out, reconnect to restore saved character")
        end
    end)
    -- Allow the engine to finish the failed callback and retire its old
    -- entity before starting another replacement for the same user.
    TheWorld:DoTaskInTime(0, function()
        if pending[p.id] == p and p.old:IsValid() and not p.old._despawning then
            local ok, err = pcall(Transfer.Replace, p, p.record.prefab)
            if not ok then print("[PermanentSwap] recovery failed", err) end
        end
    end)
end

return Transfer
