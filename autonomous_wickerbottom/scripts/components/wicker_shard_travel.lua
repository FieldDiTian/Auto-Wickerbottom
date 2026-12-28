-- One stock player record moves on Klei's shard transaction queue. The source
-- checkpoints the empty world and its outbox before the other shard can spawn
-- the player. A receiver acknowledges only after its own world snapshot.
local TRANSFER="autonomous_wickerbottom/player/1"
local function here() return tostring(TheShard:GetShardId()) end
local function cave(inst) return inst:HasTag("cave") end
local function sid(inst) return inst.meta.session_identifier end
-- The engine hands on the messages of one sender's tick per frame. At sixteen
-- times speed an empty cave ran three times as fast as the surface and sent five
-- presence messages a second: they queued up, each trip home waited longer (24
-- seconds, then over 45) and she was in neither world (SV1, days 217 and 283).
-- So the messages that repeat are also paced by the clock on the wall, and a
-- neighbour heard from within five seconds of it is there, at any speed.
local HELLO_WALL,RESEND_WALL,FRESH,FRESH_WALL=1,5,14,5
local function fresh(peer)
    return GetTime()-peer.at<=FRESH or peer.wall~=nil and os.time()-peer.wall<=FRESH_WALL
end

local Travel=Class(function(self,inst)
    self.inst=inst
    self.epoch,self.durable=0,0
    self.owner=not cave(inst) and Shard_IsMaster() and here() or SHARDID.MASTER
    self.peers,self.knownShards={},{}
end)

function Travel:OwnsPlayer()
    return self.owner==here()
end

-- The master is the only shard that can allocate the first actor. A cave
-- ritual announces its saved request; the master's normal checkpointed
-- transaction grants that cave the right to create the stock player there.
function Travel:HasSummoned()
    local s=self.inst.components.wicker_survivor
    return self.dismissing or self.summoned==true or s.actor~=nil or s.record~=nil or self.incoming~=nil or self.firstSpawn~=nil
        or self.summoned==nil and self.epoch>0 and not self.vacancy
end

function Travel:AllowTestSpawn()
    return Shard_IsMaster() and self:OwnsPlayer() and not self.vacancy and not self:HasSummoned()
end

local function validPoint(x,z)
    return type(x)=="number" and type(z)=="number" and math.abs(x)<65536 and math.abs(z)<65536
end

local release

local function occupied(self)
    local s=self.inst.components.wicker_survivor
    if s.record or self.firstSpawn or self.burnEnds or self.leaving or self.outbox or self.incoming
        or self.dismissing or s.actor and s.actor:IsValid() then return true end
    for _,entity in pairs(Ents or {}) do
        if entity:HasTag("wicker_autonomous_survivor") and entity:IsValid() then return true end
    end
    return false
end

-- Only the shard that durably owns the resident may declare her missing.
-- A saved trip/arrival describes her itinerary even while she is stationary.
-- A queued transfer, a stored player (including an offline ghost), and a
-- reserved ritual all still own the singleton.
function Travel:MissingResident()
    if not self.initialReady or not self:OwnsPlayer()
        or not (self.summoned or self.summoned==nil and self.epoch>0 and not self.vacancy)
        or occupied(self) then self.lossProbe=nil;return false end
    -- Old snapshots predate knownShards. Native paired portals retain their
    -- destination even when the other server is unavailable.
    for id in pairs(Shard_GetConnectedShards()) do self.knownShards[tostring(id)]=true end
    for _,v in ipairs(ShardPortals or {}) do
        local m=v.components.worldmigrator
        if m and m.linkedWorld then self.knownShards[tostring(m.linkedWorld)]=true end
    end
    if not self.lossProbe then
        self.lossProbe=tostring(sid(self.inst)).."/"..self.epoch.."/"..tostring(GetTime())
    end
    if self.durable<self.epoch then return false end
    for id in pairs(self.knownShards) do
        local peer=self.peers[id]
        if id~=here() and (not Shard_IsWorldAvailable(id) or not peer or not fresh(peer)
            or peer.clearProbe~=self.lossProbe) then return false end
    end
    return true
end

