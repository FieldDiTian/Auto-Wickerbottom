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

function WornOut.Is(item)
    return WornOut.Sewable(item) and item.components.fueled:GetPercent()<WornOut.LIMIT
end

return WornOut
