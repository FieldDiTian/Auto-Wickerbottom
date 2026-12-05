-- A quill requests work. The resident survivor performs it through her ordinary
-- stategraph. Only plain order data is persisted, including committed quantities.
local Orders={}
local seedIntentLifetime=120
local label={
    bulbs="补充荧光果 / Stock light bulbs", manure="猪村换肥 / Visit the pig village",
    read="定点读书 / Read a book", tend="照料作物 / Tend crops", plant="播种 / Plant seeds",
    water="浇水 / Water crops", harvest="采收 / Harvest", battle="备战 / Prepare battle gear",
    beefalo="照料牛 / Care for beefalo", cook="做饭入冰箱 / Cook for the fridge",
    till="锄地 / Till soil", chop="砍树 / Chop trees", mine="开采 / Mine", dig="挖掘 / Dig",
    pasture_manure="去草原捡便便 / Collect pasture manure", fertilize="给作物施肥 / Fertilize crops",
}
local location=require("wicker_command_area").Targeted
local landwork={till=true,chop=true,mine=true,dig=true}
local Training=require("wicker_beefalo_training")
local function state() return TheWorld.components.wicker_survivor end
local function stack(item) return item.components.stackable and item.components.stackable:StackSize() or 1 end
local function valid(v) return type(v)=="table" and v.IsValid and v:IsValid() end
local function slotOf(inv,item)
    local function find(c)
        if not c then return end
        for i=1,c:GetNumSlots() do if c:GetItemInSlot(i)==item then return c,i end end
    end
    local c,i=find(inv)
    if c then return c,i end
    return find(inv:GetOverflowContainer())
end
local function quantity(n)
    return type(n)=="number" and n>=1 and n<=999 and n==math.floor(n)
