-- Shared stock REPAIR action for forge equipment. The encounter
-- selects an item and supplies the condition for a safe repair window.
local Forge={}

local function owned(actor,item)
    return item:IsValid() and item.components.inventoryitem
        and item.components.inventoryitem:GetGrandOwner()==actor
end

local function units(item)
    if not item:IsValid() then return 0 end
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

function Forge.Repair(h,v,item,kit,canSpend,repairWindow)
    local actor=h.actor
    if not owned(actor,item) or not owned(actor,kit) then return false end
    local forge=item.components.forgerepairable
    if not forge or not forge.repairable or not kit.components.forgerepair
        or forge.repairmaterial~=kit.components.forgerepair.repairmaterial then return false end
    local picker=actor.components.playeractionpicker
    local a=h.findAction(picker:GetUseItemActions(item,kit,true),ACTIONS.REPAIR)
    if not a then return false end
    local native=a.validfn
    local wear=item.components.armor or item.components.finiteuses
    if not wear then return false end
    local function remaining() return wear.condition or wear:GetUses() end
    local before,count=remaining(),units(kit)
    a.wickerStep="DUEL_REPAIR"
    a.wickerDuelTarget=v
    a.wickerEffect=false
    a.validfn=function(act)
        return (not native or native(act)) and owned(actor,item) and owned(actor,kit)
            and units(kit)==count and item.components.forgerepairable.repairable
            and h:reserved(item.prefab)==0 and canSpend(h,kit)
            and repairWindow(actor,v)
    end
    a:AddSuccessAction(function()
        a.wickerEffect=not a.wickerCancelled and item:IsValid() and remaining()>before and wear:GetPercent()>=1
            and units(kit)==count-1 and item.components.equippable~=nil or false
        if a.wickerEffect and TheWorld._wickerDuelTrace then
            print(string.format("[Wickerbot] DUEL patch %s %s %.0f->%.0f kits=%d->%d",
                v.prefab,item.prefab,before,remaining(),count,units(kit)))
        end
    end)
    h.submit(a)
    return true
end

return Forge
