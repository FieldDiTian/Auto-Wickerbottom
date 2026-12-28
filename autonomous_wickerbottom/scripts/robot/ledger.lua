-- Strategy S1 (docs/design/STRATEGY_PLANNER.md): the day-by-day ledger.
-- Pure. The caller (wicker_strategy) reads the world into a state table;
-- this module projects it forward one day at a time and says how long each
-- account lasts. It decides nothing and changes nothing.
--
-- state = {
--   day, season, seasonLeft,              -- absolute day, current season, days left in it
--   lengths={autumn=20,...}, segs={autumn={day=8,dusk=6,night=2},...}, segTime=30,
--   hungerPerDay, stomach,                -- burn per day, current hunger points
--   sanity, sanityMax, sanityLow,         -- points; sanityLow is the alarm fraction
--   food={{hunger=,days=},...},           -- lots: total hunger points, days until spoiled
--   fuel,                                 -- burnable seconds at hand and at home
--   fireShare,                            -- share of dusk burned besides the night
--   sanityNight,                          -- sanity per second at night beside a fire (<0)
--   sanityResidual,                       -- calibrated extra sanity per day (any sign)
--   sanityRecoverAt, sanityResidualLow,   -- below this fraction she works on her sanity
--                                         -- (wicker_sanity), so the rest of the day differs
--   coldReady, heatReady,                 -- owns insulation/heat or cooling for the season
--   sources={{name=,perDay=,keepDays=,seasons={winter=0,...}},...},
--   fuelPerDay,                           -- burnable seconds she brings in a day (calibrated)
--   darkSanity,                           -- sanity per second at night in the dark (<0)
--   shortDarkShare,                       -- share of a hungry night spent in the dark
-- }
-- Accounts are coupled: a night with no fuel is a night in the dark, and a
-- hungry day sends her out foraging, so part of that night is dark too
-- (trial 2026-12-17: sanity fell 127 -> 57 the day food ran out).
local Ledger={}
Ledger.HORIZON=40
Ledger.ORDER={"autumn","winter","spring","summer"}

local function nextSeason(name)
    for i,v in ipairs(Ledger.ORDER) do
        if v==name then return Ledger.ORDER[i%#Ledger.ORDER+1] end
    end
    return name
end

local function seconds(st,season,phase)
    local segs=st.segs and st.segs[season]
    return (segs and segs[phase] or 0)*(st.segTime or 30)
end

-- Fire seconds one night of this season needs: the night and part of dusk.
function Ledger.FirePerNight(st,season)
    return seconds(st,season,"night")+(st.fireShare or .5)*seconds(st,season,"dusk")
end

-- With no thermal stone she keeps the fire all through a winter day.
function Ledger.FirePerDay(st,season)
    return seconds(st,season,"night")+seconds(st,season,"dusk")+seconds(st,season,"day")
end

-- Native surface sanity drains through dusk as well as the lit night.
-- With low=true the day starts below her recovery threshold.
function Ledger.SanityPerDay(st,season,low)
    local rest=st.sanityResidual or 0
    if low and st.sanityResidualLow~=nil then rest=st.sanityResidualLow end
    return (st.sanityNight or 0)*(seconds(st,season,"night")+seconds(st,season,"dusk"))+rest
end

local function copyLots(food)
    local lots={}
    for _,v in ipairs(food or {}) do
        if (v.hunger or 0)>0 then lots[#lots+1]={hunger=v.hunger,days=v.days or 1} end
    end
    return lots
end

-- Eat `need` points, the soonest-spoiling lots first. Returns what is left unmet.
local function eat(lots,need)
    table.sort(lots,function(a,b) return a.days<b.days end)
    for _,lot in ipairs(lots) do
        if need<=0 then break end
        local take=math.min(lot.hunger,need)
        lot.hunger=lot.hunger-take
        need=need-take
    end
    return need
end

-- Project from st. With produce=false only what is in stock counts (the
-- buffer: how long she lasts if she gathers nothing more).
-- Returns {food=day,fuel=day,sanity=day,cold=day,heat=day} (first day of
-- trouble, nil when beyond the horizon) and the days walked.
function Ledger.Project(st,produce,horizon)
    horizon=horizon or Ledger.HORIZON
    local lots=copyLots(st.food)
    local stomach=st.stomach or 0
    local fuel=st.fuel or 0
    local sanity=st.sanity or 0
    local low=(st.sanityMax or 200)*(st.sanityLow or .15)
    -- seasonLeft counts today (vanilla remainingdaysinseason), so tomorrow
    -- has one day fewer.
    local season,left=st.season,(st.seasonLeft or 1)-1
    local short={}
    for d=1,horizon do
        local day=(st.day or 0)+d
        if left<=0 then
            season=nextSeason(season)
            left=st.lengths and st.lengths[season] or 15
        end
        left=left-1
        if produce then
            for _,src in ipairs(st.sources or {}) do
                local f=src.seasons and src.seasons[season]
                local n=(src.perDay or 0)*(f==nil and 1 or f)
                if n>0 then lots[#lots+1]={hunger=n,days=src.keepDays or 3} end
            end
        end
        -- Spoilage: a lot whose time runs out today is lost.
        local kept={}
        for _,lot in ipairs(lots) do
            lot.days=lot.days-1
            if lot.days>0 and lot.hunger>0 then kept[#kept+1]=lot end
        end
        lots=kept
        -- Eat to cover the day's burn; the stomach takes what food cannot.
        local unmet=eat(lots,st.hungerPerDay or 75)
        stomach=stomach-unmet
        if stomach<=0 and not short.food then short.food=day end
        if produce then fuel=fuel+(st.fuelPerDay or 0) end
        fuel=fuel-Ledger.FirePerNight(st,season)
        local dark=fuel<0
        if dark then
            if not short.fuel then short.fuel=day end
            fuel=0
        end
        local share=dark and 1 or (unmet>0 or stomach<=0) and (st.shortDarkShare or .5) or 0
        local darkLoss=share*((st.darkSanity or st.sanityNight or 0)-(st.sanityNight or 0))*seconds(st,season,"night")
        local recovering=sanity<(st.sanityMax or 200)*(st.sanityRecoverAt or 0)
        sanity=math.min(st.sanityMax or sanity,sanity+Ledger.SanityPerDay(st,season,recovering)+darkLoss)
        if sanity<low and not short.sanity then short.sanity=day end
        if season=="winter" and not st.coldReady and not short.cold then short.cold=day end
        if season=="summer" and not st.heatReady and not short.heat then short.heat=day end
    end
    return short
end

-- Buffers in days from today (stock only), and the forecast with the home's
-- own production. Both measured from st.day.
function Ledger.Forecast(st,horizon)
    local buffer=Ledger.Project(st,false,horizon)
    local forecast=Ledger.Project(st,true,horizon)
    local function rel(t)
        local r={}
        for k,v in pairs(t) do r[k]=v-(st.day or 0) end
        return r
    end
    return {buffer=rel(buffer),forecast=forecast}
end

local KEYS={"food","fuel","sanity","cold","heat"}
Ledger.KEYS=KEYS
-- "food=18 fuel=16 sanity=- cold=21 heat=-"
function Ledger.Describe(t)
    local parts={}
    for _,k in ipairs(KEYS) do parts[#parts+1]=k.."="..(t[k] and tostring(t[k]) or "-") end
    return table.concat(parts," ")
end

-- Calibration: blend a new daily observation into a running estimate.
function Ledger.Blend(old,new,n,rate)
    if old==nil or (n or 0)<1 then return new end
    rate=rate or .3
    return old+(new-old)*rate
end

return Ledger
