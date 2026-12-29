-- Search across the whole ordered round. A stove and every ingredient
-- are consumed once in the prediction. The live kitchen owns receipts.
local HTN=require("robot/htn")
local T=require("robot/transition")
local World=require("robot/world")
local Rule=require("robot/rule")
local Proposal=require("robot/proposal")
local Menu={width=48}

local function signature(node)
    local ids={}
    for k,n in pairs(node.left) do if n>0 then ids[#ids+1]=k.."="..n end end
    for _,p in ipairs(node.free) do ids[#ids+1]="@"..p.GUID end
    table.sort(ids)
    return node.next.."|"..table.concat(ids,",")
end
local function better(a,b)
    if #a.pots~=#b.pots then return #a.pots>#b.pots end
    if a.cost~=b.cost then return a.cost<b.cost end
    if a.firstCost~=b.firstCost then return a.firstCost<b.firstCost end
    return a.id<b.id
end

-- Keep distinct remaining bills, including dearer first dishes. The width
-- bounds the number of partial rounds, never the first eight recipes.
local function extend(node,i,pot,c,request,skipped,solver,price)
    local left=solver.Copy(node.left)
    local held=solver.Copy(node.held)
    local fetch={}
    for k,n in pairs(c.need) do
        if (left[k] or 0)<n then return end
        left[k]=left[k]-n
        local gap=n-(held[k] or 0)
        if gap>0 then fetch[k]=gap end
        held[k]=math.max(0,-gap)
    end
    local b={pot=pot,guid=pot.GUID,batch=c.names,need=c.need,outcomes=c.outcomes,
        request=request,fetch=fetch,skipped=skipped,price=c.price or 0,seconds=price.seconds}
    local pots,free=solver.Copy(node.pots),{}
    pots[#pots+1]=b
    for _,p in ipairs(node.free) do if p~=pot then free[#free+1]=p end end
    local id=node.id.."/"..pot.GUID.."="..table.concat(c.names,",")
    local cost=node.cost+price.cost+b.price*.1+skipped*100+(next(fetch) and 2 or 0)
    return {left=left,held=held,pots=pots,free=free,cost=cost,id=id,next=i,
        firstCost=node.firstCost or cost}
end

local function route(tree,node,n,branch)
    local edges={}
    for i,b in ipairs(node.pots) do
        local id=b.guid.."/"..table.concat(b.batch,",").."/"..branch.."/"..i
        local take,receive,bill,transfers={},{},{},{}
        for k,a in pairs(b.fetch) do
            local bag,store="bag:"..k,"store:"..k
            take[store],receive[bag],transfers[bag]=a,a,store
        end
        if next(take) then
            edges[#edges+1]={rule=Rule.New("supply/"..id,"ingredients","FETCH",{
                seconds=2,consume=take,produce=receive,transfers=transfers,
                verify="reserved quantities withdrawn"}),step={round=node}}
        end
        for k,a in pairs(b.need) do bill["bag:"..k]=a end
        bill["facility:"..b.guid]=1
        edges[#edges+1]={rule=Rule.New("batch/"..id,b.pot.prefab,"COOK",{
            seconds=b.seconds,consume=bill,penalty=math.floor(b.price*10+.5)/100+b.skipped*100
                +(i==1 and math.floor(node.firstCost*10+.5)/10000 or 0)+(i==#node.pots and 1000*(n-i) or 0),
            produce=i==#node.pots and tree.goal or {},verify="pot receipt and actual product"}),
            step={round=node,pot=b.pot}}
    end
    tree:Route("round/"..branch,edges)
end

function Menu.Round(solver,rows,available,pots,requests,h,origin,limit)
    h=h or {}
    local s=h.context and h.context.world and h.context or {world=World.New("local",GetTime(),{}),speed=1}
    local left,held,facts,prices=solver.Copy(available),{},{},{}
    origin=origin or h.origin or {source="local",reason="menu",exit="round allocated"}
    for id,row in pairs(rows) do
        held[id]=row.carried or 0
        if s==h.context then
            local bag,store,bs,ss=World.Spendable(s.world,id,GetTime(),h)
            if bs=="expired" or ss=="expired" then return nil,"pending" end
            left[id]=math.min(left[id] or 0,bag+store)
            held[id]=math.min(held[id],bag)
        end
        local n=math.min(held[id],left[id] or 0)
        facts["store:"..id],facts["bag:"..id]=(left[id] or 0)-n,n
    end
    for _,p in ipairs(pots) do
        facts["facility:"..p.GUID]=1
        local seconds=1+(h.actor and math.sqrt(h.actor:GetDistanceSqToInst(p)) or 0)/math.max(1,s.speed)
        prices[p]={seconds=seconds,cost=Proposal.Cost(s,"COOK",p.prefab,seconds,p.GetPosition and p:GetPosition())}
    end
    local function empty() return {pots={},total={}},nil,left end
    if #requests==0 or #pots==0 then return empty() end
    local count=math.min(limit or #pots,#pots)
    local frontier={{free=pots,held=held,left=left,next=1,pots={},cost=0,id=""}}
    local finished,cache={},{}
    for depth=1,count do
        local children,seen={},{}
        local gap
        for _,node in ipairs(frontier) do
            local added=false
            for offset=0,#requests-1 do
                local index=(node.next-1+offset)%#requests+1
                local request=requests[index]
                for _,p in ipairs(node.free) do
                    local key=index.."/"..p.prefab
                    if not cache[key] then
                        local opts,status=solver.Options(rows,left,p.prefab,request)
                        if status then return nil,status end
                        cache[key]=opts
                    end
                    for _,c in ipairs(cache[key]) do
                        local child=extend(node,index%#requests+1,p,c,request,offset,solver,prices[p])
                        if child then
                            added=true
                            local k=signature(child).."/"..child.pots[1].guid.."/"..table.concat(child.pots[1].batch,",")
                            if count==1 and request.preferFit then
                                child.gap=require("robot/kitchen").PackGap(s.world,child.pots[1].fetch)
                                gap=math.min(gap or math.huge,child.gap)
                            end
                            if not seen[k] or better(child,seen[k]) then seen[k]=child end
                        end
                    end
                end
                if added then break end -- preserve the player's menu order
            end
            if not added and #node.pots>0 then finished[#finished+1]=node end
        end
        for _,child in pairs(seen) do
            if not child.gap or child.gap==gap then children[#children+1]=child end
        end
        table.sort(children,better)
        frontier={}
        -- Equivalent permutations must not crowd out a different initial
        -- pot or bill. Keep one best continuation per first decision first.
        local distinct,rest={},{}
        for _,child in ipairs(children) do
            if #frontier==Menu.width then break end
            local first=child.pots[1]
            local id=first.guid.."/"..table.concat(first.batch,",")
            if not distinct[id] then
                distinct[id]=true
                frontier[#frontier+1]=child
            else rest[#rest+1]=child end
        end
        for i=1,math.min(Menu.width-#frontier,#rest) do frontier[#frontier+1]=rest[i] end
        if #frontier==0 then break end
    end
    for _,node in ipairs(frontier) do finished[#finished+1]=node end
    if #finished==0 then return empty() end
    table.sort(finished,better)
    local tree=HTN.New(origin,T.Project(s.world,s,facts),{["flag:assigned"]=1},s.world.reserved)
    for i=1,math.min(Menu.width,#finished) do route(tree,finished[i],count,i) end
    local result,report=Proposal.Solve(h,s,"menu/"..origin.reason.."/1/1",tree)
    if not result then return nil,report.status=="budget" and "pending" or report.status end
    local node=result.round
    local plan={pots=node.pots,total={}}
    for _,b in ipairs(plan.pots) do
        for k,a in pairs(b.need) do plan.total[k]=(plan.total[k] or 0)+a end
    end
    return plan,nil,node.left
end
return Menu
