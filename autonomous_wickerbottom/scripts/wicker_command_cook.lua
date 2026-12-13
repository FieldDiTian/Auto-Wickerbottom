-- The Guide cook order: cook the player's menu for the ice box.
--
-- Her own next meals are set aside first. From what is left she gives every
-- free crock pot one dish per pass, the player's first dish first, with the
-- cheapest four ingredients that make it (wicker_cook_solver), and repeats
-- passes until the spare ingredients make nothing more on the list. Finished
-- pots are collected and their dishes put in the ice box.
local Storage=require("wicker_storage")
local Pins=require("wicker_dish_pins")
local Solver=require("wicker_cook_solver")
local Cooking=require("wicker_cooking")
local Cook={}

local function active(o)
    return TheWorld.components.wicker_survivor.playerOrder==o and not o.cancel
end

-- Where she takes ingredients from, in this order.
local function sourceRank(carried,source)
    if carried then return 0 end
    local p=source and source.prefab
    return p=="saltbox" and 1 or p=="icebox" and 2 or 3
end
Cook.SourceRank=sourceRank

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

-- Plan the next round for the free pots. nil,true while the solver is still
-- working through new ingredient sets.
local function plan(h,o,stoves)
    local rows,left=Solver.Pantry(h)
    local keep,state=Cooking.SelfReserve(h,rows,left,stoves)
    if state=="pending" then return nil,true end
    for name,n in pairs(keep) do left[name]=math.max(0,(left[name] or 0)-n) end
    local round,pending=Solver.Round(rows,left,stoves,Cooking.OrderRequests(o.dishes,o.pins))
    if pending then return nil,true end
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
    local job=h.cookJob
    if job and (job.intent~="order" or job.orderId~=o.id) then job=nil end
    local function valid() return active(o) and h.cookJob==job end
    if job then
        local result=Cooking.Run(h,job,valid)
        if result then return true end
        h.cookJob=nil
    end
    if s.partialPot then return require("wicker_partial_pot").Work(h,s.partialPot) end
    local stoves=Cooking.FreePots(h)
    if #stoves>0 then
        local round,searching=plan(h,o,stoves)
        if searching then return false,"检查配方 / Checking recipes" end
        if round then
            job=Cooking.NewJob("order",round,{orderId=o.id,label="COOK_ORDERED_DISH",started=function(receipt,p,pot)
                local dish=pot.components.stewer.product
                o.serial=(o.serial or 0)+1
                local key=tostring(o.serial)
                receipt.receipt.orderId,receipt.receipt.orderBatch=o.id,key
                o.cook[key]={phase="cooking",dish=dish}
                o.made=(o.made or 0)+1
            end})
            h.cookJob=job
            print(string.format("[Wickerbot] COOK_ORDER round pots=%d",#round.pots))
            if Cooking.Run(h,job,valid) then return true end
            h.cookJob=nil
            return false,"食材有变，重新规划 / Ingredients changed; planning again"
        end
    end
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
