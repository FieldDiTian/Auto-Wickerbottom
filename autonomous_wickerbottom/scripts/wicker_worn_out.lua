-- Sewable clothing at the end of its life. A garment, umbrella, eyebrella or
-- thermal stone whose durability is mended with a sewing kit is taken off and
-- left unused below LIMIT, so it never breaks while she wears it; mending it
-- (by her or a player) puts it back in service. Tools and armor that cannot
-- be sewn are used up and crafted again as usual.
local WornOut={}
WornOut.LIMIT=.03

function WornOut.Sewable(item)
    local c=item and item.components
    local f=c and c.fueled
    if not f or (f.maxfuel or 0)<=0 or f.no_sewing or item:HasTag("no_sewing") then return false end
    local usage=FUELTYPE and FUELTYPE.USAGE or "USAGE"
    if f.fueltype~=usage and f.secondaryfueltype~=usage then return false end
    if item.prefab=="heatrock" then return true end
    local eq=c.equippable
    local slot=eq and eq.equipslot
    return slot==EQUIPSLOTS.HEAD or slot==EQUIPSLOTS.BODY or c.insulator~=nil or c.waterproofer~=nil
end

-- Bareheaded in winter she cools a degree a second, with the hat a fifth of
-- that. Saved for mending in her pack, it let her freeze in two chases from
-- full health (E05). In winter warm clothing is worn to its last thread.
local function lifesaving(item)
    -- The only stone lay in a chest at 2 percent while she froze in two
    -- Deerclops fights of three (E05).
    if item.prefab=="heatrock" then return TheWorld and TheWorld.state and require("wicker_cold_season")() end
    local ins=item.components.insulator
    return ins and item.components.equippable and TheWorld and TheWorld.state and require("wicker_cold_season")()
        and ins:IsType(SEASONS.WINTER)
end

function WornOut.Is(item)
    return not (item and item.components and lifesaving(item)) and WornOut.Sewable(item) and item.components.fueled:GetPercent()<WornOut.LIMIT
end

return WornOut
