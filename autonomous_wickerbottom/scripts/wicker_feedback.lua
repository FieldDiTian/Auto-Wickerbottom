-- Explain an unsuccessful task once to the player who issued it. Autonomous
-- chores have no issuer, so the players on her shard see those reports.
local Feedback={}
local namespace="wicker_feedback"
local stages={
    refused={"无法接单","Declined"}, failed={"没能完成","Could not finish"},
    blocked={"暂时做不到","Blocked"}, timeout={"等待超时，已放弃","Timed out"},
    skipped={"执行结果","Result"},
}
local explanations={
    ["native action failed"]="游戏未能执行这个动作，没有返回具体原因 / The game declined the action without giving a reason",
    ["no executable action"]="当前没有可以执行的动作 / No action is currently available",
    ["target changed"]="目标状态已改变 / The target changed",
    ["target removed"]="目标已消失 / The target disappeared",
    ["item no longer available"]="所需物品已被移走 / The item is no longer available",
    ["container in use"]="容器正被其他玩家使用 / Another player is using the container",
    ["pot occupied"]="锅正在使用中 / The pot is occupied",
    ["plant no longer ripe"]="目标已被采摘或尚未成熟 / The plant is no longer ripe",
    ["no walkable land route"]="找不到可通行的陆路 / No walkable land route",
    ["effect missing"]="动作结束后没有检测到预期效果 / The action had no confirmed effect",
    ["expected change missing"]="动作结束后没有检测到预期效果 / The action had no confirmed effect",
    ["timeout"]="动作超时 / Action timed out",
    ["awaiting torch supplies or safe fuel"]="缺少火把材料或可用燃料 / No torch supplies or safe fuel",
    ["no free crock pot"]="没有空锅 / No free crock pot",
    ["no room for the finished dish"]="背包没有空位装成品 / No room for the finished dish",
    ["no room for the crop harvest"]="背包没有空位装收成 / No room for the crop harvest",
    ["waiting for a safe route back or a clear walking leg"]="返程路线不安全或受阻 / The route back is unsafe or blocked",
    ["waiting for a safe pig village route"]="找不到去猪村的安全路线 / No safe route to the pig village",
    ["waiting for danger to pass"]="附近有危险，等安全了再继续 / Waiting for danger to pass",
    ["waiting for a lit route to the marked area"]="前往标记区的路上缺少照明 / The route to the marked area needs light",
    ["waiting at home for a teammate to revive me"]="我在家等队友复活我 / I need a teammate to revive me at home",
    ["no native migration action at this portal"]="这里无法穿越洞口 / Cannot travel through this portal",
    ["waiting for safe access to the crops"]="暂时无法安全靠近作物 / Cannot safely reach the crops yet",
    ["no open spot for the seeds in stock yet"]="没有适合现有种子的空地 / No open spot for the available seeds",
    ["NOHORTICULTURE"]="标记处附近没有可催长的作物 / No eligible crops near the reading mark",
}
local function localized(reason,zh)
    local a,b=reason:match("^(.-)%s*/%s+(.+)$")
    if a and a:find("[\128-\255]") then return zh and a or b end
    return reason
end

