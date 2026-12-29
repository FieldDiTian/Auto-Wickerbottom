-- Food-driven hunting. Keep the original task id for saved work. A site
-- survey can fund a look, never an attack or a credit to the food ledger.
local Trip=require("wicker_field_trip")
local Hunt={}
Hunt.SHARE=12
-- One struck within 12 of its den calls the warriors out of it, by night too:
-- the first blow of her first den trip did (SV1). She waits for those that stray.
Hunt.DEN_KEEP=13
Hunt.MIN_HEALTH=.7
Hunt.MIN_DAMAGE=20        -- a spear (34) or better
Hunt.LOOT_RADIUS=16
Hunt.ASSIST=12            -- seconds a chosen spider stays hers
Hunt.NEAR=32              -- spiders around her as well as around home
Hunt.TRIP_RANGE=140       -- dens farther than this from home are left alone
Hunt.LEAVE_AT=.75
Hunt.WAIT=30 -- seconds at a den without a safe target
Hunt.DEN_TRIPS=false
Hunt.TRIP_EVERY=2 -- days from one den trip to the next
Hunt.TORCH=40 -- seconds of light to carry on a walk to a den
Hunt.WATCH=26 -- close enough to a den to see its spiders come out
local function hungry(h,s)
    return s.foodUrgent or h.actor.components.hunger:GetPercent()<require("robot/homeostasis").Hunger.URGENT
end

-- Arrive at dusk. Never occupy the rest of a daylight shift waiting
-- for a spawn. Both the walk and the wait share a deadline.
function Hunt.Window(st,distance,speed,duskIn,food,untilDark,homeDistance,work)
    if not speed or speed<=0 then return false end
    local travel=distance/speed
    if not work and st.isday and (not duskIn or duskIn>travel+3) then return false end
    local budget=math.max(travel,duskIn or 0)+(work or Hunt.WAIT)+(homeDistance or distance)/speed+Hunt.WAIT
    return (not food or food>budget) and (not untilDark or untilDark>budget)
end

-- The agenda requests equipment for a fight, so another serviceable
-- weapon or suit can satisfy it. Use the combat worker's wear calculation.
function Hunt.Supply(h,name,health)
    if name~="spear" and name~="armorwood" then return end
    local Gear=require("wicker_combat_gear")
    local inv=h.actor.components.inventory
    local found,held
    local function check(v,carried)
        local c=v.components
        if held or not c.equippable or not c.inventoryitem or c.inventoryitem.islockedinslot
            or not h:available(v) or c.perishable and c.perishable:IsSpoiled() then return end
        if name=="spear" then
            -- A gathering tool or the crossing oar has an independent
            -- workload. It cannot also guarantee the hunt's attack budget.
            if c.tool or c.oar then return end
            local hp=health or TUNING.SPIDER_HEALTH
            local damage=Gear.PreparationWeapon(h,v,math.min(hp,TUNING.SPIDER_HEALTH),1)
            if damage and hp>TUNING.SPIDER_HEALTH and Gear.WearLeft(h.actor,v)*damage<hp then return end
            if not damage or damage<Hunt.MIN_DAMAGE then return end
        else
            local a=c.armor
            if not a or (a.absorb_percent or 0)<.6 or a:GetPercent()<=.3
                or c.equippable.equipslot~=EQUIPSLOTS.BODY or not Gear.PreparationArmor(h,v,TUNING.SPIDER_DAMAGE) then return end
        end
        if carried or not found and inv:CanAcceptCount(v,1)>0 then found,held=v,carried end
    end
    for _,v in pairs(inv.equipslots or {}) do check(v,true) end
    if not held then h:eachStock(check,true) end
    return found,held
end

local function carried(h,name,health)
    local _,held=Hunt.Supply(h,name,health)
    return held
end

local function prepare(h,name,reason,why,health)
    local item,held=Hunt.Supply(h,name,health)
    if held then return end
    if item then return {kind="fetch",name=name,item=item,health=health,reason="retrieve hunting gear"} end
    -- Without a log in the house she had 400 grass and no suit, 76 times (SV1).
    for _,make in ipairs(name=="armorwood" and {name,"armorgrass"} or {name}) do
        if require("wicker_knowledge").Plan(h,make,false) then
            return {kind="craft",name=name,make=make,health=health,reason=reason}
        end
    end
    return why("no usable hunting gear: "..name)
end

local function alive(v)
    return v and v:IsValid() and v.components.health and not v.components.health:IsDead()
end

local products={tallbird="meat",beefalo="meat",koalefant_summer="meat",koalefant_winter="meat",
    rabbit="smallmeat",spider="monstermeat"}
local tags={"tallbird","beefalo","koalefant","rabbit","spider"}
local omit={"INLIMBO","NOCLICK","FX"}
local function lit()
    local st=TheWorld.state
    return st.isday or st.isdusk
end

