-- Compile admitted worker methods at a safe decision boundary. Different
-- authority levels, committed tasks and survival urgencies never compete on
-- cost. Each method binds one existing worker, including all its cleanup.
local Proposal=require("robot/proposal")
local HTN=require("robot/htn")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Schedule={}
local function usable(t)
    local v=type(t)=="table" and t.entity
    return not v or not v.IsValid or v:IsValid()
end
local function direct(o)
    return o.tier>=5 or o.origin.source=="safety" or o.id=="force_move" or o.id=="standby" or o.id=="follow"
        or o.id=="player_order" and (o.target.cancel or o.target.kind=="hunt")
end
local function family(o)
    if o.id=="player_order" then return o.target.kind end
    local t=type(o.target)=="table" and o.target
    return o.id.."/"..tostring(t and (t.stage or t.method or t.action or t.kind) or "work")
end
local function method(tree,o,s,index)
    local t=type(o.target)=="table" and o.target or {}
    local id=family(o).."/"..index
    local target=t.entity
    local entity=target and target.prefab or type(t.name)=="string" and t.name or o.id
    local distance=t.distance or 0
    local arrival=distance/math.max(s.speed,1)
    local ready="flag:ready/"..id
    local auth="flag:admitted/"..id
    tree.state.q[auth]=1
    if distance>2 and not t.roundTrip then
        tree:Add(Rule.New("approach/"..id,entity,"WALKTO",{seconds=arrival,
            requires={[auth]=1},consume={["flag:depart"]=1},produce={[ready]=1},verify="native interaction in range"}),o)
    else
        tree.state.q[ready]=1
        arrival=0
    end
    -- Keep original score differences as a nonnegative cost. Route time
    -- is split off once, even for a worker whose ETA includes the walk.
    tree:Add(Rule.New("perform/"..id,entity,id,{seconds=math.max(.1,(o.eta or 1)-arrival),
        requires={[auth]=1,[ready]=1},produce={["flag:progress"]=1},
        penalty=math.max(0,120-o.score)+index*.0001,verify="worker confirms progress or terminal condition"}),o)
end
function Schedule.Next(h,s,ranked,eligible,ready,start)
    if not s.world then return end
    start=start or 1
    if not usable(ranked[start].target) then return "unavailable" end
    local first,tree
    for i=start,#ranked do
        local o=ranked[i]
        if eligible(o) and ready(o) and usable(o.target) then
            if not first then
                if direct(o) then return end
                first=o
                tree=HTN.New(o.origin,T.Start({["flag:depart"]=1}),{["flag:progress"]=1},s.world.reserved)
            elseif o.priority~=first.priority or o.tier~=first.tier or first.continues or o.continues
                or o.origin.source~=first.origin.source or o.origin.order~=first.origin.order
                or o.priority>0 or first.tier>=3 or direct(o) then break end
            method(tree,o,s,i)
        end
    end
    if not first then return end
    local choice,report,plan=Proposal.Solve(h,s,"schedule",tree)
    if not choice then return plan.status end
    -- Only reorder within the admitted block. Every subsequent candidate
    -- still has its own eligibility and retry check before it can run.
    choice.proposal=choice.proposal or report
    if choice~=first then
        for i=start+1,#ranked do
            if ranked[i]==choice then table.remove(ranked,i);table.insert(ranked,start,choice);break end
        end
    end
    return "found"
end

-- Choose within a homogeneous group. Ordering between groups (e.g. backpack
-- before equipment) remains the command worker's policy.
function Schedule.Site(h,s,o,action,rows)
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
