-- Shared plant classes for harvest and fertilization. A depleted grass
-- tuft is still a garden plant but has no native fertilization action.
local Garden={Reach=40,BerryReach=48}
Garden.Berries={berrybush=true,berrybush2=true,berrybush_juicy=true}
Garden.Orchard={bananabush=true,rock_avocado_bush=true}
for name in pairs(Garden.Berries) do Garden.Orchard[name]=true end
Garden.Transplants={grass=true,sapling=true,sapling_moon=true,monkeytail=true}
for name in pairs(Garden.Orchard) do Garden.Transplants[name]=true end
Garden.Fertilizable=Garden.Transplants
-- A player's plot of 41 tufts and 82 saplings lay 28 to 59 south of one hearth.
-- It stood ripe all year while the chests ran out of twigs, so she had no axe,
-- no log and no torch, and died in the dark (SV1). Planted ones are home's.
-- Twelve monkeytails a few steps outside the yard and thirty spiky bushes
-- inside it stood ripe for eighty days (SV1).
Garden.Patch={grass=true,sapling=true,sapling_moon=true,monkeytail=true,marsh_bush=true}
Garden.PatchReach=60
-- Above this the outer plot is picked after the other chores.
Garden.PatchStock=200
function Garden.InPatch(v,home)
    local plant=Garden.Patch[v.prefab] and v.components and v.components.pickable
    return plant and plant.transplanted and home and v:GetPosition():DistSq(home)<=Garden.PatchReach^2 or false
end
Garden.Plants={depleted_grass=true,marsh_bush=true}
for name in pairs(Garden.Fertilizable) do Garden.Plants[name]=true end

function Garden.InFeedRange(name,home,pos)
    if not Garden.Orchard[name] then return false end
    local radius=Garden.Berries[name] and Garden.BerryReach or Garden.Reach
    return pos:DistSq(home)<=radius^2
end

Garden.Fertilizers={"spoiled_food","rottenegg","poop","guano","compost"}
Garden.FertilizerSet={}
for _,name in ipairs(Garden.Fertilizers) do Garden.FertilizerSet[name]=true end
return Garden