-- Re-evaluated by the live attack guard as well as by the observer.
function Hunt.Prey(h,v,swing)
    local product=products[v.prefab]
    if not product or not alive(v) or not h:available(v) or not h:canReceive(product) then return end
    local actor,c=h.actor,v.components
    if not c.combat or c.combat.target and c.combat.target~=actor
        or c.follower and c.follower:GetLeader() or v:HasTag("epic") then return end
    if product=="smallmeat" then
        -- The combat worker excludes harmless creatures. Never chase one.
        local combat=actor.components.combat
        if c.health:IsInvincible() or combat:IsAlly(v) or not combat:CanTarget(v)
            or not require("wicker_combat_gear").CanAttack(combat.GetWeapon and combat:GetWeapon(),v) then return end
        -- SGwilson starts the cooldown on entry. The hit frame still
        -- validates this same buffered attack, not readiness for a new one.
        if swing and actor:GetBufferedAction()==swing and require("wicker_combat_movement").SameSwing(actor,v) then
            if combat:IsValidTarget(v) and actor:GetDistanceSqToInst(v)<=combat:CalcAttackRangeSq(v) then return product end
        elseif combat:CanAttack(v) then return product end
        return
    end
    if not require("wicker_combat").Huntable(actor,v) then return end
    local x,_,z=v.Transform:GetWorldPosition()
    local profile=require("wicker_combat_profiles").Get(v)
    local radius=profile and profile.recruits or Hunt.SHARE
    local kin=profile and profile.kin or v.prefab
    for _,o in ipairs(TheSim:FindEntities(x,0,z,radius,{kin},omit)) do
        if o~=v and alive(o) then return end
    end
    if product=="monstermeat"
        and #TheSim:FindEntities(x,0,z,Hunt.DEN_KEEP*(TheWorld.state.isspring and 1.33 or 1),{"spiderden"})>0 then return end
    return product
end

local function allowed(h,s,processing)
    local Strategy=require("wicker_strategy")
    if not processing and not Strategy.WantsHunt(h) and not Strategy.WantsRain(h) then return false end
    local o=TheWorld.components.wicker_survivor
    return s.home and (processing or lit()) and not (s.danger or s.retreat or s.hounds or s.raid or s.thermalDeadline
        or s.playerOrder or s.moveOrder or s.hearthDeadline or s.follow or s.standby
        or o and (o.playerOrder or o.moveOrder or o.standby or o.follow) or Trip.HoundWarning())
        and not TheWorld:HasTag("cave") and not h.actor:HasTag("playerghost")
        and h.actor.components.health:GetPercentWithPenalty()>=Hunt.MIN_HEALTH
end

local function window(h,s,q,work,live)
    local actor=h.actor
    local p=actor:GetPosition()
    local d,back=p:Dist(q),q:Dist(s.home)
    local speed=actor.components.locomotor:GetRunSpeed()
    local daylight=require("wicker_light_budget").NightWindow()
    local food=require("wicker_food_policy").HungerSeconds(actor)
    if back>Hunt.TRIP_RANGE or not Hunt.Window(TheWorld.state,d,speed,nil,food,daylight,back,work) then return end
    if live and not require("wicker_land_navigation").Leg(actor,p,q,true) then return end
    local seconds=(d+back)/speed+work+Hunt.WAIT
    if require("wicker_climate").Trip(h,s.home,seconds,{point=q}) then return end
    return seconds
end

-- The short search of Trip.Home sees no way out of a walled yard: the one gap
-- in ninety paces of stone lies off the straight line. Out of its reach the
-- long-range route gives the walking length, over a few frames.
local function landTrip(h,s,slot,q,work)
    local safe,what=require("wicker_field_safety").SafePoint(h.actor,q)
    if not safe then return nil,"threat near the point: "..tostring(what) end
    local way=h[slot]
    if not way or way.day~=TheWorld.state.cycles or way.at:Dist(q)>.5 then
        way={day=TheWorld.state.cycles,at=q};h[slot]=way
    end
    local Route=require("wicker_long_route")
    local status=Route.Status(h.actor,way,q,require("wicker_land_navigation").Leg)
    if status~="found" then return nil,status=="searching" and "looking for the way" or "no way by land" end
    local speed=h.actor.components.locomotor:GetRunSpeed()
    local walk=2*(Route.Length(way) or math.huge)/speed+work
    local food=require("wicker_food_policy").HungerSeconds(h.actor)
    if food and food<walk+Hunt.WAIT then return nil,"hunger will not last the trip" end
    local dark=require("wicker_light_budget").NightWindow()
    if dark and dark<walk+Hunt.WAIT then return nil,"not enough daylight" end
    if require("wicker_climate").Trip(h,s.home,walk,{point=q}) then return nil,"the weather" end
    return walk
end

