local Spend=require("robot/resource_spend")
-- Project alternative pantry states from a live trader. The recipe solver
-- remains the authority for menu order, price and competing products.
local HTN=require("robot/htn")
local T=require("robot/transition")
local Rule=require("robot/rule")
local Nutrition={}
function Nutrition.Tree(origin,state,claims,exchange,batches)
    local tree=HTN.New(origin,state,{["flag:fed"]=1},claims)
    local q=state.q
    local function stock(name) return (q["bag:"..name] or 0)+(q["store:"..name] or 0) end
    local offers,seen={},{}
    for _,v in ipairs(exchange and (exchange.variants or {exchange}) or {}) do
        local key=(v.entity and v.entity.GUID or 0).."/"..v.item.prefab
        if not seen[key] then
            seen[key]=true
            offers[#offers+1]=v
        end
    end
    for i,b in ipairs(batches) do
        local missing=math.max(0,(b.need.bird_egg or 0)-stock("bird_egg"))
        local paid,payments={},{}
        local function pay(left,first,key)
            if left==0 then tree:Cook(b,key,payments);return end
            for j=first,#offers do
                local v=offers[j]
                local name=v.item.prefab
                local n=paid[name] or 0
                if n+(b.need[name] or 0)<stock(name) then
                    paid[name]=n+1
                    payments[#payments+1]=v
                    pay(left-1,j,key.."/"..j)
                    payments[#payments]=nil
                    paid[name]=n
                end
            end
        end
        pay(missing,1,tostring(i))
    end
    return tree
end

-- One goal for ready food, raw consumption, roasting and the kitchen.
-- A withdrawn serving remains tied to its actual source and portion.
local function portions(tree,h,s,alternatives,deficit,canCook,stat)
    for _,v in ipairs(alternatives or {}) do
        local raw=v.item
        local name=v.product or raw.prefab
        local id=raw.GUID.."/"..(v.fire and v.fire.GUID or "eat")
        local serving="transit:portion/"..id
        local site=v.fire or not v.held and raw.components.inventoryitem.owner
        local step={portion=v,entity=site}
        local edges={}
        if site then
            local source="source:portion/"..id
            tree.state.q[source]=1
            edges[1]={rule=Rule.New("prepare/"..id,v.fire and site.prefab or name,v.fire and "COOK" or "FETCH",{
                consume={[source]=1},produce={[serving]=1},seconds=v.eta or
                    1+math.sqrt(h.actor:GetDistanceSqToInst(site))/math.max(1,s.speed),
                verify="edible serving actually in pack"}),step=step}
        else tree.state.q[serving]=1 end
        local penalty=v.delivered and 0 or (v.fresh or 0)+8*math.max(0,1-v.gain/math.max(1,deficit))
        if canCook and not v.delivered and not v.preferred and not (stat=="health" and v.prepared) then
            penalty=penalty+ (v.fire and 100 or v.prepared and 85 or 110)
        end
        edges[#edges+1]={rule=Rule.New("consume/"..id,name,"EAT",{consume={[serving]=1},produce=tree.goal,
            seconds=1,penalty=math.floor(penalty*100+.5)/100,verify="portion consumed and requested stat improved"}),
            step={portion=v}}
        tree:Route(id,edges)
    end
end

function Nutrition.Plan(h,s,stat,rows,left,pots,requests,seconds,prepare,cookSeconds,alternatives,deficit)
    local solver=require("wicker_cook_solver")
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local now=GetTime()
    local accessible,carried={},{}
    for name,n in pairs(left) do
        local bag,store,bs,ss=require("robot/world").Spendable(s.world,name,now,h)
        if bs=="expired" or ss=="expired" then return nil,nil,"expired" end
        local row=rows[name] or {count=0}
        local held=row.carried or 0
        carried[name]=math.min(n,bag,held)
        accessible[name]=carried[name]+math.min(n-carried[name],store,row.count-held)
    end
    left=accessible
    local exchange
    if owner and not owner.exchange and not s.hounds and not s.playerOrder and not s.moveOrder and not s.commandVeto
        and ((left.monstermeat or 0)>0 or (left.cookedmonstermeat or 0)>0) then
        exchange=s.mealExchange
    end
    local origin={source="survival",reason=stat,exit="stat restored",quantity=1}
    local batches,seen,projections={},{},{}
    local variants,types={},{}
    for _,v in ipairs(exchange and (exchange.variants or {exchange}) or {}) do
        if not types[v.item.prefab] then
            types[v.item.prefab]=true
            variants[#variants+1]=v
        end
    end
    local function project(i,stock,count)
        if i>#variants then
            projections[#projections+1]={stock=stock,eggs=count}
            return
        end
        local meat=variants[i].item.prefab
        for n=0,math.min(4-count,stock[meat] or 0) do
            local copy=solver.Copy(stock)
            copy[meat]=(stock[meat] or 0)-n
            copy.bird_egg=(stock.bird_egg or 0)+n
            project(i+1,copy,count+n)
        end
    end
    project(1,left,0)
    for _,request in ipairs(requests) do
        for _,projection in ipairs(projections) do
            local count=projection.eggs
            local projected=solver.Copy(rows)
            if count>0 then projected.bird_egg=rows.bird_egg or {name="bird_egg",fresh=1,worth=9} end
            local alternatives={}
            for _,pot in ipairs(pots) do
                local style=pot.prefab.."/"..tostring(pot.components.stewer.keepspoilage)
                local opts=alternatives[style]
                local req=count==0 and prepare(request,pot,rows) or request
                if not opts then
                    local status
                    -- One registered product, wholly carried ingredients
                    -- and identical spoilage rules leave only bill price.
                    -- A cheapest legal bill dominates the dearer ones here.
                    local registry=require("cooking").recipes[pot.prefab]
                    local uniform=not exchange and not pot.components.stewer.keepspoilage
                        and registry and next(registry) and not next(registry,next(registry))
                    if uniform then
                        for name,n in pairs(left) do
                            if (carried[name] or 0)<n or s.world.expiry["bag:"..name] then uniform=false;break end
                        end
                    end
                    opts,status=solver.Options(projected,projection.stock,pot.prefab,req,uniform)
                    if status=="pending" then return nil,nil,"budget" end
                    alternatives[style]=opts
                end
                for _,option in ipairs(opts) do
                    local names,need=option.names,option.need
                    local key=pot.GUID.."/"..table.concat(names,"/")
                    local extra=math.max(0,(need.bird_egg or 0)-(left.bird_egg or 0))
                    local cooking=cookSeconds(pot,option.outcomes)
                    local travel=math.sqrt(h.actor:GetDistanceSqToInst(pot))/math.max(1,s.speed)
                    if not seen[key] and extra==count and cooking+travel+extra*5+(request.dish and 10 or 0)<seconds then
                        seen[key]=true
                        local competing=require("wicker_recipe_oracle").Predicted(pot.prefab,names)
                        local product=#competing==1 and competing[1].product or "accepted_"..stat
                        batches[#batches+1]={pot=pot,guid=pot.GUID,batch=names,need=need,request=req,
                            product=product,competition=competing,price=option.price,seconds=cooking+travel,exchange=extra}
                    end
                end
            end
        end
        if #batches>0 then break end
    end
    local facts={["facility:pot"]=1}
    if exchange then
        facts["facility:birdcage"],facts["flag:ordinary_bird"],facts["flag:accepts_meat"]=1,1,1
    end
    for name,n in pairs(left) do
        local bag=carried[name]
        if bag>0 then facts["bag:"..name]=bag end
        if n>bag then facts["store:"..name]=n-bag end
    end
    local state=T.Project(s.world,s,facts)
    local tree=Nutrition.Tree(origin,state,s.world.reserved,exchange,batches)
    tree.cacheKey="meal/"..stat..(alternatives and "/work" or "/preview")
    T.Restrict(state,tree.rules,tree.goal)
    T.Stacks(state,s.world,tree.rules)
    local _,report,plan=require("robot/proposal").Solve(h,s,"meal",tree)
    h.lastMealSearch=report
    if plan.status=="budget" then return nil,nil,plan.status end
    -- Kitchen work and single servings are exclusive refinements. A search
    -- for dinner must never accumulate arbitrary subsets of ready portions
    -- while it is waiting for the pot. Compare the full kitchen cost once.
    if alternatives and #alternatives>0 then
        local choice=HTN.New(origin,T.Project(s.world,s,{}),tree.goal,s.world.reserved)
        local canCook=plan.status=="found"
        portions(choice,h,s,alternatives,deficit,canCook,stat)
        if canCook then
            choice:Route("kitchen",{{rule=Rule.New("kitchen/"..plan.path[1],"meal","PLAN",{
                seconds=0,penalty=plan.cost,produce=choice.goal,verify="confirmed kitchen receipts"}),
                step={kitchen=report.search}}})
        end
        T.Restrict(choice.state,choice.rules,choice.goal)
        local chosen,outer=require("robot/proposal").Solve(h,s,"meal_choice",choice)
        if not chosen then return nil,nil,outer.status end
        if chosen.portion then
            h.proposal=outer
            return nil,chosen.portion,"serving"
        end
        report.parentSearch=outer.search
    end
    if plan.status~="found" then return nil,nil,plan.status end
    h.proposal=report
    local first=tree.byID[plan.path[1]]
    local batch,feed
    for _,id in ipairs(plan.path) do
        if not feed and id:match("^feed/") then feed=tree.steps[id] end
        if id:match("^cook/") then batch=tree.steps[id] end
    end
    if feed then
        if first.action=="FETCH" then
            return nil,{prefab=first.entity,count=first.consume["store:"..first.entity]},"fetch"
        end
        if first.action~="GIVE" then return nil,nil,"unknown" end
        if h.counts then
            local counts=h:counts()
            local observed={}
            for name in pairs(batch.need) do observed[name]=true end
            for _,name in ipairs({"ice","bird_egg","monstermeat","cookedmonstermeat"}) do observed[name]=true end
            feed.mealStock={}
            for name in pairs(observed) do feed.mealStock[name]=(counts[name] or 0)-Spend.Hold(h,name) end
        end
        return nil,feed,"exchange"
    end
    if batch then return batch,nil,"cook" end
    return nil,nil,"unavailable"
end
-- A held serving, a stored serving and an already finished pot are
-- different methods for the same need. Only physically eligible rows enter.
function Nutrition.Servings(h,s,stat,rows)
    local state=T.Project(s.world,s,{})
    local origin={source="survival",reason=stat,quantity=1,exit="requested stat improved"}
    local tree=HTN.New(origin,state,{["flag:fed"]=1},s.world.reserved)
    local gain,fresh,delivery=0,math.huge,false
    for _,row in ipairs(rows) do
        if row.delivered then delivery=true end
        if row.gain>gain then gain,fresh=row.gain,row.fresh
        elseif row.gain==gain then fresh=math.min(fresh,row.fresh) end
    end
    for _,row in ipairs(rows) do
        if delivery and row.delivered or not delivery and row.gain==gain and row.fresh==fresh then
            local source=row.item or row.pot
            local id=tostring(source.GUID)
            local dish=row.dish or source.prefab
            local unit="transit:portion/"..id
            local site=row.pot or not row.held and source.components.inventoryitem.owner
            if row.held then state.q[unit]=1
            else
                local ready=(row.pot and "pot:" or "store:")..id
                state.q[ready]=1
                local action=row.pot and "HARVEST" or "FETCH"
                tree:Add(Rule.New(action.."/"..id,row.pot and site.prefab or dish,action,{
                    seconds=1+math.sqrt(h.actor:GetDistanceSqToInst(site))/math.max(1,s.speed),
                    consume={[ready]=1},produce={[unit]=1},moveFrom=ready,
                    verify="matching portion in pack"}),{entity=site,row=row})
                local deadline=s.world.expiry["store:"..dish]
                if not row.pot and deadline then state.expires[ready]=deadline end
            end
            if row.held then state.expires[unit]=s.world.expiry["bag:"..dish] end
            tree:Add(Rule.New("eat/"..id,dish,"EAT",{seconds=1,
                consume={[unit]=1},produce={["flag:fed"]=1,["actor:"..stat]=row.gain},
                verify="serving lost and requested stat increased"}),{row=row})
        end
    end
    local step,report,plan=require("robot/proposal").Solve(h,s,"serving",tree)
    if step then h.proposal=report;return step.row end
    return nil,plan.status
end

return Nutrition
