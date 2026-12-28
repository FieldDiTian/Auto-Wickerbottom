-- Tile centres are four world units apart. Local +x points towards the sea.
local Layout = { fixtures = {}, fields = {}, floors = {} }

local function add(zone, prefab, x, z, rotation)
    table.insert(Layout.fixtures, { zone = zone, prefab = prefab, x = x, z = z, rotation = rotation })
end

local function floor(tile, x1, x2, z1, z2)
    for x = x1, x2, 4 do
        for z = z1, z2, 4 do
            table.insert(Layout.floors, { tile = tile, x = x, z = z })
        end
    end
end

floor("ROAD", -12, 4, 0, 0)
floor("ROAD", 4, 4, -12, 8)
floor("ROAD", 8, 12, 4, 4)
floor("WOODFLOOR", -12, -4, -12, -4)
floor("CHECKER", 8, 12, -4, 0)
floor("SAVANNA", -24, -16, -12, -4)
floor("GRASS", -16, 0, 4, 12)

add("hearth", "firepit", 0, -1)
-- Player-provided protection for the test home, within reach of the hearth.
add("protection", "firesuppressor", -12, -5)
add("protection", "firesuppressor", -7, 5.5)
add("protection", "firesuppressor", 9, 4)
add("protection", "firesuppressor", 1, -11)
add("storage", "bookstation", -10.5, -1)
add("storage", "researchlab", -9.5, -7)
add("storage", "researchlab2", -6.5, -7)
for _, spot in ipairs({ {-13,-11}, {-8,-11}, {-3,-11}, {-3,-7},
                         {-3,-3}, {-8,-3}, {-13,-3}, {-13,-7} }) do
    add("storage", "treasurechest", spot[1], spot[2])
end

for _, x in ipairs({ 8, 12 }) do
    for _, z in ipairs({ -4, 0.5 }) do add("kitchen", "cookpot", x, z) end
end
add("kitchen", "icebox", 8.9, -1.75)
add("kitchen", "saltbox", 11.1, -1.75)
for _, x in ipairs({ 6.5, 10, 13.5 }) do add("kitchen", "meatrack", x, -8.5) end

for _, row in ipairs({
    { "grass", -15, 3 }, { "sapling", -15, 7 }, { "monkeytail", -15, 11 },
    { "berrybush", -5, 3.5 }, { "rock_avocado_bush", -5, 7.5 }, { "bananabush", -5, 11.5 },
}) do
    for i = 0, 2 do add("garden", row[1], row[2] + 3 * i, row[3]) end
end
for _, x in ipairs({ 8, 12 }) do
    for _, z in ipairs({ 8, 12 }) do table.insert(Layout.fields, { x = x, z = z }) end
end
add("field", "birdcage", 4.5, 10.5)

add("apiary", "beebox", -9, -17)
add("apiary", "beebox", -3, -17)
for x = -12, 0, 3 do add("apiary", "flower", x, -19.5) end

-- Vanilla fences snap to the centres of one-unit squares. Two gates give
-- riders a wider entrance on the side facing the warehouse.
for x = -24.5, -16.5 do
    add("pen", "fence", x, -11.5, 90)
    add("pen", "fence", x, -3.5, 90)
end
for z = -10.5, -4.5 do
    add("pen", "fence", -24.5, z, 0)
    local gate = z == -8.5 or z == -7.5
    add("pen", gate and "fence_gate" or "fence", -16.5, z, 0)
end
add("pen", "beefalo", -20, -7.5)
add("pen", "saltlick", -21.5, -9.5)

return Layout
