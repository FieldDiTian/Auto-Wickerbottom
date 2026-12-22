-- Reading from the pack, borrowing from a station and recovering a dropped
-- copy have different preconditions. The cast receipt stays with Books.Resume.
local T=require("robot/transition")
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local Reading={}

local function issue(h,s,key,tree)
    local first,report,plan=Proposal.Solve(h,s,key,tree)
    if not first then return nil,plan.status end
    if key=="reading" then s.bookPlan=report else h.proposal=report end
    return tree.steps[plan.path[#plan.path]].candidate
end

function Reading.Select(h,s,options,o)
    local state=T.Project(s.world,s,{})
    local reason=o and s.provenance(s,"player_order",o,o.kind)
        or {source="local",reason="book effect",exit="cast reconciled"}
    local tree=HTN.New(reason,state,{["flag:cast"]=1},s.world.reserved)
    local best,eligible=nil,{}
    for _,p in ipairs(options) do
        local goal=o and reason or s.provenance(s,"read_book",p,p.reason)
        local v=p.entity
        if goal and v:IsValid() and h:available(v) and (not p.owner or p.owner:IsValid() and h:available(p.owner)) then
            local tier=o and 1 or p.tier>=3 and 3 or p.growth and 2 or 1
            if not best or tier>best then eligible,best={},tier end
            if tier==best then eligible[#eligible+1]={p=p,goal=goal} end
        end
    end
    local speed=math.max(1,s.speed)
    local actor=h.actor:GetPosition()
    -- A growth cast must cover a maximal set of plants and, on a tie,
    -- allow for arrival error. Other points still compete on travel and risk.
    local coverage,seen={},{}
    for _,entry in ipairs(eligible) do
        local p=entry.p
        local g=p.growth
        if g and g.coverage then
            local safe=p.point:DistSq(actor)<.000001 or g.clearance>=.3
            entry.rank=2*g.coverage+(safe and 1 or 0)
            coverage[p.entity]=math.max(coverage[p.entity] or 0,entry.rank)
        end
    end
    for _,entry in ipairs(eligible) do
        local p,goal=entry.p,entry.goal
        local v=p.entity
        local id=v.GUID..string.format("/%.4f/%.4f",p.point.x,p.point.z)
        if not seen[id] and entry.rank==coverage[v] then
            seen[id]=true
            local edges={}
            local function add(rule,step) edges[#edges+1]={rule=rule,step=step} end
            local held,site,charge="tool:book/"..v.GUID,"site:cast/"..id,"tool:charge/"..v.GUID
            local from=actor
            state.q[charge]=v.components.finiteuses:GetUses()
            if p.owner then
                local key="source:book/"..v.GUID
                state.q[key]=1
                from=p.owner:GetPosition()
                add(Rule.New("borrow/"..id,v.prefab,p.owner==v and "PICKUP" or "FETCH",{
                    seconds=1+actor:Dist(from)/speed,slots=1,consume={[key]=1},produce={[held]=1},
                    verify="same copy in inventory and loan recorded"}),{entity=p.owner,candidate=p})
            else state.q[held]=1 end
            local distance=from:Dist(p.point)
            local step={candidate=p,point=p.point}
            if distance>(o and .04 or 1.5) then
                add(Rule.New("position/"..id,"reading_site","WALKTO",{seconds=distance/speed,
                    requires={[held]=1},produce={[site]=1},verify="reading position valid"}),step)
            else state.q[site]=1 end
            local need={[held]=1,[site]=1,[charge]=p.costUses+1}
            if p.sanity and p.sanity>0 then need["actor:sanity"]=p.sanity end
            add(Rule.New("read/"..id,v.prefab,"READ",{seconds=2,requires=need,
                consume={[charge]=p.costUses},produce=tree.goal,
                penalty=o and 0 or math.max(0,100-(p.castScore or p.score or 0)),
                verify="charge spent, delayed world effect observed separately"}),step)
            tree:Route(id,edges,goal)
        end
    end
    return issue(h,s,o and "read_order" or "reading",tree)
end

function Reading.Survey(h,s)
    if not s.world or not s.bookOptions or not s.book or s.book.phase or s.playerOrder or s.moveOrder
        or s.standby or s.follow or s.orderedCaveTrip then return end
    s.book=Reading.Select(h,s,s.bookOptions)
end

function Reading.Return(h,s,options,order)
    local origin=order and {source="guide",reason="read",order=order,exit="loan returned"}
        or {source="local",reason="return loan",exit="book shelved"}
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(origin,state,{["flag:shelved"]=1},s.world.reserved)
    local bestRank=0
    for _,p in ipairs(options) do bestRank=math.max(bestRank,p.rank) end
    for _,p in ipairs(options) do
        if p.rank==bestRank then
            local id=p.book.GUID.."/"..p.entity.GUID
            local cargo,station="tool:book/"..p.book.GUID,"facility:shelf/"..p.entity.GUID
            state.q[cargo],state.q[station]=1,1
            tree:Add(Rule.New("shelve/"..id,p.entity.prefab,"RUMMAGE",{seconds=2+p.distance/math.max(1,s.speed),
                consume={[cargo]=1},reuse={[station]=1},produce={["flag:shelved"]=1},
                verify="same book installed in selected slot"}),{candidate=p,entity=p.entity})
        end
    end
    return issue(h,s,"shelve",tree)
end
return Reading
