-- The original bookstation repairs the actual item in its container over time.
local Reasons=require("robot/reasons")
local Storage=require("wicker_inventory")
local Dark=require("wicker_dark")
local Shelf={}

function Shelf.IsHome(h,station,home)
    return home and station and station.prefab=="bookstation" and Storage.AtHome(h,station,home)
end

local function heldSlot(actor,book)
    if not book:IsValid() or not book.components.inventoryitem or book.components.inventoryitem:GetGrandOwner()~=actor then return end
    local inv=actor.components.inventory
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        local slot=src:GetItemSlot(book)
        if slot then return src,slot end
    end
end

function Shelf.Mark(owner,book,source,used,order)
    owner.bookLoans=owner.bookLoans or {}
    local row=owner.bookLoans[book] or {}
    if source and source.prefab=="bookstation" then
        local p=source:GetPosition()
        row.x,row.z=p.x,p.z
    end
    row.used=used or row.used
    row.order=order or row.order
    owner.bookLoans[book]=row
end

-- Items inside the synthetic player's saved inventory belong to that player
-- record. Its exact slot, including the overflow bag, resolves after Attach.
function Shelf.Save(owner)
    if owner.savedBookLoans or not owner.actor or not owner.actor:IsValid() then return owner.savedBookLoans end
    local actor,result=owner.actor,{}
    for book,row in pairs(owner.bookLoans or {}) do
        local src,slot=heldSlot(actor,book)
        if src then result[#result+1]={name=book.prefab,slot=slot,overflow=src~=actor.components.inventory,x=row.x,z=row.z,used=row.used,order=row.order} end
    end
    return #result>0 and result or nil
end
function Shelf.Load(owner,data)
    owner.savedBookLoans=data
end
function Shelf.Attach(owner,actor)
    for _,row in ipairs(owner.savedBookLoans or {}) do
        local src=actor.components.inventory
        if row.overflow then src=src:GetOverflowContainer() end
        local v=src and src:GetItemInSlot(row.slot)
        if v and v.prefab==row.name and heldSlot(actor,v) then
            Shelf.Mark(owner,v,nil,row.used,row.order)
            owner.bookLoans[v].x,owner.bookLoans[v].z=row.x,row.z
        end
    end
    owner.savedBookLoans=nil
end

function Shelf.Loans(h)
    local owner=TheWorld.components.wicker_survivor
    local loans=owner.bookLoans or {}
    for book in pairs(loans) do if not heldSlot(h.actor,book) then loans[book]=nil end end
    return loans
end

function Shelf.Unclaimed(h,book,station)
    if not book:IsValid() or not book.components.inventoryitem or book.components.inventoryitem.islockedinslot then return false end
    for _,p in ipairs(AllPlayers) do
        if p~=h.actor and p:IsValid() then
            local a=p:GetBufferedAction()
            if a and (a.invobject==book or a.target==book or station and a.target==station) then return false end
        end
    end
    return true
end

local function accepts(h,s,v,book)
    if not Shelf.IsHome(h,v,s.home) or not h:available(v) or not Shelf.Unclaimed(h,book,v) then return false end
    local c=v.components.container
    return c and c.canbeopened~=false and not c.readonlycontainer and not c:IsOpenedByOthers(h.actor)
        and c:CanTakeItemInSlot(book,nil) and c:CanAcceptCount(book,1)>=1 and Dark.WorkAccess(h.actor,v)
end

local function spare(h,book)
    local owner=TheWorld.components.wicker_survivor
    local o=h.playerOrder
    return book.components.book and book.components.finiteuses
        and not (owner and owner.bookLoans and owner.bookLoans[book])
        and not (o and o.book==book.prefab)
        and not (h.bookChoice and h.bookChoice.best and h.bookChoice.best.entity==book)
        and require("wicker_book_catalog").Rules[book.prefab] and h:available(book)
end

function Shelf.Tidy(h,rows,incoming)
    local s={home=h.materialHome}
    local best
    for _,r in ipairs(rows) do
        if spare(h,r.item) and (not incoming or r.src:CanTakeItemInSlot(incoming,r.slot)) then
            for _,v in ipairs(h.nearby or {}) do
                if v.prefab=="bookstation" and accepts(h,s,v,r.item) then
                    local d=math.sqrt(h.actor:GetDistanceSqToInst(v))
                    if not best or d<best.distance then
                        best={book=r.item,item=r.item,entity=v,tidy=true,makesRoom=true,freesSlot=true,count=1,distance=d}
                    end
                end
            end
        end
    end
    return best
end

-- Return a used loan first, or an unread loan when its planned cast is no
-- longer useful. A full, moved or currently occupied shelf can be bypassed.
function Shelf.Observe(h,s,chosen,order)
    if not s.home or s.danger or s.hounds or h.actor:HasTag("playerghost") then return end
    local best,bestRank,distance
    local options={}
    local loans=Shelf.Loans(h)
    local function inspect(book)
        local row=loans[book]
        if order and (not row or row.order~=order) then return end
        if chosen and chosen.entity==book and (not row or not row.used) then return end
        local f=book.components.finiteuses
        if not book.components.book or not f or not row and (f:GetPercent()>=1 or chosen)
            or not h:available(book) or not require("wicker_book_catalog").Rules[book.prefab] then return end
        for _,station in ipairs(h.nearby or {}) do
            if station.prefab=="bookstation" and accepts(h,s,station,book) then
                local p=station:GetPosition()
                local rank=row and (row.used and 4 or 2) or 0
                if row and row.x and (p.x-row.x)^2+(p.z-row.z)^2<1 then rank=rank+1 end
                local d=h.actor:GetDistanceSqToInst(station)
                local option={phase="shelve_book",entity=station,book=book,tier=row and 2 or 1,urgency=row and 88 or 27,
                    distance=math.sqrt(d),eta=2,rank=rank,cost="one bookcase slot",goal="return a book for native repair",
                    reason="return "..book.prefab.." to the home bookcase"}
                options[#options+1]=option
                if not best or rank>bestRank or rank==bestRank and d<distance then best,bestRank,distance=option,rank,d end
            end
        end
    end
    local inv=h.actor.components.inventory
    for _,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local v=src:GetItemInSlot(slot)
            if v and v.components.book then inspect(v) end
        end
    end
    if best then
        local result={}
        for k,v in pairs(best) do result[k]=v end
        result.options,result.orderId=options,order
        return result
    end
end

function Shelf.Work(h,s,plan)
    if h.context and h.context.world and plan.options then
        local selected,status=require("robot/reading").Return(h,h.context,plan.options,plan.orderId)
        if not selected then return status=="budget" and "continue" or false end
        plan=selected
    end
    local book,station=plan.book,plan.entity
    local function carried()
        if s.danger or s.hounds then Reasons.Say("danger_near",{book=book}) return end
        if not accepts(h,s,station,book) then Reasons.Say("shelf_does_not_take_book",{book=book,container=station}) return end
        if plan.tidy and not spare(h,book) then Reasons.Say("book_kept_at_hand",{book=book}) return end
        local src,slot=heldSlot(h.actor,book)
        if not src then Reasons.Say("book_not_held",{book=book}) end
        return src,slot
    end
    return h:atContainer(station,function()
        local src,slot=carried()
        if not src then return false end
        if src==h.actor.components.inventory then src:MoveItemFromCountOfSlot(slot,station,1)
        else src:MoveItemFromCountOfSlot(slot,station,1,h.actor) end
        local moved=book:IsValid() and book.components.inventoryitem.owner==station and station.components.container:GetItemSlot(book)~=nil
        if moved then
            if plan.tidy then h.unloadUntil=GetTime()+12 end
            local loans=TheWorld.components.wicker_survivor.bookLoans
            if loans then loans[book]=nil end
            print(string.format("[Wickerbot] BOOK_SHELVED %s guid=%d uses=%.2f",book.prefab,book.GUID,book.components.finiteuses:GetUses()))
        end
        return moved
    end,function() return carried()~=nil end,"SHELVE_BOOK")
end
return Shelf
