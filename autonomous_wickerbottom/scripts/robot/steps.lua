-- Mission steps (E11): how a mission node is carried out, as plain data.
-- A node lists ordered steps; each names one vanilla interaction and a
-- completion rule in the mission-criteria format (robot/mission.Rule), so
-- a step is finished only when vanilla state says so, never because an
-- action was submitted. No cursor is stored: the current step is derived
-- from the rules each time, so a reload continues from the world as it is.
-- Pure: the caller supplies the rule reader and the view of the world.
--
--   {op="find",target={prefab={"moonbase"},shard="surface"},done=RULE}
--       see one of the prefabs: walk to a remembered place, else explore
--   {op="use",action="REPAIR",item="moonrocknugget",count=1,
--    target={prefab={"moonbase"}},done=RULE}
--       use a carried item on the target (the vanilla use-item action)
--   {op="interact",action="ACTIVATE",target={prefab={...}},done=RULE}
--       a scene action on the target, nothing in hand
--   {op="work",action="MINE",target={prefab={...}},done=RULE}
--       work the target with the matching tool until the rule holds
--   {op="craft",product="yellowstaff",
--    target={prefab={"ancient_altar"},shard="cave"},done=RULE}
--       make the product with the vanilla builder; target is the station
--       to stand beside when no station at home grants the recipe
--   {op="travel",shard="cave",done=RULE}
--       be on that shard until the rule reads true. The rule usually
--       cannot be read from the other shard; going there is how it is read
--
-- target.shard limits the step to one shard; count is how many of the
-- item the step wants carried (default 1); note is free text.
local Steps={SKILL="mission_step"}

-- The interactions wired so far. Every other kind of step is a gap listed
-- in docs/reports/mission_steps_041.md and is rejected here, so data for
-- it cannot be loaded by accident.
Steps.Ops={
    find={},
    use={item=true,actions={GIVE=true,REPAIR=true}},
    interact={actions={ACTIVATE=true,PICK=true,PICKUP=true}},
    work={actions={MINE=true,HAMMER=true,CHOP=true,DIG=true}},
    craft={product=true,target="optional"},
    travel={shard=true,target="none"},
}

