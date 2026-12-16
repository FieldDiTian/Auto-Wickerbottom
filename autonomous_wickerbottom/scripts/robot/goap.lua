-- Incremental uniform-cost search. No action callbacks run here.
local T=require("robot/transition")
local Estimates=require("robot/estimates")
local Search={checks=192,expansions=32,limit=2048}
local function less(a,b)
    return a.cost<b.cost or a.cost==b.cost and a.serial<b.serial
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
    return table.concat({dump(s.q),dump(s.expires),dump(s.busy),s.phase or "",tostring(s.free)},"|")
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

function Search.New(tree,model)
    local rules=tree:Expand()
    local search={open={},seen={},serial=1,expanded=0,goal=tree.goal,rules=rules,
        costs={},unknown=tree.observe}
    for i,r in ipairs(rules) do
        if r.daylight then search.window=true end
        local cost=r.estimate and Estimates.Cost(model,r.estimate,r.seconds,r.point) or r.seconds
        search.costs[i]=math.max(0,cost)+math.max(0,r.penalty or 0)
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
            if not n then return result(search,search.unknown and "unknown" or "unavailable") end
            if T.Meets(n.state,search.goal) then return result(search,n.parent and "found" or "achieved",n) end
            search.node,search.index=n,1
            search.expanded=search.expanded+1
        end
        local r=search.rules[search.index]
        if not r then
            search.node=nil
            expansions=expansions-1
        else
            local i=search.index
            search.index=i+1
            checks=checks-1
            local child=T.Apply(n.state,r)
            if child then
                local nextNode={state=child,cost=n.cost+search.costs[i],parent=n,rule=r,serial=search.serial+1}
                if admit(search,nextNode) then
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
    local parts={tree.origin.source,tostring(tree.origin.reason or ""),tostring(tree.origin.order),identity(tree.state),
        dump(tree.goal),tostring(tree.observe),tostring(tree.state.untilDark),tostring(tree.state.night)}
    local ids={}
    for _,r in ipairs(tree.rules) do
        ids[#ids+1]=table.concat({r.id,dump(r.consume),dump(r.produce),dump(r.requires),dump(r.reuse),
            r.certainty,r.seconds,r.penalty or 0,r.estimate or "",r.action,r.slots or 0,r.release or 0,r.busy or 0,r.life or 0,r.once or ""},":")
    end
    table.sort(ids)
    return table.concat(parts,";").."#"..table.concat(ids,";")
end
function Search.Plan(cache,key,tree,model)
    local signature=Search.Signature(tree).."@"..tostring(model and model.enabled)
    local pending=cache[key]
    if not pending or pending.signature~=signature then
        pending={signature=signature,search=Search.New(tree,model)}
    end
    local plan=Search.Resume(pending.search)
    cache[key]=plan.status=="budget" and not plan.capped and pending or nil
    return plan,tree.steps[plan.path[1]],tree.byID[plan.path[1]]
end
return Search
