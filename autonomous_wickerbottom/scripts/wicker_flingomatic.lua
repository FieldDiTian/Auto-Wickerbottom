local Flinger={}
local function detectorRange() return TUNING.FIRE_DETECTOR_RANGE or 15 end
-- Every machine that stands in the home, not only those that cover its hearth:
-- two at the kitchen side, 25 and 28 away, stayed empty all summer and the
-- cookpots beside them burned (E05).
local function machines(home,radius)
    local found={}
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,radius or TUNING.FIRE_DETECTOR_RANGE,{"hasemergencymode"},{"INLIMBO","burnt"})) do
        if v.prefab=="firesuppressor" and v.components.fueled and v.components.machine then found[#found+1]=v end
    end
    return found
end

-- A detector can stand outside the field and still cover its edge.
-- Old travel destinations elsewhere on the shard do not extend this scan.
function Flinger.Range()
    local home=require("wicker_home_range")
    return (home.FieldRadius or home.StorageRadius)+detectorRange()
end

-- Keep the local ring. A machine farther away needs a player-marked
-- destination in detector range. Do not service old travel waypoints.
local function services(home,v)
    local range=require("wicker_home_range")
    local p=v:GetPosition()
    local detector=v.components.firedetector
    return p:DistSq(home)<=(range.StorageRadius+10)^2 or range.InExtension and
        range.InExtension(p,true,detector and detector.range or TUNING.FIRE_DETECTOR_RANGE)
end
local function atHome(home)
    local list=machines(home,Flinger.Range())
    for i=#list,1,-1 do
        if not services(home,list[i]) then table.remove(list,i) end
    end
    return list
end

-- An active flinger empties a burning endothermic pit with one snowball.
-- Standby retains the native emergency response to a fire in the settlement.
local hearths={firepit=true,campfire=true,coldfirepit=true,coldfire=true}

-- One scan for a whole placement search. A stopped or empty machine
-- can be restarted during the life of a fire. Covers still describes
-- active suppression of an existing fire.
function Flinger.BuildArea(name,origin,reach)
    if hearths[name] then
        return machines(origin,math.max(Flinger.Range(),reach+detectorRange()))
    end
end

function Flinger.AllowsBuild(name,point,area)
    if not hearths[name] then return true end
    for _,v in ipairs(area or Flinger.BuildArea(name,point,0)) do
        local detector=v.components.firedetector
        local radius=detector and detector.range or detectorRange()
        if point:DistSq(v:GetPosition())<=radius*radius then return false end
    end
    return true
end

-- The same snowball puts out the fire she sees by. Switched on at dusk, the
-- machine left her in the dark beside it on two evenings running (E05).
local function nightFire(h,pit)
    if TheWorld.state.isday or not hearths[pit.prefab] then return false end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local untilDay=clock and clock:GetTimeUntilPhase("day") or 60
    return require("wicker_dark").WornLightSeconds(h.actor)<untilDay
end

-- Use the same lead time for switching on and for ending the pit's
-- standby request. Otherwise the cooler can undo the startup order.
local function summerWatch(running)
    local w=TheWorld.state
    return w.issummer and w.isday and (w.wetness or 0)<=0
        and (w.temperature or 100)>(TUNING.WILDFIRE_THRESHOLD or 80)-(running and 10 or 6)
        and not TheWorld:HasTag("cave")
end

-- Hound protection takes precedence over both switching off for a pit
-- and keeping the machine on standby after a previous cooling stop.
local function coolingAtPit(h,machine,pit,lighting)
    local detector=machine.components.firedetector
    if not detector or detector:IsEmergency() or not pit or not pit:IsValid()
        or not machine:IsNear(pit,detector.range) or not h.actor:IsNear(pit,28)
        or Flinger.Guarding() or summerWatch() then return false end
    local t=h.actor.components.temperature
    local burning=pit.components.burnable and pit.components.burnable:IsBurning()
    if not (t and (t:GetCurrent()>45 or burning and h.summerCooling) and pit.prefab~="firepit" and pit.prefab~="campfire"
        or (burning or lighting) and nightFire(h,pit)) then return false end
    local p=machine:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,detector.range,nil,{"INLIMBO","FX","burnt"},{"fire","smolder"})) do
        if v~=pit and v.components.burnable and (v.components.burnable:IsBurning() or v.components.burnable:IsSmoldering()) then return false end
    end
    return true
end

-- Would a machine that is running put out a fire lit here?
function Flinger.Covers(p,lockedOnly)
    local range=detectorRange()
    local nearby=machines(p,range)
    for _,v in ipairs(nearby) do
        local d=v.components.firedetector
        if v.components.machine:IsOn() and not v.components.fueled:IsEmpty()
            and (not lockedOnly or d and d:IsEmergency()) then return true,nearby end
    end
    return false
end

-- A running detector in emergency mode cannot be put on standby.
-- A firefighting trip and a light trip have to agree on the same pit.
function Flinger.Suppresses(pit)
    return Flinger.Covers(pit:GetPosition(),not (Flinger.Guarding() or summerWatch()))
end

-- The machine itself lights the ground. Recheck at the switch, since
-- the lamp worn at dispatch can run out on the way (SV1 spring D202).
local function litAfterShutdown(h,machine)
    if not TheWorld.state.isnight then return true end
    local dark=require("wicker_dark")
    return dark.Moonlit(h.actor) or dark.WornLightSeconds(h.actor)>=10
        or dark.OtherFixedLight(h.actor,machine,10)
end

local function canPause(h,v,pit,lighting)
    local m=v.components.machine
    return v:IsValid() and m:IsOn() and m:CanInteract() and coolingAtPit(h,v,pit,lighting)
        and litAfterShutdown(h,v)
end

-- Count a relight only if *every* live detector can stand down. Never
-- send her for fuel on a promise that the hound alarm will end soon.
function Flinger.CanFuel(h,pit)
    if not TUNING.FIRE_DETECTOR_RANGE then return true end
    local covered,nearby=Flinger.Covers(pit:GetPosition())
    if not covered then return true end
    if not nearby then return false end
    for _,v in ipairs(nearby) do
        if v.components.machine:IsOn() and not v.components.fueled:IsEmpty() then
            if not h:available(v) or not canPause(h,v,pit,true) then return false end
        end
    end
    return true
end

