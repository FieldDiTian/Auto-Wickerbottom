-- The Guide cook order: cook the listed dishes, highest priority (first in the
-- list) first, until the usable ingredients at home run out.
--
-- Each round plans every free crock pot at once against one shared count of
-- ingredients, gathers everything in one pass (her pack first, then the salt
-- box, then the ice box, then other home containers), fills the pots and
-- moves on. Finished pots are collected and their dishes put in the ice box.
-- The order ends when no listed dish can be made and nothing is cooking.
local Meals=require("wicker_meals")
local Kitchen=require("wicker_kitchen")
local Storage=require("wicker_storage")
local Pins=require("wicker_dish_pins")
local Cook={}
local KEEP=16 -- cheapest ingredient sets kept per dish and cooker

local function active(o)
    return TheWorld.components.wicker_survivor.playerOrder==o and not o.cancel
end

local function free(h,pot)
    if not pot:IsValid() or not h:available(pot) then return false end
    local c,st=pot.components.container,pot.components.stewer
    return not st:IsDone() and not st:IsCooking() and c:IsEmpty() and not c:IsOpenedByOthers(h.actor)
end

-- Where she takes ingredients from, in this order.
local function sourceRank(carried,source)
    if carried then return 0 end
    local p=source and source.prefab
    return p=="saltbox" and 1 or p=="icebox" and 2 or 3
end
Cook.SourceRank=sourceRank

