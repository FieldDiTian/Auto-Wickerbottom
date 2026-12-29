-- Local growls and live giants can interrupt work before the bot takes a hit.
-- Store only positions and world time; native entities are observed again on load.
local Raid={}
local timers={deerclops="deerclops_timetoattack",bearger="bearger_timetospawn"}
local wreckers={deerclops=true,mutateddeerclops=true,bearger=true,mutatedbearger=true}
local epic={"epic"}
local exclude={"INLIMBO","FX","playerghost"}
local quiet=12
-- The timer runs out as the giant lands, a screen away and out of her sight.
-- Hungry at 37% she took that second for the all-clear, walked home, and it
-- came in behind her half a minute later (SV1).
local LANDING=45
local SIGHT=16
-- ReleaseHassler puts the giant 40 from her and hands it the nearest structure
-- within 40 of her as the base to wreck. With none, it never goes for the home.
-- Waiting 56 from the hearth she stood within 40 of the outer chests, or had
-- gone back in: four homes of four were smashed on its first evening (SV1).
-- So stand where neither she nor the giant can reach the outermost building.
local extent={}
local function survey(center)
    local t=GetTime and GetTime() or 0
    if extent.at and t>=extent.at and t-extent.at<30 and extent.x==center.x and extent.z==center.z then return extent end
    local range=require("wicker_home_range")
    local far,list=range.StorageRadius,{}
    if TheSim and TheSim.FindEntities then
        for _,v in ipairs(range.Entities(center,range.StorageRadius+17,{"INLIMBO","FX","wall"},{"structure"})) do
            local p=v:GetPosition()
            if v:HasTag("structure") then list[#list+1]=p end
            if center:Dist(p)<=range.StorageRadius+17 then far=math.max(far,center:Dist(p)) end
        end
    end
    extent={at=t,x=center.x,z=center.z,far=far,list=list}
    return extent
end
local function outermost(center) return survey(center).far end
-- How far p lies from the nearest building of the home, its far plots included.
local function buildingGap(p,center)
    local gap=math.max(0,p:Dist(center)-require("wicker_home_range").StorageRadius/2)
    for _,q in ipairs(survey(center).list) do gap=math.min(gap,p:Dist(q)) end
    return gap
end
Raid.BuildingGap=buildingGap
-- Any structure within 40 of her will do for its base, a pig's house as well as
-- hers. She waited 78 from home, 29 from one: the Deerclops landed between her
-- and the hearth, went for the nearest thing to break and took the forge (SV1).
local function wildGap(p)
    local lure=PLAYER_CAMERA_SEE_DISTANCE+4
    local gap=lure
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,lure,{"structure"},{"INLIMBO","FX","wall"})) do
        gap=math.min(gap,p:Dist(v:GetPosition()))
    end
    return gap-lure
end
function Raid.Timed(kind) return timers[kind]~=nil end
local function openGround() return PLAYER_CAMERA_SEE_DISTANCE+TUNING.DEERCLOPS_AOE_RANGE+4 end
-- It lands 40 from her on any side, and whatever stands within ten of it there
-- gives it the nearest building within 40 of that for its base. From a post 75
-- out it came down 25 from the pots, and had two of them before she had run
-- across (SV1). So the landing too must be out of reach, where there is land.
Raid.LANDING_ROOM=34
local function landingRoom()
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local raid=owner and owner.retreat and owner.retreat.raid
    if not raid or raid.kind~="deerclops" or raid.closeGround or Raid.Landed(raid) then return 0 end
    return Raid.LANDING_ROOM
end
local function stagingDistance(center)
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local raid=owner and owner.retreat and owner.retreat.raid
    if not center or not raid or not timers[raid.kind] or not raid.guardHome then return PLAYER_CAMERA_SEE_DISTANCE+SIGHT end
    return outermost(center)+PLAYER_CAMERA_SEE_DISTANCE+TUNING.DEERCLOPS_AOE_RANGE+4
end
Raid.StagingDistance=stagingDistance
function Raid.Outside(plan,p,margin)
    local range=require("wicker_home_range")
    return plan.home and not range.Contains(plan.home,p,range.StorageRadius,margin)
end

-- An emergency light at the edge can be used for warmth. Only a full
-- outdoor circle gives the defender room to fight around it.
function Raid.PostFits(plan,p)
    if not Raid.Outside(plan,p,Raid.SiteRange()) then return false end
    -- Struck with a building within 40 of her, a giant takes that for its base.
    return not timers[plan.kind] or not plan.home or not plan.center
        or buildingGap(p,plan.center)>=openGround()-TUNING.DEERCLOPS_AOE_RANGE
end

local function now()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end

