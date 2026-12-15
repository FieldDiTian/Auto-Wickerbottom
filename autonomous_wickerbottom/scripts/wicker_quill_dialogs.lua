-- Client-only. Keep the selected stack and book in a draft until the final
-- ground cast. Cancelling a popup or a target never transfers any resources.
local Dialogs = {}
local draft, serial = nil, 0
local function label(zh, en)
    return LOC.GetLocaleCode():sub(1, 2) == "zh" and zh or en
end
local function current(d)
    return draft == d and d.quill:IsValid() and ThePlayer == d.player
        and not d.player:HasTag("playerghost") and d.quill.replica.inventoryitem:IsGrandOwner(d.player)
end
local function notice(message)
    ChatHistory:OnSystemMessage(message)
end
local function send(d)
    if not current(d) then return end
    draft = nil
    d.send(d.quill,d.kind,d)
end
local function discard(d)
    if draft~=d then return end
    draft = nil
end
function Dialogs.Reset()
    discard(draft)
end

local function aim(d)
    if not current(d) then return end
    local target = require("wicker_quill_target")
    target.SetPreview(d.quill,d.kind,d.book,d.bookRadius)
    local started = target.Start(d.player,d.quill,function(pos)
        d.x,d.z = pos.x,pos.z
        send(d)
    end,function()
        discard(d)
    end)
    if not started then
        discard(d)
        notice(label("现在无法瞄准地面。","Ground targeting is unavailable."))
    end
end

local function choices(title, body, rows, choose)
    local entries, popup = {}, nil
    for i,row in ipairs(rows) do
        entries[i] = {text=row.text, onclick=function()
            if TheFrontEnd:GetActiveScreen() ~= popup then return end
            TheFrontEnd:PopScreen(popup)
            choose(row)
        end}
    end
    popup = require("screens/redux/textlistpopup")(entries,title,body)
    TheFrontEnd:PushScreen(popup)
end

