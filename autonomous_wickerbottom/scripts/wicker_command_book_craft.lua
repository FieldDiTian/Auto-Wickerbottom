-- A Guide order to make one spellbook. The stock builder, recipe and tech
-- tree make the book. Her planner fetches ingredients from home stores and
-- crafts sub-ingredients (papyrus, a feather pencil). An upgraded book takes
-- its base copy from the home bookcase. The new book goes onto the bookcase.
local Books=require("wicker_books")
local Shelf=require("wicker_book_shelf")
local Dark=require("wicker_dark")
local Craft={}

local function name(prefab) return STRINGS.NAMES[prefab:upper()] or prefab end
local function current()
    local owner=TheWorld.components.wicker_survivor
    local o=owner and owner.playerOrder
    if o and o.kind=="craft_book" then return o,owner end
end

function Craft.IsBook(prefab)
    return type(prefab)=="string" and Books.Rules[prefab]~=nil and GetValidRecipe(prefab)~=nil
end

-- Book recipes stay off her own planner. Only the active craft order unlocks
-- the ordered book and a base book it is made from.
function Craft.Allows(product)
    local o=current()
    if not o or o.made or o.cancel then return false end
    if product==o.book then return true end
    local r=GetValidRecipe(o.book)
    for _,ing in ipairs(r and r.ingredients or {}) do
        if ing.type==product then return true end
    end
    return false
end

-- Builder:DoBuild pushes builditem with the product before the item lands in
-- her inventory. Record it once; a base book crafted on the way does not count.
local function watch(actor)
    if actor._wickerBookCraftWatch then return end
    actor._wickerBookCraftWatch=true
    actor:ListenForEvent("builditem",function(_,data)
        local o,owner=current()
        local item=data and data.item
        if o and not o.made and item and item.prefab==o.book then
            o.made=true
            Shelf.Mark(owner,item,nil,false,o.id)
            print(string.format("[Wickerbot] BOOK_CRAFTED %s order=%d",item.prefab,o.id))
        end
    end)
end

local function bookcases(h,s)
    local result={}
    for _,v in ipairs(h.nearby or {}) do
        if Shelf.IsHome(h,v,s.home) and v.components.container and not v.components.container:IsOpenedByOthers(h.actor) then
            result[#result+1]=v
        end
    end
    return result
end

-- An upgraded book consumes a base copy. Take the most worn copy from the
-- home bookcase when neither her pack nor a home store holds one.
local function withdrawBase(h,s,o)
    local r=GetValidRecipe(o.book)
    local counts=h:counts()
    for _,ing in ipairs(r and r.ingredients or {}) do
        if Books.Rules[ing.type] and (counts[ing.type] or 0)<ing.amount then
            local best,station,worn
            for _,v in ipairs(bookcases(h,s)) do
                for _,b in pairs(v.components.container.slots) do
                    local f=b.components.finiteuses
                    local uses=f and f:GetUses() or 0
                    if b.prefab==ing.type and Shelf.Unclaimed(h,b,v) and (not best or uses<worn) then
                        best,station,worn=b,v,uses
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
                    -- If the craft is abandoned, the shelf logic returns this copy.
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
    local missing=why:match("^missing:(.+)$")
    if missing then
        local short=Craft.Shortages(h,o.book)
        if short=="" then short=name(missing) end
        return "failed","家里材料不够："..short.." / Not enough materials at home: "..short
    end
    if why:match("^recipe_unavailable:") then
        return false,"需要家附近有能制作这本书的科技站（科学机器、炼金引擎或书架） / Needs a crafting station at home that unlocks this book"
    end
    if why:match("^character_ingredient:") then
        return false,"制作所需的角色材料不足 / Not enough character ingredients"
    end
    return false,"正在准备制作 / Preparing to craft"
end

function Craft.Work(h,s,o)
    if not Craft.IsBook(o.book) then return "failed","这本书无法制作 / This book has no recipe" end
    if not s.home then return false,"等候家园火堆 / Waiting for a home hearth" end
    watch(h.actor)
    if o.made then
        local plan=Shelf.Observe(h,s,nil,o.id)
        if plan then
            if Shelf.Work(h,s,plan) then return true end
            return false,"等待把书放回书架 / Waiting to put the book on the bookcase"
        end
        for book,row in pairs(Shelf.Loans(h)) do
            if row.order==o.id and book.prefab==o.book then
                return "done","已制作，书架没有空位，书先由奶奶带着 / Crafted. No free bookcase slot, so she is carrying it"
            end
        end
        return "done","已制作并放上家里的书架 / Crafted and put on the home bookcase"
    end
    local acted=withdrawBase(h,s,o)
    if acted then return true end
    local Knowledge=require("wicker_knowledge")
    local step,why=Knowledge.Plan(h,o.book)
    if not step then return explain(h,o,why) end
    if Knowledge.Craft(h,o.book,false,function() return not o.made and not o.cancel end) then return true end
    if step.kind=="fetch" then
        return false,"去家里取"..name(step.prefab).." / Fetching "..name(step.prefab).." from home"
    end
    return false,"正在准备制作 / Preparing to craft"
end

return Craft
