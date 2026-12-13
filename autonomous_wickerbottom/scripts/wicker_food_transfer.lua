-- Recheck quantities, source slots and the recipient at the transfer boundary.
local Kitchen=require("wicker_kitchen")
local function size(item) return item.components.stackable and item.components.stackable:StackSize() or 1 end
local function unlocked(item)
    return item.components.inventoryitem and not item.components.inventoryitem.islockedinslot
end

local function availableUnits(house,name)
    local count=0
    house:eachStock(function(item)
        if item.prefab==name and unlocked(item) then count=count+size(item) end
    end)
    return count-house:reserved(name)
end

-- Resolve the actual chest slot again after walking. Auto Stack may have merged
-- two stacks and another player may have taken some or all of the original.
local function withdraw(house,item,quantity,valid,after)
    local actor,id=house.actor,item.prefab
    local store=item.components.inventoryitem.owner
    if not store or not store.components.container or not house:available(store) then return false end
    local container,inv=store.components.container,actor.components.inventory
    local function amount()
        if not store:IsValid() or not item:IsValid() or not unlocked(item) or item.prefab~=id
            or item.components.inventoryitem.owner~=store or not container:GetItemSlot(item)
            or not house:available(store) or not valid() then return 0 end
        local n=math.min(size(item),quantity(),availableUnits(house,id))
        return n>0 and inv:CanAcceptCount(item,n) or 0
    end
    local report=Kitchen.Withdrawal(house,store)
    return house:atContainer(store,function()
        local n=amount()
        if n<=0 then return false end
        local _,before=inv:Has(id,1)
        local actualFresh=Kitchen.fresh(item)
        container:MoveItemFromCountOfSlot(container:GetItemSlot(item),actor,n,actor)
        local _,now=inv:Has(id,1)
        if now<=before then return false end
        if report then report(id,now-before,actualFresh) end
        if after then after(now-before) end
        return true
    end,function() return amount()>0 end,"WITHDRAW_"..id)
end

return {Available=availableUnits,Withdraw=withdraw}
