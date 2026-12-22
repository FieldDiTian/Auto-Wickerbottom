-- Strategy S2 (docs/design/STRATEGY_PLANNER.md, section 3-4): what to invest
-- in, read from the ledger forecast. Pure. The caller (wicker_strategy)
-- hands each project to the layer that already does that work: stock
-- targets for the resource chores, a pantry level for foraging, a craft for
-- the season gear. Each project is re-projected to log how many days it buys.
--
-- ctx = {
--   logFuel,          -- burnable seconds in one log
--   heatrockTech,     -- a thermal stone can be made at home (SCIENCE_TWO)
-- }
local Ledger=require("robot/ledger")
local Inv={}

Inv.ALERT_WITHIN=6        -- a shortage or a season turn this close counts as near
Inv.PANTRY_DAYS=1.5       -- the standing pantry, in days of hunger
Inv.PANTRY_ALERT_DAYS=3   -- before a near food shortage or winter
Inv.PANTRY_KEEP=6         -- days the stocked food is assumed to keep (for the log)
Inv.FUEL_NIGHTS=3         -- nights of fire stocked before a near shortage or winter
Inv.LOG_CAP=30
Inv.HEATROCK={rocks=10,flint=3}
Inv.MEAT_TARGET=6         -- monster meat kept for the pot
Inv.HUNT_PER_DAY=40       -- hunger a day two spiders and a pot meal add (estimate, for the log)

local function withSource(list,src)
    local t={}
    for _,v in ipairs(list or {}) do t[#t+1]=v end
    t[#t+1]=src
    return t
end

local function with(st,patch)
    local t={}
    for k,v in pairs(st) do t[k]=v end
    for k,v in pairs(patch) do t[k]=v end
    return t
end

-- Days until winter starts, 0 in winter, nil if it is more than a season off.
function Inv.WinterIn(st)
    if st.season=="winter" then return 0 end
    if st.season=="autumn" then return st.seasonLeft or 0 end
end

local function gain(st,patch,key)
    local before=Ledger.Project(st,true)[key]
    local after=Ledger.Project(with(st,patch),true)[key]
    if not before then return nil end
    return after and after-before or "fixed"
end

-- The agenda for today: {pantry=hunger points, targets={prefab=n},
-- craft={heatrock=true}, goals={items to own, in order},
-- items={{id=,account=,due=,gain=},...}}.
function Inv.Agenda(st,f,ctx)
    ctx=ctx or {}
    local a={targets={},craft={},items={},goals={}}
    local early=f and (f.early or f.forecast) or {}
    local function near(key)
        local d=early[key]
        return d~=nil and d-st.day<=Inv.ALERT_WITHIN,d
    end
    local winterIn=Inv.WinterIn(st)
    local winterNear=winterIn~=nil and winterIn<=Inv.ALERT_WITHIN

    -- Pantry: food stocked ahead of hunger, more before a shortage or winter.
    local foodNear,foodDay=near("food")
    local days=(foodNear or winterNear) and Inv.PANTRY_ALERT_DAYS or Inv.PANTRY_DAYS
    a.pantry=(st.hungerPerDay or 0)*days
    a.foodAlert=foodNear or false
    local food={}
    for _,lot in ipairs(st.food or {}) do food[#food+1]=lot end
    food[#food+1]={hunger=a.pantry,days=Inv.PANTRY_KEEP}
    a.items[#a.items+1]={id="pantry",account="food",due=foodDay,days=days,gain=gain(st,{food=food},"food")}

    -- Meat: when the wild cannot feed her (forage below her burn) or food
    -- runs short soon, hunt lone spiders for monster meat; the crock pot
    -- turns one with three fillers into meatballs (wicker_spider_hunt).
    local forage=0
    for _,src in ipairs(st.sources or {}) do if src.name=="forage" then forage=forage+(src.perDay or 0) end end
    -- Reserve no speculative recipe here. A silk target lets existing
    -- gathering and hunting collect useful drops before the hat is possible.
    local sanityNear,sanityDay=near("sanity")
    local hat=ctx.hat
    local silk=hat and not hat.owned and (sanityNear or st.sanity and st.sanityMax
        and st.sanity<st.sanityMax*.7) and hat.silk or 0
    if silk>0 then
        a.targets.silk=silk
        a.items[#a.items+1]={id="tophat",account="sanity",due=sanityDay}
    end
    local foodHunt=foodNear or forage<(st.hungerPerDay or 0)
    if foodHunt or silk>0 and (hat.stock or 0)<silk then
        a.hunt=true
        if foodHunt then a.targets.monstermeat=Inv.MEAT_TARGET end
        -- A spear and a log suit, gathered for and claimed (robot/craft_goal).
        a.goals[#a.goals+1]="spear"
        a.goals[#a.goals+1]="armorwood"
        if foodHunt then a.items[#a.items+1]={id="hunt",account="food",due=foodDay,
            gain=gain(st,{sources=withSource(st.sources,{name="hunt",perDay=Inv.HUNT_PER_DAY,keepDays=Inv.PANTRY_KEEP})},"food")} end
    end

    -- Fuel: several nights of fire before a near shortage or winter.
    local fuelNear,fuelDay=near("fuel")
    if (fuelNear or winterNear) and ctx.logFuel and ctx.logFuel>0 then
        local season=winterNear and "winter" or st.season
        local want=Ledger.FirePerNight(st,season)*Inv.FUEL_NIGHTS
        local logs=math.min(Inv.LOG_CAP,math.ceil(math.max(0,want-(st.fuel or 0))/ctx.logFuel))
        if logs>0 then
            a.targets.log=math.max(a.targets.log or 0,logs)
            a.items[#a.items+1]={id="fuel",account="fuel",due=fuelDay or st.day+(winterIn or 0),logs=logs,
                gain=gain(st,{fuel=(st.fuel or 0)+logs*ctx.logFuel},"fuel")}
        end
    end

    -- Cold: a thermal stone before winter, when the home can make one.
    if winterNear and not st.coldReady and ctx.heatrockTech then
        for k,n in pairs(Inv.HEATROCK) do a.targets[k]=n end
        a.craft.heatrock=true
        a.goals[#a.goals+1]="heatrock"
        a.items[#a.items+1]={id="heatrock",account="cold",due=st.day+winterIn,
            gain=gain(st,{coldReady=true},"cold")}
    end
    return a
end

function Inv.Describe(a)
    local out={}
    for _,it in ipairs(a.items) do
        local g=it.gain
        out[#out+1]=string.format("%s(due %s gain %s)",it.id,it.due and tostring(math.floor(it.due)) or "-",
            g==nil and "-" or g=="fixed" and "fixed" or string.format("%+d",g))
    end
    return table.concat(out," ")
end

return Inv