local function chat(stage,kind,id,book,reason,action,target)
    if not ChatHistory then return end
    local zh=require("languages/loc").GetLocaleCode():sub(1,2)=="zh"
    local names=STRINGS.NAMES
    local title=require("wicker_activity").Title(kind,zh)
    local parts={id~="" and "#"..id.." "..title or title}
    if book~="" then parts[#parts+1]=names[book:upper()] or book end
    if action~="" then
        local verb=STRINGS.ACTIONS and STRINGS.ACTIONS[action]
        if type(verb)=="table" then verb=verb.GENERIC end
        parts[#parts+1]=type(verb)=="string" and verb or action:lower():gsub("_"," ")
    end
    if target~="" and target~=book then parts[#parts+1]=names[target:upper()] or target end
    parts[#parts+1]=stages[stage][zh and 1 or 2]
    parts[#parts+1]=localized(reason,zh)
    ChatHistory:OnSay(0,nil,nil,names.WICKERBOTTOM or "Wickerbottom","wickerbottom",
        table.concat(parts," · "),{.77,.93,1,1},false,false,{})
end

function Feedback.Register(env)
    env.AddClientModRPCHandler(namespace,"explain",chat)
    local function localPlayers(user,...)
        local sent=false
        for _,p in ipairs(AllPlayers) do
            if p.userid and p.userid~="" and (not user or p.userid==user) and not p:HasTag("wicker_autonomous_survivor") then
                env.SendModRPCToClient(env.GetClientModRPC(namespace,"explain"),p.userid,...)
                sent=true
            end
        end
        return sent
    end
    env.AddShardModRPCHandler(namespace,"relay",function(_,session,user,...)
        if TheWorld.meta.session_identifier==session and user and user~="" then localPlayers(user,...) end
    end)
    Feedback.Send=function(user,...)
        if localPlayers(user,...) or not user then return end
        -- The holder can stay on the surface while a worker travels below.
        local travel=TheWorld.components.wicker_shard_travel
        for id in pairs(travel and travel.peers or {}) do
            local peer=travel:Peer(id)
            if peer then
                env.SendModRPCToShard(env.GetShardModRPC(namespace,"relay"),id,peer.session,user,...)
            end
        end
    end
end

local function report(stage,kind,order,reason,step,why)
    local id=order and order.id and tostring(order.id) or ""
    local book=order and order.book or ""
    local action=step and step.action or ""
    local target=step and step.target and tostring(step.target) or ""
    reason=tostring(reason or "no executable action"):gsub("[\r\n]"," ")
    reason=reason:match("^重新检查当前指令 / Rechecking the order · (.*)$") or reason
    reason=explanations[reason] or reason
    print(string.format("[Wickerbot] FEEDBACK %s kind=%s order=%s book=%s action=%s target=%s reason=%s%s",
        stage,kind,id,book,action,target,reason,why and " | why="..why or ""))
    if Feedback.Send then
        -- An unavailable chat transport must never keep the failed order
        -- at the head of the queue, causing it to run again.
        local ok,err=pcall(Feedback.Send,order and order.user,stage,kind,id,book,reason,action,target)
        if not ok then print("[Wickerbot] FEEDBACK delivery error",err) end
    end
end

function Feedback.Refused(player,kind,reason)
    report("refused",type(kind)=="string" and kind or "player_order",{user=player and player.userid},reason)
end

function Feedback.Order(o,stage,reason)
    if not o.cancel then report(stage,o.kind,o,reason) end
end

-- Do not save chat cooldowns in the player's order or task history.
local reported=setmetatable({}, {__mode="k"})
local progress={
    ["待机中 / Standing by at the mark"]=true, ["跟随中 / Following"]=true, ["等持书人回来 / Waiting for the Guide holder"]=true, ["正在寻找陆路 / Finding a land route"]=true,
    ["划船中 / Rowing"]=true, ["检查配方 / Checking recipes"]=true,
    ["等待聊天栏制作许可 / Waiting for crafting permission"]=true,
    ["waiting for the previous book effect"]=true, ["settling the previous read"]=true,
    ["no meal needed"]=true, ["no finished dish to collect"]=true,
    ["食材有变，重新规划 / Ingredients changed; planning again"]=true,
}
function Feedback.Task(owner,event,task,reason,why)
    local failed=event=="failed"
    if not failed and event~="waiting" and event~="unavailable" then return end
    if event=="waiting" and task.wait and task.wait.signal=="combat_cooldown" then return end
    local key=task.id
    -- On stand-by or following, her fight steps beside the player (a dodge,
    -- an approach re-aimed every few frames, a wait for its windup) are not
    -- the order failing or refused. A blocked walk to the post still is.
    if key=="standby" or key=="follow" then
        local step=task.inProgress or owner.machine and owner.machine.retries and owner.machine.retries[key]
        local action=step and tostring(step.action or "") or ""
        if action:find("^DUEL_") or action:find("^HUNT_") or action:find("^GROUP_") or action:find("^ENCOUNTER")
            or action=="ATTACK" then return end
        if event~="failed" and type(reason)=="string" and not reason:find(" / ",1,true) then return end
    end
    local o
    if key=="player_order" then
        -- The worker already reported this outcome before advancing the queue.
        if failed and reason==owner.lastPlayerOrder then return end
        o=owner.playerOrder
        if not o or o.cancel or o.rejected then return end
    elseif key=="force_move" then o=owner.moveOrder
    elseif key=="standby" then o=owner.standby
    elseif key=="follow" then o=owner.follow
    elseif event=="waiting" and not explanations[reason] then
        -- Ordinary animation, growth and cooking timers are not refusals.
        local text=tostring(reason):lower()
        if not (text:match("^no ") or text:find("unavailable",1,true) or text:find("shortage",1,true)
            or text:find("blocked",1,true) or text:find("unsafe",1,true) or text:find("cannot",1,true)
            or text:find("waiting for a safe",1,true) or text:find("no room",1,true)) then return end
    end
    if not failed and (progress[reason] or type(reason)=="string" and reason:find("Waiting for the pots",1,true)) then return end
    local scope=o or owner
    local seen=reported[scope] or {}
    reported[scope]=seen
    local now=GetTime()
    -- Keep distinct reasons when the same two obstacles alternate. The
    -- regular TASK log still records every attempt.
    for id,untilTime in pairs(seen) do if untilTime<=now then seen[id]=nil end end
    local stage=failed and "failed" or "blocked"
    local signature=key.."/"..stage.."/"..tostring(reason)
    if seen[signature] then return end
    seen[signature]=now+60
    local retries=owner.machine and owner.machine.retries
    report(stage,o and o.kind or key,o,reason,task.inProgress or retries and retries[key],why)
end

return Feedback
