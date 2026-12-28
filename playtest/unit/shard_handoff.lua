-- Isolate the ownership/acknowledgement protocol from DST's network transport.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Class(init)
    local k={}
    return setmetatable(k,{__call=function(_,...) local obj=setmetatable({},{__index=k});init(obj,...);return obj end})
end
SHARDID={MASTER="1",INVALID="0"}
local shard,time="1",1
function GetTime() return time end
function Shard_IsMaster() return shard=="1" end
function Shard_IsWorldAvailable(v) return v=="1" or v=="2" end
function Shard_GetConnectedShards() return {} end
TheShard={GetShardId=function() return shard end}
ShardPortals={}
local done,save
ShardGameIndex={SaveCurrent=function(_,cb) save();done=cb end}
local Travel=require("components/wicker_shard_travel")
-- The resident uses these subsystems for ordinary housework. Here we
-- exercise its real personal-state cleanup, with no unrelated AI running.
for _,module in ipairs({"wicker_book_shelf","wicker_history","wicker_fauna_claims","wicker_pig_village","wicker_meals","wicker_task_state"}) do
    package.loaded[module]={}
end
local Survivor=require("components/wicker_survivor")
local function world(id)
    shard=id
    local w={meta={session_identifier="world"..id},components={wicker_survivor={}},
        HasTag=function(_,s) return id=="2" and s=="cave" end,
        PushEvent=function(self,name) assert(name=="ms_save");self.saveRequested=true end,
        ListenForEvent=function() end,DoPeriodicTask=function() end,
        DoTaskInTime=function(self,_,fn) self.scheduled=fn end}
    w.components.wicker_survivor=Survivor(w)
    local rows={}
    w.components.shardtransactionsteps={GetShardTransactions=function() return rows end,
        HandleTransactionFinalization=function() return "native" end,
        CreateTransaction=function(_,to,kind,data) w.transmitted={receivershardid=to,originshardid=id,transactiontype=kind,data=data} end}
    local tr=Travel(w)
    local function spawn(record,portal) assert(portal and record.data.health==72);w.components.wicker_survivor.actor=record end
    tr:Start(spawn,function() end)
    tr.initialReady=true
    return w,tr
end
local function checkpoint(tr)
    local disk
    save=function() disk=tr:OnSave() end
    ShardGameIndex:SaveCurrent()
    return disk
end
local function portal(name,target)
    local m={linkedWorld=target,id=3,receivedPortal=3,IsBound=function() return true end,
        IsActive=function() return true end,IsFull=function() return false end}
    return {prefab=name,components={worldmigrator=m},IsValid=function() return true end,
        HasTag=function(_,s) return s=="migrator" end,PushEvent=function() end}
end
local function peer(t,id)
    t.peers[id]={at=time,session="world"..id,cave=id=="2",portals={["3"]="3"}}
end
local ground,master=world("1")
master:OnLoad({owner=SHARDID.INVALID,epoch=0,summoned=true})
assert(master:OwnsPlayer() and master:HasSummoned(),"a standalone surface must retain its resident when caves are added")
local pub=portal("cave_entrance_open","2")
local record={prefab="wickerbottom",data={health=72,bulbs=0}}
local a={components={rider={IsRiding=function() return false end},health={IsDead=function() return false end}},
    IsValid=function() return true end,HasTag=function() return false end,GetSaveRecord=function() return record end,
    OnDespawn=function(self) self.departed=true end,Remove=function(self) self.removed=true end}
