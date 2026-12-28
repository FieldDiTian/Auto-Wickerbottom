local Flinger={}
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

-- Four machines stood in a square about the winter home. The fourth, 31 from
-- its middle, was past the storage line: never fed, never on, and the lot
-- eleven steps from it burned on the third day of summer (SV1).
Flinger.BEYOND=10
function Flinger.Range() return require("wicker_home_range").StorageRadius+Flinger.BEYOND end

-- An active flinger empties a burning endothermic pit with one snowball.
-- Standby retains the native emergency response to a fire in the settlement.
local hearths={firepit=true,campfire=true,coldfirepit=true,coldfire=true}
-- The same snowball puts out the fire she sees by. Switched on at dusk, the
-- machine left her in the dark beside it on two evenings running (E05).
local function nightFire(h,pit)
    if TheWorld.state.isday or not hearths[pit.prefab] then return false end
    return require("wicker_dark").WornLightSeconds(h.actor)<60
end

local function coolingAtPit(h,machine,pit,lighting)
    local detector=machine.components.firedetector
    if not detector or detector:IsEmergency() or not pit or not pit:IsValid()
        or not machine:IsNear(pit,detector.range) or not h.actor:IsNear(pit,28) then return false end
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
function Flinger.Covers(p)
    local range=TUNING.FIRE_DETECTOR_RANGE or 15
    for _,v in ipairs(machines(p,range+1)) do
        if v.components.machine:IsOn() and not v.components.fueled:IsEmpty() then return true end
    end
    return false
end

function Flinger.PauseForPit(h,pit,inspect,lighting)
    if not (TheWorld.state.issummer or lighting) or not TUNING.FIRE_DETECTOR_RANGE or not lighting and pit.prefab~="coldfirepit" then return false end
    for _,v in ipairs(machines(pit:GetPosition())) do
        local m=v.components.machine
        local function needed() return v:IsValid() and m:IsOn() and m:CanInteract() and coolingAtPit(h,v,pit,lighting) end
        if h:available(v) and needed() and (inspect or h:action(v,ACTIONS.TURNOFF,nil,needed,function()
                if m:IsOn() then return false end
                -- Its glow went with it: the pit comes next, dark or not.
                h.actor._wickerKindle={pit=pit,untilTime=GetTime()+4}
                return true
            end,"FLINGER_STANDBY_FOR_COOLING")) then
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
function Flinger.Alarm(h,home)
    if not home or not TheWorld.state.issummer or not TUNING.FIRE_DETECTOR_RANGE or TheWorld:HasTag("cave") then return false end
    for _,v in ipairs(machines(home,Flinger.Range())) do
        local m,detector=v.components.machine,v.components.firedetector
        local function needed()
            if not v:IsValid() or m:IsOn() or not m:CanInteract() or v.components.fueled:IsEmpty() or not detector then return false end
            local p=v:GetPosition()
            for _,f in ipairs(TheSim:FindEntities(p.x,0,p.z,detector.range,nil,{"INLIMBO","FX","burnt","campfire"},{"fire","smolder"})) do
                local b=f.components.burnable
                if b and (b:IsBurning() or b:IsSmoldering()) and not f:HasTag("player") then return true end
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
local function storm(h,home,running) return not TheWorld.state.issummer and require("wicker_lightning").Storm(h,home,running) or false end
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
local function packAbout() return strayFire() or waveAbout() end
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
    if packAbout() then return true end
    return w.isday and (w.wetness or 0)<=0 and (w.temperature or 100)>(TUNING.WILDFIRE_THRESHOLD or 80)-(running and 10 or 6)
end

local function fireNear(v,least)
    local p,n=v:GetPosition(),0
    for _,f in ipairs(TheSim:FindEntities(p.x,0,p.z,(TUNING.FIRE_DETECTOR_RANGE or 15)+5,nil,{"INLIMBO","FX","burnt","campfire","player"},{"fire","smolder"})) do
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
    for _,pit in ipairs(TheSim:FindEntities(p.x,0,p.z,TUNING.FIRE_DETECTOR_RANGE or 15,{"campfire"},{"INLIMBO","burnt"})) do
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
    return not (TheWorld.state.isautumn and waveAbout()) and dousesHearth(h,v,burning)
