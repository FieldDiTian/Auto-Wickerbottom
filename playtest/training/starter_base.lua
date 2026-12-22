-- A player's starter base beside the Florid Postern, built once when an E05
-- world is generated (tools/generate_world.py --base). Structures only: the
-- chests are empty, and there is no food, material or farmland. Every
-- generated world, development and acceptance alike, gets the same base.
local portal
for _, v in pairs(Ents) do if v.prefab == "multiplayer_portal" then portal = v break end end
assert(portal, "no Florid Postern")
local map = TheWorld.Map
local rows = {
    {"firepit", 0, 0}, {"researchlab", -4, -3}, {"researchlab2", -4, 3},
    {"cookpot", 4, -2}, {"cookpot", 4, 2}, {"icebox", 6, 0},
    {"treasurechest", -7, -1.5}, {"treasurechest", -7, 1.5}, {"treasurechest", -9, -1.5}, {"treasurechest", -9, 1.5},
    {"meatrack", 1, -6}, {"meatrack", 1, 6},
}
local function clear(c, r)
    for _, row in ipairs(rows) do
        local x, z = c.x + row[2], c.z + row[3]
        if not map:IsPassableAtPoint(x, 0, z) or map:IsPointNearHole(Vector3(x, 0, z))
            or #TheSim:FindEntities(x, 0, z, 1.5, nil, {"INLIMBO", "NOBLOCK", "FX", "player"}) > 0 then return false end
    end
    return true
end
local origin = portal:GetPosition()
local centre
for radius = 10, 40, 2 do
    for i = 0, 15 do
        local a = i * math.pi / 8
        local c = origin + Vector3(radius * math.cos(a), 0, radius * math.sin(a))
        if clear(c) then centre = c break end
    end
    if centre then break end
end
assert(centre, "no clear ground for the starter base")
for _, row in ipairs(rows) do
    local inst = assert(SpawnPrefab(row[1]))
    inst.Transform:SetPosition(centre.x + row[2], 0, centre.z + row[3])
end
print(string.format("[Training] STARTER_BASE %.1f %.1f structures=%d", centre.x, centre.z, #rows))