function Travel:TrySummon(point)
    if not point or not validPoint(point.x,point.z) or self.summonRequest then return false end
    -- A resident from a pre-origin save can claim her first home with a
    -- fresh Singularity. No character is spawned or moved in this case.
    local hearth=self.inst.components.wicker_hearth
    local s=self.inst.components.wicker_survivor
    if point.origin and self.initialReady and self:OwnsPlayer() and (s.record or s.actor and s.actor:IsValid())
        and hearth and not hearth:GetHome() and not (self.trip or self.incoming or self.outbox or self.leaving or self.firstSpawn or self.dismissing) then
        hearth:SetHome(point.origin)
        if point.ritual and point.ritual.kind=="drop" and self.onGroundBurn then self.onGroundBurn(point.ritual) end
        return true
    end
    if point.origin and self:MissingResident() then release(self,true,true) end
    if self:HasSummoned() then
        if self.lossProbe then
            for _,peer in pairs(self.peers) do
                if peer.clearProbe=="!"..self.lossProbe then return false end
            end
            return false,"checking"
        end
        local owner=self:Peer(self.owner)
        if owner and owner.probe then return false,"checking" end
        return false
    end
    if not self.outbox and occupied(self) then return false end
    if Shard_IsMaster() then
        if not self:OwnsPlayer() then return false end
        if self.vacancy then self.epoch=self.epoch+1 end
        self.summoned,self.firstSpawn=true,point
        self:Land()
        -- The caller is still settling native burning/consumption of the paper.
        if self.durable<self.epoch then self.inst:DoTaskInTime(0,function() self:RequestCheckpoint() end) end
    elseif cave(self.inst) and self.inst.components.shardtransactionsteps then
        self.summonRequest=point
        self.requestVacancy=self.vacancy or 0
        self:Hello()
        return false,"pending"
    else
        return false
    end
    return true
end

local function finishRequest(self,accepted)
    local request=self.summonRequest
    local ok=not self.onSummonResult or request and self.onSummonResult(request,accepted)~=false
    self.summonRequest,self.requestVacancy,self.denied=nil,nil,nil
    return ok
end

local function denyRequest(self)
    if not self.summonRequest then return end
    if self.initialReady and self.spawn then finishRequest(self,false) else self.denied=true end
end

local function vacate(self,epoch)
    self.epoch,self.vacancy,self.summoned=epoch,epoch,false
    self.lossProbe=nil
    self.owner=Shard_IsMaster() and here() or SHARDID.MASTER
    self.trip,self.incoming,self.arrival,self.firstSpawn,self.outbox=nil,nil,nil,nil,nil
    self.requested,self.sentAt,self.leaving=nil,nil,nil
    if self.inst.components.wicker_hearth then self.inst.components.wicker_hearth:SetHome(nil) end
    self.inst.components.wicker_survivor:ForgetResident()
end

release=function(self,missing,settlingPaper)
    local session=self.masterSession or self.arrival and self.arrival.sessionid
    local master=self:Peer(SHARDID.MASTER)
    vacate(self,self.epoch+1)
    if cave(self.inst) then
        -- The master can grant another actor only after the cave has saved
        -- the absence and all of the actual drops in the same world snapshot.
        self.outbox={epoch=self.epoch,to=SHARDID.MASTER,destSession=session or master and master.session,vacated=true,
            craftPermissions=self.inst.components.wicker_survivor.craftPermissions or {},preferredDishes=self.inst.components.wicker_survivor.preferredDishes or {}}
    end
    if settlingPaper then
        self.inst:DoTaskInTime(0,function() self:RequestCheckpoint() end)
    else
        self:RequestCheckpoint()
    end
    if missing then print("[Wickerbot] missing resident confirmed on owner shard",here(),self.epoch) end
end

-- Recover held construction/bundling items before counting and dropping the
-- inventory. These are the resident-only parts of the native OnDespawn path.
-- OnDespawn itself can also empty a follower's inventory under world settings.
local function prepareDismiss(actor,dropFn)
    actor:ClearBufferedAction()
    if actor.sleepingbag then
        actor.sleepingbag.components.sleepingbag:DoWakeUp(true)
        actor.sleepingbag=nil
    end
    actor:OnWakeUp()
    local c=actor.components
    c.rider:ActualDismount()
    c.bundler:StopBundling()
    c.constructionbuilder:StopConstruction()
    c.locomotor:StopMoving()
    c.locomotor:Clear()
    return dropFn(actor)
end

