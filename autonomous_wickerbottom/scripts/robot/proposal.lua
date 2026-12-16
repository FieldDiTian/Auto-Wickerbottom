-- The search owns proposals. The task machine owns execution. Keep only
-- scalar diagnostics on saved tasks, never a search node or an entity.
local HTN=require("robot/htn")
local Search=require("robot/goap")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Estimates=require("robot/estimates")
local Proposal={}

local function point(target)
    if target and type(target.target)=="table" then target=target.target end
    local e=target and target.entity
    if e and e.IsValid and e:IsValid() and e.GetPosition then return e:GetPosition() end
    if target and target.x and target.z then return target end
end
function Proposal.Solve(h,s,key,tree)
    h.searches=h.searches or {}
    for _,r in ipairs(tree.rules) do
        local step=tree.steps[r.id]
        local p=type(step)=="table" and point(step)
        r.point=p and {x=p.x,z=p.z}
        r.estimate=Estimates.Key(r.action.."/"..r.entity,s.world,s.home,p)
    end
    local plan,step,r=Search.Plan(h.searches,key,tree,TheWorld.components.wicker_experience)
    local report={source=tree.origin.source,order=tree.origin.order,goal=tree.origin.reason,exit=tree.origin.exit,
        quantity=tree.origin.quantity,method=key,expanded=plan.expanded,status=plan.status,cost=plan.cost,
        path=table.concat(plan.path,">"),first=plan.path[1],estimate=r and r.estimate,
        point=r and r.point,action=r and r.action}
    require("wicker_recorder").Note("search",report)
    if plan.status=="budget" and not plan.capped and h.wakeForDecision then h.wakeForDecision() end
    return step,report,plan
end

-- Compare alternative subjects of the same admitted skill. This also gives
-- area workers a shared travel-cost and risk estimate without moving them.
function Proposal.Select(h,s,key,origin,choices)
    local tree=HTN.New(origin,T.Start({}),{["flag:next"]=1},s.world.reserved)
    for i,c in ipairs(choices) do
        local id=c.id or tostring(i)
        local r=Rule.New(id,c.entity or key,c.action or key,{seconds=c.seconds or 1,
            penalty=c.penalty,produce={["flag:next"]=1},verify="worker receipt"})
        tree:Add(r,c.target)
    end
    return Proposal.Solve(h,s,key,tree)
end

-- A native receipt can arrive long after the decision which started it.
-- Attribute it to that proposal and never credit a diversion or a cancellation.
function Proposal.Result(model,proposal,event,elapsed,reason)
    if not proposal then return end
    local intervention=type(reason)=="string" and (reason=="target changed" or reason=="inventory opened"
        or reason:find("equipment changed",1,true) or reason:find("issuer",1,true))
    if intervention then event="intervention" end
    local point=event=="failed" and (reason=="timeout" or reason=="no route") and proposal.point or nil
    Estimates.Record(model,proposal.estimate,event,elapsed,point)
    require("wicker_recorder").Note("outcome",{method=proposal.method,first=proposal.first,
        status=event,order=proposal.order,seconds=elapsed,reason=reason})
end
return Proposal