function Flinger.PauseForPit(h,pit,inspect,lighting)
    if not (TheWorld.state.issummer or lighting) or not TUNING.FIRE_DETECTOR_RANGE or not lighting and pit.prefab~="coldfirepit" then return false end
    for _,v in ipairs(machines(pit:GetPosition())) do
        local m=v.components.machine
        local function needed()
            return canPause(h,v,pit,lighting)
        end
        if h:available(v) and needed() and (inspect or h:action(v,ACTIONS.TURNOFF,nil,needed,
            function() return not m:IsOn() end,"FLINGER_STANDBY_FOR_COOLING")) then
            return true
        end
    end
    return false
end

local function standby(h,machine)
    return coolingAtPit(h,machine,h.summerPit) or h.nightHearth~=h.summerPit and coolingAtPit(h,machine,h.nightHearth)
end

-- On standby a machine answers only once a fire has spread: 36 things burned
-- four steps from one she had switched off to cool down (E05).
function Flinger.Alarm(h,home,guard)
    if not home or not TheWorld.state.issummer or not TUNING.FIRE_DETECTOR_RANGE or TheWorld:HasTag("cave") then return false end
    for _,v in ipairs(atHome(home)) do
        local m,detector=v.components.machine,v.components.firedetector
        local function needed()
            if not v:IsValid() or m:IsOn() or not m:CanInteract() or v.components.fueled:IsEmpty() or not detector then return false end
            local p=v:GetPosition()
            for _,f in ipairs(TheSim:FindEntities(p.x,0,p.z,detector.range,nil,{"INLIMBO","FX","burnt","campfire"},{"fire","smolder"})) do
                local b=f.components.burnable
                if b and (b:IsBurning() or b:IsSmoldering()) and not f:HasTag("player") then return not guard or guard() end
            end
            return false
        end
        if h.actor:IsNear(v,20) and h:available(v) and needed()
            and h:action(v,ACTIONS.TURNON,nil,needed,function() return v:IsValid() and m:IsOn() end,"FLINGER_ALARM") then return true end
    end
    return false
end

-- Summer, and the last day before it: they are ready when it starts.
local function season()
    local w=TheWorld.state
    return w.issummer or w.isspring and (w.remainingdaysinseason or math.huge)<=1 or false
end
-- A thunderstorm over chests no rod covers; and once it has passed, until
-- the machines switched on for it are off again.
-- Rods do not intercept a moonstorm spark. An electrified Brightshade
-- ignites crops even on a dry spring day, before ordinary fire watch.
local function sparkRisk(home)
    local storms=TheWorld.net and TheWorld.net.components and TheWorld.net.components.moonstorms
    if not home or not storms or not storms.GetMoonstormNodes or not next(storms:GetMoonstormNodes()) then return false end
    local exposed=false
    require("wicker_brightshade").VisitNearby(home,Flinger.Range(),function(v)
        if not exposed and storms:IsPointInMoonstorm(v:GetPosition()) then exposed=true end
    end)
    return exposed
end
local function storm(h,home,running)
    return sparkRisk(home) or not TheWorld.state.issummer and require("wicker_lightning").Storm(h,home,running) or false
end
-- Autumn hounds burn like summer ones: one fell beside the scarecrow, and it
-- was alight ten seconds later with the machine off (SV1).
-- The attack is over for the world once the last hound is sent, not once it is
-- dead: she rested the machine, and ninety seconds later the straggler fell in
-- the grass and lit it (SV1). The pack is about for PACK_HOLD seconds more. At
-- 150 the last fire hound still came half a minute late, and fell among the
-- cook pots: seven burned (SV1). A day is a fifth of a full tank.
Flinger.PACK_HOLD=480
local packAt
-- A single fire hound had hung about the yard since noon, on a spring day with
-- no pack due. The machine was off when it died in the grass, and thirteen
-- tufts burned (SV1). So it is the hound that counts, in any season.
-- Not in winter, when she needs the pit it would put out. Then three of them
-- settled in a grove 34 from another hearth: from the first day of spring the
-- machine ran for them without a break, put out every fire she lit in the rain,
-- and she froze beside a pit fed 85 times (SV1). So an idle one counts inside
-- the yard only, further out one in a fight, none in the rain, and the hearth
-- keeps its protection from all of them: see chillsHearth.
Flinger.HOUND_NEAR,Flinger.HOUND_YARD,Flinger.HOUND_HOLD=40,32,60
local strayAt,straySeen
local function strayFire()
    local hearth=TheWorld.components and TheWorld.components.wicker_hearth
    local home=hearth and hearth.GetHome and hearth:GetHome()
    if not home or not GetTime or TheWorld.state.iswinter or TheWorld.state.israining then return false end
    local now=GetTime()
    if straySeen and now<straySeen then straySeen=nil end
    if not strayAt or now<strayAt or now-strayAt>=2 then
        strayAt=now
        for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Flinger.HOUND_NEAR,{"hound"},{"INLIMBO"})) do
            local hp=v.components and v.components.health
            local fight=v.components and v.components.combat
            if v.prefab=="firehound" and not (hp and hp:IsDead())
                and (fight and fight.target or v:GetPosition():DistSq(home)<=Flinger.HOUND_YARD^2) then
                if not straySeen or now-straySeen>=Flinger.HOUND_HOLD then
                    print(string.format("[Wickerbot] FLINGER_HOUND near=%.0f",math.sqrt(v:GetPosition():DistSq(home))))
                end
                straySeen=now
                break
            end
        end
    end
    -- Its flames outlive it by some seconds.
    return straySeen~=nil and now-straySeen<Flinger.HOUND_HOLD
end
local function waveAbout()
    local w=TheWorld.state
    local pack=(w.isautumn or w.issummer) and TheWorld.components.hounded
    if not pack then packAt=nil;return false end
    local now=GetTime()
    if pack:GetWarning() or pack:GetAttacking() then packAt=now;return true end
    return packAt~=nil and now>=packAt and now-packAt<Flinger.PACK_HOLD
end
local function packAbout() return waveAbout() or strayFire() end

-- A full day of standby protection after the pack was sent is useful
-- for stragglers. It is too long to go without cooling. Leave the pit
-- before the same 20-second departure window used by hound shelter.
function Flinger.Guarding()
    local w=TheWorld.state
    local wave=(w.isautumn or w.issummer) and TheWorld.components and TheWorld.components.hounded
    return strayFire() or wave and (wave:GetAttacking() or wave:GetWarning()
        and (not wave.GetTimeToAttack or (wave:GetTimeToAttack() or 0)<=20)) or false
