-- Spiky bushes prick whoever picks them by hand, unless she wears bramble
-- armor. With that at home she picks them in it. Without it the shadow scythe
-- reaps them and is never pricked (voidcloth_scythe.lua picks for the world).
-- With neither, they are left alone (user, 2026-12-28).
local Thorns={}
local Spare=require("wicker_spare_gear")
local Backpack=require("wicker_backpack")
local SCYTHE,MAIL="voidcloth_scythe","armor_bramble"
Thorns.SCYTHE,Thorns.MAIL=SCYTHE,MAIL
-- Both often lie on the ground at home rather than in a chest.
local REACH,WALK=36,72

function Thorns.Sharp(v) return v.prefab=="marsh_bush" end

local function sound(item)
    local uses,ii=item.components.finiteuses,item.components.inventoryitem
    return not item:HasTag("broken") and (not uses or uses:GetUses()>=1) and not (ii and ii.islockedinslot)
end

local function stock(h,name)
    local found
    h:eachStockOf(name,function(item) if not found and sound(item) then found=item end end)
    return found
end

local function carried(h,name)
    local inv=h.actor.components.inventory
    for _,v in pairs(inv.equipslots) do if v.prefab==name and sound(v) then return v end end
    return inv:FindItem(function(v) return v.prefab==name and sound(v) end)
end

-- Anywhere at home, not only close to her: from across the yard the armor went
-- unseen and the scythe was taken instead, or neither. One she found no way to
-- is left out for a while.
local function ground(h,name)
    local p=h.materialHome or h.actor:GetPosition()
    local best,d
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,REACH,{"_inventoryitem"},{"INLIMBO","NOCLICK","FX"})) do
        if v.prefab==name and sound(v) and Spare.Unclaimed(h,v) and h:available(v) and not (h.thornShut and (h.thornShut[v.GUID] or 0)>GetTime())
            and not require("wicker_brightshade").Near(v:GetPosition()) then
            local n=h.actor:GetDistanceSqToInst(v)
            if not d or n<d then best,d=v,n end
        end
    end
    return best
end

-- What she would use: the armor first.
-- By dusk too: the field takes her days, and thirty bushes stood ripe from day
-- 165 to 201 while she picked the grass beside them at dusk (SV1).
function Thorns.Hours() return not TheWorld.state.isnight end

function Thorns.Tool(h)
    local inv=h.actor.components.inventory
    if not h.eachStockOf or not inv or not inv.equipslots then return end
    if carried(h,MAIL) or stock(h,MAIL) or ground(h,MAIL) then return MAIL end
    if carried(h,SCYTHE) or stock(h,SCYTHE) or ground(h,SCYTHE) then return SCYTHE end
end

-- A place next to the bush, out of every Brightshade's reach.
local function beside(actor,v)
    local Nav,Shade=require("wicker_land_navigation"),require("wicker_brightshade")
    local q=v:GetPosition()
    local out=actor:GetPosition()-q
    local base=math.atan2(out.z,out.x)
    for _,r in ipairs({2,4}) do
        for i=0,8 do
            local a=base+(i%2==0 and 1 or -1)*math.ceil(i/2)*math.pi/4
            local spot=q+Vector3(math.cos(a)*r,0,math.sin(a)*r)
            if not Shade.Near(spot) and Nav.Clearance(actor,spot) then return spot end
        end
    end
end

-- Put the armor on. Her pack comes off for it and waits where she stands.
function Thorns.Don(h,item,needed,keep)
    keep=keep or {}
    keep[MAIL]=true
    if not needed() or not Backpack.SetDown(h,keep) then return false end
    return h:inventoryAction(item,ACTIONS.EQUIP,needed,"EQUIP_FOR_THORNS")
end

function Thorns.Work(h,v,wanted,name)
    name=name or Thorns.Tool(h)
    if not name or not Thorns.Hours() then return false end
    local function needed() return v:IsValid() and v:HasTag("pickable") and Thorns.Hours() and wanted() end
    local item=carried(h,name)
    if not item then
        if h:fetch(name,1,needed,sound) then return true end
        local loose=ground(h,name)
        if not loose then return false end
        if Spare.Work(h,loose,needed,"PICK_UP_FOR_THORNS",WALK) then return true end
        h.thornShut=h.thornShut or {}
        h.thornShut[loose.GUID]=GetTime()+120
        return false
    end
    if name==MAIL and not item.components.equippable:IsEquipped() then
        local actor=h.actor
        -- With a pack on, she changes beside the bushes, not across the yard.
        if actor.components.inventory:GetOverflowContainer() and actor:GetDistanceSqToInst(v)>5^2 and (h.thornHere or 0)<GetTime() then
            local spot=beside(actor,v)
            if spot then
                local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,spot)
                walk.wickerStep,walk.validfn="APPROACH_THORNS",needed
                h.submit(walk,function() h.thornHere=GetTime()+60 end)
                return true
            end
        end
        if Thorns.Don(h,item,needed) then return true end
        h:failed(v)
        return false
    end
    if not item.components.equippable:IsEquipped() then return h:inventoryAction(item,ACTIONS.EQUIP,needed,"EQUIP_FOR_THORNS") end
    Backpack.StillBusy(h)
    if name==MAIL then return h:action(v,ACTIONS.PICK,nil,needed) end
    local reap=BufferedAction(h.actor,v,ACTIONS.SCYTHE,item)
    reap.wickerStep="PICK"
    reap.validfn=function() return needed() and item:IsValid() and item.components.equippable:IsEquipped() and sound(item) end
    if not reap.validfn() then return false end
    reap:AddSuccessAction(function() reap.wickerEffect=v:IsValid() and not v:HasTag("pickable") end)
    h.submit(reap,function() h:failed(v) end)
    return true
end
return Thorns
