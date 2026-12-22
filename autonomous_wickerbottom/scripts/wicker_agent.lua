-- The adviser bridge (docs/design/AGENT_INTERFACE.md). An outside
-- deliberator, typically a language model run by a program beside the
-- game, reads the situation brief (robot/brief) and sends tool calls
-- (robot/advice). This file is the only place the two meet the live world.
--
-- What crosses the bridge is slow and optional. She never waits for it:
-- with no adviser, a slow one or a wrong one she plays exactly as the
-- symbolic core decides. Nothing here builds a BufferedAction, ranks a
-- task or touches the task machine. Each accepted call lands in an entry
-- that already exists and keeps its own rules:
--   stock targets, craft goals, pantry, hunting  the strategy agenda
--   exploration                                  wicker_explore.Want
--   orders                                       wicker_player_orders
--   speech                                       the stock talker
-- so advised work is admitted, ranked, interrupted and verified like the
-- core's own, below Guide orders and survival.
--
-- Transport is a mailbox of persistent strings in the shard's save folder
-- (the game gives mods no socket): the brief is written to OUT, messages
-- are read from IN, and WickerAgentSubmit / WickerAgentBrief are the same
-- two calls for the server console. Agent.Transport may be replaced.
local Brief=require("robot/brief")
local Advice=require("robot/advice")
local Agent={
    POLL=2,          -- seconds between inbox reads and event checks
    PERIOD=10,       -- seconds between briefs when nothing was received
    SPOKEN=120,      -- an order needs a chat line from its player this recently
    EVENTS=24,       -- recent events kept
    UTTERANCE=160,   -- characters kept of a chat line
    MESSAGE=16384,   -- bytes accepted in one message
    REPLIES=4,       -- answered messages kept in the brief
    EXPLORE=240,     -- default seconds an exploration request stands
    OUT="wicker_agent_out.json",IN="wicker_agent_in.json",TOOLS="wicker_agent_tools.json",
}
-- Orders an adviser may pass on. Summoning a boss, going offline and the
-- standing area settings stay with the Guide itself.
Agent.ORDERS={till=true,chop=true,mine=true,dig=true,tend=true,plant=true,water=true,harvest=true,fertilize=true,
    cook=true,read=true,collect=true,hold=true,hunt=true,battle=true,move=true,standby=true,end_standby=true,
    follow=true,end_follow=true,cancel=true,status=true}

local state
local hooked=false
local loaded -- the store table this session has already validated

local function json() return require("json") end
local function encode(v)
    local j=json()
    return (j.encode_compliant or j.encode)(v)
end
local function decode(text)
    local ok,v=pcall(json().decode,text)
    return ok and v or nil
end
local function safe(fn,...)
    local ok,a,b=pcall(fn,...)
    if not ok then print("[Wickerbot] AGENT error "..tostring(a)) return nil end
    return a,b
end

Agent.Transport={
    Publish=function(name,text,done)
        TheSim:SetPersistentString(name,text,false,done)
    end,
    Fetch=function(name,done)
        TheSim:GetPersistentString(name,function(ok,text) done(ok and text or nil) end)
    end,
}

local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end
local function map() return require("robot/atlas").Local(TheWorld) end

-- The fractional game day: advice lapses at the same hour it was given.
local function today()
    local s=TheWorld.state
    return (s.cycles or 0)+1+(s.time or 0)
end

-- The advice store lives in the shard's atlas map, so it is saved and
-- rolled back with the world.
function Agent.Store()
    local m=map()
    if not m then return nil end
    if m.adviser==nil or m.adviser~=loaded then
        m.adviser=Advice.Load(m.adviser)
        loaded=m.adviser
    end
    return m.adviser
end

local function house()
    local o=owner()
    local brain=o and o.robotBrain
    local actor=o and o.actor
    if not brain or not actor or brain.actor~=actor or not actor:IsValid() then return nil end
    return brain.house,brain,actor
end

-- Lay live advice on the core's agenda again (wicker_strategy.Compose)
-- and let the craft goal look at the new list.
local function recompose()
    local h=house()
    if not h then return end
    require("wicker_strategy").Compose(h)
    require("wicker_craft_goal").Forget(h)
end