end
local function firePack() return strayFire() or TheWorld.state.isautumn and packAbout() or false end
-- Seven times over she set out to switch it on and turned back for the hounds'
-- growl. The pack came to a machine still off, a fire hound fell among the
-- cook pots, and six of them burned (SV1). The switch comes before the shelter:
-- see `pack` in Flinger.Plan.
local blaze,needyHearth
local function due(h,home) return season() or storm(h,home,true) or h.stormWatch or firePack() or blaze(h,home) or false end

-- A wildfire starts only on a dry summer day while the world is above
-- WILDFIRE_THRESHOLD; the hounds of the season bring the other fires. Left on
-- round the clock, three machines burned sixteen logs a day, stood empty from
-- day 271 and 27 chests went up on day 277 (E05). Off, a fuelled machine
-- still answers an emergency by itself.
local function fireHours(h,home,running)
    local w=TheWorld.state
    if not w.issummer then return season() or firePack() or storm(h,home,running) end
    if packAbout() or sparkRisk(home) then return true end
    return summerWatch(running)
end

local function fireNear(v,least)
    local p,n=v:GetPosition(),0
    for _,f in ipairs(TheSim:FindEntities(p.x,0,p.z,detectorRange()+5,nil,{"INLIMBO","FX","burnt","campfire","player"},{"fire","smolder"})) do
        local b=f.components.burnable
        if b and (b:IsBurning() or not least and b:IsSmoldering()) then
            n=n+1
            if n>=(least or 1) then return true end
        end
    end
    return false
end

-- A thunderstorm on a cold spring evening: she fed the machine at dusk, it
-- woke, and one snowball emptied a full pit of 352 seconds at nightfall. She
-- froze that night in every replay (E05). Outside summer, from dusk on or
-- while she is cold, a machine whose range holds the hearth stays off. Fuelled,
-- it still answers a real fire by itself.
local function dousesHearth(h,v,burning)
    local w=TheWorld.state
    if w.issummer then return false end
    local t=h.actor.components.temperature
    if w.isday and not (t and t:GetCurrent()<20) then return false end
    local p=v:GetPosition()
    for _,pit in ipairs(TheSim:FindEntities(p.x,0,p.z,detectorRange(),{"campfire"},{"INLIMBO","burnt"})) do
        if (pit.prefab=="firepit" or pit.prefab=="campfire")
            and (not burning or pit.components.burnable and pit.components.burnable:IsBurning()) then return true end
    end
    return false
end

-- Not with the autumn fire hounds about. At dusk she switched the machine off to
-- spare her hearth, the last hound came in the night, and three drying racks
-- burned (SV1). Yet she fills none beside a pit that burns: that starts it, and
-- it put out the fire she had just lit and left her five seconds in the dark.
local function chillsHearth(h,v,burning)
    return dousesHearth(h,v,burning) and not packAbout()
end

-- Lightning in that storm lights a bush now and then. She switched the machine
-- on for each one, and each time it was her hearth that went out (E05). In the
-- rain a single flame does not travel: only a real blaze is worth the hearth.
Flinger.BLAZE=3
local function threatens(h,v)
    return fireNear(v,(TheWorld.state.israining or TheWorld.state.iswinter) and chillsHearth(h,v) and Flinger.BLAZE or nil)
end

-- A lit hearth says nothing about the far side of the garden. A lamp
-- in the pack makes the job possible, but must be worn before departure.
local function lit(h,v)
    if not (TheWorld.state.isnight or TheWorld.state.isdusk) then return true end
    local ready,lamp=require("wicker_dark").WorkAccess(h.actor,v,nil,nil,true,h)
    return ready or lamp~=nil
end

-- Fire keeps no calendar. In winter a giant's corpse burned in the yard: three
-- things alight became 26 while she fetched bananas beside a full machine, and
-- five cookpots were gone (SV1).
blaze=function(h,home)
    if not home or TheWorld.state.issummer or not TUNING.FIRE_DETECTOR_RANGE or TheWorld:HasTag("cave") then return false end
    for _,v in ipairs(atHome(home)) do
        local m,fuel=v.components.machine,v.components.fueled
        -- A boat burned at the shore for five days, and one machine held it off.
        -- In autumn she filled only what was off: it ran dry one evening, and 34
        -- things at home burned (SV1).
        local start=not m:IsOn() and m:CanInteract() and not fuel:IsEmpty()
        if (start or m:IsOn() and fuel:GetPercent()<Flinger.OFF_SEASON) and h:available(v) and lit(h,v) and threatens(h,v)
            and (start or not needyHearth(h)) then return true end
    end
    return false
end

local function idle(h,home,v)
    -- Running, it glows: at night she had switched off the light she stood by.
    -- Beside a burning hearth she has another.
    if TheWorld.state.isnight and (not chillsHearth(h,v,true) or not litAfterShutdown(h,v)) then return false end
    local machine,detector=v.components.machine,v.components.firedetector
    return machine:IsOn() and machine:CanInteract() and (chillsHearth(h,v) or not fireHours(h,home,true))
        and not (detector and detector:IsEmergency()) and not threatens(h,v)
end

-- While she is staging, a preventive switch must leave time to get
-- back outside the spawn ring. A fire already in the yard still wins.
local function switchTrip(h,v)
    local wave=TheWorld.components.hounded
    if not wave or not (wave:GetWarning() or wave:GetAttacking() or require("wicker_raid_response").Wave()) then return true end
    local p=v:GetPosition()
    local distance=math.sqrt(h.actor:GetPosition():DistSq(p))
    if distance<=2 then return true end
    -- The native timer resets as soon as the last hound spawns. The
    -- defense episode still owns the post while the pack is inbound.
    if not wave:GetWarning() or wave:GetAttacking() or not wave.GetTimeToAttack then return false end
    local speed=math.max(1,h.actor.components.locomotor:GetRunSpeed())
    local owner=TheWorld.components.wicker_survivor
    local post=owner and owner.retreat
    local back=post and post.shelterX and post.shelterZ and
        math.sqrt((post.shelterX-p.x)^2+(post.shelterZ-p.z)^2)
    -- Until a safe post is known keep the normal departure window.
    local departure=back and back/speed or 20
    return (wave:GetTimeToAttack() or 0)>distance/speed+departure+3
end
local function wanted(h,home,v)
    return fireHours(h,home) and not chillsHearth(h,v) and switchTrip(h,v) or threatens(h,v)
end

