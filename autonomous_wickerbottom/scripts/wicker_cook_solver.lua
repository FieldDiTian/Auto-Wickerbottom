local Spend=require("robot/resource_spend")
local Ingredients=require("wicker_ingredients")
-- Choosing four ingredients.
--
-- Every usable ingredient kind gets one price (wicker_ingredient_price). Kinds
-- are sorted from cheap to dear and four-ingredient sets are visited in order
-- of total price, so the first set that makes an acceptable dish is the
-- cheapest way to make it. The game's recipe tests decide what a set makes
-- (wicker_recipe_oracle), and their answers are remembered, so planning again
-- after the pantry changes costs little more than walking the same sets.
local Oracle=require("wicker_recipe_oracle")
local Price=require("wicker_ingredient_price")
local Solver={}

Solver.BUDGET=300 -- new recipe evaluations per frame, shared by every search
Solver.VISITS=8000 -- sets visited before a dish counts as not makeable

-- Answers already remembered cost only a table lookup and are not counted.
-- charge() takes one unit of this frame's budget, or returns false.
local frame,spent=nil,0
local function charge()
    local now=GetTime()
    if now~=frame then frame,spent=now,0 end
    if spent>=Solver.BUDGET then return false end
    spent=spent+1
    return true
end
local function exhausted()
    return GetTime()==frame and spent>=Solver.BUDGET
end

local function size(item)
    return item.components.stackable and item.components.stackable:StackSize() or 1
end

local function fresh(item)
    local p=item.components.perishable
    return p and p:GetPercent() or 1
end
Solver.Fresh=fresh

-- Ingredients she may cook with at this home: her pack and the home
-- containers she can open. Seeds kept for replanting, locked slots and food
-- that would rot on the way stay out. keep[name] units are set aside on top
-- of the household reserve; skip(item) excludes single stacks (travel cargo).
function Solver.Pantry(house,keep,skip)
    local rows={}
    house:eachStock(function(item,carried)
        if not Ingredients.Eligible(house,item,carried,skip) then return end
        local row=rows[item.prefab]
        if not row then row={name=item.prefab,count=0,sample=item};rows[item.prefab]=row end
        row.count=row.count+size(item)
        if carried then row.carried=(row.carried or 0)+size(item) end
        local f=fresh(item)
        if not row.fresh or f<row.fresh then row.fresh,row.sample=f,item end
    end,true)
    local left={}
    for name,row in pairs(rows) do
        -- The household reserve counts every unit she can see, usable or not.
        local reserve=Spend.Hold(house,name)+(keep and keep[name] or 0)
        left[name]=math.max(0,row.count-reserve)
    end
    return rows,left
end

