-- When a Guide read order names a book she has no usable copy of, she makes
-- one first. The stock builder, recipe and tech tree make the book. Her
-- planner fetches ingredients from home stores and crafts sub-ingredients
-- (papyrus, a feather pencil). An upgraded book takes its base copy from the
-- home bookcase. The new copy is read for the order and then shelved.
local Books=require("wicker_book_catalog")
local Shelf=require("wicker_book_shelf")
local Dark=require("wicker_dark")
local Order=require("wicker_book_order")
local current=Order.Current
local Craft={Allows=Order.Allows}

local function name(prefab) return STRINGS.NAMES[prefab:upper()] or prefab end
function Craft.IsBook(prefab)
    return type(prefab)=="string" and Books.Rules[prefab]~=nil and GetValidRecipe(prefab)~=nil
end

-- Builder:DoBuild pushes builditem with the product before the item lands in
-- her inventory. Record it once; a base book crafted on the way does not count.
-- The order owns the new copy, so it goes back to the bookcase after the read.
local function watch(actor)
    if actor._wickerBookCraftWatch then return end
    actor._wickerBookCraftWatch=true
    actor:ListenForEvent("builditem",function(_,data)
        local o,owner=current()
        local item=data and data.item
        if o and item and item.prefab==o.book then
            o.made,o.crafting=true,nil
            Shelf.Mark(owner,item,nil,false,o.id)
            print(string.format("[Wickerbot] BOOK_CRAFTED %s order=%d",item.prefab,o.id))
        end
    end)
end

-- Supply all accessible base copies to the complete recipe search. A
-- shelf transfer is possible only along a feasible, permitted build path.
local function baseCopies(h,s,o)
    local rows={}
    local counts=h:counts()
    for _,ing in ipairs(GetValidRecipe(o.book).ingredients or {}) do
        if Books.Rules[ing.type] and (counts[ing.type] or 0)<ing.amount then
            local copies={}
            for _,v in ipairs(h.nearby or {}) do
                local c=Shelf.IsHome(h,v,s.home) and v.components.container
                if c and not c:IsOpenedByOthers(h.actor) and Dark.WorkAccess(h.actor,v) then
                    for _,b in pairs(c.slots) do
                        if b.prefab==ing.type and Shelf.Unclaimed(h,b,v) then
                            local f=b.components.finiteuses
                            copies[#copies+1]={kind="shelf",entity=v,book=b,uses=f and f:GetUses() or 0}
                        end
                    end
                end
            end
            if #copies>0 then rows[ing.type]=copies end
        end
    end
    local function take(p)
        local station,book=p.entity,p.book
        local function valid()
            return current()==o and not o.cancel and station:IsValid() and book:IsValid()
                and book.components.inventoryitem.owner==station and Shelf.Unclaimed(h,book,station)
                and Dark.WorkAccess(h.actor,station) and not station.components.container:IsOpenedByOthers(h.actor)
                and (h:counts()[book.prefab] or 0)==0
        end
        return h:atContainer(station,function()
            local c=station.components.container
            local slot=valid() and c:GetItemSlot(book)
            if not slot or h.actor.components.inventory:CanAcceptCount(book,1)<=0 then return false end
            c:MoveItemFromCountOfSlot(slot,h.actor,1,h.actor)
            if book.components.inventoryitem:GetGrandOwner()~=h.actor then return false end
            Shelf.Mark(TheWorld.components.wicker_survivor,book,station,false,o.id)
            return true
        end,valid,"WITHDRAW_BASE_BOOK")
    end
    return {rows=rows,take=take}
end

-- Name each top-level ingredient she cannot cover from her pack and home stores.
function Craft.Shortages(h,book)
    local r=GetValidRecipe(book)
    local counts=h:counts()
    local rows={}
    for _,ing in ipairs(r and r.ingredients or {}) do
        local have=counts[ing.type] or 0
        if have<ing.amount then rows[#rows+1]=string.format("%s %d/%d",name(ing.type),have,ing.amount) end
    end
    return table.concat(rows,", ")
end

local function explain(h,o,why)
    why=why or ""
    local denied=why:match("^craft_not_allowed:(.+)")
    if denied then
        local item=name(denied)
        return false,"缺少制作许可，不能制作"..item.." / No crafting permission for "..item
    end
    if why:match("^missing:") then
        local short=Craft.Shortages(h,o.book)
        if short=="" then short=name(why:sub(9)) end
        return false,"没有可读的书，家里材料也不够做一本："..short.." / No copy to read, and home stock is short for a new one: "..short
    end
    if why:match("^recipe_unavailable:") then
        return false,"没有可读的书，家附近也没有能做这本书的科技站 / No copy to read, and no station at home unlocks this book"
    end
    return false,"没有可读的书，正在准备做一本 / No copy to read; preparing to make one"
end

-- Called by the read order only after it found no copy with a spare use.
-- Returns true while crafting steps run, or false with the reason to wait.
function Craft.ForRead(h,s,o)
    if o.made or not Craft.IsBook(o.book) or not s.home then return false end
    o.crafting=true
    watch(h.actor)
    local shelf=baseCopies(h,s,o)
    local request=h.context and h.context.world and {shelves=shelf.rows}
    local Knowledge=require("wicker_knowledge")
    local step,why=Knowledge.Plan(h,o.book,false,request)
    if why=="budget" then return "continue" end
    if step and step.kind=="shelf" then return shelf.take(step) end
    if not step then return explain(h,o,why) end
    if Knowledge.Craft(h,o.book,false,function() return current()==o end,shelf) then return true end
    if step.kind=="fetch" then
        return false,"去家里取"..name(step.prefab).."来做书 / Fetching "..name(step.prefab).." to make the book"
    end
    return false,"没有可读的书，正在准备做一本 / No copy to read; preparing to make one"
end

return Craft
