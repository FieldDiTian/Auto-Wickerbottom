-- When a Guide read order names a book she has no usable copy of, she makes
-- one first. The stock builder, recipe and tech tree make the book. Her
-- planner fetches ingredients from home stores and crafts sub-ingredients
-- (papyrus, a feather pencil). An upgraded book takes its base copy from the
-- home bookcase. The new copy is read for the order and then shelved.
local Books=require("wicker_books")
local Shelf=require("wicker_book_shelf")
local Dark=require("wicker_dark")
local Craft={}

local function name(prefab) return STRINGS.NAMES[prefab:upper()] or prefab end
local function current()
    local owner=TheWorld.components.wicker_survivor
    local o=owner and owner.playerOrder
    if o and o.kind=="read" and o.crafting and not o.made and not o.cancel then return o,owner end
end

function Craft.IsBook(prefab)
    return type(prefab)=="string" and Books.Rules[prefab]~=nil and GetValidRecipe(prefab)~=nil
end

-- Book recipes stay off her own planner. Only a read order that found no
-- usable copy unlocks the ordered book and a base book it is made from.
function Craft.Allows(product)
    local o=current()
    if not o then return false end
    if product==o.book then return true end
    local r=GetValidRecipe(o.book)
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==product then return true end
    end
    return false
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

-- An upgraded book consumes a base copy. Take the most worn copy from the
-- home bookcase when neither her pack nor a home store holds one.
local function withdrawBase(h,s,o)
    local r=GetValidRecipe(o.book)
    local counts=h:counts()
    for _,ing in ipairs(r and r.ingredients or {}) do
        if Books.Rules[ing.type] and (counts[ing.type] or 0)<ing.amount then
            local best,station,worn
            for _,v in ipairs(h.nearby or {}) do
                local c=Shelf.IsHome(h,v,s.home) and v.components.container
                if c and not c:IsOpenedByOthers(h.actor) then
                    for _,b in pairs(c.slots) do
                        local f=b.components.finiteuses
                        local uses=f and f:GetUses() or 0
                        if b.prefab==ing.type and Shelf.Unclaimed(h,b,v) and (not best or uses<worn) then
                            best,station,worn=b,v,uses
                        end
                    end
                end
            end
            if best and Dark.WorkAccess(h.actor,station) then
                local inv=h.actor.components.inventory
                local function stillThere()
                    return not o.cancel and best:IsValid() and best.components.inventoryitem.owner==station
                end
                return h:atContainer(station,function()
                    local c=station.components.container
                    local slot=stillThere() and c:GetItemSlot(best)
                    if not slot or inv:CanAcceptCount(best,1)<=0 then return false end
                    c:MoveItemFromCountOfSlot(slot,h.actor,1,h.actor)
                    if best.components.inventoryitem:GetGrandOwner()~=h.actor then return false end
                    -- If the craft is abandoned, the order's shelving returns this copy.
                    Shelf.Mark(TheWorld.components.wicker_survivor,best,station,false,o.id)
                    return true
                end,stillThere,"WITHDRAW_BASE_BOOK")
            end
        end
    end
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
    local acted=withdrawBase(h,s,o)
    if acted then return true end
    local Knowledge=require("wicker_knowledge")
    local step,why=Knowledge.Plan(h,o.book)
    if not step then return explain(h,o,why) end
    if Knowledge.Craft(h,o.book,false,function() return current()==o end) then return true end
    if step.kind=="fetch" then
        return false,"去家里取"..name(step.prefab).."来做书 / Fetching "..name(step.prefab).." to make the book"
    end
    return false,"没有可读的书，正在准备做一本 / No copy to read; preparing to make one"
end

return Craft