end

-- Lightning in that storm lights a bush now and then. She switched the machine
-- on for each one, and each time it was her hearth that went out (E05). In the
-- rain a single flame does not travel: only a real blaze is worth the hearth.
Flinger.BLAZE=3
local function threatens(h,v)
    return fireNear(v,(TheWorld.state.israining or TheWorld.state.iswinter) and chillsHearth(h,v) and Flinger.BLAZE or nil)
end

-- After nightfall the machine is worth no walk into the dark. She turned back
-- to the light once a second for half a minute, then died beside it (E05).
local function lit(h,v)
    if not TheWorld.state.isnight then return true end
    local Dark=require("wicker_dark")
    return Dark.AmbientLit(h.actor) or Dark.CanReachWithLight(h.actor,v:GetPosition())
end

-- Fire keeps no calendar. In winter a giant's corpse burned in the yard: three
-- things alight became 26 while she fetched bananas beside a full machine, and
-- five cookpots were gone (SV1).
blaze=function(h,home)
    if not home or TheWorld.state.issummer or not TUNING.FIRE_DETECTOR_RANGE or TheWorld:HasTag("cave") then return false end
    for _,v in ipairs(machines(home,Flinger.Range())) do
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
    if TheWorld.state.isnight and not chillsHearth(h,v,true) then return false end
    local machine,detector=v.components.machine,v.components.firedetector
    return machine:IsOn() and machine:CanInteract() and (chillsHearth(h,v) or not fireHours(h,home,true))
        and not (detector and detector:IsEmergency()) and not threatens(h,v)
end

local function wanted(h,home,v) return fireHours(h,home) and not chillsHearth(h,v) or threatens(h,v) end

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
local function firePail(h,home)
    local w=TheWorld.state
    if not w.issummer or not h.counts or not h.fetch or not h.actor.components.inventory then return end
    if #machines(home,Flinger.Range())>0 then return end
    local can=h.actor.components.inventory:FindItem(function(v)
        return v:HasTag("wateringcan") and v.components.finiteuses~=nil and v.components.fillable~=nil
            and not v.components.inventoryitem.islockedinslot
    end)
    if not can or can.components.finiteuses:GetUses()>=2 or not h:available(can) then return end
    if (h:counts().ice or 0)<1 then return end
    return can
end
local function fillPail(h,home,can)
    local uses,inv=can.components.finiteuses,h.actor.components.inventory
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
local STARTERS={"INLIMBO","FX","NOCLICK","fire","burnt","player","companion","wildfireprotected","fireimmune","tree","_combat"}
function Flinger.WildfireHours()
    local w=TheWorld.state
    return w.issummer and w.isday and (w.wetness or 0)<=0 and (w.temperature or 0)>(TUNING.WILDFIRE_THRESHOLD or 80)-1
        and not TheWorld:HasTag("cave") or false
end
-- The yard and the fenced fields round it, as far as ByHand looks.
local function yard() return require("wicker_home_range").StorageRadius+20 end
-- What the game lets catch by itself: goods, and a plant only once withered.
local function starts(v)
    local c=v.components
    if not c.burnable then return false end
    if c.pickable then return c.pickable.wildfirestarter==true or v:HasTag("withered") end
    if c.crop or c.growable then return false end
    return v:HasTag("structure") or v:HasTag("wall") or c.inventoryitem~=nil
