-- One question at a time per resident. Only durable answers belong to
-- world/shard data. Pending questions and single uses belong to this session.
local Permission={}
local namespace="wicker_craft_permission"
-- Dedicated servers can advance TheSim:GetRealTime() far more slowly than wall time.
local function now() return os.time() end
local function product(recipe) return recipe.product or recipe.name end
local function resident(h)
    local s=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    if s and s.actor==h.actor and s._craftChat then return s end
end

local function announce(s,q,choice)
    print(string.format("[Wickerbot] CRAFT_REQUEST id=%d product=%s state=%s",q.id,q.item,tostring(choice)))
    s._craftChat(q.id,q.item,choice)
end

local function settle(s,q,choice)
    if s._craftQuestion~=q then return end
    s._craftQuestion=nil
    if q.timer then q.timer:Cancel() end
    if choice==1 or choice==3 then
        s.craftPermissions=s.craftPermissions or {}
        s.craftPermissions[q.item]=choice
    elseif choice==2 then
        s._craftOnce=s._craftOnce or {}
        s._craftOnce[q.item]={actor=q.actor,expires=now()+60}
    elseif choice==0 then
        -- A continuously true need must not ask the same question every minute.
        s._craftTimeout=s._craftTimeout or {}
        s._craftTimeout[q.item]={day=TheWorld.state.cycles,order=s.playerOrderSerial}
    end
    announce(s,q,choice)
    local b=s.actor and s.actor._wickerBrain
    if b then
        for id in pairs(q.waiters) do b.machine:Unblock(id) end
        b:WakeForDecision()
    end
end

local function poll(s)
    local q=s._craftQuestion
    if not q then return end
    if s.actor~=q.actor or not q.actor:IsValid() or q.actor:HasTag("playerghost") then settle(s,q,-1)
    elseif now()>=q.deadline then settle(s,q,0) end
end

function Permission.Reply(s,p,id,choice)
    if not s or not p or not p:IsValid() or p==s.actor or not p.userid or p.userid==""
        or p:HasTag("wicker_autonomous_survivor") or (choice~=1 and choice~=2 and choice~=3) then return false end
    poll(s)
    local q=s._craftQuestion
    if not q or q.id~=id then return false end
    settle(s,q,choice)
    return true
end

-- Opt-in only, from the isolated test launcher or the offline fixture.
-- Never persist simulated consent in a save or a shard transfer.
function Permission.Development(s)
    return s._developmentTest and TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0
end

local function automatic(s)
    return not s._scriptedHolder and Permission.Development(s)
end

local function allowed(s,item)
    local once=s._craftOnce and s._craftOnce[item]
    return automatic(s) or s.craftPermissions and s.craftPermissions[item]==1
        or once and once.actor==s.actor and now()<once.expires
end

-- A pending question cannot authorize a new debit. Optional preparations
-- yield until it settles. Previously approved products remain usable.
function Permission.Waiting(h,item)
    local s=resident(h)
    return s~=nil and s._craftQuestion~=nil and not allowed(s,item)
end

function Permission.Blocked(h,recipe)
    local s=resident(h)
    if not s or automatic(s) then return false end
    local item=product(recipe)
    local timeout=s._craftTimeout and s._craftTimeout[item]
    return s.craftPermissions and s.craftPermissions[item]==3 or
        timeout and timeout.day==TheWorld.state.cycles and timeout.order==s.playerOrderSerial or false
end

-- BufferBuild pays immediately. Retrying a paid placement must not
-- consume ingredients or request permission again.
function Permission.Buffer(h,r,canPay)
    local builder=h.actor.components.builder
    if builder:IsBuildBuffered(r.name) then return true end
    if not canPay() or not Permission.Check(h,r) then return false end
    builder:BufferBuild(r.name)
    require("robot/perception").Bump()
    return builder:IsBuildBuffered(r.name)
end

function Permission.Check(h,recipe)
    local s=resident(h)
    if not s then return true end
    poll(s)
    local item=product(recipe)
    if Permission.Blocked(h,recipe) then return false end
    if allowed(s,item) then return true end
    -- Only an explicitly independent offline player can decide without a
    -- Guide. This transient role is never inferred from an empty server.
    if s.soloPlayer and TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0
        and not s.playerOrder and not s._craftQuestion then return true end
    local q=s._craftQuestion
    if not q then
        s.craftSerial=(s.craftSerial or 0)+1
        q={id=s.craftSerial,item=item,actor=h.actor,deadline=now()+60,waiters={}}
        s._craftQuestion=q
        q.timer=s.inst:DoPeriodicTask(.5,function() poll(s) end)
        announce(s,q,4)
    end
    h.awaitCraft=q
    return false