-- A set of four is usable when every dish the pot could pick from it is on
-- the list. It counts as the highest-priority one of them.
local function rankOf(outcomes,priority)
    if not outcomes or #outcomes==0 then return end
    local best,names=nil,{}
    for _,r in ipairs(outcomes) do
        local p=priority[r.name]
        if not p then return end
        names[#names+1]=r.name
        if not best or p<best then best=p end
    end
    return best,names
end

-- Enumerate the four-ingredient sets the stock allows, per cooker type, and
-- keep the cheapest per dish: ingredients nearer the front of the source order
-- and closer to spoiling cost less.
local function search(stock,cookers,priority,pins)
    local list={}
    for _,e in pairs(stock) do list[#list+1]=e end
    table.sort(list,function(a,b) return a.name<b.name end)
    local found,steps={},0
    for cooker in pairs(cookers) do
        local per={}
        found[cooker]=per
        local batch,need={},{}
        local function visit(first,depth,cost)
            if depth==5 then
                steps=steps+1
                if steps>=200 then steps=0;coroutine.yield() end
                local rank,names=rankOf(Kitchen.outcomes(cooker,batch),priority)
                if not rank or not Pins.Fits(batch,names,pins) then return end
                local group=per[rank] or {}
                per[rank]=group
                local at=#group+1
                while at>1 and group[at-1].cost>cost do at=at-1 end
                if at<=KEEP then
                    local units={}
                    for id,n in pairs(need) do units[id]=n end
                    table.insert(group,at,{batch={unpack(batch)},need=units,cost=cost})
                    group[KEEP+1]=nil
                end
                return
            end
            for i=first,#list do
                local e=list[i]
                local n=(need[e.name] or 0)+1
                local u=e.units[n]
                if u and n<=e.available then
                    need[e.name],batch[depth]=n,e.name
                    visit(i,depth+1,cost+sourceRank(u.carried,u.source)+u.fresh)
                    need[e.name]=n>1 and n-1 or nil
                end
            end
        end
        visit(1,1,0)
    end
    return found
end

local function fits(c,left)
    for id,n in pairs(c.need) do if n>(left[id] or 0) then return false end end
    return true
end

local function take(c,left,sign)
    for id,n in pairs(c.need) do left[id]=(left[id] or 0)-sign*n end
end

-- How many more batches the stock still makes, highest priority first.
local function more(per,left,dishes,limit)
    local made,taken=0,{}
    while made<limit do
        local pick
        for rank=1,#dishes do
            for _,c in ipairs(per[rank] or {}) do
                if fits(c,left) then pick=c;break end
            end
            if pick then break end
        end
        if not pick then break end
        take(pick,left,1)
        taken[#taken+1]=pick
        made=made+1
    end
    for _,c in ipairs(taken) do take(c,left,-1) end
    return made
end

-- Give every free pot the highest-priority dish the remaining stock allows.
-- Among the ways to make that dish, pick the one that leaves the stock able
-- to make the most further batches, so a scarce ingredient is not spent where
-- a common one would do.
local function allocate(found,pots,stock,dishes)
    local left={}
    for id,e in pairs(stock) do left[id]=e.available end
    local round={pots={},total={}}
    for _,pot in ipairs(pots) do
        local per=found[pot.prefab] or {}
        local pick
        for rank=1,#dishes do
            local best
            for _,c in ipairs(per[rank] or {}) do
                if fits(c,left) then
                    take(c,left,1)
                    local after=more(per,left,dishes,12)
                    take(c,left,-1)
                    if not best or after>best then pick,best=c,after end
                end
            end
            if pick then break end
        end
        if pick then
            take(pick,left,1)
            for id,n in pairs(pick.need) do round.total[id]=(round.total[id] or 0)+n end
            round.pots[#round.pots+1]={guid=pot.GUID,batch={unpack(pick.batch)},need=pick.need}
        end
    end
    return #round.pots>0 and round or nil
end

local function plan(h,o,pots,stock,priority)
    local parts={}
    for _,p in ipairs(pots) do parts[#parts+1]="pot:"..p.GUID end
    for name,e in pairs(stock) do parts[#parts+1]=name.."="..e.available end
    table.sort(parts)
    local signature=table.concat(parts,"|")
    local job=h.commandCookSearch
    if not job or o.id~=job.id or job.signature~=signature then
        local cookers={}
        for _,p in ipairs(pots) do cookers[p.prefab]=true end
        job={id=o.id,signature=signature,thread=coroutine.create(function() return search(stock,cookers,priority,o.pins) end)}
        h.commandCookSearch=job
    end
    local function advance()
        job.timer=nil
        if h.commandCookSearch~=job then return end
        if not active(o) or not h.actor:IsValid() then h.commandCookSearch=nil;return end
        local ok,found=coroutine.resume(job.thread)
        if not ok then error(found) end
        if coroutine.status(job.thread)=="dead" then
            job.found,job.thread=found,nil
        elseif h.actor.DoTaskInTime then
            job.timer=h.actor:DoTaskInTime(2*FRAMES,advance)
        end
    end
    if job.thread and not job.timer then advance() end
    if job.thread then return nil,true end
    return allocate(job.found,pots,stock,o.dishes),false
end

function Cook.Harvested(receipt,ours,before,received)
    local o=TheWorld.components.wicker_survivor.playerOrder
    local row=o and o.id==receipt.orderId and o.cook and receipt.orderBatch and o.cook[receipt.orderBatch]
    if not row or row.phase~="cooking" then return end
    if ours and received>0 then
        row.phase,row.due,row.keep="carried",received,before
    else row.phase="taken" end
end

local function collect(h,o,row,receipt,pot)
    local st=pot.components.stewer
    local function allowed()
        return active(o) and pot:IsValid() and st.product==row.dish and st:IsDone()
            and not pot.components.container:IsOpenedByOthers(h.actor)
            and TheWorld.components.wicker_survivor.meals.pending[tostring(pot.GUID)]==receipt
    end
    if allowed() and h:canReceive(row.dish) then
        return h:action(pot,ACTIONS.HARVEST,nil,allowed,function()
            return row.phase=="carried"
        end,"HARVEST_ORDERED_DISH")
    end
end

-- Put a collected dish in the ice box, or any home container with room.
-- With nowhere to put it she keeps it.
local function deliver(h,o,row)
    local id=row.dish
    local inv=h.actor.components.inventory
    local _,held=inv:Has(id,1)
    local n=math.min(row.due,math.max(0,held-row.keep))
    if n==0 then row.phase="lost";return false end
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if item and item.prefab==id and not item.components.inventoryitem.islockedinslot then
                local dest=Storage.Destination(h,item,n,"icebox") or Storage.Destination(h,item,n)
                if not dest then row.phase="kept";return false end
                return h:atContainer(dest,function()
                    local _,now=inv:Has(id,1)
                    local count=math.min(row.due,math.max(0,now-row.keep))
                    local moved=count>0 and Storage.Put(h,src,slot,item,dest,count) or 0
                    if moved<=0 then return false end
                    row.due,row.delivered=row.due-moved,(row.delivered or 0)+moved
                    if row.due==0 then row.phase="stored" end
                    return true
                end,function() return active(o) and Storage.Usable(h,dest) and item:IsValid() and src:GetItemInSlot(slot)==item end,
                "CHILL_ORDERED_DISH")
            end
        end
    end
    row.phase="lost"
    return false
end

-- Take what the round still lacks from the next stack in source order.
-- Returns true while walking, false when everything is in her inventory and
-- nil when an ingredient is gone (the round is planned again).
local function gather(h,o,round)
    local inv=h.actor.components.inventory
    local ids={}
    for id in pairs(round.total) do ids[#ids+1]=id end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local total=round.total[id]
        local _,held=inv:Has(id,1)
        if held<total then
            local best,bestRank,bestFresh
            h:eachStock(function(item,carried)
                if carried or item.prefab~=id or item.components.inventoryitem.islockedinslot then return end
                local owner=item.components.inventoryitem.owner
                if not owner or not h:available(owner) then return end
                local rank,fresh=sourceRank(false,owner),Kitchen.fresh(item)
                if not best or rank<bestRank or rank==bestRank and fresh<bestFresh then best,bestRank,bestFresh=item,rank,fresh end
            end)
            if not best then return nil end
            local function shortfall()
                local _,now=inv:Has(id,1)
                return math.max(0,total-now)
            end
            if Meals.WithdrawIngredient(h,best,shortfall,function() return active(o) end) then return true end
            return nil
        end
    end
    return false
end

-- A pot that is filled or lost no longer needs its share of the round.
local function settle(round,p)
    if p.done then return end
    p.done=true
    for id,n in pairs(p.need) do round.total[id]=math.max(0,(round.total[id] or 0)-n) end
end

local function fill(h,o,round,priority)
    local inv=h.actor.components.inventory
    for _,p in ipairs(round.pots) do
        local pot=not p.done and Ents[p.guid]
        if not p.done and (not pot or not free(h,pot)) then settle(round,p) end
        if pot and not p.done then
            local function available() return active(o) and free(h,pot) end
            return h:atContainer(pot,function()
                if not available() then return false end
                for id,n in pairs(p.need) do if not inv:Has(id,n) then return false end end
                local function accept(outcomes)
                    for id in pairs(p.need) do if Meals.AvailableUnits(h,id)<0 then return false end end
                    return active(o) and rankOf(outcomes,priority)~=nil
                end
                if not Kitchen.cook(h.actor,pot,p.batch,accept) then return false end
                settle(round,p)
                local dish=pot.components.stewer.product
                if not dish or not priority[dish] then return true end
                o.serial=(o.serial or 0)+1
                local key=tostring(o.serial)
                local job={plan=p.batch}
                Kitchen.Preparing(h,job,"order")
                job.receipt.orderId,job.receipt.orderBatch=o.id,key
                Kitchen.Started(h,job,pot,p.batch)
                o.cook[key]={phase="cooking",dish=dish}
                o.made=(o.made or 0)+1
                print(string.format("[Wickerbot] COOK_ORDER pot %d/%d %s",o.made,#round.pots,dish))
                return true
            end,available,"COOK_ORDERED_DISH")
        end
    end
    return false
end

function Cook.Work(h,s,o)
    if not s.home then return false,"等候家园 / Waiting for a home" end
    o.cook=o.cook or {}
    local priority={}
    for i,id in ipairs(o.dishes) do priority[id]=i end
    local meals=TheWorld.components.wicker_survivor.meals
    local pending={}
    for _,r in pairs(meals and meals.pending or {}) do
        if r.orderId==o.id and r.orderBatch then pending[r.orderBatch]=r end
    end
    -- Collect finished pots and put the dishes away first: that frees pots.
    local busy=false
    local keys={}
    for key in pairs(o.cook) do keys[#keys+1]=key end
    table.sort(keys,function(a,b) return tonumber(a)<tonumber(b) end)
    for _,key in ipairs(keys) do
        local row=o.cook[key]
        if row.phase=="carried" then
            if deliver(h,o,row) then return true end
            if row.phase=="carried" then busy=true end
        elseif row.phase=="cooking" then
            local r=pending[key]
            local pot=r and Ents[r.guid]
            if pot and pot:IsValid() and pot.components.stewer.product==row.dish then
                if pot.components.stewer:IsDone() and collect(h,o,row,r,pot) then return true end
                busy=true
            else row.phase="lost" end
        end
    end
    -- Gather and fill the current round.
    local round=h.cookRound
    if round and round.orderId~=o.id then round,h.cookRound=nil,nil end
    if round then
        local walking=gather(h,o,round)
        if walking then return true end
        if walking==nil then h.cookRound=nil
        elseif fill(h,o,round,priority) then return true
        else h.cookRound=nil end
    end
    if s.partialPot then return require("wicker_partial_pot").Work(h,s.partialPot) end
    local stoves={}
    for _,pot in ipairs(h.nearby or {}) do
        if Meals.IsCooker(h.actor,pot) and free(h,pot) then stoves[#stoves+1]=pot end
    end
    table.sort(stoves,function(a,b)
        local da,db=h.actor:GetDistanceSqToInst(a),h.actor:GetDistanceSqToInst(b)
        return da==db and a.GUID<b.GUID or da<db
    end)
    if #stoves>0 then
        local _,stock=Meals.IngredientStock(h,nil,false,stoves)
        local nextRound,searching=plan(h,o,stoves,stock,priority)
        if searching then return false,"检查配方 / Checking recipes" end
        if nextRound then
            nextRound.orderId=o.id
            h.cookRound=nextRound
            h.commandCookSearch=nil
            print(string.format("[Wickerbot] COOK_ORDER round pots=%d",#nextRound.pots))
            local walking=gather(h,o,nextRound)
            if walking then return true end
            if walking==false and fill(h,o,nextRound,priority) then return true end
            h.cookRound=nil
            return false,"食材有变，重新规划 / Ingredients changed; planning again"
        end
    end
    if busy then
        return false,string.format("等候出锅，已做 %d 锅 / Waiting for the pots, %d made",o.made or 0,o.made or 0)
    end
    if (o.made or 0)>0 then
        return "done",string.format("家里能用的食材已用完，共做 %d 锅 / Usable ingredients used up: %d pots made",o.made,o.made)
    end
    if #stoves==0 then return false,"等候空锅 / Waiting for an empty crock pot" end
    for id in pairs(priority) do
        local short=o.pins and o.pins[id] and Pins.Missing(o.pins[id],select(2,Meals.IngredientStock(h,nil,false,stoves)))
        if short and short~="" then
            return "failed",string.format("缺少指定食材：%s / Missing the pinned ingredients: %s",short,short)
        end
    end
    return "failed","家里的食材做不出单子上的料理 / No ingredients at home for any listed dish"
end

return Cook
