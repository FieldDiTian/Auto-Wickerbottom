-- Shard-local diagnostics only. Never call a planner, test a route or take a
-- second action to explain an existing decision. Keep immutable JSON lines,
-- not entities, closures or references to mutable jobs.
local Recorder={}
local state
local BEFORE,AFTER,SLOTS=60,30,8
-- STUCK reports rotate in slots of their own (09-12): however often she
-- gets stuck, a player's or a death report is not pushed out.
local STUCK_SLOTS=4
local RATE=12

local function scalar(v)
    if type(v)=="number" then
        if v==v and math.abs(v)<math.huge then return v end
    elseif type(v)=="string" then
        return (v:gsub("%c"," "))
    elseif type(v)=="boolean" then return v end
end

local function fields(src,list)
    if type(src)~="table" then return end
    local out={}
    for k in list:gmatch("%S+") do out[k]=scalar(src[k]) end
    return out
end

-- Origins, checkpoints and proposals come from many tasks. Some carry a live
-- entity, a table used as a key or a cycle: the game's encoder then throws
-- or runs through the whole world. Name an entity and cut everything deep.
local DEPTH=6
local function plain(v,depth)
    if type(v)~="table" then return scalar(v) end
    if v.GUID and (v.prefab or v.entity) then return {prefab=scalar(v.prefab),guid=scalar(v.GUID)} end
    if depth<=0 then return end
    local out={}
    local n=#v
    for i=1,n do
        local x=plain(v[i],depth-1)
        out[i]=x==nil and "?" or x
    end
    for k,x in pairs(v) do
        local list=type(k)=="number" and k>=1 and k<=n and k%1==0
        if not list and type(k)~="table" and type(k)~="function" and type(k)~="userdata" then
            -- A mixed table is written as an object, as before.
            out[n>0 and type(k)=="number" and k or tostring(k)]=plain(x,depth-1)
        end
    end
    return out
end

local function encode(row)
    local json=require("json")
    return (json.encode_compliant or json.encode)(plain(row,DEPTH))
end

local function warn(err)
    if state and not state.warned then
        state.warned=true
        print("[Wickerbot] RECORDER error "..tostring(err))
    end
end

local function safe(fn,...)
    if not state then return end
    local ok,value=pcall(fn,...)
    if not ok then warn(value);return end
    return value
end