function Travel:SetOnline(online,player)
    local s=self.inst.components.wicker_survivor
    if online and self.initialReady and (not self:HasSummoned() or self:MissingResident()) then
        local inventory=player.components.inventory
        local paper=inventory:FindItem(function(v) return v.prefab=="wicker_summoning_papyrus" end)
        if not paper then return false,"召唤需要一张维克巴顿奇点 / Carry a Singularity to summon her" end
        if require("wicker_summoning").Invoke(player,paper,"guide") then
            return true,"已请求召唤奶奶 / Summon requested"
        end
        return false,"此处暂时无法召唤 / Cannot summon here yet"
    end
    if not self.initialReady or not self:OwnsPlayer() or self.leaving or self.incoming or self.firstSpawn
        or self.dismissing or self.trip then
        return false,"请等奶奶完成分片行程 / Wait for her shard trip to finish"
    end
    if online then
        if s.actor and s.actor:IsValid() then return true,"奶奶已在线 / Already online" end
        if not s.offline or not s.record then return false,"请先召唤奶奶 / Summon her first" end
        self.spawn()
        if not s.actor then return false,"无法恢复奶奶 / Could not restore Wickerbottom" end
        s.offline=nil
        return true,"奶奶已上线 / Wickerbottom is online"
    end
    if s.offline then return true,"奶奶已下线 / Already offline" end
    if s.swap then return false,"请先换回控制权 / Swap control back first" end
    local actor=s.actor
    if not actor or not actor:IsValid() then return false,"本分片没有奶奶 / No resident on this shard" end
    if not prepareDismiss(actor,require("wicker_quill_dismiss").DropPossessions) then
        return false,"有物品暂时无法掉落 / An item cannot be dropped yet"
    end
    actor.components.inventory:CloseAllChestContainers()
    local record,refs=actor:GetSaveRecord()
    if not record then return false,"无法保存奶奶 / Could not save Wickerbottom" end
    s.savedBookLoans=require("wicker_book_shelf").Save(s)
    s.savedFaunaHeld=require("wicker_fauna_claims").Save(s).held
    s.taskState=s.machine and s.machine:Save() or s.taskState
    s.record,s.pendingRefs,s.worldEntities=record,refs,{}
    for _,guid in ipairs(refs or {}) do
        if Ents[guid] then s.worldEntities[guid]={entity=Ents[guid]} end
    end
    s.offline,s.actor,s.machine=true,nil,nil
    actor:Remove()
    return true,"奶奶已下线，随身物品已掉落 / Offline, belongings dropped"
end

function Travel:Dismiss(actor,dropFn)
    local resident=self.inst.components.wicker_survivor
    if self.dismissing or resident.swap or not self:OwnsPlayer() or not actor or resident.actor~=actor or not actor:IsValid()
        or type(dropFn)~="function" then return false end
    self.dismissing=true
    local ok,result=pcall(prepareDismiss,actor,dropFn)
    if not ok or result==false then
        self.dismissing=nil
        if not ok then error(result) end
        return false
    end
    if self.onDismiss then
        local visible,reason=pcall(self.onDismiss,actor)
        if not visible then print("[Wickerbot] dismissal effect failed",reason) end
    end
    actor:Remove()
    release(self)
    self.dismissing=nil
    self:Hello()
    return true
end

function Travel:Portal()
    return self.arrival and GetMigrationPortalFromMigrationData(self.arrival) or nil
end

function Travel:Peer(id)
    local p=self.peers[tostring(id)]
    if p and fresh(p) and Shard_IsWorldAvailable(tostring(id)) and
        (cave(self.inst) and tostring(id)==SHARDID.MASTER and not p.cave or
        not cave(self.inst) and Shard_IsMaster() and p.cave) then return p end
end

function Travel:HasCave()
    if not cave(self.inst) then
        for id in pairs(self.peers) do if self:Peer(id) then return true end end
    end
    return false
end

local function recall(self,trip)
    if not trip or trip.recalled then return end
    trip.recalled=true
    trip.stop=trip.stop or "issuer recalled expedition"
    local actor=self.inst.components.wicker_survivor.actor
    if actor and actor.PushEvent then actor:PushEvent("wicker_order_changed") end
end

function Travel:RecallOrder(id)
    if self.trip and self.trip.orderId==id then recall(self,self.trip) end
    -- The origin keeps its order while the cave owns the player. Repeat the
    -- same request on our presence heartbeat if either shard disconnects.
    self:Hello()