local function numberDialog(title, default, maximum, button, accept)
    local popup
    local function submit()
        if TheFrontEnd:GetActiveScreen() ~= popup then return end
        local value = tonumber(popup:GetActualString())
        if not value or value ~= math.floor(value) or value < 1 or value > maximum then
            popup:OverrideText(tostring(default))
            popup.edit_text:SetEditing(true)
            return
        end
        TheFrontEnd:PopScreen(popup)
        accept(value)
    end
    popup = require("screens/redux/inputdialog")(title,{
        {text=button,cb=submit},
        {text=STRINGS.UI.HELP.CANCEL,cb=function() TheFrontEnd:PopScreen(popup) end},
    },true)
    popup:SetValidChars("0123456789")
    popup.edit_text:SetTextLengthLimit(#tostring(maximum))
    popup:OverrideText(tostring(default))
    popup.edit_text.OnTextEntered = submit
    TheFrontEnd:PushScreen(popup)
    popup.edit_text:OnControl(CONTROL_ACCEPT,false)
end

function Dialogs.SupplyList(ticket,kind,slots)
    local d=draft
    if not d or d.ticket~=ticket or d.kind~=kind or not current(d) or not d.awaitingStacks or type(slots)~="string" then return end
    d.awaitingStacks=nil
    local rows = {}
    local inventory = d.player.replica.inventory
    local containers={inventory,inventory:GetOverflowContainer()}
    for sourceId,slotId,prefab in slots:gmatch("([12])/(%d+)/([^,]+)") do
        local src=containers[tonumber(sourceId)]
        local slot=tonumber(slotId)
        local item=src and slot<=src:GetNumSlots() and src:GetItemInSlot(slot)
        if item and item.prefab==prefab and item.replica.inventoryitem and not item.replica.inventoryitem:IsLockedInSlot() then
            local count = item.replica.stackable and item.replica.stackable:StackSize() or 1
            local source = sourceId=="1" and label("物品栏","Inventory") or label("背包","Backpack")
            rows[#rows+1] = {item=item,count=count,
                text=string.format("%s × %d  ·  %s %d",item:GetDisplayName(),count,source,slot)}
        end
    end
    if #rows == 0 then
        return notice(label("请先带上可喂疯猪的素食，如花瓣或荧光果。","Carry vegetable fodder such as petals or light bulbs."))
    end
    choices(label("交给奶奶哪种饲料？","Which fodder will you give her?"),
        label("请站在奶奶身旁交付。","Stand beside Wickerbottom to hand over supplies."),rows,function(row)
            if not current(d) then return end
            if not row.item:IsValid() then return notice(label("这一叠物品已移动。","That stack has moved.")) end
            d.item = row.item
            local title = string.format("%s × 1–%d",row.item:GetDisplayName(),row.count)
            local button = label("交付并下令","Give and order")
            numberDialog(title,row.count,row.count,button,function(count)
                if not current(d) then return end
                d.quantity = count
                send(d)
            end)
        end)
end

-- Each page carries server nutrition values and part of the saved shared menu.
-- Read personal favorites before drawing so the grid opens in its final order.
function Dialogs.DishList(ticket,index,total,data,preferred,stats,player,cookers)
    local d=draft
    if not d or d.kind~="cook" or ticket~=d.ticket or not current(d) or d.menuOpen then return end
    if type(index)~="number" or type(total)~="number" or index%1~=0 or total%1~=0
        or index<1 or index>total or type(data)~="string" or (d.total and d.total~=total) then return end
    d.pages=d.pages or {}
    if d.pages[index] then return end
    d.total=total
    d.pages[index]={ids=data,preferred=preferred or "",stats=stats or "",player=type(player)=="string" and player or ""}
    d.pagesReceived=(d.pagesReceived or 0)+1
    if d.pagesReceived~=total then return end

    local rows,diet,initial,ranked,wanted={},{},{},{},{}
    for _,page in ipairs(d.pages) do
        local nextStats=page.stats:gmatch("[^,]+")
        for id in page.ids:gmatch("[^,]+") do
            local hunger,health,sanity,cookable=(nextStats() or ""):match("^([^/]*)/([^/]*)/([^/]*)/([01])$")
            rows[#rows+1]={id=id,label=STRINGS.NAMES[id:upper()] or id,
                hunger=tonumber(hunger),health=tonumber(health),sanity=tonumber(sanity),cookable=cookable~="0"}
        end
        for token in page.preferred:gmatch("[^,]+") do
            local id,rank=token:match("^(.-):(%d+)$")
            id=id or token
            diet[id]=true
            initial[#initial+1]=id
            ranked[#ranked+1]={id=id,rank=tonumber(rank) or math.huge}
        end
        for token in page.player:gmatch("[^,]+") do
            local encoded,rank=token:match("^(.-):(%d+)$")
            if encoded then wanted[#wanted+1]={token=encoded,rank=tonumber(rank)} end
        end
    end
    local byRank=function(a,b) return a.rank<b.rank end
    table.sort(ranked,byRank)
    table.sort(wanted,byRank)
    local dietOrder,tokens={},{}
    for i,e in ipairs(ranked) do dietOrder[i]=e.id end
    for i,e in ipairs(wanted) do tokens[i]=e.token end
    local playerOrder,playerPins=require("wicker_dish_pins").Split(tokens)
    local allowed={}
    for id in (cookers or ""):gmatch("[^,]+") do allowed[#allowed+1]=id end
    if #rows==0 then
        draft=nil
        return notice(label("没有可选锅料理。","No crock pot dishes are available."))
    end
    table.sort(initial)
    d.baseline=table.concat(initial,",")
    d.menuOpen=true
    require("wicker_dish_favorites").Open(d.player,function(favorites,setFavorite)
        if not current(d) or TheFrontEnd:GetActiveScreen()~=d.player.HUD then return end
        d.screen=require("screens/wicker_order_cookbook")(rows,{
            favorites=favorites,diet=diet,dietOrder=dietOrder,onFavorite=setFavorite,
            playerOrder=playerOrder,playerPins=playerPins,cookers=#allowed>0 and allowed or nil,
            isValid=function() return current(d) end,
            onConfirm=function(dishes,changedDiet)
                if d.pending or not current(d) or dishes==nil and changedDiet==nil then return false end
                d.attempt=(d.attempt or 0)+1
                local request={ticket=d.ticket,dishes=dishes,diet=changedDiet,baseline=d.baseline,attempt=d.attempt}
                d.pending=request
                -- Resend the same checkout once. Its server receipt prevents duplicate orders.
                d.retry=d.screen.inst:DoTaskInTime(5,function()
                    if d.pending==request and current(d) then d.send(d.quill,"cookbook_submit",request) end
                end)
                d.waitNotice=d.screen.inst:DoTaskInTime(10,function()
                    if d.pending==request then d.screen:WaitingForServer() end
                end)
                d.send(d.quill,"cookbook_submit",request)
                return true
            end,
        })
        TheFrontEnd:PushScreen(d.screen)
    end)
end

function Dialogs.CookbookResult(ticket,ok,message,latest,attempt)
    local d=draft
    if not d or d.ticket~=ticket or not d.pending or type(ok)~="boolean" or type(message)~="string" then return end
    if attempt and attempt~=d.pending.attempt then return end
    d.retry:Cancel()
    d.waitNotice:Cancel()
    d.pending=nil
    local updated
    if not ok and type(latest)=="string" then
        d.baseline=latest
        updated={}
        for id in latest:gmatch("[^,]+") do updated[id]=true end
    end
    if ok then draft=nil end
    local open=d.screen.inst:IsValid()
    if open then
        d.screen:CompleteSubmission(ok,message,updated)
    end
    if ok or not open then notice(message) end
end

function Dialogs.Choose(quill, kind, sendOrder, catalog, choice)
    local player = ThePlayer
    if not player or not player.HUD or not quill.replica.inventoryitem:IsGrandOwner(player) then return end
    serial = serial + 1
    local d = {player=player,quill=quill,kind=kind,send=sendOrder,ticket=serial}
    discard(draft)
    draft = d
    if kind == "bulbs" then
        numberDialog(label("补充多少荧光果？（1–999）","How many light bulbs? (1–999)"),40,999,
            label("下令","Send order"),function(n) d.quantity = n; send(d) end)
    elseif kind == "read" then
        d.book = choice
        d.bookRadius = (quill._wickerBookRanges and quill._wickerBookRanges[choice])
            or require("wicker_book_catalog").Rules[choice].range
        aim(d)
    elseif kind == "beefalo" then
        d.tendency = choice
        send(d)
    elseif kind == "stance" then
        d.book = choice
        send(d)
    elseif kind == "cook" then
        catalog(quill,serial)
    elseif kind == "map_move" then
        require("wicker_map_pick").Open(player,function(x,z)
            if draft ~= d then return end
            d.x, d.z = x, z
            send(d)
        end)
    elseif kind == "manure" then
        d.awaitingStacks=true
        d.send(quill,"supplies",d)
    elseif require("wicker_quill_target").Kinds[kind] then
        aim(d)
    else
        send(d)
    end
end
return Dialogs
