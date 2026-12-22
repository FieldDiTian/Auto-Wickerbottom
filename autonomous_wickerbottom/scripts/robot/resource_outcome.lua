-- Distinguish planning refusals from attempted native work. The recorder
-- receives only scalars captured by the caller, never live inventory tables.
local Outcome={}
local codes={
    {"target changed","changed","refresh"},{"plant no longer ripe","changed","refresh"},
    {"demand changed","changed","refresh"},{"allocation changed","changed","refresh"},
    {"source unconfirmed","gone","refresh"},{"item no longer available","gone","refresh"},
    {"container in use","busy","wait_release"},{"work route leaves night light","night","wait_light"},
    {"land route makes no progress","path","change_route"},{"hound warning","danger","retreat"},
    {"timeout","timeout","change_route"},{"native action failed","native","refresh"},
    {"expected change missing","effect","refresh"},
    {"reserved","reserved","wait_release"},
    {"durability","wear","resupply"},
    {"missing tool","tool","resupply"},{"stronger tool","tool","change_tool"},
    {"tool recipe","tool","change_tool"},{"independent tool","tool","resupply"},
    {"missing:","materials","gather"},{"gathering materials","materials","gather"},
    {"capacity","full","unload"},{"target removed","gone","refresh"},
    {"target gone","gone","refresh"},{"already taken","gone","refresh"},
    {"taken by another","gone","refresh"},{"source expired","gone","refresh"},
    {"work site changed","changed","refresh"},{"exhausted","depleted","change_source"},
    {"unsafe temperature","climate","shelter"},{"unsafe","danger","retreat"},
    {"insufficient food","food","resupply"},{"insufficient light","night","wait_light"},
    {"no return route","path","change_route"},{"no walkable land route","path","change_route"},
    {"no sea route","path","change_route"},{"no route","path","change_route"},
    {"native picker","selector","refresh"},{"no inventory gain","no_gain","refresh"},
}
function Outcome.Classify(reason)
    if type(reason)~="string" then return end
    for _,r in ipairs(codes) do
        if reason:find(r[1],1,true) then return r[2],r[3] end
    end
end
function Outcome.Note(h,worker,phase,why,target,product,step,before,after)
    if type(why)=="string" and not step then
        require("robot/reasons").Block(phase,target or product,{said=why,product=type(product)=="string" and product or nil})
    end
    if type(why)~="string" or not h.resourcePlanFacts and not step then return end
    local code,response=Outcome.Classify(why)
    if not code then return end
    local item=why:match("reserved:([%w_]+)") or why:match("missing:([%w_]+)")
    local requested=product
    if not step then product=item or product end
    local now=GetTime()
    local id=step and step.guid or target and target.GUID
    local key=worker.."/"..phase
    local cache=h.resourceRefusals or {}
    h.resourceRefusals=cache
    local last=cache[key]
    if not step and last and last.id==id and last.why==why and last.product==product
        and now>=last.at and now-last.at<10 then return end
    cache[key]={at=now,id=id,why=why,product=product}
    local pos=target and target:IsValid() and target:GetPosition() or h.actor:GetPosition()
    local facts=h.resourcePlanFacts
    if product and not step and h.actor.components.inventory then
        before=select(2,h.actor.components.inventory:Has(product,1))
        after=before
    end
    local reserved=product and h.reserved and h:reserved(product)
    local allocated=facts and facts.claims and facts.claims.held[product]
    require("wicker_recorder").Note("resource_refusal",{worker=worker,stage=phase,requested=requested,code=code,
        response=response,reserved=reserved,allocated=allocated,shortTool=why:find("missing independent tool",1,true)~=nil,
        shortWear=why:find("insufficient durability",1,true)~=nil,reason=why,guid=id,token=step and step.token,run=step and step.run,
        demand=step and step.demand,x=step and step.x or pos.x,z=step and step.z or pos.z,
        product=product,before=before,after=after,available=facts and facts.available and facts.available[product],
        due=facts and facts.due and facts.due[product]})
    return code
end

-- Show a real shortage and a competing claim separately. The reserved
-- portion cannot exceed the physically present, unassigned part.
function Outcome.Split(short,assigned,raw)
    local withheld=math.min(short,math.max(0,raw-assigned))
    return withheld,short-withheld
end