end

local function paired(self,v)
    local m=v and v:IsValid() and v.components.worldmigrator
    local peer=m and m:IsBound() and self:Peer(m.linkedWorld)
    return peer and peer.portals[tostring(m.receivedPortal)]==tostring(m.id) and m or nil
end

function Travel:CanEnter(v)
    if not self:OwnsPlayer() or self.leaving or self.durable<self.epoch then return false end
    -- While a player has swapped control, she stays on this shard.
    if self.inst.components.wicker_survivor.swap then return false end
    if not v or (cave(self.inst) and v.prefab~="cave_exit" or not cave(self.inst) and v.prefab~="cave_entrance_open") then return false end
    local m=paired(self,v)
    return m and v:HasTag("migrator") and m:IsActive() and not m:IsFull() or false
end

function Travel:CanOpen(v)
    if not self:OwnsPlayer() or cave(self.inst) or not v or v.prefab~="cave_entrance" then return false end
    local m=paired(self,v)
    return m and not m.disabledsources:Get() and v.components.workable and v.components.workable:CanBeWorked() or false
end

-- Announce only ports paired with this neighbour, never landmarks on a remote
-- map. The bot still has to find the surface entrance and walk to its mouth.
function Travel:Hello()
    if not self.sendHello or not self.inst.meta then return end
    for id in pairs(Shard_GetConnectedShards()) do
        local links={}
        for _,v in ipairs(ShardPortals or {}) do
            local m=v.components.worldmigrator
            if (v.prefab=="cave_exit" or v.prefab=="cave_entrance_open" or v.prefab=="cave_entrance")
                and m and m:IsBound() and tostring(m.linkedWorld)==tostring(id) then
                links[tostring(m.id)]=tostring(m.receivedPortal)
            end
        end
        local request=not self.denied and self.summonRequest
        local o=self.inst.components.wicker_survivor.playerOrder
        local trip=self.trip
        local peer=self:Peer(id)
        local recalled=o and o.kind=="bulbs" and o.cancel and self.owner==tostring(id) and o.id
            or trip and trip.recalled and cave(self.inst) and trip.orderId
        local destination
        if recalled and cave(self.inst) then destination=self.arrival and self.arrival.sessionid
        elseif recalled then destination=o.awaySession or (self.outbox and self.outbox.destSession) or (peer and peer.session) end
        self.sendHello(tostring(id),sid(self.inst),cave(self.inst),self.durable,self.owner,json.encode(links),
            self:HasSummoned() and self.durable>=self.epoch or false,request and request.x or false,request and request.z or false,
            peer and peer.session==destination and recalled or false,destination or "",
            self.vacancy and self.durable>=self.vacancy and self.vacancy or 0,self.requestVacancy or 0,
            request and request.ritual and request.ritual.key or "",self.lossProbe or "",
            self.peers[tostring(id)] and self.peers[tostring(id)].reply or "")
    end
end