-- Approach the surveyed cell from the safe side. Never walk straight
-- through a hostile nest. Stop once the local scan can check it.
local function surveyTrip(h,s,survey)
    if not survey then return end
    local Ex=require("robot/explored")
    local p=h.actor:GetPosition()
    local best,distance
    h.huntVisits=h.huntVisits or {}
    for k,c in pairs(survey.cells) do
        if (c.tallbird or c.beefalo) and h.huntVisits[k]~=TheWorld.state.cycles then
            local x,z=Ex.Centre(Ex.Unkey(k))
            local q=Vector3(x,0,z)
            local d=p:Dist(q)
            if d<=Hunt.NEAR then
                h.huntVisits[k]=TheWorld.state.cycles
            elseif (not distance or d<distance) and q:Dist(s.home)<=Hunt.TRIP_RANGE then
                local edge=q+(p-q)*(Hunt.SHARE/d)
                if window(h,s,edge,Hunt.WAIT) and Trip.Home(h,s.home,edge,nil,nil,s,Hunt.TRIP_RANGE) then
                    best,distance={kind="trip",point=edge,cell=k,reason="check surveyed prey for food"},d
                end
            end
        end
    end
    return best
end

-- Spiders come out of their dens at dusk. Late in the day, with none near
-- home, she walks to the nearest den she has surveyed (robot/site_survey
-- `spiders`) to be there when they do.
function Hunt.DenTrip(h,s,why)
    why=why or function() end
    local st=TheWorld.state
    local m=require("robot/atlas").Local(TheWorld)
    local survey=m and require("wicker_settle").Survey(m)
    if not survey or not survey.cells then return why("no survey") end
    local Explored=require("robot/explored")
    local p=h.actor:GetPosition()
    local best,bestD
    for k,c in pairs(survey.cells) do
        if (c.spiders or 0)>=1 then
            local cx,cz=Explored.Centre(Explored.Unkey(k))
            local q=Vector3(cx,0,cz)
            local home=q:Dist(s.home)
            local d=p:Dist(q)
            if home<=Hunt.TRIP_RANGE and (not bestD or d<bestD) then best,bestD=q,d end
        end
    end
    if not best then
        h.denScout={world=TheWorld,home=s.home,expires=GetTime()+20,range=Hunt.TRIP_RANGE}
        return why("no spider den known within range")
    end
    h.denScout=nil
    -- At dusk they sit within two paces of the den, and one struck there calls
    -- the warriors. Fifteen evenings at its edge brought in no silk (SV1).
    if not Hunt.DEN_TRIPS and bestD>Hunt.WATCH then return why("den trips bring in no silk") end
    -- One evening in two is hers for the house.
    local out=h.denTripDay
    if out and out~=st.cycles and st.cycles-out<Hunt.TRIP_EVERY then return why("she was at the den last evening") end
    local ready=(require("wicker_light_budget").LightSupply(h.actor) or math.huge)>=Hunt.TORCH
    if not ready and st.isday and (st.timeinphase or 0)>=.5 and bestD>Hunt.WATCH and require("wicker_knowledge").Plan(h,"torch",false) then
        return {kind="craft",name="torch",make="torch",reason="make a torch for the walk to the den"}
    end
    if not (st.isday and (st.timeinphase or 0)>=Hunt.LEAVE_AT or st.isdusk and (st.timeinphase or 0)<.4) then
        return why("no spider in view; den trips are for late day ("..tostring(st.phase)..")")
    end
    if hungry(h,s) or s.hearthDeadline then return why("food or light needed before a den trip") end
    if h.denWaitDay==st.cycles and h.denWaitUntil and GetTime()>=h.denWaitUntil then
        return why("no safe spider during the wait window")
    end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local duskIn=st.isday and clock and clock:GetTimeUntilPhase("dusk") or nil
    if not Hunt.Window(st,bestD,s.speed,duskIn,s.foodSeconds,s.untilDark,best:Dist(s.home)) then return why("outside den travel window") end
    if bestD<=Hunt.WATCH then return {kind="wait",reason="wait at the den for its spiders"} end
    -- To its edge, not onto it: a den is hostile ground, so the walk to its
    -- middle was refused every dusk for forty days without a word, and she never
    -- had the two silk that would have mended her hat (SV1).
    local refused
    -- It is dusk when she gets there: a torch goes along.
    if not ready then return why("no light for the den trip") end
    local away=s.home-best
    for _,off in ipairs({17,20,24}) do
        local edge=best+away*(off/math.max(off,best:Dist(s.home)))
        local ok,no=landTrip(h,s,"denWay",edge,Hunt.WAIT)
        if ok then return {kind="trip",point=edge,land=true,reason="walk to a spider den for dusk"} end
        refused=(no or "trip refused")..string.format(" at %.0f,%.0f",edge.x,edge.z)
        if not tostring(no):find("^threat") then break end
    end
    return why("no trip to the den: "..tostring(refused))
end

