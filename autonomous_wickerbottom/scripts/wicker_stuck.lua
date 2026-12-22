-- Watches what she does and says so when she is stuck. Observation only:
-- never plans, tests a route or submits anything. Whatever is not already
-- known is recorded as "unknown". Every entry is guarded, so a fault here
-- is one log line and never reaches the brain.
--
-- robot/stuck holds the rules. This file supplies the facts: one row per
-- native action, a look every LOOK seconds, and a bounded snapshot of the
-- surroundings, the options and the goal chain when a rule fires.
local Rules=require("robot/stuck")
local Reasons=require("robot/reasons")
local History=require("wicker_history")
local Watch={
    LOOK=2,           -- seconds between looks
    RADIUS=20,SCAN=300,
    OBJECTS=16,CREATURES=10,LIGHTS=6,
    OPTIONS=12,CHAIN=6,WAITS=8,LINE=380,
}

local warned
local function safe(fn,...)
    local ok,value=pcall(fn,...)
    if ok then return value end
    if not warned then
        warned=true
        print("[Wickerbot] RECORDER diagnostics error "..tostring(value))
    end
end

local function round(n) return type(n)=="number" and math.floor(n*10+.5)/10 or nil end
local function note(kind,row)
    local recorder=require("wicker_recorder")
    if recorder.Note then recorder.Note(kind,row) end
end
local function rules(brain)
    if not brain.watch then brain.watch=Rules.New() end
    return brain.watch
end
local function alive(v) return v and v.IsValid and v:IsValid() end

-- Attempts ---------------------------------------------------------------

local function start(brain,flight,original)
    local a,m,actor=flight.action,brain.machine,brain.actor
    local here=actor:GetPosition()
    local target=a.target or original.target
    local at=alive(target) and target:GetPosition() or a:GetActionPoint()
    local hand=EQUIPSLOTS and actor.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    flight.attempt={task=m.current.id,run=m.current.run,token=flight.token,
        action=a.wickerStep or a.action.id,native=a.action.id,
        intended=original~=a and (original.wickerStep or original.action.id) or nil,
        target=target and target.prefab or original.recipe,guid=target and target.GUID,
        x=at and round(at.x),z=at and round(at.z),fromX=round(here.x),fromZ=round(here.z),
        distance=at and round(here:Dist(at)) or nil,
        item=a.invobject and a.invobject.prefab,held=hand and hand.prefab or nil,
        combat=(a.wickerCombat or a.wickerDuelTarget or a.wickerRetreat) and true or nil}
    flight.attemptStart,flight.attemptBefore=GetTime(),brain.snapshot
end
function Watch.Start(brain,flight,original) safe(start,brain,flight,original) end

local function changes(before,after)
    local out=History.Changes(before,after)
    if not out then return end
    local row={}
    for k,n in pairs(out) do
        if k=="items" then row.items=n
        elseif math.abs(n)>=.5 then row[k]=round(n) end
    end
    return next(row) and row or nil
end

-- A detour or a search for one is not work done; following the coast is.
local AIMLESS={FIND_ROUTE=true,CHANGE_APPROACH=true}
local function settle(brain,flight,result,why,explain,now)
    local row=flight.attempt
    if not row then return end
    flight.attempt=nil
    local m=brain.machine
    local time=GetTime()
    if result=="interrupted" then why,m.interruptedBy=why or m.interruptedBy,nil end
    local denied=explain and explain()
    row.result,row.reason,row.seconds=result,why and tostring(why) or nil,round(time-flight.attemptStart)
    row.check,row.detail=denied and denied.check,denied and Reasons.Text(denied)
    row.changes=changes(flight.attemptBefore,now or brain.snapshot)
    if m.current and m.current.run==row.run and result=="failed" then
        m.detail={run=row.run,text=row.detail,attempt=row}
    end
    local idle=result=="confirmed" and AIMLESS[row.action]
    -- The kept row and the recorder's are separate: the recorder stamps its own.
    local kept={}
    for k,v in pairs(row) do kept[k]=v end
    if idle then kept.result="interrupted" end
    rules(brain):Attempt(kept,time)
    kept.result=result
    note("attempt",row)
end
function Watch.Settle(...) safe(settle,...) end

-- The TASK line's tail for a failed or interrupted step.
function Watch.Suffix(detail)
    if not detail then return "" end
    local a=detail.attempt
    local text=" | why="..tostring(detail.text or "none given")
    if a then
        text=text..string.format(" native=%s guid=%s at=%s,%s from=%s,%s dist=%s held=%s took=%ss",tostring(a.native),
            tostring(a.guid or "-"),tostring(a.x or "-"),tostring(a.z or "-"),tostring(a.fromX),tostring(a.fromZ),
            tostring(a.distance or "-"),tostring(a.held or "-"),tostring(a.seconds))
    end
    return text
