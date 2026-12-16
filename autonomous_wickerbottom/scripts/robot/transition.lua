-- Search states contain flat scalar maps. Times are relative to the root.
-- No entity, callback or mutable engine table is carried into a successor.
local T={}
local function copy(t)
    local m={}
    for k,v in pairs(t or {}) do m[k]=v end
    return m
end
function T.Start(facts,opts)
    opts=opts or {}
    return {q=copy(facts),expires=copy(opts.expires),busy=copy(opts.busy),time=0,
        free=opts.free,day=opts.day,untilDark=opts.untilDark,night=opts.night,phase=opts.phase}
end
function T.FromWorld(w,s)
    local q={}
    for _,place in ipairs({"store","bag","ground"}) do
        for k,n in pairs(w[place]) do q[place..":"..k]=n end
    end
    -- Satisfy claims from home first. Do not subtract them a second time on transfer.
    for name,n in pairs(w.reserved) do
        for _,place in ipairs({"store","bag"}) do
            local key=place..":"..name
            local held=math.min(n,q[key] or 0)
            q[key],n=(q[key] or 0)-held,n-held
        end
    end
    for _,k in ipairs({"health","hunger","sanity"}) do q["actor:"..k]=math.max(0,w.actor[k] or 0) end
    return T.Start(q,{free=w.free,expires=w.expiry,phase=w.actor.phase,day=TUNING.TOTAL_DAY_TIME,
        untilDark=s.untilDark,night=s.nightSeconds})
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
    if child.day and child.day>0 and child.untilDark and child.night then
        local offset=(child.time-child.untilDark)%child.day
        if offset<child.night then child.phase="night"
        elseif child.time>=child.untilDark then child.phase="day" end
        if r.daylight and (state.phase=="night" or child.phase=="night"
            or math.floor((state.time-child.untilDark)/child.day)~=math.floor((child.time-child.untilDark)/child.day)) then
            return nil,"dark"
        end
    end
    local q=child.q
    for k,n in pairs(r.consume) do q[k]=q[k]-n end
    for k,t in pairs(child.expires) do
        if t<=child.time then
            if r.consume[k] or r.requires[k] then return nil,"perished" end
            q[k],child.expires[k]=nil,nil
        elseif q[k]==0 then child.expires[k]=nil end
    end
    for k,n in pairs(r.produce) do
        q[k]=(q[k] or 0)+n
        local deadline=r.life and child.time+r.life or r.moveFrom and state.expires[r.moveFrom]
        if deadline then child.expires[k]=math.min(deadline,child.expires[k] or math.huge) end
    end
    if r.busy then for k in pairs(r.reuse) do child.busy[k]=child.time+r.busy end end
    for k,t in pairs(child.busy) do if t<=child.time then child.busy[k]=nil end end
    return child
end
return T
