local function cooking() return require("cooking") end
local Oracle = require("wicker_recipe_oracle")
-- Filling a crock pot with a chosen batch, and the receipts that follow each
-- batch of hers until it is eaten, stored, taken or lost.
local Kitchen = {}
local Partial=require("wicker_partial_pot")

-- What the cooker can make from these four ingredients (see the oracle).
function Kitchen.outcomes(cooker, ingredients)
    return (Oracle.Outcomes(cooker, ingredients))
end

function Kitchen.fresh(item)
    return item.components.perishable and item.components.perishable:GetPercent() or 1
end

local function oldestSlot(inventory, bag, prefab, keepOneItem, eligible)
    local source, slot, oldest
    local function visit(container)
        for i = 1, container:GetNumSlots() do
            local item = container:GetItemInSlot(i)
            if item and item.prefab == prefab and not item.components.inventoryitem.islockedinslot
                and (not eligible or eligible(item))
                and (item~=keepOneItem or item.components.stackable and item.components.stackable:StackSize()>1) then
                local fresh = Kitchen.fresh(item)
                if not oldest or fresh < oldest then source, slot, oldest = container, i, fresh end
            end
        end
    end
    visit(inventory)
    if bag then visit(bag) end
    return source, slot
end

-- Matches the native cook button. Keep the actual slot entities so a rejected
-- batch can release its own ingredients even if another mod changes the pot.
function Kitchen.cook(actor, pot, batch, accept, keepOneItem, eligible,h,job)
    local Spend=require("robot/resource_spend")
    local function allowed(placed)
        local ordered=Spend.Order(h,job)
        if job and job.intent=="order" and not ordered then return false end
        return Spend.Batch(h,batch,placed,ordered)
    end
    local container, inventory = pot.components.container, actor.components.inventory
    if #batch ~= 4 or not allowed(false) or not container:IsEmpty() or not container:IsOpenedBy(actor)
        or container:IsOpenedByOthers(actor) then return false end
    local bag = inventory:GetOverflowContainer()
    local placed,receipt = {}
    local tracked=Partial.Enabled(actor)
    if tracked then Partial.Finished(actor,pot) end
    local combat,health=actor.components.combat,actor.components.health
    local hit=combat and combat.lastwasattackedtime
    local hp=health and health.currenthealth
    local function ownsPot()
        return pot:IsValid() and container:IsOpenedBy(actor) and not container:IsOpenedByOthers(actor)
            and (not tracked or actor:IsValid() and actor:IsNear(pot,4) and (not combat or combat.lastwasattackedtime==hit)
                and (not health or not health:IsDead() and health.currenthealth>=hp))
    end
    for index,prefab in ipairs(batch) do
        if not ownsPot() or tracked and index>1 and not Partial.Matches(actor,pot,receipt,index-1) then break end
        local source, slot = oldestSlot(inventory,bag,prefab,keepOneItem,eligible)
        if not source then break end
        if tracked then
            local i,item,row=Partial.Transfer(actor,pot,source,slot)
            if not i then break end
            placed[i],receipt=item,row
        else
            local before={}
            for i=1,4 do before[i]=container:GetItemInSlot(i) end
            if source==inventory then inventory:MoveItemFromCountOfSlot(slot,pot,1)
            else source:MoveItemFromCountOfSlot(slot,pot,1,actor) end
            local inserted
            for i=1,4 do
                local item=container:GetItemInSlot(i)
                if not before[i] and item and item.prefab==prefab then placed[i],inserted=item,true;break end
            end
            if not inserted then break end
        end
    end
    if not pot:IsValid() then return false end
    local actual, items = {}, {}
    for i=1,4 do
        local item = container:GetItemInSlot(i)
        if item and placed[i] == item then
            actual[#actual+1], items[#items+1] = item.prefab, item
        end
    end
    local outcomes=#actual==4 and Kitchen.outcomes(pot.prefab,actual)
    if outcomes and #outcomes>0 and ownsPot() and accept(outcomes,items)
        and ownsPot() and (not tracked or Partial.Matches(actor,pot,receipt,4))
        and allowed(true) and BufferedAction(actor,pot,ACTIONS.COOK):Do()
        and (not tracked or pot:IsValid() and (pot.components.stewer:IsCooking() or pot.components.stewer:IsDone())) then
        if tracked then Partial.Finished(actor,pot) end
        print("[Wickerbot] HOUSEWORK COOK " .. tostring(pot.components.stewer.product))
        return true
    end
    if tracked then
        if receipt then Partial.Return(actor,pot,receipt,ownsPot) end
    elseif ownsPot() then
        for i,item in pairs(placed) do
            if container:GetItemInSlot(i) == item then container:MoveItemFromCountOfSlot(i,actor,1,actor) end
        end
    end
    return false
end

-- Each row follows one confirmed four-slot batch across separate scheduler
-- tasks. The saved portion contains no live entities or delayed actions.
local function clock()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end

local function state(house)
    local owner=TheWorld and TheWorld.components.wicker_survivor
    if not owner or not house.mealBase then return end
    owner.meals=owner.meals or {pending={},journal={}}
    return owner.meals
end

local function cell(pt)
    return string.format("%.0f.%.0f",pt.x*2,pt.z*2)
end

local function targetKey(base,entity)
    return base.."/"..entity.prefab.."/"..cell(entity:GetPosition())
end

local function event(s,phase,row,fields)
    local e={phase=phase,time=clock(),base=row.base,product=row.product,pot=row.pot,started=row.started,intent=row.intent}
    for k,v in pairs(fields or {}) do e[k]=v end
    if #s.journal>=48 then table.remove(s.journal,1) end
    s.journal[#s.journal+1]=e
end

function Kitchen.Withdrawal(house,store)
    local s=state(house)
    if not s then return end
    local base,started=house.mealBase,clock()
    local key=targetKey(base,store)
    return function(id,count,actualFresh)
        local elapsed=clock()-started
        event(s,"withdrew",{base=base},{source=key,item=id,units=count,freshness=actualFresh,seconds=elapsed})
    end
end

function Kitchen.Preparing(house,job,stat)
    local s=state(house)
    if not s or job.receipt then return end
    job.receipt={base=house.mealBase,started=clock(),intent=stat or "team"}
    if s.preparing and s.preparing~=job.receipt then event(s,"replanned",s.preparing) end
    s.preparing=job.receipt
    event(s,"preparing",job.receipt,{ingredients={unpack(job.plan)}})
end

local function clearWatch(pot,watch)
    local st=pot.components.stewer
    if st and st.Harvest==watch.handler then st.Harvest=watch.original end
    watch.active=false
    if pot._wickerMealWatch==watch then pot._wickerMealWatch=nil end
end

local function removeReceipt(house,s,food,reason)
    local row=house.mealReceipts and house.mealReceipts[food]
    if not row then return end
    if reason then event(s,reason,row) end
    if s.held then s.held[tostring(food.GUID)]=nil end
    house.mealReceipts[food]=nil
    local callbacks=food._wickerMealReceipt
    if callbacks then
        for name,fn in pairs(callbacks) do food:RemoveEventCallback(name,fn) end
        food._wickerMealReceipt=nil
    end
    return row
end

local function keepReceipt(house,s,food,row)
    house.mealReceipts=house.mealReceipts or setmetatable({},{__mode="k"})
    house.mealReceipts[food]=row
    s.held=s.held or {}
    s.held[tostring(food.GUID)]=row
    local function stacked(_,data)
        if data and data.oldstacksize and data.stacksize and data.stacksize>data.oldstacksize then removeReceipt(house,s,food,"merged_with_other_food") end
    end
    local function moved()
        if food.components.inventoryitem:GetGrandOwner()~=house.actor then removeReceipt(house,s,food,"food_left_inventory") end
    end
    local function gone() removeReceipt(house,s,food,"food_removed") end
    food._wickerMealReceipt={stacksizechange=stacked,onputininventory=moved,ondropped=gone,onremove=gone}
    for name,fn in pairs(food._wickerMealReceipt) do food:ListenForEvent(name,fn) end
end

local function watch(house,s,row,pot)
    if pot._wickerMealWatch and pot._wickerMealWatch.row==row and pot._wickerMealWatch.actor==house.actor then return end
    if pot._wickerMealWatch then clearWatch(pot,pot._wickerMealWatch) end
    local st=pot.components.stewer
    if not st or not st.Harvest then return end
    local w={row=row,actor=house.actor,original=st.Harvest,active=true}
    pot._wickerMealWatch=w
    -- The native stewer callback omits the harvester. The native Harvest method
    -- receives the doer and returns true after the product has been transferred.
    w.handler=function(self,doer,...)
        if not w.active then return w.original(self,doer,...) end
        local matches=self:IsDone() and self.product==row.product
        local inv=doer and doer.components.inventory
        local _,before
        if matches and inv then _,before=inv:Has(row.product,1) end
        local ok=w.original(self,doer,...)
        if not matches or not ok or self.product~=nil then return ok end
        local after
        if inv then _,after=inv:Has(row.product,1) end
        local received=before and after and after-before or 0
        local ours=doer==house.actor
        local teammate=not ours and doer and doer:HasTag("player")
        if row.orderId then
            require("wicker_cook_job").Harvested(TheWorld.components.wicker_survivor.playerOrder,row,ours,before or 0,received)
        end
        local phase=received>0 and (ours and "collected" or teammate and "taken_by_player") or "harvest_unattributed"
        if not phase then phase="harvest_unattributed" end
        event(s,phase,row,{units=received})
        if ours and received>0 and not row.disrupted then
            if before==0 and row.intent~="team" and row.intent~="ration" and not row.orderId then
                local food=inv:FindItem(function(item) return item.prefab==row.product end)
                if food then keepReceipt(house,s,food,row) end
            end
        end
        s.pending[tostring(pot.GUID)]=nil
        clearWatch(pot,w)
        return ok
    end
    st.Harvest=w.handler
end

function Kitchen.Started(house,job,pot,ingredients)
    local s=state(house)
    if not s or not job.receipt then return end
    local st=pot.components.stewer
    if not st.product or not (st:IsCooking() or st:IsDone()) then return end
    local row=job.receipt
    row.guid,row.product,row.pot=pot.GUID,st.product,targetKey(row.base,pot)
    row.cookedAt=clock()
    row.readyAt=row.cookedAt+math.max(0,st:GetTimeToCook())
    local recipe=cooking().GetRecipe(pot.prefab,st.product)
    row.servings=recipe and recipe.stacksize or 1
    if s.preparing==row then s.preparing=nil end
    s.pending[tostring(row.guid)]=row
    event(s,"cooking",row,{ingredients=ingredients,readyAt=row.readyAt})
    watch(house,s,row,pot)
end

function Kitchen.Eating(house,item)
    local s=state(house)
    if s then house.mealEating={item=item,started=clock(),base=house.mealBase} end
end

local function onEat(house,data)
    local s=state(house)
    if not s or not data or not data.food then return end
    local eating=house.mealEating
    local food=data.food
    house.mealEating=nil
    if eating and eating.item==food then
        event(s,"ate",{base=eating.base,product=food.prefab},{seconds=clock()-eating.started})
    end
    local row=removeReceipt(house,s,food)
    if row then
        event(s,"batch_eaten",row,{seconds=clock()-row.started})
    end
end

function Kitchen.Observe(house,home,isCooker)
    house.mealBase=home and "kitchen/"..cell(home) or nil
    local s=state(house)
    if not s then return end
    TheWorld.components.wicker_survivor._mealHouse=house
    house.mealAnyPot,house.mealFreePot,house.mealPendingSeconds=false,false,nil
    if not house.mealListening then
        house.actor:ListenForEvent("oneat",function(_,data) onEat(house,data) end)
        house.mealListening=true
    end
    if s.wait and s.wait.base~=house.mealBase then event(s,"home_changed",s.wait); s.wait=nil end
    for _,pot in ipairs(house.nearby or {}) do
        local row=s.pending[tostring(pot.GUID)]
        if row then
            local st=pot.components.stewer
            if st and st.product==row.product and (st:IsDone() or st:IsCooking()) then
                watch(house,s,row,pot)
                if not row.ready and st:IsDone() then row.ready=true; event(s,"ready",row) end
            else
                local spoiled=st and st.spoiledproduct and st.product==st.spoiledproduct
                event(s,spoiled and "spoiled" or "product_unavailable",row)
                s.pending[tostring(pot.GUID)]=nil
                if pot._wickerMealWatch then clearWatch(pot,pot._wickerMealWatch) end
            end
        end
        if isCooker(house.actor,pot) then
            house.mealAnyPot=true
            local st,c=pot.components.stewer,pot.components.container
            if not c:IsOpenedByOthers(house.actor) then
                if not st:IsDone() and not st:IsCooking() and c:IsEmpty() then
                    house.mealFreePot=true
                    if s.wait then
                        event(s,"pot_available",s.wait,{seconds=clock()-s.wait.started})
                        s.wait=nil
                    end
                elseif row and (st:IsCooking() or st:IsDone()) and row.intent~="team" then
                    local seconds=st:IsCooking() and math.max(0,st:GetTimeToCook()) or 0
                    house.mealPendingSeconds=math.min(house.mealPendingSeconds or math.huge,seconds)
                end
            end
        end
    end
    for id,row in pairs(s.pending) do
        if not Ents[row.guid] then event(s,"pot_removed",row); s.pending[id]=nil end
    end
    for food in pairs(house.mealReceipts or {}) do
        if not food:IsValid() or food.components.inventoryitem:GetGrandOwner()~=house.actor then
            removeReceipt(house,s,food,"food_left_inventory")
        end
    end
end

function Kitchen.Task(owner,eventName,task,reason)
    local s=owner.meals
    if not s then return end
    local emergency=task.tier==5 and (eventName=="selected" or eventName=="resumed")
    if not emergency and (eventName~="interrupted" and eventName~="failed"
        or task.id~="self_meal") then return end
    if s.preparing then
        s.preparing.disrupted=true
        event(s,reason or eventName,s.preparing)
        s.preparing=nil
    end
    if s.wait then s.wait.disrupted=true end
    if owner._mealHouse then owner._mealHouse.mealEating=nil end
    for _,row in pairs(s.pending) do
        if emergency or row.intent~="team" and task.id=="self_meal" then row.disrupted=true end
    end
    for _,row in pairs(s.held or {}) do row.disrupted=true end
end

function Kitchen.Refs(owner)
    local refs={}
    for _,row in pairs(owner.meals and owner.meals.pending or {}) do refs[#refs+1]=row.guid end
    if owner.meals then Partial.Refs(owner.meals,refs) end
    return refs
end

function Kitchen.Restore(owner,entities)
    local s=owner.meals
    if not s then return end
    Partial.Restore(s,entities)
    if s.preparing then event(s,"world_reload",s.preparing); s.preparing=nil end
    if s.wait then event(s,"world_reload",s.wait); s.wait=nil end
    for _,row in pairs(s.held or {}) do event(s,"held_at_reload",row) end
    s.held=nil
    local pending={}
    for _,row in pairs(s.pending) do
        local ref=entities[row.guid]
        local pot=ref and ref.entity
        local st=pot and pot.components.stewer
        if st and st.product==row.product then
            row.guid,row.disrupted=pot.GUID,true
            pending[tostring(row.guid)]=row
        else event(s,"missing_after_reload",row) end
    end
    s.pending=pending
end

return Kitchen
