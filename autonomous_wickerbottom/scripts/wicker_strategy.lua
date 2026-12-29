-- Strategy S1 (docs/design/STRATEGY_PLANNER.md): once a day at dawn, read
-- the world into the ledger (robot/ledger), project it forward and log one
-- STRATEGY line. Observation only: nothing here changes what she does.
-- Calibration lives in the atlas map (map.ledger) so it survives saves.
local Ledger=require("robot/ledger")
local Strategy={}
Strategy.VERSION=3

-- Vanilla default clock segments per season (components/seasons.lua).
Strategy.SEGS={autumn={day=8,dusk=6,night=2},winter={day=5,dusk=5,night=6},
    spring={day=5,dusk=8,night=3},summer={day=11,dusk=1,night=4}}
-- Assumptions until calibrated, named so the log can say what is guessed.
Strategy.FORAGE_SEASONS={winter=.3}       -- wild food left in winter
Strategy.FARM_PER_PLANT_DAYS=4            -- a farm crop gives one product in about this many days
Strategy.FARM_SEASONS={winter=.3}
Strategy.READY_INSULATION=60              -- earmuffs and up
-- Priors for the first days, before her own days say otherwise. Trial
-- 2026-12-17 measured about 72 hunger a day from the wild in autumn (hunger
-- at dawn over 15 days) and a few logs and grass tufts a day of fuel; one
-- observed day moves these by 30%.
Strategy.FORAGE_PRIOR=70
Strategy.FUEL_PRIOR=300
Strategy.SHORT_DARK_SHARE=.5
Strategy.SANITY_RECOVER_AT=.55            -- wicker_sanity starts recovering below this
Strategy.HOME_REACH=40                    -- garden reach (wicker_garden.Reach)

local BERRIES={berrybush=1,berrybush2=1,berrybush_juicy=3}

local Invest=require("robot/investment")
local function map() return require("robot/atlas").Local(TheWorld) end
local function owner() return TheWorld and TheWorld.components and TheWorld.components.wicker_survivor end

local function describeTargets(t)
    local out={}
    for k,n in pairs(t or {}) do out[#out+1]=k.."="..n end
    table.sort(out)
    return #out>0 and table.concat(out,",") or "-"
end

-- Compare the station with the actual player's native science bonus.
-- Knowledge.Plan still verifies the live recipe and actual accessibility.
local function heatrockTech(h,home)
    local b=h.actor.components.builder
    if b and b.KnowsRecipe and b:KnowsRecipe("heatrock") then return true end
    if not TheSim or not home then return false end
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,20,{"prototyper"},{"INLIMBO","burnt"})) do
        local trees=v.components.prototyper and v.components.prototyper.trees
        if trees and (trees.SCIENCE or 0)>0 and (trees.SCIENCE or 0)+(b and b.science_bonus or 0)>=2 then return true end
    end
    return false
end
local function sanityGear(h)
    if not GetValidRecipe or not h.held or not h.counts or not h.reserved then return end
    -- In winter the warm hat keeps the head, so the silk goes to the vest.
    local n=h:counts()
    local name=TheWorld.state.iswinter and (n.houndstooth or 0)-h:reserved("houndstooth")>=8 and "sweatervest" or "tophat"
    local r=GetValidRecipe(name)
    if not r or require("wicker_craft_permission").Blocked(h,r) then return end
    for _,ing in ipairs(r.ingredients or {}) do
        if ing.type=="silk" then
            local counts=h:counts()
            local b=h.actor.components.builder
            return {name=name,silk=RoundBiasedUp(ing.amount*(b and b.ingredientmod or 1)),
                stock=math.max(0,(counts.silk or 0)-h:reserved("silk")),
                owned=h:held(name)~=nil or (counts[name] or 0)>h:reserved(name)}
        end
    end
end

local function cycles() return TheWorld.state.cycles or 0 end

