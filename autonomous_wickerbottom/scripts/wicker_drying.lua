local Spend=require("robot/resource_spend")
local Rack={}
-- Native dried foods with positive hunger and no base health/sanity penalty.
-- The input-to-product mapping and dry time are read from each live dryable.
Rack.Food={meat_dried=true,smallmeat_dried=true,fishmeat_dried=true,fishmeat_small_dried=true,kelp_dried=true}

-- She will not eat it, but the pot takes it. Raw it rots in six days: 36 of a
-- hound wave's went to waste in spring and she starved that winter (E05).
Rack.Pot={monstermeat_dried=true}
-- The racks used to stop at two pieces, whatever lay rotting in the icebox.
Rack.STOCK=40

-- Sixty pieces of jerky must not keep the monster meat off the racks.
local function kin(rows,pot)
    local n=0
    for id,k in pairs(rows) do if (Rack.Pot[id]==true)==pot then n=n+k end end
    return n
end

local function size(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

local function product(item)
    local dry=item.components.dryable
    local id=dry and dry:GetProduct()
    if id and (Rack.Food[id] or Rack.Pot[id]) and dry:GetDryTime() and dry:GetDryTime()>0 then return id end
end

local function ready(actor,item)
    if Rack.Pot[item.prefab] then return true end
    return Rack.Food[item.prefab] and require("wicker_food_policy").SafeFood(actor,item)
        and item.components.edible:GetHunger(actor)>0
end

local function usable(v)
    return v and v:IsValid() and v.prefab=="meatrack" and v.components.dryingrack and v.components.dryingrack.enabled
        and not v:HasOneOfTags("fire","smolder","burnt")
end

local function keep(h,counts,item)
    local name=item.prefab
    local n=Spend.Hold(h,name)
    if h.pendingTrade and h.pendingTrade.item==item then return math.huge end
    local cooking=require("wicker_cook_job").Planned(h)[name] or 0
    -- Leave one for the pot while the home has fewer cooked dishes than its target.
    local kitchen=(counts.preparedfood or 0)<h:target("preparedfood",2) and 1 or 0
    return math.max(n,cooking,kitchen,h.tripFood and h.tripFood[name] or 0)
end

local function supplies(h)
    local finished,pending,raw={},{},{}
    local racks={}
    for _,v in ipairs(h.nearby or {}) do
        if usable(v) then
            racks[#racks+1]=v
            local c=v.components.dryingrack:GetContainer()
            for slot=1,c:GetNumSlots() do
                local item=c:GetItemInSlot(slot)
                local id=item and (product(item) or ready(h.actor,item) and item.prefab)
                if id then pending[id]=(pending[id] or 0)+1 end
            end
        end
    end
    if #racks>0 then
        h:eachStock(function(item,held)
            local ii=item.components.inventoryitem
            if not ii or ii.islockedinslot or not h:available(item) then return end
            if ready(h.actor,item) then
                finished[item.prefab]=(finished[item.prefab] or 0)+size(item)
            elseif product(item) then
                raw[#raw+1]={item=item,held=held}
            end
        end)
    end
    return racks,finished,pending,raw
end

local function wanted(h,id,finished,pending)
    local specific=h:target(id,nil)
    if specific~=nil then return (finished[id] or 0)+(pending[id] or 0)<specific end
    local pot=Rack.Pot[id]==true
    return kin(finished,pot)+kin(pending,pot)<(pot and Rack.STOCK or h:target("driedfood",Rack.STOCK))
end

function Rack.Observe(h,s,rows)
    local racks,finished,pending,raw=supplies(h)
    local inv=h.actor.components.inventory
    local best,score
    for _,v in ipairs(racks) do
        local dry=v.components.dryingrack
        local c=dry:GetContainer()
        if h:available(v) and not c:IsOpenedByOthers(h.actor) then
            local dist=math.sqrt(h.actor:GetDistanceSqToInst(v))
            for slot=1,c:GetNumSlots() do
                local item=c:GetItemInSlot(slot)
                if item and ready(h.actor,item) and inv:CanAcceptCount(item,1)>0 then
                    local fresh=item.components.perishable and item.components.perishable:GetPercent() or 1
                    local priority=72+(1-fresh)*8-dist/8
                    local p={kind="drying_rack",stage="collect",entity=v,slot=slot,source=item,item=item.prefab,
                            urgency=72+(1-fresh)*8,seconds=2,reason="collect dried "..item.prefab}
                    if rows then rows[#rows+1]=p end
                    if not best or priority>score then best,score=p,priority end
                elseif not item and not dry.dryingpaused and not dry.isinacid and s.need~="hunger" then
                    for _,row in ipairs(raw) do
                        local food=row.item
                        local id=product(food)
                        if wanted(h,id,finished,pending) and (s.counts[food.prefab] or 0)>keep(h,s.counts,food)
                            and c:CanTakeItemInSlot(food,slot) and (row.held or inv:CanAcceptCount(food,1)>0) then
                            local fresh=food.components.perishable and food.components.perishable:GetPercent() or 1
                            local days=food.components.dryable:GetDryTime()/TUNING.TOTAL_DAY_TIME
                            local priority=53+5*(1-fresh)-math.min(days,3)*.5-dist/8-(row.held and 0 or 8)
                            local p={kind="drying_rack",stage=row.held and "hang" or "fetch",entity=v,slot=slot,
                                    source=food,product=id,item=food.prefab,seconds=3,urgency=53+5*(1-fresh),
                                    reason="dry surplus "..food.prefab.." for rations"}
                            if rows then rows[#rows+1]=p end
                            if not best or priority>score then best,score=p,priority end
                        end
                    end
                end
            end
        end
    end
    return best
end

function Rack.Work(h,s,plan)
    local actor,v,item=h.actor,plan.entity,plan.source
    if not usable(v) or not item:IsValid() then return false end
    local inv,c=actor.components.inventory,v.components.dryingrack:GetContainer()
    local function accessible() return usable(v) and not c:IsOpenedByOthers(actor) and item:IsValid() end
    if plan.stage=="collect" then
        local function available()
            return accessible() and c:GetItemInSlot(plan.slot)==item and ready(actor,item) and inv:CanAcceptCount(item,1)>0
        end
        return h:atContainer(v,function()
            if not available() then return false end
            local _,before=inv:Has(item.prefab,1)
            c:MoveItemFromCountOfSlot(plan.slot,actor,1,actor)
            local _,after=inv:Has(plan.item,1)
            return c:GetItemInSlot(plan.slot)~=item and after>before
        end,available,"COLLECT_DRIED")
    end
    local function needed()
        if not accessible() or item.components.inventoryitem.islockedinslot or c:GetItemInSlot(plan.slot)
            or v.components.dryingrack.dryingpaused or v.components.dryingrack.isinacid
            or actor.components.hunger:GetPercent()<.35
            or not c:CanTakeItemInSlot(item,plan.slot) or product(item)~=plan.product then return false end
        local counts=h:counts()
        if (counts[plan.item] or 0)<=keep(h,counts,item) then return false end
        local _,finished,pending=supplies(h)
        return wanted(h,plan.product,finished,pending)
    end
    if plan.stage=="fetch" then
        local store=item.components.inventoryitem.owner
        if not store or not store.components.container then return false end
        local _,held=inv:Has(plan.item,1)
        return h:fetch(plan.item,held+1,function() return needed() and item.components.inventoryitem.owner==store end,
            function(other) return other==item end)
    end
    local function source()
        local bag=inv:GetOverflowContainer()
        local slot=inv:GetItemSlot(item)
        if slot then return inv,slot end
        if bag then return bag,bag:GetItemSlot(item) end
    end
    return h:atContainer(v,function()
        local owner,slot=source()
        if not slot or not needed() then return false end
        -- Inventory/container transfers select the first eligible empty slot.
        -- Check the new instance there, including a split from a larger stack.
        local empty={}
        for i=1,c:GetNumSlots() do if not c:GetItemInSlot(i) then empty[#empty+1]=i end end
        local _,before=inv:Has(plan.item,1)
        owner:MoveItemFromCountOfSlot(slot,v,1,actor)
        local _,after=inv:Has(plan.item,1)
        if after~=before-1 then return false end
        for _,i in ipairs(empty) do
            local placed=c:GetItemInSlot(i)
            if placed and placed.prefab==plan.item and product(placed)==plan.product and
                v.components.dryingrack.dryinginfo[placed] then return true end
        end
        return false
    end,function() local _,slot=source(); return slot~=nil and needed() end,"HANG_DRYABLE")
end

return Rack