function Raid.RegisterWarnings(add)
    for kind in pairs(timers) do
        local function onSpawn(fx)
            if TheWorld.ismastersim then
                -- Both vanilla spawners position the sound proxy after SpawnPrefab.
                fx:DoTaskInTime(0,function(v)
                    TheWorld:PushEvent("wicker_giant_warning",{kind=kind,point=v:GetPosition()})
                end)
            end
        end
        for level=1,4 do add(kind.."warning_lvl"..level,onSpawn) end
    end
    -- The spawner places a giant exactly on the camera boundary. The
    -- first presence scan may be a second later, after network sleep
    -- has already suspended its brain. Hand off to the normal radius
    -- scan as soon as the spawner has set its real position.
    add("deerclops",function(v)
        local owner=TheWorld.ismastersim and TheWorld.components.wicker_survivor
        local q=owner and owner._raidQuestions and owner._raidQuestions.deerclops
        local record=owner and not owner.offline and owner.record
        if not record and not (q and q.warning and q.actor==owner.actor) then return end
        v.entity:SetCanSleep(false)
        local restoring=record~=nil
        local function handoff(boss)
            local a=owner.actor
            -- Saved entities load before the resident. Only bridge
            -- that gap for a giant in the saved player's camera.
            local range=PLAYER_CAMERA_SEE_DISTANCE+boss:GetPhysicsRadius(0)
            if restoring and not a and owner.record==record and not owner.offline
                and record.x and record.z and boss:GetPosition():Dist(Vector3(record.x,0,record.z))<=range then
                -- modmain restores the resident two seconds after load.
                boss:DoTaskInTime(2+FRAMES,handoff)
                restoring=false
                return
            end
            if a and (not q or a==q.actor) and a:IsValid() and not a:HasTag("playerghost")
                and a:GetPosition():Dist(boss:GetPosition())<=range then
                a._wickerNearby=a._wickerNearby or {}
                a._wickerNearby[boss]=true
            else
                boss.entity:SetCanSleep(true)
            end
        end
        v:DoTaskInTime(0,handoff)
    end)
    add("antlion_sinkhole",function(inst)
        if not TheWorld.ismastersim then return end
        local function track(v)
            if v.collapsetask then
                local holes=TheWorld._wickerCollapsingGround or {}
                TheWorld._wickerCollapsingGround=holes
                holes[v]=true
            end
        end
        inst:ListenForEvent("startcollapse",track)
        inst:DoTaskInTime(0,track) -- OnLoad resumes an in-progress collapse directly.
    end)
end

local function remember(owner,kind,origin,home)
    owner.retreat=owner.retreat or {}
    local st=owner.retreat
    if st.raid and st.raid.kind~=kind then st.raid=nil end
    st.raid=st.raid or {originX=origin.x,originZ=origin.z,guardHome=home~=nil}
    st.raid.kind=kind
    return st.raid
end

-- The growls leave her a minute, and at night, cold and without a torch, she
-- needs more than that to be 85 away (SV1). Alone in the world the giant is
-- hers, and she packs for its season by the same clock (Response.Packing).
Raid.LEAD=100
-- One landed days ago roams a hundred and more off. One evening it came in, had the cook pot in twelve seconds, and with
-- no fire at the post she led it out, turned back at 8 degrees, and it came
-- home behind her (SV1). So by day, fed and warm, she answers it as if it had
-- growled: out to the post, a fire, and then she draws it there.
-- That was the first evening of spring: it stays until the ground under it sleeps.
Raid.PARK,Raid.MEET=130,120
local function parked(home)
    local best,gap
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Raid.PARK,epic,exclude)) do
        if (v.prefab=="deerclops" or v.prefab=="mutateddeerclops") and Raid.Destructive(v)
            and not (v.components.sleeper and v.components.sleeper:IsAsleep()) then
            local d=v:GetPosition():Dist(home)
            if not gap or d<gap then best,gap=v,d end
        end
    end
    return best,gap
end
Raid.Parked=parked
local function meet(actor,home,h)
    local w,c=TheWorld.state,actor.components
    if not home or not w.isday or (w.timeinphase or 0)>.4 or TheWorld:HasTag("cave") then return end
    local owner=TheWorld.components.wicker_survivor
    if owner.retreat and owner.retreat.raid or owner.follow or owner.playerOrder or owner.moveOrder or owner.standby
        or owner._wickerMet and now()-owner._wickerMet<360 and now()>=owner._wickerMet then return end
    if not c.health or not c.health.GetPercent or c.health:GetPercent()<.7 or c.hunger:GetPercent()<.5 or not c.temperature
        or c.temperature:GetCurrent()<35 or actor:GetPosition():DistSq(home)>65^2 then return end
    local v,gap=parked(home)
    if not v then return end
    -- With one worn sword she stood by the post two minutes, watched it walk in,
    -- fought it cold and was followed home (SV1). First the blades (Arsenal).
    -- With time in hand she takes half as much again, while there is any to take.
    local arms=h and require("wicker_raid_response")
    if arms and not arms.Armed(h,v,gap>Raid.INBOUND and now()>=(h.arsenalRest or 0) and arms.SPARE or nil) then return end
    owner._wickerMet=now()
    local raid=remember(owner,v.prefab,home,home)
    -- The raid record goes into the save: no entity in it.
    owner._wickerMeetGiant=v
    raid.met,raid.warnUntil,raid.lastSeen=true,now()+Raid.MEET,now()
    owner.giantHeard=now()
    print(string.format("[Wickerbot] RAID_MEET %s %.0f from home",v.prefab,gap))
end
local function foresee(actor,home,h)
    meet(actor,home,h)
    local clock=TheWorld.components.worldsettingstimer
    if not home or not clock or not clock.IsPaused or TheWorld:HasTag("cave") or AllPlayers and #AllPlayers>1 then return end
    for kind,name in pairs(timers) do
        local left=clock:GetTimeLeft(name)
        if left and left>FRAMES and left<=Raid.LEAD and not clock:IsPaused(name) then
            Raid.Hear(actor,home,{kind=kind,point=home})
        end
    end
end

function Raid.Hear(actor,home,event)
    local timer=event and timers[event.kind]
    if not timer or not event.point then return false end
    local here=actor:GetPosition()
    -- Same area as the stock spawners' warning speech to nearby players.
    local range=2*PLAYER_CAMERA_SEE_DISTANCE
    if here:DistSq(event.point)>range^2 and (not home or home:DistSq(event.point)>range^2) then return false end
    local owner=TheWorld.components.wicker_survivor
    local raid=remember(owner,event.kind,home or event.point,home)
    local worldTimer=TheWorld.components.worldsettingstimer
    local left=worldTimer and worldTimer:GetTimeLeft(timer)
    -- Native sounds repeat at most nineteen seconds apart during a warning.
    raid.warnUntil=math.max(raid.warnUntil or 0,now()+(left and math.min(left,Raid.LEAD) or 20))
    raid.lastSeen=now()
    if wreckers[event.kind] then owner.giantHeard=now() end
    return true