-- Silk and pigskin lie where spiders and pigs fell. One heap 108 from home
-- would have made the umbrella that spring (SV1).
Hunt.LOOSE_RANGE,Hunt.LOOSE_EVERY=120,10
local loose={silk=true,pigskin=true}
local function looseTrip(h,s,why)
    local w=TheWorld.state
    if not require("wicker_strategy").WantsRain(h) or not w.isday or w.israining or GetTime()<(h.looseLook or 0) then return end
    h.looseLook=GetTime()+Hunt.LOOSE_EVERY
    local counts,needs=h:counts(),require("wicker_rain_kit").State(h).needs
    local best,distance
    for _,v in ipairs(TheSim:FindEntities(s.home.x,0,s.home.z,Hunt.LOOSE_RANGE,{"_inventoryitem"},omit)) do
        local ii=v.components.inventoryitem
        if loose[v.prefab] and (needs[v.prefab] or 0)>(counts[v.prefab] or 0)-h:reserved(v.prefab)
            and not ii.owner and ii.canbepickedup and h:available(v) and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
            local q=v:GetPosition()
            local d=h.actor:GetPosition():Dist(q)
            if not distance or d<distance then
                local open=window(h,s,q,4)
                local ok,no
                if open then ok,no=Trip.Home(h,s.home,q,v.prefab,nil,s,Hunt.TRIP_RANGE) end
                local land=no=="no clear way there and back"
                if land then ok,no=landTrip(h,s,"looseWay",q,4) end
                if ok then best,distance={kind="pickup",entity=v,item=v.prefab,land=land,errand=true,reason="fetch "..v.prefab.." for rain cover"},d
                elseif why then why("loose "..v.prefab.." left: "..tostring(open and (no or "trip refused") or "outside travel window")) end
            end
        end
    end
    h.looseHeap=best
    return best
end

local function kitchen(s)
    return s.potAccess and s.potAccess~=""
end

local function drops(v,product)
    local l=v.components.lootdropper
    local n=0
    for _,name in ipairs(l and l.loot or {}) do if name==product then n=n+1 end end
    for _,entry in ipairs(l and LootTables and LootTables[l.chanceloottable] or {}) do
        if entry[1]==product then n=n+entry[2] end
    end
    for _,entry in ipairs(l and l.randomloot or {}) do
        if entry.prefab==product and l.totalrandomweight then n=n+entry.weight/l.totalrandomweight end
    end
    return n
end

local function observe(h,s,why)
    local survey
    if s.home and TheWorld.HasTag and not TheWorld:HasTag("cave") and h.actor and TheSim then
        local Settle=require("wicker_settle")
        local m=require("robot/atlas").Local(TheWorld)
        survey=m and Settle.Survey(m)
        if survey then Settle.Look(h,nil,m) end
    end
    -- Processing a carried catch uses an existing safe fire even at night.
    -- This branch never authorizes an outing or combat.
    if s.counts and (s.counts.meat or s.counts.smallmeat) and allowed(h,s,true) then
        local plan=require("wicker_roasting").Reserve(h)
        if plan then return plan end
    end
    if not allowed(h,s) then return end
    local actor=h.actor
    local x,_,z=actor.Transform:GetWorldPosition()
    local counts=s.counts or {}
    local targets=h.strategyAgenda.targets or {}
    local silk=targets.silk and targets.silk>(counts.silk or 0)-h:reserved("silk")
    local food=require("wicker_strategy").WantsHunt(h)
    local pot=kitchen(s)
    -- The scrap of meat at her feet can wait; the last minute of the day cannot.
    local den=silk and not hungry(h,s) and Hunt.DenTrip(h,s,why) or nil
    for _,v in ipairs(den and {} or TheSim:FindEntities(x,0,z,Hunt.LOOT_RADIUS,{"_inventoryitem"},omit)) do
        local item=v.prefab
        if (item=="meat" or item=="smallmeat" or item=="monstermeat" or silk and item=="silk")
            and not v.components.inventoryitem.owner and h:available(v)
            and actor.components.inventory:CanAcceptCount(v,1)>0
            and Trip.Home(h,s.home,v:GetPosition(),item,nil,s,Hunt.TRIP_RANGE) then
            return {kind="pickup",entity=v,item=item,reason="pick up "..item}
        end
    end
    if hungry(h,s) then return why("eat before hunting") end
    local heap=looseTrip(h,s,why)
    if not heap and h.looseHeap and GetTime()<(h.looseLook or 0) then heap=h.looseHeap end
    if heap and heap.entity:IsValid() and not heap.entity.components.inventoryitem.owner then return heap end
    local best,score
    for _,v in ipairs(TheSim:FindEntities(x,0,z,Hunt.NEAR,nil,omit,tags)) do
        local product=Hunt.Prey(h,v)
        if product and (food or product=="monstermeat") and (product~="monstermeat" or pot or silk) then
            local hits=math.ceil(v.components.health.currenthealth/Hunt.MIN_DAMAGE)
            local work=hits*math.max(actor.components.combat.min_attack_period,v.components.combat.min_attack_period)
            local seconds=window(h,s,v:GetPosition(),work,true)
            local gain=drops(v,product)
            if seconds and gain>0 then
                local rate=gain/seconds
                if not score or rate>score then
                    best,score={kind="hunt",entity=v,item=product,work=work,reason="hunt for food: "..v.prefab},rate
                end
            end
        end
    end
    if best and best.item=="smallmeat" then return best end
    local plan=best or den or food and surveyTrip(h,s,survey) or pot and not silk and Hunt.DenTrip(h,s,why)
    if not plan then return end
    local health=best and best.entity.components.health.currenthealth
    if not carried(h,"spear",health) then plan=prepare(h,"spear","make a hunting weapon",why,health)
    elseif not carried(h,"armorwood") then plan=prepare(h,"armorwood","make armor before hunting",why) end
    -- The way to a den opens for the last minute of the day, and at the rank of
    -- a rabbit it lost to the hoe every time (SV1).
    if plan and silk and (not best or best.item=="monstermeat") then plan.silk=true end
    return plan
