local Spend=require("robot/resource_spend")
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
    end,true)
    return count-Spend.Hold(house,name)
end

-- Resolve the actual chest slot again after walking. Auto Stack may have merged
-- two stacks and another player may have taken some or all of the original.
local function withdrawMany(house,store,requests,valid,reportAccess)
    local actor=house.actor
    if not store or not store.components.container or not house:available(store) then return false end
    local container,inv=store.components.container,actor.components.inventory
    local function amount(row)
        local item,id=row.item,row.id
        if not store:IsValid() or not item:IsValid() or not unlocked(item) or item.prefab~=id
            or item.components.inventoryitem.owner~=store or not container:GetItemSlot(item)
            or not house:available(store) or not valid() then return 0 end
        local n=math.min(size(item),row.quantity(),availableUnits(house,id))
        return n>0 and inv:CanAcceptCount(item,n) or 0
    end
    local function needed()
        for _,row in ipairs(requests) do if amount(row)>0 then return true end end
        return false
    end
    local report=Kitchen.Withdrawal(house,store)
    return house:atContainer(store,function()
        local moved=false
        for _,row in ipairs(requests) do
            if not store:IsValid() or not container:IsOpenedBy(actor) or container:IsOpenedByOthers(actor) then break end
            local n=amount(row)
            if n>0 then
                local _,before=inv:Has(row.id,1)
                local actualFresh=Kitchen.fresh(row.item)
                container:MoveItemFromCountOfSlot(container:GetItemSlot(row.item),actor,n,actor)
                local _,now=inv:Has(row.id,1)
                if now>before then
                    moved=true
                    if report then report(row.id,now-before,actualFresh) end
                    if row.after then row.after(now-before) end
                end
            end
        end
        return moved
    end,needed,"WITHDRAW_"..requests[1].id,reportAccess)
end

local function withdraw(house,item,quantity,valid,after)
    return withdrawMany(house,item.components.inventoryitem.owner,
        {{item=item,id=item.prefab,quantity=quantity,after=after}},valid)
end

return {Available=availableUnits,Withdraw=withdraw,WithdrawMany=withdrawMany}