end

-- The growl was over two minutes before the Bearger came in at dusk. With the
-- grass and twigs for a torch in her pack she left it unmade until 45 s before
-- dark, was too short of light to go out, and it slammed five buildings (SV1).
function Raid.Expected()
    local owner=TheWorld.components.wicker_survivor
    local at=owner and owner.giantHeard
    return at~=nil and now()>=at and now()-at<=TUNING.TOTAL_DAY_TIME
end

function Raid.Destructive(v)
    if not v or not v.components or not v.components.health or not v:HasTag("epic") or not v:IsValid() or v.components.health:IsDead() then return false end
    if wreckers[v.prefab] then return true end
    -- The Lord of the Fruit Flies breaks nothing and lives at the farm. Treated
    -- as a siege it called her out of every meal for a day and a half, a
    -- hundred paces each time, until her mind was gone (E05). Hunting her, it
    -- is a pursuer like any other, and she can beat it.
    if v.prefab=="lordfruitfly" or require("wicker_treeguard").Asleep(v) then return false end
    local target=v.components.combat and v.components.combat.target
    return target and target:IsValid() and (target:HasTag("player") or target:HasTag("structure"))
end

local function segmentGap(from,to,p)
    local dx,dz=to.x-from.x,to.z-from.z
    local f=math.max(0,math.min(1,((p.x-from.x)*dx+(p.z-from.z)*dz)/math.max(.01,dx*dx+dz*dz)))
    return p:Dist(Vector3(from.x+f*dx,0,from.z+f*dz))
end

Raid.SegmentGap=segmentGap

local function near(point,range)
    local closest,distance
    for _,v in ipairs(TheSim:FindEntities(point.x,0,point.z,range,epic,exclude)) do
        if Raid.Destructive(v) then
            local d=point:DistSq(v:GetPosition())
            if d<=range^2 and (not closest or d<distance) then closest,distance=v,d end
        end
    end
    return closest
end

-- The forest spawner tracks real network players. Other survivors near its
-- current target can be hit even if their own userid was never selected.
local function fissures(here,center,visit)
    local spawner=TheWorld.components.sinkholespawner
    if not spawner then return end
    for _,wave in ipairs(spawner.targets) do
        local p=wave.pos
        if p and (wave.next_warning or wave.next_attack) and
            (here:DistSq(p)<30^2 or center and center:DistSq(p)<35^2) then visit(p,14) end
    end
    -- Collapsing fissures have NOCLICK. Old sunken turf only slows movement.
    for v in pairs(TheWorld._wickerCollapsingGround or {}) do
        if v:IsValid() and v.collapsetask then
            local p=v:GetPosition()
            if here:DistSq(p)<25^2 or center and center:DistSq(p)<32^2 then visit(p,TUNING.ANTLION_SINKHOLE.RADIUS+2) end
        else TheWorld._wickerCollapsingGround[v]=nil end
    end
end

