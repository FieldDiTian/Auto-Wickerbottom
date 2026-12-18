-- Authority, safety and continuity have already been decided by Sequence.
-- Never invent an approach/perform graph for a whole worker. Domain planners
-- own their alternatives, prerequisites and concrete execution receipts.
local Proposal=require("robot/proposal")
local Schedule={}
function Schedule.Next(h,s,ranked,eligible,ready,start)
    local o=ranked[start or 1]
    if not o or not s.world then return end
    local v=type(o.target)=="table" and o.target.entity
    if v and v.IsValid and not v:IsValid() then return "unavailable" end
    if not o.origin or not eligible(o) or not ready(o) then return "unavailable" end
    local owner=TheWorld.components.wicker_survivor
    if owner and require("robot/goals").Scope(owner,s.orderedCaveTrip)~=h.searchScope then
        if h.wakeForDecision then h.wakeForDecision() end
        return "budget"
    end
    return "found"
end

-- Choose within a homogeneous group. Ordering between groups (e.g. backpack
-- before equipment) remains the command worker's policy.
function Schedule.Site(h,s,o,action,rows)
    if action=="CHOP" or action=="MINE" or action=="DIG" then
        return require("robot/worksite").Area(h,s,o,action,rows)
    end
    local options={}
    for _,row in ipairs(rows) do
        local v=row.v
        options[#options+1]={id=action.."/"..v.GUID,action=action,entity=v.prefab,
            seconds=1+math.sqrt(row.d)/math.max(1,s.speed),target={entity=v,row=row}}
    end
    local target,report=Proposal.Select(h,s,"area",s.provenance(s,"player_order",o,o.kind),options)
    if target then h.proposal=report;return target.row end
    return nil,report.status
end
return Schedule