-- By hand. A wildfire smokes for 5 to 55 seconds before it burns, and any
-- player who sees the smoke puts it out. She had no such move: one chest took
-- 32 buildings with it, the nitre too, and the heat killed her the next day,
-- twice (E05). Smothering costs 3 health. A watering can puts out everything
-- within 2.25 of where it is poured.
local SMOKE={"INLIMBO","FX","NOCLICK","burnt","campfire","player"}
-- FindItem looks only in the pack. With the can in her hand it found none: she
-- drew it and put it away ten times a second while seven tufts burned (SV1).
local function canWithWater(actor)
    local inv=actor.components.inventory
    local function full(v)
        local uses=v.components.finiteuses
        return v:HasTag("wateringcan") and uses and uses:GetUses()>0 and not v.components.inventoryitem.islockedinslot
    end
    local hand=inv.GetEquippedItem and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    return hand and full(hand) and hand or inv:FindItem(full)
end

-- One home had no machine in reach of its stores. A fire hound fell beside five
-- chests, all of them smoked at once, and twenty-five burned with eight crock
-- pots: too many for her hands, and the can in her pack had been empty all year
-- with eight ice in the kitchen (SV1). One ice is one pouring, and one pouring
-- reaches every chest beside the one it falls on.
Flinger.POURS=5
local uncovered
local function firePail(h,home,existing)
    local prior=h.fireCan
    h.fireCan=nil
    local w=TheWorld.state
    if not w.issummer or not h.counts or not h.fetch or not h.actor.components.inventory then return end
    local function suitable(v)
        return v:HasTag("wateringcan") and v.components.finiteuses~=nil and v.components.fillable~=nil
            and not v.components.inventoryitem.islockedinslot
    end
    local inv=h.actor.components.inventory
    local hand=inv.GetEquippedItem and inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local can=prior and prior:IsValid() and prior.components.inventoryitem:GetGrandOwner()==h.actor
        and suitable(prior) and prior or hand and suitable(hand) and hand or inv:FindItem(suitable)
    if can and not h:available(can) then return end
    -- A powered detector protects only its own footprint. Do not leave
    -- an empty can beside ice while parts of the yard remain exposed.
    if #existing>0 and #uncovered(h,home)==0 then return end
    h.fireCan=can
    -- Servicing the machines takes priority over collecting more ice,
    -- but it does not make the water already carried expendable.
    for _,v in ipairs(existing) do
        if h:available(v) and (not v.components.machine:IsOn() or Flinger.Low(v,true)) then return end
    end
    if can and can.components.finiteuses:GetUses()>=(h.pail==can and Flinger.POURS or 2) then return end
    -- A meal can force her to put the can down. Search for unclaimed gear
    -- at most once per yard survey, then let normal pickup check ownership.
    if not can then
        uncovered(h,home)
        local survey=h.wildfireGoods
        if survey.pail==nil then
            survey.pail=false
            require("wicker_recovery").Loose(h,home,function(v)
                if not survey.pail and suitable(v) and h:available(v) then survey.pail=v end
            end)
        end
        can=survey.pail
        if not can or not can:IsValid() or can.components.inventoryitem.owner or not h:available(can)
            or inv.IsFull and inv:IsFull() then return end
        if can.components.finiteuses:GetUses()>0 then return can end
    end
    if (h:counts().ice or 0)<=(h.reserved and h:reserved("ice") or 0) then return end
    return can
end
local function fillPail(h,home,can)
    local uses,inv=can.components.finiteuses,h.actor.components.inventory
    if can.components.inventoryitem:GetGrandOwner()~=h.actor then
        return require("wicker_recovery").Take(h,can,function()
            return TheWorld.state.issummer and not canWithWater(h.actor)
        end,"RECOVER_FIRE_PAIL")
    end
    local function needed()
        return can:IsValid() and can.components.inventoryitem:GetGrandOwner()==h.actor and uses:GetUses()<Flinger.POURS
    end
    local ice=inv:FindItem(function(v) return v.prefab=="ice" and v.components.watersource~=nil and v:HasTag("watersource") end)
    if not ice then
        local stock=h:counts().ice or 0
        return h:fetch("ice",math.min(stock,Flinger.POURS-uses:GetUses()),needed)
    end
    local _,before=inv:Has("ice",1)
    return h:action(can,ACTIONS.FILL,ice,needed,function()
        local _,after=inv:Has("ice",1)
        return can:IsValid() and uses:GetUses()>0 and after<before
    end,"FILL_FIRE_PAIL")
end

-- A tuft burns 5 to 10 seconds after the first smoke. Two of them passed before
-- she looked up, and she reached it one second late (SV1). Smoke near her is
-- seen on the next frame.
function Flinger.WatchSmoke()
    local Burnable=require("components/burnable")
    if Burnable._wickerSmoke then return end
    Burnable._wickerSmoke=true
    local start=Burnable.StartWildfire
    Burnable.StartWildfire=function(self,...)
        local before=self.smoldering
        start(self,...)
        if self.smoldering and not before and TheWorld then TheWorld:PushEvent("wicker_smoke",{target=self.inst}) end
    end
end

-- A wildfire starts within 25 of a player and nowhere else. The one field no
-- machine reached was lost four times over (SV1), each time while she worked
-- 15 to 25 away: near enough to light it, too far to be there in the five
-- seconds its smoke gives her. While wildfires can start she is beside such a
-- plant or out of its range; chores in between wait for the evening.
Flinger.REACH,Flinger.SPARK=13,26
local STARTERS={"INLIMBO","FX","NOCLICK","fire","burnt","player","companion","wildfireprotected","fireimmune"}
function Flinger.WildfireHours()
    local w=TheWorld.state
    return w.issummer and w.isday and (w.wetness or 0)<=0 and (w.temperature or 0)>(TUNING.WILDFIRE_THRESHOLD or 80)-1
        and not TheWorld:HasTag("cave") or false
end
-- Keep the local spread buffer and include the registered home plots.
-- A pile of twigs in a plot just outside the circle smoked nine seconds
-- within reach of the can. Both the survey and the response ignored it.
local function yard() return require("wicker_home_range").StorageRadius+20 end
-- What the game lets catch by itself: goods, and a plant only once withered.
local function starts(v)
    local c=v.components
    if not c.burnable then return false end
    if c.pickable then return c.pickable.wildfirestarter==true or v:HasTag("withered") end
    if c.crop or c.growable then return false end
    return v:HasTag("structure") or v:HasTag("wall") or c.inventoryitem~=nil
