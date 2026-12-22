local Job=require("wicker_cook_job")
-- The Guide cook order: cook the player's menu for the ice box.
--
-- Her own next meals are set aside first. From what is left she gives every
-- free crock pot one dish per pass, the player's first dish first, with the
-- cheapest four ingredients that make it (wicker_cook_solver), and repeats
-- passes until the spare ingredients make nothing more on the list. Finished
-- pots are collected and their dishes put in the ice box.
local Storage=require("wicker_inventory")
local Pins=require("wicker_dish_pins")
local Solver=require("wicker_cook_solver")
local Cooking=require("wicker_cooking")
local Cook={}

local function active(o)
    return TheWorld.components.wicker_survivor.playerOrder==o and not o.cancel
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

-- Each receipt protects the stack already carried at harvest time. Process
-- larger baselines first so depositing one dish never hides the next one.
local function portion(inv,row)
    local _,held=inv:Has(row.dish,1)
    return math.min(row.due,math.max(0,held-row.keep))
end

local function destination(h,row)
    local inv=h.actor.components.inventory
    local n=portion(inv,row)
    if n==0 then row.phase="lost";return end
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if item and item.prefab==row.dish and not item.components.inventoryitem.islockedinslot then
                local dest=Storage.Destination(h,item,n,"icebox") or Storage.Destination(h,item,n)
                if not dest then row.phase="kept";return end
                return dest,src,slot,item,n
            end
        end
    end
    row.phase="lost"
end

local function sortCarried(rows)
    table.sort(rows,function(a,b)
        if a.dish~=b.dish then return a.dish<b.dish end
        return a.keep>b.keep
    end)
end

local function deliver(h,o,rows,step)
    local dest=destination(h,step.row)
    if dest==step.entity then
        local function valid()
            return active(o) and dest:IsValid() and Storage.Usable(h,dest)
        end
        return h:atContainer(dest,function()
            local moved=false
            for _,r in ipairs(rows) do
                while r.phase=="carried" and valid() do
                    local store,src,slot,item,n=destination(h,r)
                    if store~=dest then break end
                    local put=Storage.Put(h,src,slot,item,dest,n)
                    if put<=0 then break end
                    moved=true
                    r.due,r.delivered=r.due-put,(r.delivered or 0)+put
                    if r.due==0 then r.phase="stored" end
                end
            end
            return moved
        end,valid,"CHILL_ORDERED_DISH")
    end
end

