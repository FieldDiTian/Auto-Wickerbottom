local Job=require("wicker_cook_job")
local Hunger=require("robot/homeostasis").Hunger
-- What to cook, for whom, and carrying it out.
--
-- Two ranked lists drive cooking. Her menu (preferredDishes) is what she
-- cooks for herself when hunger, health or sanity is short. The player's
-- menu (an order's dishes) is what she cooks for the ice box when a player
-- orders cooking. Either way the solver picks the cheapest four ingredients
-- for the highest dish it can make, and one shared job walks the plan:
-- gather -> fill the pots -> start them. Finished pots are collected by the
-- caller that owns them (her meal, the order, the trip) and anything of hers
-- left over is collected for the ice box.
local Oracle=require("wicker_recipe_oracle")
local Solver=require("wicker_cook_solver")
local Kitchen=require("wicker_kitchen")
local Cooking={}

local SELF_RESERVE=2 -- meals of her own kept back from a player's order

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end

local M=require("wicker_food_policy")
local Ingredients=require("wicker_ingredients")
local Transfer=require("wicker_food_transfer")

function Cooking.Menu()
    local dishes=owner() and owner().preferredDishes
    return dishes and #dishes>0 and dishes or nil
end

function Cooking.PlayerMenu()
    local dishes=owner() and owner().playerDishes
    return dishes and #dishes>0 and dishes or nil
end

local function set(list)
    local s={}
    for _,id in ipairs(list or {}) do s[id]=true end
    return s
end
Cooking.Set=set

local function free(h,pot)
    if not pot:IsValid() or not h:available(pot) then return false end
    local c,st=pot.components.container,pot.components.stewer
    -- A pot burnt in a wildfire keeps its entity and loses both components.
    if not c or not st then return false end
    return not st:IsDone() and not st:IsCooking() and c:IsEmpty() and not c:IsOpenedByOthers(h.actor)
end
Cooking.Free=free

function Cooking.FreePots(h)
    local pots={}
    for _,pot in ipairs(h.nearby or {}) do
        if Oracle.IsCooker(h.actor,pot) and free(h,pot) then pots[#pots+1]=pot end
    end
    table.sort(pots,function(a,b)
        local da,db=h.actor:GetDistanceSqToInst(a),h.actor:GetDistanceSqToInst(b)
        return da==db and a.GUID<b.GUID or da<db
    end)
    return pots
end

local function receipts()
    local s=owner()
    return s and s.meals and s.meals.pending or {}
end

local function cookSeconds(pot,outcomes)
    local longest=0
    for _,r in ipairs(outcomes or {}) do longest=math.max(longest,r.cooktime or 1) end
    return longest*TUNING.BASE_COOK_TIME*pot.components.stewer.cooktimemult
end

------------------------------------------------------------------------------
-- Requests: what counts as an acceptable pot.

-- Every dish the pot could pick must be one she can eat that restores the
-- stat she is short of. With a menu, every dish must also be on it. fresh is
-- the product's freshness once the real ingredients are in the pot.
Cooking.HELPS=20  -- a dish worth a pot
Cooking.CALMS=require("wicker_sanity_need").CALMS
local function selfAccept(actor,stat,deficit,h,menu,dish,least,calms)
    return function(outcomes,_,_,fresh)
        local found=dish==nil
        for _,r in ipairs(outcomes) do
            if menu and not menu[r.name] then return false end
            if r.name==dish then found=true end
            if r.name=="beefalofeed" then return false end
            local g=M.PredictedGain(actor,r,stat,fresh or 1,h)
            if not g or g<=0 then return false end
            if dish==nil and g<math.min(deficit,least or Cooking.HELPS) then return false end
            if calms and (M.PredictedGain(actor,r,"sanity",fresh or 1) or 0)<Cooking.CALMS then return false end
        end
        return found
    end
end

-- Her menu dishes in order; with no menu, the cheapest dish that helps.
function Cooking.SelfRequests(actor,stat,deficit,h)
    local menu=Cooking.Menu()
    if not menu then
        local requests={{accept=selfAccept(actor,stat,deficit,h)}}
        -- With her mind at zero she refused the potato tornado for giving 15
        -- and stewed the potatoes, four to a pot, into plain ratatouille (SV1,
        -- spring day 266). The better dish is still tried first.
        if stat=="sanity" then
            requests[2]={accept=selfAccept(actor,stat,deficit,h,nil,nil,Cooking.CALMS)}
        elseif stat=="hunger" then
            local mind=actor.components.sanity
            if mind and mind.GetPercentWithPenalty and mind:GetPercentWithPenalty()<.85
                and not (mind.IsLunacyMode and mind:IsLunacyMode()) then
                table.insert(requests,1,{accept=selfAccept(actor,stat,deficit,h,nil,nil,nil,true)})
            end
        end
        return requests
    end
    local allowed,requests=set(menu),{}
    for _,dish in ipairs(menu) do
        requests[#requests+1]={dish=dish,accept=selfAccept(actor,stat,deficit,h,allowed,dish)}
    end
    return requests
end

-- A pot for the player counts when it makes the dish and every dish it could
-- pick is on the player's list.
function Cooking.OrderRequests(dishes,pins)
    local allowed,requests=set(dishes),{}
    for _,dish in ipairs(dishes) do
        requests[#requests+1]={dish=dish,pins=pins and pins[dish],accept=function(outcomes)
            local found=false
            for _,r in ipairs(outcomes) do
                if not allowed[r.name] then return false end
                if r.name==dish then found=true end
            end
            return found
        end}
    end
    return requests
end

-- Ingredients set aside for her own next meals before a player's order.
function Cooking.SelfReserve(h,rows,left,pots)
    if #pots==0 then return {} end
    local hunger=h.actor.components.hunger
    local requests=Cooking.SelfRequests(h.actor,"hunger",hunger.max*.5)
    local keep,work={},Solver.Copy(left)
    for turn=1,SELF_RESERVE do
        local projected,status,remaining=Solver.Round(rows,work,pots,requests,h,
            {source="survival",reason="reserve"..turn,exit="one serving protected"},1)
        if status then return nil,status end
        if not projected.pots[1] then break end
        work=remaining
        for name,n in pairs(projected.total) do keep[name]=(keep[name] or 0)+n end
    end
    return keep
end

------------------------------------------------------------------------------
-- The shared job: gather the round's ingredients, then fill each pot.

-- Among equally fresh stacks: her pack, the salt box, the ice box, other boxes.
local function sourceRank(source)
    local p=source and source.prefab
    return p=="saltbox" and 1 or p=="icebox" and 2 or 3
end

-- Start with the oldest food. Once a withdrawal really added this
-- ingredient, count eligible carried units first for the rest of the job.
-- A merge with fresh fruit can leave the same box oldest on every visit.
local function sources(h,job,id,total,visit)
    local stacks={}
    h:eachStock(function(item,carried)
        local ii=item.components.inventoryitem
        if item.prefab~=id or not Ingredients.Eligible(h,item,carried,job.skip) then return end
        local box=not carried and ii.owner
        local stack=item.components.stackable
        stacks[#stacks+1]={item=item,carried=carried,fresh=Solver.Fresh(item),
            rank=carried and 0 or sourceRank(box),count=stack and stack:StackSize() or 1}
    end,true)
    local packed=job.intent=="order" or job.fetched and job.fetched[id]
    table.sort(stacks,function(a,b)
        if packed and a.carried~=b.carried then return a.carried end
        if a.fresh~=b.fresh then return a.fresh<b.fresh end
        if a.rank~=b.rank then return a.rank<b.rank end
        return (a.item.GUID or 0)<(b.item.GUID or 0)
    end)
    local left=total
    for _,s in ipairs(stacks) do
        if left<=0 then break end
        local take=math.min(left,s.count)
        if not s.carried then visit(s.item,take) end
        left=left-take
    end
    return left<=0
end

local function withdraw(h,job,valid,step)
    local inv=h.actor.components.inventory
    local remaining,goals,requests=Solver.Copy(step.amounts),{},{}
    for id,n in pairs(remaining) do
        local _,held=inv:Has(id,1)
        goals[id]=held+n
    end
    for _,row in ipairs(step.lots) do
        local id=row.id
        if (remaining[id] or 0)>0 then
            local take=math.min(remaining[id],row.n)
            remaining[id]=remaining[id]-take
            requests[#requests+1]={item=row.item,id=id,after=function()
                job.fetched=job.fetched or {}
                job.fetched[id]=true
            end,quantity=function()
                if not Ingredients.Eligible(h,row.item,false,job.skip)
                    or Ingredients.Available(h,id,job.skip,job)<(job.total[id] or 0) then return 0 end
                local _,now=inv:Has(id,1)
                return math.min(take,math.max(0,goals[id]-now))
            end}
        end
    end
    if #requests==0 then return false end
    return Transfer.WithdrawMany(h,step.entity,requests,valid,true)
end

-- The finished dish's freshness, as the vanilla stewer sets it.
local function productFresh(pot,items)
    local total,n=0,0
    for _,item in ipairs(items or {}) do
        local perish=item.components.perishable
        if perish then total,n=total+perish:GetPercent(),n+1 end
    end
    if n==0 then return 1 end
    return pot.components.stewer.keepspoilage and total/n or 1-(1-total/n)*.5
end

-- While planning, judge the dish at the freshness the pantry's oldest units
-- would give it in this pot, so a spoilage-keeping cooker is not offered a
-- stale batch that the check at the pot would then refuse every time.
local function inPot(request,pot,rows)
    local accept=request.accept
    return {dish=request.dish,pins=request.pins,accept=function(outcomes,names,cost,fresh)
        if fresh==nil then
            local samples={}
            for i,name in ipairs(names) do samples[i]=rows[name] and rows[name].sample end
            fresh=productFresh(pot,samples)
        end
        return accept(outcomes,names,cost,fresh)
    end}
end

local function settle(job,p)
    if p.done then return end
    p.done=true
    for id,n in pairs(p.need) do job.total[id]=math.max(0,(job.total[id] or 0)-n) end
end

local function ready(inv,p)
    for id,n in pairs(p.need) do if not inv:Has(id,n) then return false end end
    return true
end

local function fill(h,job,valid,p)
    local inv=h.actor.components.inventory
    local pot=p.pot
    if not p.done and ready(inv,p) then
        -- Units reserved for others since planning are not hers to use.
        local function unreserved()
            for id,n in pairs(p.need) do
                if Ingredients.Available(h,id,job.skip,job)<n then return false end
            end
            return true
        end
        local function available() return valid() and free(h,pot) and unreserved() end
        return h:atContainer(pot,function()
            if not available() then return false end
            if not ready(inv,p) then return false end
            local cooked=Kitchen.cook(h.actor,pot,p.batch,function(outcomes,items)
                return valid() and p.request.accept(outcomes,p.batch,nil,productFresh(pot,items))
            end,job.keepOne,function(item) return Ingredients.Eligible(h,item,true,job.skip) end,h,job)
            if not cooked then return false end
            settle(job,p)
            local receipt={plan=p.batch}
            Kitchen.Preparing(h,receipt,job.intent)
            if job.started then job.started(receipt,p,pot) end
            Kitchen.Started(h,receipt,pot,p.batch)
            print(string.format("[Wickerbot] COOK %s %s <- %s",job.intent,tostring(pot.components.stewer.product),table.concat(p.batch,"+")))
            return true
        end,available,job.label or "COOK",true)
    end
    return false
end

-- Advance a job one step. true while acting, false when it has nothing left
-- to do, nil when an ingredient vanished (plan again).
function Cooking.Run(h,job,valid)
    -- Release the ingredients of a pot another player took over. A full
    -- pack can still start a complete batch before fetching the rest.
    for _,p in ipairs(job.pots) do
        if not p.done and not free(h,p.pot) then settle(job,p) end
    end
    if not valid() then return nil end
    local pending=false
    for _,p in ipairs(job.pots) do if not p.done then pending=true;break end end
    if not pending then return false end
    local step,status,slots=require("robot/kitchen").Start(h,job,sources)
    if status=="budget" then return "continue" end
    if step and step.kind=="fetch" then return withdraw(h,job,valid,step) end
    if step and step.kind=="fill" then return fill(h,job,valid,step.batch) end
    if h.deposit and status=="full" then
        local acted=h:deposit(job)
        -- When storage is inaccessible, set down spare gear only for a
        -- live recovery meal. Recheck its need and the real free slots.
        if not acted and job.intent=="sanity" then
            acted=require("wicker_storage").ShedGear(h,valid,job.intent,slots,nil,job.total)
        end
        return acted,"full"
    elseif h.deposit and status=="unavailable" and job.intent=="order" and h:freeSlots()==0 then
        return h:deposit()
    end
    return nil
end

------------------------------------------------------------------------------
-- Her own meal.

local SELF={hunger=true,health=true,sanity=true}

-- Collect her own finished meal, or say how long the one cooking will take.
local function ownMeal(h,stat,preview)
    local actor,inv=h.actor,h.actor.components.inventory
    local wait,ready=nil,{}
    for _,pot in ipairs(h.nearby or {}) do
        local row=receipts()[tostring(pot.GUID)]
        local st=row and pot:IsValid() and pot.components.stewer
        -- A finished advance batch is already a meal. Waiting for a shared
        -- batch, or taking an order or travel ration, is a different matter.
        local usable=st and (SELF[row.intent] or row.intent=="team" and not row.orderId and st:IsDone())
        if usable and st.product==row.product and Oracle.IsCooker(actor,pot) and h:available(pot)
            and not pot.components.container:IsOpenedByOthers(actor) then
            local recipe=require("cooking").GetRecipe(pot.prefab,st.product)
            local helps=(M.PredictedGain(actor,recipe,stat,1,h) or 0)>0
            if helps and st:IsDone() and h:canReceive(st.product) then
                if preview then return true end
                ready[#ready+1]={pot=pot,dish=st.product,receipt=row,
                    gain=M.PredictedGain(actor,recipe,stat,1,h),fresh=1}
            elseif helps and st:IsCooking() then
                wait=math.min(wait or math.huge,st:GetTimeToCook())
            end
        end
    end
    if #ready>0 then
        local choice=ready[1]
        if h.context and h.context.world then
            local status
            choice,status=require("robot/nutrition").Servings(h,h.context,stat,ready)
            if status=="budget" then return "continue" end
        end
        if choice then
            local pot,expected=choice.pot,choice.dish
            local st=pot.components.stewer
            local _,before=inv:Has(expected,1)
            return h:action(pot,ACTIONS.HARVEST,nil,function()
                return pot:IsValid() and st:IsDone() and st.product==expected
                    and receipts()[tostring(pot.GUID)]==choice.receipt and not pot.components.container:IsOpenedByOthers(actor)
            end,function()
                local _,after=inv:Has(expected,1)
                if after<=before then return false end
                h.mealToEat=expected
                return true
            end,"HARVEST_OWN_MEAL")
        end
    end
    return nil,wait
end

-- Shared by the meal worker and the injury planner. A preview never
-- submits a kitchen action or claims a pot.
local function nextDish(h,stat,deficit,seconds,context,alternatives)
    local actor=h.actor
    local pots=Cooking.FreePots(h)
    if #pots==0 and (not alternatives or #alternatives==0) then return nil,h.mealAnyPot and "no free crock pot" or nil end
    local rows,left=Solver.Pantry(h)
    local requests=Cooking.SelfRequests(actor,stat,deficit,h)
    -- Prefer substantial healing, then accept a smaller positive gain
    -- before spending a gland. Keep the player's menu restrictions.
    if stat=="health" and not Cooking.Menu() and deficit>1 then
        requests[#requests+1]={accept=selfAccept(actor,stat,1)}
    end
    if not context or not context.world then
        -- Injury/food previews before World.Capture own only the eligible
        -- pantry. The same meal search still chooses the bill and stove.
        context=require("robot/proposal").Scene(h,context)
        local w=context.world
        w.closed.bag,w.closed.store=true,true
        for name,n in pairs(left) do
            local held=math.min(n,rows[name].carried or 0)
            w.bag[name],w.store[name]=held,n-held
        end
    end
    local batch,exchange,status=require("robot/nutrition").Plan(h,context,stat,rows,left,pots,requests,seconds,inPot,cookSeconds,alternatives,deficit)
    if status=="budget" then
        if h.wakeForDecision then h.wakeForDecision() end
        return false,"budget"
    end
    if exchange then return nil,status,exchange end
    if not batch and #pots==0 and h.mealAnyPot then return nil,"no free crock pot" end
    return batch
end

function Cooking.CanHeal(h,deficit,context)
    if h.cookJob and h.cookJob.intent=="health" and h.cookJob.menu==Cooking.Menu() then return true end
    local ready,wait=ownMeal(h,"health",true)
    if ready then return true end
    local seconds=M.HungerSeconds(h.actor)
    if wait then return wait+4<seconds end
    -- A pending recipe search is also a reason to defer the gland.
    local old=h.proposal
    local batch,why=nextDish(h,"health",deficit,seconds,context)
    h.proposal=old
    return batch~=nil or why=="fetch" or why=="exchange"
end

-- Cook one of her menu dishes (or, with no menu, the cheapest that helps).
-- Returns acted,reason,delay,signal; nil when cooking cannot help now, with
-- the reason as a second value when every crock pot is busy.
function Cooking.SelfMeal(h,stat,deficit,healGoal,alternatives)
    local actor=h.actor
    local acted,wait=ownMeal(h,stat)
    if acted then return true end
    local seconds=M.HungerSeconds(actor)
    if wait then
        if wait+4<seconds then return false,"meal cooking",math.max(1,wait),"meal_pot" end
        return nil
    end
    local job=h.cookJob
    -- A menu edit replaces the saved list, which ends a job planned from it.
    local function valid()
        return h.cookJob==job and Cooking.Menu()==job.menu and
            (healGoal and actor.components.health.currenthealth<healGoal or not healGoal and M.NeedsFood(actor,h)==job.stat)
    end
    -- A dark path is not an inventory change. Keep a partial batch until
    -- the next safe attempt, with the same live guards as a new withdrawal.
    local function advance()
        job.waitingLight=nil
        local acting,blocked=Cooking.Run(h,job,valid)
        if acting then return true end
        if blocked=="dark_route" and job.fetched and valid()
            and actor.components.hunger:GetPercent()>=Hunger.URGENT then
            job.waitingLight=true
            return false,"waiting for light in the kitchen",5,"meal_pot"
        end
        h.cookJob=nil
    end
    if job and job.intent==stat and job.stat==stat then
        local acted,why,delay,signal=advance()
        if acted~=nil then return acted,why,delay,signal end
    elseif job and SELF[job.intent] then h.cookJob=nil end
    local context=h.context
    local exchange=owner() and owner().exchange
    if context and h.tradeMeal and exchange and exchange.forFood then
        local result,reason,delay,signal=h.tradeMeal(h,context,{id="bird_trade",forFood=true})
        if result=="completed" then return "continue" end
        return result,reason,delay,signal
    end
    -- The meal is waiting for this very pot: empty it now, not at tidying time.
    if #Cooking.FreePots(h)==0 then
        for _,pot in ipairs(h.nearby or {}) do
            if Cooking.Rotten(h,pot) and Cooking.CollectLeftovers(h)==true then return true end
        end
    end
    local batch,why,delay,signal=nextDish(h,stat,deficit,seconds,context,alternatives)
    if why=="serving" then return nil,why,delay end
    if why=="budget" then
        if context and context.world then return "continue" end
        return false,"检查配方 / Checking recipes",.25,"meal_pot"
    end
    if why=="fetch" then
        local name=delay.prefab
        local _,held=actor.components.inventory:Has(name,1)
        local function needed()
            return (healGoal and actor.components.health.currenthealth<healGoal or M.NeedsFood(actor,h)==stat)
                and Ingredients.Available(h,name)>=held+delay.count
        end
        return h:fetch(name,held+delay.count,needed,function(item) return Ingredients.Eligible(h,item,false) end)
    end
    if why=="exchange" then
        local nextTrade=delay
        nextTrade.needsMeal=stat
        local acted,reason,delay,signal=h.tradeMeal(h,context,nextTrade)
        if acted then
            -- Retain only a short-lived intention. A missed handoff or a
            -- route detour spends no meat and cannot authorize a pickup.
            local old=h.mealRetry
            if not old or old.cage~=nextTrade.entity or old.expires<=GetTime() then
                h.mealRetry={cage=nextTrade.entity,expires=GetTime()+15,stat=stat,menu=Cooking.Menu()}
            end
        end
        return acted,reason,delay,signal
    end
    local pending=h.mealRetry
    if not batch and pending and context and not context.mealExchange and pending.stat==stat
        and pending.menu==Cooking.Menu() and pending.expires>GetTime() and seconds>30
        and require("wicker_trade").MealCage(h,pending.cage)
        and (Ingredients.Available(h,"monstermeat")+Ingredients.Available(h,"cookedmonstermeat")>0)
        and not context.playerOrder and not context.moveOrder and not context.hounds then
        return false,"rechecking birdcage access",.5,"meal_pot"
    end
    h.mealRetry=nil
    if not batch then return batch,why,delay,signal end
    job=Job.New(stat,{pots={batch},total=Solver.Need(batch.batch)},{stat=stat,menu=Cooking.Menu(),label="COOK"})
    h.cookJob=job
    local acted,reason,secondsToWait,wake=advance()
    if acted~=nil then return acted,reason,secondsToWait,wake end
    return false,"食材有变，重新规划 / Ingredients changed; planning again",.5,"meal_pot"
end

------------------------------------------------------------------------------
-- Travel rations: a dish that keeps until the trip is over.

function Cooking.Ration(h,ration)
    local actor=h.actor
    local cargo=ration.cargo
    for _,pot in ipairs(h.nearby or {}) do
        local row=receipts()[tostring(pot.GUID)]
        local st=row and row.intent=="ration" and pot:IsValid() and pot.components.stewer
        if st and st.product==row.product and h:available(pot) and not pot.components.container:IsOpenedByOthers(actor) then
            if ration.preview then return {pot=pot,active=true} end
            if st:IsDone() and h:canReceive(st.product) then
                local expected=st.product
                local _,before=actor.components.inventory:Has(expected,1)
                if h:action(pot,ACTIONS.HARVEST,nil,function()
                    return ration.needed() and st:IsDone() and st.product==expected
                end,function()
                    return select(2,actor.components.inventory:Has(expected,1))>before
                end,"HARVEST_RATION") then return true end
            end
            local wait=st:IsCooking() and st:GetTimeToCook() or 3
            return false,"travel ration cooking or awaiting collection",math.max(1,wait),"meal_pot"
        end
    end
    local job=h.cookJob
    local function valid() return h.cookJob==job and ration.needed() end
    if job and job.intent=="ration" then
        if ration.preview then return {active=true} end
        if Cooking.Run(h,job,valid) then return true end
        h.cookJob=nil
    end
    local pots=Cooking.FreePots(h)
    if #pots==0 then return false,"no free crock pot",10,"meal_pot" end
    -- Promised cargo stays in the pack. The promised stack itself is skipped;
    -- only the rest of the promise is held back by count.
    local keep,skip
    if cargo then
        local n=cargo.keep or 0
        if cargo.item then
            local stack=cargo.item.components.stackable
            n=n-(stack and stack:StackSize() or 1)
            skip=function(item) return item==cargo.item end
        end
        if n>0 then keep={[cargo.prefab]=n} end
    end
    local rows,left=Solver.Pantry(h,keep,skip)
    local rate=ration.perishRate or 1
    -- Hunger the four ingredients would give eaten raw on the road.
    local function rawHunger(names)
        local total=0
        for _,name in ipairs(names or {}) do
            local e=rows[name] and rows[name].sample.components.edible
            if e and M.SafeFood(actor,rows[name].sample) then total=total+math.max(0,e:GetHunger(actor)) end
        end
        return total
    end
    local function lasts(outcomes,names)
        local raw=rawHunger(names)
        for _,r in ipairs(outcomes) do
            local gain=M.PredictedGain(actor,r,"hunger",1) or 0
            if r.name=="beefalofeed" or gain<=0 then return false end
            -- Cooking must add portable hunger, not lose it.
            if gain*(r.stacksize or 1)<=raw then return false end
            local life=r.perishtime or 0
            -- A crock pot dish starts at least half fresh; most start fresher.
            if life>0 and .75-ration.seconds*rate/life<=TUNING.PERISH_STALE then return false end
        end
        return true
    end
    local requests={}
    local menu=Cooking.Menu()
    for _,dish in ipairs(menu or {}) do
        requests[#requests+1]={dish=dish,accept=function(outcomes,names)
            local found=false
            for _,r in ipairs(outcomes) do if r.name==dish then found=true end end
            return found and lasts(outcomes,names)
        end}
    end
    requests[#requests+1]={accept=lasts}
    local round,status=Solver.Round(rows,left,pots,requests,h,h.origin or
        {source="survival",reason="ration",exit="edible at destination"},1)
    -- The supply planner compares this exact round to a withdrawal. Starting
    -- the search again after it wins can spend the next frame on the same
    -- preview forever. Only this decision may start it, with live checks.
    local observed,previous=GetTime(),h.cookJob
    local function start(needed)
        if GetTime()~=observed or h.cookJob~=previous or not needed() or not free(h,round.pots[1].pot) then
            return false,"ration plan changed",.5,"meal_pot"
        end
        ration.needed=needed
        job=Job.New("ration",round,{skip=skip,keepOne=cargo and cargo.item,label="COOK_RATION"})
        h.cookJob=job
        if Cooking.Run(h,job,valid) then return true end
        h.cookJob=nil
        return false,"食材有变，重新规划 / Ingredients changed; planning again",.5,"meal_pot"
    end
    if ration.preview then
        if not round then return nil,status end
        local b=round.pots[1]
        if b then
            local gain=math.huge
            for _,r in ipairs(b.outcomes) do
                gain=math.min(gain,M.PredictedGain(actor,r,"hunger",1)*(r.stacksize or 1)-rawHunger(b.batch))
            end
            return {pot=b.pot,batch=b,gain=gain,seconds=cookSeconds(b.pot,b.outcomes),start=start}
        end
        return
    end
    if status=="pending" then return "continue" end
    if status then return false,"检查配方 / Checking recipes",2,"meal_pot" end
    if round.pots[1] then return start(ration.needed) end
    return false,"no lasting four-ingredient meal",15,"meal_pot"
end

------------------------------------------------------------------------------
-- Her own finished pots that nobody is waiting for go to the ice box.

local function orderActive(row)
    local o=owner() and owner().playerOrder
    return row.orderId and o and o.id==row.orderId and not o.cancel
end

-- A dish left until it rotted is nobody's meal, whoever cooked it. It kept
-- one of two pots shut for a season, and when hounds broke the other she did
-- not cook for twenty days (SV1, spring day 276). The rot feeds the field.
function Cooking.Rotten(h,pot)
    local st=pot:IsValid() and pot.components.stewer
    -- Rot can wait for daylight.
    return st and TheWorld.state.isday and st:IsDone() and st.product=="spoiled_food" and Oracle.IsCooker(h.actor,pot) and h:available(pot)
        and not pot.components.container:IsOpenedByOthers(h.actor) or false
end

local function leftover(h,row,pot,need)
    if Cooking.Rotten(h,pot) then return true end
    if not row then return false end
    local st=pot:IsValid() and pot.components.stewer
    if not st or not st:IsDone() or st.product~=row.product or not Oracle.IsCooker(h.actor,pot) then return false end
    if orderActive(row) then return false end
    if SELF[row.intent] and need then return false end
    if row.intent=="ration" or row.intent=="dragonpie" then return false end
    return h:available(pot) and not pot.components.container:IsOpenedByOthers(h.actor)
end

function Cooking.Leftover(h,need)
    for _,pot in ipairs(h.nearby or {}) do
        local row=receipts()[tostring(pot.GUID)]
        if leftover(h,row,pot,need) then return pot end
    end
end

function Cooking.CollectLeftovers(h)
    local need=M.NeedsFood(h.actor,h)
    local pot=Cooking.Leftover(h,need)
    if not pot then return false,"no finished dish to collect",20,"meal_pot" end
    local st,inv=pot.components.stewer,h.actor.components.inventory
    local expected=st.product
    if not h:canReceive(expected) then return false,"no room for the finished dish",10,"meal_pot" end
    local _,before=inv:Has(expected,1)
    return h:action(pot,ACTIONS.HARVEST,nil,function()
        local row=receipts()[tostring(pot.GUID)]
        return leftover(h,row,pot,M.NeedsFood(h.actor,h)) and st.product==expected
    end,function()
        return select(2,inv:Has(expected,1))>before
    end,"HARVEST_LEFTOVER_DISH")
end

------------------------------------------------------------------------------
-- Cook ahead for the ice box. She cooked one pot when already hungry and ate
-- the bushes bare in between, nine points a berry, while forty monster meat
-- rotted; three of those berries and one of the meat are 62 (E05, spring).

Cooking.AHEAD=12       -- dishes put by, about ten days
Cooking.AHEAD_GAIN=25  -- hunger a dish must add over eating its parts

-- A little hungry is no reason to stop: that is most of her day, and one copy
-- cooked twice in a week because of it.
local function aheadFree(h,s)
    return s.home and (not s.need or s.need=="hunger" and not s.foodUrgent) and not s.danger and not s.hounds and not s.raid and not s.playerOrder
        and not s.moveOrder and not s.hearthDeadline and not s.thermalDeadline
        and (TheWorld.state.isday or TheWorld.state.isdusk and (s.untilDark or 0)>require("wicker_foraging").DUSK_MARGIN)
        and (h:counts().preparedfood or 0)<Cooking.AHEAD
end

-- Compare each usable stack with what she can eat before the next
-- loss of nutrition. A half-fresh stack can still go into a pot.
-- Reuse the household's measured burn and the holder's rate.
-- This is only a scheduling estimate. The pot rechecks every ingredient.
local function foodAtRisk(h)
    local burn=h.strategyBurn
    if not burn then return false end
    local now=GetTime()
    if h.nextFoodCheck and now<h.nextFoodCheck then return h.foodAtRisk end
    h.nextFoodCheck=now+TUNING.SEG_TIME
    local rate=require("wicker_perish").PerishRate
    local risk={}
    h:eachStock(function(item,carried)
        local c=item.components
        local p=c.perishable
        if not p or not p.perishtime or not c.stackable or not c.edible or p:GetPercent()<=TUNING.PERISH_STALE
            or not Ingredients.Eligible(h,item,carried) or not M.SafeFood(h.actor,item) then return end
        local unit=c.edible:GetHunger(h.actor)
        local value=unit*c.stackable:StackSize()
        if value<=Cooking.AHEAD_GAIN then return end
        local holder=c.inventoryitem.owner
        local drain=rate(h.actor,item,holder)
        if drain<=0 then return end
        local fraction=p:GetPercent()
        local limit=fraction>TUNING.PERISH_FRESH and TUNING.PERISH_FRESH or TUNING.PERISH_STALE
        local left=(fraction-limit)*p.perishtime/drain
        if value-burn*left/TUNING.TOTAL_DAY_TIME>=Cooking.AHEAD_GAIN then risk[item.prefab]=unit end
    end,true)
    h.foodAtRisk=next(risk) and risk or nil
    return h.foodAtRisk
end

function Cooking.AheadDue(h,s)
    local job=h.cookJob
    -- A personal hunger batch has one pot. Once fed elsewhere or the
    -- ingredients are in the pot, only the native receipt remains relevant.
    if job and (job.intent=="hunger" and (job.pots[1].done
        or h.actor.components.hunger:GetPercent()>=Hunger.TOPUP)
        or job.waitingLight and (s.need~=job.stat or s.foodUrgent or s.danger or s.hounds
            or s.raid or s.flingomatic or s.playerOrder or s.moveOrder)) then
        h.cookJob,job=nil,nil
    end
    if job and job.intent~="team" then return false end
    if not aheadFree(h,s) or GetTime()<(h.cookAheadAt or 0) then return false end
    if not job and #Cooking.FreePots(h)==0 then
        -- The last free pot now holds our finished dish. Collecting it
        -- is the next step in preserving the rest of the harvest.
        if s.kitchen then s.foodAtRisk=foodAtRisk(h) end
        return false
    end
    s.foodAtRisk=foodAtRisk(h)
    return true
end

local function aheadRequests(h,rows)
    local actor=h.actor
    local requests={}
    for i,request in ipairs(Cooking.SelfRequests(actor,"hunger",Cooking.AHEAD_GAIN)) do
        requests[i]={dish=request.dish,surplus=h.foodAtRisk,preferFit=true,accept=function(outcomes,names,cost,fresh)
            if not request.accept(outcomes,names,cost,fresh) then return false end
            local raw=0
            for _,name in ipairs(names) do
                local sample=rows[name] and rows[name].sample
                local e=sample and sample:IsValid() and sample.components.edible
                if e and M.SafeFood(actor,sample) then raw=raw+math.max(0,e:GetHunger(actor)) end
            end
            for _,r in ipairs(outcomes) do
                if (M.PredictedGain(actor,r,"hunger",fresh or 1) or 0)<raw+Cooking.AHEAD_GAIN then return false end
            end
            return true
        end}
    end
    return requests
end

function Cooking.WorkAhead(h,s)
    local job=h.cookJob
    if job and job.intent~="team" then return false,"another meal is being cooked",10,"meal_pot" end
    local function valid() return h.cookJob==job and aheadFree(h,h.context or s) end
    if job then
        if Cooking.Run(h,job,valid) then return true end
        h.cookJob=nil
    end
    local pots=Cooking.FreePots(h)
    if #pots==0 then return false,"no free crock pot",10,"meal_pot" end
    local rows,left=Solver.Pantry(h)
    local round,status=Solver.Round(rows,left,pots,aheadRequests(h,rows),h,
        {source="local",reason="cook ahead",exit="dish in the ice box"},1)
    -- Only a partial search can progress on the next frame. A finished
    -- search with no executable round must yield to other household work.
    if status=="pending" then
        if h.wakeForDecision then h.wakeForDecision() end
        return "continue"
    end
    if not round then
        h.cookAheadAt=GetTime()+20
        return false,status or "batch unavailable",20,"meal_pot"
    end
    if not round.pots[1] then
        h.cookAheadAt=GetTime()+60
        return false,"nothing worth cooking ahead",60,"meal_pot"
    end
    job=Job.New("team",{pots={round.pots[1]},total=Solver.Copy(round.pots[1].need)},{label="COOK_AHEAD"})
    h.cookJob=job
    local acted,blocked=Cooking.Run(h,job,valid)
    if acted then return true end
    h.cookJob=nil
    h.cookAheadAt=GetTime()+20
    if blocked=="full" then return false,"no room for this batch",20,"storage" end
    return false,"ingredients changed",20,"meal_pot"
end

------------------------------------------------------------------------------
-- How many fresh stone fruit would let her cook a useful meal now.

function Cooking.StoneGap(h,stat)
    local raw="rock_avocado_fruit_ripe"
    if not Oracle.IsIngredient(raw) then return 0 end
    local pots=Cooking.FreePots(h)
    if #pots==0 then return 0 end
    local rows,left=Solver.Pantry(h)
    local hunger=h.actor.components.hunger
    -- This asks whether *any* dish can use the fruit. Choosing a dish
    -- in menu order belongs to the meal planner, not every frame of
    -- walking to a stone fruit pile. All self requests use the same bill.
    local requests=Cooking.SelfRequests(h.actor,stat or "hunger",stat and math.max(1,.75*hunger.max-hunger.current) or hunger.max*.5,h)
    local function possible(outcomes,names,cost)
        for _,request in ipairs(requests) do
            if request.accept(outcomes,names,cost) then return true end
        end
        return false
    end
    local base=rows[raw]
    local cache=h.stoneGap
    for extra=0,4 do
        local r,l=rows,left
        if extra>0 then
            r,l=Solver.Copy(rows),Solver.Copy(left)
            r[raw]={name=raw,count=(base and base.count or 0)+extra,sample=base and base.sample,fresh=1,
                worth=not base and 10 or nil}
            l[raw]=(left[raw] or 0)+extra
        end
        local checked={}
        for _,pot in ipairs(pots) do
            if not checked[pot.prefab] then
                checked[pot.prefab]=true
                local names,state=Solver.Batch(r,l,pot.prefab,{accept=possible})
                if state=="pending" then return cache or 0 end
                if names then h.stoneGap=extra;return extra end
            end
        end
    end
    h.stoneGap=0
    return 0
end

return Cooking