function Travel:Hear(id,session,isCave,epoch,owner,ports,summoned,x,z,recallId,destination,vacancy,requestVacancy,requestKey,probe,clearProbe)
    if type(session)~="string" or type(epoch)~="number" or type(ports)~="string" then return end
    local ok,links=pcall(json.decode,ports)
    if not ok or type(links)~="table" then return end
    id=tostring(id)
    self.knownShards[id]=true
    local atlas=self.inst.components.wicker_survivor.atlas
    if atlas and atlas.peers and atlas.peers[id] and atlas.peers[id].session~=session then atlas.peers[id]=nil end
    local reply
    local checking=type(probe)=="string" and probe~="" and owner==id
    if checking and self.initialReady and self.durable>=self.epoch and self.epoch<=epoch and not self:OwnsPlayer() then
        reply=occupied(self) and "!"..probe or probe
    end
    self.peers[id]={at=GetTime(),wall=os.time(),session=session,cave=isCave,portals=links,clearProbe=clearProbe,reply=reply,
        probe=checking and probe or nil}
    if type(recallId)=="number" and destination==sid(self.inst) and owner==self.owner and epoch==self.epoch and self:Peer(id) then
        if cave(self.inst) and self:OwnsPlayer() and self.arrival and self.arrival.sessionid==session
            and self.trip and self.trip.orderId==recallId then
            recall(self,self.trip)
        elseif Shard_IsMaster() and self.owner==id then
            local o=self.inst.components.wicker_survivor.playerOrder
            if o and o.id==recallId and (not o.awaySession or o.awaySession==session) then o.cancel=true end
        end
    end
    if Shard_IsMaster() and isCave and self:Peer(id) and validPoint(x,z)
        and (requestVacancy or 0)==(self.vacancy or 0) and self:OwnsPlayer() and not self:HasSummoned() then
        self.summoned,self.epoch,self.owner=true,self.epoch+1,id
        self.requested,self.sentAt=nil,nil
        self.outbox={epoch=self.epoch,to=id,destSession=session,masterSession=sid(self.inst),vacancy=self.vacancy,
            firstSpawn={x=x,z=z,requestKey=requestKey or ""},craftPermissions=self.inst.components.wicker_survivor.craftPermissions or {},preferredDishes=self.inst.components.wicker_survivor.preferredDishes or {}}
        self:RequestCheckpoint()
    elseif cave(self.inst) and id==SHARDID.MASTER and self:Peer(id) then
        self.masterSession=session
        if type(vacancy)=="number" and vacancy>(self.vacancy or 0) and vacancy>=self.epoch then
            -- The master had exclusive ownership or received the previous
            -- cave's durably cleared record. Retire any older local snapshot.
            local old=self.inst.components.wicker_survivor.actor
            if old and old:IsValid() then old:Remove() end
            vacate(self,vacancy)
        end
        if self.summonRequest and (self.requestVacancy or 0)<(self.vacancy or 0) then denyRequest(self) end
        if summoned and epoch>=self.epoch and epoch>(self.vacancy or -1) then
            self.summoned=true
            if owner~=here() then denyRequest(self) end
        end
    end
    local out=self.outbox
    -- A neighbour already past this number took the parcel and moved on.
    if out and id==out.to and session==out.destSession and epoch>=out.epoch and
        (owner==id or epoch>out.epoch or out.vacated and type(vacancy)=="number" and vacancy>=out.epoch) then
        self.outbox=nil
    end
end

function Travel:RequestCheckpoint()
    if self.durable>=self.epoch then return end
    local t=GetTime()
    if not self.requested or t-self.requested>12 then
        self.requested=t
        self.inst:PushEvent("ms_save")
    end
end

local function canMigrate(self,actor,portal,trip)
    if actor:HasTag("playerghost") then
        return cave(self.inst) and self:Portal()==portal and trip.phase=="returning"
    end
    local o=self.inst.components.wicker_survivor.playerOrder
    local recalledAtHome=not cave(self.inst) and trip.orderId and o and o.id==trip.orderId and o.cancel
    return not recalledAtHome and not actor.components.health:IsDead() and not actor.components.rider:IsRiding()
end

function Travel:UsePortal(actor,portal,trip)
    if not trip or trip.kind~="bulbs" or not self:CanEnter(portal) or
        actor~=self.inst.components.wicker_survivor.actor or not canMigrate(self,actor,portal,trip) then return false,"NODESTINATION" end
    local m=portal.components.worldmigrator
    local dest=tostring(m.linkedWorld)
    local peer=self:Peer(dest)
    local migration={worldid=here(),portalid=m.id,sessionid=sid(self.inst)}
    self.leaving=true
    portal:PushEvent("migration_activate",{doer=actor})
    -- Leave the original stategraph and BufferedAction enough time to deliver
    -- their result. A shutdown before this callback still owns the live actor.
    self.inst:DoTaskInTime(0,function()
        self.leaving=nil
        if not actor:IsValid() or not canMigrate(self,actor,portal,trip) or not self:CanEnter(portal)
            or self:Peer(dest).session~=peer.session then
            if actor:IsValid() and actor.sg.currentstate.name=="migrate" then actor.sg:GoToState("idle") end
            return
        end
        actor:OnDespawn(migration)
        actor.migration=migration
        local record=actor:GetSaveRecord()
        local s=self.inst.components.wicker_survivor
        if not cave(self.inst) and s.playerOrder and s.playerOrder.id==trip.orderId then
            s.playerOrder.awaySession=peer.session
            trip.orderUser=s.playerOrder.user
        end
        self.epoch=self.epoch+1
        self.owner=dest
        self.outbox={epoch=self.epoch,to=dest,destSession=peer.session,migration=migration,player=record,trip=trip,
            atlas=require("robot/atlas").Export(self.inst),
            craftPermissions=s.craftPermissions or {},preferredDishes=s.preferredDishes or {}}
        self.trip,self.arrival,self.requested=nil,nil,nil
        if s.machine then
            -- Chores and their entity references belong to this shard. The
            -- expedition itself continues from the portable trip and inventory.
            local tasks=s.machine:Save()
            tasks.paused.bulb_expedition,tasks.paused.survive_ghost=nil,nil
            if tasks.current and (tasks.current.id=="bulb_expedition" or tasks.current.id=="survive_ghost") then
                tasks.current=nil
            end
            s.taskState,s.subjectsResolved=tasks,true
        end
        s.actor,s.machine,s.record,s.pendingRefs,s.worldEntities=nil,nil,nil,nil,nil
        actor:Remove()
        print("[Wickerbot] SHARD departure",self.epoch,here(),dest,m.id)
        self:RequestCheckpoint()
    end)
    return true