end

-- Twelve hounds of old waves stood for weeks among her trees, thirty of the
-- thirty-six within their sight. Without a log for a fire she fought the
-- Deerclops down to 4 degrees and froze (SV1). With wood short she goes out
-- by day, whole and armored, and strikes them down a knot at a time.
Hunt.STRAY_RANGE,Hunt.STRAY_CALL,Hunt.STRAY_LOSS=75,30,.35
local STRAYS={hound=true,icehound=true,firehound=true}
-- Twenty-seven of old waves stood outside one yard by day 268. They closed the
-- way to the flowers, the ice and the boulders, and her mind went for want of
-- them (SV1). From four on she thins them out, wood or no wood.
Hunt.STRAY_CROWD,Hunt.STRAY_YARD=4,60
Hunt.HEAT_ROOM,Hunt.BLADE=12,8
local function crowded(h,s)
    if not s.home then return false end
    local seen,now=h.strayCrowd,GetTime and GetTime() or 0
    if not seen or now-seen.at>=10 then
        seen={at=now,n=0}
        for _,v in ipairs(TheSim:FindEntities(s.home.x,0,s.home.z,Hunt.STRAY_YARD,{"hound"},omit)) do
            if STRAYS[v.prefab] and alive(v) and not (v.components.combat and v.components.combat.target) then seen.n=seen.n+1 end
        end
        h.strayCrowd=seen
    end
    return seen.n>=Hunt.STRAY_CROWD
end
-- A fire hound bursts into flames where it falls: only on bare ground, well
-- clear of the buildings and the field.
local function bare(p,home)
    return home and p:Dist(home)>=require("wicker_home_range").StorageRadius+10
        and #TheSim:FindEntities(p.x,0,p.z,10,nil,{"INLIMBO","burnt","stump"},{"tree","plant","structure","pickable"})==0
end
local function strayPack(h,v,home)
    if not STRAYS[v.prefab] or not alive(v) or not h:available(v) then return end
    local c=v.components
    if not c.combat or c.combat.target or c.follower and c.follower:GetLeader() then return end
    local p,n=v:GetPosition(),0
    for _,o in ipairs(TheSim:FindEntities(p.x,0,p.z,Hunt.STRAY_CALL,{"hound"},omit)) do
        if alive(o) then
            if not STRAYS[o.prefab] or o.prefab=="firehound" and not bare(o:GetPosition(),home) then return end
            n=n+1
        end
    end
    -- Bites through a log suit, with one opening in four answered by another.
    local loss=n*4*(.5+3*.25*(1+.25*(n-1)))
    if n>5 or loss>h.actor.components.health.maxhealth*Hunt.STRAY_LOSS then return end
    return n,loss
end
local function strayAllowed(h,s)
    local o=TheWorld.components.wicker_survivor
    if not h.woodShort and not crowded(h,s) then return false end
    -- In the rain the umbrella and the spear took turns in her hand.
    local wet=h.actor.components.moisture
    if TheWorld.state.israining or wet and wet:GetMoisturePercent()>.15 then return false end
    -- So did the parasol in summer: ten trips in five days, all called off
    -- within seconds, and not one hound dead (SV1). She sets out cool enough
    -- to go without shade, and Climate.SummerCover leaves the blade alone.
    local t=h.actor.components.temperature
    if t and t.overheattemp and t:GetCurrent()>t.overheattemp-Hunt.HEAT_ROOM then return false end
    return s.home and TheWorld.state.isday and not TheWorld:HasTag("cave") and not h.actor:HasTag("playerghost")
        and not (s.danger or s.retreat or s.hounds or s.raid or s.thermalDeadline or s.playerOrder or s.moveOrder
            or s.hearthDeadline or s.follow or s.standby or o and (o.playerOrder or o.moveOrder or o.standby or o.follow) or Trip.HoundWarning())
        and h.actor.components.health:GetPercentWithPenalty()>=.9 or false
