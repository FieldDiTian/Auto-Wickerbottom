local Craft={}
local function current()
    local owner=TheWorld.components.wicker_survivor
    local o=owner and owner.playerOrder
    if o and o.kind=="read" and o.crafting and not o.made and not o.cancel then return o,owner end
end

-- Book recipes stay off her own planner. Only a read order that found no
-- usable copy unlocks the ordered book and a base book it is made from.
function Craft.Allows(product)
    local o=current()
    if not o then return false end
    if product==o.book then return true end
    local r=GetValidRecipe(o.book)
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==product then return true end
    end
    return false
end

Craft.Current=current
return Craft