local function event(kind,data)
    local store=Agent.Store()
    if not state or not store then return end
    data=data or {}
    data.type,data.seq,data.day=kind,Advice.Serial(store),math.floor(today()*100)/100
    local list=state.events
    list[#list+1]=data
    while #list>Agent.EVENTS do table.remove(list,1) end
    state.dirty=true
    return data
end

local function record(kind,data)
    require("wicker_recorder").Note(kind,data)
end

local function player(userid)
    for _,p in ipairs(AllPlayers or {}) do
        if p.userid==userid and not p:HasTag("wicker_autonomous_survivor") then return p end
    end
end

local function guideOf(p)
    local inv=p.components.inventory
    if not inv then return nil end
    local function mine(item) return item.prefab=="wicker_command_quill" end
    local found=inv:FindItem(mine)
    if found then return found end
    for _,item in pairs(inv.equipslots or {}) do
        if mine(item) then return item end
    end
end

local function order(args)
    if not Agent.ORDERS[args.kind] then return false,"order "..args.kind.." is not open to an adviser" end
    local Orders=require("wicker_player_orders")
    local p=player(args.user)
    if not p then
        -- A headless training world has no player; its named script
        -- holder may order what Orders.Scripted allows, and only there.
        if TheNet and TheNet.IsDedicatedOfflineCluster and TheNet:IsDedicatedOfflineCluster() then
            return Orders.Scripted(args.user,args.kind,args.args or {})
        end
        return false,"player "..args.user.." is not in this world"
    end
    local heard=state.spoke[args.user]
    if not heard or GetTime()-heard>Agent.SPOKEN then
        return false,"that player has not spoken in the last "..Agent.SPOKEN.." seconds"
    end
    local quill=guideOf(p)
    if not quill then return false,"that player does not hold the Wickerbottom Guide" end
    return Orders.Issue(p,quill,args.kind,args.args or {})
end

local function speak(args)
    local _,_,actor=house()
    local talker=actor and actor.components.talker
    if not talker then return false,"she is not in this world" end
    talker:Say(args.text)
    return true
end

local handlers={
    request_exploration=function(args)
        if not house() then return false,"she is not in this world" end
        -- The core's own request (a mission lead, a home site) stands; an
        -- adviser may renew only its own.
        local want=owner().exploreWant
        if want and (not want.until_ or GetTime()<=want.until_) and not tostring(want.reason):find("^adviser: ") then
            return false,"she is already exploring: "..tostring(want.reason)
        end
        require("wicker_explore").Want("adviser: "..args.reason,args.seconds or Agent.EXPLORE)
        return true
    end,
    issue_order=order,
    say=function(args,store)
        local ok,why=speak(args)
        if ok and args.reply_to then Advice.Handle(store,args.reply_to,today()) end
        return ok,why
    end,
    write_note=function(args,store) return Advice.Note(store,args.key,args.text) end,
    retract_advice=function(args,store)
        local r,why=Advice.Retract(store,args.id)
        if r then recompose() end
        return r~=nil,why
    end,
    acknowledge=function(args,store)
        Advice.Handle(store,args.id,today())
        return true
    end,
}

local checks={
    known=function(name) return Prefabs~=nil and Prefabs[name]~=nil end,
    craftable=function(name) return GetValidRecipe~=nil and GetValidRecipe(name)~=nil end,
}

local function apply(store,call,author)
    local ok,tool,args=Advice.Check(call,checks)
    if not ok then return {tool=type(call)=="table" and call.tool or nil,ok=false,error=tool} end
    local out={tool=tool.name,ok=true}
    if tool.overlay then
        local r,why=Advice.Accept(store,tool.name,args,today(),author)
        if not r then out.ok,out.error=false,why else out.id,out.expires=r.id,r.expires end
    else
        local done,why=handlers[tool.name](args,store)
        if done==false then out.ok,out.error=false,tostring(why) elseif why~=nil then out.note=tostring(why) end
    end
    return out,tool.overlay and out.ok
end

-- One message: {id=..., author=..., calls={{tool=...,args={...}},...}}.
-- Returns the reply table. A message id is answered once.
function Agent.Receive(message)
    local store=Agent.Store()
    if not state or not store then return {ok=false,error="the adviser bridge is not running"} end
    if state.mode~="advise" then return {ok=false,error="the bridge is read-only (agent option)"} end
    if type(message)~="table" or type(message.id)~="string" or #message.id==0 or #message.id>64
        or type(message.calls)~="table" then
        return {ok=false,error="a message needs an id and a list of calls"}
    end
    if message.id==store.lastMessage then return {ok=false,id=message.id,error="already answered"} end
    store.lastMessage=message.id
    local author=type(message.author)=="string" and message.author:sub(1,48) or "adviser"
    local results,changed={},false
    for i,call in ipairs(message.calls) do
        local out,overlay
        if i>Advice.CALLS then
            out={tool=type(call)=="table" and call.tool or nil,ok=false,error="more than "..Advice.CALLS.." calls in one message"}
        else
            out,overlay=apply(store,call,author)
        end
        changed=changed or overlay
        results[i]=out
        record("advice",{tool=tostring(out.tool),ok=out.ok,error=out.error,id=out.id,author=author})
        print(string.format("[Wickerbot] ADVICE %s %s%s",tostring(out.tool),out.ok and "accepted" or "refused",
            out.error and (" | "..out.error) or ""))
    end
    if changed then recompose() end
    local reply={ok=true,id=message.id,results=results}
    state.replies[#state.replies+1]={id=message.id,results=results}
    while #state.replies>Agent.REPLIES do table.remove(state.replies,1) end
    state.dirty=true
    return reply
end

local function mailbox(text)
    if type(text)~="string" or #text==0 then return end
    if #text>Agent.MESSAGE then
        if state.oversize~=#text then
            state.oversize=#text
            print("[Wickerbot] AGENT message ignored: "..#text.." bytes")
        end
        return
    end
    local message=decode(text)
    local store=Agent.Store()
    if type(message)~="table" or not store or message.id==store.lastMessage then return end
    Agent.Receive(message)
end

local function points(m)
    local rows={}
    for _,id in ipairs(m and m.keys or {}) do
        local p=m.cells[id]
        if p then rows[#rows+1]=p end
    end
    return rows
end

-- Gather the plain data the brief is made of. Reads only.
local function source()
    local w=TheWorld
    local s=w.state or {}
    local o=owner()
    local h,brain,actor=house()
    local m=map()
    local store=Agent.Store()
    local hearth=w.components.wicker_hearth
    local home=hearth and hearth:GetHome()
    local src={version=state.version,shard=state.shard,handled=store and store.handled,
        clock={day=(s.cycles or 0)+1,time=s.time,phase=s.phase,season=s.season,seasonLeft=s.remainingdaysinseason,
            cave=w:HasTag("cave")},
        home=home and {x=home.x,z=home.z} or nil,events=state.events,notes=store and store.notes}
    if o then
        src.status=o:GetStatus()
        src.order,src.queue,src.move=o.playerOrder,o.orderQueue,o.moveOrder
        src.standby,src.follow,src.lastOrder=o.standby,o.follow,o.lastPlayerOrder
        src.mission,src.craftGoal,src.commitment,src.exploreWant=o.missionStage,o.craftGoal,o.commitment,o.exploreWant
        src.missionStep=o.missionStep
    end
    if actor then
        local x,_,z=actor.Transform:GetWorldPosition()
        src.position={x=x,z=z}
        src.vitals,src.drives=brain.vitals,brain.drives
        src.watch,src.now=require("wicker_stuck").View(brain),GetTime()
        local inv=actor.components.inventory
        local worn={}
        for slot,item in pairs(inv and inv.equipslots or {}) do worn[tostring(slot)]=item.prefab end
        src.equipment=worn
    end
    if h then
        src.forecast,src.agenda=h.strategyForecast,h.strategyAgenda
        if h.counts then src.counts=h:counts() end
    end
    if m then
        src.points=points(m)
        local seen=require("robot/atlas").Explored(m)
        local failed=0
        for _ in pairs(seen.failed or {}) do failed=failed+1 end
        src.explored={cells=seen.count,cellSize=require("robot/explored").CELL,unreachable=failed}
    end
    if store then
        local live={}
        for i,r in ipairs(Advice.Active(store,today())) do
            live[i]={id=r.id,tool=r.kind,args=r.args,reason=r.reason,author=r.author,expires=r.expires}
        end
        src.advice=live
    end
    return src
end

function Agent.Brief()
    if not state then return nil end
    local b=Brief.Build(source())
    state.seq=state.seq+1
    b.seq,b.mode=state.seq,state.mode
    b.inbox={last=(Agent.Store() or {}).lastMessage,replies=state.replies}
    return b
end

local function publish(name,text)
    if state.writing[name] then
        state.waiting[name]=text
        return
    end
    state.writing[name]=true
    local s=state
    Agent.Transport.Publish(name,text,function()
        s.writing[name]=nil
        local nextText=s.waiting[name]
        s.waiting[name]=nil
        if nextText and state==s then publish(name,nextText) end
    end)
end

-- What changed since the last look, as events the adviser can react to.
local function watch()
    local o=owner()
    if not o then return end
    local last=state.last
    local current=o.playerOrder
    local id=current and current.id
    if last.order and last.order~=id then
        event("order_ended",{order=last.order,kind=last.kind,result=o.lastPlayerOrder})
    end
    last.order,last.kind=id,current and current.kind
    local _,brain=house()
    local ghost=brain and brain.vitals and brain.vitals.ghost or false
    if brain and ghost~=last.ghost then
        if last.ghost~=nil then event(ghost and "died" or "revived") end
        last.ghost=ghost
    end
    local report=brain and brain.stuckReport
    if report and report.at~=last.stuck then
        last.stuck=report.at
        event("stuck",{rule=report.rule,task=report.task,action=report.action})
    end
    local stage=o.missionStage
    local node=stage and (tostring(stage.line).."/"..tostring(stage.node).."/"..tostring(stage.status))
    if node~=last.node then
        if last.node and stage then event("mission",{line=stage.line,node=stage.node,status=stage.status}) end
        last.node=node
    end
end

local function tick()
    local store=Agent.Store()
    if not store then return end
    watch()
    local _,lapsed=Advice.Active(store,today())
    if lapsed>0 then
        print("[Wickerbot] ADVICE lapsed "..lapsed)
        recompose()
        state.dirty=true
    end
    if state.mode=="advise" then
        local s=state
        Agent.Transport.Fetch(Agent.IN,function(text)
            if state==s then safe(mailbox,text) end
        end)
    end
    local now=GetTime()
    if state.dirty or now-state.sent>=Agent.PERIOD then
        state.dirty,state.sent=false,now
        publish(Agent.OUT,encode(Agent.Brief()))
    end
end

local function heard(guid,userid,name,message,whisper,emote)
    if not state or whisper or emote or type(message)~="string" or type(userid)~="string" or userid=="" then return end
    local p=player(userid)
    if not p then return end
    state.spoke[userid]=GetTime()
    local text=message:gsub("%c"," "):sub(1,Agent.UTTERANCE)
    event("utterance",{user=userid,name=type(name)=="string" and name:sub(1,48) or nil,text=text,
        holdsGuide=guideOf(p)~=nil})
end

-- The agenda overlay wicker_strategy calls with the core's own agenda.
local function overlay(base,ctx)
    local store=Agent.Store()
    if not state or state.mode~="advise" or not store then return base end
    local live=Advice.Active(store,today())
    if #live==0 then return base end
    return Advice.Overlay(base,live,ctx)
end

-- Console entries (dedicated servers read Lua from stdin).
function Agent.Submit(text)
    local message=type(text)=="table" and text or decode(tostring(text))
    local reply=safe(Agent.Receive,message) or {ok=false,error="the message failed"}
    return encode(reply)
end

-- mode: "off", "read" (publish the brief only) or "advise" (also accept
-- tool calls).
function Agent.Install(world,version,mode)
    state=nil
    require("wicker_strategy").Overlay=nil
    if (mode~="read" and mode~="advise") or not world or not world.DoPeriodicTask then return end
    local s={world=world,version=version,mode=mode,shard=world:HasTag("cave") and "Caves" or "Master",
        seq=0,sent=-math.huge,dirty=true,events={},replies={},spoke={},last={},writing={},waiting={}}
    state=s
    require("wicker_strategy").Overlay=overlay
    if not hooked and rawget(_G,"Networking_Say") then
        hooked=true
        local say=rawget(_G,"Networking_Say")
        rawset(_G,"Networking_Say",function(guid,userid,name,prefab,message,colour,whisper,isemote,...)
            safe(heard,guid,userid,name,message,whisper,isemote)
            return say(guid,userid,name,prefab,message,colour,whisper,isemote,...)
        end)
    end
    rawset(_G,"WickerAgentSubmit",Agent.Submit)
    rawset(_G,"WickerAgentBrief",function() return encode(safe(Agent.Brief) or {}) end)
    publish(Agent.TOOLS,encode({schema=Brief.SCHEMA,version=version,mode=mode,tools=Advice.Tools(),
        orders=Agent.ORDERS,files={brief=Agent.OUT,inbox=Agent.IN},
        message={id="unique text",author="who is advising",calls={{tool="tool name",args={}}}}}))
    world:DoPeriodicTask(Agent.POLL,function() if state==s then safe(tick) end end)
    print("[Wickerbot] AGENT bridge "..mode.." on "..s.shard)
end

return Agent
