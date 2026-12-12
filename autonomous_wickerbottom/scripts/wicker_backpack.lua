-- Her backpack: wear one when she has none, swap up to a roomier one left on
-- the ground at home, and empty the old one into the new.
--
-- Stock PICKUP does the swap: with a backpack already worn it drops the old
-- one (contents inside) and equips the new. She then opens the dropped pack
-- and moves its contents into her inventory and the new pack.
local Spare=require("wicker_spare_gear")
local Backpack={}
local HOME_REACH=36

-- Free slots that take anything, plus half a slot for keeping food fresh.
-- Seed pouches and candy bags only hold one kind of item and never rank.
function Backpack.Value(item)
    local c=item.components.container
    if not c or c.itemtestfn then return 0 end
    local fresh=(item:HasTag("fridge") or item:HasTag("foodpreserver")) and .5 or 0
    return c:GetNumSlots()+fresh
end

local function worn(h)
    local inv=h.actor.components.inventory
    local pack=inv:GetOverflowContainer()
    return pack and pack.inst
end

local function usable(h,item,radius)
    local c=item.components
    local eq=c.equippable
    return item:HasTag("backpack") and eq and c.container and not eq:IsRestricted(h.actor)
        and not c.container:IsOpenedByOthers(h.actor) and Backpack.Value(item)>0
        and item.components.inventoryitem and not item.components.inventoryitem.owner
        and Spare.Ground(h,item,radius)
end

-- The pack she just dropped by swapping, while it still holds her things.
local function leftover(h)
    local old=h.droppedBackpack
    if not (old and old:IsValid()) or old.components.inventoryitem.owner or not old.components.container
        or old.components.container:IsEmpty() then
        h.droppedBackpack=nil
        return
    end
    return old
end

-- The body item she must not take off for a backpack: insulation for the
-- current season, or rain cover while it rains.
local function neededBody(actor)
    local inv=actor.components.inventory
    local body=inv.GetEquippedItem and inv:GetEquippedItem(EQUIPSLOTS.BODY)
    if not body or body:HasTag("backpack") then return nil end
    local c=body.components
    local s=TheWorld.state
    if c.waterproofer and s.israining and (c.waterproofer:GetEffectiveness() or 0)>=.5 then return body end
    if c.insulator then
        local insulation,season=c.insulator:GetInsulation()
        if insulation and insulation>0 and (s.iswinter and season==SEASONS.WINTER or s.issummer and season==SEASONS.SUMMER) then return body end
    end
    return nil
end

function Backpack.Observe(h)
    local actor=h.actor
    local old=leftover(h)
    if old and worn(h) then return {entity=old,distance=math.sqrt(actor:GetDistanceSqToInst(old)),kind="empty"} end
    local current=worn(h)
    local floor=current and Backpack.Value(current) or 0
    if neededBody(actor) then return nil end
    -- A backpack she picked up into a pocket (the body slot was busy) is
    -- put on next.
    local inv=actor.components.inventory
    local held
    for i=1,(inv.GetNumSlots and inv:GetNumSlots() or 0) do
        local v=inv:GetItemInSlot(i)
        if v and v:HasTag("backpack") and v.components.equippable and Backpack.Value(v)>floor
            and not v.components.equippable:IsRestricted(actor) and (not held or Backpack.Value(v)>Backpack.Value(held)) then held=v end
    end
    if held then return {entity=held,distance=0,kind="equip"} end
    local home=h.materialHome
    local atHome=home and actor:GetPosition():DistSq(home)<=HOME_REACH^2
    local radius=atHome and HOME_REACH or 24
    local p=atHome and home or actor:GetPosition()
    local best,score
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,radius,{"backpack"},{"INLIMBO","NOCLICK"})) do
        local value=Backpack.Value(v)
        if value>floor and (not best or value>score or value==score and v.GUID<best.GUID)
            and usable(h,v,radius+16) then best,score=v,value end
    end
    return best and {entity=best,distance=math.sqrt(actor:GetDistanceSqToInst(best)),kind=current and "swap" or "wear"}
end

local function empty(h,old)
    local inv=h.actor.components.inventory
    return h:atContainer(old,function()
        local c=old.components.container
        local moved=false
        for slot=1,c:GetNumSlots() do
            local item=c:GetItemInSlot(slot)
            if item and inv:CanAcceptCount(item,1)>0 then
                local taken=c:RemoveItemBySlot(slot)
                if taken then
                    taken.prevslot,taken.prevcontainer=nil,nil
                    inv:GiveItem(taken)
                    moved=true
                end
            end
        end
        if c:IsEmpty() then h.droppedBackpack=nil end
        print(string.format("[Wickerbot] BACKPACK emptied old %s, %s",old.prefab,c:IsEmpty() and "all moved" or "no room for the rest"))
        if not c:IsEmpty() then h.droppedBackpack=nil end
        return moved
    end,function() return old:IsValid() and not old.components.inventoryitem.owner end,"EMPTY_OLD_BACKPACK")
end

function Backpack.Work(h,target)
    local item=target and target.entity or target
    if target and target.kind=="empty" then return empty(h,item) end
    local before=worn(h)
    local floor=before and Backpack.Value(before) or 0
    if target and target.kind=="equip" then
        local inv=h.actor.components.inventory
        return h:inventoryAction(item,ACTIONS.EQUIP,function()
            return item:IsValid() and item.components.inventoryitem.owner==h.actor and Backpack.Value(item)>floor
                and not neededBody(h.actor)
        end,"EQUIP_BACKPACK")
    end
    return h:action(item,ACTIONS.PICKUP,nil,function()
        return item:IsValid() and Backpack.Value(item)>floor and usable(h,item,HOME_REACH+16)
    end,function()
        local inv=h.actor.components.inventory
        if inv:GetEquippedItem(item.components.equippable.equipslot)~=item then
            -- The body slot was busy: the pack went into a pocket and is put
            -- on in the next step.
            if item:IsValid() and item.components.inventoryitem.owner==h.actor then
                print(string.format("[Wickerbot] BACKPACK picked up %s into a pocket; wearing it next",item.prefab))
                return true
            end
            return false
        end
        if before and before:IsValid() and not before.components.inventoryitem.owner then
            h.droppedBackpack=before
            print(string.format("[Wickerbot] BACKPACK swapped %s for %s",before.prefab,item.prefab))
        end
        return true
    end,before and "SWAP_BACKPACK" or "WEAR_GROUND_BACKPACK")
end
return Backpack
