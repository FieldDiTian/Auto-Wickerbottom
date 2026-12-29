-- Only spare equipment presently on the ground is eligible. Pickup is an
-- ordinary action, with the route, ownership and current need checked again.
local Pond=require("wicker_pond_threat")
local Route=require("wicker_survey_routes")
local Claims=require("wicker_gear_claims")
local equipment=Claims.Equipment
local Spare={Unclaimed=Claims.Unclaimed}
function Spare.Ground(h,item,radius,opponent)
    if not Spare.Unclaimed(h,item) or not h:available(item) then return false end
    local actor=h.actor
    local target=item:GetPosition()
    radius=radius or 16
    if actor:GetDistanceSqToInst(item)>radius^2 or not require("wicker_dark").WorkAccess(actor,item) then return false end
    if opponent then
        -- In a timed combat opening the caller accounts for this pursuer.
        -- Keep every other hazard, pond, terrain and lighting check.
        if not require("wicker_field_safety").InterceptLeg(actor,actor:GetPosition(),target,false,opponent) then return false end
    elseif not Route.LocalRoute(h,target,math.max(radius,24)) then
        -- Season gear is worth a walk around: a Brightshade in the yard stood
        -- on the straight line to every warm hat, and she fought a deerclops
        -- without one (E05).
        local Field=require("wicker_field_safety")
        local Shade=require("wicker_brightshade")
        local plant=Shade.Near(target)
        if plant and not Shade.Near(target,true) then
            -- Stand on its far side from the plant, in arm's reach.
            local away=target-plant:GetPosition()
            target=target+away*(1.2/math.max(.001,away:Length()))
        end
        if radius<=24 or not TheWorld.state.isday or not Field.SafePoint(actor,target)
            or not Field.FieldRoute(actor,actor:GetPosition(),target,false) then return false end
    end
    local start=actor:GetPosition()
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local reach={}
    for _,v in ipairs(TheSim:FindEntities(start.x,0,start.z,radius+Pond.MaxRange(),nil,{"INLIMBO","playerghost"},{"frog","mosquito"})) do
        if Pond.Kind(v) and Pond.SegmentThreat(v,start,target,0,speed,reach) then return false end
    end
    return true
end

function Spare.Each(h,score,visit,radius,opponent,canMakeRoom)
    local a=h.actor
    if not a.Transform then return end
    local p=a:GetPosition()
    for _,item in ipairs(TheSim:FindEntities(p.x,0,p.z,radius or 16,{"_inventoryitem"},{"INLIMBO","NOCLICK","FX"})) do
        if item:IsValid() and equipment(item) and item.components.inventoryitem and not item.components.inventoryitem.owner then
            local value=score(item)
            if value and value>0 and (a.components.inventory:CanAcceptCount(item,1)>0
                or canMakeRoom and canMakeRoom(item)) and Spare.Ground(h,item,radius,opponent) then
                visit(item,value)
            end
        end
    end
end

function Spare.Find(h,score,radius,opponent)
    local best,bestValue,bestDistance=nil,0,math.huge
    Spare.Each(h,score,function(item,value)
        local d=h.actor:GetDistanceSqToInst(item)
        if value>bestValue or value==bestValue and (d<bestDistance or d==bestDistance and item.GUID<best.GUID) then
            best,bestValue,bestDistance=item,value,d
        end
    end,radius,opponent)
    return best
end

function Spare.Work(h,item,needed,label,radius,opponent)
    local function valid() return item:IsValid() and Spare.Ground(h,item,radius,opponent) and (not needed or needed()) end
    if not valid() then return false end
    return h:pickup(item,valid,nil,label or "PICK_UP_SPARE_GEAR",true)
end
return Spare
