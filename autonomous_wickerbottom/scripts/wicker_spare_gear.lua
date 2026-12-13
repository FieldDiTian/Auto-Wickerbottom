-- Only spare equipment presently on the ground is eligible. Pickup is an
-- ordinary action, with the route, ownership and current need checked again.
local Pond=require("wicker_pond_threat")
local Route=require("wicker_trade_search")
local Spare={}
local function equipment(v)
    if require("wicker_worn_out").Is(v) then return false end
    return v.components.equippable or v.components.saddler or v.components.brush or v.components.sewing
        or v.prefab=="heatrock" and v.components.heater
end

function Spare.Unclaimed(h,item)
    local c=item.components
    local ii=c.inventoryitem
    if not item:IsValid() or not equipment(item) or not ii or ii.owner or ii.islockedinslot or not ii.canbepickedup or item:IsInLimbo()
        or item:HasOneOfTags("heavy","outofreach","fire","smolder") or c.curseditem
        or item:HasTag("usesdepleted") and not (c.finiteuses and c.fillable and c.wateryprotection and item:HasTag("wateringcan"))
        or c.equippable and (c.equippable:IsRestricted(h.actor) or c.equippable:IsEquipped())
        or c.projectile and c.projectile:IsThrown() then return false end
    local user=c.linkeditem and c.linkeditem:GetOwnerUserID()
    local actor=h.actor
    local restrict=actor.components.itemtyperestrictions
    if user and user~=actor.userid or restrict and not restrict:IsAllowed(item) then return false end
    for _,p in ipairs(AllPlayers or {}) do
        if p~=actor and p:IsValid() and p.entity:IsVisible() then
            local queued=p:GetBufferedAction()
            if queued and (queued.target==item or queued.invobject==item) then return false end
        end
    end
    return true
end

function Spare.Ground(h,item,radius)
    if not Spare.Unclaimed(h,item) or not h:available(item) then return false end
    local actor=h.actor
    local target=item:GetPosition()
    radius=radius or 16
    if actor:GetDistanceSqToInst(item)>radius^2 or not Route.LocalRoute(h,target,math.max(radius,24))
        or not require("wicker_dark").WorkAccess(actor,item) then return false end
    local start=actor:GetPosition()
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local reach={}
    for _,v in ipairs(TheSim:FindEntities(start.x,0,start.z,radius+Pond.MaxRange(),nil,{"INLIMBO","playerghost"},{"frog","mosquito"})) do
        if Pond.Kind(v) and Pond.SegmentThreat(v,start,target,0,speed,reach) then return false end
    end
    return true
end

function Spare.Each(h,score,visit,radius)
    local a=h.actor
    if not a.Transform then return end
    local p=a:GetPosition()
    for _,item in ipairs(TheSim:FindEntities(p.x,0,p.z,radius or 16,{"_inventoryitem"},{"INLIMBO","NOCLICK","FX"})) do
        if item:IsValid() and equipment(item) and item.components.inventoryitem and not item.components.inventoryitem.owner then
            local value=score(item)
            if value and value>0 and a.components.inventory:CanAcceptCount(item,1)>0 and Spare.Ground(h,item,radius) then
                visit(item,value)
            end
        end
    end
end

function Spare.Find(h,score,radius)
    local best,bestValue,bestDistance=nil,0,math.huge
    Spare.Each(h,score,function(item,value)
        local d=h.actor:GetDistanceSqToInst(item)
        if value>bestValue or value==bestValue and (d<bestDistance or d==bestDistance and item.GUID<best.GUID) then
            best,bestValue,bestDistance=item,value,d
        end
    end,radius)
    return best
end

function Spare.Work(h,item,needed,label,radius)
    local function valid() return item:IsValid() and Spare.Ground(h,item,radius) and (not needed or needed()) end
    if not valid() then return false end
    return h:pickup(item,valid,nil,label or "PICK_UP_SPARE_GEAR")
end
return Spare
