local Goals=require("robot/goals")
local Proposal=require("robot/proposal")
local Executive={}
function Executive.Resources(h,s)
    if not s.resourceOptions or not s.world or s.playerOrder or s.moveOrder or s.follow or s.standby
        or s.retreat or s.danger or s.orderedCaveTrip then return end
    local previous=s.resources
    if previous and (previous.kind=="feed_transplant" or previous.penTransit or previous.following
        or previous.observeHere or s.resourceTrip) then return end
    local choices,seen={},{}
    local wood,woodReport
    local woodGoal=Goals.Stock(s,"log")
    if woodGoal and not s.timber then
        wood,woodReport=require("robot/supply").Wood(h,s,s.resourceOptions,woodGoal)
        if woodReport.status=="budget" then s.resources=nil; return end
        if wood and (wood.kind=="return" or wood.kind=="deposit") then
            s.deliveryPlan=woodReport
            if wood.kind=="return" then s.homePlan=woodReport end
        end
    end
    local function include(t)
        if not t or t.entity and not t.entity:IsValid() then return end
        if t.item=="log" and t~=wood then return end
        local goal=Goals.For(s,"resources",t,t.reason)
        if not goal then return end
        local id=t.kind.."/"..tostring(t.entity and t.entity.GUID or "-").."/"..tostring(t.stage or t.method or "")
        if seen[id] then return end
        seen[id]=true
        local urgency=(t.urgency or 0)+(t.committed and 30 or 0)
        choices[#choices+1]={id=id,target=t,entity=t.entity and t.entity.prefab,action=t.kind,
            seconds=(t.seconds or 4)+(t.distance or 0)/math.max(1,s.speed),
            penalty=math.max(0,130-urgency)}
    end
    include(previous)
    for _,t in ipairs(s.resourceOptions) do include(t) end
    if #choices==0 then s.resources=nil;return end
    local goal={source="local",reason="eligible resource sites",exit="reobserve site"}
    local target,report=Proposal.Select(h,s,"resources",goal,choices)
    s.resources,s.resourcePlan=target,target and target==wood and woodReport or report
end

return Executive