end
local function uncovered(h,home)
    local now,seen=GetTime(),h.wildfireGoods
    if seen and now-seen.at<20 and now>=seen.at then return seen.list,seen.on,seen.range end
    local range,on=(TUNING.FIRE_DETECTOR_RANGE or 15)-1,{}
    for _,v in ipairs(machines(home,Flinger.Range())) do
        if v.components.machine:IsOn() and not v.components.fueled:IsEmpty() then on[#on+1]=v:GetPosition() end
    end
    local list={}
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,yard(),nil,STARTERS)) do
        if starts(v) then
            local p,safe=v:GetPosition(),false
            for _,m in ipairs(on) do if m:DistSq(p)<=range*range then safe=true break end end
            if not safe then list[#list+1]=p end
        end
    end
    h.wildfireGoods={at=now,list=list,on=on,range=range}
    return list,on,range
end
-- A plant out of every machine's reach in summer.
local function alone(h,home,v)
    if not home or not TheWorld.state.issummer or TheWorld:HasTag("cave") then return false end
    local p=v:GetPosition()
    if p:DistSq(home)>yard()^2 then return false end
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
-- nil outside those hours; else whether a chore at p leaves more to the fire
-- than her post by the hearth does.
function Flinger.WildfireWatch(h,home)
    if not home or not Flinger.WildfireHours() then return end
    local post
    return function(p)
        post=post or Flinger.Exposed(h,home,home)
        return Flinger.Exposed(h,home,p)>post+2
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
local HANDWORK={SMOTHER_SMOKE=true,DOUSE_FIRE=true,EQUIP_FIRE_WATER=true}
function Flinger.Overtakes(plan,action)
    return plan~=nil and (plan.kind=="smother" or plan.kind=="douse") and action~=nil and not HANDWORK[action.wickerStep]
end

-- As far as she may have walked since she saw it.
Flinger.SIGHT=45
Flinger.SMOTHER_FLOOR=8
function Flinger.ByHand(h,home)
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
    local range=require("wicker_home_range").StorageRadius+20
    local best,near,can
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,Flinger.SIGHT,nil,SMOKE,{"fire","smolder"})) do
        local b,p=v.components.burnable,v:GetPosition()
        -- Caught alight under her hand, it is refused as a failure, yet water
        -- still puts it out.
        if b and p:DistSq(home)<=range^2 and (h:available(v) or h.smothering==v and b:IsBurning()) and not (v.components.inventoryitem and v.components.inventoryitem.owner)
            and (not v.components.health or v:HasTag("wall")) then
            local kind,item
            if smothers and b:IsSmoldering() and not hot(a,p,v) and not crowded(p,v) then kind="smother"
            else
                if can==nil then can=canWithWater(a) or false end
                if can then kind,item="douse",can end
            end
            -- Smoke before flame: the flame has had what it stands on.
            local d=here:Dist(p)+(kind=="douse" and 12 or 0)
            if kind and (not near or d<near) then best,near={kind=kind,target=v,item=item,urgent=true},d end
        end
    end
    return best
end

-- A machine that is dry in the fire season, or off beside a fire, comes before
-- meals and cooling. One stood empty for four days with 300 twigs in the
-- chests, the other was off for the cold pit, and she stoked that pit while
-- 65 bushes burned (E05).
function Flinger.Urgent(h,home)
    if Flinger.ByHand(h,home) then return true end
    if blaze(h,home) then return true end
    if not home or not TheWorld.state.issummer or not TUNING.FIRE_DETECTOR_RANGE or TheWorld:HasTag("cave") then return false end
    for _,v in ipairs(machines(home,Flinger.Range())) do
        local m,fuel=v.components.machine,v.components.fueled
        if not m:IsOn() and m:CanInteract() and fireNear(v) then return true end
        if TheWorld.state.isday and fuel:GetPercent()<.05 then return true end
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
Flinger.OFF_SEASON=.2
local function hungry(h,home,v,critical)
    local left=v.components.fueled:GetPercent()
    if season() then return left<(critical and .12 or .35) end
    return left<(critical and .12 or Flinger.OFF_SEASON) and wanted(h,home,v)
end

local function fillable(h,v)
    return not needyHearth(h) and (threatens(h,v) or not dousesHearth(h,v,firePack() or nil))
end