ground.components.wicker_survivor.actor=a
ground.components.wicker_survivor.preferredDishes={"dragonpie","taffy"}
local farm={id="farm",confirmed=3,binding={site="home",round="west field"}}
ground.components.wicker_survivor.machine={Save=function()
    return {current={id="bulb_expedition"},paused={farm=farm},taskSequence=10}
end}
local trip={kind="bulbs",phase="outbound"}
assert(not master:UsePortal(a,pub,trip))
peer(master,"2")
assert(master:CanEnter(pub))
assert(master:UsePortal(a,pub,trip) and not master:UsePortal(a,pub,trip))
ground.scheduled()
assert(a.removed and not ground.components.wicker_survivor.actor and ground.saveRequested)
local tasks=ground.components.wicker_survivor.taskState
assert(not tasks.current and tasks.paused.farm==farm and tasks.taskSequence==10)
assert(ground.components.wicker_survivor.subjectsResolved and not master.outbox.taskState)
master:Poll();assert(not ground.transmitted,"send before the origin checkpoint")
local disk=checkpoint(master)
master:Poll();assert(not ground.transmitted,"serialization alone is not a completed write")
done();master:Poll();local wire=assert(ground.transmitted)
assert(disk.owner=="2" and disk.outbox.player.data.health==72)
local cave,dest=world("2")
local other=portal("cave_exit","1")
local visible=false
function GetMigrationPortalFromMigrationData() return visible and other end
assert(not dest:OwnsPlayer() and not cave.components.wicker_survivor.actor)
local bus=cave.components.shardtransactionsteps
assert(bus:HandleTransactionFinalization({transactiontype="another mod"})=="native")
assert(not bus:HandleTransactionFinalization(wire) and dest.incoming==record)
assert(table.concat(cave.components.wicker_survivor.preferredDishes,",")=="dragonpie,taffy")
cave.components.wicker_survivor.preferredDishes={"meatballs"}
assert(not dest:Receive(wire) and not cave.components.wicker_survivor.actor)
assert(cave.components.wicker_survivor.preferredDishes[1]=="meatballs","replayed deliveries cannot overwrite a newer menu")
-- A disappearing exit yields a saved inbound record. It remains single-owner
-- even when the destination process loads before its portal has registered.
local cavedisk=checkpoint(dest)
local parcel=wire.data
assert(not dest:Receive(wire));done();assert(dest:Receive(wire))
assert(wire.data.received and not wire.data.player and not wire.data.atlas,"the receipt goes back without the parcel")
assert(dest:Receive({originshardid=wire.originshardid,data=parcel}),"sent again, it is answered again")
local newer,reloaded=world("2");reloaded:OnLoad(cavedisk)
assert(reloaded:OwnsPlayer() and not newer.components.wicker_survivor.actor)
visible=true;reloaded:Land();local arrival=assert(newer.components.wicker_survivor.actor)
assert(arrival==record and reloaded:Receive({originshardid=wire.originshardid,data=parcel}) and reloaded.incoming==nil)
shard="1"
local restored=Travel(ground);restored:OnLoad(disk)
assert(not restored:OwnsPlayer() and restored.outbox)
local wrong={originshardid="2",data={epoch=2,destSession="replaced",player=record,trip=trip}}
assert(restored:Receive(wrong) and not restored:OwnsPlayer() and restored.outbox)
print("PASS paired portal, single ownership, durable source before sending, missing exit, destination checkpoint, replay and session replacement")

-- A first summon in caves uses the same durable grant as a portal crossing.
-- Both simultaneous papers, a request replay, and an old stock record must
-- still produce a single Wickerbottom across the cluster.
json={decode=function() return {} end}
local source,groundTravel=world("1")
local underground,caveTravel=world("2")
local location={x=47,z=-9}
local accepted,waiting=caveTravel:TrySummon(location)
assert(not accepted and waiting=="pending")
assert(not caveTravel:TrySummon(location) and caveTravel.summonRequest==location)
local requestSave=caveTravel:OnSave()
caveTravel:OnLoad(requestSave)
shard="1"
groundTravel:Hear("2","world2",true,0,"1","{}",false,47,-9)
assert(source.saveRequested and groundTravel.outbox.firstSpawn.x==47 and not groundTravel:OwnsPlayer())
assert(not groundTravel:TrySummon({x=0,z=0}))
groundTravel:Poll();assert(not source.transmitted)
local grantSave=checkpoint(groundTravel)
done();groundTravel:Poll()
local grant=assert(source.transmitted)
assert(grant.data.epoch==1 and grantSave.outbox.firstSpawn.z==-9)
shard="2"
local spawned=0
caveTravel.spawn=function(record,_,_,p)
    assert(not record and p.x==47 and p.z==-9)
    spawned=spawned+1
    underground.components.wicker_survivor.actor={}