function Raid.FissureHazards(scene)
    fissures(scene.here,nil,function(p,r)
        scene.hazards[#scene.hazards+1]={pos=p,radius=r}
        scene.cracks[#scene.cracks+1]={pos=p,radius=r}
    end)
end

-- Keeping clear of the hearth protects the home, not her. Freezing or starving,
-- she goes back to its fire and pantry unless the giant is on her: one stayed
-- five days beside a full pantry while she starved 65 units away, and every
-- step to a furnace was refused before Deerclops had even been seen.
-- Freezing to death with no way to make a fire out there: the only one
-- standing is at home, even with the giant after her. Every chest of grass
-- can lie under a Brightshade's vines, and she froze in a winning fight.
function Raid.CanBurn(actor)
    local b,recipe=actor.components.builder,GetValidRecipe and GetValidRecipe("campfire")
    return b~=nil and recipe~=nil and (b:IsBuildBuffered("campfire") or b:KnowsRecipe(recipe) and b:HasIngredients(recipe))
end

-- She cools a degree a second in the open. At this body heat a furnace
-- across the yard is still reached before she freezes.
local CHILL=8
local function dying(actor)
    local c=actor.components
    if not c.temperature or c.temperature:GetCurrent()>=CHILL or not c.health then return false end
    -- A furnace needs no fuel and no halt with a giant behind her. Waiting for
    -- 60% health first cost 50 health a fight, the furnace in sight (E05).
    return not Raid.CanBurn(actor) or require("wicker_survival").FurnaceNear(actor)~=nil
end

-- The furnace at home is no place to warm up while it is on its way: seventy
-- paces out with grass and logs in her pack she walked back to it, and the
-- giant came down on it (SV1). Out here she lights her own fire, and stays
-- while she has the health for the last of the wait.
local function staysOut(actor,home)
    local range=require("wicker_home_range")
    return home~=nil and actor:GetPosition():Dist(home)>range.StorageRadius+4 and Raid.CanBurn(actor)
        and actor.components.health:GetPercent()>.5
end

-- Out by dusk without light for the night: go home to its lamps. She held
-- 110 away until the last torch burned out, and the dark killed her at full
-- health while the giant stood idle (E05).
-- What she can burn at the post is light as well. Counting the torch alone, a
-- campfire and four spare logs in her pack, she called the raid off outside the
-- yard and on again under its lamps for a hundred seconds, and was in the
-- kitchen when the Deerclops reached it (SV1).
local function campLight(actor)
    if not Raid.CanBurn(actor) then return 0 end
    local inv,builder=actor.components.inventory,actor.components.builder
    local spare=0
    if inv and inv.Has then
        local _,logs=inv:Has("log",1)
        local spent=0
        if not builder:IsBuildBuffered("campfire") then
            for _,i in ipairs(GetValidRecipe("campfire").ingredients or {}) do
                if i.type=="log" then spent=i.amount end
            end
        end
        spare=math.max(0,(logs or 0)-spent)*(TUNING.MED_FUEL or 45)
    end
    return math.min(TUNING.CAMPFIRE_FUEL_MAX or 270,(TUNING.CAMPFIRE_FUEL_START or 135)+spare)
end
-- Asked for light until dawn wherever no lamp stood over her, she turned back
-- and set out again at the edge of a lamp's circle every second, twenty-odd
-- times, while the Deerclops broke eight buildings (SV1). What she carries has
-- to bring her back to the home's lamps, not last the night.
-- With the giant in the yard the lamps are steps away: half a torch sent her
-- back ten times in forty seconds while the Bearger ate its way along (SV1).
local LAMP_TRIP,LAMP_SPARE,YARD_SPARE=90,45,10
local function benighted(actor,home,boss)
    local state=TheWorld.state
    if not (state.isdusk or state.isnight) then return false end
    local Budget,Dark=require("wicker_light_budget"),require("wicker_dark")
    local dusk,night=Budget.NightWindow(actor)
    if night<=0 or Dark.BrightNightForecast() then return false end
    local supply,here=Budget.LightSupply(actor) or math.huge,actor:GetPosition()
    if supply+campLight(actor)>=night or Dark.FixedLightAt(actor,here,dusk+night) then return false end
    local gap=home and here:Dist(home)
    local yard=gap and boss and boss:IsValid() and wreckers[boss.prefab]
        and boss:GetPosition():Dist(home)<=require("wicker_home_range").StorageRadius+TUNING.DEERCLOPS_AOE_RANGE
    return not (gap and gap<=LAMP_TRIP and supply>=(yard and YARD_SPARE or LAMP_SPARE)+gap/4
        and Dark.LampAround(actor,home,require("wicker_home_range").StorageRadius,dusk+night))
end

-- With the giant after her and no lamp, a furnace is light as well as heat.
-- Away from it she could not see to strike: she ran by the giant's own glow
-- for a minute at -20, or was hit five times (E05).
local function cornered(actor,night)
    return dying(actor) or night and require("wicker_survival").FurnaceNear(actor)~=nil
end

local MEAL_FIRST,MEAL_ROOM,COLD_FIRST,WARM_ENOUGH=.4,40,35,50
local TURN_HEAT,TURN_BACK=28,44
local function truce(actor,raid,boss,owner,home)
    local c=actor.components
    local food=c.hunger and c.hunger:GetPercent() or 1
    local heat=c.temperature and c.temperature:GetCurrent() or 35
    local q=owner._raidQuestions and owner._raidQuestions[raid.kind]
    local night=benighted(actor,home,boss)
    -- Not come yet: eat first. She watched for the Bearger from a full stomach
    -- to a third, met it with nothing in the pack, and starved unhurt in the
    -- middle of the fight with a dish waiting in the pot at home (E05).
    -- A Deerclops makes for the buildings from where it lands: at 37%, with it
    -- 44 away, she went home to eat and it came in with her (SV1).
    local distant=not boss or not boss:IsValid() or not boss.prefab:find("deerclops",1,true) and actor:GetPosition():DistSq(boss:GetPosition())>MEAL_ROOM^2
    -- In the yard it breaks a building every few seconds: she eats when it is
    -- out, unless she is starving or freezing now (SV1).
    local siege=home and boss and boss:IsValid() and wreckers[boss.prefab] and boss.components.combat
        and boss.components.combat.target~=actor and buildingGap(boss:GetPosition(),home)<=TUNING.DEERCLOPS_AOE_RANGE or false
    if siege then
        distant=false
        -- At 27% she struck the Bearger off the icebox, then went back to her
        -- lunch while it took the furnace.
        if food>=.15 and heat>=20 then raid.truce=nil end
    end
    -- Nor cold. At 14 degrees, with the Deerclops 70 off and busy, she ran back
    -- to draw it, was chased for a minute and froze in the fight (E05). While it
    -- leaves her and the hearth alone she warms up first, and well.
    local loose=require("wicker_cold_season")() and boss and boss:IsValid() and boss.components.combat
        and boss.components.combat.target~=actor and home
        -- She warmed at the hearth from 24 to 29 while it finished with a wall
        -- 47 off, walked in past the signs and broke five drying racks (SV1).
        -- Warm enough for the walk, she turns it back before the yard.
        and boss:GetPosition():DistSq(home)>(heat>=TURN_HEAT and TURN_BACK or 16)^2 and not siege or false
    -- On its way in it does not wait for her to warm: only real cold sends her back.
    local nearing=loose and boss.prefab:find("deerclops",1,true) and boss:GetPosition():DistSq(home)<=Raid.INBOUND^2
    -- A pit too low to warm her that far holds her a minute and a half at most.
    local now=GetTime()
    local spent=raid.chilledAt and now-raid.chilledAt or math.huge
    if not loose or heat>=WARM_ENOUGH or heat>=30 and spent>=90 then raid.chilled=nil
    elseif not raid.chilled and heat<((spent<240 or nearing) and 20 or COLD_FIRST) then raid.chilled,raid.chilledAt=true,now end
    if raid.chilled then raid.truce=true
    elseif night or food<(distant and MEAL_FIRST or siege and .15 or require("robot/homeostasis").Hunger.CRITICAL) or heat<CHILL and not (q and Raid.LitSite(q.site)) then raid.truce=true
    elseif food>=.5 and heat>=20 then raid.truce,raid.dying=nil,nil end
    if not raid.truce then return false end
    -- Home for its light, she ate beside the chest Deerclops was firing at and
    -- died to a beam meant for the chest (E05). At night she stays well off it
    -- and the night retreat picks a furnace on the far side.
    -- With no armor left either: shaken off at 34, she turned back past it for
    -- the jellybeans in a chest and one blow took her last 69 health (E05).
    local Response=boss and not dying(actor) and require("wicker_combat_response")
    if Response and (Response.NightBreak(boss,actor) or Response.BareBreak and Response.BareBreak(actor,boss)) then
        raid.wary=actor:GetPosition():DistSq(boss:GetPosition())<(raid.wary and 32 or 24)^2 or nil
        if raid.wary then return false end
    end
    if raid.dying or not (q and Raid.LitSite(q.site)) and cornered(actor,night) then
        raid.dying=true
        -- The emergency fire at an outside post is usable. A furnace in
        -- the kitchen must not release a live chase into routine resupply.
        if Raid.Wrecks(boss) and boss.components.combat.target==actor then
            local source=require("wicker_survival").FurnaceNear(actor)
            return source and Raid.SafeLead(actor,boss,home,actor:GetPosition(),source:GetPosition()) or false
        end
        return true
    end
    return not boss or boss.components.combat and boss.components.combat.target~=actor
        and actor:GetPosition():DistSq(boss:GetPosition())>14^2
end

-- One that landed long ago gives no warning. It came walking, was noticed 33
-- from the hearth with her at the furnace, and had the cook pot in twelve
-- seconds (SV1). Seen on its way in, she goes out to meet it.
-- One roamed a hundred off for days: at that range she set out four times for
-- nothing.
Raid.INBOUND,Raid.HOME_SIGHT=80,48
local function inbound(owner,home)
    if not home then return end
    local t,seen=now(),owner._wickerInbound
    if seen and t>=seen.at and t-seen.at<2 then return seen.coming and seen.v:IsValid() and Raid.Destructive(seen.v) and seen.v or nil end
    local best,gap
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,Raid.INBOUND,epic,exclude)) do
        if wreckers[v.prefab] and Raid.Destructive(v) and not (v.IsAsleep and v:IsAsleep())
            and not (v.components.sleeper and v.components.sleeper:IsAsleep()) then
            local d=v:GetPosition():Dist(home)
            if not gap or d<gap then best,gap=v,d end
        end
    end
    local coming=false
    if best then
        local same=seen and seen.v==best and t-seen.at<6
        coming=same and (gap<seen.gap-1 or seen.coming and gap<seen.gap+6) or false
    end
    owner._wickerInbound={at=t,v=best,gap=gap,coming=coming}
    if coming and not (seen and seen.coming) then
        print(string.format("[Wickerbot] RAID_INBOUND %s %.0f from home",best.prefab,gap))
    end
    return coming and best or nil