end
uncovered=function(h,home)
    local now,seen=GetTime(),h.wildfireGoods
    if seen and now-seen.at<20 and now>=seen.at then return seen.list,seen.on,seen.range end
    local range,on=detectorRange()-1,{}
    -- An already running detector may cover a remote plot even when
    -- it lies outside our service route.
    local plots=require("wicker_home_range")
    for _,v in ipairs(plots.Entities(home,Flinger.Range(),{"INLIMBO","burnt"},{"hasemergencymode"},nil,detectorRange())) do
        if v.prefab=="firesuppressor" and v.components.machine and v.components.fueled
            and v.components.machine:IsOn() and not v.components.fueled:IsEmpty() then on[#on+1]=v:GetPosition() end
    end
    local list,wild={},{}
    for _,v in ipairs(plots.Entities(home,yard(),STARTERS)) do
        -- Vanilla wildfires can start on choppable trees even with a
        -- growable component. Include those in outlying home plots in
        -- the route check, without recalling her to fight every tree.
        local work=v.components.workable
        if v:HasTag("_combat") or work and work.GetWorkAction and work:GetWorkAction()==ACTIONS.CHOP
            and plots.InExtension(v:GetPosition()) then
            if v.components.burnable then wild[#wild+1]=v end
        elseif starts(v) then
            local p,safe=v:GetPosition(),false
            for _,m in ipairs(on) do if m:DistSq(p)<=range*range then safe=true break end end
            if not safe then list[#list+1]=p end
        end
    end
    h.wildfireGoods={at=now,list=list,on=on,range=range,wild=wild}
    return list,on,range
end
-- A plant out of every machine's reach in summer.
local function alone(h,home,v)
    if not home or not TheWorld.state.issummer or TheWorld:HasTag("cave") then return false end
    local p=v:GetPosition()
    if not require("wicker_home_range").Contains(home,p,yard()) then return false end
    local _,on,range=uncovered(h,home)
    for _,m in ipairs(on) do if m:DistSq(p)<=range*range then return false end end
    return true
end
-- Withered, it can catch by itself. Fed, it comes back and cannot wither until
-- it is next picked: one rotten berry a tuft closes the field to wildfire.
function Flinger.Tinder(h,home,v) return v:HasTag("withered") and alone(h,home,v) end
-- Ten rotten berries dropped singly in the fenced field caught by themselves,
-- and the grass and a cornstalk with them (SV1).
function Flinger.Loose(h,home,v)
    local ii=v.components.inventoryitem
    return ii~=nil and v.components.burnable~=nil and not ii.owner and ii.canbepickedup and not v:HasTag("NOCLICK") and alone(h,home,v)
end
-- So a fed one is left standing till autumn.
function Flinger.Keep(h,home,v)
    local p=v.components.pickable
    return p~=nil and p.protected_cycles~=nil and alone(h,home,v)
end
-- How many of the home's goods could catch while she stands at p, out of
-- every machine's reach and of hers.
function Flinger.Exposed(h,home,p)
    local n=0
    for _,q in ipairs(uncovered(h,home)) do
        local d=q:DistSq(p)
        if d>Flinger.REACH^2 and d<Flinger.SPARK^2 then n=n+1 end
    end
    return n
end
-- Native wildfires check a 25-unit circle around the player. An animal
-- behind a fence can ignite before the watering can is in range. A trip
-- can cross the circle even when both ends are clear. Allow moving away.
local function approaches(from,to,q,v,on)
    if require("wicker_raid").SegmentGap(from,to,q)>=math.min(25,q:Dist(from))-.01 then return false end
    if not v:HasTag("monster") then
        for _,m in ipairs(on) do if m:DistSq(q)<=detectorRange()^2 then return false end end
    end
    return true
end
-- Only an idle hostile in an outlying plot warrants calling her home.
-- For optional trips also check uncovered animals along the way, without
-- creating a competing return order for every passing insect.
function Flinger.WildfireReturn(h,home,p,from)
    if not home or not Flinger.WildfireHours() then return false end
    local _,on=uncovered(h,home)
    local range=require("wicker_home_range")
    for _,v in ipairs(h.wildfireGoods.wild) do
        if v:IsValid() and not v:HasTag("INLIMBO") and not v:HasTag("wildfireprotected")
            and not (v.components.combat and v.components.combat.target) then
            local q=v:GetPosition()
            local away=q:DistSq(home)
            local recall=v:HasTag("hostile") and q:DistSq(p)<Flinger.SPARK^2
                and away>(Flinger.SPARK+4)^2 and range.InExtension(q)
            if (recall or from and away>25^2 and range.Contains(home,q,range.StorageRadius)
                and approaches(from,p,q,v,on)) and GetTemperatureAtXZ(q.x,q.z)>TUNING.WILDFIRE_THRESHOLD then return true end
        end
    end
    return false
end
function Flinger.WildfireWatch(h,home)
    if not home or not Flinger.WildfireHours() then return end
    local post
    return function(p)
        post=post or Flinger.Exposed(h,home,home)
        return Flinger.WildfireReturn(h,home,p,h.actor and h.actor:GetPosition()) or Flinger.Exposed(h,home,p)>post+2
    end
end

local function hot(actor,p,but)
    for _,f in ipairs(TheSim:FindEntities(p.x,0,p.z,4,{"fire"},SMOKE)) do if f~=but then return true end end
    return false
end

-- Several things smoking together catch within a second or two of each other.
-- She put out one hat between the pots and burned with the rest (E05).
local function crowded(p,but)
    local n=0
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,5,{"smolder"},SMOKE)) do
        if v~=but then n=n+1 end
    end
    return n>=3
end

-- Filling a machine and smothering smoke are one task to her. A fence began to
-- smoke as she set off with the fuel; the walk went on, and eighteen seconds
-- later the field behind it burned (SV1).
Flinger.HandWork={SMOTHER_SMOKE=true,DOUSE_FIRE=true,EQUIP_FIRE_WATER=true,EQUIP_FIRE_LIGHT=true}
function Flinger.Overtakes(plan,action)
    return plan~=nil and (plan.kind=="smother" or plan.kind=="douse") and action~=nil
        and not Flinger.HandWork[action.wickerIntent or action.wickerStep]
end

-- As far as she may have walked since she saw it.
Flinger.SIGHT=45
Flinger.SMOTHER_FLOOR=8
-- A loose animal can be chosen by the native wildfire roll just like
-- dropped goods. Never follow it out of the yard or into someone's pack.
local function handTarget(v,home)
    local c=v.components
    local item=c.inventoryitem
    if item and item.owner then return false end
    local p=v:GetPosition()
    local range=require("wicker_home_range")
    if not c.health or v:HasTag("wall") then return range.Contains(home,p,yard()) end
    if not item or v:HasTag("hostile") or c.combat and c.combat.target then return false end
    return range.Contains(home,p,range.StorageRadius)
end
-- A single use of native SMOTHER with carried rot costs one unit instead
-- of three health. No trip to storage or change of equipment during smoke.
local function fireRot(h)
    local inv=h.actor.components.inventory
    if not inv or not inv.FindItem then return end
    local item=inv:FindItem(function(v)
        return v.prefab=="spoiled_food" and v.components.smotherer and v.components.stackable
            and not v.components.inventoryitem.islockedinslot
    end)
    if not item then return end
    if h.reserved and item.components.stackable:StackSize()<=require("robot/resource_spend").Hold(h,item.prefab) then return end
    return item
end
-- A splash does not extend native reach. Immediate pours stay available,
-- and actual fire damage still takes precedence over every hand action.
local function handApproach(actor,v,kind)
    return require("wicker_retreat").FireApproach(actor,v,kind=="douse" and ACTIONS.POUR_WATER or ACTIONS.SMOTHER)
end

-- A watering can displaces the torch. Check the approach while she
-- can still choose a head lamp or a different reachable fire.
local function fireAccess(h,v,kind)
    if not handApproach(h.actor,v,kind) then return false end
    if not TheWorld.state.isnight then return true end
    local slot=kind=="douse" and EQUIPSLOTS.HANDS or nil
    return require("wicker_dark").WorkAccess(h.actor,v,nil,slot,true,h)
end

function Flinger.ByHand(h,home,alarm)
    local a=h.actor
    local health=a.components and a.components.health
    if not home or not health or not health.currenthealth or TheWorld:HasTag("cave") or a:HasTag("playerghost") then return end
    -- With 15 health left she stood ten steps from a smoking tent until it and a
    -- crock pot had burned: no fire was hers to fight below 30 (SV1). Smothering
    -- costs 3, pouring water nothing.
    local smothers=health.currenthealth>Flinger.SMOTHER_FLOOR
    local here=a:GetPosition()
    -- The fire starts within 25 of her, and it runs: from fences 28 to 38 out it
    -- took the tufts three times while she sorted the chests (SV1). Fences and
    -- walls carry health like a creature, and were passed over for it.
    local best,near,can,rot
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,Flinger.SIGHT,nil,SMOKE,{"fire","smolder"})) do
        local b,p=v.components.burnable,v:GetPosition()
        -- Caught alight under her hand, it is refused as a failure, yet water
        -- still puts it out.
        if b and (not alarm or v==alarm.target and b:IsSmoldering()) and handTarget(v,home) then
            local kind,item
            -- Water reaches over a fence from the clear side and covers
            -- adjacent objects. Prefer rot for an isolated open target.
            if can==nil then can=canWithWater(a) or false end
            local close=h:available(v)
            local pour=can and (close or h.smothering==v and b:IsBurning() or h:available(v,"DOUSE_FIRE"))
            if pour and (alarm or not close or v.components.health or v:HasTag("structure") or v:HasTag("wall") or crowded(p,v)) then
                kind,item="douse",can
            -- A loose item may sit against the wire. Check the smothering
            -- position just like a pour, using SMOTHER's shorter reach.
            elseif not alarm and b:IsSmoldering() and (close or h:available(v,"SMOTHER_SMOKE"))
                and not hot(a,p,v) and not crowded(p,v) then
                if rot==nil then rot=fireRot(h) or false end
                if rot or smothers then kind,item="smother",rot or nil end
            end
            if not kind and pour then kind,item="douse",can end
            -- Smoke before flame: the flame has had what it stands on.
            local d=here:Dist(p)+(b:IsBurning() and 12 or 0)
            if kind and (not near or d<near) then
                local lit,lamp=fireAccess(h,v,kind)
                if lit or lamp then
                    best,near={kind=kind,target=v,item=item,urgent=true,
                        closeSmoke=b:IsSmoldering() and d<=Flinger.REACH},d
                end
            end
        end
    end
    return best
