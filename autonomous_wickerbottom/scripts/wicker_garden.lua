-- Shared plant classes for harvest and fertilization. A depleted grass
-- tuft is still a garden plant but has no native fertilization action.
local Garden={Reach=40,BerryReach=48}
Garden.Berries={berrybush=true,berrybush2=true,berrybush_juicy=true}
Garden.Orchard={bananabush=true,rock_avocado_bush=true}
for name in pairs(Garden.Berries) do Garden.Orchard[name]=true end
Garden.Transplants={grass=true,sapling=true,sapling_moon=true,monkeytail=true}
for name in pairs(Garden.Orchard) do Garden.Transplants[name]=true end
Garden.Fertilizable=Garden.Transplants
Garden.Plants={depleted_grass=true}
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
