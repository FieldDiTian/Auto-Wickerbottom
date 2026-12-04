-- Reconcile the products of one native hit, including prefabs spawned directly
-- by the target rather than through lootdropper. A work site stores plain values
-- so an interrupted order can find stacks again after a save or an auto-stack.
local Loot={}
local skip={"INLIMBO","FX","NOCLICK","outofreach","fire","burning","heavy"}
local function loose(v)
    local item=v:IsValid() and v.components.inventoryitem
    return item and not item.owner and item.canbepickedup~=false and not v:IsInLimbo()
end
local function count(v)
    return v.components.stackable and v.components.stackable:StackSize() or 1
end
local function around(x,z,radius)
    return TheSim:FindEntities(x,0,z,radius,{"_inventoryitem"},skip)
end
local function positionKey(p) return string.format("%.2f/%.2f",p.x,p.z) end

function Loot.Track(actor,action,order)
    action.wickerLootOrder=order
    if actor._wickerWatchingWorkLoot then return end
    actor._wickerWatchingWorkLoot=true
    actor:ListenForEvent("working",function(_,event)
        local a=actor:GetBufferedAction()
        local o=a and a.wickerLootOrder
        if not o or o.cancel or not event or event.target~=a.target then return end
        local p=a.target:GetPosition()
        local radius=require("wicker_command_area").Radius(o.kind)
        local before,baseline={},{}
        for _,v in ipairs(around(o.x,o.z,radius+6)) do
            if loose(v) then
                before[v]=count(v)
                local group=baseline[v.prefab] or {}
                baseline[v.prefab]=group
                local key=positionKey(v:GetPosition())
                group[key]=(group[key] or 0)+before[v]
            end
        end
        -- Workable sends 'working' before its drop callback. The action succeeds
        -- after that callback, still on this same synchronous simulation step.
        a:AddSuccessAction(function()
            local key=positionKey(p)
            for _,v in ipairs(around(p.x,p.z,6)) do
                if loose(v) then
                    local gain=count(v)-(before[v] or 0)
                    if gain>0 then
                        if not before[v] and not v.components.wicker_harvest_drop then
                            v:AddComponent("wicker_harvest_drop")
                            v.components.wicker_harvest_drop.order=o.id
                        end
                        o.lootSites=o.lootSites or {}
                        local site=o.lootSites[key] or {x=p.x,z=p.z,remaining={},baseline={}}
                        o.lootSites[key]=site
                        site.remaining[v.prefab]=(site.remaining[v.prefab] or 0)+gain
                        site.baseline[v.prefab]=site.baseline[v.prefab] or baseline[v.prefab] or {}
                    end
                end
            end
        end)
    end)
end

local function product(order,site,v)
    if not loose(v) or (site.remaining[v.prefab] or 0)<=0 then return false end
    local claim=v.components.wicker_harvest_drop
    if claim then return claim.order==order.id end
    local p=v:GetPosition()
    local baseline=site.baseline[v.prefab][positionKey(p)]
    -- Auto Stack may put newly mined rocks into a pre-existing pile across the
    -- circle. Count that pile only when it actually grew. Untouched piles and
    -- materials somebody dropped on the far side of the circle stay in place.
    if baseline then return count(v)>baseline end
    return (p.x-site.x)^2+(p.z-site.z)^2<=6^2
end

function Loot.Collect(h,s,o,center,radius,safe,light)
    if not o.lootSites or not next(o.lootSites) then return end
    local best,bestSite,distance,blocked
    local area=around(center.x,center.z,radius)
    for key,site in pairs(o.lootSites) do
        local present=false
        for _,v in ipairs(area) do
            if product(o,site,v) then
                present=true
                local d=h.actor:GetDistanceSqToInst(v)
                if h:available(v) and safe(h,v:GetPosition()) then
                    if not h:canReceive(v.prefab) then h:needRoom(v);blocked=true
                    elseif not best or d<distance or d==distance and v.GUID<best.GUID then
                        best,bestSite,distance=v,site,d
                    end
                end
            end
        end
        if not present then o.lootSites[key]=nil end
    end
    if best then
        local handled,why=light(h,best:GetPosition())
        if handled~=nil then return handled,why end
        local name=best.prefab
        return h:pickup(best,function()
            return not o.cancel and product(o,bestSite,best)
                and center:DistSq(best:GetPosition())<=radius^2 and safe(h,best:GetPosition())
        end,function(n) bestSite.remaining[name]=math.max(0,bestSite.remaining[name]-n) end,"COLLECT_MARKED_WORK_LOOT")
    end
    if o.lootSites and next(o.lootSites) then
        if blocked and s.home and h:deposit() then return true end
        return false,"等候安全通路或背包空位，继续收取作业掉落物 / Waiting to collect the remaining work loot"
    end
end
return Loot