local function stockHunger(h,actor)
    local Policy=require("wicker_food_policy")
    local Perish=require("wicker_perish")
    local food,total={},0
    local Knowledge=require("wicker_knowledge")
    local mining=ACTIONS and ACTIONS.MINE and Knowledge.FindTool
        -- The trial observer asks with stock and nothing else of a house.
        and (not h.available or Knowledge.FindTool(h,ACTIONS.MINE) or Knowledge.Plan(h,"pickaxe"))
    h:eachStock(function(item)
        local e=item.components.edible
        -- Whole stone fruit never spoils and two in three hold a small meal.
        if item.prefab=="rock_avocado_fruit" and mining then
            local n=item.components.stackable and item.components.stackable:StackSize() or 1
            local hunger=n*TUNING.CALORIES_SMALL*TUNING.ROCK_FRUIT_LOOT.RIPE_CHANCE
            food[#food+1]={hunger=hunger,days=99}
            total=total+hunger
        elseif e and e.foodtype~=(FOODTYPE and FOODTYPE.SEEDS or "SEEDS") and Policy.SafeFood(actor,item) then
            local n=item.components.stackable and item.components.stackable:StackSize() or 1
            local hunger=e:GetHunger(actor)*n
            if hunger>0 then
                local p=item.components.perishable
                local days=99
                if p and p.perishremainingtime then
                    local owner=item.components.inventoryitem and item.components.inventoryitem.owner
                    local rate=math.max(.05,Perish.PerishRate(actor,item,owner) or 1)
                    days=p.perishremainingtime/rate/TUNING.TOTAL_DAY_TIME
                end
                food[#food+1]={hunger=hunger,days=days}
                total=total+hunger
            end
        end
    end)
    return food,total
end

local function owned(h,actor,visit)
    h:eachStock(visit)
    for _,item in pairs(actor.components.inventory.equipslots or {}) do visit(item) end
end

local function fuelAndGear(h,actor)
    local fuel,cold,heat=0,false,false
    owned(h,actor,function(item)
        local f=item.components.fuel
        if f and require("wicker_camp_stock").HEARTH[item.prefab] and (f.fueltype==FUELTYPE.BURNABLE or f.fueltype=="BURNABLE") then
            local n=item.components.stackable and item.components.stackable:StackSize() or 1
            fuel=fuel+(f.fuelvalue or 0)*n
        end
        local ins=item.components.insulator
        if ins and ins:GetInsulation()>=Strategy.READY_INSULATION then
            -- One winter hat still loses a degree every five seconds. Counted as
            -- ready for winter, it kept her from ever making a thermal stone (E05).
            if not ins:IsType(SEASONS.WINTER) then heat=true
            elseif ins:GetInsulation()>=TUNING.INSULATION_LARGE then cold=true end
        end
        if item.prefab=="heatrock" then cold,heat=true,true end
    end)
    return fuel,cold,heat
end

-- Food the home itself grows each day: transplanted berry bushes kept
-- fertile, and farm crops.
local function homeSources(home)
    local berries,crops=0,0
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Strategy.HOME_REACH,nil,{"INLIMBO","burnt"})) do
        local p=v.components.pickable
        -- Only bushes she planted count: wild plants near home are not hers.
        if BERRIES[v.prefab] and p and p.transplanted then
            local regrow=(v.prefab=="berrybush_juicy" and TUNING.BERRY_JUICY_REGROW_TIME or TUNING.BERRY_REGROW_TIME)
            berries=berries+BERRIES[v.prefab]*TUNING.CALORIES_TINY/(regrow/TUNING.TOTAL_DAY_TIME)
        elseif v:HasTag("farm_plant") then
            crops=crops+1
        end
    end
    local rows={}
    if berries>0 then rows[#rows+1]={name="home_berries",perDay=berries,keepDays=6,seasons={winter=0}} end
    if crops>0 then
        rows[#rows+1]={name="home_crops",perDay=crops*TUNING.CALORIES_SMALL/Strategy.FARM_PER_PLANT_DAYS,
            keepDays=6,seasons=Strategy.FARM_SEASONS}
    end
    return rows
end

-- Bushes a growth book could ripen, wild ones by the camp included.
local function bushes(h,home)
    local r=GetValidRecipe and GetValidRecipe("book_horticulture")
    local b=h.actor.components.builder
    if not r or not b or r.builder_tag and not h.actor:HasTag(r.builder_tag) then return 0 end
    local n=0
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Strategy.HOME_REACH,{"pickable"},{"INLIMBO","burnt","barren"})) do
        if BERRIES[v.prefab] then n=n+1 end
    end
    return n+#TheSim:FindEntities(home.x,0,home.z,Strategy.HOME_REACH,{"bush"},{"INLIMBO","burnt","barren","pickable"})
