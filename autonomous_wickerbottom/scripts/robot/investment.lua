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
Inv.PANTRY_DAYS=3         -- safe reserves after replacing hunger already spent
Inv.WINTER_PANTRY=12      -- days put by before winter, when next to nothing grows
Inv.PANTRY_KEEP=6         -- days the stocked food is assumed to keep (for the log)
Inv.FUEL_NIGHTS=3         -- nights of fire stocked before a near shortage or winter
Inv.LOG_CAP=30
-- A grass suit, torches and a few nights of small fuel.
Inv.KINDLING={cutgrass=40,twigs=20}
-- Without a thermal stone the fire burns day and night for all the winter
-- left, and rain and topping up take half as much again: 330 pieces of twigs,
-- grass and cones lasted seven days (E05).
Inv.BARE_WASTE,Inv.BARE_CAP=1.5,60
-- A log suit and two campfires. 680 twigs and grass covered the pit, and with
-- not one log she had neither when a Deerclops kept her from it all day (E05).
-- Nor may the stores run down over the year: at twelve she went from 95 to 2
-- in forty-five days, ninety trees standing about the home (SV1).
Inv.BARE_LOGS=40
-- What a torch, a campfire, a log suit and an axe are made of. Burn time alone
-- cannot stand for them: nineteen lumps of Glommer's goop read as twenty days
-- of fire while the last twig, tuft, log and flint went, and nothing asked for
-- more. She had no torch to make when the pit died (winter, day 314).
Inv.BASICS={log=Inv.BARE_LOGS,cutgrass=Inv.KINDLING.cutgrass,twigs=Inv.KINDLING.twigs,flint=4}
-- Winter days last 150 s: started a week ahead, the wood was still standing
-- when the Deerclops came on the third of them (E05).
Inv.BARE_AHEAD=14
function Inv.BareDays(st)
    local whole=st.lengths and st.lengths.winter or 15
    return (st.season=="winter" and math.min(whole,st.seasonLeft or whole) or whole)*Inv.BARE_WASTE