local function context()
    local owner=state.world.components.wicker_survivor
    local order=owner and owner.playerOrder
    local m=owner and owner.machine
    local current=m and m.current
    return {order=order and order.id,command=order and order.kind,phase=m and m.phase,
        task=current and current.id,run=current and current.run,queued=owner and owner.orderQueue and #owner.orderQueue or 0}
end

local function event(kind,row)
    local now=GetTime()
    local second=math.floor(now)
    local slot=second%(BEFORE+1)+1
    local b=state.buckets[slot]
    if not b or b.second~=second then
        b={second=second,lines={}}
        state.buckets[slot]=b
    end
    state.seq=state.seq+1
    row.seq,row.sim,row.type,row.context=state.seq,now,kind,context()
    row.day=(state.world.state.cycles or 0)+1
    row.phase=state.world.state.phase
    row.shard,row.session=state.shard,state.session
    if state.batch then
        row.batch,row.replica=state.batch,state.replica
    end
    -- Under an action storm keep the beginning and most recent event of
    -- each second. The sequence and dropped counts expose any gaps.
    if #b.lines>=RATE then
        b.dropped=(b.dropped or 0)+1
        row.dropped=b.dropped
    end
    local wire=encode(row)
    b.lines[math.min(RATE,#b.lines+1)]=wire
    for _,r in pairs(state.pending) do
        if math.floor(r.at)==second and #r.tail<RATE then r.tail[#r.tail+1]=wire end
    end
    if state.batch then print("[WickerTrace] "..wire) end
end

local function window(first,last)
    local lines={}
    for sec=math.floor(first),math.floor(last) do
        local b=state.buckets[sec%(BEFORE+1)+1]
        if b and b.second==sec then
            for _,wire in ipairs(b.lines) do lines[#lines+1]=wire end
        end
    end
    return table.concat(lines,",")
end

-- Serialize writes per file so an earlier asynchronous save cannot replace a
-- completed capture. In particular a player can quit during the post-window.
local function write(s,file,data)
    if s.writing[file] then s.nextWrite[file]=data;return end
    s.writing[file]=true
    local ok,err=pcall(function()
        TheSim:SetPersistentString(file,data,false,function(success)
            s.writing[file]=nil
            local queued=s.nextWrite[file]
            s.nextWrite[file]=nil
            if success==false then print("[Wickerbot] RECORDER write failed "..file) end
            if queued then write(s,file,queued) end
        end)
    end)
    if not ok then s.writing[file]=nil;error(err) end
end

local function save(file,events,report,complete)
    local header=encode({schema=1,version=state.version,session=state.session,shard=state.shard,
        batch=state.batch,replica=state.replica,saved=GetTime(),id=report and report.id,
        marked=report and report.at,reason=report and report.reason,complete=complete})
    write(state,file,'{"meta":'..header..',"events":['..events..']}')
end

local function finish(r)
    if state.pending[r.file]~=r then return end
    local post=window(math.floor(r.at)+1,math.min(GetTime(),r.at+AFTER))
    local all=r.before..(#r.tail>0 and ","..table.concat(r.tail,",") or "")..(post~="" and ","..post or "")
    save(r.file,all,r,true)
    state.pending[r.file]=nil
end

local function mark(reason,stuck)
    local s,now=state,GetTime()
    if s.last[reason] and now-s.last[reason]<5 then return s.lastID[reason] end
    local id,slot
    if stuck then
        s.stuckSerial=s.stuckSerial+1
        id,slot=s.session.."-s"..s.stuckSerial,SLOTS+(s.stuckSerial-1)%STUCK_SLOTS+1
    else
        s.serial=s.serial+1
        id,slot=s.session.."-"..s.serial,(s.serial-1)%SLOTS+1
    end
    local file=string.format("wicker_report_%02d.json",slot)
    event("marker",{id=id,reason=reason})
    local r={at=now,reason=reason,id=id,file=file,before=window(now-BEFORE,now),tail={}}
    save(file,r.before,r,false)
    s.pending[file]=r
    s.last[reason],s.lastID[reason]=now,id
    s.world:DoTaskInTime(AFTER,function()
        if state==s then safe(finish,r) end
    end)
    print("[Wickerbot] REPORT "..id.." reason="..reason.." file="..file)
    return id
end

function Recorder.Report()
    if not state then return false,"调试记录已关闭 / Debug recording is off" end
    local id=safe(mark,"guide")
    if not id then return false,"无法标记，请查看服务器日志 / Could not mark, check the server log" end
    return true,"已标记异常 / Issue marked · "..id
end

function Recorder.Fault(name)
    assert(TheNet:IsDedicated() and TheNet:IsDedicatedOfflineCluster() and state and state.batch)
    return mark("fault_"..name)
end

function Recorder.Enabled() return state~=nil end

function Recorder.Trial(batch,replica)
    assert(TheNet:IsDedicated() and TheNet:IsDedicatedOfflineCluster() and state)
    state.batch,state.replica=batch,replica
    state.session=batch.."-"..replica.."-"..state.session
    event("trial",{version=state.version})
end

function Recorder.Note(kind,data)
    safe(event,kind,data)
end

local function plan(s,now,ranked,rejected,checks,chosen)
    local candidates={}
    for i,o in ipairs(ranked) do
        local row=fields(o,"id tier priority score eta risk cost reason goal travelPenalty continues deferred")
        row.origin=o.origin
        row.status=o==chosen and "dispatch" or checks[o] or "not_reached"
        local t=o.target
        if type(t)=="table" then
            row.target=fields(t,"kind stage name action quantity distance x z")
            row.target.prefab=t.entity and t.entity.prefab or nil
            row.target.guid=t.entity and t.entity.GUID or nil
        end
        candidates[i]=row
    end
    event("plan",{chosen=chosen and chosen.id or "wait",candidates=candidates,rejected=rejected,
        perception=fields(s,"danger commandVeto need homeDistance speed lightSeconds foodSeconds untilDark full hounds forageBlocked"),
        vitals=fields(now,"x z homeX homeZ health hunger sanity temperature wetness light season rain ghost")})
end

function Recorder.Plan(...) safe(plan,...) end

local function record(entry,detail)
    local row=fields(entry,"event task run reason action target goal confirmed retry actionSeconds elapsed")
    -- The worker may have already cleared the order or promoted the next
    -- one when the machine publishes the terminal task event.
    if row.task=="player_order" and row.run then
        if state.orderRun~=row.run then
            state.orderRun,state.order=row.run,context().order
        end
        row.order=state.order
    end
    row.origin,row.checkpoint=entry.origin,entry.checkpoint
    if detail then row.detail,row.blocked=detail.text,detail.blocked end
    row.trace=fields(entry.trace,"guid x z item unmeasured awaitingGain")
    if entry.trace and entry.trace.proposal then row.proposal=entry.trace.proposal end
    local at=entry.at
    row.vitals=fields(at,"x z health hunger sanity temperature wetness light")
    if at and at.bag then
        local changes,old={},state.bag
        for k,n in pairs(at.bag) do
            if old[k]~=n then changes[k]=n-(old[k] or 0) end
        end
        for k,n in pairs(old) do if not at.bag[k] then changes[k]=-n end end
        if next(changes) then row.items=changes end
        state.bag=at.bag
    end
    event("task",row)
    if entry.event=="step" and entry.action=="EQUIP_CLIMATE_GEAR" and entry.target then
        local seq=state.gear
        local now=GetTime()
        if seq.run~=entry.run or seq.last==entry.target or seq.prior and seq.prior~=entry.target
            or seq.start and now-seq.start>3 then
            seq={run=entry.run,start=now,n=0}
            state.gear=seq
        end
        seq.n,seq.prior,seq.last=seq.n+1,seq.last,entry.target
        if seq.n==6 and state.loopRun~=entry.run then
            state.loopRun=entry.run
            mark("gear_loop")
        end
    else state.gear={} end
end

function Recorder.Task(entry,detail) safe(record,entry,detail) end
-- A STUCK case with its snapshot (wicker_stuck), then the saved window.
function Recorder.Stuck(report)
    local row={}
    for k,v in pairs(report) do row[k]=v end
    safe(event,"stuck",row)
    safe(mark,"stuck_"..tostring(report.rule),true)
end
function Recorder.Death(entry)
    safe(event,"death",fields(entry,"cause stimulus source task action x z"))
    safe(mark,"death")
end

local function sample()
    local owner=state.world.components.wicker_survivor
    local a=owner and owner.actor
    if not a or not a:IsValid() then return end
    local c=a.components
    local p=a:GetPosition()
    local eq={}
    for slot,item in pairs(c.inventory.equipslots or {}) do eq[tostring(slot)]=item.prefab end
    local wait=owner.robotBrain and owner.robotBrain.waitingOn -- kept by wicker_stuck
    event("state",{x=p.x,z=p.z,hp=c.health.currenthealth,hunger=c.hunger.current,sanity=c.sanity.current,
        temperature=c.temperature:GetCurrent(),equipment=eq,bag=state.bag,
        wait=wait and scalar(wait.task..": "..wait.reason) or nil})
end

function Recorder.Flush()
    if not state or state.seq==state.flushed then return end
    local now=GetTime()
    safe(save,"wicker_decisions.json",window(now-BEFORE,now))
    state.flushed=state.seq
end

function Recorder.Install(world,version,enabled)
    state=nil
    if not enabled or not world or not world.DoTaskInTime then return end
    local shard=(world.prefab=="cave" or world:HasTag("cave")) and "Caves" or "Master"
    local s={world=world,version=version,shard=shard,session=shard.."-"..os.time(),
        buckets={},seq=0,flushed=0,serial=0,stuckSerial=0,bag={},gear={},writing={},nextWrite={},pending={},last={},lastID={}}
    state=s
    world:DoPeriodicTask(2,function() if state==s then safe(sample) end end)
end

return Recorder
