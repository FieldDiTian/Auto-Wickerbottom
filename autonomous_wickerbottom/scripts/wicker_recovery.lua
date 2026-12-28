-- Follow her own death drops, including equipment scattered just beyond
-- the Guide circle. Never widen a mark to unrelated neighbouring items.
local Recovery={}
local Range=require("wicker_home_range")
local Claims=require("wicker_gear_claims")

function Recovery.Track(a)
    a:ListenForEvent("dropitem",function(_,data)
        local v=data and data.item
        if not v or not v:IsValid() or not a.components.health:IsDead() or not v.components.equippable then return end
        local p=a:GetPosition()
        local lost=a._wickerDeathGear or setmetatable({},{__mode="k"})
        a._wickerDeathGear=lost
        lost[v]={x=p.x,z=p.z}
        print(string.format("[Wickerbot] LOST_GEAR %s guid=%d at=%.1f,%.1f",v.prefab,v.GUID,p.x,p.z))
        local function taken()
            lost[v]=nil
            v:RemoveEventCallback("onputininventory",taken)
        end
        v:ListenForEvent("onputininventory",taken)
    end)
end

function Recovery.Marked(a,o,r,visit)
    for v,p in pairs(a._wickerDeathGear or {}) do
        if v:IsValid() and (p.x-o.x)^2+(p.z-o.z)^2<=r*r and
            v:GetPosition():DistSq(Vector3(p.x,0,p.z))<=(2*r)^2 then visit(v) end
    end
end

-- Native PICKUP can plan around fences. A straight-line test alone must
-- never turn a usable piece of home gear into permission to craft a copy.
function Recovery.Loose(h,home,visit)
    local a=h.actor
    if not a.Transform then return end
    local seen={}
    local function check(v)
        if not seen[v] and v:IsValid() and v.components.equippable and Claims.Unclaimed(h,v) then
            seen[v]=true
            visit(v)
        end
    end
    if home then
        for _,v in ipairs(Range.Entities(home,Range.StorageRadius,{"INLIMBO","NOCLICK","FX"},{"_inventoryitem"})) do check(v) end
    end
    for v in pairs(a._wickerDeathGear or {}) do check(v) end
end

function Recovery.Existing(h,name)
    local a=h.actor
    local best,dist
    Recovery.Loose(h,h.materialHome,function(v)
        if v.prefab~=name then return end
        local d=a:GetDistanceSqToInst(v)
        if not dist or d<dist then best,dist=v,d end
    end)
    return best
end

function Recovery.Take(h,item,needed,label)
    local function valid()
        return item:IsValid() and h:available(item) and Claims.Unclaimed(h,item)
            and (not needed or needed()) and require("wicker_dark").WorkAccess(h.actor,item)
    end
    if not valid() then return false end
    if h.actor.components.inventory:CanAcceptCount(item,1)<=0 then h:needRoom(item);return false end
    return h:pickup(item,valid,nil,label or "RECOVER_EXISTING_GEAR")
end
local Gear=require("wicker_light_gear")
function Recovery.Lamp(h,home,rows)
    if not home or not TheWorld.state.season then return end
    local a=h.actor
    local inv=a.components.inventory
    local function lasting(v) return (Gear.PackRank(v) or 0)>=2 and Gear.Seconds(v,a)>=6 end
    for _,v in pairs(inv.equipslots) do if lasting(v) then return {item=v,kind="held"} end end
    for _,v in ipairs(inv:FindItems(lasting)) do return {item=v,kind="held"} end
    if not Range.Contains(home,a:GetPosition(),Range.StorageRadius) then return end
    local best
    local function consider(item,kind)
        if not lasting(item) or not h:available(item) then return end
        local keep=h:reserved(item.prefab)
        if keep>0 and (h:counts()[item.prefab] or 0)+(kind=="pickup" and 1 or 0)<=keep then return end
        if kind=="fetch" then
            local box=item.components.inventoryitem and item.components.inventoryitem.owner
            if box and (not h:available(box) or not box.components.container or box.components.container:IsOpenedByOthers(a)) then return end
        elseif not Range.Contains(home,item:GetPosition(),Range.StorageRadius) or not require("wicker_dark").WorkAccess(a,item) then return end
        if rows then rows[#rows+1]={item=item,kind=kind} end
        if not best or Gear.Prefer(item,best.item) then best={item=item,kind=kind} end
    end
    h:eachStock(function(item,held) if not held then consider(item,"fetch") end end)
    Recovery.Loose(h,home,function(v) consider(v,"pickup") end)
    return best
end

return Recovery
