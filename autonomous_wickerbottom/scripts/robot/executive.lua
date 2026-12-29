local Goals=require("robot/goals")
local Executive={}
function Executive.Resources(h,s)
    if not s.resourceOptions or not s.world or s.playerOrder or s.moveOrder or s.follow or s.standby
        or s.retreat or s.danger or s.orderedCaveTrip then return end
    local previous=s.resources
    local pasture=previous and previous.kind=="pasture" and previous
    for _,v in ipairs(s.resourceOptions) do if v.kind=="pasture" then pasture=v end end
    if pasture and pasture.choices then
        local saved=h.proposal
        local choice,status=require("wicker_pasture").Select(h,s,pasture)
        if choice then s.pasturePlan=h.proposal end
        h.proposal=saved
        if status=="budget" and s.resourceTrip then s.resources=nil;return end
        local current={}
        for _,row in ipairs(s.resourceOptions) do
            if row~=pasture then current[#current+1]=row elseif choice then current[#current+1]=choice end
        end
        s.resourceOptions=current
        if previous==pasture then s.resources,previous=choice,choice end
        if s.resourceTrip then s.resourcePlan=s.pasturePlan end
    end
    h.resourceBudget=h.resourceBudget or {}
    local limited=h.resourceBudget
    if limited.version~=s.stockVersion or limited.untilTime and GetTime()>=limited.untilTime then
        limited={version=s.stockVersion}
        h.resourceBudget=limited
    end
    if previous and (previous.kind=="feed_transplant" or previous.penTransit or previous.following
        or previous.observeHere or s.resourceTrip) then return end
    local choices,seen={},{}
    local wood,woodReport
    local woodGoal=Goals.Stock(s,"log")
    if not woodGoal and s.storage and s.storage.entity and s.storage.item and s.storage.item.prefab=="log"
        and math.max(s.targets and s.targets.log or 0,s.reserves and s.reserves.log or 0)>0 then
        woodGoal={source="local",reason="carry requested logs",exit="storage received cargo",quantity=s.storage.count}
    end
    -- A pending stump or temporarily blocked pickup must not suppress
    -- other feasible deliveries. Arbitration still prefers cleanup.
    if woodGoal and not limited.supply then
        wood,woodReport=require("robot/supply").Wood(h,s,s.resourceOptions,woodGoal)
        -- A completed, fruitless multi-pass search also needs a new
        -- observation before retrying. Stock changes clear this backoff.
        if woodReport.status=="limited" or woodReport.status=="unavailable"
            and woodReport.expanded and woodReport.expanded>require("robot/goap").expansions then
            limited.supply,limited.untilTime=true,GetTime()+3
        end
        if wood and (wood.kind=="return" or wood.kind=="deposit") then
            if wood.kind=="return" then s.homePlan=woodReport
            else s.deliveryPlan=woodReport end
        end
    end
    local function include(t)
        if not t or t.entity and not t.entity:IsValid() then return end
        if t.item=="log" and t~=wood and not t.opportunity and not t.workToken and t.kind~="resume_drop" then return end
        local goal=Goals.For(s,"resources",t,t.reason)
        if not goal then return end
        local id=table.concat({t.kind,tostring(t.entity and t.entity.GUID or "-"),t.stage or t.method or "",
            tostring(t.source and t.source.GUID or t.hat and t.hat.GUID or type(t.item)=="table" and t.item.GUID or t.targetFish and t.targetFish.GUID or "-"),tostring(t.slot or ""),
            t.point and string.format("%.1f/%.1f",t.point.x,t.point.z) or ""},"/")
        if seen[id] then return end
        seen[id]=true
        local urgency=(t.urgency or 0)+(t.committed and 30 or 0)
        if t.item and Goals.Stock(s,t.item) then urgency=math.max(urgency,85) end
        choices[#choices+1]={id=id,target=t,origin=goal,entity=t.entity and t.entity.prefab,action=t.kind,
            seconds=(t.seconds or 4)+(t.distance or 0)/math.max(1,s.speed),
            penalty=math.max(0,130-urgency)}
    end
    include(previous)
    for _,t in ipairs(s.resourceOptions) do include(t) end
    if #choices==0 then s.resources=nil;return end
    local goal={source="local",reason="eligible resource sites",exit="reobserve site"}
    -- The search is not always done in time: with two candidates it ran out
    -- 39,000 times in eight days, every candidate was dropped, and she starved
    -- beside opened ground fruit (E05). Each candidate is already checked by
    -- its own observer, so take the one the search would try first.
    local function cheapest()
        local best
        for _,c in ipairs(choices) do
            local cost=c.seconds+c.penalty
            if not best or cost<best.cost or cost==best.cost and c.id<best.id then best={cost=cost,id=c.id,target=c.target} end
        end
        return best.target
    end
    for _,c in ipairs(choices) do
        if c.target.kind=="stone_fruit" and c.target.starving then s.resources,s.resourcePlan=c.target,nil;return end
    end
    if limited.resources then s.resources,s.resourcePlan=cheapest(),nil;return end
    local target,report=require("robot/production").Select(h,s,goal,choices)
    if report.status=="budget" then limited.passes=(limited.passes or 0)+1 end
    if report.status=="limited" or (limited.passes or 0)>=4 then
        limited.resources,limited.passes,limited.untilTime=true,nil,GetTime()+3
    end
    if not target and (report.status=="limited" or report.status=="budget") then
        s.resources,s.resourcePlan=cheapest(),nil
        return
    end
    s.resources,s.resourcePlan=target,target and target==wood and woodReport or target and target.kind=="pasture" and s.pasturePlan or report
end

return Executive