end

-- Guard the actual ingredient debit too. A single approval is spent only
-- on a successful build, including an unplaced fire kit. Placing an already
-- paid kit consumes no new materials.
function Permission.Attach(s,actor)
    local builder=actor.components.builder
    if not builder or builder._wickerCraftGuard then return end
    builder._wickerCraftGuard=true
    local function guard(fn,buffer)
        return function(self,name,...)
            if s.actor~=actor then return fn(self,name,...) end
            -- DoBuild receives the live action point. A platform may have
            -- moved or a new detector appeared after the kit was paid for.
            if not buffer and not require("wicker_flingomatic").AllowsBuild(name,(...) or actor:GetPosition()) then
                return false
            end
            if self:IsBuildBuffered(name) then return fn(self,name,...) end
            local recipe=GetValidRecipe(name)
            if not recipe or not Permission.Check({actor=actor},recipe) then return false end
            local item=product(recipe)
            local once=not automatic(s) and s._craftOnce and s._craftOnce[item]
            if once then s._craftOnce[item]=nil end
            local result,reason=fn(self,name,...)
            if once and not result and not (buffer and self:IsBuildBuffered(name)) then s._craftOnce[item]=once end
            return result,reason
        end
    end
    builder.DoBuild=guard(builder.DoBuild,false)
    builder.BufferBuild=guard(builder.BufferBuild,true)
end

local function chatLine(item,answer)
    local name=STRINGS.NAMES[string.upper(item)] or item
    local zh=require("languages/loc").GetLocaleCode():sub(1,2)=="zh"
    if answer==4 then
        return zh and ("可以做「"..name.."」吗？60 秒内回复（1 永久允许，2 仅这次，3 禁止）")
            or ("May I craft "..name.."? Reply within 60s (1 always, 2 once, 3 never)")
    end
    local labels=zh and {[1]="以后可以制作",[2]="仅允许这一次",[3]="已禁止制作",[0]="等了 60 秒，这次不做了",[-1]="已取消"}
        or {[1]="always allowed",[2]="allowed once",[3]="blocked",[0]="timed out, skipped",[-1]="cancelled"}
    return name.." · "..labels[answer]
end

function Permission.Register(env,G)
    local ticket
    env.AddClientModRPCHandler(namespace,"chat",function(id,item,answer)
        if answer==4 then ticket=id elseif ticket==id then ticket=nil end
        if ChatHistory then
            local name=STRINGS.NAMES.WICKERBOTTOM or "Wickerbottom"
            ChatHistory:OnSay(0,nil,nil,name,"wickerbottom",chatLine(item,answer),{.77,.93,1,1},false,false,{})
        end
    end)
    env.AddModRPCHandler(namespace,"reply",function(p,id,n)
        Permission.Reply(TheWorld.components.wicker_survivor,p,id,n)
    end)
    -- The client sees the echoed native chat. Forward only its own exact
    -- numeric answer, with the question id that was on screen. The server
    -- supplies the actual sender and rejects stale or duplicate responses.
    if not G.TheNet:IsDedicated() then
        local say=G.Networking_Say
        G.Networking_Say=function(guid,userid,name,prefab,message,colour,whisper,emote,...)
            local id=ticket
            say(guid,userid,name,prefab,message,colour,whisper,emote,...)
            if id and not whisper and not emote and G.ThePlayer and G.ThePlayer.userid==userid
                and type(message)=="string" then
                local n=message:match("^%s*([123])%s*$")
                if n then env.SendModRPCToServer(env.GetModRPC(namespace,"reply"),id,tonumber(n)) end
            end
        end
    end
    Permission.Send=function(id,item,answer)
        for _,p in ipairs(AllPlayers) do
            if p.userid and p.userid~="" and not p:HasTag("wicker_autonomous_survivor") then
                env.SendModRPCToClient(env.GetClientModRPC(namespace,"chat"),p.userid,id,item,answer)
            end
        end
    end
end

return Permission