end
function Hunt.Stray(h,s,why)
    if not strayAllowed(h,s) or hungry(h,s) then return end
    local here=h.actor:GetPosition()
    local best,score
    for _,v in ipairs(TheSim:FindEntities(s.home.x,0,s.home.z,Hunt.STRAY_RANGE,{"hound"},omit)) do
        local n,loss=strayPack(h,v,s.home)
        if n then
            local p=v:GetPosition()
            local crowd=p:Dist(s.home)<=Hunt.STRAY_YARD and crowded(h,s)
            local value=loss*4+here:Dist(p)
            if (not score or value<score) and (crowd or h.woodShort and #TheSim:FindEntities(p.x,0,p.z,20,{"tree"},{"INLIMBO","stump","burnt"})>=4) then
                -- Check the hound itself. The shorter opening step can
                -- end on a boat even when there is no land route to it.
                local seconds=window(h,s,p,n*8,true)
                if seconds then
                    best,score={kind="stray",entity=v,item="hound",work=n*8,count=n,reason=crowd and "thin out the stray hounds round the home" or "clear a stray hound off the trees"},value
                end
            end
        end
    end
    if not best then return end
    local health=best.count*TUNING.HOUND_HEALTH
    return prepare(h,"spear","make a weapon against stray hounds",why,health) or carried(h,"spear",health)
        and (prepare(h,"armorwood","make armor against stray hounds",why) or carried(h,"armorwood") and best) or nil
end

-- The user's rule: a den is left standing, never burned, and broken by hand
-- once it has grown to its third stage. Loose spiders beside her work belong to
-- wicker_pest. Every blow lets out up to three warriors and three spiders, so
-- it takes a blade and armor that carry one such wave: a dark sword and a log
-- suit do, a spear does not. Left alone, one grew into a spider queen that came
-- into the yard with her brood on day 278 (SV1). She strikes only while
-- none is about, and comes back when she is whole again.
Hunt.DEN_RANGE,Hunt.DEN_HEALTH,Hunt.DEN_LOSS,Hunt.DEN_HOLD=90,.95,.5,12
local function denAllowed(h,s)
    local o=TheWorld.components.wicker_survivor
    local c=h.actor.components
    return s.home and TheWorld.state.isday and not TheWorld.state.israining and not TheWorld:HasTag("cave") and not h.actor:HasTag("playerghost")
        and not (s.danger or s.retreat or s.hounds or s.raid or s.thermalDeadline or s.playerOrder or s.moveOrder
            or s.hearthDeadline or s.follow or s.standby or o and (o.playerOrder or o.moveOrder or o.standby or o.follow) or Trip.HoundWarning())
        and c.health:GetPercentWithPenalty()>=Hunt.DEN_HEALTH and not hungry(h,s) or false
end
local function denReady(h,v)
    local Pest=require("wicker_pest")
    if not v:IsValid() or not alive(v) or Pest.Stage(v)<3 or not h:available(v) then return false,"it is set aside" end
    local p=v:GetPosition()
    -- Her step on the web brings them out: that is the fight she armed for, and
    -- no reason to turn round at the door (SV1).
    local there=h.denGo and GetTime()<h.denGo and h.actor:IsNear(v,35)
    for _,o in ipairs(there and {} or TheSim:FindEntities(p.x,0,p.z,20,{"spider"},omit)) do if alive(o) then return false,"its spiders are out" end end
    local damage,stops=Pest.Kit(h)
    local wave=3*TUNING.SPIDER_WARRIOR_HEALTH+3*TUNING.SPIDER_HEALTH
    local loss=Pest.Loss(6,wave,TUNING.SPIDER_WARRIOR_DAMAGE,3.5,damage,stops)
    if loss<=h.actor.components.health.maxhealth*Hunt.DEN_LOSS then return true end
    return false,string.format("her gear is too weak: damage %.0f, armor %.2f",damage,stops)
end
Hunt.DenReady=denReady
-- The den fell and its silk lay on the ground at her feet, a dozen pieces, while
-- she walked home and was short of six for a hat (SV1).
Hunt.DEN_LOOT=120
local function denSilk(h,s)
    local at=h.denLoot
    if not at or GetTime()>=at.till or not denAllowed(h,s) or h.actor:GetPosition():DistSq(at)>30^2 then return end
    if #TheSim:FindEntities(at.x,0,at.z,3,{"spiderden"},omit)>0 then return end
    local here=h.actor:GetPosition()
    local best,near
    for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,12,{"_inventoryitem"},omit)) do
        if v.prefab=="silk" and not v.components.inventoryitem.owner and h:available(v)
            and TheWorld.Map:IsAboveGroundAtPoint(v.Transform:GetWorldPosition())
            and h.actor.components.inventory:CanAcceptCount(v,1)>0 then
            local d=here:DistSq(v:GetPosition())
            if not near or d<near then best,near=v,d end
        end
    end
    return best and {kind="den_silk",entity=best,item="silk",cull=true,going=true,reason="take the silk of the broken den"}
