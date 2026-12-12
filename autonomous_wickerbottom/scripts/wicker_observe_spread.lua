-- Spreads the costly home observers over several brain passes.
--
-- Each full pass may refresh only BUDGET stale observers, the oldest first;
-- the others reuse their last result for up to MAX_AGE seconds. An observer
-- whose chore is under way (fresh=true) runs on every pass, and a remembered
-- plan whose target is gone or taken by someone else is never reused.
local Spread={}

Spread.TTL=1
Spread.MAX_AGE=3
Spread.BUDGET=1

local function state(house)
    house.spread=house.spread or {memo={},chosen={},version=nil}
    return house.spread
end

local function now() return GetTime() end

-- Choose this pass's refreshes: the oldest observers that are past TTL or
-- whose stock version changed since they ran.
function Spread.Begin(house,version,home)
    local st=state(house)
    home=home and string.format("%.1f,%.1f",home.x,home.z) or "none"
    local t=now()
    local stale={}
    for key,row in pairs(st.memo) do
        if row.home~=home or t<row.at then st.memo[key]=nil
        elseif t-row.at>=Spread.TTL or row.version~=version then stale[#stale+1]={key=key,at=row.at} end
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

-- Runs fn(), or returns its remembered results. `save` returns extra state
-- the observer leaves on the house; `load` restores it on reuse.
function Spread.Run(house,key,fresh,fn,save,load)
    local st=state(house)
    local row=st.memo[key]
    local t=now()
    if st.active and not fresh and row and not st.chosen[key] and t-row.at<Spread.MAX_AGE and t>=row.at
        and row.home==st.home and usable(house,row.values[1]) then
        if load then load(row.extra) end
        return unpack(row.values,1,row.n)
    end
    local values={fn()}
    local n=table.maxn(values)
    if st.active then
        st.memo[key]={at=t,version=st.version,home=st.home,values=values,n=n,extra=save and save() or nil}
    end
    st.chosen[key]=nil
    return unpack(values,1,n)
end

function Spread.Forget(house,key)
    if house.spread then
        if key then house.spread.memo[key]=nil else house.spread.memo={} end
    end
end

return Spread
