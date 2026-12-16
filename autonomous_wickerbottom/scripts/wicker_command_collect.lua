-- The Guide order owns the complete pickup, delivery and final rescan.
local Area=require("wicker_command_area")
local Storage=require("wicker_inventory")
local Backpack=require("wicker_backpack")
local Recovery=require("wicker_recovery")
local Light=require("wicker_light_gear")
local Ground=require("wicker_ground_storage")
local Collect={}
local EXCLUDE={"INLIMBO","FX","NOCLICK","fire","smolder","burnt","heavy","outofreach","irreplaceable"}

local function isBackpack(v)
    local c=v.components
    return v:HasTag("backpack") and c.equippable~=nil and c.container~=nil
end
Collect.IsBackpack=isBackpack

local function isGear(v)
    local c=v.components
    return not c.container and (c.equippable or c.tool or c.weapon or c.armor)~=nil
end
Collect.IsGear=isGear

local function inScope(h,v)
    if not v:IsValid() or v:IsInLimbo() then return false end
    local c=v.components
    local ii=c.inventoryitem
    if not ii or ii.owner or not ii.canbepickedup or ii.islockedinslot then return false end
    if v:HasTag("irreplaceable") or Storage.IsPlayerSupply(v.prefab) then return false end
    if c.trap and c.trap.isset or c.mine and not c.mine.inactive then return false end
    if v._wickerSwappedOut and GetTime()-v._wickerSwappedOut<600 then return false end
    if isBackpack(v) and c.equippable:IsRestricted(h.actor) then return false end
    return true
end

local function eligible(h,v) return inScope(h,v) and h:available(v) end
Collect.Eligible=eligible

local function scan(h,o)
    local r=Area.Radius("collect")
    local seen,list={},{}
    local function add(v)
        if not seen[v] and inScope(h,v) then
            seen[v]=true
            local rank=isBackpack(v) and 1 or Light.Is(v) and 2 or isGear(v) and 3 or 4
            list[#list+1]={v=v,d=h.actor:GetDistanceSqToInst(v),rank=rank}
        end
    end
    for _,v in ipairs(TheSim:FindEntities(o.x,0,o.z,r,{"_inventoryitem"},EXCLUDE)) do add(v) end
    Recovery.Marked(h.actor,o,r,add)
    table.sort(list,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        if a.d~=b.d then return a.d<b.d end
        return a.v.GUID<b.v.GUID
    end)
    return list
end

local function surplus(h,o)
    local inv=h.actor.components.inventory
    local out={}
    for prefab,base in pairs(o.baseline or {}) do
        local _,n=inv:Has(prefab,1)
        if n>base then out[prefab]=n-base end
    end
    return out
end
Collect.Surplus=surplus

Collect.Category=Ground.Category

local function stow(h,worn)
    local function safe()
        return Ground.Owned(h,worn) and worn.components.equippable:IsEquipped() and h:freeSlots()>0
            and not require("wicker_dark").NeedsEquippedLight(h.actor,worn)
    end
    return safe() and h:inventoryAction(worn,ACTIONS.UNEQUIP,safe,"UNEQUIP_COLLECTED")
end

local function unload(h,o)
    local worn
    for i=#o.gear,1,-1 do
        local item=Ents[o.gear[i]]
        if not Ground.Owned(h,item) then
            table.remove(o.gear,i)
        elseif item.components.equippable and item.components.equippable:IsEquipped() then
            worn=item
        elseif Ground.Lantern(item) then
            -- Never DROP a lantern: the stock dropped callback turns it on.
            h.collectGear=item
            if h:deposit("collect") then return true end
            h.collectGear=nil
            -- No compatible chest: keep it switched off in her pack.
            table.remove(o.gear,i)
        elseif Ground.Drop(h,o,item) then return true end
    end
    local stock=surplus(h,o)
    if next(stock) then
        h.collectWant=stock
        if h:deposit("collect") then return true end
        -- A stack may contain her own supplies. Never drop that stack
        -- while waiting for room in a shared chest.
    end
    if worn then
        if require("wicker_dark").NeedsEquippedLight(h.actor,worn) then
            return false,"正在使用唯一光源 / Still using the only light"
        end
        if stow(h,worn) then return true end
    end
    if #o.gear>0 or next(stock) then return false,"等待可用的收纳位置 / Waiting for storage space" end
end

function Collect.Work(h,s,o)
    local inv=h.actor.components.inventory
    h.collectGear,h.collectWant=nil,nil
    o.baseline,o.gear=o.baseline or {},o.gear or {}
    -- Stock PICKUP can auto-equip a lit lantern. Save fuel on the
    -- remaining pickups and on the walk back when daylight allows it.
    for _,id in ipairs(o.gear) do
        local item=Ents[id]
        if item and item:IsValid() and Ground.Lantern(item) and item.components.equippable
            and stow(h,item) then return true end
    end
    local rows=scan(h,o)
    if s.world and #rows>0 then
        local options={}
        for _,row in ipairs(rows) do
            if eligible(h,row.v) then
                if options[1] and row.rank~=options[1].rank then break end
                options[#options+1]=row
            end
        end
        if #options>0 then
            local choice,status=require("robot/schedule").Site(h,s,o,"PICKUP",options)
            if status=="budget" then return "continue" end
            for i,row in ipairs(rows) do
                if row==choice then table.remove(rows,i);table.insert(rows,1,row);break end
            end
        end
    end
    local full
    for _,row in ipairs(rows) do
        local v=row.v
        local function valid() return eligible(h,v) and not o.cancel end
        if valid() then
            if isBackpack(v) then
                if Backpack.Wear(h,v,valid) then o.started=true;return true end
            elseif inv:CanAcceptCount(v,1)>0 then
                local gear=not v.components.stackable
                if not gear and o.baseline[v.prefab]==nil then
                    o.baseline[v.prefab]=select(2,inv:Has(v.prefab,1))
                end
                if h:pickup(v,valid,function()
                    if gear and Ground.Owned(h,v) then o.gear[#o.gear+1]=v.GUID end
                    o.started=true
                end,"COLLECT_AT_MARK") then return true end
            else full=v end
            if full~=v then
                -- Some native scene actions are unavailable at a distance.
                -- Approach before setting the retry timer on the target.
                local p=v:GetPosition()
                if row.d>6^2 and TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and h:walkOut(v,p,function()
                    return valid() and v:GetPosition():DistSq(p)<1
                end) then return true end
                h:failed(v,3)
            end
        end
    end
    -- The inventory can fill before the mark is clear. Unload, walk back
    -- and scan again. A retry timer is never evidence that an item is gone.
    if not full and #rows>0 then
        -- Don't start a delivery trip just because the last action was
        -- temporarily unavailable. Stay on the pickup leg until it settles.
        local v=rows[1].v
        local p=v:GetPosition()
        if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) then
            return false,"物品落在水面，无法从陆地拾取 / Item is off land: "..v.prefab
        end
        return false,string.format("还剩 %d 件，等待拾取 %s / %d left, waiting for %s",#rows,v.prefab,#rows,v.prefab)
    end
    if h.materialHome then
        local moved,why=unload(h,o)
        if moved then return true end
        if why and not full then return false,why end
    end
    if full and h.materialHome and h:needRoom(full) and h:deposit() then return true end
    if full then
        return false,string.format("还剩 %d 件，背包空间不足 / %d left, need room for %s",#rows,#rows,full.prefab)
    end
    if not o.started then
        return "failed","标记范围内没有可拾取物品 / No loose items in the marked area"
    end
    return "done","已清空标记区域 / Marked area cleared"
end

return Collect