end

local function lengths()
    local s=TheWorld.state
    return {autumn=s.autumnlength or TUNING.AUTUMN_LENGTH,winter=s.winterlength or TUNING.WINTER_LENGTH,
        spring=s.springlength or TUNING.SPRING_LENGTH,summer=s.summerlength or TUNING.SUMMER_LENGTH}
end

function Strategy.Read(h,home)
    local actor=h.actor
    local food,stock=stockHunger(h,actor)
    local fuel,cold,heat=fuelAndGear(h,actor)
    local held=h.counts and h:counts()
    local basics=held and {log=held.log,cutgrass=held.cutgrass,twigs=held.twigs,flint=held.flint}
    local hunger,sanity=actor.components.hunger,actor.components.sanity
    local rate=hunger.hungerrate*(hunger.burnrate or 1)*hunger.burnratemodifiers:Get()
    return {day=cycles()+1,season=TheWorld.state.season,seasonLeft=TheWorld.state.remainingdaysinseason or 0,
        lengths=lengths(),segs=Strategy.SEGS,segTime=TUNING.SEG_TIME,
        hungerPerDay=rate*TUNING.TOTAL_DAY_TIME,stomach=hunger.current,stomachMax=hunger.max,
        sanity=sanity.current,sanityMax=sanity.max,sanityLow=.15,
        food=food,fuel=fuel,basics=basics,fireShare=.5,sanityNight=TUNING.SANITY_NIGHT_LIGHT,
        coldReady=cold,heatReady=heat,sources=homeSources(home)},stock
end

local function state()
    local m=map()
    if not m then return end
    if type(m.ledger)~="table" or m.ledger.version~=Strategy.VERSION then
        m.ledger={version=Strategy.VERSION,n=0,forage=Strategy.FORAGE_PRIOR,fuelIn=Strategy.FUEL_PRIOR}
    end
    if not m.ledger.includesDusk then
        -- Previous residuals already contained dusk. Preserve the
        -- independent food and fuel estimates on existing worlds.
        m.ledger.sanityResidual,m.ledger.sanityResidualLow,m.ledger.nLow=nil,nil,nil
        m.ledger.includesDusk=true
    end
    return m.ledger
end