end
function Hunt.BreakDen(h,s,why)
    if not s.home or not TheWorld.state.isday then return end
    local silk=denSilk(h,s)
    if silk then return silk end
    -- Her hat wore through, two silk short of a vest with 59 teeth in the chest,
    -- and her mind lay at nothing for twenty days with a ripe den 118 off (SV1).
    local mind,targets=h.actor.components.sanity,h.strategyAgenda and h.strategyAgenda.targets
    local short=targets and (targets.silk or 0)>((s.counts or {}).silk or 0)
        or mind and mind.GetPercentWithPenalty and mind:GetPercentWithPenalty()<.6
    for _,v in ipairs(TheSim:FindEntities(s.home.x,0,s.home.z,short and Hunt.TRIP_RANGE or Hunt.DEN_RANGE,{"spiderden"},omit)) do
        if v.prefab=="spiderden" and require("wicker_pest").Stage(v)>=3 and denAllowed(h,s)
            and h.denShut~=v.GUID..":"..TheWorld.state.cycles then
            local ready,no=denReady(h,v)
            if not ready then why("a third-stage den waits: "..no)
            elseif h.denGo and GetTime()<h.denGo and h.actor:IsNear(v,35) or window(h,s,v:GetPosition(),40) then
                return {kind="den",entity=v,item="spiderden",work=40,cull=true,going=h.denGo~=nil and GetTime()<h.denGo,reason="break a third-stage spider den"}
            else why("a third-stage den waits: no time before dark, or too cold a walk") end
        end
    end
end

-- One HUNT line each time the reason for not hunting changes.
function Hunt.Observe(h,s)
    local reason
    local function say(r) reason=r end
    local plan=observe(h,s,say)
    if not plan then
        plan=Hunt.Stray(h,s,say)
        if plan then plan.stray=true else plan=Hunt.BreakDen(h,s,say) end
    end
    local said=plan and plan.reason or reason
    if said and said~=h.huntSaid then
        h.huntSaid=said
        print("[Wickerbot] HUNT "..said)
    end
    return plan
end

