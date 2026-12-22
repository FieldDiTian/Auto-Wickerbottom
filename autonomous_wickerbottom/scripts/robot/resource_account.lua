-- Physical quantities and authorizations are separate. Only bag/store
-- units can pay a bill. A partial observation is a lower bound.
local Account={}

function Account.Split(bag,store,keep)
    local inStore=math.min(store,keep)
    return math.max(0,bag-(keep-inStore)),store-inStore
end

-- A fresh view for the native worker. Do not trust an older search state
-- after a transfer, stack change or a second player opening a chest.
function Account.Live(h,eligible,key)
    local total,bag,seen={},{},{}
    local function visit(item,held)
        if key and item.prefab~=key then return end
        local id=item.GUID or item
        local ii=item.components.inventoryitem
        local perish=item.components.perishable
        if seen[id] or ii and ii.islockedinslot or eligible and not eligible(item)
            or perish and perish.perishremainingtime and perish.perishremainingtime<=0 then return end
        seen[id]=true
        local name=item.prefab
        local n=item.components.stackable and item.components.stackable:StackSize() or 1
        total[name]=(total[name] or 0)+n
        if held then bag[name]=(bag[name] or 0)+n end
    end
    if key and h.eachStockOf then h:eachStockOf(key,visit,true) else h:eachStock(visit,true) end
    return total,bag
end

-- Produce net stock from raw quantities exactly once, leaving slot usage
-- untouched. An unmet player reserve remains a debt for recipe expansion.
function Account.Net(raw,held,keep)
    local net,bag={},{}
    for name,n in pairs(raw) do
        local reserved=keep(name) or 0
        local carried=held[name] or 0
        net[name]=n-reserved
        if carried>0 then bag[name]=Account.Split(carried,n-carried,reserved) end
    end
    return net,bag
end

return Account