end
-- Seeds come in one every four or five days. Started at the food alarm, the book
-- was one dropping or three seeds short until she starved in November (SV1).
Inv.LEAN_DAYS=25
Inv.BOOK_BUSHES=8         -- berry bushes at home that make a growth book worth it
Inv.HEATROCK={rocks=10,flint=3}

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

    -- A meal moves food from stores to the stomach. Budget it once, so
    -- eating cannot silently consume the three-day reserve.
    local foodNear,foodDay=near("food")
    local refill=st.stomachMax and math.max(0,st.stomachMax-st.stomach) or 0
    -- With three days as the goal all year she watched 1200 hunger run down
    -- through autumn and entered winter with nothing (E05, spring).
    local days=Inv.PANTRY_DAYS
    if st.season=="autumn" then days=Inv.WINTER_PANTRY
    elseif st.season=="winter" then days=math.max(days,math.min(Inv.WINTER_PANTRY,st.seasonLeft or 0)) end
    local safe=(st.hungerPerDay or 0)*Inv.PANTRY_DAYS+refill
    a.pantry=(st.hungerPerDay or 0)*days+refill
    local food,total={},0
    for _,lot in ipairs(st.food or {}) do
        food[#food+1]=lot
        total=total+lot.hunger
    end
    a.foodAlert=total<a.pantry
    a.lean=total<(st.hungerPerDay or 0)*Inv.LEAN_DAYS
    if a.foodAlert then
        food[#food+1]={hunger=a.pantry-total,days=Inv.PANTRY_KEEP}
        a.items[#a.items+1]={id="pantry",account="food",due=foodDay,days=days,gain=gain(st,{food=food},"food")}
    end

    local forage=0
    for _,src in ipairs(st.sources or {}) do if src.name=="forage" then forage=forage+(src.perDay or 0) end end
    -- Reserve no speculative recipe here. A silk target lets existing
    -- gathering and hunting collect useful drops before the hat is possible.
    local sanityNear,sanityDay=near("sanity")
    local hat=ctx.hat
    local silk=hat and not hat.owned and (sanityNear or st.sanity and st.sanityMax
        and st.sanity<st.sanityMax*.7) and hat.silk or 0
    -- Rain cover and the kit that mends it. Their silk is worth a walk to a den;
    -- a hat takes only what is left over (user, 2026-12-26).
    local rain=ctx.rain
    if rain and next(rain.needs or {}) then
        for k,n in pairs(rain.needs) do if k~="log" and k~="twigs" then a.targets[k]=n end end
        a.rain=rain.trip and st.season~="winter" or nil
        a.items[#a.items+1]={id=rain.cover and "sewing_kit" or rain.name,account="cold"}
        if rain.goal then a.goals[#a.goals+1]=rain.goal end
    end
    if silk>0 then
        a.targets.silk=(a.targets.silk or 0)+silk
        a.items[#a.items+1]={id=hat.name or "tophat",account="sanity",due=sanityDay}
    end
    -- Only an actual gap can source a hunt. No calories are credited
    -- until native loot is collected and the food policy accepts it.
    if total<safe and (foodNear or forage<(st.hungerPerDay or 0)) then
        a.hunt=true
        a.goals[#a.goals+1]="spear"
        a.goals[#a.goals+1]="armorwood"
        a.items[#a.items+1]={id="hunt",account="food",due=foodDay}
    end
    -- The bushes give 60 a day against her 75, picked bare. One growth book
    -- ripens ten of them five times over (E05, spring starved by winter).
    if a.lean and ctx.bushes and ctx.bushes>=Inv.BOOK_BUSHES and st.season~="winter" then
        a.goals[#a.goals+1]="book_horticulture"
        a.items[#a.items+1]={id="growth_book",account="food",due=foodDay}
    end

    -- Fuel: several nights of fire before a near shortage or winter.
    local fuelNear,fuelDay=near("fuel")
    local bareSoon=winterIn~=nil and winterIn<=Inv.BARE_AHEAD and not st.coldReady
    if (fuelNear or winterNear or bareSoon) and ctx.logFuel and ctx.logFuel>0 then
        local season=(winterNear or bareSoon) and "winter" or st.season
        local bare=season=="winter" and not st.coldReady
        local want=bare and Ledger.FirePerDay(st,season)*Inv.BareDays(st) or Ledger.FirePerNight(st,season)*Inv.FUEL_NIGHTS
        local logs=math.min(bare and Inv.BARE_CAP or Inv.LOG_CAP,math.ceil(math.max(0,want-(st.fuel or 0))/ctx.logFuel))
        if bare then logs=math.max(logs,Inv.BARE_LOGS) end
        if logs>0 then
            a.targets.log=math.max(a.targets.log or 0,logs)
            -- A winter fire took her 33 tufts and the chests of grass. With no
            -- tree to fell, the plan asked for logs for a month and for grass
            -- never: no lamp, no second suit, dead to a pack in summer (SV1).
            for k,n in pairs(Inv.KINDLING) do a.targets[k]=math.max(a.targets[k] or 0,n) end
            a.items[#a.items+1]={id="fuel",account="fuel",due=fuelDay or st.day+(winterIn or 0),logs=logs,
                gain=gain(st,{fuel=(st.fuel or 0)+logs*ctx.logFuel},"fuel")}
        end
    end

    -- Below half of any of them, back to the full amount. Logs come one tree
    -- at a time and are topped up all along.
    local bare
    for k,n in pairs(Inv.BASICS) do
        if st.basics and (st.basics[k] or 0)<n*(k=="log" and 1 or .5) then a.targets[k]=math.max(a.targets[k] or 0,n);bare=true end
    end
    if bare then a.items[#a.items+1]={id="basics",account="fuel",due=st.day} end

    -- Shade reduces warming, but cannot replace a cold stone in a fight.
    -- Only the summer worker crafts this pair, one native receipt at a time.
    if (st.season=="spring" or st.season=="summer") and ctx.heatrockTech and (ctx.cooling or 0)>0 then
        a.cooling=ctx.cooling
        a.coolingTarget=(ctx.heatrocks or 0)+ctx.cooling
        a.items[#a.items+1]={id="heatrock",account="heat",due=st.day+(st.season=="spring" and st.seasonLeft or 0)}
    elseif winterIn and not st.coldReady and ctx.heatrockTech then
        for k,n in pairs(Inv.HEATROCK) do a.targets[k]=math.max(a.targets[k] or 0,n) end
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
