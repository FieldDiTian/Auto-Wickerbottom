-- Items a creature knocked out of her inventory in a fight. A frog's landed
-- tongue drops one item beside her (frog OnHitOther -> thief:StealItem ->
-- inventory:DropItem, "onitemstolen"); a lunar frog drops two to four. The
-- marks are taken back once the fight is over.
local Stolen={}
local KEEP=180          -- seconds a mark is followed
local RANGE=20          -- only marks this close to her are offered

function Stolen.Track(a)
    a:ListenForEvent("onitemstolen",function(_,data)
        local v=data and data.item
        if not v or not v:IsValid() then return end
        local marks=a._wickerStolen or setmetatable({},{__mode="k"})
        a._wickerStolen=marks
        marks[v]=GetTime()
        print(string.format("[Wickerbot] STOLEN %s by %s",v.prefab,data.thief and data.thief.prefab or "?"))
        local function taken()
            marks[v]=nil
            v:RemoveEventCallback("onputininventory",taken)
        end
        v:ListenForEvent("onputininventory",taken)
    end)
end

-- The nearest marked item still lying loose near her.
function Stolen.Observe(h,options)
    local a=h.actor
    local marks=a._wickerStolen
    if not marks then return end
    local now=GetTime()
    local best,dist
    for v,at in pairs(marks) do
        local item=v:IsValid() and v.components.inventoryitem
        if not item or item.owner or now-at>KEEP then
            marks[v]=nil
        else
            local d=a:GetDistanceSqToInst(v)
            if d<=RANGE*RANGE then
                if options and require("wicker_pond_threat").WorkRoute(a,v:GetPosition()) then
                    options[#options+1]={entity=v}
                end
                if not dist or d<dist then best,dist=v,d end
            end
        end
    end
    return best and {entity=best} or nil
end

function Stolen.Work(h,target)
    local v=target and target.entity
    if not v or not v:IsValid() then return false end
    local a=h.actor
    return h:pickup(v,function()
        local item=v:IsValid() and v.components.inventoryitem
        return item and not item.owner and require("wicker_pond_threat").WorkRoute(a,v:GetPosition())
    end,nil,"RECOVER_STOLEN_ITEM")
end

return Stolen