end

-- Choices ----------------------------------------------------------------

-- These name something she lacks, not an event that is due: nothing will end
-- the wait by itself, so it earns no grace. Other waits on the same signal
-- (keeping to a light in the rain) stay legitimate.
local function lacking(brain,id)
    local said=(brain.dispatchNotes or {})[id]
    local reason=said and said.reason
    return reason and (reason:find("awaiting torch supplies",1,true)
        or reason:find("in darkness; awaiting",1,true)) and true or false
end

-- After a worker was asked for its next step. blocked: what it could not use.
local function dispatched(brain,o,acted,reason,signal,blocked)
    local m,notes=brain.machine,brain.dispatchNotes or {}
    brain.dispatchNotes=notes
    if m.detail and m.detail.blocked then m.detail=nil end -- of an earlier look
    if brain.flight or acted and acted~="failed" then notes[o.id]=nil
    else
        notes[o.id]={at=GetTime(),reason=type(reason)=="string" and reason or nil,blocked=blocked}
        local parts={}
        for i,row in ipairs(blocked or {}) do
            if i>3 then break end
            parts[i]=(row.target and row.target..": " or "")..Reasons.Text(row)
        end
        if m.current and #parts>0 then
            m.detail={run=m.current.run,text=table.concat(parts,"; "):sub(1,Reasons.TEXT*2),blocked=blocked}
        end
    end
    -- Polling something that has its own wake signal is not a change of mind.
    local waits=not acted and not brain.flight and signal and not brain.house.awaitCraft and not lacking(brain,o.id)
    if not waits then rules(brain):Take(o.id,GetTime()) end
end
function Watch.Dispatched(...) safe(dispatched,...) end

-- Reports ----------------------------------------------------------------

local function state(brain)
    local owner,m,h=TheWorld.components.wicker_survivor,brain.machine,brain.house
    local actor=brain.actor
    if actor._wickerPackViewers or owner.standby or owner.follow or owner.offline
        or owner.moveOrder and owner.moveOrder.logout or actor:HasTag("playerghost") then return "hold" end
    local s=brain.observation
    if s and s.holdNightLight and TheWorld.state and TheWorld.state.isnight then return "hold" end
    local now=GetTime()
    if brain.flight then
        local p=m.pending
        return m.phase=="travel" and p and p.progressTime and now-p.progressTime<4 and "moving" or "work"
    end
    if h.awaitCraft then return "work" end
    local any
    for id,b in pairs(m.blocked) do
        if b.signal and b.signal~="craft_permission" and not lacking(brain,id) then return "await" end
        any=true
    end
    if any or m.current then return "work" end
    for _,task in pairs(m.paused) do if task.wait then return "work" end end
    return "idle"
end
Watch.State=state

-- Only what an earlier attempt already established. Never tested here.
local function reach(h,v,now)
    if h.noRoute and h.noRoute[v] then return "no_route" end
    local untilTime=h.retry and h.retry[v]
    if untilTime and untilTime>now then return "backoff "..math.ceil(untilTime-now).."s" end
    return "unknown"
end