-- Kinds still available, cheapest first, priced against what is left.
function Solver.Kinds(rows,left)
    local kinds={}
    for name,row in pairs(rows) do
        local n=left[name] or 0
        if n>0 then
            kinds[#kinds+1]={name=name,available=math.min(4,n),price=Price.Unit(row.sample,row.fresh,n,row.worth)}
        end
    end
    table.sort(kinds,function(a,b)
        if a.price~=b.price then return a.price<b.price end
        return a.name<b.name
    end)
    return kinds
end

-- Binary heap on total price.
local function push(heap,node)
    local i=#heap+1
    while i>1 do
        local parent=math.floor(i/2)
        if heap[parent].cost<=node.cost then break end
        heap[i],i=heap[parent],parent
    end
    heap[i]=node
end

local function pop(heap)
    local root,last=heap[1],table.remove(heap)
    if #heap>0 then
        local i=1
        while i*2<=#heap do
            local child=i*2
            if heap[child+1] and heap[child+1].cost<heap[child].cost then child=child+1 end
            if heap[child].cost>=last.cost then break end
            heap[i],i=heap[child],child
        end
        heap[i]=last
    end
    return root
end

-- The cheapest batch for one cooker that accept(outcomes,names,cost) takes.
-- opts.fixed: ingredients that must go in (already removed from kinds).
-- opts.waste: refuse a batch that costs more than Price.Limit of its dishes.
-- Returns names, cost, outcomes; or nil,"pending" when this frame's budget of
-- new evaluations ran out (call again next tick); or nil when none exists.
function Solver.Cheapest(kinds,cooker,accept,opts)
    opts=opts or {}
    local fixed=opts.fixed or {}
    local slots=4-#fixed
    -- nil,true when this frame's budget is spent before a new evaluation.
    local function test(names,cost)
        local outcomes=Oracle.Known(cooker,names)
        if not outcomes then
            if not charge() then return nil,true end
            outcomes=Oracle.Outcomes(cooker,names)
        end
        if #outcomes==0 then return nil end
        if opts.waste and cost>Price.Limit(outcomes) then return nil end
        if accept(outcomes,names,cost) then return outcomes end
        return nil
    end
    if slots<=0 then
        local names={fixed[1],fixed[2],fixed[3],fixed[4]}
        local outcomes,pending=test(names,0)
        if outcomes then return names,0,outcomes end
        if pending then return nil,"pending" end
        return nil
    end
    local T=#kinds
    if T==0 then return nil end
    local S=T+1
    local heap,seen={},{}
    local start={}
    for i=1,slots do start[i]=1 end
    push(heap,{idx=start,cost=kinds[1].price*slots})
    if exhausted() then return nil,"pending" end
    local visits=0
    local use={}
    while #heap>0 do
        local node=pop(heap)
        visits=visits+1
        if visits>Solver.VISITS or opts.ceiling and node.cost>opts.ceiling+1e-8 then return nil end
        local idx=node.idx
        for k in pairs(use) do use[k]=nil end
        local ok=true
        for i=1,slots do
            local n=(use[idx[i]] or 0)+1
            use[idx[i]]=n
            if n>kinds[idx[i]].available then ok=false;break end
        end
        if ok then
            local names={}
            for i,name in ipairs(fixed) do names[i]=name end
            for i=1,slots do names[#fixed+i]=kinds[idx[i]].name end
            local outcomes,pending=test(names,node.cost)
            if outcomes then return names,node.cost,outcomes end
            if pending then return nil,"pending" end
        end
        -- Successors keep the indices non-decreasing, so every multiset is
        -- reached once and total price never falls along an edge.
        for j=1,slots do
            local nextIndex=idx[j]+1
            if nextIndex<=T and (j==slots or nextIndex<=idx[j+1]) then
                local child={}
                local key=0
                for i=1,slots do
                    child[i]=i==j and nextIndex or idx[i]
                    key=key*S+child[i]
                end
                if not seen[key] then
                    seen[key]=true
                    push(heap,{idx=child,cost=node.cost-kinds[idx[j]].price+kinds[nextIndex].price})
                end
            end
        end
    end
    return nil
end

local function need(names)
    local n={}
    for _,name in ipairs(names) do n[name]=(n[name] or 0)+1 end
    return n
end
Solver.Need=need

local function enough(left,names)
    for name,n in pairs(need(names)) do
        if (left[name] or 0)<n then return false end
    end
    return true
end

local function take(left,names,sign)
    for _,name in ipairs(names) do left[name]=(left[name] or 0)-(sign or 1) end
end
Solver.Take=take

-- The cheapest batch for one request against what is left.
-- request = {dish=name or nil, accept=fn, pins=list or nil}
function Solver.Batch(rows,left,cooker,request)
    local pins=request.pins
    if pins then
        if not enough(left,pins) then return nil end
        take(left,pins)
    end
    local names,cost,outcomes=Solver.Cheapest(Solver.Kinds(rows,left),cooker,request.accept,
        {fixed=pins,waste=not pins})
    if pins then take(left,pins,-1) end
    return names,cost,outcomes
end

-- Private to one synchronous menu comparison and one projected pantry.
-- Only a fully traversed search supplies a list for other pots of the
-- same type. Each pot still checks its own travel, expiry and dish.
function Solver.MenuSearch(rows,left)
    local complete={}
    return function(cooker,request)
        if request.pins then return Solver.Batch(rows,left,cooker,request) end
        local list=complete[cooker]
        if list then
            if exhausted() then return nil,"pending" end
            for _,v in ipairs(list) do
                if request.accept(v.outcomes,v.names,v.cost) then
                    return Solver.Copy(v.names),v.cost,v.outcomes
                end
            end
            return nil
        end
        list={}
        local function visit(outcomes,names,cost)
            if request.accept(outcomes,names,cost) then return true end
            list[#list+1]={outcomes=outcomes,names=names,cost=cost}
            return false
        end
        local names,cost,outcomes=Solver.Batch(rows,left,cooker,{accept=visit})
        if not names and cost~="pending" then complete[cooker]=list end
        return names,cost,outcomes
    end
end

-- Enumerate legal bills up to the shared recipe visit budget. Each can
-- free different ingredients for the rest of the round.
function Solver.Options(rows,left,cooker,request,uniform)
    local work=Solver.Copy(left)
    local pins=request.pins
    if pins and not enough(work,pins) then return {} end
    if pins then take(work,pins) end
    local options,opts={},{fixed=pins,waste=not pins}
    local kinds=Solver.Kinds(rows,work)
    -- Only rank accepted pots by the value she can keep. Test waste at full
    -- price, then credit the raw hunger she cannot use before staling.
    local credit={}
    if request.surplus then
        for _,kind in ipairs(kinds) do
            credit[kind.name]=math.min(kind.price,request.surplus[kind.name] or 0)
        end
    end
    local function accept(outcomes,names,cost)
        if not request.accept(outcomes,names,cost) then return false end
        if request.surplus then
            for _,name in ipairs(names) do cost=math.max(0,cost-(credit[name] or 0)) end
        end
        options[#options+1]={names=names,price=cost,need=need(names),outcomes=outcomes}
        return uniform or pins and #pins==4
    end
    local _,status=Solver.Cheapest(kinds,cooker,accept,opts)
    if status=="pending" then return nil,status end
    return options
end

function Solver.Round(rows,left,pots,requests,h,origin,limit)
    return require("robot/menu").Round(Solver,rows,left,pots,requests,h,origin,limit)
end

function Solver.Copy(t)
    local c={}
    for k,v in pairs(t) do c[k]=v end
    return c
end

return Solver
