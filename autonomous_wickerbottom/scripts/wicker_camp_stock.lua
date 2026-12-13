local Stock={}

-- Two fresh field fires can be needed during the same Deerclops warning.
function Stock.WinterCampGrass(actor)
    local recipe=TheWorld.state.iswinter and GetValidRecipe("campfire")
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do
        if ing.type=="cutgrass" then return 2*math.max(1,RoundBiasedUp(ing.amount*actor.components.builder.ingredientmod)) end
    end
    return 0
end

function Stock.WoodGoal()
    if TheWorld.state.iswinter then
        return math.min(20,2+math.ceil(2*TUNING.TOTAL_DAY_TIME/TUNING.MED_FUEL))
    end
    return 5
end

return Stock
