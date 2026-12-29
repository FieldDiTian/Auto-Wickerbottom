-- Reservations for direct consumers. Recipe expansion has its own owner
-- and bill. Moving stock between accessible containers is not spending.
local Account=require("robot/resource_account")
local Spend={}
local direct={DROP=true,USEITEMON=true,USEKLAUSSACKKEY=true,SADDLE=true,CONSTRUCT=true,EAT=true,COOK=true,HEAL=true,GIVE=true,BAIT=true,PLANTSOIL=true,
    FERTILIZE=true,SMOTHER=true,ADDFUEL=true,ADDWETFUEL=true,DEPLOY=true,DEPLOY_TILEARRIVE=true,
    ADVANCE_TREE_GROWTH=true,SEW=true,MURDER=true,REPAIR=true,REPAIR_LEAK=true}
local function priority(h)
    local source=h.origin and h.origin.source
    local s=h.context
    return source=="guide" or source=="mission" or source=="safety" or
        source=="survival" and s and (s.foodUrgent or s.hearthDeadline or s.requiredLight
            or s.requiredClimate or s.danger) or false
end
Spend.Priority=priority

-- Count each physical floor once. Only the validator of this exact
-- action can exclude its own debit. An unrelated observer sees it held.
function Spend.Hold(h,k,urgent)
    local floor=h:reserved(k)
    local plan=h.resourcePlanFacts
    if not plan or not plan.claims then return floor end
    local bill=h.validatingSpend
    local pending=plan.pending
    local hard=pending and plan.claims.byID[pending.id]
    local locked=hard and hard.units[k] or 0
    local own=bill and pending and pending==bill.ticket and bill.active()
    local override=urgent or own and bill.override or priority(h)
    local protected=override and locked or plan.claims.held[k] or 0
    return floor+math.max(0,protected-(own and locked or 0))
end

-- A tool needed as a future ingredient can still do useful work.
-- Preserve its final use. Never borrow a player reserve, pending debit,
-- or a tool with non-standard wear. Ready recipes retain their full claim.
function Spend.ToolBudget(h,item,stats)
    local key=item.prefab
    local keep=Spend.Hold(h,key)
    local plan=h.resourcePlanFacts
    if keep==0 or stats.special or not plan or not plan.claims or h:reserved(key)>0
        or plan.pending and (plan.pending.needs[key] or 0)>0 then return stats.remaining,keep end
    for _,claim in pairs(plan.claims.byID) do
        if not claim.hard and (claim.units[key] or 0)>0 and next(claim.short) then
            return math.max(0,stats.remaining-1),math.max(0,keep-1)
        end
    end
    return stats.remaining,keep
end

local function cost(a,v)
    local c=a.target and a.target.components
    -- The native site container is created only after StartConstruction.
    -- Reserve the entire stack until the next observation sees what moved.
    if (a.action.id=="CONSTRUCT" or a.action.id=="DROP" and a.options and a.options.wholestack)
        and v.components.stackable then
        return v.components.stackable:StackSize()
    end
    if a.action.id=="GIVE" and c and c.trader and c.trader.IsAcceptingStacks and c.trader:IsAcceptingStacks() then
        local stack=v.components.stackable
        local n=stack and stack:StackSize() or 1
        return c.inventory and math.min(n,c.inventory:CanAcceptCount(v)) or n
    end
    return 1
end

-- A proposed debit must pass the same physical-stock check as the
-- buffered action. In particular, a full pack needs the entire slot.
function Spend.Available(h,key,n,urgent)
    local hold=Spend.Hold(h,key,urgent)
    if hold<=0 then return true end
    local stock=Account.Live(h,nil,key)
    if (stock[key] or 0)<hold+n then return false,"reserved:"..key end
    return true
end

local function permits(h,a,bill)
    local v=a.invobject
    if not v or not v:IsValid() or v~=bill.item or v.prefab~=bill.key then return false,"item no longer available" end
    local ii=v.components.inventoryitem
    if not ii or ii.islockedinslot or ii:GetGrandOwner()~=h.actor then return false,"item no longer available" end
    local n=cost(a,v)
    if n<=0 or n~=bill.cost[bill.key] then return false,"allocation changed" end
    return Spend.Available(h,bill.key,n,bill.override)
end

function Spend.Prepare(h,a,task)
    local v=a.invobject
    local cage=a.action.id=="STORE" and a.target and a.target.components.occupiable
    if not (direct[a.action.id] or cage) or not v or not h.reserved or not v:IsValid() then return end
    local ii=v.components.inventoryitem
    -- Eating from the ground has no debit against home stock.
    if not ii or not ii.owner or ii:GetGrandOwner()~=h.actor then return end
    local k=v.prefab
    local fuel=a.action.id=="ADDFUEL" or a.action.id=="ADDWETFUEL"
    local fire=fuel and a.target and a.target.components.fueled
    local temp=fuel and h.actor.components.temperature
    local urgent=fuel and (fire and not TheWorld.state.isday and fire.GetPercent and fire:GetPercent()<.25
        or temp and temp.IsFreezing and (temp:IsFreezing() or h.rewarming and temp:GetCurrent()<12))
    local bill={item=v,key=k,product="native/"..a.action.id.."/"..k,worker=task.id,
        override=task.tier==5 or priority(h) or urgent,cost={[k]=cost(a,v)}}
    local ok,why=permits(h,a,bill)
    if not ok then return nil,why end
    return bill
end

-- Restore the caller's scope even when a modded native predicate throws.
function Spend.Validate(h,a,bill,native)
    if not bill.active() then return false,"allocation changed" end
    local previous=h.validatingSpend
    h.validatingSpend=bill
    local function check()
        local allowed,reason=permits(h,a,bill)
        if not allowed then return false,reason end
        return not native or native(a)
    end
    local ok,valid,why=pcall(check)
    h.validatingSpend=previous
    if not ok then error(valid,0) end
    return valid,why
end
-- A pot moves four items synchronously. Check the combined cost before
-- moving any unit, then protect the remaining stock before native COOK.
-- The cooker's partial-transfer receipt owns rollback on rejection.
function Spend.Batch(h,batch,placed,override)
    if not h then return true end
    local costs={}
    for _,name in ipairs(batch) do costs[name]=(costs[name] or 0)+1 end
    local raw
    for k,n in pairs(costs) do
        local keep=Spend.Hold(h,k,override)
        if keep>0 then
            raw=raw or Account.Live(h,function(v) return costs[v.prefab]~=nil end)
            if (raw[k] or 0)<keep+(placed and 0 or n) then return false end
        end
    end
    return true
end

-- Calls using an asynchronous container operation must validate the
-- current order again after the walk, outside the dispatch origin scope.
function Spend.Order(h,job)
    if not job or job.intent~="order" then return false end
    local o=h.playerOrder
    local resident=TheWorld.components.wicker_survivor
    return o and o.id==job.orderId and not o.cancel and resident and resident.playerOrder==o or false
end

return Spend
