-- The active worker owns the head until cleanup finishes. Pending work has
-- one issuer, which may already differ from that retiring head's issuer.
local Queue={Limit=6}

function Queue.Pending(owner)
    owner.orderQueue=owner.orderQueue or {}
    return owner.orderQueue
end

-- In 0.3.5 a cancelling head could already have one accepted replacement.
function Queue.Restore(owner)
    local head=owner.playerOrder
    if head and head.nextOrder then
        table.insert(Queue.Pending(owner),1,head.nextOrder)
        head.nextOrder=nil
    end
end

local function issuer(owner,q)
    return (q[1] or owner.playerOrder).user
end

-- Check before committing player materials. A rejected command must leave
-- both inventories and the previous queue intact.
function Queue.Accepts(owner,user)
    if not owner.playerOrder then return true end
    local q=Queue.Pending(owner)
    return issuer(owner,q)~=user or #q<Queue.Limit
end

function Queue.Push(owner,order)
    local head=owner.playerOrder
    local q=Queue.Pending(owner)
    if not head then
        owner.playerOrder=order
        return "started"
    end
    local changed=issuer(owner,q)~=order.user
    if changed then
        for i=#q,1,-1 do q[i]=nil end
        head.cancel=true
    end
    q[#q+1]=order
    return changed and "handoff" or "queued"
end

function Queue.WithdrawLatest(owner)
    return table.remove(Queue.Pending(owner))
end

function Queue.Advance(owner)
    owner.playerOrder=table.remove(Queue.Pending(owner),1)
    return owner.playerOrder
end

return Queue
