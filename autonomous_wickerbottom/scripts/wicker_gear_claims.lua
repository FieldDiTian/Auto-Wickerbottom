local Spare={}
local function equipment(v)
    if require("wicker_worn_out").Is(v) then return false end
    return v.components.equippable or v.components.saddler or v.components.brush or v.components.sewing
        or v.prefab=="heatrock" and v.components.heater
end

function Spare.Unclaimed(h,item)
    local c=item.components
    local ii=c.inventoryitem
    if not item:IsValid() or not equipment(item) or not ii or ii.owner or ii.islockedinslot or not ii.canbepickedup or item:IsInLimbo()
        or item:HasOneOfTags("heavy","outofreach","fire","smolder") or c.curseditem
        or item:HasTag("usesdepleted") and not (c.finiteuses and c.fillable and c.wateryprotection and item:HasTag("wateringcan"))
        or c.equippable and (c.equippable:IsRestricted(h.actor) or c.equippable:IsEquipped())
        or c.projectile and c.projectile:IsThrown() then return false end
    local user=c.linkeditem and c.linkeditem:GetOwnerUserID()
    local actor=h.actor
    local restrict=actor.components.itemtyperestrictions
    if user and user~=actor.userid or restrict and not restrict:IsAllowed(item) then return false end
    for _,p in ipairs(AllPlayers or {}) do
        if p~=actor and p:IsValid() and p.entity:IsVisible() then
            local queued=p:GetBufferedAction()
            if queued and (queued.target==item or queued.invobject==item) then return false end
        end
    end
    return true
end

Spare.Equipment=equipment
return Spare
