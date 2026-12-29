-- The search owns proposals. The task machine owns execution. Keep only
-- scalar diagnostics on saved tasks, never a search node or an entity.
local HTN=require("robot/htn")
local Search=require("robot/goap")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Estimates=require("robot/estimates")
local Atlas=require("robot/atlas")
local Encounter=require("robot/encounter")
local Proposal={}

local function point(target)
    if target and type(target.target)=="table" and not target.entity then target=target.target end
    local e=target and (target.entity or target.pot)
    if target and not e and (target.point or target.tile) then target=target.point or target.tile end
    if e and e.IsValid and e:IsValid() and e.GetPosition then return e:GetPosition() end
    if target and target.x and target.z then return target end
end
-- E06: a leg over ground she has not seen takes longer than its learned
-- estimate (which comes from known ground): add only that extra time.
local Explored=require("robot/explored")
local function unseen(s,p)
    local grid=s.atlas and s.atlas.explored
    local a=s.world and s.world.actor
    if not grid or not grid.cells or not a or not a.x then return 0 end
    local speed=math.max(1,s.speed or 6)
    local d=math.sqrt((a.x-p.x)^2+(a.z-p.z)^2)
    if d<Explored.CELL then return 0 end
    return math.max(0,Explored.Eta(grid,a,p,speed)-d*Explored.DETOUR/speed)
end
local function route(s,p)
    if not p then return 0 end
    if s.atlas and not s.routes then s.routes=Atlas.RouteMap(TheWorld,s.atlas) end
    return Atlas.Cost(s.routes,s.world.actor,p,s.speed)+Encounter.Cost(s.world.encounter,s.world.actor,p)
        +unseen(s,p)
end
-- While the home census is being built, a domain may already have a
-- complete local observation (e.g. plot, stove, sinkhole). Never borrow
-- the previous decision's stock or goals for these searches.
function Proposal.Scene(h,s,routes)
    if s and s.world then return s end
    local actor=h.actor
    local pos=actor and actor.GetPosition and actor:GetPosition()
    local motor=actor and actor.components and actor.components.locomotor
    local speed=s and s.speed or motor and motor.GetRunSpeed and motor:GetRunSpeed() or 1
    local world=require("robot/world").New("local",GetTime(),{x=pos and pos.x,z=pos and pos.z,
        season=TheWorld and TheWorld.state and TheWorld.state.season})
    return {world=world,speed=speed,home=s and s.home,routes=routes}
end
function Proposal.Cost(s,action,entity,seconds,p)
    local model=TheWorld and TheWorld.components and TheWorld.components.wicker_experience
    local key=Estimates.Key(action.."/"..entity,s.world,s.home,p)
    return Estimates.Cost(model,key,seconds,p)+route(s,p)