-- Blend yesterday-to-today observations into the calibrated rates.
local function calibrate(cal,st,stock)
    local last=cal.last
    if last and st.day==last.day+1 then
        local home=0
        for _,src in ipairs(st.sources) do
            local f=src.seasons and src.seasons[last.season]
            home=home+src.perDay*(f==nil and 1 or f)
        end
        -- Food she brought in from the wild: what she has now, plus what she
        -- burned, minus what she had and what the home grew.
        local intake=(stock+st.stomach)-(last.stock+last.stomach)+st.hungerPerDay-home
        local f=Strategy.FORAGE_SEASONS[last.season]
        local norm=math.max(0,intake)/((f==nil and 1 or f))
        -- Daily intake is lumpy (one good haul, then a lean day). Track its
        -- spread too, so the log can give a pessimistic date beside the
        -- expected one.
        cal.forageVar=Ledger.Blend(cal.forageVar,(norm-(cal.forage or norm))^2,cal.n)
        cal.forage=Ledger.Blend(cal.forage,norm,1)
        local modelled=Ledger.SanityPerDay({sanityNight=st.sanityNight,segs=st.segs,segTime=st.segTime},last.season)
        -- Two regimes: above the threshold she lets sanity drift; below it
        -- she works on it (wicker_sanity), so each gets its own rate.
        local residual=(st.sanity-last.sanity)-modelled
        if last.sanity<(last.sanityMax or st.sanityMax)*Strategy.SANITY_RECOVER_AT then
            cal.sanityResidualLow=Ledger.Blend(cal.sanityResidualLow,residual,cal.nLow or 0)
            cal.nLow=(cal.nLow or 0)+1
        else
            cal.sanityResidual=Ledger.Blend(cal.sanityResidual,residual,cal.n)
        end
        -- Fuel she brought in: what she has now plus last night's fire,
        -- minus what she had.
        local burned=Ledger.FirePerNight({segs=st.segs,segTime=st.segTime,fireShare=st.fireShare},last.season)
        local fuelIn=math.max(0,st.fuel-(last.fuel or 0)+burned)
        cal.fuelVar=Ledger.Blend(cal.fuelVar,(fuelIn-(cal.fuelIn or fuelIn))^2,cal.n)
        cal.fuelIn=Ledger.Blend(cal.fuelIn,fuelIn,1)
        cal.n=(cal.n or 0)+1
    end
    cal.last={day=st.day,season=st.season,stock=stock,stomach=st.stomach,sanity=st.sanity,sanityMax=st.sanityMax,fuel=st.fuel}
end

-- The agenda in force: the core's own (h.strategyBase), with whatever an
-- installed adviser bridge lays on top (wicker_agent sets Strategy.Overlay;
-- robot/advice only ever adds). The base is kept apart, so advice that
-- lapses or is withdrawn leaves nothing behind.
function Strategy.Compose(h)
    local base=h and h.strategyBase
    if not base then return nil end
    local agenda=Strategy.Overlay and Strategy.Overlay(base,{hungerPerDay=h.strategyBurn}) or base
    h.strategyAgenda=agenda
    h.pantryMemo=nil
    local o=owner()
    if o then o.strategyTargets=agenda.targets end
    if agenda~=base then
        print(string.format("[Wickerbot] ADVISED | %s | pantry=%.0f targets=%s",
            Invest.Describe(agenda),agenda.pantry or 0,describeTargets(agenda.targets)))
    end
    return agenda
end