local function nearby(brain)
    local actor,h,now=brain.actor,brain.house,GetTime()
    local x,_,z=actor.Transform:GetWorldPosition()
    local found=TheSim:FindEntities(x,0,z,Watch.RADIUS,nil,{"INLIMBO"})
    local groups,objects,creatures,lights={},{},{},{}
    for i=1,math.min(#found,Watch.SCAN) do
        local v=found[i]
        if v~=actor and alive(v) then
            local d=round(math.sqrt(actor:GetDistanceSqToInst(v)))
            if v.Light and v.Light:IsEnabled() then
                lights[#lights+1]={prefab=v.prefab or "light",distance=d,radius=round(v.Light:GetCalculatedRadius())}
            end
            if v.prefab and not v:HasTag("FX") and not v:HasTag("DECOR") and not v:HasTag("NOCLICK") then
                local c=v.components or {}
                if c.locomotor or c.combat and c.health then
                    creatures[#creatures+1]={prefab=v.prefab,guid=v.GUID,distance=d,hostile=v:HasTag("hostile") or nil,
                        targets_her=c.combat and c.combat.target==actor or nil,reach=reach(h,v,now)}
                else
                    local g=groups[v.prefab]
                    if not g then
                        g={prefab=v.prefab,n=0,distance=d,guid=v.GUID,reach=reach(h,v,now)}
                        groups[v.prefab],objects[#objects+1]=g,g
                    end
                    g.n=g.n+1
                    if d<g.distance then g.distance,g.guid,g.reach=d,v.GUID,reach(h,v,now) end
                end
            end
        end
    end
    local function top(rows,limit)
        table.sort(rows,function(a,b)
            if a.distance~=b.distance then return a.distance<b.distance end
            return tostring(a.prefab)<tostring(b.prefab)
        end)
        local more=math.max(0,#rows-limit)
        for i=#rows,limit+1,-1 do rows[i]=nil end
        return rows,more
    end
    local out={radius=Watch.RADIUS,x=round(x),z=round(z),light=TheSim.GetLightAtPoint and Reasons.Values({n=TheSim:GetLightAtPoint(x,0,z)}).n}
    out.objects,out.moreObjects=top(objects,Watch.OBJECTS)
    out.creatures,out.moreCreatures=top(creatures,Watch.CREATURES)
    out.lights=top(lights,Watch.LIGHTS)
    if #found>Watch.SCAN then out.unseen=#found-Watch.SCAN end
    return out
end

-- What each blocked option lacks, from the last ledger and refusal.
local function lacks(h,id,reason)
    local out,n={},0
    local function add(name,count)
        if n<6 and out[name]==nil then out[name],n=count,n+1 end
    end
    local facts=h.resourcePlanFacts
    for _,job in ipairs(facts and facts.requests or {}) do
        local claim=job.source==id and facts.claims and facts.claims.byID[job.id]
        for name,count in pairs(claim and claim.short or {}) do
            if type(count)=="number" and count>0 then add(name,round(count)) end
        end
    end
    local missing=type(reason)=="string" and reason:match("missing:([%w_]+)")
    if missing then add(missing,1) end
    return n>0 and out or nil
end

local function options(brain)
    local m,h,now=brain.machine,brain.house,GetTime()
    local pass=brain.lastPass
    if not pass then return {} end
    local out={at=round(now-pass.at)}
    local rows={}
    for _,o in ipairs(pass.ranked) do
        if #rows>=Watch.OPTIONS then out.more=#pass.ranked-#rows;break end
        local status=pass.checks[o]
        local b,paused,stall=m.blocked[o.id],m.paused[o.id],m.stalls[o.id]
        local wait=paused and paused.wait
        local said=(brain.dispatchNotes or {})[o.id]
        local t=type(o.target)=="table" and o.target or nil
        local row={task=o.id,why=o.reason,tier=o.tier,
            target=t and (t.entity and t.entity.prefab or type(t.name)=="string" and t.name) or nil}
        if m.current and m.current.id==o.id then row.state="active"
        elseif b or status=="backoff" or stall and stall.hold and stall.hold>now then
            row.state="blocked"
            row.blocked=b and b.reason or wait and wait.reason or stall and stall.hold and "repeated failures" or nil
            row.signal=b and b.signal
            row.retry=b and math.max(0,round(b.untilTime-now)) or stall and stall.hold and round(stall.hold-now) or nil
        elseif status=="tried" then row.state="available"
        elseif status then row.state,row.blocked="blocked",tostring(status)
        else row.state="untested" end
        if row.state=="blocked" then
            row.lacks=lacks(h,o.id,row.blocked)
            if said and said.blocked then
                row.refused={}
                for i,r in ipairs(said.blocked) do
                    if i>4 then break end
                    row.refused[i]=(r.target and r.target..": " or "")..tostring(Reasons.Text(r))
                end
            end
        end
        rows[#rows+1]=row
    end
    -- Ruled out before ranking, if the recorder kept them.
    for _,r in ipairs(pass.rejected or {}) do
        if #rows>=Watch.OPTIONS then break end
        rows[#rows+1]={task=r.id,state="blocked",blocked=r.reason}
    end
    out.rows=rows
    return out
end

-- Fixed sub-goals of steps whose label alone does not say what they serve.
local SERVES={WATER_TO_BANK={"water the plot","fill the can","walk to the bank"},FILL_WATERING_CAN={"water the plot","fill the can"},
    FILL_CAN_FROM_ICE={"water the plot","fill the can"},EQUIP_POND_LIGHT={"water the plot","fill the can","light the way"},
    PICK_UP_WATERING_CAN={"water the plot","get the can"},WITHDRAW_wateringcan={"water the plot","get the can"},
    WATER_TO_FIELD={"water the plot","walk to the field"},WATER_TILE={"water the plot"},GET_TOOL={"get a tool"},
    REACH_LIGHT={"get out of the dark"},CHANGE_APPROACH={"try another side"},FOLLOW_COAST={"walk around by land"},
    FIND_ROUTE={"find a land route"}}
local function chain(brain,found)
    local owner,m=TheWorld.components.wicker_survivor,brain.machine
    local out={}
    local function add(v)
        if type(v)=="string" and v~="" and out[#out]~=v and #out<Watch.CHAIN then out[#out+1]=v:gsub("%c"," "):sub(1,80) end
    end
    local id=found and found.task or m.current and m.current.id or brain.lastDecided
    local record=m.current and m.current.id==id and m.current or id and m.paused[id]
    local order,stage=owner.playerOrder,owner.missionStage
    if id=="player_order" and order then add("order: "..tostring(order.kind))
    elseif stage and stage.node and record and record.origin and record.origin.source=="mission" then
        add("mission: "..tostring(stage.line).."/"..tostring(stage.focus or stage.node))
    elseif id=="craft_goal" and owner.craftGoal then add("make "..tostring(owner.craftGoal.name)) end
    if record and record.origin and record.origin.reason~=record.goal then add(record.origin.reason) end
    add(record and record.goal or id)
    local last
    for i=#rules(brain).attempts,1,-1 do
        local a=rules(brain).attempts[i]
        if a.task==id and (not found or not found.action or a.action==found.action) then last=a;break end
    end
    if last then
        if last.intended then
            for _,text in ipairs(SERVES[last.intended] or {last.intended}) do add(text) end
        end
        for _,text in ipairs(SERVES[last.action] or {}) do add(text) end
        local at=last.target or last.x and string.format("%s,%s",tostring(last.x),tostring(last.z))
        -- The concrete step always closes the chain.
        while #out>=Watch.CHAIN do table.remove(out,#out-1) end
        add(last.action..(at and " @ "..at or ""))
    end
    return out
end

local function attempts(brain)
    local out={}
    for i,a in ipairs(rules(brain).attempts) do out[i]=a end
    return out
end

-- Tasks set aside until something changes: the last chosen one first.
local function waits(brain)
    local m,now,out=brain.machine,GetTime(),{}
    for id,record in pairs(m.paused) do
        local w,b=record.wait,m.blocked[id]
        if w and w.reason then
            local said=(brain.dispatchNotes or {})[id]
            local lead=said and said.blocked and said.blocked[1]
            out[#out+1]={task=id,reason=tostring(w.reason),signal=w.signal,
                retry=b and b.untilTime and math.max(0,round(b.untilTime-now)) or nil,
                lacks=lead and ((lead.target and lead.target..": " or "")..tostring(Reasons.Text(lead))) or nil}
        end
    end
    local first=brain.lastDecided
    table.sort(out,function(a,b)
        if (a.task==first)~=(b.task==first) then return a.task==first end
        return a.task<b.task
    end)
    for i=#out,Watch.WAITS+1,-1 do out[i]=nil end
    return out
end

-- What she waits for right now: nothing while a step or task is running.
function Watch.Waiting(brain)
    return safe(function()
        if brain.flight or brain.machine.current then return end
        local w=waits(brain)[1]
        return w and w.task==brain.lastDecided and w or nil
    end)
end

-- For the brief: what is known without a look around.
function Watch.View(brain)
    return safe(function()
        return {attempts=attempts(brain),options=options(brain),chain=chain(brain),
            waits=waits(brain),waiting=Watch.Waiting(brain),stuck=brain.stuckReport}
    end)
end

local function line(row)
    local text=string.format("[Wickerbot] STUCK rule=%s task=%s action=%s target=%s n=%s for=%ss state=%s reason=%s chain=%s",
        row.rule,tostring(row.task or "-"),tostring(row.action or row.other or "-"),tostring(row.target or "-"),
        tostring(row.count or "-"),tostring(round(row.seconds) or "-"),row.state,
        (tostring(row.detail or row.reason or "-"):sub(1,140)),table.concat(row.chain or {}," > "))
    return (text:gsub("%c"," "):sub(1,Watch.LINE))
end

local function report(brain,found,kind)
    found.state,found.day=kind,(TheWorld.state and TheWorld.state.cycles or 0)+1
    if not found.task then
        found.task=brain.machine.current and brain.machine.current.id or brain.lastDecided
    end
    if not found.detail and not found.reason then
        -- What the task, or the one she keeps turning to, last answered.
        local notes=brain.dispatchNotes or {}
        local said,other=found.task and notes[found.task],found.other and notes[found.other]
        found.reason=said and said.reason or other and other.reason
            or said and said.blocked and Reasons.Text(said.blocked[1]) or nil
    end
    -- One missing part must not lose the others.
    found.chain=safe(chain,brain,found)
    found.attempts=safe(attempts,brain)
    found.options=safe(options,brain)
    found.nearby=safe(nearby,brain)
    brain.stuckReport=found
    print(line(found))
    local recorder=require("wicker_recorder")
    if recorder.Stuck then recorder.Stuck(found) end
end

local function tick(brain)
    local now=GetTime()
    if brain.stuckLook and now>=brain.stuckLook and now-brain.stuckLook<Watch.LOOK then return end
    brain.stuckLook=now
    brain.waitingOn=Watch.Waiting(brain)
    local kind=state(brain)
    local found=rules(brain):Look(now,kind)
    if found then report(brain,found,kind) end
end
function Watch.Tick(brain) safe(tick,brain) end

return Watch
