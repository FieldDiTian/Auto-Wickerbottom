local Spare=require("wicker_spare_gear")
local Backpack={}
local function usable(h,item)
    local c=item.components
    local eq=c.equippable
    return item:HasTag("backpack") and eq and c.container and not c.container:IsOpenedByOthers(h.actor)
        and not h.actor.components.inventory:GetEquippedItem(eq.equipslot)
        and Spare.Ground(h,item)
end

function Backpack.Observe(h)
    local actor=h.actor
    if actor.components.inventory:GetOverflowContainer() then return end
    local p=actor:GetPosition()
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,16,{"backpack"},{"INLIMBO","NOCLICK"})) do
        local d=actor:GetDistanceSqToInst(v)
        if (not best or d<dist or d==dist and v.GUID<best.GUID) and usable(h,v) then best,dist=v,d end
    end
    return best and {entity=best,distance=math.sqrt(dist)}
end

function Backpack.Work(h,item)
    -- Stock PICKUP equips a backpack directly into its empty slot, including
    -- when every ordinary inventory slot is full.
    return h:action(item,ACTIONS.PICKUP,nil,function() return item:IsValid() and usable(h,item) end,function()
        return h.actor.components.inventory:GetEquippedItem(item.components.equippable.equipslot)==item
    end,"WEAR_GROUND_BACKPACK")
end
return Backpack