end

-- The fire may be useful for survival but too weak to reach the
-- departure target. Measure net gain at that fire, not its rated heat.
function Raid.Warming(h,plan,source)
    local t=h.actor.components.temperature:GetCurrent()
    local w=h.raidHeat
    if not w or w.deadline~=plan.deadline or w.source~=source then
        h.raidHeat={deadline=plan.deadline,source=source,at=GetTime(),heat=t}
        return true
    end
    if GetTime()-w.at<5 then return true end
    if t>w.heat or t<require("wicker_climate").RESERVE_NIGHT then
        w.at,w.heat=GetTime(),t
        return true
    end
    w.done=true
    return false
end

function Raid.Observe(actor,home,h)
    local owner=TheWorld.components.wicker_survivor
    local st=owner.retreat
    if not (st and st.raid and (st.raid.warnUntil or 0)>=now()) then foresee(actor,home,h) end
    st=owner.retreat
    local raid=st and st.raid
    local here=actor:GetPosition()
    local center=raid and Vector3(raid.originX,0,raid.originZ) or home
    local boss=near(here,raid and (timers[raid.kind] and PLAYER_CAMERA_SEE_DISTANCE+SIGHT or 29) or 24)
    local worksite=raid and raid.guardHome and center or home
    if not boss and worksite then boss=near(worksite,Raid.HOME_SIGHT) end
    if not boss and home and home~=worksite and home:DistSq(worksite)>4 then boss=near(home,Raid.HOME_SIGHT) end
    -- The actor's short-range scan can see a returning giant before
    -- the home scan. Keep tracking its direction across that transition.
    local approaching=(not boss or boss.prefab=="bearger") and inbound(owner,home)
    boss=boss or approaching or nil
    -- In sight 47 off and busy, it is still on its way: she lights the post's
    -- fire and warms there. Taken for the fight itself, it sent her home cold at
    -- 29 degrees, and out again, and it came in behind her (SV1).
    local met=raid and raid.met and owner._wickerMeetGiant
    local early=met and now()<=(raid.warnUntil or 0)
    local t0=actor.components.temperature
    -- At 53 degrees by her fire she sat out the whole two minutes, and it had two
    -- iceboxes and the furnace in the last one (SV1). Warm, or with it close to
    -- the yard and herself fit to fight, the wait is over.
    if early and home and Raid.Destructive(met) and here:DistSq(home)>60^2 then
        local heat=t0 and t0:GetCurrent() or 60
        if heat>=48 or heat>=30 and met:GetPosition():DistSq(home)<=65^2 then
            raid.warnUntil,early=now()-FRAMES,false
        end
    end
    if early and boss==met and met.components.combat and met.components.combat.target~=actor
        and here:Dist(met:GetPosition())>30 then boss=nil end
    -- Lit and warm: now fetch it.
    if not boss and met and raid.out and not early and Raid.Destructive(met)
        and (not t0 or t0:GetCurrent()>=45 or now()>raid.warnUntil+60 or met:GetPosition():DistSq(home)<=65^2)
        and home and met:GetPosition():DistSq(home)<=(Raid.PARK+20)^2 then boss=met end
    if not boss and raid and raid.bossX then
        -- The giant may be between the two scan circles on the return path.
        local p=Vector3(raid.bossX,0,raid.bossZ)
        local known=near(p,30)
        if known then
            p=known:GetPosition()
            if known.components.combat and known.components.combat.target==actor or
                home and segmentGap(here,home,p)<=24 then boss=known end
        end
    end
    local crack
    fissures(here,worksite,function(p) crack=p end)
    if boss then
        raid=remember(owner,boss.prefab,center or here,home)
        local p=boss:GetPosition()
        raid.bossX,raid.bossZ=p.x,p.z
        raid.lastSeen=now()
    elseif crack then
        raid=remember(owner,"antlion sinkholes",center or crack,home)
        raid.lastSeen=now()
    end
    if not raid then return end
    local t=now()
    if t<raid.lastSeen then raid.warnUntil,raid.lastSeen=nil,t end
    -- Once the mother dies, her chicks immediately inherit her
    -- attacker. The old raid cooldown sent the survivor 40 units away
    -- even with all five already pursuing her. A live giant, fissure
    -- or separate warning still takes precedence.
    if not boss and not crack and raid.kind=="moose" and t>(raid.warnUntil or 0) then
        -- A distant brood can take longer to reach her than it takes to
        -- run out of rod range. Confirm the death at the last sighting
        -- while still in melee range, even before the chicks arrive.
        if raid.bossX then
            local last=Vector3(raid.bossX,0,raid.bossZ)
            for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,8,{"moose"},exclude)) do
                if v.prefab=="moose" and v.components.health and v.components.health:IsDead()
                    and v:GetPosition():DistSq(last)<=3^2 then
                    owner.retreat.raid=nil
                    return
                end
            end
        end
        for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,24,{"mossling"},exclude)) do
            if v.mother_dead and v.components.combat and v.components.combat.target==actor
                and v.components.health and not v.components.health:IsDead() then
                owner.retreat.raid=nil
                return
            end
        end
    end
    -- The watch after a kill lasts most of the time she has to burn the corpse.
    if not boss and not crack and t>(raid.warnUntil or 0) and wreckers[raid.kind]
        and require("wicker_corpse_fire").Fallen(actor) then
        owner.retreat.raid=nil
        return
    end
    local function dropped(why)
        if raid.droppedFor==why then return end
        raid.droppedFor=why
        print(string.format("[Wickerbot] RAID_DROP %s kind=%s due=%.0f seen=%.0f out=%.0f heat=%.0f light=%.0f food=%.2f",why,tostring(raid.kind),
            (raid.warnUntil or t)-t,t-raid.lastSeen,home and here:Dist(home) or -1,
            actor.components.temperature and actor.components.temperature:GetCurrent() or -1,
            require("wicker_light_budget").LightSupply(actor) or -1,actor.components.hunger and actor.components.hunger:GetPercent() or -1))
    end
    local due=timers[raid.kind] and not raid.bossX and raid.warnUntil and raid.warnUntil+LANDING-quiet or raid.warnUntil or 0
    if not boss and t>math.max(due,raid.lastSeen)+quiet then
        dropped("quiet")
        owner.retreat.raid=nil
        return
    end
    -- Heard and not yet here, only the cold itself calls her back: at home when
    -- it lands, she brings it down on the chests.
    local coming=not boss and timers[raid.kind] and (t<=(raid.warnUntil or 0) or not raid.bossX and t<=due+quiet)
        and not (dying(actor) and not staysOut(actor,home)) and not benighted(actor,home)
    -- Packed, and nothing to burn at the post: she waited there without a
    -- fire from 35 degrees down to 3. Wait at the hearth until it shows up.
    -- Not to the end, though: she leaves in time to be clear when it comes.
    -- Nor does she set out cold: at 22 degrees and wet she froze on the way and
    -- was back among the chests when it landed (SV1). The fire gave no more
    -- than 53, so waiting for 55 kept her there until it was on her.
    -- Only from the hearth: cooled below 45 on the way out she turned back, was
    -- refused the road home, and stood 35 off in the dark till it came (SV1).
    -- Once out, crossing the yard to another road is not coming home.
    local yard=require("wicker_home_range").StorageRadius
    if home and here:Dist(home)>yard+4 and t<=(raid.warnUntil or 0) then raid.out=true end
    local heat=actor.components.temperature and actor.components.temperature:GetCurrent()
    local cold=home and here:Dist(home)<=yard and require("wicker_cold_season")() and heat and heat<(raid.out and 25 or require("wicker_climate").RESERVE_EVE)
    -- The fire she lit at the post took the last of the makings.
    local q=owner._raidQuestions and owner._raidQuestions[raid.kind]
    local noFire=raid.noFire and not Raid.CanBurn(actor) and not (q and Raid.LitSite(q.site))
    -- The same last departure applies to the field worker and packing.
    -- Reserve the walk out of the protected area and time to set up there.
    local leaveBy=home and not boss and not crack and raid.warnUntil
        and raid.warnUntil-(stagingDistance(center)/6+20)
    local w=h and h.raidHeat
    local warmed=w and w.done and w.deadline==raid.warnUntil and heat and heat>=require("wicker_climate").RESERVE_NIGHT
    local tarry=leaveBy and t<leaveBy and not warmed and (noFire or cold) or nil
    -- By the fire until then, she is home already. Called home from home she
    -- dropped the raid six times in half a minute and packed nothing (SV1).
    if home and not crack and not coming and not tarry and truce(actor,raid,boss,owner,home) then dropped("truce");return end
    raid.droppedFor=nil
    return {kind=raid.kind,warning=not boss and raid.warnUntil and (t<=raid.warnUntil or coming),
        deadline=raid.warnUntil,leaveBy=leaveBy,tarry=tarry,id="giant_raid",tier=4,urgency=99,eta=2,home=home,
        center=center or Vector3(raid.originX,0,raid.originZ),guardHome=raid.guardHome,boss=boss,approachingHome=boss and approaching==boss,
        reason=boss and raid.kind.." near the survivor or hearth" or crack and "targeted Antlion ground collapse" or
            (t<=(raid.warnUntil or 0) or coming) and raid.kind.." warning" or "check the base after the giant raid"}
