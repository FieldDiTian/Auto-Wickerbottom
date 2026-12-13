-- An inventory move earns credit only after both inventories confirm it
-- and the order that requested it is still active.
local Delivery={}

function Delivery.Reserve(state,hold)
    local order=state and state.playerOrder
    if not order then return end
    if order.material then hold(order.material,order.remaining) end
    local pasture=state.pastures and state.pastures.trip
    if order.kind=="pasture_manure" and pasture and pasture.orderId==order.id then
        hold("poop",pasture.picked)
    end
end

local function active(h,order)
    local state=TheWorld.components.wicker_survivor
    return order and not order.cancel and h.playerOrder==order and state and state.playerOrder==order
end

function Delivery.Begin(h,item,store,n)
    local order=h.playerOrder
    if not order then return n end
    local due
    if order.kind=="bulbs" and item.prefab=="lightbulb" and store.prefab=="icebox" then
        due=order.remaining
    elseif order.kind=="pasture_manure" and item.prefab=="poop" then
        due=order.pastureDue
    end
    if not due or due<=0 then return n end
    if not active(h,order) then return 0 end
    return math.min(n,due),order
end

function Delivery.Confirm(h,order,moved)
    if moved<=0 or not active(h,order) then return end
    if order.kind=="bulbs" then
        order.remaining=math.max(0,order.remaining-moved)
    elseif order.kind=="pasture_manure" then
        local credited=math.min(moved,order.pastureDue)
        order.pastureDue=order.pastureDue-credited
        order.pastureStored=(order.pastureStored or 0)+credited
    end
end

function Delivery.SpendBait(order,orderId,name,n)
    if orderId and order and order.id==orderId and order.kind=="manure" and order.material==name then
        order.remaining=math.max(0,order.remaining-n)
    end
end

return Delivery