-- Plan the next round for the free pots. nil,true while the solver is still
-- working through new ingredient sets.
local function plan(h,o,stoves)
    local rows,left=Solver.Pantry(h)
    local keep,state=Cooking.SelfReserve(h,rows,left,stoves)
    if state then return nil,state end
    for name,n in pairs(keep) do left[name]=math.max(0,(left[name] or 0)-n) end
    local round,pending=Solver.Round(rows,left,stoves,Cooking.OrderRequests(o.dishes,o.pins),h,
        {source="guide",reason="cook",order=o.id,quantity=#stoves,exit="ordered pots reconciled"})
    if pending then return nil,pending end
    return #round.pots>0 and round or nil,false,rows,left
end

function Cook.Work(h,s,o)
    if not s.home then return false,"等候家园 / Waiting for a home" end
    o.cook=o.cook or {}
    local meals=TheWorld.components.wicker_survivor.meals
    local pending={}
    for _,r in pairs(meals and meals.pending or {}) do
        if r.orderId==o.id and r.orderBatch then pending[r.orderBatch]=r end
    end
    -- An early finish must not pull her away from a round in progress.
    local job=h.cookJob
    if job and (job.intent~="order" or job.orderId~=o.id) then job=nil end
    local function valid() return active(o) and h.cookJob==job end
    if job then
        if Cooking.Run(h,job,valid) then return true end
        h.cookJob=nil
    end
    if s.partialPot then return require("wicker_partial_pot").Work(h,s.partialPot) end

    local busy,soon=false,false
    local ready,carried={},{}
    for key,row in pairs(o.cook) do
        if row.phase=="carried" then
            carried[#carried+1]=row
        elseif row.phase=="cooking" then
            local r=pending[key]
            local pot=r and Ents[r.guid]
            if pot and pot:IsValid() and pot.components.stewer.product==row.dish then
                busy=true
                if pot.components.stewer:IsDone() then
                    ready[#ready+1]={row=row,receipt=r,pot=pot,distance=h.actor:GetDistanceSqToInst(pot)}
                elseif pot.components.stewer.GetTimeToCook and pot.components.stewer:GetTimeToCook()<=6
                    and not pot.components.container:IsOpenedByOthers(h.actor) and h:canReceive(row.dish) then
                    soon=true
                end
            else row.phase="lost" end
        end
    end
    -- Start the available pots together. Once collection has started, sweep
    -- the other ready pots before returning to the fridge for the next round.
    local stoves=Cooking.FreePots(h)
    if #stoves>0 and #carried==0 then
        local round,searching=plan(h,o,stoves)
        if searching and searching~="pending" then
            return false,"检查食材与锅位 / Rechecking the pantry and stoves",2,"meal_pot"
        end
        if searching then
            -- The solver's budget resets next frame. Walking away or waiting
            -- three seconds for every slice leaves the entire kitchen idle.
            if h.wakeForDecision then h.wakeForDecision();return "continue" end
            return false,"检查配方 / Checking recipes"
        end
        if round then
            job=Job.New("order",round,{orderId=o.id,label="COOK_ORDERED_DISH",started=function(receipt,p,pot)
                Job.Started(o,receipt.receipt,pot.components.stewer.product)
            end})
            h.cookJob=job
            print(string.format("[Wickerbot] COOK_ORDER round pots=%d",#round.pots))
            if Cooking.Run(h,job,valid) then return true end
            h.cookJob=nil
            if #ready==0 then return false,"检查可用食材和背包空间 / Checking ingredients and pack space" end
        end
    end
    sortCarried(carried)
    local step,status=require("robot/kitchen").Settle(h,s,o,ready,carried,soon,destination)
    if status=="budget" then return "continue" end
    if step and step.kind=="harvest" then
        local r=step.entry
        if collect(h,o,r.row,r.receipt,r.pot) then return true end
        return false,"重新检查锅和收菜回执 / Rechecking pot and receipt"
    end
    if step and step.kind=="deliver" and deliver(h,o,carried,step) then return true end
    if #carried>0 and not (soon and #ready==0 and not s.full) then
        return false,"检查剩余菜品和存放空间 / Checking remaining dishes and storage"
    end
    if #ready>0 and s.full and h:deposit() then return true end
    if busy then
        return false,string.format("等候出锅，已做 %d 锅 / Waiting for the pots, %d made",o.made or 0,o.made or 0)
    end
    if (o.made or 0)>0 then
        return "done",string.format("多余的食材已用完，共做 %d 锅 / Spare ingredients used up: %d pots made",o.made,o.made)
    end
    if #stoves==0 then return false,"等候空锅 / Waiting for an empty crock pot" end
    local rows,left=Solver.Pantry(h)
    for _,id in ipairs(o.dishes) do
        local short=o.pins and o.pins[id] and Pins.Missing(o.pins[id],left)
        if short and short~="" then
            return "failed",string.format("缺少指定食材：%s / Missing the pinned ingredients: %s",short,short)
        end
    end
    return "failed",Cook.Shortfall(o.dishes)
end

-- Name the first dishes and why they cannot be made from the spare stock.
function Cook.Shortfall(dishes)
    local names={}
    for i=1,math.min(3,#dishes) do names[#names+1]=STRINGS.NAMES[string.upper(dishes[i])] or dishes[i] end
    local list=table.concat(names,"、")
    return string.format("留出奶奶两顿饭后，多余食材做不出：%s（或只能用远超成品价值的食材） / After keeping two of her meals, the spare ingredients make none of: %s (or only by spending far more than the dish is worth)",list,list)
end

return Cook
