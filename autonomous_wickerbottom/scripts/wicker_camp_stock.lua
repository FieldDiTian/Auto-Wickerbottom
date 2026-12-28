local Stock={}

-- Two fresh field fires can be needed during the same Deerclops warning.
-- Their logs as well: in a home warmed by a furnace alone she carried the
-- grass only. The Deerclops broke the furnace and stood by the log chest, and
-- she froze with six grass and four torches in her pack (SV1).
local function winterCamp(actor,name)
    local recipe=TheWorld.state.iswinter and GetValidRecipe("campfire")
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do
        if ing.type==name then return 2*math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
end
function Stock.WinterCampGrass(actor) return winterCamp(actor,"cutgrass") end
function Stock.WinterCampLogs(actor) return winterCamp(actor,"log") end

function Stock.WoodGoal()
    if TheWorld.state.iswinter then
        return math.min(20,2+math.ceil(2*TUNING.TOTAL_DAY_TIME/TUNING.MED_FUEL))
    end
    return 5
end

-- What she feeds a hearth. Boards, rope and hides burn too, but she keeps
-- them: counted as fuel they made ten days of firewood look like a winter's,
-- and the pit went out nine days into it (E05).
Stock.HEARTH={log=true,driftwood_log=true,glommerfuel=true,cutgrass=true,twigs=true,pinecone=true,charcoal=true}
-- And what she burns when those run low, with how many stay for the beds. She
-- died in the dark beside a dead pit, no twig in the house and 172 lumps of
-- rot in it (SV1). Living logs are never fuel: the user's rule.
Stock.LAST={spoiled_food=20}
Stock.LOW=40
function Stock.LastFloor(counts,name)
    local keep=Stock.LAST[name]
    if not keep then return 0 end
    local n=0
    for _,k in ipairs({"log","driftwood_log","charcoal"}) do n=n+(counts[k] or 0) end
    n=n+((counts.twigs or 0)+(counts.cutgrass or 0))/3
    return n<Stock.LOW and keep or math.huge
end

return Stock