end

local function runningTime(v)
    local f=v.components.fueled
    local rate=(f.rate or 1)*(f.rate_modifiers and f.rate_modifiers:Get() or 1)
    return f.maxfuel and f:GetPercent()*f.maxfuel/rate or 0
end

-- A routine daytime refill called the guard back across the fence with
-- 253 seconds left. While deployed, reserve the warning, late arrivals
-- and a trip back to storage. Smoke still gets immediate attention.
local function watchNeed(v)
    local wave=TheWorld.components.hounded
    if not wave or not require("wicker_raid_response").Wave() then return end
    if v.components.fueled:IsEmpty() then return true end
    if not v.components.machine:IsOn() or fireNear(v) then return end
    local warning=wave:GetWarning() and wave.GetTimeToAttack and wave:GetTimeToAttack() or 0
    return runningTime(v)<warning+Flinger.HOUND_HOLD+TUNING.SEG_TIME
end

-- A fixed five percent lasted only through the night, without dusk
-- or the first trip back to storage. The native clock has no duration
-- for the current phase, so during day use the fraction of the day left.
local function shortRun(v)
    local watch=watchNeed(v)
    if watch~=nil then return watch end
    local w,f=TheWorld.state,v.components.fueled
    local clock=TheWorld.net and TheWorld.net.components.clock
    -- Use the same daytime reserve for dispatch and fuel selection. Two
    -- machines ran dry during one vine fight after the first storage trip.
    if w.isday and f:GetPercent()<(w.issummer and Flinger.RESERVE or .05) then return true end
    if not w.issummer or not v.components.machine:IsOn() or not f.maxfuel or not clock then return false end
    local dawn=w.isday and (1-w.time)*TUNING.TOTAL_DAY_TIME or clock:GetTimeUntilPhase("day")
    local reserve=dawn+TUNING.SEG_TIME
    return reserve<=f.maxfuel*Flinger.RESERVE and runningTime(v)<reserve
end

-- A machine that is dry in the fire season, or off beside a fire, comes before
-- meals and cooling. One stood empty for four days with 300 twigs in the
-- chests, the other was off for the cold pit, and she stoked that pit while
-- 65 bushes burned (E05).
function Flinger.Urgent(h,home)
    if Flinger.ByHand(h,home) then return true end
    if blaze(h,home) then return true end
    if not home or not TUNING.FIRE_DETECTOR_RANGE or TheWorld:HasTag("cave") then return false end
    local sparks=sparkRisk(home)
    if not TheWorld.state.issummer and not sparks then return false end
    for _,v in ipairs(atHome(home)) do
        local m,fuel=v.components.machine,v.components.fueled
        if h:available(v) and (not m:IsOn() and m:CanInteract() and (fireNear(v) or summerWatch() and not fuel:IsEmpty())
            or shortRun(v) and lit(h,v)) then return true end
    end
    return false
