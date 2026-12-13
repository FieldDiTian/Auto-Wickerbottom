-- Guide order "collect and put away": everything lying within one turf of
-- the mark is picked up with stock PICKUP.
--   * A backpack is picked up and worn (wicker_backpack.Wear). This is the
--     only way she takes a backpack from the ground.
--   * Other equipment and clothing is dropped where the home already keeps
--     gear on the ground, next to it.
--   * Everything else goes into the home chests (storage mode "collect").
-- Only what she picked up here is moved: o.baseline holds how many of each
-- kind she carried before, and o.gear the equipment she picked up (stock
-- PICKUP puts a hat or tool straight on when that slot is empty, so it is
-- taken off again before it is dropped).
local Area=require("wicker_command_area")
local Storage=require("wicker_inventory")
local Backpack=require("wicker_backpack")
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

local function eligible(h,v)
    local c=v.components
    local item=c.inventoryitem
    if not v:IsValid() or not item or item.owner or not item.canbepickedup or v:IsInLimbo() then return false end
    if v:HasTag("irreplaceable") or Storage.IsPlayerSupply(v.prefab) or not h:available(v) then return false end
    -- A set trap or an armed tooth trap is in use where it lies.
    if c.trap and c.trap.isset or c.mine and not c.mine.inactive then return false end
    -- The pack she just swapped out stays where it is.
    if v._wickerSwappedOut and GetTime()-v._wickerSwappedOut<600 then return false end
    if isBackpack(v) and c.equippable:IsRestricted(h.actor) then return false end
    return true
end
Collect.Eligible=eligible

local function nextItem(h,o)
    local best,bestD
    for _,v in ipairs(TheSim:FindEntities(o.x,0,o.z,Area.Radius("collect"),{"_inventoryitem"},EXCLUDE)) do
        if eligible(h,v) then
            local d=h.actor:GetDistanceSqToInst(v)
            if not best or d<bestD or d==bestD and v.GUID<best.GUID then best,bestD=v,d end
        end
    end
    return best
end

-- What she carries beyond what she had before the order, by kind.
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

local function carriedItem(h,prefab)
    local inv=h.actor.components.inventory
    return inv:FindItem(function(v) return v.prefab==prefab end)
end

-- Where the home keeps gear on the ground: the loose equipment nearest the
-- hearth, outside the spot being cleared. With none, the hearth itself.
local function pile(h,o)
    if o.pile then return Vector3(o.pile.x,0,o.pile.z) end
    local home=h.materialHome
    if not home then return nil end
    local r2=Area.Radius("collect")^2
    local best,bestD
    for _,v in ipairs(h.nearby or {}) do
        local item=v:IsValid() and v.components.inventoryitem
        if item and not item.owner and isGear(v) then
            local p=v:GetPosition()
            if (p.x-o.x)^2+(p.z-o.z)^2>r2 then
                local d=p:DistSq(home)
                if not best or d<bestD then best,bestD=p,d end
            end
        end
    end
    local p=best or home
    o.pile={x=p.x,z=p.z}
    return Vector3(p.x,0,p.z)
end

local function dropAtPile(h,o,item)
    local pt=pile(h,o)
    if not pt then return false end
    return h:point(pt,item,ACTIONS.DROP,function()
        return item:IsValid() and item.components.inventoryitem.owner~=nil
    end,function()
        return item:IsValid() and not item.components.inventoryitem.owner
    end,"DROP_WITH_HOME_GEAR")
end

function Collect.Work(h,s,o)
    local inv=h.actor.components.inventory
    o.baseline=o.baseline or {}
    -- 1. Pick up the next item at the mark.
    -- An item she cannot take is skipped for ten minutes; try the next one.
    for _=1,8 do
        if o.gathered then break end
        local item=nextItem(h,o)
        if not item then o.gathered=true break end
        if isBackpack(item) then
            if Backpack.Wear(h,item,function() return eligible(h,item) end) then return true end
            h:failed(item,600)
        elseif inv:CanAcceptCount(item,1)>0 then
            local gear=isGear(item)
            if not gear and o.baseline[item.prefab]==nil then
                local _,n=inv:Has(item.prefab,1)
                o.baseline[item.prefab]=n
            end
            if h:pickup(item,function() return eligible(h,item) end,nil,"COLLECT_AT_MARK") then
                if gear then
                    o.gear=o.gear or {}
                    o.gear[#o.gear+1]=item.GUID
                end
                return true
            end
            h:failed(item,600)
        else
            -- Her pack is full: put the load away, then come back.
            break
        end
    end
    -- 2. Put away what she picked up: equipment to the gear on the home ground.
    for i=#(o.gear or {}),1,-1 do
        local item=Ents[o.gear[i]]
        local owned=item and item:IsValid() and item.components.inventoryitem
            and item.components.inventoryitem:GetGrandOwner()==h.actor
        if not owned or not h.materialHome then
            table.remove(o.gear,i)
        elseif item.components.equippable and item.components.equippable:IsEquipped() then
            if h:inventoryAction(item,ACTIONS.UNEQUIP,function()
                return item:IsValid() and item.components.equippable:IsEquipped()
            end,"UNEQUIP_COLLECTED") then return true end
            table.remove(o.gear,i)
        else
            if dropAtPile(h,o,item) then return true end
            table.remove(o.gear,i)
        end
    end
    local carried=surplus(h,o)
    local stock={}
    for prefab,n in pairs(carried) do
        local item=carriedItem(h,prefab)
        if not item then
            o.baseline[prefab]=nil
        elseif isGear(item) then
            if h.materialHome and dropAtPile(h,o,item) then return true end
            o.baseline[prefab]=nil
        else
            stock[prefab]=n
        end
    end
    if next(stock) then
        h.collectWant=stock
        if h.materialHome and h:deposit("collect") then return true end
        -- No chest has room: leave the rest with the gear on the home ground.
        for prefab in pairs(stock) do
            local item=carriedItem(h,prefab)
            if item and h.materialHome and dropAtPile(h,o,item) then return true end
            o.baseline[prefab]=nil
        end
    end
    h.collectWant=nil
    if not o.gathered then return false,"等待能拿起物品 / Waiting to pick up the items" end
    return "done","已收纳整理 / Collected and put away"
end

return Collect
