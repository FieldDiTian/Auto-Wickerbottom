-- Per-stack nutrition is the edible gain at the end of the trip. The
-- adapter already removed team reserves, trading cargo and packed meals.
local HTN=require("robot/htn")
local Rule=require("robot/rule")
local T=require("robot/transition")
local Proposal=require("robot/proposal")
local Provisions={}
-- An outlying fire has its own visible supplies, separate from the home
-- census. A lot in one chest cannot satisfy a withdrawal from another.
function Provisions.Camp(h,rows,packing)
    local choices={}
    for _,row in ipairs(rows) do
        local id=row.box.GUID.."/"..row.item.GUID
        local lot="source:camp/"..id
        local loss=math.max(0,-row.health)*5+math.max(0,-row.sanity)*.1
        choices[#choices+1]={id=id,entity=row.box,item=row.item,quantity=row.quantity,
            name=row.item.prefab,action="FETCH",facts={[lot]=row.quantity},consume={[lot]=row.quantity},
            penalty=loss+math.max(0,20-row.hunger*(packing and row.quantity or 1)),
            verify="selected camp lot moved to inventory"}
    end
    local key=packing and "camp_provisions" or "camp_serving"
    return require("robot/methods").Select(h,h.context,key,choices,
        {source="survival",reason=key,exit="food received at camp"})
end

-- Pack only lots already verified to last the trip. Account for the
-- eating actions needed to deliver that energy. For equal portions,
-- prefer the lot that loses its remaining shelf life first in storage.
local function servingCost(actor,r)
    local p=r.item.components and r.item.components.perishable
    if not (p and p.perishtime and p.perishremainingtime and r.seconds and r.seconds>0) then
        return r.quantity-1+r.fresh
    end
    local rate=require("wicker_perish").PerishRate(actor,r.item,r.source)
    if rate<=0 then return r.quantity end
    local remaining=math.max(0,p.perishremainingtime-p.perishtime*TUNING.PERISH_STALE)/rate
    return r.quantity-1+remaining/(remaining+r.seconds)
end

function Provisions.Pack(h,s,rows,need,cook)
    local origin=h.origin or {source="survival",reason="trip provisions",exit="remaining food budget covered"}
    local state=T.Project(s.world,s,{})
    local tree=HTN.New(origin,state,{["transit:rations"]=need},s.world.reserved)
    local maximum=0
    for _,r in ipairs(rows) do
        local name=r.prefab
        r.point=r.source:GetPosition()
        local stock="store:"..name
        local team="source:team_food"
        local stack="source:lot/"..r.item.GUID
        local n=r.quantity
        state.q[stock],state.q[stack]=r.stock,n
        local use={[stock]=n,[stack]=n}
        if r.team then state.q[team],use[team]=r.team,n end
        local gain=n*r.gain
        maximum=math.max(maximum,gain)
        tree:Add(Rule.New("pack/"..r.item.GUID,name,"FETCH",{consume=use,
            produce={["bag:"..name]=n,["transit:rations"]=gain},
            seconds=1+math.sqrt(h.actor:GetDistanceSqToInst(r.source))/math.max(1,s.speed),
            penalty=servingCost(h.actor,r),verify="selected stack transferred, recalculate edible units"}),r)
    end
    if cook and cook.gain and cook.gain>0 then
        local slot="facility:stove/"..cook.pot.GUID
        state.q[slot]=1
        local use={[slot]=1}
        for k,n in pairs(cook.batch.need) do
            local source="source:ingredient/"..k
            state.q[source],use[source]=math.max(n,state.q["store:"..k] or 0),n
            for _,r in ipairs(tree.rules) do
                if r.entity==k then r.consume[source]=r.consume["store:"..k] end
            end
        end
        local token="actor:pack"
        state.q[token]=1
        local ready="pot:ration"
        local job={kind="cook",pot=cook.pot}
        tree:Add(Rule.New("cook/"..cook.pot.GUID,cook.pot.prefab,"COOK",{consume=use,
            requires={[token]=1},seconds=cook.seconds,once=ready,produce={[ready]=1},
            verify="lasting ration cooked"}),job)
        tree:Add(Rule.New("harvest/"..cook.pot.GUID,cook.pot.prefab,"HARVEST",{
            consume={[ready]=1,[token]=1},seconds=1,produce={["transit:rations"]=cook.gain},
            verify="net hunger gain in pack"}),job)
        maximum=math.max(maximum,cook.gain)
    end
    T.Stacks(state,s.world,tree.rules)
    local chosen,report=Proposal.Solve(h,s,"provisions",tree)
    if not chosen and (report.status=="unavailable" or report.status=="limited") and maximum<need then
        -- A partial pantry can still cover part of the trip. Reassess the
        -- remaining deficit after a real transfer before cooking anything.
        tree.goal["transit:rations"]=maximum
        chosen,report=Proposal.Solve(h,s,"provisions_partial",tree)
    end
    if chosen then h.proposal=report end
    return chosen,report.status
end
return Provisions