-- One bounded snapshot per changed allocation. Use the exact account
-- already observed by the planner, never open containers for diagnostics.
function Outcome.Deficits(h,plan,raw,bag)
    local recorder=require("wicker_recorder")
    if not recorder.Enabled or not recorder.Enabled() then return end
    local pos=h.actor:GetPosition()
    local rows={}
    for _,job in ipairs(plan.requests) do
        local claim=plan.claims.byID[job.id]
        if claim and not job.forecast then
            local keys={}
            for k in pairs(claim.short) do keys[#keys+1]=k end
            table.sort(keys)
            for _,k in ipairs(keys) do
                local assigned=claim.units[k] or 0
                local withheld,missing=Outcome.Split(claim.short[k],assigned,raw[k] or 0)
                local owners={}
                for id,other in pairs(plan.claims.byID) do
                    if id~=job.id and other.units[k] then owners[#owners+1]={id=id,n=other.units[k]} end
                end
                table.sort(owners,function(a,b) return a.id<b.id end)
                rows[#rows+1]={worker=job.source,demand=job.id,requested=job.name,product=k,
                    before=bag[k] or 0,after=bag[k] or 0,raw=raw[k] or 0,available=plan.available[k] or 0,
                    assigned=assigned,withheld=withheld,missing=missing,owners=owners,reserved=h:reserved(k),
                    toolUses=job.uses,work=job.work}
                if #rows>=24 then break end
            end
        end
        if #rows>=24 then break end
    end
    if #rows>0 then recorder.Note("resource_deficit",{stage="allocate",x=pos.x,z=pos.z,rows=rows}) end
end

-- Preserve a worker's explicit wake signal. Otherwise re-evaluate on
-- stock, capacity, source or phase changes rather than spinning on a
-- rejected action. Only the unavailable entity takes a local cooldown.
function Outcome.Dispatch(h,worker,reason,target,delay,signal)
    local code=Outcome.Classify(reason)
    if not code then return delay,signal end
    local product=target.material or target.item
    local v=target.entity
    if type(v)~="table" or not v.IsValid then v=nil end
    Outcome.Note(h,worker,"dispatch",reason,v,type(product)=="string" and product or nil)
    if worker~="resources" and worker~="settle_base" and worker~="craft_goal" then return delay,signal end
    if code=="selector" or code=="gone" or code=="changed" or code=="full" then
        h.resourceScan,h.settleCache=nil,nil
        require("wicker_observe_spread").Forget(h,"resources")
        if v and v:IsValid() then
            if code=="full" and v.components.inventoryitem then h:needRoom(v)
            elseif code=="selector" then h:failed(v,2) end
        end
    end
    if signal then return delay,signal end
    local waits={reserved=8,materials=6,wear=4,tool=4,full=3,selector=2,gone=1,changed=1,night=15}
    if waits[code] then return delay or waits[code],"resource_pickup" end
    return delay,signal
end

-- No dispatch means no sample, even if navigation or the safety gate
-- emitted an ordinary failure callback. The actuator still owns backoff.
function Outcome.Refused(h,task,trace,token,phase,why,product)
    trace.unmeasured=true
    if not h.resourcePlanFacts then return end
    local n=product and select(2,h.actor.components.inventory:Has(product,1))
    Outcome.Note(h,task.id,phase,why,nil,product,
        {token=token,run=task.run,x=trace.x,z=trace.z,guid=trace.guid},n,n)
end

-- A successful hit teaches primitive duration. Until the actual pickup,
-- there is no positive delivery sample for the resource task.
function Outcome.Result(h,step,ok,why,receipt)
    if not step then return end
    local k=step.product
    local before=step.stockBefore
    if ok then
        if receipt and (receipt.gained or receipt.gains) then return end
        if step.verb=="PICK" or step.verb=="HARVEST" then
            if next(step.lots) then return nil,true end
            local expected=next(step.expected)
            if not expected then return nil,true end
            k,before=expected,step.before[expected]
        elseif step.verb~="PICKUP" then return nil,true end
        why="no inventory gain"
    elseif step.noGain then why="no inventory gain" end
    local after=k and select(2,h.actor.components.inventory:Has(k,1))
    local code=Outcome.Note(h,step.worker,step.verb,why,nil,k,step,before,after)
    if code=="no_gain" or code=="changed" or code=="gone" then
        h.resourceScan,h.settleCache=nil,nil
        require("wicker_observe_spread").Forget(h,"resources")
    end
    if code=="no_gain" then return "failed",ok end
    if code and code~="timeout" and code~="native" and code~="effect" then return "intervention",true end
end

-- Consult the failed attempt, or the exact last step when a worker
-- completes in the same tick. A later pickup supersedes the hit trace.
function Outcome.Measured(event,task)
    local step=task.inProgress
    if event=="completed" or event=="step" then step=task.last end
    local trace=step and step.trace
    return not (trace and (trace.unmeasured or event=="completed" and trace.awaitingGain))
end
return Outcome