end

-- Outside summer the machine waits for its fuel: she gave it the last
-- charcoal of the home in a wet spring, at 7 degrees, and froze beside the
-- dead pit (E05).
local BURNS={log=45,charcoal=45,twigs=15,cutgrass=15,pinecone=15}
Flinger.HEARTH_FUEL=600
needyHearth=function(h)
    if TheWorld.state.issummer then return false end
    local t=h.actor.components.temperature
    if t and t:GetCurrent()<15 then return true end
    local counts=h.counts and h:counts()
    if not counts then return false end
    local total=0
    for name,n in pairs(BURNS) do total=total+n*(counts[name] or 0) end
    return total<Flinger.HEARTH_FUEL
end

-- Fuel starts the machine. In autumn, the hounds gone, she switched it off,
-- found it below a third, fed it, and switched it off again: 143 handfuls of
-- twigs and grass in six days, and no wood for the winter (SV1). Outside the
-- fire season one that is needed now gets a day's worth, any other none.
Flinger.OFF_SEASON,Flinger.RESERVE=.2,.12
function Flinger.Low(v,critical)
    local f=v.components.fueled
    local goal=critical and Flinger.RESERVE or season() and .35 or Flinger.OFF_SEASON
    local missing=goal-f:GetPercent()
    if missing>0 then return f.maxfuel and missing*f.maxfuel or true end
end

-- An urgent machine takes any safe fuel first. If every source is
-- guarded, waiting for its tank to recover would deadlock the refill.
function Flinger.CanWait(v,onlySource)
    return TheWorld.state.isday and (onlySource or not Flinger.Low(v,true) and not shortRun(v))
        and not packAbout() and not fireNear(v)
end

-- A working tank can wait for cooler hours. Check both legs of the
-- actual delivery, including the walk from the supply chest to the tank.
function Flinger.SupplySafe(h,home,v,source)
    if not home or not Flinger.WildfireHours() or not v.components.machine:IsOn() then return true end
    local from,to=h.actor:GetPosition(),v:GetPosition()
    if source and Flinger.WildfireReturn(h,home,source,from)
        or Flinger.WildfireReturn(h,home,to,source or from) then
        return not Flinger.CanWait(v,false)
    end
    return true
end

local function refillNeed(h,home,v,critical)
    if needyHearth(h) or not (season() or wanted(h,home,v)) then return end
    local low=Flinger.Low(v,critical)
    if not low or not threatens(h,v) and dousesHearth(h,v,firePack() or nil) then return end
    local watch=watchNeed(v)
    if watch~=nil then
        if watch and not standby(h,v) then return low end
        return
    end
    if not TheWorld.state.issummer then return low end
    if TheWorld.state.isday then
        if Flinger.SupplySafe(h,home,v) then return low end
        return
    end
    if fireNear(v) then return low end
    -- Adding fuel wakes a stopped machine. Only sustain one already
    -- running, with a safe approach, and recheck before each charge.
    if shortRun(v) and lit(h,v) and not standby(h,v) then return Flinger.Low(v,true) end
end

-- Only a machine that needs service can extend home defense. The
-- combat worker still decides whether the blocking plant may be cut.
function Flinger.BlockedBy(home,machine,plant)
    if not home or not machine or not machine:IsValid() or not season() then return false end
    local p=machine:GetPosition()
    return p:DistSq(home)<=Flinger.Range()^2 and services(home,machine)
        and Flinger.Low(machine)
        and p:DistSq(plant:GetPosition())<=TUNING.LUNARTHRALL_PLANT_RANGE^2
end