function Flinger.Plan(h,home,refuel,rows,critical)
    local hand=Flinger.ByHand(h,home)
    if hand then
        if rows then rows[1]=hand end
        return hand
    end
    if not home or not due(h,home) or TheWorld:HasTag("cave") then return end
    local pail=firePail(h,home) or h.pail and h.pail:IsValid() and h.pail.components.finiteuses:GetUses()<Flinger.POURS
        and TheWorld.state.issummer and h.counts and (h:counts().ice or 0)>0 and h.pail or nil
    h.pail=pail
    if pail then
        local row={kind="pail",target=pail}
        if rows then rows[#rows+1]=row end
        return row
    end
    local existing=machines(home,Flinger.Range())
    local watching=false
    for _,v in ipairs(existing) do
        if v.components.machine:IsOn() then watching=true end
        local fuel,machine=v.components.fueled,v.components.machine
        if h:available(v) and lit(h,v) then
            if idle(h,home,v) then
                if not rows then return {kind="off",target=v} end
                rows[#rows+1]={kind="off",target=v}
            end
            if not fuel:IsEmpty() and not machine:IsOn() and machine:CanInteract() and wanted(h,home,v) and not standby(h,v) then
                if not rows then return {kind="on",target=v} end
                rows[#rows+1]={kind="on",target=v}
            end
            -- Fuel starts the machine, and it puts out the fire she sees by.
            if fillable(h,v) and hungry(h,home,v,critical) and (TheWorld.state.isday or not TheWorld.state.issummer or fireNear(v)) and refuel(h,v,true,false,nil,true) then
                if not rows then return {kind="fuel",target=v} end
                rows[#rows+1]={kind="fuel",target=v}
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
    if rows and rows[1] and (pack or Flinger.Urgent(h,home)) then
        -- Only the work that answers it: start one beside the fire, fill a dry one.
        local pressing={}
        for _,row in ipairs(rows) do
            local v=row.target
            if row.kind=="on" and (pack or fireNear(v)) or row.kind=="fuel" and (v.components.fueled:GetPercent()<.05 or fireNear(v)) then
                row.urgent=true
                pressing[#pressing+1]=row
            end
        end
        if #pressing>0 then
            for i=#rows,1,-1 do rows[i]=nil end
            for i,row in ipairs(pressing) do rows[i]=row end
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
            return alight() and (item or not hot(h.actor,v:GetPosition(),v) and not crowded(v:GetPosition(),v)) and (not item or item:IsValid() and item.components.finiteuses:GetUses()>0
                and item.components.inventoryitem:GetGrandOwner()==h.actor)
        end
        if not item then
            h.smothering=v
            return h:action(v,ACTIONS.SMOTHER,nil,needed,function() return v:IsValid() and not alight() end,"SMOTHER_SMOKE")
        end
        -- The game offers the pouring only for a can in the hand.
        local eq=item.components.equippable
        if eq and not eq:IsEquipped() then return h:inventoryAction(item,ACTIONS.EQUIP,needed,"EQUIP_FIRE_WATER") end
        if not needed() then return false end
        local pour=BufferedAction(h.actor,v,ACTIONS.POUR_WATER,item)
        pour.wickerStep="DOUSE_FIRE"
        h.smothering=nil
        pour.validfn=needed
        pour:AddSuccessAction(function() pour.wickerEffect=not alight() end)
        h.submit(pour,function() h:failed(v) end)
        return true
    end
    if plan.kind=="pail" then return fillPail(h,home,plan.target) end
    if plan.kind~="fuel" and plan.kind~="on" and plan.kind~="off" then return false end
    local v=plan.target
    if not lit(h,v) then return false end
    if plan.kind=="off" then
        return h:action(v,ACTIONS.TURNOFF,nil,function() return summer() and v:IsValid() and idle(h,home,v) end,
            function() return v:IsValid() and not v.components.machine:IsOn() end,"FLINGER_REST")
    end
    local function needed()
        if not summer() or not v:IsValid() or v:HasOneOfTags("burnt","INLIMBO") then return false end
        if plan.kind=="fuel" then
            return fillable(h,v) and hungry(h,home,v) and (TheWorld.state.isday or not TheWorld.state.issummer or fireNear(v))
        end
        return not v.components.fueled:IsEmpty() and not v.components.machine:IsOn() and v.components.machine:CanInteract()
            and wanted(h,home,v) and not standby(h,v)
    end
    if plan.kind=="fuel" then return refuel(h,v,true,false,needed) end
    if not season() then h.stormWatch=true end
    return h:action(v,ACTIONS.TURNON,nil,needed,function() return v:IsValid() and v.components.machine:IsOn() end)
end
return Flinger
