local GetTime=GetTime or function() return 0 end
local Spend=require("robot/resource_spend")
-- Shared stock predicate, evaluated again at the chest and at the pot.
local Oracle=require("wicker_recipe_oracle")
local Hunger=require("robot/homeostasis").Hunger
local Ingredients={}

-- Crop seed is the next harvest: a stressed crop drops none, so a bed that
-- loses its seed to snacks stops replanting. While her home has farmland,
-- eat it only when starving. A home without beds treats seed as food,
-- unless she is about to open one (E05, wicker_field_expand): the seed she
-- holds now is what she will sow there.
local function fieldPlanned()
    local o=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    return o~=nil and o.fieldExpansion~=nil
end
-- With 380 seeds put by she ate one, waited a minute for hunger to fall below
-- a twentieth again, and ate the next, until she died (E05). A big stack
-- leaves plenty to sow. The few she has taken from it stay food for a while.
local function spareSeed(actor,item)
    if actor.components.hunger:GetPercent()>=Hunger.CRITICAL then return false end
    local stack=item.components and item.components.stackable
    local spare=actor._wickerSpareSeeds or {}
    actor._wickerSpareSeeds=spare
    if stack and stack:StackSize()>=12 then spare[item.prefab]=GetTime()+120 end
    return GetTime()<(spare[item.prefab] or 0)
end

local function plantingSeed(actor,item,packing)
    local p=item.prefab
    return p~=nil and (p=="seeds" or p:sub(-6)=="_seeds") and (actor._wickerHasFarmland~=false or fieldPlanned())
        and (packing or actor.components.hunger:GetPercent()>=Hunger.EMPTY and not spareSeed(actor,item))
end
Ingredients.KeepsSeed=plantingSeed

function Ingredients.Eligible(h,item,carried,skip)
    if not item or (item.IsValid and not item:IsValid()) then return false end
    local ii=item.components.inventoryitem
    if not ii or ii.islockedinslot or not Oracle.IsIngredient(item.prefab)
        or (skip and skip(item)) or plantingSeed(h.actor,item) or not h:available(item) then return false end
    local owner=ii.owner
    if carried and ii.GetGrandOwner and ii:GetGrandOwner()~=h.actor then return false end
    if not carried and owner and owner.components.container and owner.components.container.GetItemSlot
        and not owner.components.container:GetItemSlot(item) then return false end
    if not carried and (not owner or not owner.components.container or not h:available(owner)) then return false end
    local p=item.components.perishable
    return not p or not p.perishremainingtime or p.perishremainingtime>=60
end

function Ingredients.Available(h,id,skip,job)
    local n=0
    h:eachStock(function(item,carried)
        if item.prefab==id and Ingredients.Eligible(h,item,carried,skip) then
            local stack=item.components.stackable
            n=n+(stack and stack:StackSize() or 1)
        end
    end,true)
    return math.max(0,n-Spend.Hold(h,id,Spend.Order(h,job)))
end

return Ingredients