end
caveTravel.initialReady=nil
assert(not caveTravel:Receive(grant) and caveTravel.firstSpawn and caveTravel.summonRequest==location)
local pending=caveTravel:OnSave()
caveTravel:OnLoad(pending)
caveTravel.initialReady=true
caveTravel:Land();caveTravel:Land()
assert(spawned==1 and caveTravel:Receive(grant) and not caveTravel:TrySummon(location))
local old,legacy=world("1")
old.components.wicker_survivor.record=record
assert(not legacy:TrySummon(location))
print("PASS surface/cave ritual arbitration, simultaneous paper, cave request save, grant replay, legacy ownership")

-- A surface recall after descent must invalidate work on the cave instance.
-- The command was issued on the surface, so the cave has no playerOrder of
-- its own. The outbound receipt authenticates the issuer and both sessions.
local sw,st=world("1")
local cw,ct=world("2")
local receipt={kind="bulbs",id=45,user="KU_WILSON",quantity=1,remaining=1}
shard="1"
sw.components.wicker_survivor.actor=a
sw.components.wicker_survivor.playerOrder=receipt
peer(st,"2")
assert(st:UsePortal(a,pub,{kind="bulbs",phase="outbound",orderId=45,goal=3}))
sw.scheduled()
assert(receipt.awaySession=="world2" and st.outbox.trip.orderUser=="KU_WILSON")
checkpoint(st);done();st:Poll()
shard="2"
ct.initialReady=false
assert(not ct:Receive(sw.transmitted));checkpoint(ct);done()
assert(ct.trip.orderId==45 and not cw.components.wicker_survivor.playerOrder)
json.encode=function()return "{}" end
Shard_GetConnectedShards=function()return {[shard=="1" and "2" or "1"]=true} end
local packet
st.sendHello=function(to,...)assert(to=="2");packet={...} end
shard="1"
receipt.cancel=true
st:RecallOrder(45)
local original=assert(packet)
assert(original[9]==45 and original[10]=="world2")
shard="2"
ct:Hear("1","world1",false,st.epoch,st.owner,"{}",true,false,false,44,"world2")
ct:Hear("1","world1",false,st.epoch-1,st.owner,"{}",true,false,false,45,"world2")
ct:Hear("1","old world",false,st.epoch,st.owner,"{}",true,false,false,45,"world2")
ct:Hear("1","world1",false,st.epoch,st.owner,"{}",true,false,false,45,"wrong cave")
assert(not ct.trip.stop)
ct:Hear("1",unpack(original))
assert(ct.trip.recalled and ct.trip.stop=="issuer recalled expedition")
ct:Hear("1",unpack(original))
local saved=ct:OnSave()
ct:OnLoad(saved)
assert(ct.trip.recalled and ct.trip.stop and ct.trip.picked==nil)
-- A recall issued by the same user on the cave reaches the surface receipt,
-- too. A stale heartbeat cannot cancel a following order.
ct.sendHello=function(to,...)assert(to=="1");packet={...} end
ct:RecallOrder(45)
shard="1"
receipt.cancel=nil
st:Hear("2",unpack(packet))
assert(receipt.cancel)
receipt.cancel=nil
receipt.id=46
st:Hear("2",unpack(packet))
assert(not receipt.cancel)
print("PASS issuer identity on portal handoff, two-way recall, order/epoch/session checks, replay and reload")