end

-- The bus sends the whole parcel back as its receipt. The sender needs only
-- the number, and a parcel-sized receipt is what got lost.
function Travel:Receive(payload)
    local d=payload.data
    if type(d)=="table" and d.received then return true end
    local done=self:Unpack(payload)
    if done and type(d)=="table" then payload.data={epoch=d.epoch,received=true} end
    return done
end

function Travel:Unpack(payload)
    local d=payload.data
    if not d or type(d.epoch)~="number" then return false end
    local origin=tostring(payload.originshardid)
    local grant=d.firstSpawn
    if grant then
        if origin~=SHARDID.MASTER or not cave(self.inst) or d.epoch<1
            or not validPoint(grant.x,grant.z) then return false end
    elseif d.vacated then
        if not Shard_IsMaster() or origin==here() then return false end
    elseif not d.player or d.player.prefab~="wickerbottom" or not d.trip or d.trip.kind~="bulbs" then
        return false
    end
    if d.destSession~=sid(self.inst) then
        -- A regenerated world cannot accept its predecessor's actor. Dispose
        -- of this queue entry; the sender retains its checkpointed outbox.
        return true
    end
    if d.epoch<self.epoch then return true end
    if d.epoch==self.epoch then return self.durable>=d.epoch end
    if self.owner~=origin or self.inst.components.wicker_survivor.actor or self.incoming or self.firstSpawn then return false end
    if d.atlas and d.migration then
        require("robot/atlas").Receive(self.inst,origin,d.migration.sessionid,d.atlas)
    end
    if d.craftPermissions then self.inst.components.wicker_survivor.craftPermissions=d.craftPermissions end
    if d.preferredDishes then self.inst.components.wicker_survivor.preferredDishes=d.preferredDishes end
    if d.vacated then
        vacate(self,d.epoch)
        self:RequestCheckpoint()
        return false
    end
    self.epoch,self.owner=d.epoch,here()
    if not grant then denyRequest(self) end
    self.summoned,self.firstSpawn=true,grant
    self.vacancy=d.vacancy or self.vacancy
    if cave(self.inst) then self.masterSession=d.masterSession or d.migration and d.migration.sessionid or self.masterSession end
    self.trip,self.arrival,self.incoming=d.trip,d.migration,d.player
    local o=self.inst.components.wicker_survivor.playerOrder
    if not cave(self.inst) and o and self.trip and o.id==self.trip.orderId then
        if self.trip.recalled then o.cancel=true end
        o.awaySession=nil
    end
    self.outbox,self.requested=nil,nil
    self:Land()
    self:RequestCheckpoint()
    return false
end