-- Rule kinds a step may end on. Opaque kinds (observation, deconstruct,
-- unsupported) cannot be read from vanilla state and are refused even
-- inside any/all: a step never completes on a guess.
local READABLE={inventory=true,discover=true,state=true,biome=true,killed=true,sanity_below=true,recipe=true,event=true}
local function readable(rule,errors,where)
    if type(rule)~="table" or type(rule[1])~="string" then
        errors[#errors+1]=where..": done is not a rule"
        return
    end
    local kind=rule[1]
    if kind=="any" or kind=="all" then
        if type(rule[2])~="table" or #rule[2]==0 then errors[#errors+1]=where..": empty "..kind;return end
        for _,r in ipairs(rule[2]) do readable(r,errors,where) end
    elseif not READABLE[kind] then
        errors[#errors+1]=where..": rule '"..kind.."' cannot be read from vanilla state"
    end
end

local function names(list)
    if type(list)~="table" or #list==0 then return false end
    for _,p in ipairs(list) do
        if type(p)~="string" or p=="" then return false end
    end
    return true
end

-- Check one node's steps. Returns true, or false and the list of faults.
function Steps.Validate(steps)
    local errors={}
    if type(steps)~="table" or #steps==0 then return false,{"no steps"} end
    for i,step in ipairs(steps) do
        local where="step "..i
        local op=type(step)=="table" and Steps.Ops[step.op]
        if not op then
            errors[#errors+1]=where..": unknown op '"..tostring(type(step)=="table" and step.op).."'"
        else
            local t=step.target
            if op.target=="none" then
                if t~=nil then errors[#errors+1]=where..": "..step.op.." has no target" end
            elseif not (op.target=="optional" and t==nil) then
                if type(t)~="table" or not names(t.prefab) then errors[#errors+1]=where..": target.prefab must list prefab names" end
            end
            if type(t)=="table" and t.shard~=nil and t.shard~="surface" and t.shard~="cave" then
                errors[#errors+1]=where..": target.shard must be surface or cave"
            end
            if op.shard then
                if step.shard~="surface" and step.shard~="cave" then errors[#errors+1]=where..": shard must be surface or cave" end
            elseif step.shard~=nil then
                errors[#errors+1]=where..": "..step.op.." takes no shard (use target.shard)"
            end
            if op.product then
                if type(step.product)~="string" or step.product=="" then errors[#errors+1]=where..": product is required" end
            elseif step.product~=nil then
                errors[#errors+1]=where..": "..step.op.." makes no product"
            end
            if op.actions then
                if not op.actions[step.action] then
                    errors[#errors+1]=where..": action '"..tostring(step.action).."' is not wired for "..step.op
                end
            elseif step.action~=nil then
                errors[#errors+1]=where..": "..step.op.." takes no action"
            end
            if op.item then
                if type(step.item)~="string" or step.item=="" then errors[#errors+1]=where..": item is required" end
                if step.count~=nil and (type(step.count)~="number" or step.count<1 or step.count%1~=0) then
                    errors[#errors+1]=where..": count must be a positive whole number"
                end
            elseif step.item~=nil then
                errors[#errors+1]=where..": "..step.op.." carries no item"
            end
            readable(step.done,errors,where)
        end
    end
    return #errors==0,errors
end

-- The step to work on. check(rule) returns true, false or nil (cannot be
-- read here). A later step already met covers the ones before it, as with
-- mission nodes: if the staff is in the altar, nobody looks for the altar.
-- Returns index,"active" | index,"unreadable" | nil,"complete".
-- A travel step is never unreadable: its rule is read by going there.
function Steps.Current(steps,check)
    local latest=0
    for i,step in ipairs(steps) do
        if check(step.done)==true then latest=i end
    end
    if latest>=#steps then return nil,"complete" end
    local i=latest+1
    if steps[i].op~="travel" and check(steps[i].done)==nil then return i,"unreadable" end
    return i,"active"
end

-- Items the steps from index `from` on want owned, {prefab=count}: what a
-- use step carries and, with recipe(product) -> {prefab=n} or nil, the raw
-- materials of what a craft step makes.
function Steps.Needs(steps,from,recipe)
    local out={}
    for i=from or 1,#steps do
        local step=steps[i]
        if step.item then out[step.item]=math.max(out[step.item] or 0,step.count or 1) end
        if step.product and recipe then
            for prefab,n in pairs(recipe(step.product) or {}) do out[prefab]=math.max(out[prefab] or 0,n) end
        end
    end
    return out
end

-- Every prefab the steps look for, so the sighting record keeps them.
function Steps.Prefabs(steps,out)
    out=out or {}
    for _,step in ipairs(steps) do
        for _,p in ipairs(step.target and step.target.prefab or {}) do out[p]=true end
    end
    return out
end

function Steps.Key(node,index) return tostring(node).."#"..tostring(index) end

---------------------------------------------------------------- Backoff
-- A step that fails is left alone for a while: 10 s, doubling, up to one
-- game day. The reason is kept for the log and the adviser's brief. Kept
-- in session memory only; a reload starts every step fresh.
Steps.BACKOFF={first=10,factor=2,cap=480}
-- A journey to the other shard costs minutes of light and food, so one
-- that came back without its sighting waits longer: half a day, doubling,
-- up to four days.
Steps.TRIP_BACKOFF={first=240,factor=2,cap=1920}
function Steps.Fail(memory,key,reason,now,backoff)
    backoff=backoff or Steps.BACKOFF
    local m=memory[key] or {n=0}
    m.n=m.n+1
    m.reason=reason
    m.wait=math.min(backoff.cap,backoff.first*backoff.factor^(m.n-1))
    m.until_=now+m.wait
    memory[key]=m
    return m
end
-- reason, seconds left, failures so far; or nil when the step may run.
function Steps.Blocked(memory,key,now)
    local m=memory[key]
    if m and m.until_ and now<m.until_ then return m.reason,m.until_-now,m.n end
end
function Steps.Clear(memory,key) memory[key]=nil end
-- An action went through but its effect cannot be read yet (a machine
-- that takes a moment to answer): hold the step for a few seconds. The
-- third such wait in a row counts as a failure and backs off.
Steps.SETTLE,Steps.AWAITS=5,2
function Steps.Await(memory,key,what,now,seconds)
    local m=memory[key] or {n=0}
    memory[key]=m
    m.awaits=(m.awaits or 0)+1
    if m.awaits>Steps.AWAITS then
        m.awaits=0
        return Steps.Fail(memory,key,what.." changed nothing",now)
    end
    m.reason="waiting for the effect of "..what
    m.wait=seconds or Steps.SETTLE
    m.until_=now+m.wait
    return m
end

---------------------------------------------------------------- Planning
Steps.ARRIVE=6 -- within this of a remembered place she should see it
Steps.SHORT=4  -- a walk to a remembered place stops this far short of it
Steps.BESIDE=3 -- close enough to a station for the vanilla builder to use it

-- Where a walk to a remembered place ends: short of the place on the line
-- from where she stands, so the walk can arrive (the target itself may
-- block its own spot) and ends inside ARRIVE, where the next observation
-- either sees the target or forgets the place.
function Steps.Approach(from,place)
    local dx,dz=from.x-place.x,from.z-place.z
    local d=math.sqrt(dx*dx+dz*dz)
    if d<=Steps.SHORT then return from.x,from.z end
    return place.x+dx/d*Steps.SHORT,place.z+dz/d*Steps.SHORT
end

-- What to do next for one step. view supplies what she knows:
--   view.shard             "surface" or "cave"
--   view.has(prefab)       how many she carries
--   view.stock(prefab)     how many the home stores hold (optional)
--   view.seen(target)      matching entities in sight, nearest first,
--                          each {entity=,distance=}
--   view.places(target)    remembered places on this shard, nearest
--                          first, each {x=,z=,distance=}
-- Returns one intent:
--   {kind="act",candidates=...}   do the step's action on one of them
--   {kind="walk",place=...}       go to where it was last seen
--   {kind="explore",reason=...}   nothing known: ask for exploration
--   {kind="fetch",item=,count=}   the item is in the home stores
--   {kind="need",item=,count=}    the item is not owned yet
--   {kind="forget",place=...}     the remembered place is empty
--   {kind="watch"}                in sight; the criterion will read it
--   {kind="blocked",reason=...}   cannot be done from here
-- and for the newer steps:
--   {kind="trip",shard=...}       travel: ask for a journey to that shard
--   {kind="seek"}                 travel: there already; keep looking
--   {kind="craft",product=...}    craft: the vanilla builder can make it
--   {kind="approach",candidates=} craft: stand beside the station in sight
--   {kind="need",short=...}       craft: raw materials are missing
-- For craft the view also supplies
--   view.craftable(product)       true, or false and why
--   view.short(product)           {prefab=missing} raw materials, or nil
local function shortList(short)
    local out={}
    for prefab,n in pairs(short) do out[#out+1]=string.format("%s x%d",prefab,n) end
    table.sort(out)
    return table.concat(out,", ")
end
function Steps.Plan(step,view)
    if step.op=="travel" then
        if view.shard==step.shard then
            return {kind="seek",reason="looking around on the "..step.shard.." shard"}
        end
        return {kind="trip",shard=step.shard,reason="go to the "..step.shard.." shard"}
    end
    local t=step.target
    local label=t and table.concat(t.prefab,"/") or nil
    if t and t.shard and t.shard~=view.shard then
        return {kind="blocked",reason=label.." is on the "..t.shard.." shard"}
    end
    if step.op=="craft" then
        local ok,why=view.craftable(step.product)
        if ok then return {kind="craft",product=step.product,reason="make "..step.product} end
        -- The player's answer to her craft question outranks the mission.
        if type(why)=="string" and why:find("^craft_not_allowed") then
            return {kind="blocked",reason="the player has not allowed crafting "..step.product}
        end
        local short=view.short and view.short(step.product)
        if short and next(short) then
            return {kind="need",short=short,reason="needs "..shortList(short).." to make "..step.product}
        end
        why=tostring(why or "no recipe access")
        if not t then return {kind="blocked",reason=step.product.." cannot be made here: "..why} end
        local seen=view.seen(t) or {}
        if #seen>0 then
            if (seen[1].distance or math.huge)<=Steps.BESIDE then
                return {kind="blocked",reason=step.product.." cannot be made beside "..label..": "..why}
            end
            return {kind="approach",candidates=seen,reason="stand beside the "..label.." to make "..step.product}
        end
        local place=(view.places(t) or {})[1]
        if place then
            if (place.distance or math.huge)<=Steps.ARRIVE then
                return {kind="forget",place=place,reason=label.." is no longer where it was seen"}
            end
            return {kind="walk",place=place,reason="go to the "..label.." seen earlier"}
        end
        return {kind="explore",reason="find "..label}
    end
    if step.item and (view.has(step.item) or 0)<1 then
        if view.stock and (view.stock(step.item) or 0)>0 then
            return {kind="fetch",item=step.item,count=step.count or 1,reason="take "..step.item.." from the stores"}
        end
        return {kind="need",item=step.item,count=step.count or 1,
            reason="needs "..step.item.." to "..step.action.." "..label}
    end
    local seen=view.seen(t) or {}
    if #seen>0 then
        if step.op=="find" then return {kind="watch",reason=label.." in sight"} end
        return {kind="act",candidates=seen,reason=step.action.." "..label}
    end
    local place=(view.places(t) or {})[1]
    if place then
        if (place.distance or math.huge)<=Steps.ARRIVE then
            return {kind="forget",place=place,reason=label.." is no longer where it was seen"}
        end
        return {kind="walk",place=place,reason="go to the "..label.." seen earlier"}
    end
    return {kind="explore",reason="find "..label}
end

return Steps
