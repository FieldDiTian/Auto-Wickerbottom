-- The situation brief (docs/design/AGENT_INTERFACE.md): everything an
-- outside deliberator may read, as one bounded, JSON-safe table. The
-- reader may be a language model, a script or a person; none of them sees
-- an entity, a closure or a mutable job. Pure: plain tables in, a fresh
-- table out, so the format is tested offline and never touches the world.
--
-- A brief describes; it does not decide. Every number in it was already
-- computed by its owner (vitals, the order queue, the mission layer, the
-- strategy ledger, the atlas). Building a brief never plans, never tests
-- a route and never takes a second action to explain an earlier one.
local Brief={SCHEMA=1}
Brief.STRING=200     -- characters kept of any text
Brief.LIST=24        -- entries kept of any list
Brief.STOCK=48       -- prefabs kept of the stock count
Brief.POINTS=32      -- remembered places kept
Brief.DEPTH=6

local function finite(n) return n==n and n>-math.huge and n<math.huge end
local function round(n)
    if n==math.floor(n) then return n end
    return math.floor(n*100+.5)/100
end
local function text(v)
    v=tostring(v):gsub("%c"," ")
    if #v>Brief.STRING then v=v:sub(1,Brief.STRING) end
    return v
end

-- A copy that a JSON encoder cannot choke on: finite numbers, bounded
-- text, booleans, arrays and string-keyed maps. Anything else is dropped.
-- A table with a metatable is a game object (an entity, a component, a
-- vector), never data: an entity is named by its prefab, the rest go.
local function clean(v,depth)
    local kind=type(v)
    if kind=="number" then return finite(v) and round(v) or nil end
    if kind=="string" then return text(v) end
    if kind=="boolean" then return v end
    if kind~="table" or depth<=0 then return nil end
    if getmetatable(v)~=nil then
        local prefab=rawget(v,"prefab")
        return type(prefab)=="string" and text(prefab) or nil
    end
    local out={}
    local n=#v
    if n>0 then
        for i=1,math.min(n,Brief.LIST) do
            local item=clean(v[i],depth-1)
            if item~=nil then out[#out+1]=item end
        end
        return out
    end
    local keys={}
    for k in pairs(v) do
        if type(k)=="string" or type(k)=="number" then keys[#keys+1]=k end
    end
    table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
    for i=1,math.min(#keys,Brief.LIST*2) do
        local k=keys[i]
        local item=clean(v[k],depth-1)
        if item~=nil then out[tostring(k)]=item end
    end
    return out
end
function Brief.Clean(v) return clean(v,Brief.DEPTH) end

local function meter(m)
    if type(m)~="table" then return nil end
    return {value=m.value,max=m.max,percent=m.pct or m.percent,rate=m.rate}
end

local function vitals(v)
    if type(v)~="table" then return nil end
    local t=v.temperature or {}
    return {ghost=v.ghost or false,health=meter(v.health),hunger=meter(v.hunger),sanity=meter(v.sanity),
        wetness=meter(v.wetness),temperature=t.value,freezing=t.freezing or false,overheating=t.overheating or false,
        ambient=v.ambient,inDark=v.inDark or false,speed=v.speed and v.speed.run,damage=v.damage,
        weapon=type(v.weapon)=="table" and v.weapon.prefab or v.weapon,
        mounted=v.mounted or false}
end

-- Homeostasis.Evaluate keeps remedies and rule closures beside each
-- drive; a reader needs only how urgent it is and why.
local function drives(d)
    local rows=type(d)=="table" and (d.drives or d)
    if type(rows)~="table" then return nil end
    local out={}
    for name,row in pairs(rows) do
        if type(name)=="string" and type(row)=="table" and type(row.urgency)=="number" and row.urgency>0 then
            out[name]={urgency=row.urgency,ttc=row.ttc,reason=row.reason}
        end
    end
    return out
end

local function order(o)
    if type(o)~="table" then return nil end
    return {id=o.id,kind=o.kind,user=o.user,remaining=o.remaining,cancel=o.cancel or false,x=o.x,z=o.z}
end

local function orders(src)
    local queue={}
    for i,o in ipairs(src.queue or {}) do
        if i>6 then break end
        queue[i]=order(o)
    end
    return {current=order(src.order),queue=queue,move=src.move and {x=src.move.x,z=src.move.z,logout=src.move.logout or false} or nil,
        standby=src.standby~=nil and src.standby~=false,follow=src.follow~=nil and src.follow~=false,last=src.lastOrder}
end

-- The largest stacks first: a reader given 48 prefabs learns more from
-- the 40 logs than from one stray petal.
local function stock(counts,limit)
    local names={}
    for name,n in pairs(counts or {}) do
        if type(name)=="string" and type(n)=="number" and n>0 then names[#names+1]=name end
    end
    table.sort(names,function(a,b)
        if counts[a]~=counts[b] then return counts[a]>counts[b] end
        return a<b
    end)
    local out,dropped={},0
    for i,name in ipairs(names) do
        if i<=limit then out[name]=counts[name] else dropped=dropped+1 end
    end
    return out,dropped
end

-- Places worth naming come first; walked terrain is only counted.
local NAMED={mission=1,trade=2,portal=3,home=4,danger=5,kitchen=6,store=7,coast=8}
local function places(points,home)
    local byKind,named={},{}
    for _,p in ipairs(points or {}) do
        if type(p)=="table" and p.kind then
            byKind[p.kind]=(byKind[p.kind] or 0)+1
            if NAMED[p.kind] then named[#named+1]=p end
        end
    end
    table.sort(named,function(a,b)
        local ra,rb=NAMED[a.kind],NAMED[b.kind]
        if ra~=rb then return ra<rb end
        if (a.day or 0)~=(b.day or 0) then return (a.day or 0)>(b.day or 0) end
        if a.x~=b.x then return (a.x or 0)<(b.x or 0) end
        return (a.z or 0)<(b.z or 0)
    end)
    local list={}
    for i,p in ipairs(named) do
        if i>Brief.POINTS then break end
        local row={kind=p.kind,name=p.name,x=p.x,z=p.z,day=p.day}
        if home and home.x and p.x and p.z then row.fromHome=math.sqrt((p.x-home.x)^2+(p.z-home.z)^2) end
        list[i]=row
    end
    -- The list is deliberately longer than Brief.LIST allows elsewhere.
    return {counts=byKind,named=list}
end

-- focus is the node being carried out (a group's first unmet task);
-- step is the mission-step skill's last report on it (E11).
local function mission(stage,step)
    if type(stage)~="table" then return nil end
    local focus=stage.focus~=stage.node and stage.focus or nil
    local at=focus or stage.node
    if type(step)~="table" or step.node~=at then step=nil end
    return {line=stage.line,node=stage.node,status=stage.status,commit=stage.commit or false,targets=stage.targets,
        skill=stage.skill,focus=focus,travel=stage.travel,
        step=step and {index=step.index,of=step.of,op=step.op,action=step.action,product=step.product,shard=step.shard,
            status=step.status,reason=step.reason} or nil}
end

local function strategy(src)
    local f,a=src.forecast,src.agenda
    if not f and not a then return nil end
    local items={}
    for i,it in ipairs(a and a.items or {}) do
        items[i]={id=it.id,account=it.account,due=it.due,gain=it.gain,source=it.source}
    end
    return {buffer=f and f.buffer,forecast=f and f.forecast,early=f and f.early,
        pantry=a and a.pantry,targets=a and a.targets,goals=a and a.goals,hunt=a and a.hunt or false,items=items,
        craftGoal=src.craftGoal and {name=src.craftGoal.name,needs=src.craftGoal.needs} or nil}
end

-- What she tried, could try and is trying for (wicker_stuck.View). Rows are
-- picked field by field so a brief stays small whatever the watcher holds.
Brief.ATTEMPTS=10
Brief.OPTIONS=12
Brief.WAITS=8
Brief.NEARBY=8
local function pick(row,names)
    local out={}
    for name in names:gmatch("%S+") do out[name]=row[name] end
    return out
end
local function rows(list,limit,names)
    local out={}
    for i=math.max(1,#(list or {})-limit+1),#(list or {}) do out[#out+1]=pick(list[i],names) end
    return out
end
local function first(list,limit)
    local out={}
    for i,v in ipairs(list or {}) do
        if i>limit then break end
        out[i]=v
    end
    return out
end
local function attempts(list)
    return rows(list,Brief.ATTEMPTS,"n task action native intended target guid x z fromX fromZ distance item held seconds result reason check detail changes")
end
local function options(o)
    if type(o)~="table" then return nil end
    return {age=o.at,more=o.more,rows=first(o.rows,Brief.OPTIONS)}
end
local function stuck(s,now)
    if type(s)~="table" then return nil end
    local n=s.nearby or {}
    local row=pick(s,"case rule task other action target count seconds state reason detail day")
    row.ago=now and s.at and math.max(0,now-s.at) or nil
    row.chain=s.chain
    row.nearby={radius=n.radius,light=n.light,objects=first(n.objects,Brief.NEARBY),
        creatures=first(n.creatures,Brief.NEARBY),lights=first(n.lights,Brief.NEARBY)}
    return row
end

-- What the symbolic core cannot settle on its own, as stable-id prompts.
-- Derived from the brief alone, so asking costs the core nothing and an
-- unanswered prompt changes nothing: she carries on as before.
Brief.NEAR=3 -- days
Brief.STUCK_FRESH=600 -- seconds a stuck report stays an open question
function Brief.Attention(b,handled)
    handled=handled or {}
    local out={}
    local function add(id,kind,message,data)
        if not handled[id] then out[#out+1]={id=id,kind=kind,text=message,data=data} end
    end
    local day=b.clock and b.clock.day or 0
    local me=b.self or {}
    if me.present and me.vitals and me.vitals.ghost then
        add("ghost/"..day,"death","She is a ghost and is going through the stock revival routine.")
    end
    local m=b.mission
    if m and m.node and (m.status=="unverified" or m.status=="unreadable") then
        add("mission/"..m.node.."/"..m.status,"mission_blocked",
            "Mission node "..m.node.." cannot be judged from the world ("..m.status.."); the line waits here.",
            {line=m.line,node=m.node})
    elseif m and m.node and m.status=="active" and (m.skill==nil or m.skill=="unassigned") then
        local at=m.focus or m.node
        add("mission/"..at.."/unassigned","mission_unassigned",
            "Mission node "..at.." is active but no skill performs it yet; only its materials are gathered.",
            {line=m.line,node=at})
    elseif m and m.step and m.step.index and (m.step.status=="backoff" or m.step.status=="blocked") then
        local at=m.focus or m.node
        add("mission/"..at.."/step"..m.step.index.."/"..m.step.status,"mission_step_held",
            "Step "..m.step.index.." of mission node "..at.." is held: "..tostring(m.step.reason)..".",
            {line=m.line,node=at,step=m.step.index})
    end
    local s=b.strategy
    local early=s and (s.early or s.forecast)
    if early then
        local keys={}
        for k in pairs(early) do keys[#keys+1]=k end
        table.sort(keys)
        for _,k in ipairs(keys) do
            local due=early[k]
            if type(due)=="number" and due-day<=Brief.NEAR then
                add("shortfall/"..k.."/"..math.floor(due),"shortfall",
                    "The ledger expects the "..k.." account to run out on day "..math.floor(due)..".",
                    {account=k,due=due})
            end
        end
    end
    local a=b.activity or {}
    if a.waiting and a.waiting~="" then
        local task=a.waitingTask or a.task
        add("waiting/"..tostring(task).."/"..tostring(a.waiting),"waiting",
            "Task "..tostring(task).." is waiting: "..tostring(a.waiting)..".",{task=task})
    end
    -- One prompt per case and day: the same case reported again is not news.
    local k=b.stuck
    if k and k.rule and (k.ago or 0)<=Brief.STUCK_FRESH then
        add("stuck/"..tostring(k.case or k.rule).."/"..tostring(k.day or day),"stuck",
            "She is stuck ("..k.rule..") on "..tostring(k.task or "no task")..": "..tostring(k.detail or k.reason or "no reason known")..".",
            {rule=k.rule,task=k.task,action=k.action,target=k.target})
    end
    for _,e in ipairs(b.events or {}) do
        if type(e)=="table" and e.type=="utterance" then
            add("utterance/"..tostring(e.seq),"utterance",tostring(e.name or e.user or "A player").." said: "..tostring(e.text),
                {user=e.user,seq=e.seq})
        elseif type(e)=="table" and e.type=="order_ended" then
            add("order/"..tostring(e.order),"order_ended","Order "..tostring(e.kind).." ended: "..tostring(e.result),
                {order=e.order,kind=e.kind})
        end
    end
    return out
end

-- src fields (all optional, all plain data):
--   clock {day,phase,season,seasonLeft,time}   shard, version
--   vitals (robot/vitals.Read)                 drives (robot/homeostasis.Evaluate)
--   status (wicker_survivor:GetStatus)         position, home {x,z}
--   order, queue, move, standby, follow, lastOrder
--   mission (missionStage, plus skill)         forecast, agenda, craftGoal
--   counts {prefab=n}                          equipment {slot=prefab}
--   points (atlas rows)                        explored {seen,failed}
--   commitment {key,stage,waiting}             exploreWant {reason}
--   advice (active list)   notes {key=text}    events (recent, oldest first)
--   handled {attention id=true}
--   watch (wicker_stuck.View: attempts, options, chain, stuck), now
function Brief.Build(src)
    src=src or {}
    local held,dropped=stock(src.counts,Brief.STOCK)
    local status=src.status or {}
    local wait=status.waiting
    local watch=src.watch or {}
    -- The machine keeps one reason per paused task; the watcher knows which
    -- of them is the present one.
    local on=watch.waiting
    if type(wait)=="table" then wait=wait.reason or wait.signal end
    if not wait and on then wait=on.reason end
    local b={
        schema=Brief.SCHEMA,version=src.version,shard=src.shard,clock=src.clock,
        self={present=src.vitals~=nil,position=src.position,home=src.home,vitals=vitals(src.vitals),
            drives=drives(src.drives),equipment=src.equipment},
        activity={state=status.state,phase=status.phase,task=status.task,goal=status.goal,reason=status.reason,
            confirmed=status.confirmed,lastStep=status.lastStep,action=status.action,waiting=wait or nil,
            waitingTask=on and on.task or nil,waits=rows(watch.waits,Brief.WAITS,"task reason signal retry lacks")},
        orders=orders(src),
        mission=mission(src.mission,src.missionStep),
        strategy=strategy(src),
        explored=src.explored,
        exploring=src.exploreWant and src.exploreWant.reason or nil,
        commitment=src.commitment and {key=src.commitment.key,stage=src.commitment.stage,
            waiting=type(src.commitment.waiting)=="table" and #src.commitment.waiting or 0} or nil,
        advice=src.advice,notes=src.notes,events=src.events,
        chain=watch.chain,attempts=attempts(watch.attempts),options=options(watch.options),stuck=stuck(watch.stuck,src.now),
    }
    b.attention=Brief.Attention(b,src.handled)
    b=clean(b,Brief.DEPTH)
    -- These two carry their own, larger bounds.
    b.stock={counts=clean(held,2),more=dropped}
    local map=places(src.points,src.home)
    local named={}
    for i,row in ipairs(map.named) do named[i]=clean(row,2) end
    b.map={counts=clean(map.counts,2),named=named}
    return b
end

return Brief