local PIECE=1000
function Travel:Mail(row)
    if not self.sendPiece then return end
    local text=DataDumper(row,nil,true)
    local n=math.ceil(#text/PIECE)
    for i=1,n do self.sendPiece(row.receivershardid,row.uniqueid,i,n,text:sub((i-1)*PIECE+1,i*PIECE)) end
end

-- Handled exactly as the engine's own message: its transfer number still
-- makes sure that she arrives once.
function Travel:Delivered(sender,id,i,n,piece)
    sender=tostring(sender)
    if type(id)~="number" or type(i)~="number" or type(n)~="number" or type(piece)~="string"
        or n>200 or i<1 or i>n then return end
    local mail=self.mail
    if not mail or mail.sender~=sender or mail.id~=id or mail.n~=n then
        mail={sender=sender,id=id,n=n,pieces={}}
        self.mail=mail
    end
    mail.pieces[i]=piece
    for k=1,n do if not mail.pieces[k] then return end end
    self.mail=nil
    local ok,row=RunInSandboxSafe(table.concat(mail.pieces))
    local bus=self.inst.components.shardtransactionsteps
    if ok and bus and type(row)=="table" and row.transactiontype==TRANSFER and row.originshardid==sender
        and row.receivershardid==here() then
        print("[Wickerbot] SHARD delivered",row.data and row.data.epoch,sender,here(),id)
        bus:OnShardTransactionSteps(row)
    end
end

function Travel:Land()
    if not self.spawn or not self.initialReady then return end
    if self.denied then finishRequest(self,false) end
    if self.firstSpawn then
        local point=self.firstSpawn
        if cave(self.inst) and not point.paid then
            local request=self.summonRequest
            -- Old grants predate paper escrow. New grants identify the exact
            -- pending local paper even when two rituals used the same spot.
            local legacy=not request and point.requestKey==nil
            local key=request and request.ritual and request.ritual.key or ""
            local match=request and (point.requestKey==nil or point.requestKey==key)
                and (self.requestVacancy or 0)==(self.vacancy or 0)
                and math.abs(request.x-point.x)<.01 and math.abs(request.z-point.z)<.01
            if not legacy and (not match or not finishRequest(self,true)) then
                if self.summonRequest then finishRequest(self,false) end
                release(self)
                return
            end
            point.paid=true
            if request then point.ritual,point.origin=request.ritual,request.origin end
        end
        if self.onGroundBurn and point.ritual and point.ritual.kind=="drop" and point.burnRemaining~=0 then
            if self.burnEnds then return end
            local delay=self.onGroundBurn(point.ritual,point.burnRemaining)
            self.burnEnds=GetTime()+delay
            self.inst:DoTaskInTime(delay,function()
                self.burnEnds=nil
                if self.firstSpawn==point then
                    point.burnRemaining=0
                    self:Land()
                end
            end)
            return
        end
        self.firstSpawn=nil
        local hearth=self.inst.components.wicker_hearth
        if hearth then hearth:SetHome(point.origin or point.ritual or point) end
        self.spawn(nil,nil,nil,point)
        return
    end
    if not self.incoming then return end
    local portal=self:Portal()
    if not portal or not portal:IsValid() then return end
    local record=self.incoming
    self.spawn(record,portal,self.arrival)
    self.incoming=nil
    print("[Wickerbot] SHARD arrival",self.epoch,here(),portal.prefab,portal.components.worldmigrator.id)
end

function Travel:Poll()
    self:Land()
    -- The usual vacancy protocol lets a player use paper on either shard.
    -- Releasing a lost resident only opens that slot; it never creates her.
    if self:MissingResident() then release(self,true) end
    if self.durable<self.epoch then self:RequestCheckpoint();return end
    local out=self.outbox
    local peer=out and self:Peer(out.to)
    if not peer then return end
    if out.vacated and not out.destSession then out.destSession=peer.session end
    if peer.session~=out.destSession then return end
    local bus=self.inst.components.shardtransactionsteps
    local atlas=require("robot/atlas")
    out.atlas=atlas.Pack(out.atlas)
    local rows=bus:GetShardTransactions(out.to)
    for _,row in pairs(rows) do
        if type(row)=="table" and row.transactiontype==TRANSFER and row.data and row.data.epoch==out.epoch then
            -- A previous build may have saved an oversized INITIATE. Reuse
            -- its native transaction ID once, never allocate another actor.
            local old=row.data.atlas
            if old and not old.rows and row.originshardid==here() and row.receivershardid==out.to
                and row.data.destSession==peer.session and row.status==SHARDTRANSACTIONSTEPS.INITIATE then
                row.data.atlas=atlas.Pack(old)
                bus:OnShardTransactionSteps(row)
                self.sentAt=GetTime()
            elseif row.originshardid==here() and row.status==SHARDTRANSACTIONSTEPS.INITIATE
                and GetTime()-(self.sentAt or 0)>=10 and os.time()-(self.mailWall or 0)>=RESEND_WALL then
                -- The engine sends a transfer once per connection. A lost
                -- message left her in neither world for good (E05). The bus
                -- keeps one ID per transfer, so a repeat cannot copy her.
                -- Repeats on the same channel all went missing too, 71 in a
                -- row on both sides, while the presence messages came
                -- through (SV1, day 410). They go that way, in pieces.
                self.sentAt,self.mailWall=GetTime(),os.time()
                print("[Wickerbot] SHARD resend",out.epoch,here(),out.to,row.uniqueid)
                self:Mail(row)
            end
            return
        end
    end
    if not self.sentAt or GetTime()-self.sentAt>=10 then
        self.sentAt=GetTime()
        bus:CreateTransaction(out.to,TRANSFER,out)
    end
end

function Travel:Start(spawn,sendHello,onDismiss,onSummonResult,onGroundBurn,sendPiece)
    self.sendPiece=sendPiece
    self.spawn,self.sendHello,self.onDismiss,self.onSummonResult=spawn,sendHello,onDismiss,onSummonResult
    self.onGroundBurn=onGroundBurn
    if not self.inst.components.shardtransactionsteps then return end
    local bus=self.inst.components.shardtransactionsteps
    local native=bus.HandleTransactionFinalization
    bus.HandleTransactionFinalization=function(b,p)
        if p.transactiontype==TRANSFER then return self:Receive(p) end
        return native(b,p)
    end
    -- Associate the engine's *completed* write with the exact snapshot
    -- containing this transfer. A scheduled or overlapping save is insufficient.
    local original=ShardGameIndex.SaveCurrent
    local function save(index,cb,shutdown)
        local marker={}
        local previous=self.serializing
        self.serializing=marker
        local function finished(...)
            if marker.epoch==self.epoch then self.durable=marker.epoch end
            local registry=self.inst.components.wicker_guide_registry
            if registry and marker.guideKey then
                registry.durableKey,registry.durableShard=marker.guideKey,marker.guideShard
                registry.saveRequested=nil
            end
            if cb then cb(...) end
        end
        local result=original(index,finished,shutdown)
        self.serializing=previous
        return result
    end
    ShardGameIndex.SaveCurrent=save
    self.inst:ListenForEvent("onremove",function()
        if ShardGameIndex.SaveCurrent==save then ShardGameIndex.SaveCurrent=original end
    end)
    self.inst:DoPeriodicTask(3,function()
        local wall=os.time()
        if self.helloWall and wall>=self.helloWall and wall-self.helloWall<HELLO_WALL then return end
        self.helloWall=wall
        self:Hello()
    end,0)
    self.inst:DoPeriodicTask(.5,function() self:Poll() end,0)
end

function Travel:OnSave()
    if self.serializing then self.serializing.epoch=self.epoch end
    if self.firstSpawn and self.burnEnds then
        self.firstSpawn.burnRemaining=math.max(0,self.burnEnds-GetTime())
    end
    return {epoch=self.epoch,owner=self.owner,trip=self.trip,arrival=self.arrival,incoming=self.incoming,outbox=self.outbox,
        summoned=self.summoned,firstSpawn=self.firstSpawn,summonRequest=self.summonRequest,
        vacancy=self.vacancy,requestVacancy=self.requestVacancy,masterSession=self.masterSession,denied=self.denied,
        knownShards=self.knownShards}
end

function Travel:OnLoad(data)
    if not data then return end
    self.epoch=data.epoch or 0
    self.durable=self.epoch
    self.owner=data.owner or SHARDID.MASTER
    self.knownShards=data.knownShards or self.knownShards
    -- An offline surface has shard id "0"; enabling caves gives that same
    -- saved surface id "1". A resident owned by a secondary must stay there.
    if Shard_IsMaster() and not cave(self.inst) and (self.owner==SHARDID.INVALID or self.owner==SHARDID.MASTER) then
        self.owner=here()
    end
    self.trip,self.arrival,self.incoming,self.outbox=data.trip,data.arrival,data.incoming,data.outbox
    self.summoned,self.firstSpawn,self.summonRequest=data.summoned,data.firstSpawn,data.summonRequest
    self.vacancy,self.requestVacancy,self.masterSession,self.denied=data.vacancy,data.requestVacancy,data.masterSession,data.denied
end

return Travel