function Hunt.Work(h,s,plan)
    if not plan or plan.stray and not strayAllowed(h,s) or plan.cull and not denAllowed(h,s)
        or not plan.stray and not plan.cull and not allowed(h,s,plan.kind=="roast") then return false end
    if plan.kind=="den" then
        local v=plan.entity
        local function guard() return denAllowed(h,s) and denReady(h,v) end
        if not guard() then return false end
        -- Once on her way she goes. Farm plants and dung took her back after
        -- every leg of the walk, and in her armor she changed into a vest for
        -- sanity and back 593 times in a morning (SV1).
        h.bladeOut=GetTime()+Hunt.BLADE
        h.denGo=GetTime()+Hunt.DEN_HOLD
        h.denLoot=v:GetPosition()
        h.denLoot.till=GetTime()+Hunt.DEN_LOOT
        -- Twelve paces from a den with no straight line to it, she stood and
        -- asked again 270 times in a morning (SV1). It waits for another day.
        local no=h.noWayTo
        if no and no.guid==v.GUID and GetTime()-no.at<5 then
            h.denShut=v.GUID..":"..TheWorld.state.cycles
            print("[Wickerbot] HUNT the den cannot be reached from here: another day")
            return false,"no way to the den today"
        end
        -- Its spiders take over the fight; the web stays open to her for that.
        require("wicker_land_navigation").OpenWeb(v:GetPosition(),40)
        local acted,why,delay,signal=require("wicker_combat").Open(h,v,guard,true)
        -- Between two blows she stays. Parked for the half second of cooldown she
        -- set off for a bush at home and back again, nine blows in forty seconds,
        -- until it was too late in the day to go on (SV1).
        if not acted and signal=="combat_cooldown" then return "continue",why end
        return acted,why,delay,signal
    end
    if plan.kind=="den_silk" then
        local v=plan.entity
        h.bladeOut=GetTime()+Hunt.BLADE
        require("wicker_land_navigation").OpenWeb(v:GetPosition(),20)
        return h:pickup(v,function()
            return denAllowed(h,s) and v:IsValid() and not v.components.inventoryitem.owner and h:available(v)
        end,nil,"PICK_UP_DEN_SILK")
    end
    if plan.kind=="stray" then
        local v=plan.entity
        local function guard()
            return strayAllowed(h,s) and not hungry(h,s) and strayPack(h,v,s.home)~=nil
                and require("wicker_land_navigation").Leg(h.actor,h.actor:GetPosition(),v:GetPosition(),true)
        end
        if not guard() then return false end
        h.bladeOut=GetTime()+Hunt.BLADE
        -- She opens the fight. Once it answers, the guard is off and the pack
        -- and duel rules have it.
        require("wicker_combat_targets").Assist(v,Hunt.ASSIST,"generic",guard)
        return require("wicker_combat").Work(h,v)
    end
    if plan.kind=="roast" then return require("wicker_roasting").Lessen(h,plan) end
    if plan.kind=="craft" or plan.kind=="fetch" then
        local function needed()
            if plan.stray and not strayAllowed(h,s) or plan.cull and not denAllowed(h,s)
                or not plan.stray and not plan.cull and not allowed(h,s) then return false end
            if plan.name=="torch" then return (require("wicker_light_budget").LightSupply(h.actor) or math.huge)<Hunt.TORCH end
            local item,held=Hunt.Supply(h,plan.name,plan.health)
            return not held and item==plan.item
        end
        if plan.item then
            local item=plan.item
            local _,have=h.actor.components.inventory:Has(item.prefab,1)
            return h:fetch(item.prefab,have+1,needed,function(v) return v==item end)
        end
        return require("wicker_knowledge").Craft(h,plan.make or plan.name,false,needed)
    elseif plan.kind=="wait" then
        -- Hold the job at the den: a parked hunt let chores walk her off
        -- before the spiders came out. The window closes the plan itself.
        local day=TheWorld.state.cycles
        if hungry(h,s) then return false,"food needed before waiting" end
        if h.denWaitDay~=day or not h.denWaitUntil then
            h.denWaitDay,h.denWaitUntil=day,GetTime()+Hunt.WAIT
        end
        if GetTime()>=(h.denLook or 0) then
            h.denLook=GetTime()+5
            local p,rows=h.actor:GetPosition(),{}
            for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,Hunt.NEAR,{"spider"},omit)) do
                local den=GetClosestInstWithTag and GetClosestInstWithTag("spiderden",v,40)
                rows[#rows+1]=string.format("%s:me=%.0f:den=%.0f:tgt=%s",v.prefab,v:GetPosition():Dist(p),den and v:GetPosition():Dist(den:GetPosition()) or -1,
                    tostring(v.components.combat and v.components.combat.target and v.components.combat.target.prefab))
            end
            print("[Wickerbot] DEN_WATCH "..table.concat(rows," "))
        end
        if GetTime()>=h.denWaitUntil then return false,"den wait ended" end
        return "continue"
    elseif plan.kind=="trip" then
        local act=BufferedAction(h.actor,nil,ACTIONS.WALKTO,nil,plan.point)
        act.wickerStep=plan.cell and "SURVEY_PREY" or "SPIDER_DEN_TRIP"
        act.validfn=function()
            if plan.land then
                return allowed(h,s) and not hungry(h,s) and require("wicker_field_safety").SafePoint(h.actor,plan.point)
            end
            return allowed(h,s) and not hungry(h,s) and window(h,s,plan.point,Hunt.WAIT)~=nil
                and Trip.Home(h,s.home,plan.point,nil,nil,nil,Hunt.TRIP_RANGE)~=nil
        end
        if not act.validfn() then return false end
        if not plan.cell then h.denTripDay=TheWorld.state.cycles end
        act:AddSuccessAction(function()
            -- The observer may immediately switch from walking to hunting.
            -- Start the same wait clock even if no wait job was dispatched.
            local day=TheWorld.state.cycles
            act.wickerEffect=h.actor:GetPosition():Dist(plan.point)<=Hunt.NEAR*.5
            if not act.wickerEffect then return end
            if plan.cell then
                h.huntVisits[plan.cell]=day
            elseif h.denWaitDay~=day then
                h.denWaitDay,h.denWaitUntil=day,GetTime()+Hunt.WAIT
            end
        end)
        h.submit(act)
        return true
    elseif plan.kind=="pickup" then
        local v=plan.entity
        return h:pickup(v,function()
            return allowed(h,s) and v:IsValid() and v.prefab==plan.item and h:available(v)
                and (plan.land and require("wicker_field_safety").SafePoint(h.actor,v:GetPosition())
                    or Trip.Home(h,s.home,v:GetPosition(),plan.item,nil,nil,Hunt.TRIP_RANGE)~=nil)
        end,nil,"PICK_UP_HUNT_LOOT")
    end
    local v=plan.entity
    local swing
    local function guard()
        return allowed(h,s) and not hungry(h,s) and alive(v) and Hunt.Prey(h,v,swing)==plan.item
            and window(h,s,v:GetPosition(),plan.work,true)~=nil
    end
    if not guard() then return false end
    if plan.item=="smallmeat" then
        local a=BufferedAction(h.actor,v,ACTIONS.ATTACK)
        a.wickerStep="HUNT_RABBIT"
        swing=a
        a.validfn=guard
        a:AddSuccessAction(function() a.wickerEffect=v:IsValid() and v.components.health:IsDead() end)
        h.submit(a)
        return true
    end
    if not carried(h,"spear",v.components.health.currenthealth) or not carried(h,"armorwood") then return false end
    -- Profiled prey need a dodge-and-strike duel. The short trade used
    -- against spiders cannot safely cover the larger animal's health.
    local large=plan.item=="meat"
    require("wicker_combat_targets").Assist(v,Hunt.ASSIST,large and "duel" or nil,guard)
    if large then return require("wicker_combat").Work(h,v) end
    return require("wicker_combat").Work(h,v,guard)
end

return Hunt
