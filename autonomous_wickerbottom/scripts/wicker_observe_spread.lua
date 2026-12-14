-- Spreads the costly home observers over several brain passes.
--
-- Each full pass may refresh only BUDGET stale observers, the oldest first;
-- the others reuse their last result for up to MAX_AGE seconds. A result
-- refreshes once it is TTL seconds old (resources, farm, storage: every 10
-- seconds). An observer whose chore is under way (fresh=true) reruns after
-- each of its steps lands, and a remembered plan whose target is gone or
-- taken by someone else is never reused.
local Spread={}

Spread.TTL=10
Spread.MAX_AGE=20
Spread.BUDGET=1
-- A stock change (any item moving, even into her own pocket) makes an
-- observer stale only once its result is at least this old, so a harvest
-- does not re-run every scan on every pick.
Spread.VERSION_AGE=10
-- The observer of the chore under way reruns after each step it took lands
-- (the stock version changes), otherwise at most this often.
Spread.FRESH_AGE=3

local function state(house)
    house.spread=house.spread or {memo={},chosen={},version=nil}
    return house.spread
end

local function now() return GetTime() end

-- Choose this pass's refreshes: the oldest observers that are past TTL or
-- whose stock version changed since they ran.
function Spread.Begin(house,version,home,access)
    local st=state(house)
    -- A cached empty farm or storage scan may just have become usable.
    -- Ordinary stock changes still use the staggered refresh budget.
    if st.access~=access then st.memo,st.access={},access end
    home=home and string.format("%.1f,%.1f",home.x,home.z) or "none"
    local t=now()
    local stale={}
    for key,row in pairs(st.memo) do
        if row.home~=home or t<row.at then st.memo[key]=nil
        elseif t-row.at>=Spread.TTL or row.version~=version and t-row.at>=Spread.VERSION_AGE then stale[#stale+1]={key=key,at=row.at} end
    end
    table.sort(stale,function(a,b) return a.at<b.at or a.at==b.at and a.key<b.key end)
    st.chosen={}
    for i=1,math.min(Spread.BUDGET,#stale) do st.chosen[stale[i].key]=true end
    st.version,st.home,st.active=version,home,true
end

-- Outside a brain pass every observer runs fresh.
function Spread.End(house)
    if house.spread then house.spread.active=false end
end

local function usable(house,value)
    local e=type(value)=="table" and value.entity
    if type(e)~="table" or not e.IsValid then return true end
    if not e:IsValid() then return false end
    if e:IsInLimbo() then
        local item=e.components and e.components.inventoryitem
        local owner=item and item:GetGrandOwner()
        return owner==house.actor
    end
    return true
end

-- Pack the full return tuple, including nil plans with a non-nil status.
local function pack(...) return {n=select("#",...),...} end
local function valid(house,values,survey)
    for i=1,values.n do
        if not usable(house,values[i]) then return false end
    end
    if survey then
        for _,v in pairs(values[2]) do
            if not usable(house,v) then return false end
        end
    end
    return true
end

local function run(house,key,fresh,fn,scope,survey)
    local st=state(house)
    local row=st.memo[key]
    local t=now()
    local reuse=st.active and row and t>=row.at and row.home==st.home and row.scope==scope
        and (not fresh and not st.chosen[key] and t-row.at<Spread.MAX_AGE
            -- The chore's own observer: fresh, but not twice within a second
            -- unless the stock changed (a step it took landed).
            or fresh and t-row.at<Spread.FRESH_AGE and row.version==st.version)
        and row.survey==survey and valid(house,row.values,survey)
    if reuse then return unpack(row.values,1,row.values.n) end
    local values=pack(fn())
    if st.active then
        st.memo[key]={at=t,version=st.version,home=st.home,scope=scope,survey=survey,values=values}
    end
    st.chosen[key]=nil
    return unpack(values,1,values.n)
end

function Spread.Run(house,key,fresh,fn,scope)
    return run(house,key,fresh,fn,scope,false)
end

-- An observer reads the current snapshot and writes its own result table.
-- Publish the same outputs on a hit and a miss. Detach the input snapshot
-- before caching so last pass's unrelated observations cannot leak forward.
function Spread.Observe(house,key,fresh,s,observe,scope)
    local plan,outputs=run(house,key,fresh,function()
        local result=setmetatable({},{__index=s})
        local value=observe(house,result)
        return value,setmetatable(result,nil)
    end,scope,true)
    for k,v in pairs(outputs) do s[k]=v end
    return plan
end

function Spread.Forget(house,key)
    if house.spread then
        if key then house.spread.memo[key]=nil else house.spread.memo={} end
    end
end

return Spread
