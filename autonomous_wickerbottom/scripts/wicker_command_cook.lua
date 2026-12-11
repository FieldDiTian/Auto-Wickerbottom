local Meals=require("wicker_meals")
local Kitchen=require("wicker_kitchen")
local Storage=require("wicker_storage")
local Pins=require("wicker_dish_pins")
local Cook={}
local function active(o)
    return TheWorld.components.wicker_survivor.playerOrder==o and not o.cancel
end

local function free(h,pot)
    if not pot:IsValid() or not h:available(pot) then return false end
    local c,st=pot.components.container,pot.components.stewer
    return not st:IsDone() and not st:IsCooking() and c:IsEmpty() and not c:IsOpenedByOthers(h.actor)
end

local function selected(outcomes,wanted)
    if not outcomes or #outcomes==0 then return end
    local names,servings={},math.huge
    for _,r in ipairs(outcomes) do
        if not wanted[r.name] then return end
        names[#names+1]=r.name
        servings=math.min(servings,r.stacksize or 1)
    end
    table.sort(names)
    return names,servings
end

local function fridgeSpace(h,o)
    local cold={empty=0,merge={},stores={}}
    for _,store in ipairs(h.stores or {}) do
        local container=store.prefab=="icebox" and Storage.Usable(h,store)
        if container then
            cold.stores[store]=true
            for slot=1,container:GetNumSlots() do
                local item=container:GetItemInSlot(slot)
                if not item then cold.empty=cold.empty+1
                else
                    local stack=item.components.stackable
                    if stack and not item.components.inventoryitem.islockedinslot then
                        cold.merge[item.prefab]=(cold.merge[item.prefab] or 0)+stack:RoomLeft()
                    end
                end
            end
        end
    end
    -- Batches already paid for have first claim on fridge space.
    for id,row in pairs(o.cook) do
        if row.phase=="cooking" or row.phase=="carried" then
            local n=row.due or row.servings or 1
            local merge=cold.merge[id] or 0
            if merge<n then cold.empty=cold.empty-1 end
            cold.merge[id]=math.max(0,merge-n)
        end
    end
    return cold
end

local function roomFor(cold,outcomes,need,stock)
    local free=cold.empty
    for id,n in pairs(need or {}) do
        local e=stock[id]
        local missing=n-(e.carried or 0)
        local seen={}
        for _,u in ipairs(e.units) do
            if missing<=0 then break end
            if not u.carried and not seen[u.item] then
                seen[u.item]=true
                if cold.stores[u.source] and missing>=u.count then free=free+1 end
                missing=missing-u.count
            end
        end
    end
    if free>0 then return true end
    for _,r in ipairs(outcomes) do
        if (cold.merge[r.name] or 0)<(r.stacksize or 1) then return false end
    end
    return true
end

-- Search the four native slots as unordered multisets. Keep several choices per
-- outcome, so using the only egg in a filler slot cannot outrank a second dish.
local function search(stock,byCooker,wanted,cold,pins)
    local list={}
    for _,entry in pairs(stock) do list[#list+1]=entry end
    table.sort(list,function(a,b) return a.name<b.name end)
    local choices,steps,blocked={},0,false
    local function timeslice()
        steps=steps+1
        if steps>=70 then steps=0;coroutine.yield() end
    end
    for cooker,timeMultiplier in pairs(byCooker) do
        local batch,need={},{}
        local function visit(first,depth,cost)
            if depth==5 then
                timeslice()
                local outcomes=Kitchen.outcomes(cooker,batch)
                local names,servings=selected(outcomes,wanted)
                if not names or not Pins.Fits(batch,names,pins) then return end
                if not roomFor(cold,outcomes,need,stock) then blocked=true;return end
                local time=0
                for _,r in ipairs(outcomes) do time=math.max(time,r.cooktime or 1) end
                cost=cost+time*TUNING.BASE_COOK_TIME*timeMultiplier*.025
                local key=table.concat(names,"/")
                local group=choices[key] or {}
                choices[key]=group
                local rank=#group+1
                while rank>1 and group[rank-1].cost>cost do rank=rank-1 end
                if rank<=12 then
                    local units={}
                    for id,n in pairs(need) do units[id]=n end
                    table.insert(group,rank,{batch={unpack(batch)},need=units,names=names,cooker=cooker,cost=cost,servings=servings})
                    group[13]=nil
                end
                return
            end
            for i=first,#list do
                local e=list[i]
                local n=(need[e.name] or 0)+1
                local u=e.units[n]
                if u then
                    need[e.name],batch[depth]=n,e.name
                    visit(i,depth+1,cost+u.fresh+u.travel*.04+1/math.max(1,e.available-n+1))
                    need[e.name]=n>1 and n-1 or nil
                end
            end
        end
        visit(1,1,0)
    end
    -- Assign ingredients across the whole basket. Once a unit is allocated it
    -- cannot fund another recipe. Tied native outcomes are conservatively
    -- reserved together until the cooker tells us which dish actually won.
    local groups={}
    for key,options in pairs(choices) do groups[#groups+1]={key=key,options=options} end
    table.sort(groups,function(a,b)
        if #a.options~=#b.options then return #a.options<#b.options end
        return a.key<b.key
    end)
    local function better(a,b)
        if a.batches~=b.batches then return a.batches>b.batches end
        if a.yield~=b.yield then return a.yield>b.yield end
        return a.cost<b.cost
    end
    local best={batches=0,yield=0,cost=0}
    local function fits(c,used,outputs)
        for _,id in ipairs(c.names) do if outputs[id] then return false end end
        for id,n in pairs(c.need) do if n+(used[id] or 0)>stock[id].available then return false end end
        return true
    end
    local function allocate(c,used,outputs,sign)
        for id,n in pairs(c.need) do used[id]=(used[id] or 0)+sign*n end
        for _,id in ipairs(c.names) do outputs[id]=sign==1 or nil end
    end
    if #groups<=4 then
        local used,outputs={},{}
        local function visit(i,first,batches,yield,cost)
            timeslice()
            if i>#groups then
                local plan={first=first,batches=batches,yield=yield,cost=cost}
                if better(plan,best) then best=plan end
                return
            end
            if batches+#groups-i+1<best.batches then return end
            for _,c in ipairs(groups[i].options) do
                if fits(c,used,outputs) then
                    allocate(c,used,outputs,1)
                    visit(i+1,first or c,batches+1,yield+c.servings,cost+c.cost)
                    allocate(c,used,outputs,-1)
                end
            end
            visit(i+1,first,batches,yield,cost)
        end
        visit(1,nil,0,0,0)
    else
        -- Larger baskets retain the 64 best jointly feasible portfolios at
        -- each step to bound scheduling time and server memory.
        local beam={{used={},outputs={},batches=0,yield=0,cost=0}}
        local function copy(t)
            local out={};for k,v in pairs(t) do out[k]=v end;return out
        end
        for _,g in ipairs(groups) do
            local nextBeam={}
            for _,state in ipairs(beam) do
                nextBeam[#nextBeam+1]=state
                for _,c in ipairs(g.options) do
                    timeslice()
                    if fits(c,state.used,state.outputs) then
                        local nextState={used=copy(state.used),outputs=copy(state.outputs),first=state.first or c,
                            batches=state.batches+1,yield=state.yield+c.servings,cost=state.cost+c.cost}
                        allocate(c,nextState.used,nextState.outputs,1)
                        nextBeam[#nextBeam+1]=nextState
                    end
                end
            end
            table.sort(nextBeam,better)
            for i=#nextBeam,65,-1 do nextBeam[i]=nil end
            beam=nextBeam
        end
        best=beam[1]
    end
    return best.first,blocked
end

local function findPlan(h,o,wanted,pots,stock,cold)
    local cookers,parts={},{}
    for _,p in ipairs(pots) do cookers[p.prefab]=cookers[p.prefab] or p end
    for name in pairs(cookers) do parts[#parts+1]="pot:"..name end
    for name in pairs(wanted) do parts[#parts+1]="dish:"..name.."="..(cold.merge[name] or 0) end
    parts[#parts+1]="empty="..cold.empty
    for name,e in pairs(stock) do
        parts[#parts+1]=name.."="..e.available
        if cold.empty<=0 then
            for _,u in ipairs(e.units) do
                parts[#parts+1]=name..(cold.stores[u.source] and "cold" or "other")..u.count
            end
        end
    end
    table.sort(parts)
    local signature=table.concat(parts,"|")
    local job=h.commandCookSearch
    if not job or o.id~=job.id or job.signature~=signature then
        local multipliers={}
        for name,pot in pairs(cookers) do multipliers[name]=pot.components.stewer.cooktimemult or 1 end
        job={id=o.id,signature=signature,thread=coroutine.create(function() return search(stock,multipliers,wanted,cold,o.pins) end)}
        h.commandCookSearch=job
    end
    local function advance()
        job.timer=nil
        if h.commandCookSearch~=job then return end
        if not active(o) or not h.actor:IsValid() then h.commandCookSearch=nil;return end
        local ok,batch,blocked=coroutine.resume(job.thread)
        if not ok then error(batch) end
        if coroutine.status(job.thread)=="dead" then
            job.plan,job.blocked,job.thread=batch,blocked,nil
        elseif h.actor.DoTaskInTime then
            job.timer=h.actor:DoTaskInTime(2*FRAMES,advance)
        end
    end
    if job.thread and not job.timer then advance() end
    return job.plan,job.thread~=nil,cookers,job.blocked
end

function Cook.Harvested(receipt,ours,before,received)
    local o=TheWorld.components.wicker_survivor.playerOrder
    local row=o and o.id==receipt.orderId and o.cook and o.cook[receipt.product]
    if not row or row.phase~="cooking" then return end
    if ours and received>0 then
        row.phase,row.due,row.keep="carried",received,before
    else row.phase="taken" end
end

local function collect(h,o,id,receipt,pot)
    local st=pot.components.stewer
    local function allowed()
        return active(o) and pot:IsValid() and pot.components.stewer.product==id and st:IsDone()
            and not pot.components.container:IsOpenedByOthers(h.actor)
            and TheWorld.components.wicker_survivor.meals.pending[tostring(pot.GUID)]==receipt
    end
    if allowed() and h:canReceive(id) then
        return h:action(pot,ACTIONS.HARVEST,nil,allowed,function()
            return o.cook[id].phase=="carried"
        end,"HARVEST_ORDERED_DISH")
    end
end

local function deliver(h,o,id,row)
    local inv=h.actor.components.inventory
    local _,held=inv:Has(id,1)
    local n=math.min(row.due,math.max(0,held-row.keep))
    if n==0 then row.phase="lost";return false end
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if item and item.prefab==id and not item.components.inventoryitem.islockedinslot then
                local dest=Storage.Destination(h,item,n,"icebox")
                if dest then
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
    end
    return false
end

local function start(h,o,plan,stock,pot,wanted)
    local inv=h.actor.components.inventory
    local function available() return active(o) and free(h,pot) end
    for _,id in ipairs(plan.batch) do
        local needed=plan.need[id]
        local _,held=inv:Has(id,needed)
        if held<needed then
            for _,u in ipairs(stock[id].units) do
                if not u.carried then
                    local function shortfall()
                        local _,now=inv:Has(id,needed)
                        return math.max(0,needed-now)
                    end
                    if Meals.WithdrawIngredient(h,u.item,shortfall,available) then return true end
                end
            end
            return false
        end
    end
    return h:atContainer(pot,function()
        if not available() then return false end
        for id,n in pairs(plan.need) do if Meals.AvailableUnits(h,id)<n then return false end end
        local function accept(outcomes)
            for id in pairs(plan.need) do if Meals.AvailableUnits(h,id)<0 then return false end end
            return active(o) and selected(outcomes,wanted)~=nil and roomFor(fridgeSpace(h,o),outcomes)
        end
        if not Kitchen.cook(h.actor,pot,plan.batch,accept) then return false end
        local dish=pot.components.stewer.product
        if not dish or not wanted[dish] then return false end
        local job={plan=plan.batch}
        Kitchen.Preparing(h,job,"order")
        job.receipt.orderId=o.id
        Kitchen.Started(h,job,pot,plan.batch)
        o.cook[dish]={phase="cooking",servings=job.receipt.servings}
        h.commandCookSearch=nil
        return true
    end,available,"COOK_ORDERED_DISH")
end

function Cook.Work(h,s,o)
    if not s.home then return false,"等候家园 / Waiting for a home" end
    o.cook=o.cook or {}
    local wanted,stoves={},{}
    local waiting,storesBusy,fridge=false,false,false
    local completed,missed=0,0
    for _,store in ipairs(h.stores or {}) do
        if store.prefab=="icebox" then fridge=true end
        if store.components.container:IsOpenedByOthers(h.actor) then storesBusy=true end
    end
    local meals=TheWorld.components.wicker_survivor.meals
    local pending={}
    for _,r in pairs(meals and meals.pending or {}) do
        if r.orderId==o.id then pending[r.product]=r end
    end
    for _,id in ipairs(o.dishes) do
        local row=o.cook[id]
        if not row then wanted[id]=true
        elseif row.phase=="carried" then
            if deliver(h,o,id,row) then return true end
            if row.phase=="carried" then waiting=true end
        elseif row.phase=="cooking" then
            local r=pending[id]
            local pot=r and Ents[r.guid]
            if pot and pot:IsValid() and pot.components.stewer.product==id then
                if collect(h,o,id,r,pot) then return true end
                waiting=true
            else row.phase="lost" end
        end
        if row and row.phase=="stored" then completed=completed+1
        elseif row and (row.phase=="lost" or row.phase=="taken") then missed=missed+1 end
    end
    if not next(wanted) then
        if waiting then return false,"等候出锅、背包或冰箱空位 / Waiting for cooking or space in the pack or fridge" end
        return missed==0 and "done" or "failed",string.format("已冷藏 %d/%d 种料理 / Chilled %d of %d selected dishes",completed,#o.dishes,completed,#o.dishes)
    end
    if not fridge then return false,"等候家用冰箱 / Waiting for a home ice box" end
    if s.partialPot then return require("wicker_partial_pot").Work(h,s.partialPot) end
    for _,pot in ipairs(h.nearby or {}) do
        if Meals.IsCooker(h.actor,pot) and free(h,pot) then stoves[#stoves+1]=pot end
    end
    if #stoves==0 then return false,"等候空锅 / Waiting for an empty crock pot" end
    local _,stock=Meals.IngredientStock(h,nil,false,stoves)
    local plan,searching,pots,coldBlocked=findPlan(h,o,wanted,stoves,stock,fridgeSpace(h,o))
    if plan then return start(h,o,plan,stock,pots[plan.cooker],wanted) end
    if coldBlocked then return false,"等候冰箱空位 / Waiting for refrigerator space" end
    if searching or waiting or storesBusy then return false,"检查配方，等候锅或食材 / Checking recipes and waiting for pots or supplies" end
    for id in pairs(wanted) do
        local short=o.pins and o.pins[id] and Pins.Missing(o.pins[id],stock)
        if short and short~="" then
            return false,string.format("等待指定食材：%s，已冷藏 %d/%d 种 / Waiting for the pinned ingredients: %s, %d/%d dishes chilled",
                short,completed,#o.dishes,short,completed,#o.dishes)
        end
    end
    return false,string.format("等待剩余菜品的食材，已冷藏 %d/%d 种 / Waiting for ingredients, %d/%d dishes chilled",completed,#o.dishes,completed,#o.dishes)
end

return Cook