end
function Proposal.Solve(h,s,key,tree)
    h.searches=h.searches or {}
    for _,r in ipairs(tree.rules) do
        local step=tree.steps[r.id]
        local p=type(step)=="table" and point(step)
        r.point=p and {x=p.x,z=p.z}
        if p and r.action~="WAIT" then r.routeCost=route(s,p) end
        if r.action~="PLAN" then r.estimate=Estimates.Key(r.action.."/"..r.entity,s.world,s.home,p) end
    end
    local model=TheWorld and TheWorld.components and TheWorld.components.wicker_experience
    local plan,step,r=Search.Plan(h.searches,tree.cacheKey or key,tree,model)
    h.searchSerial=(h.searchSerial or 0)+1
    local final=tree.byID[plan.path[#plan.path]]
    local origin=final and final.origin or tree.origin
    if plan.status=="budget" and plan.capped then
        -- Do not restart the identical exhausted frontier on every frame.
        -- The worker waits for a changed census/target or its normal retry.
        plan.status="limited"
    end
    local methods=0
    for goal in pairs(tree.goal) do methods=methods+#(tree.producers[goal] or {}) end
    local report={owner="robot/goap",selected=plan.path[#plan.path],methods=methods,rules=#tree.rules,source=origin.source,order=origin.order,goal=origin.reason,exit=origin.exit,
        search=h.searchSerial,quantity=origin.quantity,method=key,entity=r and r.entity,capped=plan.capped,observe=plan.observe,expanded=plan.expanded,status=plan.status,cost=plan.cost,
        path=table.concat(plan.path,">"),first=plan.path[1],estimate=r and r.estimate,
        point=r and r.point,action=r and r.action}
    require("wicker_recorder").Note("search",report)
    if plan.status=="unknown" and plan.observe then
        -- Observation refreshes the whole resource census. Two missing
        -- ingredients must share that refresh, even across different tasks.
        local now=GetTime()
        if not h.lastInspectionAt or now-h.lastInspectionAt>2 then
            h.pendingInspection=plan.observe
            h.lastInspectionAt=now
            if h.wakeForDecision then h.wakeForDecision() end
        end
    end
    if plan.status=="budget" and not plan.capped and h.wakeForDecision then
        -- Background work shares the heartbeat or the current action's
        -- receipt. Retrying a field search every frame also rebuilt the
        -- kitchen and timber plans during a walk back to the cold pit.
        local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
        local pending=owner and owner.machine and owner.machine.pending
        local background=origin.source=="local" and key~="meal"
            or (key=="supply" or key=="resources") and origin.source~="guide" and origin.source~="safety"
        if not (pending and pending.ok==nil and background) then
            h.wakeForDecision()
        end
    end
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
        tree:Add(r,c.target,c.origin)
    end
    return Proposal.Solve(h,s,key,tree)
end

-- Bind after navigation, auto-equipment and the final validity check.
-- A different action has its own metric. The requested step is only context.
function Proposal.Submitted(s,option,plan,native,name,point,label,diversion)
    if not s or not s.world then return end
    local origin=option and option.origin or {}
    local action,subject=native,tostring(name or "-")
    local withdrawal=label and (label:match("^WITHDRAW_DRAGONPIE_(.+)$") or label:match("^WITHDRAW_(.+)$")
        or label:match("^PRESERVE_TAKE_(.+)$"))
    if native=="RUMMAGE" and withdrawal then action,subject="FETCH",withdrawal end
    if native=="RUMMAGE" and label and label:match("^COOK") then action="COOK" end
    local match=not diversion and plan and plan.status=="found" and plan.first and plan.estimate
        and plan.action:upper()==action and (subject==plan.entity or action=="WALKTO"
            or action=="COOK" and label and label:match("^COOK"))
    local method=match and plan.method or diversion and "detour" or "native"
    local at=point and {x=point.x,z=point.z}
    local key=match and plan.estimate or Estimates.Key(action.."/"..subject,s.world,s.home,at)
    return {method=method,owner=match and plan.owner or method,selected=match and plan.selected or nil,first=match and plan.first or action.."/"..subject,
        goal=plan and plan.goal or origin.reason,order=plan and plan.order or origin.order,
        source=plan and plan.source or origin.source,search=plan and plan.search,
        requested=plan and plan.first,action=action,native=native,entity=subject,estimate=key,
        point=at or match and plan.point or nil}
end

-- A native receipt can arrive long after the decision which started it.
-- Attribute it to that proposal and never credit a diversion or a cancellation.
function Proposal.Result(model,proposal,event,elapsed,reason)
    if not proposal or not proposal.estimate or not proposal.first then return end
    local intervention=type(reason)=="string" and (reason=="target changed" or reason=="inventory opened"
        or reason:find("equipment changed",1,true) or reason:find("issuer",1,true))
    if intervention then event="intervention" end
    local point=event=="failed" and (reason=="timeout" or reason=="no route") and proposal.point or nil
    Estimates.Record(model,proposal.estimate,event,elapsed,point)
    require("wicker_recorder").Note("outcome",{owner=proposal.owner,selected=proposal.selected,method=proposal.method,first=proposal.first,
        status=event,order=proposal.order,seconds=elapsed,reason=reason,goal=proposal.goal,
        search=proposal.search,requested=proposal.requested,action=proposal.action,native=proposal.native,
        source=proposal.source,estimate=proposal.estimate,token=proposal.token,entity=proposal.entity})
end
return Proposal
