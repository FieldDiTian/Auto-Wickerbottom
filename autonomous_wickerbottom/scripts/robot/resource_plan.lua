-- Ordered, bounded bills. The caller resolves alternatives before expansion.
-- Only the current bill opens a job. Later bills justify nearby pickups.
local Plan={HORIZON=3}
local function add(t,k,n)
    if n>0 then t[k]=(t[k] or 0)+n end
end
local function take(t,k,n)
    local used=math.min(n,math.max(0,t[k] or 0))
    t[k]=(t[k] or 0)-used
    return used
end
local function copy(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end

-- Existing intermediates are real claims. Output left over from an
-- earlier batch is virtual credit only, never a new physical unit.
function Plan.Expand(jobs,available,recipeOf,intermediate,limit)
    local result={bills={},due={},total={},errors={}}
    local stock,credit,seen,branches=copy(available or {}),{},{},{}
    local floors,immediate={},{}
    for _,job in ipairs(jobs) do
        if #result.bills>=(limit or Plan.HORIZON) then break end
        if not seen[job.id] and not job.cancelled and not (job.branch and branches[job.branch]) then
            local held,extra,path=copy(stock),copy(credit),{}
            local bill={id=job.id,name=job.name,source=job.source,deadline=job.deadline,
                forecast=job.forecast,needs={},reuse={}}
            local function expand(name,units)
                if path[name] then return nil,"recipe_cycle:"..name end
                local recipe=recipeOf(name)
                local output=recipe and (recipe.numtogive or 1)
                if not output or output<=0 then return nil,"missing_recipe:"..name end
                local runs=math.ceil(units/output)
                path[name]=true
                for _,ing in ipairs(recipe.ingredients or {}) do
                    local k=ing.type
                    local n=ing.amount*runs
                    if ing.amount<=0 then
                        bill.reuse[k]=1
                    elseif intermediate[k] then
                        n=n-take(extra,k,n)
                        local used=take(held,k,n)
                        add(bill.needs,k,used)
                        if n>used then
                            local ok,reason=expand(k,n-used)
                            if not ok then return nil,reason end
                        end
                    else
                        add(bill.needs,k,n)
                    end
                end
                path[name]=nil
                add(extra,name,output*runs-units)
                return true
            end
            local ok,why=expand(job.name,job.quantity or 1)
            if not ok then
                result.errors[job.id]=why
            else
                stock,credit=held,extra
                seen[job.id]=true
                if job.branch then branches[job.branch]=true end
                result.bills[#result.bills+1]=bill
                for k,n in pairs(bill.reuse) do
                    floors[k]=math.max(floors[k] or 0,n)
                    if not bill.forecast then immediate[k]=math.max(immediate[k] or 0,n) end
                end
                for k,n in pairs(bill.needs) do
                    add(result.total,k,n)
                    if not bill.forecast then add(result.due,k,n) end
                end
            end
        end
    end
    for k,n in pairs(floors) do result.total[k]=math.max(result.total[k] or 0,n) end
    for k,n in pairs(immediate) do result.due[k]=math.max(result.due[k] or 0,n) end
    return result
end

function Plan.Opportunity(plan,name,count)
    if not plan then return 0 end
    local due=plan.due[name] or 0
    local total=plan.total[name] or 0
    return math.max(0,total-math.max(due,count or 0))
end

-- Price a bounded sample of actual work. A finish supplies all its
-- guaranteed products together. Unseen sources contribute only a rough
-- fallback, never a receipt or a permission to travel.
function Plan.Workload(missing,sites)
    local left,used=copy(missing),{}
    local hits=0
    for _=1,#sites do
        local best,score
        for i,site in ipairs(sites) do
            if not used[i] and site.hits>0 then
                local gain=0
                for k,n in pairs(site.outputs) do
                    gain=gain+math.min(n,math.max(0,left[k] or 0))
                end
                local value=gain/site.hits
                if gain>0 and (not best or value>score) then best,score=i,value end
            end
        end
        if not best then break end
        local site=sites[best]
        used[best]=true
        hits=hits+site.hits
        for k,n in pairs(site.outputs) do take(left,k,n) end
    end
    local unknown=0
    for _,n in pairs(left) do unknown=math.max(unknown,n) end
    return hits+unknown,unknown
end

-- Count only tools beyond the player's floor. Until the worker has
-- chosen a specific item, budget the least durable available subset.
function Plan.Capacity(groups,keep)
    local uses=0
    for name,items in pairs(groups) do
        table.sort(items)
        for i=1,#items-(keep(name) or 0) do uses=uses+items[i] end
    end
    return uses
end

-- Lost capabilities come before replacements. A site that can be
-- completed today wins a tie over a recipe with missing ingredients.
function Plan.ToolOrder(rows,stock)
    for _,r in ipairs(rows) do
        local gap=0
        for k,n in pairs(r.needs) do gap=gap+math.max(0,n-math.max(0,stock[k] or 0)) end
        r.missing=gap
    end
    table.sort(rows,function(a,b)
        if (a.uses==0)~=(b.uses==0) then return a.uses==0 end
        if a.deadline~=b.deadline then return (a.deadline or math.huge)<(b.deadline or math.huge) end
        if a.missing~=b.missing then return a.missing<b.missing end
        if a.uses/a.work~=b.uses/b.work then return a.uses/a.work<b.uses/b.work end
        if a.work~=b.work then return a.work>b.work end
        return a.id<b.id
    end)
end

-- Requests are ordered by the existing arbiter. Forecasts have no
-- spending rights. A new observation replaces the complete allocation.
function Plan.Allocate(rows,stock)
    local free=copy(stock)
    local claims={byID={},held={},free=free}
    for _,row in ipairs(rows) do
        if not row.forecast and not row.cancelled and not claims.byID[row.id] then
            local claim={name=row.name,id=row.id,source=row.source,units={},short={},hard=row.hard}
            claims.byID[row.id]=claim
            for k,n in pairs(row.needs) do
                local assigned=take(free,k,n)
                add(claim.units,k,assigned)
                add(claim.short,k,n-assigned)
                add(claims.held,k,assigned)
            end
        end
    end
    return claims
end

function Plan.Protected(claims,id,k)
    if not claims then return 0 end
    local self=id and claims.byID[id]
    return (claims.held[k] or 0)-(self and self.units[k] or 0)
end

-- Marginal benefit in travel seconds. A forecast is never an independent
-- reason to mine, leave a safe route or spend the last empty slot.
function Plan.Pickup(plan,name,count,distance,speed,slots,stackRoom,lot)
    lot=lot or {}
    if not plan or distance>8 or slots and slots<=1 and not stackRoom
        or lot.heavy or lot.unsafe or lot.urgent then return end
    local n=math.min(Plan.Opportunity(plan,name,count),lot.units or math.huge)
    if n<=0 then return end
    local travel=2*distance/math.max(1,speed)
    local seconds=1+travel
    if lot.window and seconds>=lot.window then return end
    local returnTime=math.max(0,lot.returnTime or 0)
    if lot.life and lot.life<=seconds+returnTime then return end
    local freshness=math.min(1,math.max(0,lot.freshness or 1))
    local saved=math.min(12,2+2*math.sqrt(n)+returnTime+(lot.replacement and 2 or 0))
    local net=saved*freshness-seconds-(stackRoom and 0 or 1)
    if net>0 then return n,net end
end

-- Floors already requested by an active consumer are opportunities only.
-- They do not add another recipe or authorize a trip.
function Plan.Floor(plan,targets)
    for k,n in pairs(targets or {}) do
        if type(n)=="number" and n>0 then plan.total[k]=math.max(n,plan.total[k] or 0) end
    end
end

-- Bind a native debit to the task run and the current session's token.
-- The machine alone owns the pending row. No session token is serialized.
function Plan.Commit(machine,token,bill,plan)
    local pending,current=machine.pending,machine.current
    if not bill or not current or not current.run or not pending or pending.token~=token or pending.debit then return end
    if bill.worker and bill.worker~=current.id then return end
    local row={id="pending/"..current.run.."/"..token,token=token,run=current.run,
        source=current.id,name=bill.product,needs=copy(bill.cost),hard=true,owner=bill.owner}
    pending.debit=row
    if plan then
        plan.pending=row
        plan.claims=Plan.Assign(plan.requests,plan.available,row)
    end
    return row
end

function Plan.Pending(machine)
    local p=machine and machine.pending
    local row=p and p.debit
    if row and machine.current and row.token==p.token and row.run==machine.current.run and row.source==machine.current.id then return row end
end

function Plan.Owner(plan,product,worker)
    local id
    for _,row in pairs(plan.tools) do
        if row.name==product then id=row.id end
    end
    if not id then
        for _,b in ipairs(plan.bills) do
            if not b.forecast and not b.suspended and b.name==product and (not worker or b.source==worker) then id=b.id;break end
        end
    end
    return id
end

-- A pending debit replaces the matching portion of the recipe's soft
-- claim. Competing tasks cannot charge the same units. Failed, cancelled
-- and reloaded operations have no pending token on the next observation.
function Plan.Assign(rows,stock,pending)
    if not pending then return Plan.Allocate(rows,stock) end
    local ordered={pending}
    for _,row in ipairs(rows) do
        if row.id==pending.owner then
            local rest=copy(row)
            rest.needs=copy(row.needs)
            for k,n in pairs(pending.needs) do take(rest.needs,k,n) end
            ordered[#ordered+1]=rest
        else
            ordered[#ordered+1]=row
        end
    end
    return Plan.Allocate(ordered,stock)
end

-- A confirmation or cancellation may occur between observation and the
-- next dispatch in the same tick. Never lend an old token to a new worker.
function Plan.Release(plan,ticket)
    if not plan or not ticket or plan.pending~=ticket then return false end
    plan.pending=nil
    plan.claims=Plan.Allocate(plan.requests,plan.available)
    return true
end

function Plan.ProtectedFor(plan,product,ticket,override,worker)
    local claims=plan.claims
    local id=Plan.Owner(plan,product,worker)
    local pending=plan.pending
    local keep={}
    for k in pairs(claims.held) do
        local hard=pending and claims.byID[pending.id]
        local locked=hard and hard.units[k] or 0
        keep[k]=override and locked or Plan.Protected(claims,id,k)
        if pending and ticket==pending and product==pending.name and (not worker or worker==pending.source) then keep[k]=math.max(0,keep[k]-locked) end
    end
    return keep
end

return Plan
