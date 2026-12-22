-- Search states contain flat scalar maps. Times are relative to the root.
-- No entity, callback or mutable engine table is carried into a successor.
local T={}
local World=require("robot/world")
local function copy(t)
    local m={}
    for k,v in pairs(t or {}) do m[k]=v end
    return m
end
function T.Start(facts,opts)
    opts=opts or {}
    return {unknown=copy(opts.unknown),q=copy(facts),expires=copy(opts.expires),busy=copy(opts.busy),time=0,
        room=copy(opts.room),capacity=copy(opts.capacity),occupied=copy(opts.occupied),
        burn=opts.burn,light=opts.light,exposed=opts.exposed,free=opts.free,day=opts.day,untilDark=opts.untilDark,night=opts.night,phase=opts.phase}
end
-- Restrict to the method's relevant stock without discarding survival
-- windows. Keep physical occupancy separately from spendable units.
function T.Project(w,s,facts,unknown,exposed)
    local opts={unknown=unknown,free=w.free,expires={},phase=w.actor.phase,day=TUNING.TOTAL_DAY_TIME,
        untilDark=s.untilDark,night=s.nightSeconds,light=s.lightSeconds,exposed=exposed,
        room={},capacity={},occupied={}}
    local elapsed=math.max(0,GetTime()-w.at)
    for k in pairs(facts) do
        if w.expiry[k] then opts.expires[k]=math.max(0,w.expiry[k]-elapsed) end
    end
    local state=T.Start(facts,opts)
    for _,k in ipairs({"health","hunger","sanity"}) do
        if w.actor[k] then state.q["actor:"..k]=math.max(0,w.actor[k]) end
    end
    if w.actor.hunger and s.foodSeconds and s.foodSeconds>0 then state.burn=w.actor.hunger/s.foodSeconds end
    return state
end

function T.Stacks(state,w,rules)
    local function include(set)
        for k in pairs(set) do
            local name=k:match("^bag:(.+)$")
            if name then
                state.room[k]=w.room[name] or 0
                state.capacity[k]=w.capacity[name] or 1
                state.occupied[k]=w.bag[name] or 0
            end
        end
    end
    for _,r in ipairs(rules) do
        include(r.consume);include(r.produce)
        for k in pairs(r.produce) do
            if state.capacity[k] then r.slots=nil end
        end
    end
end

function T.FromWorld(w,s,h)
    local q,names,unknown={},{},{}
    local now=GetTime()
    for _,place in ipairs({"store","bag","ground"}) do
        for k in pairs(w[place] or {}) do names[k]=true end
    end
    for k in pairs(w.reserved) do names[k]=true end
    for name in pairs(names) do
        local bag,store,bs,ss=World.Spendable(w,name,now,h)
        local ground,gs=World.Count(w,"ground",name,now)
        for place,status in pairs({bag=bs,store=ss,ground=gs}) do
            local key=place..":"..name
            if status=="unknown" or status=="expired" then unknown[key]=status
            else q[key]=({bag=bag,store=store,ground=ground})[place] end
        end
    end
    return T.Project(w,s,q,unknown)
end
-- Drop unrelated items after backward expansion. The search key still
-- includes the actor, eligibility, capacities and clocks of all inputs.
function T.Restrict(state,rules,goal)
    local wanted={}
    local function need(map) for k in pairs(map) do wanted[k]=true end end
    need(goal)
    for _,r in ipairs(rules) do
        need(r.consume);need(r.produce);need(r.requires);need(r.reuse)
        if r.once then wanted[r.once]=true end
    end
    for _,m in ipairs({state.q,state.expires,state.unknown,state.room,state.capacity,state.occupied}) do
        for k in pairs(m) do
            if not wanted[k] and not k:match("^actor:") then m[k]=nil end
        end
    end
end

function T.Meets(state,requirements)
    for k,n in pairs(requirements or {}) do
        if (state.q[k] or 0)<n then return false,k end
    end
    return true
end
function T.Apply(state,r,failed)
    if failed then return nil,"failed" end
    if r.certainty~="certain" or r.action=="INDEX" then return nil,"observe" end
    for _,map in ipairs({r.requires,r.reuse,r.consume}) do
        local ok,k=T.Meets(state,map)
        if not ok then return nil,k end
    end
    for k in pairs(r.reuse) do
        if (state.busy[k] or 0)>state.time then return nil,"busy" end
    end
    if r.once and (state.q[r.once] or 0)>0 then return nil,"already achieved" end
    local child=T.Start(state.q,state)
    child.time=state.time+r.seconds
    if child.free then
        child.free=child.free+(r.release or 0)-(r.slots or 0)
        if child.free<0 then return nil,"full" end
    end
    if child.burn and child.q["actor:hunger"] then
        local left=child.q["actor:hunger"]-child.burn*r.seconds
        if left<=0 then return nil,"hunger" end
        child.q["actor:hunger"]=left
    end
    if child.day and child.day>0 and child.untilDark and child.untilDark<math.huge and child.night and child.night>0 then
        if child.exposed and child.time>child.untilDark then
            local elapsed=child.time-child.untilDark
            local dark=math.floor(elapsed/child.day)*child.night+math.min(child.night,elapsed%child.day)
            if dark>(child.light or 0) then return nil,"light" end
        end
        local offset=(child.time-child.untilDark)%child.day
        if offset<child.night then child.phase="night"
        elseif child.time>=child.untilDark then child.phase="day" end
        if r.daylight and (state.phase=="night" or child.phase=="night"
            or math.floor((state.time-child.untilDark)/child.day)~=math.floor((child.time-child.untilDark)/child.day)) then
            return nil,"dark"
        end
    end
    local q=child.q
    for k,n in pairs(r.consume) do
        if (q[k] or 0)<n then return nil,k end
        q[k]=q[k]-n
        if child.free and child.capacity[k] then
            child.occupied[k]=math.max(0,child.occupied[k]-n)
            child.room[k]=child.room[k]+n
            if child.occupied[k]==0 then
                child.free,child.room[k]=child.free+1,0
            end
        end
    end
    for k,t in pairs(child.expires) do
        if t<=child.time then
            if r.consume[k] or r.requires[k] then return nil,"perished" end
            q[k],child.expires[k]=nil,nil
        elseif q[k]==0 then child.expires[k]=nil end
    end
    for k,n in pairs(r.produce) do
        if child.free and child.capacity[k] then
            local slots=math.ceil(math.max(0,n-child.room[k])/child.capacity[k])
            child.free=child.free-slots
            if child.free<0 then return nil,"full" end
            child.room[k]=child.room[k]+slots*child.capacity[k]-n
            child.occupied[k]=child.occupied[k]+n
        end
        q[k]=(q[k] or 0)+n
        local from=r.transfers and r.transfers[k] or r.moveFrom
        local deadline=r.life and child.time+r.life or from and state.expires[from]
        if deadline then child.expires[k]=math.min(deadline,child.expires[k] or math.huge) end
    end
    if r.busy then for k in pairs(r.reuse) do child.busy[k]=child.time+r.busy end end
    for k,t in pairs(child.busy) do if t<=child.time then child.busy[k]=nil end end
    return child
end
return T