end
local function status(o)
    local n=o.remaining and (" · "..(o.quantity-o.remaining).."/"..o.quantity) or ""
    if o.kind=="beefalo" and Training.Name(o.tendency) then
        n=" · "..Training.Name(o.tendency)
    elseif o.kind=="read" and o.book then
        n=" · "..(STRINGS.NAMES[o.book:upper()] or o.book)
    elseif o.kind=="cook" and o.dishes then
        local chilled=0
        for _,dish in ipairs(o.dishes) do
            local row=o.cook and o.cook[dish]
            if row and row.phase=="stored" then chilled=chilled+1 end
        end
        n=string.format(" · %d/%d 已入冰箱 / chilled",chilled,#o.dishes)
    elseif o.kind=="bulbs" then
        n=n.." 已入冰箱 / chilled"
        if o.awaySession then n=n.." · 洞穴行程中 / On cave expedition" end
    end
    if o.nextOrder then n=n.." · 接下来 / Next: "..label[o.nextOrder.kind] end
    return "#"..o.id.." "..label[o.kind]..n..(o.message and (" · "..o.message) or "")
end
local function wake(actor)
    if valid(actor) then actor:PushEvent("wicker_order_changed") end
end
local function ownsGuide(player,quill)
    local inv=valid(player) and player.components.inventory
    return inv and player.userid and player.userid~="" and not player:HasTag("playerghost")
        and require("wicker_guide_inventory").HeldBy(quill,player)
        and (slotOf(inv,quill) or inv:GetActiveItem()==quill or inv:IsItemEquipped(quill))
end
local function usableActor(actor,travel)
    return valid(actor) and not actor:HasTag("playerghost") and not actor.components.health:IsDead()
        and not (travel and (travel.leaving or not travel:OwnsPlayer() or TheWorld:HasTag("cave") and travel.trip))
end
local function eligible(kind,item)
    if not valid(item) or not item.components.inventoryitem or item.components.inventoryitem.islockedinslot then return false end
    if kind=="plant" then return require("wicker_command_field").IsSeed(item) end
    return kind=="manure" and require("wicker_pig_bait").Edible(item)
end
function Orders.SupplyList(player,quill,kind)
    if not ownsGuide(player,quill) or (kind~="plant" and kind~="manure") then return end
    local inv,slots=player.components.inventory,{}
    for index,src in ipairs({inv,inv:GetOverflowContainer()}) do
        for slot=1,src:GetNumSlots() do
            local item=src:GetItemInSlot(slot)
            if eligible(kind,item) then
                slots[#slots+1]=index.."/"..slot.."/"..item.prefab
            end
        end
    end
    return table.concat(slots,",")
end
local function checkStack(inv,item,requested)
    if not valid(item) or not slotOf(inv,item) or not item.components.inventoryitem or item.components.inventoryitem.islockedinslot then
        return false,"所选物资已不在你的背包里 / The selected stack is no longer in your pack"
    end
    if type(requested)~="number" or requested<1 or requested>stack(item) or requested~=math.floor(requested) then
        return false,"所选数量已不足 / The selected stack has changed"
    end
    return true
end
local function clearSeedIntent(player)
    local intent=player._wickerSeedIntent
    if intent then
        intent.timer:Cancel()
        player._wickerSeedIntent=nil
    end
end
-- A new holder can replace the previous holder's work. Keep a paid handover
-- associated with its accepted order until the outgoing worker finishes cleanup.
local function mayReplace(o,player)
    return not o or not o.nextOrder and (o.cancel or o.user~=player.userid)
end

function Orders.PrepareSeeds(player,quill,item,n)
    if not ownsGuide(player,quill) then return nil,"请先拿到指南 / Hold the Guide first" end
    clearSeedIntent(player)
    local owner=state()
    local actor=owner and owner.actor
    if not usableActor(actor,TheWorld.components.wicker_shard_travel) or not player:IsNear(actor,6) then
        return nil,"请带着种子走到奶奶身旁 / Stand beside Wickerbottom with the seeds"
    end
    if not mayReplace(owner.playerOrder,player) then return nil,"已有指令 / Already assigned · "..status(owner.playerOrder) end
    if not eligible("plant",item) then return nil,"请选择指定作物的种子 / Choose seeds for a specific crop" end
    local ok,reason=checkStack(player.components.inventory,item,n)
    if not ok then return nil,reason end
    local token=(player._wickerSeedSerial or 0)+1
    player._wickerSeedSerial=token
    local intent={token=token,guide=quill,generation=quill._wickerAimGeneration,actor=actor,
        item=item,quantity=n,expires=GetTime()+seedIntentLifetime}
    player._wickerSeedIntent=intent
    intent.timer=player:DoTaskInTime(seedIntentLifetime,function()
        if player._wickerSeedIntent==intent then player._wickerSeedIntent=nil end
    end)
    return token
end
function Orders.CancelSeeds(player,quill,token)
    local intent=player and player._wickerSeedIntent
    if intent and intent.guide==quill and intent.token==token then clearSeedIntent(player) end
end
local function handover(player,actor,item,n)
    local inv,to=player.components.inventory,actor.components.inventory
    local ok,reason=checkStack(inv,item,n)
    if not ok then return false,reason end
    local id,available=item.prefab,stack(item)
    if to:CanAcceptCount(item,n)<n then return false,"奶奶背包空间不足 / Her pack is full" end
    local _,before=to:Has(id,1)
    local loose=n<available and item.components.stackable:Get(n) or inv:RemoveItem(item,true)
    if not loose then return false,"物品已移动 / Item moved" end
    loose.prevslot,loose.prevcontainer=nil,nil
    to:GiveItem(loose)
    local _,after=to:Has(id,1)
    if after-before~=n then
        -- A modded inventory may reject or partially merge a stack despite
        -- its capacity query. Return any unaccepted remainder to the giver.
        if valid(loose) and not loose.components.inventoryitem:GetGrandOwner() then inv:GiveItem(loose) end
        if after<=before then return false,"交付失败 / Handover failed" end
        n=after-before
    end
    return true,n
end

function Orders.NoOrder(kind)
    if kind=="status" then return true,state().lastPlayerOrder or "没有待办指令 / No active order" end
    return false,"没有可撤回的指令 / No active order to cancel"
end

function Orders.Control(kind)
    local owner=state()
    local o,actor=owner.playerOrder,owner.actor
    local travel=TheWorld.components.wicker_shard_travel
    local remote=not o and travel and travel.trip and travel.trip.orderId and travel.trip
    if kind=="status" then
        if owner.offline then return true,"奶奶已下线 / Wickerbottom is offline" end
        if owner.moveOrder then return true,owner.moveOrder.message or "正在前往指定点 / Moving to the marked point" end
        if remote then
            return true,string.format("#%d %s · %d/%d · %s",remote.orderId,label.bulbs,remote.picked or 0,remote.goal,
                remote.recalled and "已召回 / Recalled" or "本趟洞穴采集 / This cave trip")
        end
        if o then return true,status(o) end
    elseif kind=="cancel" then
        if owner.moveOrder then
            owner.moveOrder=nil
            wake(actor)
            return true,"移动指令已撤回 / Move cancelled"
        end
        if remote then
            travel:RecallOrder(remote.orderId)
            return true,"正在从洞穴返回 / Returning from the caves"
        end
        if not o then return end
        o.nextOrder=nil
        o.cancel=true
        o.message="正在收尾 / Finishing the current step"
        if o.kind=="bulbs" and travel then travel:RecallOrder(o.id) end
        wake(actor)
        return true,status(o)
    end
end

function Orders.Issue(player,quill,kind,args)
    local owner=state()
    if not owner or not ownsGuide(player,quill) then
        return false,"请先拿到维克巴顿指南 / Hold the Wickerbottom Guide first"
    end
    local o,actor=owner.playerOrder,owner.actor
    local travel=TheWorld.components.wicker_shard_travel
    if kind=="online" or kind=="offline" then
        if not travel then return false,"本分片不可用 / Shard unavailable" end
        return travel:SetOnline(kind=="online",player)
    end
    if kind=="move" then
        if not usableActor(actor,travel) or travel and travel.trip then return false,"请等奶奶上线并返回当前分片 / Wait for her to return online here" end
        if type(args)~="table" or not require("wicker_command_area").IsGround(args.x,args.z) then
            return false,"请选择可通行的地面 / Choose passable ground"
        end
        owner.moveOrder={x=args.x,z=args.z,user=player.userid}
        wake(actor)
        return true,"正在前往指定点 / Moving to the marked point"
    end
    if kind=="cancel" or kind=="status" then
        local handled,message=Orders.Control(kind)
        if handled~=nil then return handled,message end
        if travel and travel.forwardGuide and travel.forwardGuide(player,kind) then return true end
        return Orders.NoOrder(kind)
    end
    if not label[kind] or type(args)~="table" then return false,"未知指令 / Unknown order" end
    if kind=="beefalo" and args.tendency~=nil and not Training.Valid(args.tendency) then
        return false,"请选择战牛、行牛、宠物牛或普通牛 / Choose a valid beefalo tendency"
    end
    if not mayReplace(o,player) then return false,"已有指令 / Already assigned · "..status(o) end
    if not usableActor(actor,travel) then
        return false,"奶奶尚未召唤、正在复活或不在本分片家园 / Summon her here or wait for her return"
    end
    local previous=o
    o={kind=kind,user=player.userid,id=(owner.playerOrderSerial or 0)+1}
    if location[kind] then
        if not require("wicker_command_area").IsGround(args.x,args.z) then return false,"请选择可通行的地面 / Choose passable ground" end
        o.x,o.z=args.x,args.z
    end
    if kind=="bulbs" then
        if not quantity(args.quantity) then return false,"请输入 1–999 的整数 / Enter a whole number from 1 to 999" end
        o.quantity,o.remaining=args.quantity,args.quantity
    elseif kind=="beefalo" then
        o.tendency=args.tendency
    elseif kind=="cook" then
        o.dishes=require("wicker_command_recipes").Selection(args.dishes)
        if not o.dishes then return false,"请选择当前锅能制作的料理 / Choose valid, distinct crock pot dishes" end
    elseif kind=="read" then
        if not require("wicker_command_field").IsBook(args.book) then return false,"请选择可用的书 / Choose a supported book" end
        o.book=args.book
    elseif kind=="manure" or kind=="plant" then
        local v=args.item
        if not eligible(kind,v) then
            return false,"需要指定作物的种子或猪能吃的素食 / Select crop seeds or edible pig bait for this order"
        end
        if kind=="plant" then
            local intent=player._wickerSeedIntent
            if not intent or intent.token~=args.seedToken or intent.guide~=quill or intent.actor~=actor
                or intent.generation~=quill._wickerAimGeneration or intent.item~=v or intent.quantity~=args.quantity
                or GetTime()>=intent.expires then
                return false,"请回到奶奶身旁重新选种 / Choose your seeds beside Wickerbottom again"
            end
            clearSeedIntent(player)
        elseif not player:IsNear(actor,6) then
            return false,"请带着饲料走到奶奶旁边 / Stand beside Wickerbottom with the fodder"
        end
        if kind=="manure" and require("wicker_pig_village").Trip() then
            return false,"奶奶正在结算上一趟猪村行程 / Wait for the current pig-village trip to finish"
        end
        o.material=v.prefab
        local ok,n=handover(player,actor,v,args.quantity)
        if not ok then return false,n end
        o.quantity,o.remaining=n,n
    end
    owner.playerOrderSerial=o.id
    if owner.moveOrder and owner.moveOrder.user~=player.userid then owner.moveOrder=nil end
    if previous then
        previous.nextOrder,previous.cancel=o,true
        if previous.kind=="bulbs" and travel then travel:RecallOrder(previous.id) end
    else
        owner.playerOrder=o
    end
    wake(actor)
    return true,"已接单 / Accepted · "..status(o)
end

local function finish(owner,o,message)
    o.message=message
    owner.lastPlayerOrder=status(o)
    owner.playerOrder=o.nextOrder
    if o.nextOrder then wake(owner.actor) end
    return "completed",message
end

function Orders.Work(h,s,o)
    local owner=state()
    if owner.playerOrder~=o then return false,"order changed" end
    local trip=TheWorld.components.wicker_shard_travel
    local village=owner.pigVillage and owner.pigVillage.trip
    local expedition=trip and trip.trip
    if o.cancel then
        if o.kind=="manure" and village and village.orderId==o.id and not village.parked then
            village.back=village.back or "issuer recalled expedition"
        elseif o.kind=="bulbs" and expedition then expedition.stop=expedition.stop or "issuer recalled expedition"
        elseif o.kind~="pasture_manure" then return finish(owner,o,"已取消 / Cancelled") end
    end
    local acted,why
    if landwork[o.kind] then
        acted,why=require("wicker_command_landwork").Work(h,s,o)
    elseif o.kind=="pasture_manure" or o.kind=="fertilize" then
        acted,why=require("wicker_command_manure").Work(h,s,o)
    elseif o.kind=="beefalo" and o.tendency then
        acted,why=Training.Assign(h,s,o.tendency)
    elseif location[o.kind] then
        acted,why=require("wicker_command_field").Work(h,s,o)
    else
        acted,why=require("wicker_command_chores").Work(h,s,o)
    end
    if acted=="done" then
        if o.cancel and o.kind~="pasture_manure" then why="已取消 / Cancelled" end
        return finish(owner,o,why or "已完成 / Completed")
    end
    if acted=="failed" then
        finish(owner,o,why or "未完成 / Incomplete")
        return "failed",owner.lastPlayerOrder
    end
    o.message=acted and nil or why
    return acted,why,3,"player_order"
end

return Orders
