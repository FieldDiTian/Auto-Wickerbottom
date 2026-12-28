-- Her backpack. She no longer looks for backpacks on the ground by herself:
-- the Guide's collect order (wicker_command_collect) points at one and she
-- picks it up and wears it. Here she only puts on a backpack that ended up
-- in a pocket, and after a swap empties the old pack into the new one.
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

-- Bramble armor goes on over her pack, which then lies at her feet with all it
-- holds. She puts it back on once the bushes are picked (user, 2026-12-28).
local BUSY=30
local function down(h)
    local r=h.packDown
    if not r then return end
    if not r.entity and r.x then
        for _,v in ipairs(TheSim:FindEntities(r.x,0,r.z,4,{"backpack"},{"INLIMBO"})) do
            if v.prefab==r.prefab and not v.components.inventoryitem.owner then r.entity=v break end
        end
    end
    local v=r.entity
    local owner=v and v:IsValid() and v.components.inventoryitem.owner
    if not v or not v:IsValid() or owner and (owner~=h.actor or GetTime()-(r.at or 0)>BUSY) then h.packDown=nil return end
    return not owner and v or nil
end

-- Free pockets for what she picks, and `keep` with her, before the pack goes
-- down. False when neither has room.
function Backpack.SetDown(h,keep)
    local pack,inv=worn(h),h.actor.components.inventory
    if not pack then return true end
    local c=pack.components.container
    local function spill()
        for i=1,inv:GetNumSlots() do
            local v=inv:GetItemInSlot(i)
            if v and not keep[v.prefab] and v.components.inventoryitem.cangoincontainer and not v.components.inventoryitem.islockedinslot
                and c:CanAcceptCount(v,1)>=(v.components.stackable and v.components.stackable:StackSize() or 1) then
                c:GiveItem(inv:RemoveItemBySlot(i))
                return true
            end
        end
    end
    local function free() for i=1,inv:GetNumSlots() do if not inv:GetItemInSlot(i) then return i end end end
    for slot=1,c:GetNumSlots() do
        local v=c:GetItemInSlot(slot)
        if v and keep[v.prefab] then
            if not free() and not spill() then return false end
            local at=free()
            if not at then return false end
            v=c:RemoveItemBySlot(slot)
            v.prevslot,v.prevcontainer=nil,nil
            inv:GiveItem(v,at)
        end
    end
    if not free() and not spill() then return false end
    for _=1,2 do spill() end
    h.packDown={entity=pack,at=GetTime()}
    return true
end
-- Whether she is still at the bushes the pack came off for. They go one after
-- another; then the pack goes on before anything else: she once left it lying
-- for a day and went down a cave without it (SV1).
function Backpack.Batch(h,s)
    return down(h)~=nil and s.ripe~=nil and (s.ripe.frost~=nil or require("wicker_thorns").Sharp(s.ripe.entity))
        and not TheWorld.state.isnight and GetTime()-(h.packDown.at or -BUSY)<BUSY
end
function Backpack.StillBusy(h) if h.packDown then h.packDown.at=GetTime() end end

function Backpack.Save(h)
    local v=down(h)
    if not v then return end
    local p=v:GetPosition()
    return {prefab=v.prefab,x=p.x,z=p.z}
end

function Backpack.Observe(h)
    local actor=h.actor
    local mine=down(h)
    if mine then
        return {entity=mine,distance=math.sqrt(actor:GetDistanceSqToInst(mine)),kind="wear",mine=true}
    end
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
    if target and target.mine then
        return Backpack.Wear(h,item,function()
            return item:IsValid() and not item.components.inventoryitem.owner and not item.components.container:IsOpenedByOthers(h.actor)
        end)
    end
    return Backpack.Wear(h,item,function()
        return item:IsValid() and Backpack.Value(item)>floor and usable(h,item,HOME_REACH+16)
    end)
end

-- Picks up a backpack from the ground and wears it. With one already worn,
-- stock PICKUP drops the old one (contents inside) and equips the new; she
-- then moves her things over ("empty" above). Used by the Guide's collect
-- order, the one way she takes a backpack from the ground.
function Backpack.Wear(h,item,valid)
    local before=worn(h)
    return h:action(item,ACTIONS.PICKUP,nil,valid,function()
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
            before._wickerSwappedOut=GetTime()
            print(string.format("[Wickerbot] BACKPACK swapped %s for %s",before.prefab,item.prefab))
        end
        return true
    end,before and "SWAP_BACKPACK" or "WEAR_GROUND_BACKPACK")
end
return Backpack