-- Called from robot/observation. Runs at most once per game day, at dawn
-- (or on the first observation after a load).
function Strategy.Observe(h,s)
    local home=s.home
    if not home or not h.actor or not h.eachStock or not TheWorld.state or not TheWorld.components
        or (TheWorld.HasTag and TheWorld:HasTag("cave")) then return end
    local cal=state()
    if not cal then return end
    local today=cycles()+1
    if cal.last and cal.last.day==today then return h.strategyForecast end
    if cal.last and not TheWorld.state.isday then return h.strategyForecast end
    local st,stock=Strategy.Read(h,home)
    calibrate(cal,st,stock)
    if cal.forage then
        st.sources[#st.sources+1]={name="forage",perDay=cal.forage,keepDays=3,seasons=Strategy.FORAGE_SEASONS}
    end
    st.sanityResidual=cal.sanityResidual or 0
    st.sanityRecoverAt=Strategy.SANITY_RECOVER_AT
    st.sanityResidualLow=cal.sanityResidualLow
    st.fuelPerDay=cal.fuelIn
    st.darkSanity=TUNING.SANITY_NIGHT_DARK
    st.shortDarkShare=Strategy.SHORT_DARK_SHARE
    local f=Ledger.Forecast(st)
    -- Pessimistic: wild food and fuel one spread below their means.
    local forageSd=math.sqrt(cal.forageVar or 0)
    local fuelSd=math.sqrt(cal.fuelVar or 0)
    for _,src in ipairs(st.sources) do
        if src.name=="forage" then src.perDay=math.max(0,src.perDay-forageSd) end
    end
    st.fuelPerDay=math.max(0,(st.fuelPerDay or 0)-fuelSd)
    f.early=Ledger.Project(st,true)
    h.strategyForecast=f
    -- S2: today's investments, against the pessimistic projection.
    local tech=heatrockTech(h,home)
    local cooling,materials
    if tech and (st.season=="spring" or st.season=="summer") and h.counts and h.reserved then
        materials=h:counts()
        cooling=require("wicker_summer").StoneGap(h,materials,nil,true)
    end
    h.strategyBase=Invest.Agenda(st,f,{logFuel=TUNING.MED_FUEL,heatrockTech=tech,cooling=cooling,heatrocks=materials and materials.heatrock,
        hat=sanityGear(h),rain=require("wicker_rain_kit").State(h),bushes=bushes(h,home)})
    h.strategyBurn=st.hungerPerDay
    h.strategyFuel=st.fuel
    local agenda=Strategy.Compose(h)
    print(string.format("[Wickerbot] AGENDA day %d | %s | pantry=%.0f targets=%s",
        st.day,Invest.Describe(agenda),agenda.pantry or 0,describeTargets(agenda.targets)))
    print(string.format("[Wickerbot] STRATEGY day %d %s(%d left) | buffer %s | forecast %s | early %s | forage=%.0f±%.0f/d fuelIn=%.0f±%.0fs/d sanity=%+.1f/d food=%.0f fuel=%.0fs n=%d",
        st.day,tostring(st.season),st.seasonLeft,Ledger.Describe(f.buffer),Ledger.Describe(f.forecast),
        Ledger.Describe(f.early),cal.forage or 0,forageSd,cal.fuelIn or 0,fuelSd,Ledger.SanityPerDay(st,st.season),stock,st.fuel,cal.n or 0))
    return f
end

-- Stock target raise (wicker_stock): today's agenda materials.
function Strategy.Target(prefab)
    local o=owner()
    local t=o and o.strategyTargets
    return t and t[prefab] or nil
end

-- A forecast alone never authorizes attacking wildlife.
function Strategy.WantsHunt(h)
    local a=h and h.strategyAgenda
    if not (a and a.hunt) then return false end
    local o=owner()
    local site=o and o.atlas and o.atlas.settle
    return not (site and site.stage=="scout") and Strategy.Stocking(h)
end

-- Silk and pigskin for an umbrella and its sewing kit, however full the pantry is.
function Strategy.WantsRain(h)
    local a=h and h.strategyAgenda
    if not (a and a.rain and h.counts) then return false end
    local o=owner()
    local site=o and o.atlas and o.atlas.settle
    if site and site.stage=="scout" then return false end
    local needs=require("wicker_rain_kit").State(h).needs
    for _,name in ipairs({"silk","pigskin"}) do
        if (h:counts()[name] or 0)-h:reserved(name)<(needs[name] or 0) then return true end
    end
    return false
end

-- The agenda wants a thermal stone made.
function Strategy.WantsCraft(h,name)
    local a=h and h.strategyAgenda
    return a and a.craft and a.craft[name] or false
end

Strategy.PANTRY_MEMO=15
-- The pantry holds less than the agenda's level: foraging may stock up while
-- she is not hungry. The stock count is read at most every PANTRY_MEMO seconds.
function Strategy.Stocking(h)
    local a=h and h.strategyAgenda
    if not a or not a.pantry or a.pantry<=0 or not h.eachStock then return false end
    local now=GetTime()
    local m=h.pantryMemo
    if not m or now-m.at>Strategy.PANTRY_MEMO then
        local _,total=stockHunger(h,h.actor)
        m={at=now,total=total}
        h.pantryMemo=m
    end
    -- Once the travel ration is covered, only take food already in view
    -- and only with the coming night covered by actual portable light.
    local survivor=owner()
    local site=survivor and survivor.atlas and survivor.atlas.settle
    if m.total>=a.pantry then return false end
    if site and site.stage=="scout" and m.total>=require("wicker_foraging").TravelTarget(h.actor) then
        local budget=require("wicker_light_budget")
        local _,night=budget.NightWindow(h.actor)
        return (budget.LightSupply(h.actor) or math.huge)>=night,true
    end
    return true
end

return Strategy