-- Commit owner-local drops and disappearance as one generation. An offline
-- master must wait for the cave's durable release before granting another.
local function resident()
    local events={}
    local function mark(s) return function() events[s]=true end end
    local v={events=events,ClearBufferedAction=mark("cancelled"),OnWakeUp=mark("woke"),
        sleepingbag={components={sleepingbag={DoWakeUp=mark("bed")}}},
        components={rider={ActualDismount=mark("mount")},bundler={StopBundling=mark("bundle")},
            constructionbuilder={StopConstruction=mark("construction")},locomotor={StopMoving=mark("stop"),Clear=mark("clear")}},
        IsValid=function(self) return not self.removed end,
        Remove=function(self) assert(not self.removed);self.removed=true end}
    return v
end
local function ritualSpawner(w,t)
    local summoned,vanished=0,0
    t.spawn=function(record,portal,m,p)
        assert(not record and not portal and not m and p.x)
        summoned=summoned+1
        w.components.wicker_survivor.actor=resident()
    end
    t.onDismiss=function(v)
        assert(v:IsValid() and v.events.dropped)
        vanished=vanished+1
    end
    return function() return summoned,vanished end
end
local function drop(v)
    local e=v.events
    assert(e.cancelled and e.woke and e.bed and e.mount and e.bundle and e.construction and e.stop and e.clear)
    assert(not e.dropped);e.dropped=true
    return true
