-- A quill requests work. The resident survivor performs it through her ordinary
-- stategraph. Only plain order data is persisted, including committed quantities.
local Orders={}
local Feedback=require("wicker_feedback")
local Move=require("wicker_move_state")
-- Admission, status and execution share one definition for every Guide job.
-- Each worker owns its target scan, native steps and terminal observation.
local field="wicker_command_field"
local land="wicker_command_landwork"
local chores="wicker_command_chores"
local manure="wicker_command_manure"
local tasks={
    till={label="锄地 / Till soil",worker=land},
    chop={label="砍树 / Chop trees",worker=land},
    mine={label="开采 / Mine",worker=land},
    dig={label="挖掘 / Dig",worker=land},
    tend={label="照料作物 / Tend crops",worker=field},
    plant={label="播种 / Plant seeds",worker=field},
    water={label="浇水 / Water crops",worker=field},
    harvest={label="采收 / Harvest",worker=field},
    read={label="定点读书 / Read a book",worker=field},
    fertilize={label="施肥 / Fertilize",worker=manure},
    pasture_manure={label="去草原捡便便 / Collect pasture manure",worker=manure},
    manure={label="猪村换肥 / Visit the pig village",worker=chores},
    bulbs={label="补充荧光果 / Stock light bulbs",worker=chores},
    battle={label="备战 / Prepare",worker=chores},
    beefalo={label="照料牛 / Care for beefalo",worker=chores},
    cook={label="按玩家的菜单做饭 / Cook the player’s menu",worker="wicker_command_cook"},
    collect={label="收纳整理 / Collect and put away",worker="wicker_command_collect"},
    hunt_eye={label="跨夜讨伐恐怖之眼 / Hunt the Eye across nights",worker="wicker_command_terrarium"},
    hunt_twins={label="跨夜讨伐双子 / Hunt the Twins across nights",worker="wicker_command_terrarium"},
    summon_eye={label="召唤恐怖之眼 / Summon the Eye",worker="wicker_command_terrarium"},
    summon_twins={label="召唤双子魔眼 / Summon the Twins",worker="wicker_command_terrarium"},
    hunt={label="讨伐 / Hunt",worker="wicker_command_hunt"},
}
local location=require("wicker_command_area").Targeted
local Training=require("wicker_beefalo_training")
local Learning=require("robot/learning")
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
-- Orders run one at a time from a first-in, first-out queue. `playerOrder`
-- is always the head, so every worker keeps reading the order it executes.
-- Move, log in and log out are not queued: they pre-empt the head and the
-- queue resumes afterwards.
local Queue=require("wicker_order_queue")
local queue=Queue.Pending
Orders.QueueLimit=Queue.Limit
Orders.Queue=queue
local function status(o)
    local n=o.remaining and (" · "..(o.quantity-o.remaining).."/"..o.quantity) or ""
    if o.kind=="beefalo" and Training.Name(o.tendency) then
        n=" · "..Training.Name(o.tendency)
    elseif o.kind=="plant" and not o.remaining then
        n=" · 已种 "..(o.sown or 0).." / "..(o.sown or 0).." planted"
    elseif o.kind=="read" and o.book then
        n=" · "..(STRINGS.NAMES[o.book:upper()] or o.book)
    elseif o.kind=="cook" and o.dishes then
        n=string.format(" · %d 道菜 · 已做 %d 锅 / %d dishes · %d pots made",#o.dishes,o.made or 0,#o.dishes,o.made or 0)
    elseif o.kind=="fertilize" then
        n=" · "..require("wicker_command_fertilize").ModeName(o.mode)
        if o.fertilized then n=n..string.format(" · 已施 %d 株 / %d fertilized",o.fertilized,o.fertilized) end
    elseif o.boxNights then
        n=" · 已接战 "..o.boxNights.." 夜 / nights engaged"
    elseif o.kind=="hunt" then
        n=require("wicker_command_hunt").Status(o)
    elseif o.kind=="bulbs" then
        n=n.." 已入冰箱 / chilled"
        if o.awaySession then n=n.." · 洞穴行程中 / On cave expedition" end
    end
    return "#"..o.id.." "..tasks[o.kind].label..n..(o.message and (" · "..o.message) or "")
end
local function queued(owner)
    local q=queue(owner)
    if #q==0 then return "" end
    local names={}
    local eta=0
    for i,o in ipairs(q) do
        names[i]="#"..o.id.." "..(tasks[o.kind] and tasks[o.kind].label or o.kind)
        eta=eta and Learning.OrderETA(o.kind) and eta+Learning.OrderETA(o.kind) or nil
    end
    local wait=eta and eta>0 and string.format(" · 约 %d 分钟 / ~%d min",math.ceil(eta/60),math.ceil(eta/60)) or ""
    return string.format(" · 排队 %d / %d queued: %s%s",#q,#q,table.concat(names,", "),wait)
end
-- A committed boss fight holds new orders as candidates (robot/commitment).
local function committed(owner)
    local c=owner.commitment
    if not c then return "" end
    local names={}
    for i,o in ipairs(c.waiting) do names[i]="#"..o.id.." "..(tasks[o.kind] and tasks[o.kind].label or o.kind) end
    local text=" · Boss 战中 / Boss fight: "..tostring(c.boss)
    if #names>0 then text=text..string.format(" · 候补 %d / %d candidates: %s",#names,#names,table.concat(names,", ")) end
    return text
end
Orders.Status=function(o) return status(o) end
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
    return kind=="manure" and require("wicker_pig_bait").Edible(item)
end
function Orders.SupplyList(player,quill,kind)
    if not ownsGuide(player,quill) or kind~="manure" then return end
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
local function queueFull(owner)
    return "指令队列已满 / Order queue is full ("..Orders.QueueLimit..")"..queued(owner)..committed(owner)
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

-- Vitals and the active survival drive, from the robot kernel.
local function vitals()
    local ok,line=pcall(function() return require("robot/kernel").Status() end)
    return ok and line and line~="" and (" ｜ "..line) or ""
end
Orders.Vitals=vitals

function Orders.NoOrder(kind)
    if kind=="status" then return true,(state().lastPlayerOrder or "没有待办指令 / No active order")..vitals() end
    return false,"没有可撤回的指令 / No active order to cancel"
end

local function standbyNote(owner)
    if owner.standby and owner.standby.defend then return " ｜ 完成后回防 / Returns to her tile afterwards" end
    return owner.standby and " ｜ 完成后回到待机点 / Returns to her stand-by post afterwards" or ""
end

-- Every Guide carries the stand-by flag so its wheel shows Stand by or End stand-by.
local guides=setmetatable({},{__mode="k"})
function Orders.TrackGuide(quill)
    guides[quill]=true
    local net=quill._wickerStandby
    if net then net:set(state() and state().standby~=nil or false) end
    if quill._wickerFollow then quill._wickerFollow:set(state() and state().follow~=nil or false) end
end
function Orders.SyncStandby()
    local on=state() and state().standby~=nil or false
    local follow=state() and state().follow~=nil or false
    for quill in pairs(guides) do
        if quill:IsValid() and quill._wickerStandby then quill._wickerStandby:set(on) end
        if quill:IsValid() and quill._wickerFollow then quill._wickerFollow:set(follow) end
    end
end

function Orders.Control(kind)
    if kind=="report" then return require("wicker_recorder").Report() end
    local owner=state()
    local o,actor=owner.playerOrder,owner.actor
    local travel=TheWorld.components.wicker_shard_travel
    local remote=not o and travel and travel.trip and travel.trip.orderId and travel.trip
    if kind=="status" then
        if owner.offline then return true,"奶奶已下线 / Wickerbottom is offline" end
        if owner.moveOrder then
            local walking=owner.moveOrder.logout and "正在前往指定点下线 / Walking to the mark to log out" or "正在前往指定点 / Moving to the marked point"
            return true,(owner.moveOrder.message or walking)..queued(owner)..vitals()
        end
        if remote then
            return true,string.format("#%d %s · %d/%d · %s",remote.orderId,tasks.bulbs.label,remote.picked or 0,remote.goal,
                remote.recalled and "已召回 / Recalled" or "本趟洞穴采集 / This cave trip")
        end
        if o then return true,status(o)..queued(owner)..committed(owner)..standbyNote(owner)..vitals() end
        if owner.commitment then return true,committed(owner):sub(5)..vitals() end
        if owner.standby and owner.standby.defend then return true,"坚守阵地 / Hold ground"..vitals() end
        if owner.standby then return true,"待机中，可在「查看或撤回指令」解除 / Standing by; end it under View or cancel order"..vitals() end
        if owner.follow then return true,"跟随中，可在「查看或撤回指令」停止 / Following; stop it under View or cancel order"..vitals() end
    elseif kind=="cancel" then
        if owner.moveOrder then
            local logout=owner.moveOrder.logout
            Move.Replace(owner,nil)
            wake(actor)
            return true,logout and "下线指令已撤回 / Logout cancelled" or "移动指令已撤回 / Move cancelled"
        end
        if remote then
            travel:RecallOrder(remote.orderId)
            return true,"正在从洞穴返回 / Returning from the caves"
        end
        if owner.commitment then
            local c=owner.commitment
            if o and c.order==o.id and not o.cancel then
                o.cancel=true
                o.message="正在收尾 / Finishing the current step"
            end
            Orders.ReleaseCommitment(owner,"recalled")
            return true,"已撤回 Boss 战，候补按顺序接手 / Boss fight recalled; candidates follow in order"..queued(owner)
        end
        local q=queue(owner)
        if not o then
            if #q==0 and owner.standby and owner.standby.defend then
                owner.standby=nil
                Orders.SyncStandby()
                wake(actor)
                return true,"解除坚守 / Post cleared"
            end
            if #q==0 then return end
            Queue.Advance(owner)
            Learning.OrderStarted(owner.playerOrder)
            wake(actor)
            return true,"已开始下一条 / Started the next order · "..status(owner.playerOrder)
        end
        if o.cancel and #q>0 then
            -- Already finishing: a second cancel withdraws the newest queued order.
            local dropped=Queue.WithdrawLatest(owner)
            return true,"已撤回排队中的 / Withdrew queued #"..dropped.id.." "..tasks[dropped.kind].label..queued(owner)
        end
        o.cancel=true
        o.message="正在收尾 / Finishing the current step"
        if o.kind=="bulbs" and travel then travel:RecallOrder(o.id) end
        wake(actor)
        return true,status(o)..queued(owner)
    end
end

local function admit(owner,o)
    local actor=owner.actor
    local travel=TheWorld.components.wicker_shard_travel
    local previous=owner.playerOrder
    if owner.moveOrder and owner.moveOrder.user~=o.user then Move.Replace(owner,nil) end
    local result=Queue.Push(owner,o)
    if result=="started" and o.kind=="hunt" then require("wicker_command_hunt").Scan(actor,o) end
    if result=="handoff" then
        if previous.kind=="bulbs" and travel then travel:RecallOrder(previous.id) end
    elseif result=="queued" then
        wake(actor)
        return true,string.format("已排队 / Queued (%d) · %s",#queue(owner),status(o))
    else
        Learning.OrderStarted(o)
    end
    wake(actor)
    return true,"已接单 / Accepted · "..status(o)
end

-- The window closed: candidates enter the Guide queue in arrival order,
-- as if issued now, then the latest stand-by or follow request applies.
function Orders.Readmit(owner,waiting,control)
    for _,o in ipairs(waiting or {}) do admit(owner,o) end
    if control then
        if control.standby~=nil then owner.standby=control.standby or nil end
        if control.follow~=nil then owner.follow=control.follow or nil end
        Orders.SyncStandby()
    end
end

-- Close the boss commitment window, whatever ended it, and hand the
-- candidates back. The runtime (wicker_boss_commitment) calls this too.
local finish
function Orders.ReleaseCommitment(owner,reason)
    local c=owner and owner.commitment
    if not c then return end
    require("wicker_commitment_live").Unbind(c)
    require("robot/commitment").Release(owner,reason,GetTime())
    print(string.format("[Wickerbot] COMMIT end %s stage=%d/%d reason=%s candidates=%d",
        tostring(c.boss),c.stage,#c.chain,tostring(reason),#c.waiting))
    local o=owner.playerOrder
    if o and c.order==o.id and (o.kind=="hunt_eye" or o.kind=="hunt_twins") then
        local resume=require("wicker_command_terrarium").Depart(owner,o,c,reason)
        if not resume then
            local won=reason=="victory" and not o.cancel
            o.boxWon=won
            finish({actor=owner.actor},owner,o,won and "讨伐完成 / Hunt complete"
                or "讨伐中止 / Hunt ended · "..tostring(reason),won or o.cancel==true)
        end
    end
    Orders.Readmit(owner,c.waiting,c.control)
    wake(owner.actor)
    return c
end

local issue
local function submit(owner,player,quill,kind,args)
    local ok,message=issue(owner,player,quill,kind,args)
    if ok==false then Feedback.Refused(player,kind,message) end
    return ok,message
end
function Orders.Issue(player,quill,kind,args)
    local owner=state()
    if not owner or not ownsGuide(player,quill) then
        local why="请先拿到维克巴顿指南 / Hold the Wickerbottom Guide first"
        if player and player.userid then Feedback.Refused(player,kind,why) end
        return false,why
    end
    return submit(owner,player,quill,kind,args)
end

-- Headless training worlds have no player to hold the Guide. On an offline
-- dedicated cluster only, a named script holder may issue the orders that
-- need nothing from a player but an identity (areas, move, cook, read,
-- bulbs, battle, beefalo, cancel and status). Every order then goes through
-- the same queue, pre-emption and workers as a Guide order.
local SCRIPTED={standby=true,end_standby=true,follow=true,end_follow=true,offline=true,till=true,chop=true,mine=true,dig=true,tend=true,plant=true,water=true,harvest=true,read=true,
    fertilize=true,pasture_manure=true,bulbs=true,battle=true,beefalo=true,cook=true,
    move=true,cancel=true,status=true,home_area=true,avoid_area=true,collect=true,hold=true,hunt=true,summon_eye=true,summon_twins=true,hunt_eye=true,hunt_twins=true}
function Orders.Scripted(userid,kind,args)
    local owner=state()
    if not owner or not (TheNet and TheNet.IsDedicatedOfflineCluster and TheNet:IsDedicatedOfflineCluster()) then
        return false,"scripted orders run only on offline training servers"
    end
    if type(userid)~="string" or userid=="" or not SCRIPTED[kind] then return false,"unsupported scripted order" end
    return submit(owner,{userid=userid},nil,kind,args)
end

function issue(owner,player,quill,kind,args)
    local o,actor=owner.playerOrder,owner.actor
    local travel=TheWorld.components.wicker_shard_travel
    if kind=="report" then
        if travel and travel.forwardGuide and travel.forwardGuide(player,kind) then return true end
        if travel and not travel:OwnsPlayer() and not actor then
            return false,"暂时联系不到奶奶所在的分片 / Her shard is unavailable"
        end
        return Orders.Control(kind)
    end
    if kind=="online" then
        if not travel then return false,"本分片不可用 / Shard unavailable" end
        return travel:SetOnline(true,player)
    end
    if kind=="swap" then
        if not player.components then return false,"需要玩家 / Needs a player" end
        if owner.commitment then return false,"Boss 战中不能交换控制权，可先撤回 / Recall the boss fight before swapping control" end
        return require("wicker_control_swap").Request(player)
    end
    if kind=="home_area" or kind=="avoid_area" then
        if type(args)~="table" or not require("wicker_command_area").IsGround(args.x,args.z) then
            return false,"请选择可通行的地面 / Choose passable ground"
        end
        local p=Vector3(args.x,0,args.z)
        if kind=="home_area" then
            local added=TheWorld.components.wicker_hearth:ToggleArea(p,TILE_SCALE)
            if added==nil then return false,"请先在本分片安家 / Set up her home on this shard first" end
            wake(actor)
            return true,added and "已加入维护区域：这一格周围也当作家 / Added: she looks after this spot as home"
                or "已取消这个维护区域 / Home spot cleared"
        end
        local added=require("wicker_keepout").Toggle(args.x,args.z)
        if added==nil then return false,"本分片不可用 / Shard unavailable" end
        wake(actor)
        return true,added and "已标记避开区域：以后干活和走路都绕开这一格 / Marked: she keeps out of this spot"
            or "已取消这个避开区域 / Keep-out spot cleared"
    end
    -- Stand-by, hold and follow wait for the committed fight to end.
    if owner.commitment and (kind=="follow" or kind=="end_follow" or kind=="end_standby" or kind=="standby" or kind=="hold") then
        local Commitment=require("robot/commitment")
        if kind=="standby" or kind=="hold" then
            local area=require("wicker_command_area")
            if type(args)~="table" or not area.IsGround(args.x,args.z) then return false,"请选择可通行的地面 / Choose passable ground" end
            local x,z=args.x,args.z
            if kind=="hold" then
                x,z=area.Tile(x,z)
                if not area.IsGround(x,z) then return false,"地皮中心不可通行 / Tile center blocked" end
            end
            Commitment.DeferControl(owner,"standby",{x=x,z=z,user=player.userid,defend=kind=="hold" or nil})
        elseif kind=="follow" then
            Commitment.DeferControl(owner,"follow",{user=player.userid})
        else
            Commitment.DeferControl(owner,kind)
        end
        return true,"Boss 战中，战斗结束后生效 / Boss fight in progress; applies when it ends"
    end
    if kind=="follow" then
        if not usableActor(actor,travel) or travel and travel.trip then return false,"请等奶奶上线并返回当前分片 / Wait for her to return online here" end
        owner.follow={user=player.userid}
        owner.standby=nil
        Orders.SyncStandby()
        wake(actor)
        return true,"跟随：她跟着你走，你打什么她帮着打；到地方后用「待机」让她守在那里。可在「查看或撤回指令」停止 / Follow: she walks with you and joins your fights; use Stand by to post her at a spot. Stop it under View or cancel order."
    end
    if kind=="end_follow" then
        if not owner.follow then return false,"奶奶没有在跟随 / She is not following" end
        owner.follow=nil
        Orders.SyncStandby()
        wake(actor)
        return true,"已停止跟随，恢复日常家务 / Stopped following; back to her chores"
    end
    if kind=="end_standby" then
        if not owner.standby then return false,"奶奶没有在待机 / She is not standing by" end
        owner.standby=nil
        Orders.SyncStandby()
        wake(actor)
        return true,"已解除待机，恢复日常家务 / Stand-by ended; back to her chores"
    end
    if kind=="move" or kind=="standby" or kind=="hold" or kind=="offline" then
        if kind=="offline" and not travel then return false,"本分片不可用 / Shard unavailable" end
        if kind=="offline" and owner.offline then return true,"奶奶已下线 / Already offline" end
        if kind=="offline" and owner.swap then return false,"请先换回控制权 / Swap control back first" end
        if not usableActor(actor,travel) or travel and travel.trip then return false,"请等奶奶上线并返回当前分片 / Wait for her to return online here" end
        if type(args)~="table" or not require("wicker_command_area").IsGround(args.x,args.z) then
            return false,"请选择可通行的地面 / Choose passable ground"
        end
        if kind=="standby" or kind=="hold" then
            local x,z=args.x,args.z
            if kind=="hold" then
                local area=require("wicker_command_area")
                x,z=area.Tile(x,z)
                if not area.IsGround(x,z) then return false,"地皮中心不可通行 / Tile center blocked" end
            end
            owner.standby={x=x,z=z,user=player.userid,defend=kind=="hold" or nil}
            owner.follow=nil
            Orders.SyncStandby()
            wake(actor)
            if kind=="hold" then return true,"坚守阵地 / Hold ground" end
            return true,"她在标记处待机，协战选敌范围为 12 格。你正交战的首领可达 25 格或更远。可在「查看或撤回指令」解除 / She waits at the mark and assists against foes within 12, or bosses you fight within 25 or more. End under View or cancel order."
        end
        Move.Replace(owner,{x=args.x,z=args.z,user=player.userid,logout=kind=="offline" or nil})
        wake(actor)
        if kind=="offline" then return true,"正在前往指定点下线 / Walking to the mark to log out" end
        return true,"正在前往指定点 / Moving to the marked point"
    end
    if kind=="cancel" or kind=="status" then
        local handled,message=Orders.Control(kind)
        if handled~=nil then return handled,message end
        if travel and travel.forwardGuide and travel.forwardGuide(player,kind) then return true end
        return Orders.NoOrder(kind)
    end
    if not tasks[kind] or type(args)~="table" then return false,"未知指令 / Unknown order" end
    if kind=="beefalo" and args.tendency~=nil and not Training.Valid(args.tendency) then
        return false,"请选择战牛、行牛、宠物牛或普通牛 / Choose a valid beefalo tendency"
    end
    local commit=owner.commitment
    if commit and not require("robot/commitment").Accepts(owner)
        or not commit and not Queue.Accepts(owner,player.userid) then return false,queueFull(owner) end
    if not usableActor(actor,travel) then
        return false,"奶奶尚未召唤、正在复活或不在本分片家园 / Summon her here or wait for her return"
    end
    o={kind=kind,user=player.userid,id=(owner.playerOrderSerial or 0)+1}
    if location[kind] then
        if not require("wicker_command_area").IsGround(args.x,args.z) then return false,"请选择可通行的地面 / Choose passable ground" end
        o.x,o.z=args.x,args.z
    end
    if kind=="hunt" or kind=="summon_eye" or kind=="summon_twins" or kind=="hunt_eye" or kind=="hunt_twins" then o.x,o.z=require("wicker_command_area").Tile(o.x,o.z) end
    -- What the mark is on decides the fertilize mode: farm soil or wild plants.
    if kind=="fertilize" then o.mode=require("wicker_command_fertilize").Mode(o.x,o.z) end
    if kind=="bulbs" then
        if not quantity(args.quantity) then return false,"请输入 1–999 的整数 / Enter a whole number from 1 to 999" end
        o.quantity,o.remaining=args.quantity,args.quantity
    elseif kind=="beefalo" then
        o.tendency=args.tendency
    elseif kind=="cook" and args.fromMenu then
        -- The player's saved menu, in its order, with every dish she can cook.
        local state=TheWorld.components.wicker_survivor
        local available,cookers=require("wicker_command_recipes").Available()
        local menu,pins={},{}
        for _,id in ipairs(state.playerDishes or {}) do
            if available[id] then
                menu[#menu+1]=id
                pins[id]=state.playerPins and state.playerPins[id]
            end
        end
        if #menu==0 then return false,"请先在「自定义食谱」里定好玩家的菜单 / Choose the player’s menu in Custom recipes first" end
        local clean,why=require("wicker_dish_pins").Validate(pins,menu,cookers)
        if not clean then return false,why end
        o.dishes,o.pins,o.fromMenu=menu,next(clean) and clean or nil,true
    elseif kind=="cook" then
        local recipes=require("wicker_command_recipes")
        local available,cookers=recipes.Available()
        o.dishes=recipes.Selection(args.dishes,available)
        if o.dishes then
            local pins,why=require("wicker_dish_pins").Validate(args.pins,o.dishes,cookers)
            if not pins then return false,why end
            o.pins=next(pins) and pins or nil
        end
        if not o.dishes then return false,"请选择当前锅能制作的料理 / Choose valid, distinct crock pot dishes" end
        -- The list stays as the player's menu for the next cook order.
        local state=TheWorld.components.wicker_survivor
        state.playerDishes,state.playerPins={unpack(o.dishes)},o.pins
    elseif kind=="read" then
        if not require("wicker_command_field").IsBook(args.book) then return false,"请选择可用的书 / Choose a supported book" end
        o.book=args.book
    elseif kind=="manure" then
        local v=args.item
        if not eligible(kind,v) then
            return false,"需要猪能吃的素食 / Select edible pig bait for this order"
        end
        if not player:IsNear(actor,6) then
            return false,"请带着饲料走到奶奶旁边 / Stand beside Wickerbottom with the fodder"
        end
        if require("wicker_pig_claims").Trip() then
            return false,"奶奶正在结算上一趟猪村行程 / Wait for the current pig-village trip to finish"
        end
        o.material=v.prefab
        local ok,n=handover(player,actor,v,args.quantity)
        if not ok then return false,n end
        o.quantity,o.remaining=n,n
    end
    owner.playerOrderSerial=o.id
    if commit then
        -- Committed: a candidate, never a pre-emption or an issuer handoff.
        local n=require("robot/commitment").Defer(owner,o)
        wake(actor)
        return true,string.format("Boss 战中，已进候补 / Boss fight in progress; candidate (%d) · %s",n,status(o))
    end
    return admit(owner,o)
end

finish=function(h,owner,o,message,ok,notice)
    if o.kind=="cook" then require("wicker_cook_job").EndOrder(h,o.id) end
    if notice or ok==false then Feedback.Order(o,notice or "failed",notice=="timeout" and o.message or message) end
    o.message=message
    Learning.OrderFinished(o,ok~=false and not o.cancel)
    owner.lastPlayerOrder=status(o)
    Queue.Advance(owner)
    if owner.playerOrder then
        if owner.playerOrder.kind=="hunt" then require("wicker_command_hunt").Scan(h.actor,owner.playerOrder) end
        Learning.OrderStarted(owner.playerOrder)
        wake(owner.actor)
    end
    return "completed",message
end

-- A pursuit can keep the Guide worker suspended during the entire arrival.
-- Finish just this switch order before evaluating the normal combat gates.
function Orders.ObserveTerrarium(owner)
    local o=owner.playerOrder
    local source=require("wicker_command_terrarium").Arrival(o)
    if not source then return end
    if require("wicker_command_terrarium").IsHunt(o) then return source end
    o.summoned=true
    finish({actor=owner.actor},owner,o,"已召唤 / Summoned",true)
    return source
end

function Orders.Move(h)
    local owner=state()
    local move=owner.moveOrder
    if not move then return "completed","移动已取消 / Move cancelled" end
    local p=Vector3(move.x,0,move.z)
    if h.actor:GetPosition():DistSq(p)<=1 then
        Move.Replace(owner,nil)
        if move.logout then
            -- Log out after the brain finishes this tick; the actor is removed.
            owner.lastPlayerOrder="正在下线 / Logging out"
            TheWorld:DoTaskInTime(0,function()
                local travel=TheWorld.components.wicker_shard_travel
                local ok,message=false,"本分片不可用 / Shard unavailable"
                if travel then ok,message=travel:SetOnline(false) end
                owner.lastPlayerOrder=(ok and "已在指定点下线 / Logged out at the mark · " or "下线失败 / Logout failed · ")..tostring(message)
                if not ok then Feedback.Refused({userid=move.user},"offline",message) end
                print("[Wickerbot] LOGOUT_AT_MARK "..owner.lastPlayerOrder)
            end)
            return "completed",owner.lastPlayerOrder
        end
        TheWorld.components.wicker_hearth:IncludeDestination(p)
        h.nextFarmScan,h.resourceScan=nil,nil
        owner.lastPlayerOrder="已到达指定点 / Reached the marked point"
        return "completed",owner.lastPlayerOrder
    end
    local runtime=Move.Runtime(move)
    -- A distant mark: the land search looks for a route
    -- first (as the Auto Walking mod does). She walks it around rivers and
    -- bays, and rows only when the land does not connect.
    local Route=require("wicker_long_route")
    local goal=p
    if not h.actor:GetCurrentPlatform() and not runtime.boat and h.actor:GetPosition():DistSq(p)>16^2 then
        local found=Route.Status(h.actor,runtime,p)
        if found=="searching" then
            move.message="正在寻找陆路 / Finding a land route"
            return false,move.message,.5
        end
        if found=="found" then
            runtime.landRoute=true
            goal=Route.Next(h.actor,runtime,require("wicker_land_navigation").Leg)
            if not goal then
                -- Pushed off the route: search again from here.
                Route.Kill(runtime.longRoute);runtime.longRoute,runtime.landRoute=nil,nil
                move.message="正在寻找陆路 / Finding a land route"
                return false,move.message,.5
            end
        end
    end
    -- Across the sea she rows; everywhere else she walks.
    local sailing,why,delay=require("wicker_boat_trip").Step(h,move,p)
    if sailing~=nil then
        if why then move.message=why end
        return sailing,why,delay
    end
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,goal)
    act.wickerStep="WALK_TO_MARK"
    act.validfn=function() return owner.moveOrder==move end
    act:AddFailAction(function()
        move.message="路径受阻，等待重试 / Path blocked, retrying"
        -- Search again from where she stands.
        Route.Kill(runtime.longRoute);runtime.longRoute,runtime.landRoute=nil,nil
    end)
    h.submit(act)
    return true
end

-- Stand-by: walk to the post, then wait there. Only Guide orders and her
-- survival needs take her away, and she walks back once they are done.
-- The Guide holder fighting near the post: she joins in (wicker_combat_assist).
function Orders.Standby(h)
    local owner=state()
    local post=owner.standby
    if not post then return "completed","待机已解除 / Stand-by ended" end
    local p=Vector3(post.x,0,post.z)
    if post.defend then
        local acted,why,delay,signal=require("wicker_command_hunt").Defend(h,post)
        if acted~=nil then return acted,why,delay,signal end
    else
        local Assist=require("wicker_combat_assist")
        local acted,why,delay,signal=Assist.Work(h,Assist.Player(post.user),p,nil,
            require("wicker_combat_response").BossGuard)
        if acted then return true end
        if signal then return false,why,delay,signal end
        if h.actor:GetPosition():DistSq(p)<=2.25 then
            if not post.arrived then
                post.arrived=true
                TheWorld.components.wicker_hearth:IncludeDestination(p)
                print(string.format("[Wickerbot] STANDBY_POST %.1f,%.1f",post.x,post.z))
            end
            return false,"待机中 / Standing by at the mark"
        end
    end
    post.arrived=nil
    local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,p)
    act.wickerStep="WALK_TO_STANDBY"
    act.wickerPost=post
    act.wickerBeside=true
    act.validfn=function() return owner.standby==post end
    act:AddFailAction(function() post.message="路径受阻，等待重试 / Path blocked, retrying" end)
    h.submit(act)
    return true
end

-- Follow: keep near the Guide holder who asked, and join their fights.
-- Away from her shard, a ghost, or gone: she waits where she is.
local FOLLOW_FAR=6
function Orders.Follow(h,escort,valid)
    local owner=state()
    local follow=owner.follow
    if not follow and not escort then return "completed","跟随已停止 / Stopped following" end
    local Assist=require("wicker_combat_assist")
    local player=escort or Assist.Player(follow.user)
    if not Assist.Usable(player) then return false,"等持书人回来 / Waiting for the Guide holder" end
    local actor=h.actor
    local there=player:GetPosition()
    local acted,why,delay,signal=Assist.Work(h,player,there,nil,
        require("wicker_combat_response").BossGuard,valid)
    if acted then return true end
    if signal then return false,why,delay,signal end
    if actor:GetPosition():DistSq(there)<=FOLLOW_FAR*FOLLOW_FAR or player:GetCurrentPlatform() then
        return false,"跟随中 / Following",.5
    end
    -- Walk to the player themself: the locomotor tracks them as they move.
    local act=BufferedAction(actor,player,ACTIONS.WALKTO)
    act.wickerStep="FOLLOW_HOLDER"
    act.wickerBeside=true
    act.validfn=function() return owner.follow==follow and Assist.Usable(player) and (not valid or valid()) end
    h.submit(act)
    return true
end

local ORDER_PATIENCE=120
local PATIENT={pasture_manure=true,manure=true,bulbs=true}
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
        elseif o.kind~="pasture_manure" then return finish(h,owner,o,"已取消 / Cancelled") end
    end
    local acted,why,notice=require(tasks[o.kind].worker).Work(h,s,o)
    if h.awaitCraft and (not acted or acted=="failed") then
        o.message="等待聊天栏制作许可 / Waiting for crafting permission"
        return false,o.message
    end
    if acted=="done" then
        if o.cancel and o.kind~="pasture_manure" then why="已取消 / Cancelled" end
        return finish(h,owner,o,why or "已完成 / Completed",true,notice=="skipped" and notice or nil)
    end
    if acted=="failed" then
        finish(h,owner,o,why or "未完成 / Incomplete",false)
        return "failed",owner.lastPlayerOrder
    end
    -- Helpers can settle a subtask (a cave trip or a set of rations). Only
    -- the Guide worker's own "done" receipt releases the assignment.
    if acted=="completed" or acted=="continue" then
        o.message,o.waited,o.waitingSeen=nil,nil,nil
        return "continue"
    end
    if acted then o.message,o.waited,o.waitingSeen=nil,nil,nil;return true end
    o.message=why or "等待执行下一步所需的物资或通路 / Waiting for supplies or access for the next step"
    -- A fight's own wait (a cooldown, a windup to sit out) is short and
    -- belongs to the fight: no patience clock, and its own wake signal.
    if type(notice)=="table" and notice.signal then
        o.waited,o.waitingSeen=nil,nil
        return false,o.message,notice.delay,notice.signal
    end
    -- An order that cannot take a single step for two minutes (a broken axe,
    -- no materials, no route) ends with its reason, so the queue, meals and
    -- home chores are not held up for days. Expeditions keep their own clocks.
    if not PATIENT[o.kind] then
        -- Count only time spent waiting on this order, not survival
        -- interludes or a reload (GetTime restarts), so gaps add at most 5 s.
        local now=GetTime()
        local gap=o.waitingSeen and now-o.waitingSeen or 0
        o.waited=(o.waited or 0)+math.max(0,math.min(gap,5))
        o.waitingSeen=now
        if o.waited>=ORDER_PATIENCE then
            finish(h,owner,o,"等待过久，已放弃："..o.message.." / Gave up after waiting: "..o.message,false,"timeout")
            return "failed",owner.lastPlayerOrder
        end
    end
    return false,o.message,3,notice=="home_access" and notice or "player_order"
end

return Orders
