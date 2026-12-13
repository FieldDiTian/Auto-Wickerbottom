local Bait={}
local function size(v) return v.components.stackable and v.components.stackable:StackSize() or 1 end
function Bait.Packed()
    local state=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local t=state and state.pigVillage and state.pigVillage.trip
    return t and not t.back and not t.parked and t.pack or nil
end
-- Distinguish the field cargo from edible rations sharing a prefab. Unstored
-- items in the pack are authoritative even if another player moved a chest.
function Bait.HeldCargo(h)
    local pack=Bait.Packed()
    if not pack then return end
    local rows,assigned,shares={},{},{}
    h:eachStock(function(item,held)
        if held and (pack[item.prefab] or 0)>0 then
            local p=item.components.perishable
            rows[#rows+1]={item=item,quality=p and p:GetPercent() or 1}
        end
    end)
    table.sort(rows,function(a,b)
        if a.quality~=b.quality then return a.quality<b.quality end
        return a.item.GUID<b.item.GUID
    end)
    for _,r in ipairs(rows) do
        local name=r.item.prefab
        local n=math.min(size(r.item),pack[name]-(assigned[name] or 0))
        shares[r.item]=n
        assigned[name]=(assigned[name] or 0)+n
    end
    return shares,pack
end
return Bait
