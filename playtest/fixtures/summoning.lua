-- Run after a real player has crafted the quill and successfully dropped their
-- first paper in a private test world. Exercise the other rituals on that same
-- live player so duplicate summons would be visible in the survivor/AllPlayers.
local world = TheWorld
assert(world.ismastersim and TheNet:IsDedicatedOfflineCluster())
local survivor = world.components.wicker_survivor
local actor = assert(survivor.actor)
local player
for _, candidate in ipairs(AllPlayers) do
    if candidate ~= actor and candidate.prefab == "wilson" then player = candidate; break end
end
assert(player, "join as the test Wilson first")
local ritual = require("wicker_summoning")
local invoke, calls = ritual.Invoke, {}
local owned = {}
local function create(name)
    local item = assert(SpawnPrefab(name))
    owned[#owned+1] = item
    return item
end
local function place(name, dx, dz)
    local item = create(name)
    local p = player:GetPosition()
    item.Transform:SetPosition(p.x+dx, 0, p.z+dz)
    return item
end
local function cleanup()
    ritual.Invoke = invoke
    for _, item in ipairs(owned) do if item:IsValid() then item:Remove() end end
end
ritual.Invoke = function(target, ...)
    calls[target.prefab] = (calls[target.prefab] or 0) + 1
    return invoke(target, ...)
end
local ok, err = pcall(function()
    local inv = player.components.inventory
    local pit = place("firepit", 3, 0)
    local fuel = create("wicker_summoning_papyrus")
    assert(inv:GiveItem(fuel))
    pit.components.fueled:SetPercent(.25)
    local before = pit.components.fueled.currentfuel
    assert(ACTIONS.ADDFUEL.fn(BufferedAction(player, pit, ACTIONS.ADDFUEL, fuel)))
    assert(calls.firepit == 1 and not fuel:IsValid() and pit.components.fueled.currentfuel > before)
    local furnace = place("dragonflyfurnace", -3, 0)
    local incinerated = create("wicker_summoning_papyrus")
    assert(furnace.components.container:GiveItem(incinerated))
    assert(ACTIONS.INCINERATE.fn(BufferedAction(player, furnace, ACTIONS.INCINERATE)))
    assert(calls.dragonflyfurnace == 1 and not incinerated:IsValid())
    local chest = place("treasurechest", 0, 3)
    local decoration = create("wicker_summoning_papyrus")
    assert(inv:GiveItem(decoration))
    local actions = {}
    decoration:CollectActions("USEITEM", player, chest, actions, true)
    assert(table.contains(actions, ACTIONS.WICKER_ADORN))
    assert(not ACTIONS.WICKER_ADORN.fn(BufferedAction(player, chest, ACTIONS.WICKER_ADORN, decoration)))
    assert(calls.treasurechest == 1 and decoration:IsValid() and decoration.components.inventoryitem:GetGrandOwner()==player)
    local count = 0
    for _, candidate in ipairs(AllPlayers) do if candidate.prefab=="wickerbottom" then count=count+1 end end
    assert(count==1 and survivor.actor==actor)
end)
cleanup()
print(ok and "[Summoning] PASS native pit fuel, furnace incineration, occupied adornment retains paper, same live actor"
    or "[Summoning] FAIL "..tostring(err))
