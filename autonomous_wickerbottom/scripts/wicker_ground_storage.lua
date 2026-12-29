-- Shared by Guide collection and routine surplus storage.
local Area=require("wicker_command_area")
local Range=require("wicker_home_range")
local Light=require("wicker_light_gear")
local Ground={}

function Ground.Lantern(v)
    local c=v.components
    return v.prefab=="lantern" or c.machine and c.fueled and Light.Is(v)
end

function Ground.Wants(v)
    return not v.components.stackable and not Ground.Lantern(v)
end

-- Existing piles of the same item win. Otherwise use a separate place
-- for each kind, never the mark being cleared or a different gear pile.
local angles={head=0,body=1,tool=2,armor=3,weapon=4,hand=5,other=6,material=7,light=7}
local function category(v)
    local c=v.components
    if Light.Is(v) or c.machine and c.fueled then return "light" end
    if c.armor then return "armor" end
    if c.tool or c.fishingrod or v:HasTag("wateringcan") then return "tool" end
    local slot=c.equippable and c.equippable.equipslot
    if slot==EQUIPSLOTS.HEAD then return "head" end
    if slot==EQUIPSLOTS.BODY then return "body" end
    if v.prefab=="cane" or c.waterproofer then return "hand" end
    if c.weapon then return "weapon" end
    return slot and "other" or "material"
end
Ground.Category=category

local function pile(h,o,item,forRecipe)
    local home=h.materialHome
    local k=category(item)
    if not home or not Ground.Wants(item) then return end
    local range=Area.Radius("collect")+1.5
    local near,other={},{}
    local nearby=Range.Entities(home,Range.StorageRadius,{"INLIMBO","NOCLICK","fire","smolder","burnt","FX"},{"_inventoryitem"})
    for _,v in ipairs(nearby) do
        local ii=v:IsValid() and v.components.inventoryitem
        if ii and not ii.owner and not v:IsInLimbo() and not v.components.stackable and ii.canbepickedup then
            local p=v:GetPosition()
            if v.prefab==item.prefab or k~="material" and category(v)==k then
                near[#near+1]={point=p,score=(v.prefab==item.prefab and 0 or 1e5)+p:DistSq(home)}
            else other[#other+1]=p end
        end
    end
    local function safe(p)
        if (o and (p.x-o.x)^2+(p.z-o.z)^2<range^2) or not TheWorld.Map:IsPassableAtPoint(p:Get())
            or require("wicker_keepout").Contains(p) or require("wicker_land_navigation").NearHole(TheWorld.Map,p) then return false end
        -- The hat pile lay in reach of a Brightshade. She failed to add to it 25
        -- times, her pack stayed full, and she starved beside the camp (E05).
        -- So did one hat dropped under an electric fence.
        if require("wicker_brightshade").Near(p) or require("wicker_route_hazards").At(p.x,p.z) then return false end
        for _,q in ipairs(other) do if p:DistSq(q)<2.5^2 then return false end end
        return true
    end
    table.sort(near,function(a,b) return a.score<b.score end)
    -- A sorting trip to a separate plot can abandon the craft halfway
    -- across the gap. Reuse a local pile or make one by the work area.
    for _,row in ipairs(near) do
        if (not forRecipe or row.point:DistSq(home)<=Range.StorageRadius^2) and safe(row.point) then
            return row.point
        end
    end
    local angle=angles[k]*math.pi/4
    for offset=0,7 do
        for _,r in ipairs({6,9,12}) do
            local p=Vector3(home.x+r*math.cos(angle),0,home.z+r*math.sin(angle))
            if safe(p) then return p end
        end
        angle=angle+math.pi/4
    end
end

function Ground.Owned(h,v)
    return v and v:IsValid() and v.components.inventoryitem and v.components.inventoryitem:GetGrandOwner()==h.actor
end

function Ground.Drop(h,o,v,needed,forRecipe)
    local pt=pile(h,o,v,forRecipe)
    if not pt then return false end
    return h:point(pt,v,ACTIONS.DROP,function()
        return Ground.Owned(h,v) and Ground.Wants(v) and (not needed or needed())
    end,function()
        return v:IsValid() and not v.components.inventoryitem.owner and v:GetPosition():DistSq(pt)<4
    end,"SORT_"..category(v))
end

return Ground