end
local mainland,leader=world("1")
local caves,remote=world("2")
local gstats=ritualSpawner(mainland,leader)
local cstats=ritualSpawner(caves,remote)
local surface=mainland.components.wicker_survivor
local caveState=caves.components.wicker_survivor
local p={x=8,z=11,ritual={paper="local request receipt"}}
local decisions={}
remote.onSummonResult=function(point,granted)
    assert(point==remote.summonRequest and point.ritual==p.ritual)
    decisions[#decisions+1]=granted
    return true
end
local pendingOK,pendingReason=remote:TrySummon(p)
assert(not pendingOK and pendingReason=="pending")
shard="1"
assert(leader:AllowTestSpawn() and leader:TrySummon(p) and surface.actor)
assert(not leader:TrySummon(p))
shard="2"
remote:Hear("1","world1",false,0,"1","{}",true,false,false,false,"",0,0)
assert(decisions[1]==false and not remote.summonRequest and not remote:TrySummon(p))
shard="1"
local originalActor=surface.actor
surface.playerOrder,surface.taskState,surface.bookLoans,surface.surfaceBulbs={id=97},{},{},{}
surface.playerOrderSerial=97
assert(not leader:Dismiss(resident(),drop))
assert(not leader:Dismiss(originalActor,function() return false end))
assert(surface.actor==originalActor and originalActor:IsValid())
assert(leader:Dismiss(originalActor,function(v)
    assert(not leader:Dismiss(v,drop),"only one dismissal even if a drop raises another attack")
    return drop(v)
end))
assert(select(2,gstats())==1 and originalActor.removed and not surface.actor and not surface.machine and not surface.taskState)
assert(not surface.bookLoans and not surface.playerOrder and surface.playerOrderSerial==97 and not surface.surfaceBulbs)
assert(not leader:HasSummoned() and not leader:AllowTestSpawn() and not leader:Dismiss(originalActor,drop))
local tomb=checkpoint(leader);done();leader:OnLoad(tomb)
assert(not leader:HasSummoned() and not leader:AllowTestSpawn() and tomb.vacancy==1)
-- Stale demand sent before the first ritual cannot resurrect a dismissed actor.
leader:Hear("2","world2",true,0,"1","{}",false,8,11,false,"",0,0)
assert(not leader.outbox and not surface.actor)
shard="2"
remote:Hear("1","world1",false,1,"1","{}",false,false,false,false,"",1,0)
assert(not remote:HasSummoned() and select(2,remote:TrySummon(p))=="pending")
shard="1"
leader:Hear("2","world2",true,1,"1","{}",false,8,11,false,"",1,1)
assert(leader.outbox and leader.outbox.epoch==2 and not leader:TrySummon(p))
checkpoint(leader);done();leader:Poll()
local secondGrant=assert(mainland.transmitted)
shard="2"
remote.initialReady=false
assert(not remote:Receive(secondGrant) and not caveState.actor)
local settling=checkpoint(remote);done();remote:OnLoad(settling)
assert(remote.summonRequest.ritual==p.ritual)
remote.initialReady=true;remote:Land();remote:Land()
assert(cstats()==1 and decisions[2]==true and not remote.summonRequest)
assert(remote:Receive(secondGrant) and cstats()==1)
assert(remote:Dismiss(caveState.actor,drop) and select(2,cstats())==1 and not caveState.actor)
local releaseSave=remote:OnSave()
assert(releaseSave.outbox.vacated and releaseSave.outbox.epoch==3)
remote:Poll();assert(not caves.transmitted,"a vacancy must not reach master ahead of the dropped inventory snapshot")
checkpoint(remote);done();remote:Poll()
local released=assert(caves.transmitted)
shard="1"
assert(not leader:TrySummon(p),"surface is reserved until the cave relinquishes ownership")
assert(not leader:Receive(released) and not leader:HasSummoned() and leader:OwnsPlayer())
local masterVacancy=checkpoint(leader);done();leader:OnLoad(masterVacancy)
assert(leader:Receive(released) and not leader:AllowTestSpawn())
assert(leader:TrySummon(p) and gstats()==2 and leader.epoch==4)
assert(leader:Receive(released) and surface.actor and leader:HasSummoned())
shard="2"
remote:Hear("1","world1",false,4,"1","{}",true,false,false,false,"",3,0)
assert(remote:Receive(secondGrant) and not caveState.actor and not remote.outbox and not remote:TrySummon(p))
print("PASS dismissal, native activity cleanup before drops, single effect, dormant reload, resummon, saved cave escrow and generation replay")

-- A cave snapshot may have lost the exact paper for an in-flight grant.
-- Another paper on the same tile can be recovered; it cannot pay twice or
-- accidentally fulfill the previous player's ritual.
local cw2,rc=world("2")
local oldPaper={x=0,z=0,ritual={key="B"}}
assert(select(2,rc:TrySummon(oldPaper))=="pending")
local denied=0
rc.onSummonResult=function(point,accepted)
    assert(not accepted and point==oldPaper)
    denied=denied+1
end
local mismatch={originshardid="1",data={epoch=1,destSession="world2",masterSession="world1",firstSpawn={x=0,z=0,requestKey="A"}}}
assert(not rc:Receive(mismatch) and denied==1)
assert(not rc:HasSummoned() and not cw2.components.wicker_survivor.actor and rc.outbox.vacated)
assert(rc:Receive(mismatch) and denied==1 and not rc.summonRequest)
print("PASS a delayed ritual grant cannot consume another paper at identical coordinates")

-- A snapshot halfway through the ground-sheet animation keeps both the
-- reservation and its remaining time, including an already-paid cave grant.
for _,id in ipairs({"1","2"}) do
    local room,tr=world(id)
    local result,home=0,nil
    local function configure(component)
        component.inst.components.wicker_hearth={
            SetHome=function(_,p) home=p end, GetHome=function() return home end,
        }
        component.spawn=function() result=result+1 end
        component.onGroundBurn=function(_,remaining) return remaining or 3.4 end
    end
    configure(tr)
    local rite={kind="drop",key="sheet"}
    local origin={x=1,z=6}
    if id=="1" then
        assert(tr:TrySummon({x=3,z=5,ritual=rite,origin=origin}))
    else
        tr.vacancy,tr.requestVacancy,tr.owner=0,0,id
        tr.firstSpawn={x=3,z=5,requestKey=rite.key}
        tr.summoned=true
        tr.summonRequest={x=3,z=5,ritual=rite,origin=origin}
        tr.onSummonResult=function(_,ok) assert(ok);return true end
        tr:Land()
    end
    assert(not home and result==0 and tr.firstSpawn and not tr:TrySummon({x=3,z=5}))
    time=time+1
    local saved=tr:OnSave()
    assert(math.abs(saved.firstSpawn.burnRemaining-2.4)<.001)
    local replacement,loaded=world(id)
    configure(loaded)
    loaded:OnLoad(saved)
    loaded:Land()
    assert(not loaded:TrySummon({x=3,z=5}) and result==0)
    replacement.scheduled()
    loaded:Land()
    assert(result==1 and not loaded.firstSpawn and home.x==1 and home.z==6)
end
print("PASS timed ritual with one reserved actor and reload during the burn on either shard")

-- A historical summon after a return trip (epoch > 0) needs fresh
-- confirmation from the actual paired world. Lost pointers do not prove loss.
local oldWorld,oldTravel=world("1")
local oldState=oldWorld.components.wicker_survivor
oldTravel:OnLoad({epoch=8,owner="1",summoned=true,knownShards={["2"]=true}})
oldTravel.trip={kind="bulbs",phase="returning"}
local point={x=2,z=8,origin={x=2,z=8}}
local spawnCount=ritualSpawner(oldWorld,oldTravel)
local original=resident()
Ents={[1]=original}
original.HasTag=function(_,tag) return tag=="wicker_autonomous_survivor" or tag=="playerghost" end
assert(not oldTravel:MissingResident() and not oldTravel:TrySummon(point),"a tagged ghost survives loss of its component pointer")
Ents={}
oldState.offline=true
oldState.record={prefab="wickerbottom",data={is_ghost=true}}
assert(not oldTravel:MissingResident() and not oldTravel:TrySummon(point),"a saved ghost can still return")
oldState.record,oldState.offline=nil,nil
oldTravel.incoming={prefab="wickerbottom"}
assert(not oldTravel:MissingResident(),"a queued arrival can still complete")
oldTravel.incoming=nil
oldState.actor=original
original.removed=true
assert(not oldTravel:MissingResident() and oldTravel.lossProbe,"the owner must check the cave")
local question=oldTravel.lossProbe
local other,otherTravel=world("2")
otherTravel:OnLoad({epoch=7,owner="1",summoned=true})
local ghost=resident()
other.components.wicker_survivor.actor=ghost
local function ask()
    otherTravel:Hear("1","world1",false,8,"1","{}",true,false,false,false,"",0,0,"",question,"")
    return otherTravel.peers["1"].reply
end
assert(ask()=="!"..question,"an existing remote resident or ghost vetoes the replacement")
other.components.wicker_survivor.actor=nil
local confirmation=assert(ask())
shard="1"
local function hearResponse(answer)
    oldTravel:Hear("2","world2",true,7,"1","{}",true,false,false,false,"",0,0,"","",answer)
end
hearResponse("stale")
assert(not oldTravel:TrySummon(point) and spawnCount()==0)
hearResponse(confirmation)
local available=Shard_IsWorldAvailable
Shard_IsWorldAvailable=function() return false end
assert(not oldTravel:MissingResident(),"a disconnected shard cannot certify absence")
Shard_IsWorldAvailable=available
assert(oldTravel:MissingResident())
oldTravel:Poll()
assert(not oldTravel:HasSummoned() and spawnCount()==0 and oldTravel.vacancy==9)
assert(oldTravel:TrySummon(point) and spawnCount()==1 and oldTravel.epoch==10)
assert(not oldTravel:TrySummon(point) and oldWorld.components.wicker_survivor.actor:IsValid() and spawnCount()==1)
print("PASS lost resident after travel, stale actor pointer, live and saved ghosts, unavailable peer, fresh census, single paid replacement")

-- A full atlas can leave an old INITIATE queued but unseen by the peer.
-- On reload use the very same transaction and never reissue it per poll.
do
    local w,t=world("1")
    local b=w.components.shardtransactionsteps
    local function envelope()
        return {epoch=5,to="2",destSession="world2",player=record,trip=trip,
            atlas={version=1,shard="1",session="world1",keys={"home/0/0/origin"},
                cells={["home/0/0/origin"]={kind="home",x=0,z=0,name="origin",cost=0,day=1}}}}
    end
    SHARDTRANSACTIONSTEPS={INITIATE=0,ACCEPTED=1}
    local row={data=envelope(),uniqueid=11,transactiontype=wire.transactiontype,
        receivershardid="2",originshardid="1",status=1}
    local rows=b:GetShardTransactions("2")
    rows[11]=row
    local sends=0
    function b:OnShardTransactionSteps(r)
        sends=sends+1
        assert(r==row and r.uniqueid==11 and r.data.player==record and r.data.trip==trip)
        assert(r.data.atlas.rows and not r.data.atlas.keys)
    end
    t:OnLoad({owner="2",epoch=5,outbox=envelope()})
    peer(t,"2")
    t:Poll()
    assert(sends==0)
    row.status=0
    t:Poll();t:Poll()
    assert(sends==1 and not w.transmitted)
    assert(t.outbox.atlas.rows and not t.outbox.atlas.keys and not t:OwnsPlayer())
    -- The engine's channel went silent both ways (SV1, day 410): repeats go
    -- in pieces with the presence messages, and one count of them arrives.
    local pieces={}
    t.sendPiece=function(...) pieces[#pieces+1]={...} end
    DataDumper=function() return ("x"):rep(2500) end
    time=time+11
    peer(t,"2")
    t:Poll()
    assert(sends==1 and #pieces==3 and pieces[3][1]=="2" and #pieces[3][5]==500,"the repeat leaves the silent channel")
    local w2,t2=world("2")
    local got=0
    w2.components.shardtransactionsteps.OnShardTransactionSteps=function(_,r) assert(r.uniqueid==11);got=got+1 end
    RunInSandboxSafe=function(text) assert(#text==2500)
        return true,{uniqueid=11,transactiontype=wire.transactiontype,originshardid="1",receivershardid="2",data={epoch=5}} end
    t2:Delivered(1,unpack(pieces[3],2));t2:Delivered(1,unpack(pieces[1],2))
    assert(got==0,"never half a parcel")
    t2:Delivered(1,unpack(pieces[2],2))
    assert(got==1)
    for i=1,3 do t2:Delivered(3,unpack(pieces[i],2)) end
    assert(got==1,"only from the shard it names")
    shard="1"
    t:Hear("2","world2",true,6,"1","{}",true)
    assert(not t.outbox,"a neighbour past this number has received it")
end

-- The presence message repeats every three seconds of game time, but no more
-- than once a second on the wall; heard lately on the wall, a neighbour is there.
do
    local clock,wall=os.time,1000
    os.time=function() return wall end
    local w,t=world("2")
    local tasks,sent={},0
    w.DoPeriodicTask=function(_,every,fn) tasks[every]=fn end
    t:Start(function() end,function() end)
    t.Hello=function() sent=sent+1 end
    for _=1,5 do time=time+3 tasks[3]() end
    assert(sent==1,"five game periods in one second")
    wall=wall+1 tasks[3]()
    assert(sent==2)
    t.peers["1"]={at=time,wall=wall,session="world1",cave=false,portals={}}
    time=time+60 wall=wall+3
    assert(t:Peer("1"),"a fast shard's clock does not make its neighbour stale")
    wall=wall+3
    assert(not t:Peer("1"))
    os.time=clock
    print("PASS presence is paced by the wall clock")
end
