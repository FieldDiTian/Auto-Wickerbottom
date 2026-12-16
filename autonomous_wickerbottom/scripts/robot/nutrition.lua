-- Project alternative pantry states from a live trader. The recipe solver
-- remains the authority for menu order, price and competing products.
local HTN=require("robot/htn")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Nutrition={}
function Nutrition.Tree(origin,state,claims,exchange,batches)
    local tree=HTN.New(origin,state,{["flag:fed"]=1},claims)
    if exchange then tree:Exchange(exchange.item.prefab,exchange) end
    for i,b in ipairs(batches) do
        local dish=b.product
        local key="cook/"..dish.."/"..i
        tree:Cook(dish,b.need,b.seconds,b,key)
        local eat="eat/"..dish
        if not tree.byID[eat] then
            tree:Add(Rule.New(eat,dish,"EAT",{seconds=1,consume={["bag:"..dish]=1},
                produce={["flag:fed"]=1},verify="meal consumed and requested stat improved"}),b)
        end
    end
    return tree
end

function Nutrition.Plan(h,s,stat,rows,left,pot,requests,seconds,prepare,cookSeconds)
    local solver=require("wicker_cook_solver")
    local owner=TheWorld.components.wicker_survivor
    local exchange
    if not owner.exchange and not s.hounds and not s.playerOrder and not s.moveOrder and not s.commandVeto
        and ((left.monstermeat or 0)>0 or (left.cookedmonstermeat or 0)>0) then
        exchange=s.mealExchange
    end
    local meat=exchange and exchange.item.prefab
    local limit=meat and math.min(4,left[meat] or 0) or 0
    local origin={source="survival",reason=stat,exit="stat restored",quantity=1}
    local available,projected=solver.Copy(left),solver.Copy(rows)
    local batches,seen={},{}
    for _,request in ipairs(requests) do
        for count=0,limit do
            if count>0 then
                available[meat]=left[meat]-count
                available.bird_egg=(left.bird_egg or 0)+count
                projected.bird_egg=rows.bird_egg or {name="bird_egg",fresh=1,worth=9}
            end
            -- Future eggs have no engine sample. Recheck product freshness
            -- and the exact batch with real stacks before filling a pot.
            local req=count==0 and prepare(request,pot,rows) or request
            local names,cost,outcomes=solver.Batch(projected,available,pot.prefab,req)
            if cost=="pending" then return nil,nil,"budget" end
            if names then
                local key=table.concat(names,"/")
                local cooking=cookSeconds(pot,outcomes)
                local travel=math.sqrt(h.actor:GetDistanceSqToInst(pot))/math.max(1,s.speed)
                local need=solver.Need(names)
                local extra=math.max(0,(need.bird_egg or 0)-(left.bird_egg or 0))
                if not seen[key] and extra==count and cooking+travel+extra*5+(request.dish and 10 or 0)<seconds then
                    seen[key]=true
                    batches[#batches+1]={pot=pot,guid=pot.GUID,batch=names,need=need,request=req,
                        product=outcomes[1].name,seconds=cooking+travel,exchange=extra}
                end
            end
            if #batches>0 and count==0 then break end
        end
        if #batches>0 then break end
        available,projected=solver.Copy(left),solver.Copy(rows)
    end
    local facts={["facility:pot"]=1}
    if exchange then
        facts["facility:birdcage"],facts["flag:ordinary_bird"],facts["flag:accepts_meat"]=1,1,1
    end
    for name,n in pairs(left) do
        local bag=math.min(n,s.world.bag[name] or 0)
        if bag>0 then facts["bag:"..name]=bag end
        if n>bag then facts["store:"..name]=n-bag end
    end
    local expirations={}
    for name,t in pairs(s.world.expiry) do
        if facts[name] then expirations[name]=math.floor(t/10)*10 end
    end
    local state=T.Start(facts,{expires=expirations})
    local tree=Nutrition.Tree(origin,state,s.world.reserved,exchange,batches)
    local chosen,report,plan=require("robot/proposal").Solve(h,s,"meal",tree)
    h.proposal=report
    if plan.status~="found" then return nil,nil,plan.status end
    -- Fetch a prerequisite selected ahead of the exchange, with the
    -- same eligibility as the pantry. No virtual batch reaches a real pot.
    for _,id in ipairs(plan.path) do
        if id:match("^feed/") then
            local first=tree.byID[plan.path[1]]
            if first.action=="FETCH" and first.entity~=meat then
                return nil,{prefab=first.entity,count=first.consume["store:"..first.entity]},"fetch"
            end
            return nil,exchange,"exchange"
        end
    end
    for _,id in ipairs(plan.path) do
        if id:match("^cook/") then return tree.steps[id],nil,"cook" end
    end
    return nil,nil,"unavailable"
end
return Nutrition
