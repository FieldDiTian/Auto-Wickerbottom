-- What her rain cover still lacks. One umbrella lasts six days of rain and a
-- sewing kit renews it five times. In spring she put twelve silk into two top
-- hats, the umbrella wore out unmended on day 193, and at the next spring she
-- had neither silk nor pigskin, was soaked for two days and froze (SV1). Silk
-- goes to the kit and the umbrella first; an eyeball makes the better cover.
local Kit={}
Kit.PERIOD=10
Kit.MEND_AT=.5            -- a cover worn to here sends her out for the kit's silk
Kit.MIND_FLOOR=.2         -- below this her mind has the first claim on silk
local COVERS={eyebrellahat=true,umbrella=true,raincoat=true}
Kit.Covers=COVERS

local function bill(h,name)
    local r=GetValidRecipe and GetValidRecipe(name)
    if not r then return end
    local b=h.actor.components.builder
    local needs={}
    for _,ing in ipairs(r.ingredients or {}) do
        needs[ing.type]=(needs[ing.type] or 0)+math.max(1,RoundBiasedUp(ing.amount*(b and b.ingredientmod or 1)))
    end
    return needs
end

-- {cover=,kit=,name= cover to make,silk=,needs={prefab=n},
-- goal= ready but for wood,trip= worth going out for}
function Kit.State(h)
    local memo=h.rainKit
    local now=GetTime and GetTime()
    if memo and memo.at and now and now-memo.at<Kit.PERIOD then return memo end
    local st={at=now,silk=0,needs={}}
    h.rainKit=st
    if not h.eachStock or not h.counts then return st end
    local function look(v)
        local c=v.components
        if COVERS[v.prefab] then
            local f=c.fueled
            local left=f and f:GetPercent() or 1
            if not require("wicker_worn_out").Is(v) and left>=.1 then st.cover=math.max(st.cover or 0,left) end
        elseif c.sewing then st.kit=true end
    end
    h:eachStock(look)
    for _,v in pairs(h.actor.components.inventory.equipslots or {}) do look(v) end
    local counts=h:counts()
    local function free(name) return (counts[name] or 0)-h:reserved(name) end
    local function want(name)
        local needs=bill(h,name)
        if not needs then return end
        -- Wood and twigs she cuts at home. Anything else must be found first.
        local ready=true
        for k,n in pairs(needs) do
            st.needs[k]=(st.needs[k] or 0)+n
            if k~="twigs" and k~="log" and free(k)<n then ready=false end
        end
        if ready and not st.goal then st.goal=name end
    end
    if not st.cover then
        st.name=free("deerclops_eyeball")>0 and bill(h,"eyebrellahat") and free("boneshard")>=(bill(h,"eyebrellahat").boneshard or 0)
            and "eyebrellahat" or "umbrella"
        want(st.name)
    end
    if not st.kit then want("sewing_kit") end
    st.silk=st.needs.silk or 0
    st.trip=not st.cover or not st.kit and st.cover<Kit.MEND_AT
    return st
end

-- Silk or pigskin for a calming hat only from what the cover and its mending leave.
function Kit.Spares(h,name,n,forComfort)
    local mind=h.actor.components.sanity
    if mind and mind.GetPercentWithPenalty and mind:GetPercentWithPenalty()<Kit.MIND_FLOOR then return true end
    local state=Kit.State(h)
    local keep=state.needs[name] or 0
    -- The worn umbrella can still be used, but without the silk to mend
    -- it the last skin is the only replacement. Do not delay raid gear.
    if forComfort and name=="pigskin" and state.cover and state.trip and not state.goal
        and TheWorld.state and (TheWorld.state.isspring or TheWorld.state.issummer) then
        local replacement=bill(h,"umbrella")
        keep=math.max(keep,replacement and replacement.pigskin or 0)
    end
    return (h:counts()[name] or 0)-h:reserved(name)-keep>=n
end

-- A cover worn to its last thread does not count as owned.
function Kit.Owns(h,name)
    if name=="sewing_kit" then return Kit.State(h).kit==true end
    if COVERS[name] then return Kit.State(h).cover~=nil end
end
function Kit.Forget(h) h.rainKit=nil end

return Kit
