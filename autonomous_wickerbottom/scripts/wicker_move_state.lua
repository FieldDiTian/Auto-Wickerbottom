-- A destination belongs to the world. Searches, open heaps and boat handling
-- belong to this process. Never put a navigation cache inside a saved intent.
local Move={}
local routes=setmetatable({},{__mode="k"})

function Move.Intent(order)
    if not order then return end
    return {x=order.x,z=order.z,user=order.user,logout=order.logout}
end

function Move.Runtime(order)
    local runtime=routes[order]
    if not runtime then runtime={};routes[order]=runtime end
    return runtime
end

function Move.Replace(owner,order)
    local old=owner.moveOrder
    local runtime=old and routes[old]
    if runtime then
        local route=require("wicker_long_route")
        route.Kill(runtime.longRoute)
        local cache=runtime.navCache
        if cache and cache.long then route.Kill(cache.long.longRoute) end
        routes[old]=nil
    end
    owner.moveOrder=order
end

return Move
