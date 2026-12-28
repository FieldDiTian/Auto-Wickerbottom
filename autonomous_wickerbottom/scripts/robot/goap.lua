-- Incremental uniform-cost search. No action callbacks run here.
local T=require("robot/transition")
local Estimates=require("robot/estimates")
local Search={checks=192,expansions=32,limit=2048}
local function less(a,b)
    local x,y=a.bound or a.cost,b.bound or b.cost
    return x<y or x==y and a.serial<b.serial
end
local function push(heap,n)
    local i=#heap+1
    while i>1 do
        local p=math.floor(i/2)
        if not less(n,heap[p]) then break end
        heap[i],i=heap[p],p
    end
    heap[i]=n
end
local function pop(heap)
    local first,last=heap[1],table.remove(heap)
    if #heap>0 then
        local i=1
        while 2*i<=#heap do
            local j=i*2
            if j<#heap and less(heap[j+1],heap[j]) then j=j+1 end
            if not less(heap[j],last) then break end
            heap[i],i=heap[j],j
        end
        heap[i]=last
    end
    return first
end
local function dump(map)
    local parts={}
    for k,v in pairs(map or {}) do
        if v~=0 then parts[#parts+1]=k.."="..tostring(v) end
    end
    table.sort(parts)
    return table.concat(parts,",")
end
local function identity(s)
    return table.concat({dump(s.q),dump(s.expires),dump(s.busy),s.phase or "",tostring(s.free),
        dump(s.room),dump(s.occupied)},"|")
end
-- Under time windows a later arrival may be necessary, even for equal stock.
local function admit(search,n)
    local s=n.state
    local key=identity(s)
    if next(s.busy) or search.window then key=key.."@"..s.time end
    local list=search.seen[key] or {}
    for _,other in ipairs(list) do
        if other.cost<=n.cost and other.state.time<=s.time then return false end
    end
    for i=#list,1,-1 do
        local other=list[i]
        if n.cost<=other.cost and s.time<=other.state.time then other.stale=true;table.remove(list,i) end
    end
    list[#list+1]=n
    search.seen[key]=list
    push(search.open,n)
    return true
end

-- A domain may compare alternative sites before expanding their identical
-- delivery suffix. Keep every trade-off. Only compare sites with the same
-- bill, output, slot requirement and tool source.
function Search.Frontier(rows)
    local kept={}
    local function dominates(a,b)
        return a.cost<=b.cost and a.seconds<=b.seconds and (a.hits or 0)<=(b.hits or 0)
            and (a.cost<b.cost or a.seconds<b.seconds or (a.hits or 0)<(b.hits or 0) or a.id<=b.id)
    end
    for _,v in ipairs(rows) do
        local discard=false
        for i=#kept,1,-1 do
            local u=kept[i]
            if v.group==u.group then
                if dominates(u,v) then discard=true;break end
                if dominates(v,u) then table.remove(kept,i) end
            end
        end
        if not discard then kept[#kept+1]=v end
    end
    table.sort(kept,function(a,b)return a.id<b.id end)
    return kept
end

function Search.New(tree,model)
    local rules=tree:Expand()
    local search={open={},seen={},serial=1,expanded=0,goal=tree.goal,rules=rules,
        costs={},unknown=tree.observe}
    -- A route consumes an exclusive token. Check only the successors
    -- reachable from that token when no other method can produce one.
    local branches={}
    for i,r in ipairs(rules) do
        if branches and r.routeFrom then
            local list=branches[r.routeFrom] or {}
            list[#list+1]=i
            branches[r.routeFrom]=list
        else branches=nil end
        if r.daylight then search.window=true end
        local cost=r.estimate and Estimates.Cost(model,r.estimate,r.seconds,r.point) or r.seconds
        search.costs[i]=math.max(0,cost)+math.max(0,r.penalty or 0)+(r.routeCost or 0)
    end
    search.branches=branches
    if branches then
        -- Exclusive HTN routes have a fixed suffix. Its exact remaining
        -- cost is an admissible bound. Still apply every transition in
        -- order, including slots, expiration, deadlines and reservations.
        local tails={}
        for _,first in ipairs(branches["actor:route"] or {}) do
            local chain,index={},first
            while index do
                chain[#chain+1]=index
                local group=branches[rules[index].routeTo]
                if group and #group~=1 then chain={};break end
                index=group and group[1]
            end
            local cost=0
            for j=#chain,1,-1 do
                tails[chain[j]]=cost
                cost=cost+search.costs[chain[j]]
            end
        end
        search.tails=tails
    end
    admit(search,{state=tree.state,cost=0,serial=1})
    return search
end
local function result(search,status,n)
    local path={}
    local cost=n and n.cost
    while n and n.rule do
        table.insert(path,1,n.rule.id)
        n=n.parent
    end
    return {status=status,path=path,cost=cost,expanded=search.expanded,observe=search.unknown}
end
function Search.Resume(search,checks,expansions)
    checks,expansions=checks or Search.checks,expansions or Search.expansions
    while checks>0 and expansions>0 do
        local n=search.node
        if not n then
            n=pop(search.open)
            while n and n.stale do n=pop(search.open) end
            if search.best and (not n or not less(n,search.best)) then return result(search,"found",search.best) end
            if not n then return result(search,search.unknown and "unknown" or "unavailable") end
            if T.Meets(n.state,search.goal) then return result(search,n.parent and "found" or "achieved",n) end
            search.node,search.index=n,1
            search.expanded=search.expanded+1
        end
        local i=search.index
        if search.branches then
            local nextRules=search.branches[n.rule and n.rule.routeTo or "actor:route"]
            i=nextRules and nextRules[i]
        end
        local r=search.rules[i]
        if not r then
            search.node=nil
            expansions=expansions-1
        else
            search.index=search.index+1
            checks=checks-1
            local candidate=n.cost+search.costs[i]
            local child=(not search.best or candidate<search.best.cost) and T.Apply(n.state,r)
            if child then
                local nextNode={state=child,cost=n.cost+search.costs[i],parent=n,rule=r,serial=search.serial+1}
                if search.tails and search.tails[i] then nextNode.bound=candidate+search.tails[i] end
                if T.Meets(child,search.goal) then
                    search.best=nextNode
                    search.serial=search.serial+1
                elseif admit(search,nextNode) then
                    search.serial=search.serial+1
                    if search.serial>=Search.limit then
                        local capped=result(search,"budget")
                        capped.capped=true
                        return capped
                    end
                end
            end
        end
    end
    return result(search,"budget")
end
-- A resumed search never supplies live subjects. Bind the winning ID against
-- this frame's method set, and invalidate on relevant observation changes.
function Search.Signature(tree)
    local state=tree.state
    -- Deadlines and vitals drift each frame. Bucket only the cache key.
    -- A resumed result must replay against the exact current snapshot.
    local timed=state.exposed
    for _,r in ipairs(tree.rules) do if r.daylight then timed=true;break end end
    local function window(t) return t and math.floor(t/5+.0001) or "-" end
    local q,expiry={},{}
    for k,v in pairs(state.q) do q[k]=k:match("^actor:") and math.floor(v) or v end
    for k,v in pairs(state.expires) do expiry[k]=window(v) end
    local parts={tree.origin.source,tostring(tree.origin.reason or ""),tostring(tree.origin.order),
        tostring(tree.origin.quantity),dump(q),dump(expiry),dump(state.busy),state.phase or "",tostring(state.free),
        dump(state.room),dump(state.capacity),dump(state.occupied),dump(state.unknown),dump(tree.claims),
        dump(tree.goal),tostring(tree.observe),window(timed and state.untilDark),window(timed and state.night),window(state.exposed and state.light),
        tostring(state.day),tostring(state.exposed),tostring(state.burn and math.floor(state.burn*1000))}
    local ids={}
    for _,r in ipairs(tree.rules) do
        ids[#ids+1]=table.concat({r.id,dump(r.origin),dump(r.consume),dump(r.produce),dump(r.requires),dump(r.reuse),
            r.certainty,r.seconds,r.routeCost or 0,r.penalty or 0,r.estimate or "",r.action,r.slots or 0,r.release or 0,r.busy or 0,r.life or 0,r.once or "",r.moveFrom or "",dump(r.transfers),tostring(r.daylight)},":")
    end
    table.sort(ids)
    return table.concat(parts,";").."#"..table.concat(ids,";")
end
Search.WIDE,Search.STANDS={supply=4},20
Search.lastFound=setmetatable({},{__mode="k"})
function Search.Plan(cache,key,tree,model)
    local signature=Search.Signature(tree).."@"..tostring(model and model.enabled)
    -- A changed learned failure rate can change the optimum even when all
    -- physical facts, rule identifiers and the task name are unchanged.
    if model and model.enabled then
        local costs={}
        for _,r in ipairs(tree.rules) do
            if r.estimate then
                -- Only the continuous decay of the hazard map is rounded.
                -- A new duration or failure sample invalidates immediately.
                local seconds,risk,hazard=Estimates.Predict(model,r.estimate,r.seconds,r.point)
                costs[r.id]=table.concat({seconds,risk,math.floor(hazard*100+.5)},"/")
            end
        end
        signature=signature.."@"..dump(costs)
    end
    local pending=cache[key]
    if not pending or pending.signature~=signature then
        pending={signature=signature,search=Search.New(tree,model)}
    end
    local wide=Search.WIDE[key] or 1
    local plan=Search.Resume(pending.search,Search.checks*wide,Search.expansions*wide)
    if plan.status=="found" and cache[key]==pending then
        local state=tree.state
        for _,id in ipairs(plan.path) do
            state=T.Apply(state,tree.byID[id])
            if not state then
                cache[key]=nil
                return {status="budget",path={},expanded=plan.expanded,recheck=true}
            end
        end
    end
    cache[key]=plan.status=="budget" and not plan.capped and pending or nil
    -- Every step she takes changes the distances and starts the search over.
    -- Walking about at her other work she never had a road to the wood for two
    -- frames together, and the chore was passed over all day (SV1). The last
    -- answer stands for a while if it still leads to the goal from here.
    if Search.WIDE[key] and GetTime then
        local last=Search.lastFound[cache]
        if not last then last={};Search.lastFound[cache]=last end
        if plan.status=="found" then last[key]={path=plan.path,at=GetTime()}
        elseif plan.status=="budget" and not plan.capped and last[key] and GetTime()-last[key].at<Search.STANDS then
            local state,cost=tree.state,0
            for _,id in ipairs(last[key].path) do
                local rule=tree.byID[id]
                state=rule and T.Apply(state,rule)
                if not state then break end
                cost=cost+rule.seconds
            end
            if state and T.Meets(state,tree.goal) then
                plan={status="found",path=last[key].path,cost=cost,expanded=plan.expanded}
            end
        end
    end
    return plan,tree.steps[plan.path[1]],tree.byID[plan.path[1]]
end
return Search