function Flinger.Plan(h,home,refuel,rows,critical,needsCover)
    h.blockedFlinger=nil
    local hand=Flinger.ByHand(h,home)
    if hand then
        -- A spreading fire outside the yard can keep producing new smoke
        -- faster than she can walk. Finish one urgent delivery protecting
        -- the edge before chasing it. Never postpone smoke within reach.
        if not hand.closeSmoke and TheWorld.state.issummer and TheWorld.state.isday
            and h.flingerLoad and h:held(h.flingerLoad.name) then
            local v=h.flingerLoad.fire
            if v:IsValid() and services(home,v) and runningTime(v)<2*TUNING.SEG_TIME
                and h:available(v) and fireNear(v,2) and refillNeed(h,home,v,true)
                and refuel(h,v,false,false,nil,true) then
                hand={kind="fuel",target=v,urgent=true,critical=true}
            end
        end
        if rows then rows[1]=hand end
        return hand
    end
    if not home or not due(h,home) or TheWorld:HasTag("cave") then return end
    local existing=atHome(home)
    local pail=firePail(h,home,existing)
    h.pail=pail
    if pail then
        local row={kind="pail",target=pail}
        if rows then rows[#rows+1]=row end
        return row
    end
    local watching=false
    for _,v in ipairs(existing) do
        if v.components.machine:IsOn() then watching=true end
        local fuel,machine=v.components.fueled,v.components.machine
        if not h:available(v) then
            if season() and Flinger.Low(v,critical) and not standby(h,v)
                and require("wicker_brightshade").Near(v:GetPosition()) then h.blockedFlinger=v end
        elseif lit(h,v) then
            if not fuel:IsEmpty() and not machine:IsOn() and machine:CanInteract() and wanted(h,home,v) and not standby(h,v) then
                if not rows then return {kind="on",target=v} end
                rows[#rows+1]={kind="on",target=v}
            end
            -- Fuel starts the machine, and it puts out the fire she sees by.
            if refillNeed(h,home,v,critical) and refuel(h,v,true,false,nil,true) then
                if not rows then return {kind="fuel",target=v,critical=critical} end
                rows[#rows+1]={kind="fuel",target=v,critical=critical}
            elseif idle(h,home,v) then
                -- Each native fuel charge wakes the machine. Rest once
                -- at the end of a refill, never between two charges.
                if not rows then return {kind="off",target=v} end
                rows[#rows+1]={kind="off",target=v}
            end
        end
    end
    -- A machine with a third of a tank stood off while she tried to top up the
    -- one that ran, and the grass beside it burned with fifty plants (SV1). The
    -- switch costs nothing: every full one is on before any is filled.
    if rows and TheWorld.state.issummer then
        local on,filling=false,{}
        for _,row in ipairs(rows) do
            if row.kind=="on" then on=true
            elseif row.kind=="fuel" and not row.target.components.fueled:IsEmpty() then filling[row]=true end
        end
        if on then
            for i=#rows,1,-1 do if filling[rows[i]] then table.remove(rows,i) end end
        end
    end
    if firePack() and watching then h.stormWatch=true end
    if not season() and not watching and not firePack() and not storm(h,home,true) then h.stormWatch=nil end
    local pack=rows and rows[1] and packAbout()
    -- Use the last daylight before summer while she can still reach
    -- the empty tank. Only rank admitted jobs: no alarm overriding the
    -- hearth, the last meal or a cold rescue just because it is spring.
    local early=not critical and not TheWorld.state.issummer and season() and TheWorld.state.isday
    if rows and rows[1] and (pack or early or Flinger.Urgent(h,home)) then
        -- Only the work that answers it: start one beside the fire, fill a dry one.
        local pressing,first,nearby={}
        for _,row in ipairs(rows) do
            local v=row.target
            if row.kind=="on" and (pack or summerWatch()) or (row.kind=="on" or row.kind=="fuel") and fireNear(v) then
                pressing[#pressing+1]=row
            elseif row.kind=="fuel" and shortRun(v) then
                if not first or runningTime(v)<runningTime(first.target) then first=row end
                if h.actor:GetPosition():DistSq(v:GetPosition())<=4^2
                    and (not nearby or runningTime(v)<runningTime(nearby.target)) then nearby=row end
            end
        end
        if #pressing==0 and first then
            -- Eleven servings of rot led to eleven crossings between two
            -- low tanks. Stay for the reserve if the next trip can wait.
            pressing[1]=nearby and nearby~=first and runningTime(first.target)>2*TUNING.SEG_TIME and nearby or first
        end
        if #pressing>0 then
            for i=#rows,1,-1 do rows[i]=nil end
            for i,row in ipairs(pressing) do row.urgent=true;rows[i]=row end
        end
    end
    -- Only after pack, smoke and fuel alarms have been ranked. A pending
    -- torch change is insufficient proof of coverage for a routine refill.
    if rows and needsCover and (TheWorld.state.isnight or TheWorld.state.isdusk) then
        for i=#rows,1,-1 do
            local row=rows[i]
            if not row.urgent and h.actor:GetPosition():DistSq(row.target:GetPosition())>4
                and not require("wicker_dark").WorkAccess(h.actor,row.target,nil,nil,true,h,true) then
                table.remove(rows,i)
            end
        end
    end
    return rows and rows[1]
end

function Flinger.Work(h,home,plan,refuel)
    local function summer()
        local current=home
        if h.currentHome then current=h.currentHome() end
        return due(h,home) and current and current:DistSq(home)<1
    end
    if plan.kind=="smother" or plan.kind=="douse" then
        local v,item=plan.target,plan.item
        local function alight()
            local b=v:IsValid() and v.components.burnable
            return b and (b:IsSmoldering() or plan.kind=="douse" and b:IsBurning()) or false
        end
        local function needed()
            if not alight() or not handTarget(v,home) or plan.guard and not plan.guard()
                or not handApproach(h.actor,v,plan.kind) then return false end
            if item and (not item:IsValid() or item.components.inventoryitem.islockedinslot
                or item.components.inventoryitem:GetGrandOwner()~=h.actor) then return false end
            if plan.kind=="douse" then
                return item and item.components.finiteuses:GetUses()>0
            end
            return (item~=nil or h.actor.components.health.currenthealth>Flinger.SMOTHER_FLOOR)
                and not hot(h.actor,v:GetPosition(),v) and not crowded(v:GetPosition(),v)
        end
        if not needed() then return false end
        local lit,lamp=fireAccess(h,v,plan.kind)
        if not lit then
            if not lamp then return false end
            return h:inventoryAction(lamp,ACTIONS.EQUIP,needed,"EQUIP_FIRE_LIGHT")
        end
        if plan.kind=="smother" then
            local before=item and item.components.stackable:StackSize()
            h.smothering=v
            return h:action(v,ACTIONS.SMOTHER,item,needed,function()
                return v:IsValid() and not alight() and not v.components.burnable:IsBurning()
                    and (not item or (item:IsValid() and item.components.stackable:StackSize() or 0)==before-1)
            end,"SMOTHER_SMOKE")
        end
        -- The game offers the pouring only for a can in the hand.
        local eq=item.components.equippable
        if eq and not eq:IsEquipped() then return h:inventoryAction(item,ACTIONS.EQUIP,needed,"EQUIP_FIRE_WATER") end
        local pour=BufferedAction(h.actor,v,ACTIONS.POUR_WATER,item)
        pour.wickerStep="DOUSE_FIRE"
        h.smothering=nil
        pour.validfn=needed
        local uses=item.components.finiteuses
        local before=uses:GetUses()
        -- A fire drop removes itself synchronously on Extinguish. Neither
        -- its natural expiry nor a lost structure proves a successful pour.
        local removedOnDouse=v.Remove~=nil and v.components.burnable.onextinguish==v.Remove
        pour:AddSuccessAction(function()
            local out=v:IsValid() and not alight() or removedOnDouse and not v:IsValid()
            pour.wickerEffect=uses:GetUses()==before-1 and out
        end)
        h.submit(pour,function() h:failed(v) end)
        return true
    end
    if plan.kind=="pail" then return fillPail(h,home,plan.target) end
    if plan.kind~="fuel" and plan.kind~="on" and plan.kind~="off" then return false end
    local v=plan.target
    if not v:IsValid() or not h:available(v) or not lit(h,v)
        or plan.kind=="on" and not wanted(h,home,v) then return false end
    if plan.kind=="off" then
        return h:action(v,ACTIONS.TURNOFF,nil,function() return summer() and v:IsValid() and idle(h,home,v) end,
            function() return v:IsValid() and not v.components.machine:IsOn() end,"FLINGER_REST")
    end
    local function needed()
        if not summer() or not v:IsValid() or not h:available(v) or v:HasOneOfTags("burnt","INLIMBO") then return false end
        if plan.kind=="fuel" then
            return refillNeed(h,home,v,plan.critical)
        end
        return not v.components.fueled:IsEmpty() and not v.components.machine:IsOn() and v.components.machine:CanInteract()
            and wanted(h,home,v) and not standby(h,v)
    end
    if plan.kind=="fuel" then return refuel(h,v,true,false,needed) end
    if not season() then h.stormWatch=true end
    return h:action(v,ACTIONS.TURNON,nil,needed,function() return v:IsValid() and v.components.machine:IsOn() end)
end
return Flinger