end

-- It breaks whatever it runs into while it follows her.
function Raid.Wrecks(v) return v and wreckers[v.prefab] or false end

-- Walking farther from the hearth can still point a beam straight at the
-- rainometer. Check the line from the attacker through the next stride,
-- including the part beyond her. Share the scan across all candidate legs.
local beamTags={"structure","HAMMER_workable","DIG_workable","NPC_workable"}
local beamOmit={"INLIMBO","burnt","FX"}
local beamScan={}
local function clearBeam(actor,boss,from,to)
    if boss.prefab~="deerclops" or not boss.haslaserbeam then return true end
    local sg=boss.sg
    if sg and sg.currentstate and sg.currentstate.name=="laserbeam"
        and not (sg.statemem and sg.statemem.target==actor) then return true end
    local origin=boss:GetPosition()
    if from:DistSq(origin)>16^2 then return true end
    local now=GetTime()
    if beamScan.boss~=boss or beamScan.at~=now then
        beamScan={boss=boss,at=now}
        for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,13,nil,beamOmit,beamTags)) do
            local crop=v.components.pickable
            if v.components.workable and (not v:HasTag("DIG_workable") or crop and crop.transplanted) then
                beamScan[#beamScan+1]={p=v:GetPosition(),radius=.7+v:GetPhysicsRadius(.5)}
            end
        end
    end
    if #beamScan==0 then return true end
    -- SGdeerclops locks at frame 18. Its first and last hits are at
    -- 1.25 and 8.75. A short sidestep must clear the whole line.
    local stride=actor.components.locomotor:GetRunSpeed()*18*FRAMES
    local aim=from+(to-from)*math.min(1,stride/math.max(.01,from:Dist(to)))
    local dir=(aim-origin)*(1/math.max(.01,aim:Dist(origin)))
    local first,last=origin+dir*1.25,origin+dir*8.75
    for _,b in ipairs(beamScan) do
        if segmentGap(first,last,b.p)<b.radius then return false end
    end
    return true
end

-- A truce in the raid planner does not clear the native combat target.
-- A pursuer can cut through a field even with both endpoints outside.
function Raid.SafeLead(actor,boss,home,from,to)
    if not home or not Raid.Wrecks(boss) or not boss:IsValid() or not boss.components.combat or boss.components.combat.target~=actor then return true end
    local function clear(center,radius)
        return segmentGap(from,to,center)>=math.min(radius,from:Dist(center))-.5
    end
    if not clear(home,require("wicker_home_range").FieldRadius) then return false end
    local hearth=TheWorld.components and TheWorld.components.wicker_hearth
    for _,area in ipairs(hearth and hearth.areas or {}) do
        if not clear(Vector3(area.x,0,area.z),area.r or 4*TILE_SCALE) then return false end
    end
    return clearBeam(actor,boss,from,to)
end
function Raid.SiteRange() return TUNING.DEERCLOPS_ATTACK_RANGE end
function Raid.LitSite(v)
    if not v or not v:IsValid() then return false end
    local c=v.components
    if v.prefab=="stafflight" then
        return v.Light and v.Light:IsEnabled() and c.timer and (c.timer:GetTimeLeft("extinguish") or 0)>0
    end
    return v.prefab=="campfire" and c.fueled and not c.fueled:IsEmpty() and c.burnable and c.burnable:IsBurning()
end

-- The giant can attack a structure without pursuing a player. Recheck
-- its live target on every leg, including a return that already started.
function Raid.Detached(boss)
    if not boss or not boss:IsValid() or not boss.components.combat then return false end
    local target=boss.components.combat.target
    return not target or target:HasTag("structure")
end

Raid.GATHER=12
function Raid.AllowsApproach(plan,from,to)
    if not to or from:DistSq(to)<=2^2 then return true end
    local center=plan.center
    local boss=plan.boss
    -- At home already, a chest across the yard brings it no nearer. Refused the
    -- twigs for a torch over and over, she stood by the pit for two minutes
    -- while it broke the farms (SV1). Only its own reach still counts there.
    local range=require("wicker_home_range").StorageRadius
    local inside=plan.home and from:Dist(plan.home)<=range and to:Dist(plan.home)<=range
    if inside and plan.warning and plan.choice=="solo" and not boss then return true end
    -- Nor does grass a few steps from her post. Refused three times what lay four
    -- steps off, she had no camp fire, and fought until she froze (SV1).
    if plan.warning and not boss and center and from:Dist(to)<=Raid.GATHER
        and buildingGap(to,center)>=openGround()-Raid.GATHER then return true end
    -- Called back to the hearth until it lands: the way home is open.
    if plan.tarry and plan.home and to:Dist(plan.home)<from:Dist(plan.home) then return true end
    if Raid.LitSite(plan.site) and Raid.Outside(plan,to) then
        local post=plan.site:GetPosition()
        if to:Dist(post)<=Raid.SiteRange() and to:Dist(post)<from:Dist(post)
            and segmentGap(from,to,plan.home)>=require("wicker_home_range").StorageRadius
            and (not boss or not boss:IsValid() or segmentGap(from,to,boss:GetPosition())>=
                math.min(Raid.SiteRange(),from:Dist(boss:GetPosition()))) then return true end
    end
    local returning=plan.recoverHeat and Raid.Detached(boss)
    -- Without a hearth the encounter origin is just where she first saw
    -- the pursuer. Defend a remembered base even after its pit is gone,
    -- but do not fence off a cave passage behind a moving queen.
    local encounter=not plan.home and plan.guardHome==false and boss and boss:IsValid()
    if not encounter and not returning and not (inside and boss)
        and segmentGap(from,to,center)<math.min(stagingDistance(center),from:Dist(center))-.5 then return false end
    if boss and boss:IsValid() then
        local p=boss:GetPosition()
        return segmentGap(from,to,p)>=math.min(18,p:Dist(from))-.3
    end
    return true
end

-- A spawn is about one camera diagonal from the selected player. Stage farther
-- than that from the hearth, leave space for the boss and protect other players.
function Raid.Exposure(scene,p,center)
    local loss=math.min(0,center:Dist(p)-stagingDistance(center))
    if scene.encounter then
        -- A safe exit ends pursuit. Running deep into a dead-end tunnel
        -- just to increase the gap left her trapped on the return trip.
        loss=scene.stairs and -p:Dist(scene.stairs) or 0
    end
    local owner=TheWorld.components.wicker_survivor
    local raid=owner and owner.retreat and owner.retreat.raid
    if raid and timers[raid.kind] and raid.guardHome then
        local gap=buildingGap(p,center)-openGround()-landingRoom()
        loss=(gap>=0 and 0 or math.min(loss,gap*.2))+(gap>=0 and not Raid.Landed(raid) and wildGap(p)*.2 or 0)
    end
    local function clearance(set,radius)
        local gap=math.huge
        for _,v in ipairs(set) do gap=math.min(gap,p:Dist(v)) end
        return math.min(0,gap-radius)
    end
    -- ReleaseHassler acquires a vanilla structure within 40 of its target player.
    loss=loss+clearance(scene.protected,45)+clearance(scene.inhabitants,18)
    for _,b in ipairs(scene.giants) do loss=loss+math.min(0,p:Dist(b)-30) end
    for _,v in ipairs(scene.cracks) do loss=loss+math.min(0,p:Dist(v.pos)-v.radius-3) end
    return loss
end

-- Once it is here its base is chosen, and she keeps the ground she has.
function Raid.Landed(raid) return raid.bossX~=nil and now()-(raid.lastSeen or 0)<=quiet end

-- The nearest open ground by land, as steps of 4. Drawn outward by distance
-- alone she ended on a spit with the sea ahead and the home behind (SV1).
-- `clear` tests the first legs for pots and fences: without it the first step
-- ran into the kitchen, and she stood there until the giant came.
-- Nor may a farther step be taken on trust beside a wall. The road north ended
-- at the player's stone wall 45 out; she lit her fire there, went back through
-- the yard for the other road, and was at home when it landed (SV1).
local STEP,CELLS,NEAR,WALLED=4,5000,10,100
-- A winding road outside the yard can turn inward. Never cut back
-- across the yard once clear, even when skipping intermediate waypoints.
Raid.YARD=50
function Raid.ExitLeg(a,b,center)
    return a:Dist(center)<=Raid.YARD or segmentGap(a,b,center)>=Raid.YARD
end
function Raid.Exit(from,center,clearLeg)
    local Route=require("wicker_long_route")
    local walk,push,pop=Route.Walkable,Route._push,Route._pop
    local open,need,room={},openGround(),landingRoom()
    local close
    local best={["0,0"]=0}
    push(open,{f=0,g=0,x=0,z=0})
    local n=0
    local walled={}
    if clearLeg then
        for _,v in ipairs(TheSim:FindEntities(from.x,0,from.z,WALLED,{"wall"},{"INLIMBO","FX"})) do
            local q=v:GetPosition()
            local x,z=math.floor((q.x-from.x)/STEP+.5),math.floor((q.z-from.z)/STEP+.5)
            for dx=-1,1 do for dz=-1,1 do walled[(x+dx)..","..(z+dz)]=true end end
        end
    end
    -- Where pigs live all round, the nearest ground clear of the home will do.
    local second,limit=nil,CELLS
    while open[1] and n<limit do
        local node=pop(open)
        if node.g<=best[node.x..","..node.z] then
            n=n+1
            local p=Vector3(from.x+node.x*STEP,0,from.z+node.z*STEP)
            local gap=buildingGap(p,center)
            local away=gap>=need
            local wild=away and wildGap(p)<0
            if away and (not wild and (gap>=need+room or not close) or not second) then
                local path,step={},node
                while step.parent do
                    table.insert(path,1,Vector3(from.x+step.x*STEP,0,from.z+step.z*STEP))
                    step=step.parent
                end
                if not wild and gap>=need+room then return path end
                if not wild then close=path;second=second or path
                else second,limit=path,math.min(CELLS,n+1500) end
            end
            for dx=-1,1 do for dz=-1,1 do
                if dx~=0 or dz~=0 then
                    local x,z=node.x+dx,node.z+dz
                    local g=node.g+(dx~=0 and dz~=0 and 1.42 or 1)
                    local k=x..","..z
                    if not best[k] or g<best[k] then
                        local q=Vector3(p.x+dx*STEP,0,p.z+dz*STEP)
                        local clear=walk(p.x+dx*STEP/2,p.z+dz*STEP/2) and walk(q.x,q.z)
                            and Raid.ExitLeg(p,q,center)
                        if clear and clearLeg and (math.max(math.abs(x),math.abs(z))<=NEAR or walled[k]) then
                            clear=clearLeg(p,q)
                        end
                        if clear then best[k]=g;push(open,{f=g,g=g,x=x,z=z,parent=node}) end
                    end
                end
            end end
        end
    end
    -- No land lies that far out: the nearest open ground has to do.
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local raid=owner and owner.retreat and owner.retreat.raid
    if room>0 and raid then raid.closeGround=true end
    return close or second
end

return Raid
