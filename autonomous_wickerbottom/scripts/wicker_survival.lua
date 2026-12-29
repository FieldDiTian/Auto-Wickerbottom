local Recovery=require("wicker_recovery")
local Combat = require("wicker_combat")
local Retreat = require("wicker_retreat")
local Field=require("wicker_field_safety")
local Forage = require("wicker_foraging")
local Ghost = require("wicker_ghost")
local Sanity = require("wicker_sanity")
local Dark = require("wicker_dark")
local Knowledge = require("wicker_knowledge")
local Rain = require("wicker_rain")
local Pond = require("wicker_pond_threat")
local Pursuit=require("wicker_pursuit")
local Climate = require("wicker_climate")
local Survival = {}
Survival.TripClimate=Climate.WorkTrip
Survival.ObserveSanity=Sanity.Observe
Survival.RecoverSanity=Sanity.Work
Survival.SanityRecovered=Sanity.Recovered
Survival.GhostStatus=Ghost.Status
Survival.GhostSignal=Ghost.Signal
local Budget=require("wicker_light_budget")
local fueled,lightSeconds=Budget.Fueled,Budget.Seconds
Survival.LightSupply,Survival.NightWindow=Budget.LightSupply,Budget.NightWindow
local LIGHTS = Dark.Portable
local Gear=require("wicker_light_gear")
local LightControl=require("wicker_light_control")
local Fuel=require("wicker_fire_fuel")
local Hunger=require("robot/homeostasis").Hunger
local WARMTH,EXCLUDE=Fuel.Warmth,Fuel.Exclude
local closest,useFuel,torchAmount=Fuel.Closest,Fuel.UseFuel,Fuel.TorchAmount
Survival.UseFuel,Survival.FuelForRoast=useFuel,Fuel.FuelForRoast
Survival.WinterCampGrass=require("wicker_camp_stock").WinterCampGrass
local COOLING = Fuel.Cooling

local function equip(house, item)
    return house:inventoryAction(item, ACTIONS.EQUIP)
end

local function clothing(house, season)
    local inv = house.actor.components.inventory
    local function value(item)
        if not item or not item.components.equippable then return 0 end
        local insulation = item.components.insulator
        return season and insulation and insulation:IsType(season) and insulation:GetInsulation() or 0
    end
    local best, gain = nil, 0
    -- Match native EQUIP eligibility before comparing insulation. A hat
    -- awaiting mending otherwise wins ties against its replacement.
    local function wearable(v)
        if value(v)<=0 or not house:available(v) or require("wicker_worn_out").Is(v) then return false end
        local eq=v.components.equippable
        return not (eq.IsRestricted and eq:IsRestricted(house.actor))
    end
    for _, item in ipairs(inv:FindItems(wearable)) do
        local worn = inv:GetEquippedItem(item.components.equippable.equipslot)
        local delta = value(item) - value(worn)
        if delta > gain and not (worn and LIGHTS[worn.prefab] and Dark.NeedsEquippedLight(house.actor,worn,item)) then
            best, gain = item, delta
        end
    end
    return best and equip(house, best)
end

-- Freezing beside a boss in a fight is mostly the boss's own and brief (a
-- crystal warg's breath, an armored deerclops's ring, Klaus's ice), not a
-- cold snap: the cold worker would walk her off to build a fire, or stand
-- there with nothing to do beside the boss. The fight goes on while she
-- keeps half her health. In an armored deerclops's ring the duel walks her out
-- at any health (survive_cold found nothing to do and froze there). Clear of
-- the ring she goes to warm up: she kept running at -13 down to 29 health.
local function bossChill(actor)
    local health=actor.components.health
    local half=health.GetPercent and health:GetPercent()>.5
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,20,{"epic","_combat"},{"INLIMBO"})) do
        if not v.components.health:IsDead() then
            if v.prefab=="mutateddeerclops" and actor:IsNear(v,12) then return true end
            if half and v.components.combat:HasTarget() then return true end
        end
    end
    return false
end

local function giantNear(actor)
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,40,{"epic","_combat","hostile"},{"INLIMBO"})) do
        if not v.components.health:IsDead() then return true end
    end
    return false
end

-- Two steps into the dark to light the pit is the way out of it. Called back
-- at the first dark frame she tried this thirty times in a row, four steps
-- from a cold pit with the fuel in hand, and died when the lamp went (E05).
local KINDLE_SECONDS=3
local function kindling(actor)
    local grue=actor.components.grue
    if grue and grue.nextHitTime and grue.nextHitTime<2 then return false end
    local act=actor.GetBufferedAction and actor:GetBufferedAction()
        or actor.components.locomotor and actor.components.locomotor.bufferedaction
    local pit=act and (act.action==ACTIONS.ADDFUEL or act.action==ACTIONS.ADDWETFUEL) and act.target
    if not pit or not pit:IsValid() or not (WARMTH[pit.prefab] or COOLING[pit.prefab]) or not actor:IsNear(pit,5) then return false end
    local since=actor._wickerKindleDark
    if not since or GetTime()-since.seen>1 then since={start=GetTime()};actor._wickerKindleDark=since end
    since.seen=GetTime()
    return since.seen-since.start<KINDLE_SECONDS
end

-- Ten steps from a smoking sapling, five seconds before it caught, she touched
-- 71 degrees and turned back for the cold pit; the field burned behind her
-- (SV1). A few seconds of heat cost a health point each. Smoke in reach is put
-- out first while she has the health. Limit that exposure to SMOKE_SECONDS.
Survival.SMOKE_REACH,Survival.SMOKE_SECONDS=16,10
-- Repeated smoke can outlast the shared emergency window. Only a live
-- pour may finish after it, with time for the animation and retreat.
local function canFinishPour(actor,t,target,now)
    local act=actor.GetBufferedAction and actor:GetBufferedAction()
    if not act or act.wickerStep~="DOUSE_FIRE" or act.target~=target
        or not act.validfn or not act.validfn() then return false end
    local speed=actor.components.locomotor:GetRunSpeed()
    if speed<=0 then return false end
    local travel=(actor:GetPosition():Dist(target:GetPosition())+11)/speed
    act.wickerPourUntil=act.wickerPourUntil or now+Survival.SMOKE_SECONDS
    return now<act.wickerPourUntil and Climate.FitsBeforeHeat(t,travel+1)
end

local function smokeFirst(actor,temperature)
    local now=GetTime()
    local held=actor._wickerSmokeFirst
    if held and now-held.seen>20 then held=nil;actor._wickerSmokeFirst=nil end
    local expired=held and now-held.start>Survival.SMOKE_SECONDS
    local health=actor.components.health
    if not health or not health.GetPercent or health:GetPercent()<.5 or TheWorld:HasTag("cave")
        or temperature:GetCurrent()>(temperature.overheattemp or 70)+8 then return false end
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,Survival.SMOKE_REACH,{"smolder"},{"INLIMBO","FX","burnt","fire"})) do
        if v.components.burnable and v.components.burnable:IsSmoldering()
            and (not expired or canFinishPour(actor,temperature,v,now)) then
            held=held or {start=now}
            held.seen=now
            actor._wickerSmokeFirst=held
            return true
        end
    end
    return false
end

-- An ice hound beside the Lord of the Fruit Flies kept her from fighting either.
-- She ran from them for two and a half minutes, from 22 degrees to -10, with the
-- pit twenty-four steps off and out: only a burning one was a way to get warm
-- (SV1). Freezing, she goes and lights it, and stays with it until she is warm.
Survival.COLD_DONE=20
function Survival.ColdFirst(actor,threat,house)
    local t=actor.components.temperature
    local now=GetTime()
    local guard=require("wicker_treeguard").Is(threat)
    -- A Treeguard's epic tag used to cancel even a half-finished warm-up.
    -- Retain only the cold emergency, never an ordinary trip into a raid.
    local held=actor._wickerColdFirst and now-actor._wickerColdFirst<6
        or guard and house and house.rewarming
    if not t or not t.IsFreezing or not (t:IsFreezing() or held and t:GetCurrent()<Survival.COLD_DONE
        or t.rate and require("wicker_wetcold").Risk(actor,nil,true))
        or threat:HasTag("epic") and not guard and threat.prefab~="lordfruitfly" or Dark.Unsafe(actor)
        or not held and Survival.PitInCold(actor) then return false end
    if guard then
        -- Keep space for the slow swing and never lead a camp wrecker in.
        local p=actor:GetPosition()
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,40,{"epic","_combat"},{"INLIMBO"})) do
            if require("wicker_raid").Wrecks(v) or actor:IsNear(v,7)
                and not require("wicker_treeguard").Asleep(v) then return false end
        end
    end
    -- A completed step away is not a completed dodge. Test whether
    -- reversing toward the hearth could put her back inside the blow.
    if threat.sg and threat.sg:HasStateTag("attack") then
        local profiles=require("wicker_combat_profiles")
        local p=profiles.Get(threat)
        if p and threat.sg.currentstate and threat.components and threat.components.combat then
            if not profiles.Recovering(threat,p) then
                local untilHit=math.max(0,profiles.HitFrames(threat,p)*FRAMES-profiles.TimeInState(threat))
                local reach=profiles.ThreatRadius(actor,threat,p)+actor.components.locomotor:GetRunSpeed()*untilHit
                if actor:IsNear(threat,math.max(4,reach)) then return false end
            end
        elseif actor:IsNear(threat,4) then return false end
    end
    actor._wickerColdFirst=now
    return true
end

Survival.COOL_OFF=45
local function unprotected(actor)
    return Dark.Unsafe(actor) and not kindling(actor) and not require("wicker_combat_movement").Arming(actor)
end

function Survival.Exposure(actor)
    if unprotected(actor) then return "dark" end
    local temperature=actor.components.temperature
    if temperature:IsFreezing() and not bossChill(actor)
        and not require("wicker_combat_response").Shaking(actor) then return "cold" end
    -- At 69 degrees the danger was over, the grass for shade was in the chest
    -- between the furnaces, and at 71 she fled again: to and fro until the heat
    -- had killed her, twice in two summers (E05). Once overheated she stays
    -- where it falls until there is room for the errand.
    local hot=Climate.Hot(actor)
    if (hot or actor._wickerCoolOff) and smokeFirst(actor,temperature) then return end
    -- The open lid has a known completion time. Cancelling the transfer
    -- starts the whole delay again. Only defer the forecast, and leave
    -- time for a fresh decision at the faster of observed and stock rates.
    local lid=actor._wickerLid
    if hot and lid and lid.owner=="prepare_survival" and lid.step and lid.step:match("^WITHDRAW_") then
        local remaining=lid.untilTime-GetTime()
        if remaining>0 and Climate.FitsBeforeHeat(temperature,remaining) then return end
    end
    if hot then
        actor._wickerCoolOff=GetTime()+Survival.COOL_OFF
        return "hot"
    end
    if actor._wickerCoolOff then
        -- A plateau at 69 is still a cooling job. The worker waits only
        -- while falling and seeks a better source when the fall stops.
        if GetTime()<actor._wickerCoolOff then
            -- At 59 C she was released in the shade and immediately
            -- recalled at 58 C outside it. Use the same departure margin
            -- as the work forecast while the source is actually cooling.
            local margin=10
            if TheWorld.state and TheWorld.state.issummer and (temperature.rate or 0)<-.05 then
                margin=require("wicker_summer").WORK_MARGIN
            end
            if temperature:GetCurrent()>(temperature.overheattemp or 70)-margin then return "hot" end
            -- Moving through shade can drop the alarm on the way to
            -- the fridge. Keep just the in-flight exchange through lid
            -- opening. Its own validity checks still guard the transfer.
            local act=actor.GetBufferedAction and actor:GetBufferedAction()
            if act and act.wickerStep=="SWAP_THERMAL_STONES"
                or lid and lid.step=="SWAP_THERMAL_STONES" and GetTime()<lid.untilTime then return "hot" end
        end
        actor._wickerCoolOff=nil
    end
end

-- Five times in fifteen seconds she had the fuel chest open, and five times
-- a crawling horror's swing took her off it before the lid was up: 70 degrees
-- became 82, and the heat killed her (SV1). One swing costs less than another
-- visit. She sees the fetch through, and the piece onto the cold pit.
Survival.ENDURE=.4
local COLD_FIRE={coldfirepit=true,coldfire=true}
local function coolingStep(actor)
    if actor.components.health:GetPercent()<Survival.ENDURE then return false end
    local lid=actor._wickerLid
    if lid and GetTime()<lid.untilTime and lid.step and lid.step:match("^WITHDRAW_") then return true end
    local act=actor.GetBufferedAction and actor:GetBufferedAction()
    local fire=act and act.action==ACTIONS.ADDFUEL and act.target
    return fire and COLD_FIRE[fire.prefab] and fire:IsValid() and actor:IsNear(fire,4) or false
end

local function immediateDanger(actor,house)
    if Ghost.Status(actor) then return "ghost" end
    if not actor._wickerWatchCombat then
        actor._wickerWatchCombat=true
        actor:ListenForEvent("firedamage",function() actor._wickerFireHit=GetTime() end)
        actor:ListenForEvent("attacked",function(_,data)
            do
                local worn={}
                for slot,i in pairs(actor.components.inventory and actor.components.inventory.equipslots or {}) do
                    local plate=i.components.armor
                    worn[#worn+1]=tostring(slot).."="..i.prefab..(plate and string.format(":%.0f",plate.condition or 0) or "")
                end
                local by=data and data.attacker
                local run=actor.components.locomotor
                local p,q=actor.GetPosition and actor:GetPosition(),by and by.GetPosition and by:IsValid() and by:GetPosition()
                print(string.format("[Wickerbot] BITTEN by=%s damage=%.0f of=%.0f worn=%s speed=%.2f foe=%.1f in=%s",tostring(by and by.prefab),
                    data and data.damageresolved or -1,data and data.original_damage or data and data.damage or -1,table.concat(worn,","),
                    run and run.GetRunSpeed and run:GetRunSpeed() or -1,p and q and p:Dist(q) or -1,
                    tostring(actor.sg and actor.sg.currentstate and actor.sg.currentstate.name)))
            end
            local attacker=data and data.attacker
            if attacker and Pond.Kind(attacker) and attacker:IsValid() then
                print("[Wickerbot] POND_BITE "..Pond.Why(actor,attacker).." seen="..tostring(Pond.Observe(actor)~=nil))
            end
            if attacker and attacker~=actor and attacker:IsValid() and attacker.components.combat
                and not actor.components.combat:IsAlly(attacker) then
                actor._wickerLastAttacker,actor._wickerHitTime=attacker,GetTime()
            end
        end)
    end
    local health=actor.components.health
    if (health.takingfiredamage or actor._wickerFireHit and GetTime()-actor._wickerFireHit<.75)
        and not health:IsInvincible() and health:GetFireDamageScale()>0 then
        return "fire"
    end
    local Hazard=require("wicker_route_hazards")
    if Hazard.Debris(actor) and (not Dark.Unsafe(actor) or Hazard.Underfoot(actor)) then return "debris" end
    local rim=house and house.waterRim
    local offset=rim and GetTime()<=rim.untilTime and actor:GetPosition():DistSq(rim.point)
    -- Standing a step outside its reach is no attack. The second unit of
    -- margin belongs to route planning: taken as danger, it drove her from
    -- every chest at its edge, and once held her there until dark (E05).
    -- At a chest on the edge she slides the last half step up against it.
    local atBank=GetTime()<(actor._wickerBoxStand or 0) and "box" or offset and offset<=.55^2 and "contact" or true
    local shade=require("wicker_brightshade").Near(actor:GetPosition(),atBank)
    if shade and GetTime()>=(actor._wickerHeapDash or 0) then return "brightshade",shade end
    -- The boss of an open commitment (E01) stays the threat for the whole
    -- window, its untargetable spawn and shield included: the fight ends
    -- by the commitment's own rules, not by the pursuit radius.
    local Live=require("wicker_commitment_live")
    local bound=Live.Boss()
    if bound and bound:IsValid() and (Live.Finale() or not (bound.components.health and bound.components.health:IsDead()))
        -- Dragonfly can be on the opposite side of its pond ring. Its
        -- reset radius is measured from home, not from the player.
        and (actor:IsNear(bound,60)
            -- A roll or spin aimed away from her can travel past 60.
            -- The commitment bounds this return to 20 seconds.
            or (bound.prefab=="alterguardian_phase1" or bound.prefab=="alterguardian_phase2") and actor:IsNear(bound,120)
            or bound.prefab=="dragonfly"
            and require("wicker_combat_dragonfly").InField(actor,bound)) then return "pursuit",bound end
    -- A real pursuer takes priority over a bird she can dispatch on the way.
    local bird,birdDistance,defending,birdPriority
    -- A vine can target her beyond the contact radius. Its root and head
    -- still belong to the same fight. Scan past it for an actual pursuer.
    local access=require("wicker_brightshade_access")
    local vine,gap
    local function chasing(ent)
        if not Pursuit.Active(actor,ent) then return false end
        if not access.IsShade(ent) then return true end
        if GetTime()>=(actor._wickerFrostDash or 0) or health.currenthealth<70
            or not actor._wickerFrostRoot or access.Root(ent)~=actor._wickerFrostRoot then
            local d=actor:GetDistanceSqToInst(ent)
            if not gap or d<gap then vine,gap=ent,d end
        end
        return false
    end
    local threat=closest(actor,Pursuit.range,function(ent)
        if Pursuit.Bird(ent) then
            local d=actor:GetDistanceSqToInst(ent)
            local reachable,bone,priority=Combat.BirdTarget(actor,ent)
            if reachable and (not bird or priority>birdPriority or priority==birdPriority and d<birdDistance) then
                bird,birdDistance,defending,birdPriority=ent,d,bone,priority
            end
            return false
        end
        return chasing(ent)
    end,{"_combat"})
    if not threat and chasing(actor._wickerPursuer) then threat=actor._wickerPursuer end
    if not threat and actor._wickerHorsemen then
        threat=closest(actor,TUNING.YOTH_KNIGHT_FLEE_RADIUS,function(v)
            return Pursuit.Knight(v) and Pursuit.Active(actor,v)
        end,{"_combat"})
    end
    actor._wickerHorsemen=Pursuit.Knight(threat) or nil
    threat=threat or vine
    actor._wickerPursuer=threat
    if threat then
        -- Circling a hound and a crawling horror, unhurt by either, she went
        -- from 50 degrees to 85 and died with a cold pit in the yard. Heat
        -- that is already killing her comes first between their attacks.
        local t=actor.components.temperature
        if t and t.IsOverheating and Climate.Hot(actor,threat)
            -- The Lord of the Fruit Flies hardly touched her in two minutes, and
            -- she ran from it at 90 degrees until the heat had killed her (SV1).
            and (not threat:HasTag("epic") or threat.prefab=="lordfruitfly") and not Dark.Unsafe(actor)
            and (coolingStep(actor) or not Climate.HeatFight(actor,threat))
            and (coolingStep(actor) or not (actor:IsNear(threat,4) and threat.sg and threat.sg:HasStateTag("attack"))) then return "hot" end
        if Survival.ColdFirst(actor,threat,house) then return "cold" end
        if threat==vine then return "brightshade",vine end
        return "pursuit",threat
    end
    local exposure=Survival.Exposure(actor)
    if exposure then return exposure end
    local animal=Pond.Observe(actor)
    if animal then return "pond_animals",animal end
    if defending then return "guard_flock",bird end
    if not bird or bird.components.combat.target~=actor then
        local bone=Combat.HailGuard(actor)
        if bone then return "lunar_hail",bone end
    end
    if bird then return "mutant_bird",bird end
end

-- Resolve the whole threat picture before arbitration. Only the pursuit
-- detector above can retain an earlier target. A taunting hound has its own
-- short, targetless animation window.
function Survival.Danger(actor,house,home,working)
    local danger,threat=immediateDanger(actor,house)
    if not house or danger=="ghost" then return danger,threat end
    -- A dueled creature lying dizzy past the pursuit radius is the opening
    -- of the fight, not the end of the chase.
    local windup=actor._wickerWindupBy
    if not danger and (house.duel or house.group and house.group.opening
        or windup and windup.prefab=="spiderqueen") then
        local open=require("wicker_combat_duel").Opening(house)
        if open then danger,threat="pursuit",open end
    end
    -- A giant's raid leaves her in the open for minutes at a degree a second.
    -- Between its attacks she goes to a fire while she still has the heat to
    -- get there: waiting for zero, she walked away from it at 4 (E05).
    -- The same holds for any winter trip: the way home costs heat too, and she
    -- used to turn back at zero with 130 still to walk.
    -- Nor does a creature that is after somebody else hold her in the cold. She
    -- stood 5 from the giant for 30 s, waiting on a hound that was fighting it,
    -- while she went from 3 degrees to -2 (E05).
    local fight=danger=="pursuit" and threat and threat.components and threat.components.combat
    local bystander=fight and home and fight.target and fight.target~=actor
        and not (actor._wickerHitTime and GetTime()-actor._wickerHitTime<3)
    if (not danger or bystander) and (house.rewarming or require("wicker_cold_season")()) then
        local t=actor.components.temperature
        local limit=8
        if home and t.rate and t.rate<0 then
            local walk=actor:GetPosition():Dist(home)
            if walk>24 then
                local back=require("wicker_wetcold").BackSeconds(actor,actor:GetPosition(),home,actor.components.locomotor:GetRunSpeed())
                limit=math.max(house.rewarming and 12 or giantNear(actor) and 8 or 0,3-t.rate*back)
            elseif not house.rewarming and not giantNear(actor) then
                -- Its furnace smashed and no pit, home takes a fire built from
                -- nothing. She tended crops from 14 degrees down to 3 (E05).
                limit=closest(actor,30,function(v) return WARMTH[v.prefab] end) and 4 or 14
            end
        elseif not house.rewarming and not giantNear(actor) then limit=0 end
        if t:GetCurrent()<limit and (house.rewarming or not bossChill(actor))
            and not require("wicker_combat_response").Shaking(actor) then danger="cold" end
    end
    -- An open commitment is not a raid to run from, the gap between a
    -- boss's phases included (fixture: the raid retreat took her 46 away
    -- while phase 2 rose, and she never came back to it).
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    -- A dead phase releases its entity before its successor exists.
    -- Keep emergency responses, but do not sort away the fight's gear.
    -- Phase three has died, but the orb is not bound until the drops
    -- appear. Keep the reward slots free during that short gap (#65).
    if not danger and owner and owner.commitment
        and (owner.commitment.awaiting or owner.commitment.moonStep=="loot" or owner.commitment.atriumStep=="recover") then
        return "boss_transition"
    end
    local raid=not (owner and owner.commitment) and require("wicker_raid").Observe(actor,home,house) or nil
    local ignored
    raid,ignored=require("wicker_raid_response").Observe(owner,raid,threat)
    if ignored and danger=="pursuit" and not owner.playerOrder and not owner.standby and not owner.follow then
        return Survival.Exposure(actor),nil,raid
    end
    -- A newborn spider can become the closest pursuer during the
    -- queen's swipe. Keep that same fight bound across the dodge.
    if raid and raid.boss and raid.boss.prefab=="spiderqueen" then
        local queen=raid.boss
        local c=queen.components.combat
        if danger=="pursuit" and threat~=queen and actor:IsNear(queen,15) and c.target==actor then
            local profiles=require("wicker_combat_profiles")
            if profiles.Own(queen,threat) or profiles.PackIntruder(actor,queen,threat) then
                threat=queen
            end
        end
        if TheWorld._wickerDuelTrace and threat~=queen then
            print("[Wickerbot] QUEEN scan",danger,threat and threat.prefab,queen.sg.currentstate.name,
                queen:GetPosition():Dist(actor:GetPosition()),c.target and c.target.prefab,
                c.lastattacker and c.lastattacker.prefab,GetTime()-c.lastwasattackedtime,
                house.duel and house.duel.v==queen,actor._wickerWindupBy==queen)
        end
    end
    local flock=danger=="mutant_bird" or danger=="guard_flock" or danger=="lunar_hail"
    if raid and (danger=="pond_animals" or flock) then return nil,nil,raid end
    if not raid and (not danger or flock) then
        local hound=Combat.Lingering(house)
        if hound and not require("wicker_raid_response").IgnoreHound(owner) then return "pursuit",hound end
    end
    if not raid and not danger and home and require("wicker_brightshade").Present() then
        local plant=require("wicker_combat_brightshade").AtHome(house,home,working)
        if plant then return "brightshade",plant end
    end
    -- A bite makes its eyeplant a pursuer. That is still the bulb's fight:
    -- the two tasks took turns every second and neither got a blow in.
    local bitten=danger=="pursuit" and threat and threat.prefab=="eyeplant"
    -- At the bulb already, with twenty-seven eyeplants round her: every blow at
    -- it was called off because she was hot, no way out was open, and the heat
    -- took all 125 (SV1). The bulb dead, the eyes go with it.
    local rooted=danger=="hot" and actor.components.health:GetPercent()>=.2
    local at=not raid and (not danger or bitten or rooted) and home and house.actor:GetPosition()
    -- Away from home the garden stands across the only way back to the shade.
    local far=rooted and at and at:Dist(home)>40 and actor.components.health:GetPercent()>=.5
    local bulbs=at and TheSim:FindEntities(at.x,0,at.z,rooted and not far and 4 or 20,{"lureplant"},{"INLIMBO"})
    if bulbs and #bulbs>0 then
        local bulb=require("wicker_combat_lureplant").AtHome(house,home,bulbs)
        if bulb then return "lureplant",bulb end
    end
    if not raid and home and (not danger or danger=="pond_animals") then
        local pest=require("wicker_pest").Near(house,home,owner)
        if pest then return "pest",pest end
    end
    return danger,threat,raid
end

local function spareLamp(actor,item)
    local eq=item.components.equippable
    return eq and not eq:IsEquipped() and not (eq.IsRestricted and eq:IsRestricted(actor))
        and Gear.Working(item,actor)
end

local function portable(actor,spareOnly,minimum)
    local best,seconds,total=nil,0,0
    for _,v in ipairs(actor.components.inventory:FindItems(function(i) return LIGHTS[i.prefab] end)) do
        local n=lightSeconds(v)
        -- The clock counts down continuously, but Fueled posts a whole
        -- period at once. Budget the elapsed part once, without changing
        -- the measured charge used for gear selection or refuel receipts.
        local f=v.components.fueled
        local pending=0
        if f and f.consuming and f.task then
            local left=math.max(0,GetTaskRemaining(f.task))
            pending=math.max(0,f.period-left)+(f.firstperioddt or 0)
        end
        total=total+math.max(0,n-pending)
        if (not minimum or n>=minimum) and (not spareOnly or spareLamp(actor,v)) and Gear.Prefer(v,best) then best,seconds=v,n end
    end
    return best,seconds,total
end

local function refuelLamp(house,home,inspect,permitted)
    local nearStock=home and house.actor:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
    local inv=house.actor.components.inventory
    local lamps=inv:FindItems(Gear.Refillable)
    for _,v in pairs(inv.equipslots or {}) do if Gear.Refillable(v) then lamps[#lamps+1]=v end end
    table.sort(lamps,function(a,b)
        local pa,pb=a.components.fueled:GetPercent(),b.components.fueled:GetPercent()
        if pa~=pb then return pa<pb end
        return a.GUID<b.GUID
    end)
    for _,lamp in ipairs(lamps) do
        local function needed()
            return (not permitted or permitted()) and lamp.components.fueled:GetPercent()<.3
        end
        -- Fuel the plan sees and the game will not hand over is no fuel: with
        -- fireflies she could not pick up counted for the miner hat, no torch
        -- was made, and the fire died on her with 400 twigs in the chests (E05).
        local refused=house.refuelRefused and house.refuelRefused[lamp.GUID]
        if not (refused and GetTime()<refused) and house:available(lamp) and needed() then
            if useFuel(house,lamp,nearStock,false,needed,inspect) then
                return "low "..(lamp.prefab=="minerhat" and "miner hat" or lamp.prefab).." fuel"
            elseif not inspect and useFuel(house,lamp,nearStock,false,needed,true) then
                house.refuelRefused=house.refuelRefused or {}
                house.refuelRefused[lamp.GUID]=GetTime()+TUNING.TOTAL_DAY_TIME/2
            end
        end
    end
end

local function lastingSeconds(item)
    return item.prefab~="torch" and lightSeconds(item) or 0
end

local function refuge(h,home)
    if not home or TheWorld:HasTag("cave") then return end
    local dusk,night=Survival.NightWindow(h.actor)
    if night>0 then return Dark.RainRefuge(h,dusk+night) end
end

-- A scaled furnace lights one pace around it and heats ten. On a mild night
-- its light is a place to burn: 70 degrees until dawn, two nights running (E05).
local FURNACE_NIGHT=20
local function scorching(h)
    local state=TheWorld.state
    if state.iswinter or (state.temperature or 0)<FURNACE_NIGHT then return false end
    local furnace=false
    for _,v in ipairs(h.nearby or {}) do
        if v:IsValid() and v.prefab=="dragonflyfurnace" then furnace=true
        elseif (v.prefab=="firepit" or v.prefab=="coldfirepit") and h:available(v) then return false end
    end
    return furnace
end
Survival.Scorching=scorching

-- Three Brightshades stood between her and every light of the camp. "Home has a
-- light" kept her from making a torch out of 239 twigs, and dusk ended two days
-- of fighting with 18 s in the dark (SV1). While one grows at home she has a
-- torch of her own before the light goes.
function Survival.ShadeTorch(h,home)
    local state=TheWorld.state
    if not home or TheWorld:HasTag("cave") or state.isnight then return false end
    local Shade=require("wicker_brightshade")
    if not Shade.Present() then return false end
    local clock=TheWorld.net and TheWorld.net.components.clock
    if not state.isdusk and not (clock and clock:GetTimeUntilPhase("dusk")<60) then return false end
    local _,_,seconds=portable(h.actor)
    if (seconds or 0)>=60 then return false end
    local Access=require("wicker_brightshade_access")
    local wild=false
    Shade.VisitNearby(home,require("wicker_home_range").StorageRadius,function(v)
        if v.prefab=="lunarthrall_plant" and not wild and not Access.Kept(v) then wild=true end
    end)
    return wild
end

function Survival.DuskTorch(h,home)
    if home or require("wicker_craft_permission").Waiting(h,"torch") then return false end
    if not TheWorld.state.isdusk or TheWorld:HasTag("cave") then return false end
    local _,night=Survival.NightWindow(h.actor)
    if night<=0 or portable(h.actor) or Recovery.Lamp(h,home) or refuelLamp(h,home,true)
        or refuge(h,home) then return false end
    local plan=Knowledge.Plan(h,"torch",true)
    return plan and plan.kind=="craft"
end

local function equipSpare(h)
    local lamp=portable(h.actor,true)
    if (not lamp or lamp.prefab=="torch") and refuelLamp(h,nil,false) then return true end
    return lamp and equip(h,lamp)
end

-- Light for a road that leaves the hearth. With a miner hat in the pack she sat
-- by the fire until the Deerclops walked in (SV1).
function Survival.TravelLight(h)
    local actor=h.actor
    if Dark.BrightNightForecast() or Dark.WornLightSeconds(actor)>=Survival.SPENT_LIGHT then return false end
    return equipSpare(h) or false
end

-- The furnace's glow counts as light, so her torch burned out and the grass and
-- twigs for the next stayed in the pack. In 75 s it took her from 45 degrees to
-- 67, and the summer morning finished her (E05).
function Survival.LeaveGlow(h,inspect,point)
    local actor=h.actor
    local function needed()
        if point then return not Survival.PostAccess(actor,point) end
        return TheWorld.state.isnight and Dark.WornLightSeconds(actor)<10 and Climate.FurnaceHeat(h,true)
    end
    if not needed() then return false end
    local lamp=portable(actor,true)
    if lamp and lightSeconds(lamp)>=10 then return inspect or equip(h,lamp) end
    local plan=Knowledge.Plan(h,"torch",true)
    if not plan or plan.kind~="craft" then return false end
    return inspect or Knowledge.Craft(h,"torch",true,needed)
end

function Survival.ReturnGear(h)
    local actor=h.actor
    local vision=actor.components.playervision
    local light=require("wicker_equipped_light")
    -- The light watcher updates after EQUIP. Swapping to the other
    -- torch every frame kept restarting the wait on the way home.
    if light.Settling(actor) then return false end
    if (TheWorld.state.isnight or TheWorld.state.isdusk or TheWorld:HasTag("cave"))
        and not Dark.AmbientLit(actor) and not (vision and vision:HasNightVision())
        and not light.Active(actor) then
        if equipSpare(h) then return true end
        local function needed() return Dark.Unsafe(actor) and not portable(actor,true) end
        if needed() and Knowledge.Craft(h,"torch",true,needed) then return true end
    end
    return Climate.ReturnGear(h)
end

local function stowRaidLamp(house,valid)
    local lamp=Survival.IdleLamp(house)
    return lamp and house:inventoryAction(lamp,ACTIONS.UNEQUIP,function()
        return (not valid or valid()) and Survival.IdleLamp(house)==lamp
    end,"STOW_RAID_LAMP")
end

-- The fight that begins at dusk ends in the dark. A lantern lights her but
-- fills the hand that strikes; a torch can be swapped for the blow (E05).
local RAID_TORCH=120
local function leavingForPost(raid)
    local state=TheWorld.state
    return raid and raid.warning and require("wicker_raid").Timed(raid.kind) and raid.choice=="solo"
        and raid.leaveBy and (state.cycles+state.time)*TUNING.TOTAL_DAY_TIME>=raid.leaveBy
end
function Survival.PackRaidTorch(h,raid)
    local actor=h.actor
    -- A giant may arrive without a warning. A lit hearth protects her
    -- here but cannot light the interception. Once sighted, one usable
    -- fighting torch suffices. Stop fetching as the giant closes.
    local s=TheWorld.state
    local boss=raid and raid.boss
    -- Pack before leaving if this watch can reach nightfall. At the
    -- post even an early warning is not permission to cross camp again.
    local wave=raid and raid.kind=="hound" and TheWorld.components.hounded
    local warning=wave or raid and raid.home and raid.warning and require("wicker_raid").Timed(raid.kind)
    local function atStores()
        if not raid.home or actor:GetPosition():DistSq(raid.home)>require("wicker_home_range").StorageRadius^2 then return false end
        if wave then return wave:GetTimeToAttack()>require("wicker_retreat").DRESS_TIME end
        return not leavingForPost(raid)
    end
    local field=warning and not atStores()
    if wave then
        local dusk,night=Budget.NightWindow(actor)
        if night<=0 or dusk>wave:GetTimeToAttack()+RAID_TORCH then return false end
    end
    local inbound=s.isnight and boss and boss.prefab=="deerclops"
    -- A roaming giant can force her off a lit camp twice in one dusk.
    -- Before spending the grass at a second site, use a quiet moment to
    -- make mobile light. No walk to stores during an unannounced retreat.
    local atBase=s.isdusk and h.materialHome and actor:GetPosition():Dist(h.materialHome)<=40
        and require("wicker_cold_season")()
    local moving=s.isdusk and boss and not raid.warning and not raid.site and not atBase
    local function canStop()
        local t=actor.components.temperature
        if not TheWorld.state.isdusk or not boss:IsValid() or actor:IsNear(boss,12)
            or t and t:GetCurrent()<=8 or Dark.BrightNightForecast() then return false end
        local _,night=Budget.NightWindow(actor)
        local recipe=night>0 and GetValidRecipe("torch")
        return recipe and actor.components.builder:HasIngredients(recipe)
            and require("wicker_combat_group").CanPause(actor,47*FRAMES)
    end
    local function canPack()
        return s.isnight and not Dark.BrightNightForecast() and boss:IsValid()
            and raid.home and actor:GetPosition():Dist(raid.home)<=require("wicker_home_range").StorageRadius
            and not actor:IsNear(boss,24) and not require("wicker_combat_movement").Torch(actor)
    end
    if not moving and not inbound and not (raid and raid.warning) and not atBase then return false end
    -- The crown goes out as the giant wears her mind down, so it is no answer.
    local function counts(v)
        if not LIGHTS[v.prefab] or v.prefab=="alterguardianhat" then return false end
        local eq=v.components.equippable
        return v.prefab=="torch" or eq~=nil and eq.equipslot~=EQUIPSLOTS.HANDS
    end
    local function short()
        if wave and (not wave:GetWarning() or wave:GetAttacking()) then return false end
        if warning and not field and not atStores() then return false end
        if inbound and not canPack() then return false end
        local n=0
        -- Native FindItems already visits the equipped slots.
        for _,v in ipairs(actor.components.inventory:FindItems(counts)) do n=n+lightSeconds(v,actor) end
        -- Lanterns at home are no reason to go without: see wicker_corpse_fire.
        if moving then return n<TUNING.SEG_TIME and canStop() end
        if field then
            local recipe=n<TUNING.SEG_TIME and GetValidRecipe("torch")
            return recipe and actor.components.builder:HasIngredients(recipe)
        end
        if n>=RAID_TORCH then return false end
        if leavingForPost(raid) and Budget.NightWindow(actor)>=RAID_TORCH then return false end
        if s.isnight and leavingForPost(raid) and actor.components.builder:IsBuildBuffered("campfire") then
            local _,night=Budget.NightWindow(actor)
            if Budget.CoversNight(n,night) then return false end
        end
        h.kindling=GetTime()+4
        return true
    end
    if not short() then return false end
    -- With no free slot the torch falls at her feet. Three of four lay on the
    -- ground, and the Deerclops found her with one (SV1).
    -- During a warning keep the fighting kit. Trade a spent torch
    -- before a blade, and never discard the next torch's ingredients.
    local arming=raid and (raid.warning or moving) and {cutgrass=true,twigs=true}
    if require("wicker_storage").ShedGear(h,short,"a torch for the raid",nil,arming) then return true end
    if moving or field then return Knowledge.Craft(h,"torch",true,short) end
    -- A Brightshade came up by the chest that held 381 grass. Two torches lay
    -- by the hearth; she went without, the fight ran into the dark, and she
    -- led the Deerclops home (SV1).
    local home=h.materialHome
    for _,v in ipairs(home and TheSim:FindEntities(home.x,0,home.z,require("wicker_home_range").StorageRadius,nil,{"INLIMBO","fire"}) or {}) do
        local ii=v.prefab=="torch" and v.components.inventoryitem
        if ii and not ii.owner and ii.canbepickedup and lightSeconds(v)>=20 and h:available(v)
            and not require("wicker_brightshade").Near(v:GetPosition()) then
            -- A reserve torch cannot light the walk to pick it up.
            -- Recheck on the way as the fire behind her dies down.
            local function reachableSpare()
                return v:IsValid() and (not TheWorld.state.isnight or Dark.CanReachWithLight(actor,v:GetPosition()))
                    and short()
            end
            if reachableSpare() and h:pickup(v,reachableSpare,nil,"PICK_UP_TORCH") then return true end
        end
    end
    local acted,why=Knowledge.Craft(h,"torch",false,short)
    if not acted and not wave and not TheWorld.state.isnight then acted=Forage.TorchMaterial(h,24,false) end
    -- Full of rot and manure, the pack had no slot for two twigs.
    -- She set some down where she stood: a trip to a chest took the whole warning.
    local inv=actor.components.inventory
    if not acted and inv.IsFull and inv:IsFull() then
        local rot
        for _,v in ipairs(inv:FindItems(function(i) return i.prefab=="spoiled_food" or i.prefab=="poop" end)) do
            if not v.components.inventoryitem.islockedinslot and (not rot or v.prefab=="spoiled_food" and rot.prefab~="spoiled_food") then rot=v end
        end
        acted=rot and h:point(actor:GetPosition(),rot,ACTIONS.DROP,function() return rot:IsValid() and inv:IsFull() end,
            function() return not rot:IsValid() or rot.components.inventoryitem:GetGrandOwner()~=actor end,"DROP_FOR_TORCH")
    end
    if not acted and h.raidTorchSaid~=(why or "refused") then
        h.raidTorchSaid=why or "refused"
        print("[Wickerbot] RAID_TORCH none: "..tostring(why))
    end
    return acted or false
end

local star
function Survival.RaidLight(house,raid)
    local actor=house.actor
    -- In a night duel the fight itself changes hands between torch and weapon.
    local run=house.duel or house.group
    if run and GetTime()-run.touched<1 and (house.group==run or run.v:IsValid() and require("wicker_combat_movement").NightFoe(actor,run.v))
        and require("wicker_combat_movement").Torch(actor) then return false end
    local safeToPack=not raid or not raid.boss or not raid.boss:IsValid() or not actor:IsNear(raid.boss,24)
    -- At dusk the two rules disagreed, and the hat went on and off every
    -- second for a quarter of a minute (SV1).
    if safeToPack and not TheWorld.state.isnight and GetTime()-(house.raidLamp or -math.huge)>30 then
        if Survival.StowDayTorch(house,"STOW_RAID_TORCH") or stowRaidLamp(house) then return true end
    end
    local light=require("wicker_equipped_light")
    if not Dark.RequiresLight(actor) or light.Active(actor) or light.Settling(actor)
        or Dark.FixedLightAt(actor,actor:GetPosition()) then return false end
    if equipSpare(house) then house.raidLamp=GetTime();return true end
    local function needed() return not portable(actor,true) and Dark.RequiresLight(actor) end
    if Dark.NearbyLamp(house,lightSeconds,true,2,needed) then return true end
    if not Dark.Unsafe(actor) then return false end
    -- Bites break off the second a torch takes. Among eight hounds she tried
    -- eleven times on one spot, three paces outside the light, from 109 health
    -- to none (E05). A step or two back into the light comes first; once a try
    -- has been broken off, so does a longer run.
    local broken=house.torchTried and GetTime()-house.torchTried<5
    if Dark.WalkToLight(house,broken and 24 or 6) then return true end
    if Knowledge.Craft(house,"torch",true,function() return needed() and Dark.Unsafe(actor) end) then
        house.torchTried=GetTime()
        return true
    end
    return not broken and Dark.WalkToLight(house,24) or star(house,false)
end

local function shelterSpot(house,minimum)
    local actor=house.actor
    local under=actor.components.sheltered
    if under and (under.sheltered or under.presheltered) then return end
    local origin=actor:GetPosition()
    local best,point,dist
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,44,{"shelter"},EXCLUDE)) do
        local p=v:GetPosition()
        local d=origin:DistSq(p)
        if (not dist or d<dist) and house:available(v) and not v:HasOneOfTags("fire","smolder","stump","burnt") then
            local dir=origin-p
            local near=p+(dir:LengthSq()>0 and dir:GetNormalized() or Vector3(1,0,0))*1.35
            if (not minimum or Dark.RefugeAt(actor,near,minimum)) and Field.SafePoint(actor,near)
                and TheWorld.Pathfinder:IsClear(origin.x,0,origin.z,near.x,0,near.z,
                actor.components.locomotor.pathcaps or {}) then best,point,dist=v,near,d end
        end
    end
    return best,point
end

local function getShelter(house,cover)
    local tree,near
    if cover then tree,near=cover.tree,cover.near else tree,near=shelterSpot(house) end
    if not tree then return false end
    if house.actor:GetPosition():DistSq(near)<.16 then return false,"waiting for tree cover",1,"rain_shelter" end
    -- A lit canopy at the far end cannot cover a dark approach.
    local function lit()
        if cover then return TheWorld.state.israining and
            (not cover.minimum or Dark.RefugeAt(house.actor,near,cover.minimum)) end
        return Survival.PostAccess(house.actor,near)
    end
    if not cover and not lit() then return Survival.LeaveGlow(house,false,near) end
    return house:walkOut(tree,near,function()
        return lit() and tree:HasTag("shelter")
            and not tree:HasOneOfTags("fire","smolder","stump","burnt") and Field.SafePoint(house.actor,near)
    end)
end

local function activeFire(fire)
    local burn=fire.components.burnable
    return fueled(fire) and (not burn or burn:IsBurning())
end

function star(house,cold,plan)
    local actor=house.actor
    local staff=house:held(cold and "opalstaff" or "yellowstaff")
    if not staff or not staff.components.finiteuses or staff.components.finiteuses:GetUses()<=0 or
        actor.components.sanity.current-TUNING.SANITY_MEDLARGE<=actor.components.sanity:GetMaxWithPenalty()*TUNING.SANITY_BECOME_SANE_THRESH then return false end
    local pos=actor:GetPosition()
    local function covered()
        return not plan or Survival.PostAccess(actor,actor:GetPosition(),EQUIPSLOTS.HANDS)
    end
    if not covered() or closest(actor,12,function(v) return v.prefab==(cold and "staffcoldlight" or "stafflight") end) then return false end
    for i=0,11 do
        local angle=2*math.pi*i/12
        local pt=pos+Vector3(3.5*math.cos(angle),0,3.5*math.sin(angle))
        local function allowed()
            local raid=house.context and house.context.raid or plan
            if raid and raid.center and not require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),pt) then return false end
            if not covered() or not TheWorld.Map:IsPassableAtPoint(pt:Get()) or TheWorld.Map:IsGroundTargetBlocked(pt) then return false end
            if not cold then
                -- The stock dwarf star heats and ignites anything flammable
                -- around it for three and a half days. Never call one inside
                -- the base (the home hearth, furnace or a torch serve there),
                -- and keep it well clear of anything that burns.
                local home=plan and plan.home or house.materialHome
                if home and require("wicker_home_range").Contains(home,pt,require("wicker_home_range").StorageRadius+8) then return false end
                for _,v in ipairs(TheSim:FindEntities(pt.x,0,pt.z,8,nil,{"INLIMBO","FX"})) do
                    if v~=actor and (v.components.burnable or v:HasTag("player") or v:HasTag("structure")) then return false end
                end
            end
            return true
        end
        if allowed() and house:point(pt,staff,ACTIONS.CASTSPELL,allowed) then return true end
    end
    return false
end

function Survival.Star(h) return star(h,false) end

-- A vanilla prebuilt campfire travels with the player when a raid or a
-- food trip takes her beyond the reach of the established hearth.
function Survival.FireKit(h,home,raid)
    if not home or not TheWorld.state.isday or not TheWorld.state.season or not GetValidRecipe then return end
    local a=h.actor
    if a:GetPosition():DistSq(home)>28^2 or a.components.hunger:GetPercent()<Hunger.URGENT then return end
    local name=TheWorld.state.season=="summer" and "coldfire" or "campfire"
    if require("wicker_craft_permission").Waiting(h,name) then return end
    if name=="coldfire" and not raid and require("wicker_summer").HasRotation(h) then return end
    local recipe=GetValidRecipe(name)
    local builder=a.components.builder
    if not recipe or builder:IsBuildBuffered(name) or not builder:KnowsRecipe(recipe) then return end
    local plan=Knowledge.PlanPlacement(h,recipe)
    if not plan then return end
    if plan.kind=="fetch" or plan.kind=="craft" and plan.recipe==recipe then return plan end
end

local function bufferFire(h,r)
    return require("wicker_craft_permission").Buffer(h,r,function()
        local step=Knowledge.PlanPlacement(h,r)
        return step and step.kind=="craft" and step.recipe==r and h.actor.components.builder:HasIngredients(r)
    end)
end

local function packKit(h,choose,eligible,plan)
    plan=plan or choose()
    if not plan then return false end
    if plan.kind=="fetch" then
        -- Take the other ingredients and a night's fuel from this same
        -- container when available. Never detour for optional extra fuel.
        local also
        if eligible then
            also={}
            local _,night=Survival.NightWindow(h.actor)
            for _,ing in ipairs(plan.recipe.ingredients) do
                local n=math.max(1,RoundBiasedUp(ing.amount*h.actor.components.builder.ingredientmod))
                if ing.type=="log" then n=n+math.ceil(night/TUNING.MED_FUEL) end
                n=math.min(n,(h:counts()[ing.type] or 0)-h:reserved(ing.type))
                also[#also+1]={prefab=ing.type,total=n}
            end
        end
        local total=plan.total
        if plan.prefab=="nitre" and plan.recipe.name=="coldfire" then
            -- Take spare fuel in this transfer. Rechecking the original
            -- recipe in choose() stops the trip once the build is paid.
            local spare=(h:counts().nitre or 0)-h:reserved("nitre")-total
            total=total+math.max(0,math.min(spare,require("wicker_fire_fuel").COOL_STOCK))
        end
        return h:fetch(plan.prefab,total,function()
            local again=choose()
            return again and again.kind=="fetch" and again.prefab==plan.prefab
        end,eligible,also)
    end
    local name=plan.recipe.name
    if bufferFire(h,plan.recipe) then
        if h.craftHold and h.craftHold.name==name then h.craftHold=nil end
        print("[Wickerbot] PREBUILT "..name.." for travel")
        return true
    end
    return false
end

function Survival.PackFireKit(h,home,valid,eligible)
    local function choose()
        if not valid or valid() then return Survival.FireKit(h,home,eligible~=nil) end
    end
    local plan=choose()
    if not plan then return false end
    -- A routine prebuild needs room for all missing stacks. Fetching
    -- grass into the last slot made unloading reverse the trip 30 times.
    -- Raid and emergency packing have their own route and time budgets.
    if plan.kind=="fetch" and not eligible and not valid and h.freeSlots then
        local recipe=plan.recipe
        local needs,slots={},0
        local inv=h.actor.components.inventory
        for _,ing in ipairs(recipe.ingredients) do
            if not needs[ing.type] and not inv:Has(ing.type,1) then slots=slots+1 end
            needs[ing.type]=math.max(1,RoundBiasedUp(ing.amount*h.actor.components.builder.ingredientmod))
        end
        if h:freeSlots()<slots then
            return h:deposit({recipeParts=needs,slots=slots,needed=function()
                local step=choose()
                return step and step.kind=="fetch" and step.recipe==recipe and step.prefab==plan.prefab
            end})
        end
        local held=h.craftHold
        if held and held.name~=recipe.name and GetTime()-held.at<60 then return false end
        local acted=packKit(h,choose,eligible,plan)
        if acted==true then h.craftHold={at=GetTime(),name=recipe.name,needs=needs} end
        return acted
    end
    return packKit(h,choose,eligible,plan)
end

local function fieldKitStep(h,recipe,fetchable)
    local step=Knowledge.PlanPlacement(h,recipe)
    if step and step.recipe==recipe and (step.kind=="craft" or step.kind=="fetch"
        and fetchable and fetchable()) then return step end
end

function Survival.RaidKit(h,plan,fetchable)
    local s=TheWorld.components.wicker_survivor
    if not plan.warning or not require("wicker_raid_response").FireAllowed(s) then return end
    local q=s._raidQuestions.deerclops
    local b=h.actor.components.builder
    local recipe=GetValidRecipe("campfire")
    if q.kit or not recipe then return end
    if b:IsBuildBuffered(recipe.name) then q.kit=true; return end
    if not b:KnowsRecipe(recipe) then return end
    local function choose()
        if not require("wicker_raid_response").FireAllowed(s) then return end
        return fieldKitStep(h,recipe,fetchable)
    end
    local step=choose()
    if not step then return false end
    if step.kind=="fetch" and not h:canReceive(step.prefab) then
        -- Keep the fire ingredients. Recheck the warning, exit deadline
        -- and capacity when the native drop actually takes place.
        local function needed()
            local nextStep=choose()
            return nextStep and nextStep.kind=="fetch" and nextStep.prefab==step.prefab
                and not h:canReceive(step.prefab)
        end
        return require("wicker_storage").ShedGear(h,needed,"the raid campfire",nil,true)
    end
    local acted=packKit(h,choose,nil,step)
    q.kit=b:IsBuildBuffered(recipe.name)
    return acted
end

-- Three logs for a fight that takes five minutes in the cold: the fire at the
-- post was out of fuel when she came back to it (SV1). Twigs and grass burn a
-- third as long as a log, and the chests hold hundreds.
Survival.RAID_FUEL=20
function Survival.RaidFuel(h,plan)
    local home=plan.home
    if not plan.warning or plan.kind~="deerclops" or not home or not require("wicker_cold_season")() then return false end
    local a=h.actor
    local function due()
        -- The deadline runs on the world's clock, not the server's.
        local state=TheWorld.state
        local now=(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME
        return now<math.min(plan.leaveBy or math.huge,(plan.deadline or math.huge)-45) and a:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
    end
    if not due() then return false end
    local inv=a.components.inventory
    local function carried()
        local _,logs=inv:Has("log",1)
        local _,twigs=inv:Has("twigs",1)
        local _,grass=inv:Has("cutgrass",1)
        return 3*(logs or 0)+(twigs or 0)+(grass or 0)
    end
    local short=Survival.RAID_FUEL-carried()
    if short<5 then return false end
    local counts=h:counts()
    for _,name in ipairs({"twigs","cutgrass"}) do
        local _,held=inv:Has(name,1)
        local spare=(counts[name] or 0)-(held or 0)-h:reserved(name)-10
        if spare>=short and h:canReceive(name) then
            local goal=(held or 0)+short
            return h:fetch(name,goal,function() return due() and not inv:Has(name,goal) end) or false
        end
    end
    return false
end

-- Two pairs of goggles lay in the chests while she fought a Deerclops blind in
-- a moon storm, at 3.0 to its 4.9 (SV1, day 170). The house was outside it, and
-- goggles were only ever fetched from inside one.
function Survival.RaidGoggles(h,plan)
    local home=plan.home
    if not plan.warning or not home or not require("wicker_season_gear").StormAbout() then return false end
    local a,inv=h.actor,h.actor.components.inventory
    local worn=require("wicker_worn_out")
    local function pair(i) return i:HasTag("goggles") and not worn.Is(i) end
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    local function due()
        local state=TheWorld.state
        local now=(state.cycles+state.time)*TUNING.TOTAL_DAY_TIME
        return now<math.min(plan.leaveBy or math.huge,(plan.deadline or math.huge)-30)
            and a:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
            and not (head and pair(head)) and #inv:FindItems(pair)==0
    end
    if not due() then return false end
    -- One pair lay on the ground by the hearth, dropped there once (SV1).
    local loose
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,require("wicker_home_range").StorageRadius,{"goggles"},{"INLIMBO","fire"})) do
        local ii=v.components.inventoryitem
        if ii and not ii.owner and ii.canbepickedup and pair(v) and h:available(v) then loose=v break end
    end
    local held
    h:eachStock(function(item,carried) if not carried and item:HasTag("goggles") and pair(item) then held=item.prefab end end)
    local name=not loose and not held and require("wicker_season_gear").StormCraft(h) or nil
    -- With every slot taken none of the three can be had.
    if (loose or held or name) and require("wicker_storage").ShedGear(h,due,"goggles",name and 3 or nil) then return true end
    local acted,why
    if loose then acted,why=h:pickup(loose,due,nil,"PICK_UP_GOGGLES")
    elseif held then acted,why=h:fetch(held,1,due,pair)
    elseif name then acted,why=require("wicker_knowledge").Craft(h,name,false,due) end
    if not acted and h.gogglesSaid~=tostring(why) then
        h.gogglesSaid=tostring(why)
        print(string.format("[Wickerbot] RAID_GOGGLES none loose=%s chest=%s craft=%s why=%s free=%s",tostring(loose),tostring(held),tostring(name),
            tostring(why),tostring(require("wicker_storage").FreeSlots(a))))
    end
    return acted or false
end

function Survival.RaidShort(a)
    local _,night=Survival.NightWindow(a)
    return night>0 and not Survival.WatchLit(a) and (Survival.LightSupply(a) or math.huge)<night
end

-- Replacement and last-resort materials share a bill. A withdrawal
-- does not place a fire, grant approval, or count as actual light.
function Survival.RaidReserve(h,plan,canFetch)
    local a,s=h.actor,TheWorld.components.wicker_survivor
    local b=a.components.builder
    local function needed()
        if plan.choice~="solo" or not canFetch() or not require("wicker_raid_response").FireAllowed(s)
            or not b:IsBuildBuffered("campfire") then return false end
        return Survival.RaidShort(a)
    end
    if not needed() then return end
    local spend=require("robot/resource_spend")
    local totals,items={},{}
    local counts=h:counts()
    local function free(k,stock) return (stock[k] or 0)-spend.Hold(h,k) end
    for _,name in ipairs({"campfire","torch"}) do
        local r=GetValidRecipe(name)
        if r and b:KnowsRecipe(r) then
            local bill={}
            for _,ing in ipairs(r.ingredients) do
                local k=ing.type
                local n=(totals[k] or 0)+math.max(1,RoundBiasedUp(ing.amount*b.ingredientmod))
                if n>free(k,counts) then bill=nil; break end
                bill[k]=n
            end
            if bill then
                for _,ing in ipairs(r.ingredients) do
                    local k=ing.type
                    if not totals[k] then items[#items+1]={prefab=k} end
                    totals[k]=bill[k]
                end
            end
        end
    end
    for _,item in ipairs(items) do item.total=totals[item.prefab] end
    local function allowed(k,n) return needed() and free(k,h:counts())>=n end
    for _,item in ipairs(items) do
        local k,n=item.prefab,item.total
        if not a.components.inventory:Has(k,n)
            and h:fetch(k,n,function() return allowed(k,n) end,nil,items,allowed) then return true end
    end
end

local nearFire,standOff,warmLimit=2.2,1.6,20
-- A camp fire heats what stands within 4 at its fullest (campfire.lua
-- PROPAGATE_RANGES). Five leaves a step to spare; freezing, she does without.
local function fireGround(actor,recipe,p,cool,tight,area)
    if not require("wicker_flingomatic").AllowsBuild(recipe.name,p,area) then return false,"flingomatic" end
    if not TheWorld.Map:CanDeployRecipeAtPoint(p,recipe,0,actor) or require("wicker_land_navigation").NearHole(TheWorld.Map,p) then return false end
    if not cool then
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,tight and 4.1 or 5,nil,{"INLIMBO","FX"})) do
            if v~=actor and v.components.burnable then return false end
        end
    end
    return true
end

-- Check the outward line once per giant. The site is only a candidate.
-- StageFire still checks the ground, cost and permission on arrival.
function Survival.FireApproach(actor,plan,origin,post)
    local raid=require("wicker_raid")
    local recipe=GetValidRecipe("campfire")
    if not recipe or origin:Dist(post)<=raid.SiteRange()+standOff then return end
    local area=require("wicker_flingomatic").BuildArea(recipe.name,post,raid.SiteRange())
    local out=(post-origin):GetNormalized()
    for offset=-raid.SiteRange(),raid.SiteRange(),standOff do
        local fire=post+out*offset
        local stop=fire-out*standOff
        if raid.PostFits(plan,stop) and raid.PostFits(plan,fire)
            and fireGround(actor,recipe,fire,false,nil,area) then return stop,fire end
    end
end

-- At one degree per second, leave time to finish the build. Once the
-- pack is in striking distance or she is overheating, use the nearest site.
function Survival.CoolingPostReach(actor,pos,speed)
    local t=actor.components.temperature
    if not t or not t.overheattemp or not require("wicker_raid_response").Wave() then return 0 end
    local room=(t.overheattemp-t:GetCurrent()-3)*speed
    if room<2.5 or #TheSim:FindEntities(pos.x,0,pos.z,14,{"hound"},{"INLIMBO","pet_hound"})>0 then return 0 end
    return room
end

local function emergencyFire(house,cool,raid,atPost,preferred)
    local actor=house.actor
    local name=cool and "coldfire" or "campfire"
    local builder,recipe=actor.components.builder,GetValidRecipe(name)
    if not recipe or not builder:KnowsRecipe(recipe) or
        not (builder:IsBuildBuffered(name) or builder:HasIngredients(recipe)) then return false end
    local pos=actor:GetPosition()
    local grue=actor.components.grue
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    -- Ordinary survival calls can interrupt a raid without passing its plan.
    -- Screen the build point against the observation the actuator will use.
    local threat=house.context and house.context.raid or raid
    local unlit=Dark.Unsafe(actor)
    local warmth=actor.components.temperature
    local freezing=not cool and warmth and warmth:GetCurrent()<6
    local tight=false
    local refused={}
    local function no(why) refused[why]=(refused[why] or 0)+1 return false end
    -- A crowded farm can block every placement at the survivor's feet.
    -- The stock builder walks to an open site when the kit is already buffered.
    -- A grown camp can fill all of that. Its one furnace smashed, she held a
    -- paid kit, found no gap within 22 and froze at home by day (E05). By
    -- day or lamp in hand, open ground further out is a short walk.
    local reach=atPost and {standOff} or {threat and standOff or 2.5,6,10,16,22}
    if not atPost and not raid and not unlit and (not cool or not threat)
        and (not TheWorld.state.isnight or Dark.WornLightSeconds(actor)>15) then
        for _,dist in ipairs({28,34,40,46}) do reach[#reach+1]=dist end
    end
    local area=require("wicker_flingomatic").BuildArea(name,pos,reach[#reach])
    local darkSite
    local function canPlace(p,dist)
        if threat and not require("wicker_raid").AllowsApproach(threat,pos,p) then return no("toward home") end
        if raid and raid.choice=="solo" then
            local check=require("wicker_raid")
            if not check.Outside(raid,p,not unlit and check.SiteRange() or nil) then return no("inside the yard") end
        end
        local open,blocked=fireGround(actor,recipe,p,cool,tight,area)
        if not open then return no(blocked or "ground") end
        if dist>2.5 then
            if raid and (raid.choice=="solo" or not unlit) and not Survival.PostAccess(actor,p) then return no("dark") end
            if grue and grue.level~=nil and not actor:IsInLight() and (grue.nextHitTime or 0)<dist/speed+2 then return false end
            local Nav=require("wicker_land_navigation")
            if not Nav.Leg(actor,pos,p,true) and not (dist>22 and Nav.Itinerary(actor,pos,p,true)) then return no("no way") end
            local steps=math.ceil(dist/3)
            for i=1,steps do
                if not Field.SafePoint(actor,pos+(p-pos)*(i/steps)) then return no("danger") end
            end
            if cool and not raid and not unlit and not Survival.PostAccess(actor,p) then
                darkSite=darkSite or p
                return no("dark")
            end
        end
        return true
    end
    local function place(p,dist)
        local key=unlit and string.format("night_fire/%d/%d",math.floor(p.x),math.floor(p.z))
        if key and not house:available(key) or not canPlace(p,dist) then return end
        if not bufferFire(house,recipe) then return false end
        builder:MakeRecipeAtPoint(recipe,p,0)
        local a=actor:GetBufferedAction() or actor.components.locomotor.bufferedaction
        if a and a.action==ACTIONS.BUILD then
            a.wickerLightKey=key
            house.submit(a,nil,true)
            return true
        end
        if not builder:IsBuildBuffered(name) then return true end
    end
    if preferred and pos:Dist(preferred)<=standOff+actor:GetPhysicsRadius(0) then
        local built=place(preferred,pos:Dist(preferred))
        if built~=nil then return built end
    end
    local function search(rings,turns,clear)
        for _,dist in ipairs(rings) do
            for i=1,turns do
                local angle=i*2*math.pi/turns
                local p=pos+Vector3(dist*math.cos(angle),0,dist*math.sin(angle))
                if not clear or clear(p,dist) then
                    local built=place(p,dist)
                    if built~=nil then return built end
                end
            end
        end
    end
    local built
    if cool and TheWorld.state.issummer and not unlit and not threat and not atPost then
        local radius=Survival.CoolingPostReach(actor,pos,speed)
        if radius>0 then
            local tinder=require("wicker_combat_tinder")
            local function safe(p,d) return d<=radius and tinder.Bare(p,tinder.CLEAR) end
            built=search(reach,12,safe)
            if built==nil and radius>=28 then built=search({28},12,safe) end
        end
    end
    if built==nil then built=search(reach,12) end
    if built~=nil then return built end
    -- Keep the kit. Light a safe route out instead of retrying under a machine.
    if darkSite and Survival.LeaveGlow(house,false,darkSite) then return true end
    -- Sixty points missed every gap in a grown camp. With the kit in her pack
    -- she stood there from 3 degrees until she was dead (E05).
    -- Nor in a wood at her raid post: every spot was within 5 of a tree.
    if not atPost and (freezing and not raid or raid and GetTime()>=(house.tightPost or 0)) then
        if raid then house.tightPost=GetTime()+5 end
        tight=true
        built=search({3,5,7,9,11,13,15,17,19,21},24)
        if built~=nil then return built end
    end
    -- With the makings of a fire in her pack she stood seventy seconds at her
    -- post without one, and nothing said why (SV1).
    if raid and GetTime()>=(house.postFireSaid or 0) then
        house.postFireSaid=GetTime()+30
        local parts={}
        for why,n in pairs(refused) do parts[#parts+1]=why.."="..n end
        print(string.format("[Wickerbot] POST_FIRE none at=%.0f,%.0f %s",pos.x,pos.z,table.concat(parts," ")))
    end
    return false
end

-- Only deploy a paid kit at the selected staging site. Confirm the fire
-- from the world on the next observation, then maintain it via FieldWarmth.
function Survival.StageFire(h,plan,atPost,preferred)
    local actor=h.actor
    if plan.choice=="solo" and require("wicker_raid_response").Site(h,plan) then return false end
    if plan.choice=="solo" and plan.home and star(h,false,plan) then return true end
    -- The emergency builder rechecks ingredients, approval and the actual
    -- site. A field-gathered recipe need not already be buffered.
    return emergencyFire(h,false,plan,atPost,preferred)
end

local function heatDemand(actor,v,needLight)
    local f=v.components.fueled
    if not f or not v:IsValid() or not actor:IsNear(v,7) or actor.components.temperature:GetCurrent()>48 and not needLight then return end
    local missing=f.maxfuel*.75-f.currentfuel
    if missing>f.maxfuel*.20 then return missing end
end

-- A fixed source only counts at the actual post. Portable lights
-- can be left off until dark, but the hand must remain free to fight.
function Survival.WatchLit(actor,point)
    local dusk,night=Survival.NightWindow()
    if night<=0 or (require("wicker_equipped_light").Glow(actor) or 0)>=dusk+night
        or point and Dark.RefugeAt(actor,point,dusk+night) then return true end
    for _,v in ipairs(actor.components.inventory:FindItems(Gear.Is)) do
        local eq=v.components.equippable
        if eq and eq.equipslot~=EQUIPSLOTS.HANDS and not eq:IsRestricted(actor)
            and lightSeconds(v,actor)>=night then return true end
    end
    return false
end

-- Include the decision interval and the real delay to the light.
-- SGwilson builds in one second, but a staff occupies the hand until
-- its castspell effect on frame 53. A lantern cannot cover that cast.
function Survival.PostAccess(a,point,reservedSlot)
    local state=TheWorld.state
    if not (state.isnight or state.isdusk) or Dark.BrightNightForecast() then return true end
    local vision=a.components.playervision
    if vision and vision:HasNightVision() and not Gear.OwnNightVision(a) then return true end
    local origin=a:GetPosition()
    local travel=point==origin and 0 or origin:Dist(point)/require("wicker_combat_movement").Speed(a)
    local untilLit=travel+1+(reservedSlot and 53*FRAMES or 1)
    return Survival.NightWindow()>untilLit or Dark.CoveredLeg(a,origin,point,untilLit,reservedSlot)
end

function Survival.PostLight(h,point,prepare,fetchable,home,valid)
    local a,state=h.actor,TheWorld.state
    -- A long warning can span the next night. Use the same stock time
    -- budget as the fire kit, before leaving a useful lamp to run dry.
    if prepare and state.isday and stowRaidLamp(h,valid) then return false,true end
    if prepare and fetchable and fetchable() and refuelLamp(h,home,false,fetchable) then
        return false,true
    end
    if not (state.isdusk or state.isnight) or Dark.BrightNightForecast() then return end
    local dusk,night=Survival.NightWindow()
    local horizon=dusk+TUNING.SEG_TIME
    local vision=a.components.playervision
    if vision and vision:HasNightVision() and not Gear.OwnNightVision(a)
        or (require("wicker_equipped_light").Glow(a) or 0)>=horizon
        or Dark.WornLightSeconds(a)>=horizon then return true end
    local covered=Survival.PostAccess(a,point)
    if covered and Dark.RefugeAt(a,point,horizon) then return true end
    -- A spare stays off until GuardLight takes over in the last dusk
    -- segment. Only a lamp needed for this walk burns from now.
    local fromPack=covered and math.min(horizon,2*TUNING.SEG_TIME) or horizon
    local lamp=portable(a,true,fromPack)
    if lamp then
        if covered then return true end
        if prepare then
            local function needed()
                return spareLamp(a,lamp) and not Survival.PostAccess(a,point)
            end
            return false,LightControl.Equip(h,lamp,nil,point,needed,"EQUIP_FIELD_LIGHT"),horizon
        end
    end
    local name=state.issummer and "coldfire" or "campfire"
    local builder=a.components.builder
    local recipe=GetValidRecipe(name)
    if recipe and builder:KnowsRecipe(recipe) then
        if builder:IsBuildBuffered(name) then
            -- Before voluntarily leaving camp, price the watch through
            -- dawn. Once stranded, deploy even a partial supply.
            if prepare and covered and home and a:GetPosition():DistSq(point)>nearFire^2
                and a:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2 then
                local ready,acted=Fuel.FieldLoad(h,recipe,night+math.min(dusk,TUNING.SEG_TIME),fetchable,dusk+night)
                return ready,acted,horizon
            end
            return covered,nil,horizon
        end
        if prepare and (builder:HasIngredients(recipe) or fetchable and fetchable()) then
            local acted=packKit(h,function() return fieldKitStep(h,recipe,fetchable) end)
            if acted then return covered and builder:IsBuildBuffered(name),acted end
        end
    end
    -- No log for a fire, an empty lantern, and 359 grass in the chests: she
    -- met the pack in the dark by the hearth with 33 set teeth traps a short
    -- run away (E05). A torch lasts the watch.
    if prepare and fetchable and fetchable() and not lamp then
        local Kindling=require("wicker_corpse_fire")
        local function wanted() return Kindling.TorchPlan(h) and fetchable() end
        if wanted() and Knowledge.Craft(h,"torch",true,wanted,true) then return false,true,horizon end
    end
    return false,nil,horizon
end

local function coolingBelow(t,seconds,limit)
    return t and t.rate and t.rate<0 and t:GetCurrent()+seconds*t.rate<limit
end

-- Navigation rejects hazardous destinations even for an adjacent hearth.
-- Check the same live geometry before committing the last seconds of light.
local function nightHearth(house,fire)
    if not house:available(fire) then return false end
    local p=fire:GetPosition()
    return not require("wicker_route_hazards").At(p.x,p.z)
end

local function nervous(actor)
    local mind=actor.components.sanity
    return mind and mind.GetPercentWithPenalty and not mind.ignore and mind:GetPercentWithPenalty()<.7 or false
end

-- Below .1 the game drains her mind as in the pitch dark, though Charlie
-- stays away. Fourteen paces from the only pit she counted as lit, and lost
-- 15 to 30 a night while it burned down (E05). Returns the fire to stand by.
function Survival.DimPost(house)
    local actor,state=house.actor,TheWorld.state
    if not state.isnight or TheWorld:HasTag("cave") or not nervous(actor) or not TheSim.GetLightAtPoint then return end
    local p=actor:GetPosition()
    if TheSim:GetLightAtPoint(p.x,0,p.z)>=.2 or Dark.Moonlit(actor) then return end
    if GetTime()>=(house.dimLog or 0) then
        house.dimLog=GetTime()+10
        print(string.format("[Wickerbot] DIM light=%.2f %s",TheSim:GetLightAtPoint(p.x,0,p.z),Dark.PitReport(house)))
    end
    -- The home scan leaves out whatever burns, so ask the ground itself.
    local kinds=state.issummer and COOLING or WARMTH
    local fire=closest(actor,24,function(v) return kinds[v.prefab] and activeFire(v) and nightHearth(house,v) end)
    if not fire then return end
    local d=p:Dist(fire:GetPosition())
    return d>5 and d<Dark.HearthRadius(fire) and fire or nil
end

local function standBy(house,fire)
    local actor=house.actor
    local from,at=actor:GetPosition(),fire:GetPosition()
    local Field=require("wicker_field_safety")
    local base=math.atan2(from.z-at.z,from.x-at.x)
    for _,turn in ipairs({0,.5,-.5,1,-1,1.6,-1.6}) do
        local q=at+Vector3(3.5*math.cos(base+turn),0,3.5*math.sin(base+turn))
        if TheWorld.Map:IsPassableAtPoint(q:Get()) and Field.SafePoint(actor,q) and Field.SafeLeg(actor,from,q,false) then
            local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,q)
            walk.wickerStep="STAND_BY_NIGHT_FIRE"
            walk.validfn=function() return TheWorld.state.isnight and fire:IsValid() and activeFire(fire) end
            house.submit(walk)
            return true
        end
    end
    return false
end

-- Below three quarters of her mind a shadow hand creeps to the fire by night,
-- snuffs it and takes all its fuel. It flees whoever comes within 2 of it and
-- is gone once chased back to its arm. The pit went out with two minutes in it,
-- seventeen lumps of goop in the chest, and she died in the dark (SV1).
function Survival.ShadowHand(house)
    local actor=house.actor
    if not TheWorld.state.isnight or not TheSim.FindEntities then return end
    local p=actor:GetPosition()
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,30,{"shadowhand"},{"INLIMBO"})) do
        local fire=v.fire
        if not v.dissipating and fire and fire:IsValid() and (WARMTH[fire.prefab] or COOLING[fire.prefab])
            and activeFire(fire) and actor:IsNear(fire,20) then
            local d=v:GetPosition():DistSq(fire:GetPosition())
            -- Only one she can frighten from the lit ground. She stood at the edge
            -- of the light beside one out of reach, a hundred seconds, for 81 of
            -- her mind (SV1).
            local reach=math.max(1.5,Dark.HearthRadius(fire)*.7)+1.8
            if d<=reach*reach and (not dist or d<dist) then best,dist=v,d end
        end
    end
    return best
end

local function chaseHand(house,hand)
    local actor,fire=house.actor,hand.fire
    local from,at,q=actor:GetPosition(),fire:GetPosition(),hand:GetPosition()
    -- Only as far out as the fire lights her.
    local reach,d=math.max(1.5,Dark.HearthRadius(fire)*.7),q:Dist(at)
    if d>reach then q=at+(q-at)*(reach/d) end
    if from:Dist(q)<.4 then return "continue" end
    local function safe()
        if not TheWorld.state.isnight or not hand:IsValid() or hand.dissipating or not fire:IsValid() or not activeFire(fire) then return false end
        local p=actor:GetPosition()
        return Dark.CoveredLeg(actor,p,q,p:Dist(q)/require("wicker_combat_movement").Speed(actor)+1)
            and require("wicker_field_safety").SafeLeg(actor,p,q,false)
    end
    if not TheWorld.Map:IsPassableAtPoint(q:Get()) or not safe() then return false end
    local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,q)
    walk.wickerStep="CHASE_SHADOW_HAND"
    walk.validfn=safe
    house.submit(walk)
    return true
end

-- An unlit pit supplies no light and spends nothing while waiting for dark.
-- In a lit pit reserve only what is missing between now and dawn.
Survival.DAWN_SPARE=20
local function nightFireDemand(house,fire,window)
    local actor,state=house.actor,TheWorld.state
    if not state.isnight or not fire:IsValid() or not nightHearth(house,fire) then return end
    local _,remaining=Survival.NightWindow(actor)
    if remaining<=0 or Dark.Moonlit(actor)
        or actor.components.playervision and actor.components.playervision:HasNightVision() then return end
    -- Fed for exactly the night, the pit drew in ten seconds before dawn and
    -- left her 4.5 s in the dark with 16 twigs in hand (E05).
    remaining=remaining+Survival.DAWN_SPARE
    local f=fire.components.fueled
    if not f then return end
    -- Walking back into a lit yard should not reverse the fuel decision.
    -- Check the destination too, using a source that actually lasts to dawn.
    if not activeFire(fire) and Dark.RefugeAt(actor,fire:GetPosition(),remaining) then return end
    if Dark.LitHere(actor) and (not activeFire(fire) or Dark.OtherFixedLight(actor,fire,remaining)) then
        if activeFire(fire) and GetTime()>=(house.fireIdleLog or 0) then
            house.fireIdleLog=GetTime()+15
            print(string.format("[Wickerbot] NIGHT_FIRE_IDLE fire=%s fuel=%.0f another light on her",tostring(fire.prefab),f.currentfuel))
        end
        return
    end
    local rate=math.max(.01,f.rate*f.rate_modifiers:Get())
    local burning=activeFire(fire)
    if burning and Dark.HearthRadius(fire)<=0 then return end
    local left=burning and f.currentfuel/rate or 0
    local eta=actor:GetPosition():Dist(fire:GetPosition())/math.max(1,actor.components.locomotor:GetRunSpeed())
    -- Below half a fire's light draws in. Left to its last quarter, one
    -- shadow fight outlasted it, and she died beside the cold pit with the
    -- charcoal eight paces off (E05). The demand is exact, so early costs
    -- nothing.
    if left>=remaining or left>=eta+(window or math.max(8,(f.maxfuel or 0)*.5/rate)) then return end
    -- A torch may stand in for the end of the fire only while her mind can
    -- pay for it: the last minute of a dying pit costs as much as the dark.
    local _,_,supplied=portable(actor)
    -- Nor in a raid: the weapon needs that hand.
    if nervous(actor) or house.context and house.context.raid then supplied=0 end
    local other=left+supplied<remaining and Dark.OtherFixedLight(actor,fire,remaining)
    if left+supplied>=remaining or other then
        if GetTime()>=(house.fireIdleLog or 0) then
            house.fireIdleLog=GetTime()+15
            print(string.format("[Wickerbot] NIGHT_FIRE_IDLE fire=%s left=%.0f remaining=%.0f lamp=%.0f other=%s",
                tostring(fire.prefab),left,remaining,supplied or 0,tostring(other)))
        end
        return
    end
    return (remaining-left)*rate
end

-- The post is already clear of buildings and has safe exits. A distant
-- build would abandon it. Recheck the actual light on each return.
function Survival.GuardLight(h,tendOnly,inspect,hold)
    local a,state=h.actor,TheWorld.state
    if not state.isnight and (tendOnly or not state.isdusk) then return false end
    local dusk=Survival.NightWindow(a)
    if Dark.BrightNightForecast() or a.components.playervision and a.components.playervision:HasNightVision() then return false end
    -- Do not wait for the last dusk segment if exposure would interrupt
    -- deployment first. This only moves placement of an already paid fire.
    local early=dusk>TUNING.SEG_TIME
    if early and not (require("wicker_cold_season")()
        and coolingBelow(a.components.temperature,dusk-TUNING.SEG_TIME,0)
        and a.components.builder:IsBuildBuffered("campfire")) then return false end
    -- Minimum lifetime applies to a new destination. At her feet, the
    -- last seconds are still usable for ADDFUEL, even in heavy rain.
    local source=Dark.FixedLightAt(a,a:GetPosition(),state.isnight and 0 or nil)
    if source then
        if (WARMTH[source.prefab] or COOLING[source.prefab]) and source.components.burnable
            and source.components.fueled and h:available(source) then
            return useFuel(h,source,false,true,function()
                if not activeFire(source) then return end
                if state.isnight then return nightFireDemand(h,source,TUNING.SEG_TIME) end
                if not tendOnly then return heatDemand(a,source,true) end
            end,inspect)
        end
        return false
    end
    -- A fighting post must stay in reach. An unengaged retreat can still
    -- use an open site if the whole approach and build fit in daylight.
    local function deploy()
        -- A pause between escape legs has no approved fire site.
        if hold and (hold.kind=="hound" or hold.hold) then return false end
        return emergencyFire(h,state.issummer,hold,not hold or hold.choice=="solo")
    end
    if early then return not tendOnly and deploy() end
    local light=require("wicker_equipped_light")
    if light.Settling(a) then return false end
    local horizon=dusk+TUNING.SEG_TIME
    local active=light.Active(a) or light.Glow(a)
    if active and (tendOnly or math.max(Dark.WornLightSeconds(a),light.Glow(a) or 0)>=horizon) then return false end
    -- At a summer watch the torch packed for this leg also covers the
    -- post. Do not deploy a cold fire just because that light is consumable.
    local ready=portable(a,true,horizon)
    if active and not (state.issummer and ready) then return deploy() end
    local lamp=ready or portable(a,true)
    if lamp and not tendOnly and not (state.issummer and ready) and Gear.PackRank(lamp)==1 and deploy() then return true end
    if lamp then
        local function needed()
            return spareLamp(a,lamp)
                and (not tendOnly or TheWorld.state.isnight and lastingSeconds(lamp)>0 and LightControl.NeedOwn(a))
        end
        if not needed() then return false end
        if inspect then return true end
        local lit=h:inventoryAction(lamp,ACTIONS.EQUIP,needed,"EQUIP_NIGHT_LIGHT")
        -- The raid's own rule put it away again, eleven times in eight seconds.
        if lit then h.raidLamp=GetTime() end
        return lit
    end
    return not tendOnly and deploy()
end

-- A torch lasts 75 seconds. She burned 62 of them standing in the light of the
-- campfire, and it went out as she reached the Deerclops: the raid was called
-- off in the dark while a watchtower fell (SV1).
function Survival.SavePostTorch(h,site)
    local a=h.actor
    local inv=a.components.inventory
    local function wasted()
        local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
        return held and held.prefab=="torch" and require("wicker_raid").LitSite(site)
            and Dark.FixedLightAt(a,a:GetPosition(),15)~=nil and held or nil
    end
    local torch=wasted()
    if not torch or GetTime()-(a._wickerArming or -math.huge)<2 then return false end
    return h:inventoryAction(torch,ACTIONS.UNEQUIP,function() return wasted()==torch end,"SAVE_POST_TORCH")
end

-- Only stage and recover outside combat. The duel bends its existing
-- dodge toward this site without planning a second walk between swings.
function Survival.RaidPost(h,plan)
    local a,v=h.actor,plan.boss
    local raid=require("wicker_raid")
    local site=require("wicker_raid_response").Site(h,plan)
    if v and v:IsValid() and v.components.combat.target==a then return end
    if not site then
        -- Contact can precede the last leg of the planned exit. Deploy
        -- the paid kit outside before closing, while there is still room.
        if raid.Detached(v) and raid.Outside(plan,a:GetPosition())
            and not a:IsNear(v,require("wicker_pursuit").range) then
            return Survival.StageFire(h,plan)
        end
        return
    end
    local radius=raid.SiteRange()
    if v and v:IsValid() and (a:IsNear(v,radius) or require("wicker_combat_profiles").Danger(v,require("wicker_combat_profiles").Get(v))) then return end
    local here,post=a:GetPosition(),site:GetPosition()
    local d=here:Dist(post)
    local t=a.components.temperature
    local travel=d/a.components.locomotor:GetRunSpeed()
    local cooling=coolingBelow(t,travel,warmLimit)
    local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(a)
        and not require("wicker_raid_response").Glow(a) and not Dark.BrightNightForecast()
    local function demand()
        if raid.LitSite(site) then return heatDemand(a,site,dark) end
    end
    if useFuel(h,site,false,true,demand) then return true end
    local hold=plan.warning or cooling or dark and not Dark.CanReachWithLight(a,v and v:GetPosition() or post)
    if d>nearFire and hold then
        local pt=post+(here-post)*(standOff/d)
        local function leg()
            local p=a:GetPosition()
            return raid.LitSite(site) and raid.AllowsApproach(plan,p,pt)
                and (not v or v:IsValid() and not a:IsNear(v,radius))
                and (not dark or Dark.CanReachWithLight(a,pt))
        end
        if leg() and Field.SafeLeg(a,here,pt,dark) then
            return h:walkOut(site,pt,leg)
        end
    end
    if hold and d<=radius then
        if Survival.SavePostTorch(h,site) then return true end
        return false,"holding the lit outdoor defense post",1,"retreat"
    end
end

-- A Scaled Furnace heats forever without fuel. While one is within a short
-- walk, go back to it instead of spending logs and grass on a campfire.
local FURNACE_WALK=20 -- seconds of running
local function furnaceWarmth(h,raid,guard)
    local actor=h.actor
    local p=actor:GetPosition()
    local speed=math.max(1,actor.components.locomotor:GetRunSpeed())
    local best,dist,point
    local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,speed*FURNACE_WALK,{"HASHEATER"},{"INLIMBO","burnt"})) do
        if v.prefab=="dragonflyfurnace" and v.components.heater and h:available(v)
            and (not raid or require("wicker_raid").AllowsApproach(raid,p,v:GetPosition())) then
            local q=v:GetPosition()
            local d=p:Dist(q)
            if not dist or d<dist then
                local stand=d<=3.5 and p or q+(p-q)*(2.2/d)
                if not guard or guard(p,stand) and Field.SafePoint(actor,stand) and Field.SafeLeg(actor,p,stand,dark) then
                    best,dist,point=v,d,stand
                end
            end
        end
    end
    if not best then return end
    if dist<=3.5 then return false,"warming at the Scaled Furnace",1,"temperature" end
    if not guard and not Field.SafeLeg(actor,p,point,dark) then
        local path=Field.FieldRoute(actor,p,point,dark)
        point=path and path[1]
    end
    if not point or not Field.SafePoint(actor,point) then return end
    print(string.format("[Wickerbot] WARMTH walk to dragonflyfurnace dist=%.0f temp=%.1f",dist,actor.components.temperature:GetCurrent()))
    return h:walkOut(best,point,function()
        return best:IsValid() and Field.SafePoint(actor,point)
            and (not guard or guard(actor:GetPosition(),point))
            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),point))
    end)
end

-- The fire she lit for this fight, while it burns.
local function fightFire(actor)
    local at=actor._wickerFightFire
    if not at then return end
    local p=actor:GetPosition()
    if p:Dist(at)<=24 then
        for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,2,{"campfire"},{"INLIMBO","burnt"})) do
            if v.prefab=="campfire" and v.components.burnable and v.components.burnable:IsBurning() then
                return v,p:Dist(v:GetPosition())
            end
        end
    end
end

function Survival.FurnaceNear(actor)
    local p=actor:GetPosition()
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,math.max(1,actor.components.locomotor:GetRunSpeed())*2*FURNACE_WALK,{"HASHEATER"},{"INLIMBO","burnt"})) do
        local d=v.prefab=="dragonflyfurnace" and v.components.heater and p:Dist(v:GetPosition())
        -- Not one a Brightshade guards: she was turned back from it over
        -- and over with a second furnace twenty steps away.
        if d and (not dist or d<dist) then
            local q=v:GetPosition()
            if not require("wicker_brightshade").Near(q+(p-q)*(2.5/math.max(2.5,d))) then best,dist=v,d end
        end
    end
    if not best then return fightFire(actor) end
    return best,dist
end

-- Far from any furnace she fought from 46 degrees down to -13, unhurt, with
-- grass and logs for two fires in her pack (E05). The giant's laser breaks a
-- campfire sooner or later; until then a duel beside it costs no heat.
Survival.FIGHT_FIRE_GAP=14
function Survival.FightFire(h,boss)
    local actor=h.actor
    local here,there=actor:GetPosition(),boss:GetPosition()
    local gap=here:Dist(there)
    if gap<Survival.FIGHT_FIRE_GAP or fightFire(actor) then return false end
    local builder,recipe=actor.components.builder,GetValidRecipe("campfire")
    if not builder or not recipe or not builder:KnowsRecipe(recipe)
        or not (builder:IsBuildBuffered("campfire") or builder:HasIngredients(recipe)) then return false end
    local distance=1.8
    local area=require("wicker_flingomatic").BuildArea(recipe.name,here,distance)
    local out=(here-there)*(1/gap)
    for _,turn in ipairs({0,.8,-.8,1.6,-1.6}) do
        local c,s=math.cos(turn),math.sin(turn)
        local p=Vector3(here.x+distance*(out.x*c-out.z*s),0,here.z+distance*(out.x*s+out.z*c))
        if fireGround(actor,recipe,p,false,true,area) and Field.SafePoint(actor,p) then
            if not bufferFire(h,recipe) then return false end
            builder:MakeRecipeAtPoint(recipe,p,0)
            local a=actor:GetBufferedAction() or actor.components.locomotor.bufferedaction
            if a and a.action==ACTIONS.BUILD then
                a.wickerStep="FIGHT_FIRE"
                actor._wickerFightFire=p
                h.submit(a,nil,true)
                return true
            end
            return not builder:IsBuildBuffered("campfire")
        end
    end
    return false
end

-- Chased and about to freeze: outrun it to the furnace and
-- fight on beside that heat (Raid.Observe has let go of the raid by then).
-- The pit was 42 steps off and she looked within 40. A hound stood where neither
-- could reach the other, and she kept it company for two minutes, from 14
-- degrees to her death by cold (SV1).
Survival.PIT_FIGHT,Survival.PIT_COOL,Survival.PIT_REACH=8,60,64
function Survival.PitInCold(actor,pursuer,home)
    local t=actor.components and actor.components.temperature
    if not t then return end
    local cold=t:GetCurrent()<Survival.PIT_FIGHT and (TheWorld.state.iswinter or (t.rate or 0)<0)
    local hot=t:GetCurrent()>Survival.PIT_COOL and TheWorld.state.issummer
    if not cold and not hot and not pursuer then return end
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,40,{"epic","_combat"},{"INLIMBO"})) do
        if not pursuer and v.prefab~="lordfruitfly" then return end
    end
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,cold and Survival.PIT_REACH or 40,{"campfire"},{"INLIMBO","burnt"})) do
        if (hot and (v.prefab=="coldfirepit" or v.prefab=="coldfire") or not hot and (v.prefab=="firepit" or v.prefab=="campfire"))
            and v.components.burnable and v.components.burnable:IsBurning() then
            local d=p:Dist(v:GetPosition())
            if (not dist or d<dist) and (not pursuer or require("wicker_raid").SafeLead(actor,pursuer,home,p,v:GetPosition())) then
                best,dist=v,d
            end
        end
    end
    return best,dist
end
function Survival.WarmRetreat(h,threat,home)
    local s=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local raid=s and s.retreat and s.retreat.raid
    local actor=h.actor
    local Raid=require("wicker_raid")
    home=home or h.materialHome
    local chased=home and Raid.Wrecks(threat) and threat.components.combat.target==actor
    local camp,dist=fightFire(actor)
    local best
    -- Hounds go for her, not for the hearth. Twenty steps from a burning pit she
    -- fought them for eighty seconds below zero, and the cold took a hundred of
    -- her health (SV1).
    if chased then
        -- The ordinary emergency builder can light the field fire too.
        -- A hot furnace in the kitchen cannot replace that fire mid-chase.
        camp,dist=Survival.PitInCold(actor,threat,home)
        if camp then best=camp else best,dist=Survival.FurnaceNear(actor) end
    elseif not camp and (not raid or not raid.dying) then
        camp,dist=Survival.PitInCold(actor)
        if not camp then return false end
        best=camp
    else best,dist=Survival.FurnaceNear(actor) end
    local p=actor:GetPosition()
    if not best then return false end
    local cools=best==camp and (best.prefab=="coldfirepit" or best.prefab=="coldfire")
    if best==camp and dist<=7 then
        -- Within the fire's reach the combat planner takes over. Tell
        -- this pass when a long pursuit would undo the cooling walk.
        local t=actor.components.temperature
        if cools and not chased and not TheWorld.state.isnight and (t.rate or 0)<-.05
            and t:GetCurrent()>Survival.PIT_COOL then return false,best end
        return false
    end
    if dist<=6 or best==camp and not cools and actor.components.temperature:GetCurrent()>=30 then return false end
    -- Warm enough and lit, she fights on within ten of it. Called back from
    -- six after every dodge, she gave up each opening and only took blows.
    if best~=camp and dist<=10 and actor.components.temperature:GetCurrent()>=12 and actor:IsInLight() then return false end
    -- Nor is there any hurry at 42 degrees in the light: every other step back
    -- to the furnace walked her into a Treeguard slower than her own stroll.
    if best~=camp and actor.components.temperature:GetCurrent()>=25 and actor:IsInLight()
        and (not TheWorld.state.isnight or require("wicker_equipped_light").Active(actor)) then return false end
    -- By night the same holds with a lamp of her own. At 50 degrees, torch in
    -- hand, she walked back to the furnace and brought the Deerclops into the
    -- kitchen with her (SV1).
    local q=best:GetPosition()
    -- A furnace glows. Without a lamp she may cross a gap of under four
    -- seconds to it: following the giant's own light instead led her 70 units
    -- from the heat, and she froze (E05).
    if TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
        and dist-2.5>4*math.max(1,actor.components.locomotor:GetRunSpeed())
        and not Dark.CanReachWithLight(actor,q+(p-q)*(2.5/dist)) then return false end
    -- A windup that reaches her is stepped out of first. Walking on through
    -- it, she was struck every four seconds, 14 times in one fight (E05).
    local goal=q+(p-q)*(2.5/dist)
    local Profiles=require("wicker_combat_profiles")
    -- At 61 degrees the cold fire pulled her back towards the kitchen
    -- each time the pack followed her onto bare ground. Do not undo the
    -- lure for preventive cooling. Actual heat damage still takes priority.
    local function clear(at)
        for _,v in ipairs(TheSim:FindEntities(at.x,0,at.z,16,{"_combat","hostile"},{"INLIMBO"})) do
            local profile=Profiles.Get(v)
            if profile and Profiles.Danger(v,profile) then return false end
            if cools and profile and profile.deathFire and v.components.combat.target==actor
                and not actor.components.temperature:IsOverheating()
                and not require("wicker_combat_tinder").Bare(goal) then return false end
        end
        return true
    end
    if not clear(p) then return false end
    local Nav=require("wicker_land_navigation")
    if not Raid.SafeLead(actor,threat,home,p,goal) then return false end
    if not Nav.Leg(actor,p,goal,true) then
        local path=Nav.Itinerary(actor,p,goal,true)
        goal=path and path[1]
        if not goal or not Raid.SafeLead(actor,threat,home,p,goal) then return false end
    end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="WARM_RETREAT"
    local nextCheck=GetTime()+.2
    a.validfn=function()
        local at=actor:GetPosition()
        if cools and GetTime()>=nextCheck then
            if not clear(at) then return false end
            nextCheck=GetTime()+.2
        end
        return best:IsValid() and Raid.SafeLead(actor,threat,home,at,goal)
            and (best~=camp or best.components.burnable and best.components.burnable:IsBurning())
    end
    h.submit(a)
    return true
end

-- A solo Deerclops fight takes about five minutes at 0.2 degrees a second,
-- and its laser destroys the campfire she fights at. The warning is the time
-- to warm up: she once left the pit at 22 degrees and froze unhurt.
local WARM_BY,WARM_TO=40,50
local function warmingUp(actor,raid,q)
    local boss=raid and raid.boss
    if not q or raid.kind~="deerclops" or raid.choice~="solo" or TheWorld.state.season~="winter"
        or boss and boss:IsValid() and actor:IsNear(boss,24) then
        if q then q.warming=nil end
        return false
    end
    local now=actor.components.temperature:GetCurrent()
    if q.warmed and now<q.warmed-15 then q.warmed=nil end
    if now>=WARM_TO then q.warming,q.warmed=nil,now end
    q.warming=not q.warmed and (q.warming or now<WARM_BY) or nil
    return q.warming==true
end

function Survival.FieldWarmth(h,home,raid,post)
    local actor=h.actor
    local t=actor.components.temperature
    -- A raid or an empty home hearth can leave a resident freezing inside camp.
    if not home or not raid and actor:GetPosition():DistSq(home)<24^2 and t:GetCurrent()>3 then return false end
    local p=actor:GetPosition()
    local seekFire=not post and coolingBelow(t,0,warmLimit)
    -- With a live giant and no field kit, use a safe, verified way back
    -- to existing warmth while the boss is detached from the resident.
    local nightRefuge
    local warming,q=false,nil
    if raid and raid.choice=="solo" then
        local response=require("wicker_raid_response")
        q=TheWorld.components.wicker_survivor._raidQuestions[raid.kind]
        local _,night=Survival.NightWindow(actor)
        nightRefuge=not TheWorld.state.isday and (Survival.LightSupply(actor) or math.huge)<night
            and response.Recover(actor,raid,true)
        seekFire=seekFire or nightRefuge
        raid.recoverHeat=response.Recover(actor,raid,seekFire)
        if q then q.recoverHeat=raid.recoverHeat end
        -- Warming to 50 at the household pit used up the last walk out.
        -- Still answer real exposure and use the fire at the field post.
        if leavingForPost(raid) and not seekFire and t:GetCurrent()>=warmLimit
            and p:Dist(home)<=require("wicker_home_range").StorageRadius then
            if q then q.warming=nil end
            return false
        end
        warming=warmingUp(actor,raid,q)
    end
    local radius=seekFire and 60 or warming and 24 or 7
    local fires=TheSim:FindEntities(p.x,0,p.z,radius,{"campfire"},{"INLIMBO","burnt"})
    -- Her own hearth too, from a little farther. It burned 69 away while she
    -- stood out a winter night by torchlight, 45 degrees down to 15, and she
    -- met the Deerclops at dawn like that (E05).
    local away=seekFire and p:Dist(home) or 0
    if away>radius-8 and away<=100 then
        for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,8,{"campfire"},{"INLIMBO","burnt"})) do
            if not actor:IsNear(v,radius) then fires[#fires+1]=v end
        end
    end
    if seekFire or warming then table.sort(fires,function(a,b) return actor:GetDistanceSqToInst(a)<actor:GetDistanceSqToInst(b) end) end
    for _,v in ipairs(fires) do
        local f=v.components.fueled
        if WARMTH[v.prefab] and f and h:available(v) and (not raid or require("wicker_raid").AllowsApproach(raid,p,v:GetPosition()))
            and (not post or v.components.burnable and v.components.burnable:IsBurning() and actor:IsNear(v,7)) then
            local function demand() return heatDemand(actor,v,nightRefuge) end
            if not post and useFuel(h,v,false,true,demand) then return true end
            local burning=v.components.burnable and v.components.burnable:IsBurning()
            local function canRelight()
                return seekFire and (nightRefuge or t:GetCurrent()<24) and v.prefab=="firepit"
                    and useFuel(h,v,false,true,function() return f.maxfuel*.75 end,true)
            end
            if burning or canRelight() then
                local at=v:GetPosition()
                local d=p:Dist(at)
                if d>nearFire and (post or nightRefuge or warming or t:GetCurrent()<24 and t.rate<0) then
                    local point=at+(p-at)*(standOff/d)
                    if d>7 then
                        local dark=TheWorld.state.isnight and not require("wicker_equipped_light").Active(actor)
                        if not Field.SafeLeg(actor,p,point,dark) then
                            local path=Field.FieldRoute(actor,p,point,dark)
                            point=path and path[1]
                        end
                    end
                    if point and Field.SafePoint(actor,point) and (not post or post(point)) then
                        return h:walkOut(v,point,function() return (not post or post(point)) and v:IsValid() and (v.components.burnable:IsBurning() or canRelight())
                            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),point)) end,"SEEK_FIELD_HEAT")
                    end
                end
                if post then return d<=nearFire and (t.rate or 0)>0 and "continue" or false end
                if warming and d<=nearFire then
                    if t.rate>0 then return "continue" end
                    -- This fire warms no further. Do not keep coming back to it.
                    q.warming,q.warmed=nil,t:GetCurrent()
                end
                if raid and d<=nearFire and (nightRefuge or t:GetCurrent()<30
                    and (t:GetCurrent()<18 or p:Dist(home)>45))
                    and (not raid.boss or not raid.boss:IsValid() or not actor:IsNear(raid.boss,24)) then
                    return "continue"
                end
                return false
            end
        end
    end
    if post or t:GetCurrent()>14 or t.rate>=0 and t:GetCurrent()+(t.delta or 0)>8 then return false end
    local walked,why,delay,signal=furnaceWarmth(h,raid)
    if walked~=nil then return walked,why,delay,signal end
    if emergencyFire(h,false,raid) then return true end
    local builder,recipe=actor.components.builder,GetValidRecipe("campfire")
    if not recipe or not builder:KnowsRecipe(recipe) or builder:IsBuildBuffered("campfire")
        or builder:HasIngredients(recipe) then return false end
    local inv=actor.components.inventory
    local missing={}
    for _,ingredient in ipairs(recipe.ingredients) do
        local n=math.max(1,RoundBiasedUp(ingredient.amount*builder.ingredientmod))
        if not inv:Has(ingredient.type,n) then missing[ingredient.type]=n end
    end
    local function accessible(v)
        return v:IsValid() and not v.components.inventoryitem.owner and v.components.inventoryitem.canbepickedup
            and h:available(v) and inv:CanAcceptCount(v,1)>0 and not inv:Has(v.prefab,missing[v.prefab])
            and (not raid or require("wicker_raid").AllowsApproach(raid,actor:GetPosition(),v:GetPosition()))
            and Field.SafeLeg(actor,actor:GetPosition(),v:GetPosition(),false)
            and (not TheWorld.state.isnight or Dark.WorkAccess(actor,v))
    end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,12,{"_inventoryitem"},EXCLUDE)) do
        if missing[v.prefab] and accessible(v) and h:pickup(v,function() return accessible(v) end,nil,"COLLECT_FIRE_INGREDIENT") then return true end
    end
    return false
end

function Survival.RaidSupplies(h,raid,lightingOnly)
    local actor=h.actor
    local state=TheWorld.state
    if state.isnight or not raid or not (raid.center or raid.cold) then return false end
    local response=require("wicker_raid_response")
    local function free() return raid.choice~="solo" or response.SupplyWindow(h,raid) end
    if not free() then return false end
    local p=actor:GetPosition()
    local winter=state.season=="winter" or raid.cold==true
    local drops=TheSim:FindEntities(p.x,0,p.z,winter and 132 or 64,nil,EXCLUDE,{"_inventoryitem","pickable","CHOP_workable"})
    if #drops==0 then return false end
    local dusk,night=Survival.NightWindow()
    if dusk<6 then return false end
    local lampShort=night>0 and (Survival.LightSupply(actor) or math.huge)<night+6
    local inv=actor.components.inventory
    local campNeed={}
    local recipe=winter and GetValidRecipe("campfire")
    local builder=actor.components.builder
    if recipe and not builder:IsBuildBuffered("campfire") then
        for _,ingredient in ipairs(recipe.ingredients) do
            local amount=math.max(1,RoundBiasedUp(ingredient.amount*builder.ingredientmod))
            if not inv:Has(ingredient.type,amount) then campNeed[ingredient.type]=amount end
        end
    end
    local missingCamp=next(campNeed)~=nil
    if lightingOnly and not lampShort and not missingCamp then return false end
    -- A cold survivor with a torch still needs a fire. Scan farther for
    -- its missing ingredients while there is daylight for the return trip.
    local radius=missingCamp and math.max(64,math.min(132,(dusk-10)*actor.components.locomotor:GetRunSpeed()/2)) or 64
    local wanted={log=winter and require("wicker_climate").WoodGoal() or 4}
    if winter then
        wanted.driftwood_log=6
        if not h:held("axe") and not h:held("goldenaxe") then wanted.flint=2 end
    end
    for _,name in ipairs({"cutgrass","twigs"}) do
        wanted[name]=torchAmount(actor,name)
    end
    if winter then wanted.cutgrass=wanted.cutgrass+Survival.WinterCampGrass(actor) end
    local route=require("wicker_raid")
    local function resource(v)
        local c=v.components
        local ii=c.inventoryitem
        if ii and not ii.owner and ii.canbepickedup and inv:CanAcceptCount(v,1)>0 then return v.prefab,"pickup" end
        if c.pickable and c.pickable.caninteractwith and c.pickable:CanBePicked()
            and (winter or lampShort and (c.pickable.product=="cutgrass" or c.pickable.product=="twigs")) then return c.pickable.product,"pick" end
        if not winter then return end
        local w=c.workable
        if (v.prefab=="evergreen" or v.prefab=="deciduoustree") and not v:HasOneOfTags("stump","burnt","fire","smolder")
            and w and w:CanBeWorked() and w:GetWorkAction()==ACTIONS.CHOP and dusk>30 and h:canReceive("log")
            and (h:held("axe") or h:held("goldenaxe") or Knowledge.Plan(h,"axe",true)) then return "log","chop" end
    end
    local function safe(v)
        if not v:IsValid() or not h:available(v) then return end
        local from,to=actor:GetPosition(),v:GetPosition()
        local distance=from:DistSq(to)
        if distance>radius^2 then return end
        local product,kind=resource(v)
        local lamp=lampShort and kind=="pickup" and lightSeconds(v)>5
            and v.components.equippable and not v.components.equippable:IsRestricted(actor)
            and require("wicker_spare_gear").Unclaimed(h,v)
        if kind=="chop" and missingCamp and not campNeed.log and actor.components.temperature:GetCurrent()<20 then return end
        if not lamp and (not wanted[product] or inv:Has(product,wanted[product])) then return end
        if lightingOnly and not lamp and not campNeed[product] and not (lampShort and (product=="twigs" or product=="cutgrass")) then return end
        if distance>64^2 and not campNeed[product] then return end
        if not winter and not lampShort and from:DistSq(to)>26^2 then return end
        local travel=(from:Dist(to)+to:Dist(p))/math.max(1,actor.components.locomotor:GetRunSpeed())
        if TheWorld.state.isnight or Survival.NightWindow()<travel+5
            or not raid.cold and not route.AllowsApproach(raid,from,to) or not Field.SafeLeg(actor,from,to,false) then return end
        return kind,product,lamp
    end
    local best,kind,product,score
    for _,v in ipairs(drops) do
        local k,id,lamp=safe(v)
        if k then
            local value=p:Dist(v:GetPosition())+(k=="chop" and 12 or k=="pick" and 3 or 0)
            if lamp then value=value-math.min(75,lightSeconds(v))
            elseif lampShort and (id=="cutgrass" or id=="twigs") and not inv:Has(id,torchAmount(actor,id)) then
                value=value-48
            elseif campNeed[id] then
                value=value-64
            end
            if not score or value<score then best,kind,product,score=v,k,id,value end
        end
    end
    if not best then return false end
    local function needed() return free() and safe(best)==kind end
    if kind=="pickup" then return h:pickup(best,needed,nil,"GATHER_RAID_SUPPLIES") end
    if kind=="chop" then
        if not h:held("axe") and not h:held("goldenaxe") and Knowledge.Craft(h,"axe",true,needed) then return true end
        return h:work(best,ACTIONS.CHOP,"axe",needed)
    end
    -- Inventory:Has includes the cursor. Clearing it before the next step
    -- dropped every blade of grass in a full pack during a night raid.
    if not h:canReceive(product) then
        return require("wicker_storage").ShedGear(h,function()
            return needed() and not h:canReceive(product)
        end,product,1,nil,wanted)
    end
    local inventory=require("wicker_inventory")
    local function packed() return inventory.PackedCount(inv,product) end
    local before=packed()
    return h:action(best,ACTIONS.PICK,nil,function() return needed() and h:canReceive(product) end,
        function() return packed()>before end,"PICK_RAID_SUPPLIES")
end

-- She froze on the fifth day of spring, soaked through, with the grove thirty
-- steps off: it is the cold that calls for wood, not the calendar (SV1).
function Survival.FirewoodRun(h,home)
    if not home or TheWorld.state.issummer then return false end
    if emergencyFire(h,false) then h.firewood=nil;return true end
    if Survival.RaidSupplies(h,{cold=true},true) then h.firewood=h.firewood or GetTime();return true end
    return false
end

local BALLAST={rocks=1,spoiled_food=2,poop=3,flint=4,rock_avocado_fruit=5,nitre=6,twigs=7}

-- No nitre for a cold fire, rot in all five ice boxes: she stood 80 seconds
-- under her umbrella going from 70 degrees to 85 and died with the rain book
-- in her pack (E05). Soaked, a player feels up to 30 degrees less, so she
-- calls the rain and lets it fall on her.
Survival.SOAK_AT,Survival.SOAK_SANITY=66,75
function Survival.Soak(house)
    local a=house.actor
    local c=a.components
    local t,wet=c.temperature,c.moisture
    if not t or not wet or not wet.GetMoisturePercent or t:GetCurrent()<Survival.SOAK_AT then return end
    local now=GetTime()
    if TheWorld.state.israining then
        a._wickerSoak=now+20
        if wet:GetMoisturePercent()>=.95 then return end
        for _,slot in ipairs({EQUIPSLOTS.HANDS,EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY}) do
            local v=c.inventory:GetEquippedItem(slot)
            local cover=v and v.components.waterproofer and v.components.waterproofer:GetEffectiveness()>0
                and not v.components.container and not v.components.equippable.preventunequipping
                and not Dark.NeedsEquippedLight(a,v)
            if cover and house:inventoryAction(v,ACTIONS.UNEQUIP,function()
                return TheWorld.state.israining and v:IsValid() and v.components.equippable:IsEquipped()
            end,"TAKE_OFF_RAIN_COVER") then return true end
        end
        return false,"waiting for the rain to cool her",1,"temperature"
    end
    if house.rainCalled and now>=house.rainCalled and now-house.rainCalled<10 then
        return false,"waiting for the called rain",1,"temperature"
    end
    if TheWorld.state.precipitation~=nil and TheWorld.state.precipitation~="none" then return end
    if not c.sanity or c.sanity.current<Survival.SOAK_SANITY or Dark.Unsafe(a) then return end
    local function wanted()
        return not TheWorld.state.israining and (TheWorld.state.precipitation==nil or TheWorld.state.precipitation=="none")
            and t:GetCurrent()>=Survival.SOAK_AT-1
    end
    local book=house:held("book_rain")
    if not book then
        if (house:counts().book_rain or 0)<1 then return end
        if house:fetch("book_rain",1,wanted) then return true end
        return
    end
    if book.components.finiteuses and book.components.finiteuses:GetUses()<1 then return end
    if house:inventoryAction(book,ACTIONS.READ,wanted,"CALL_COOLING_RAIN") then
        house.rainCalled=now
        a._wickerSoak=now+30
        return true
    end
end

-- The middle of home itself may stand in a Brightshade's reach or a wall:
-- eighty seconds of "no walkable land route" to that one point (E05).
local function homeSide(house,home,cool)
    local here=house.actor:GetPosition()
    local Route,Hazard=require("wicker_long_route"),require("wicker_route_hazards")
    local best,score
    for r=0,9,3 do
        for i=0,r==0 and 0 or 11 do
            local q=Vector3(home.x+r*math.cos(i*math.pi/6),0,home.z+r*math.sin(i*math.pi/6))
            local d=here:DistSq(q)
            local bad=house.thermalMiss and house.thermalMiss[math.floor(q.x)..","..math.floor(q.z)]
            if (not score or d<score) and not (bad and GetTime()-bad<60) and (not cool or cool(q)) and Route.Walkable(q.x,q.z)
                and not Hazard.At(q.x,q.z) and Field.SafePoint(house.actor,q) then best,score=q,d end
        end
    end
    return best
end
Survival.HomeSide=homeSide
local function thermalReturn(house,home,active,near,most,cool,canReach)
    local far=home and active and house.actor:GetPosition():Dist(home)
    local side=far and far>near and far<most and homeSide(house,home,cool)
    if not side or canReach and not canReach(side) then return false end
    local act=BufferedAction(house.actor,nil,ACTIONS.WALKTO,nil,side)
    act.wickerStep,act.wickerRetreat="THERMAL_RETURN",{mode="thermal",point=act:GetActionPoint(),settled=true}
    act.validfn=function()
        if cool then return cool(side) and Field.SafePoint(house.actor,side) end
        return house.actor:GetPosition():Dist(side)>1
    end
    local function missed()
        house.thermalMiss=house.thermalMiss or {}
        house.thermalMiss[math.floor(side.x)..","..math.floor(side.z)]=GetTime()
    end
    act:AddFailAction(function() if not act.wickerCancelled then missed() end end)
    house.submit(act,missed)
    return true
end
Survival.ThermalReturn=thermalReturn
function Survival.BurningHome(house,home,active,forecast)
    local a=house.actor
    local body=a.components.temperature
    if not body.IsOverheating or (body.rate or 0)<=-.05 then return false end
    if body:IsOverheating() then return not forecast and thermalReturn(house,home,active,24,240) end
    -- Shade in a hot forest is no refuge when the actual home air is
    -- already cold. Recheck the destination if its cooler is switched off.
    if not home or not GetTemperatureAtXZ or not body.overheattemp or not TheWorld.state.issummer
        or not forecast and body:GetCurrent()<body.overheattemp-15 then return false end
    -- A cold yard is a real source. A tree on the hot side of the
    -- temperature limit is not. Price a safe walk before spending nitre.
    local field=require("wicker_field_trip")
    local function canReach(q)
        local speed=a.components.locomotor:GetRunSpeed()
        local d=field.Distance(a,a:GetPosition(),q,false)
        return d and speed>0 and d/speed+3<(body.overheattemp-body:GetCurrent())/math.max(1,body.rate or 0)
    end
    local function cool(q)
        local p=a:GetPosition()
        local s=house.context
        return not (a.components.combat and a.components.combat.target)
            and GetTemperatureAtXZ(p.x,p.z)>=body.overheattemp
            and GetTemperatureAtXZ(q.x,q.z)<math.min(body:GetCurrent(),body.overheattemp-25)
            and not (forecast and (not TheWorld.state.isday or field.HoundWarning()
                or s and (s.raid or s.danger or s.retreat or s.hounds)))
    end
    return cool(home) and thermalReturn(house,home,active,12,60,cool,forecast and canReach)
end
-- With 80 rocks and 79 stone fruit in a full pack she could not take two
-- logs from the chest, and stood at 122 health until the cold had it all
-- (E05). Nobody tidies up while the danger lasts, so the rocks go down here.
function Survival.ThermalRoom(house,home,hot,wanted,check,valid)
    local inv=house.actor.components.inventory
    if not (home and wanted and wanted:IsValid()) or inv:CanAcceptCount(wanted,1)>0 then return false end
    local recipe=GetValidRecipe(hot and "coldfire" or "campfire")
    local part={}
    for _,ing in ipairs(recipe and recipe.ingredients or {}) do part[ing.type]=true end
    local worst,rank
    for _,v in pairs(inv.itemslots or {}) do
        -- No ballast, but silk and a pigskin for mending: with 77 nitre in
        -- the chest and no slot to take it, she burned from 122 to 0 (SV1).
        local c=v.components
        -- Then a pack of nothing but gear: she took the grass, had no slot
        -- for the nitre, and burned from 118 to 58 between shade and chest
        -- with 106 of it at home (SV1). The hoe, the can and the sewing kit
        -- lie by the chests for a minute.
        -- Two oars counted as weapons: with lance, armor and torches they
        -- filled every slot, and she burned from 103 to 28 with nitre at home.
        local n=not part[v.prefab] and (BALLAST[v.prefab] or c.oar and 15
            or c.stackable and not c.edible and not c.equippable and not c.healer and 20
            or not c.edible and not c.healer and not c.container and not c.weapon and not c.armor and not c.insulator and not c.fueled
            and not c.waterproofer and not c.temperature and not c.book and (not c.equippable and 30 or c.equippable.equipslot==EQUIPSLOTS.HANDS and 35)
            or c.farmtiller and 35) or nil
        if n and v~=wanted and not v.components.inventoryitem.islockedinslot and (not rank or n<rank) then worst,rank=v,n end
    end
    -- A pack of tools, armor and five separate torches left no slot
    -- for nitre or a cold stone. Keep the two longest lasting lights.
    if not worst then
        local spare,seconds=0,math.huge
        for _,v in pairs(inv.itemslots or {}) do
            local c=v.components
            if v.prefab=="torch" and not c.inventoryitem.islockedinslot and c.fueled and c.fueled.currentfuel>0 then
                spare=spare+1
                if c.fueled.currentfuel<seconds then worst,seconds=v,c.fueled.currentfuel end
            end
        end
        if spare<=math.max(2,house:reserved("torch")) then return false end
    end
    if check then return worst end
    return house:point(house.actor:GetPosition(),worst,ACTIONS.DROP,function()
        return wanted:IsValid() and worst:IsValid() and not worst.components.inventoryitem.islockedinslot
            and inv:GetItemSlot(worst) and (not valid or valid())
            and Survival.ThermalRoom(house,home,hot,wanted,true)==worst
    end,function() return not worst:IsValid() or worst.components.inventoryitem:GetGrandOwner()~=house.actor end,"DROP_BALLAST")
end

local function thermalFallback(house,hot,home,active)
    -- A lost hearth leaves no pit to refuel. If the recipe cannot yet
    -- be paid, fetch the missing ingredient from the local home stock.
    -- Leave actual placement, approval and fire safety to emergencyFire.
    local function supplies()
        local builder=house.actor.components.builder
        local recipe=home and builder and GetValidRecipe(hot and "coldfire" or "campfire")
        if not recipe or not builder:KnowsRecipe(recipe) or builder:IsBuildBuffered(recipe.name)
            or builder:HasIngredients(recipe) then return false end
        local function needed()
            return house.actor:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2
                and not require("wicker_craft_permission").Waiting(house,recipe.name)
                and active()
        end
        return packKit(house,function()
            if not needed() then return end
            local step=Knowledge.PlanPlacement(house,recipe)
            if step and step.kind=="fetch" then return step end
        end)
    end
    local function makeRoom()
        return Survival.ThermalRoom(house,home,hot,house.spaceFor)
    end
    local function sayNoFire()
        -- She stood a day beside 183 logs and froze, and nothing said why (E05).
        if GetTime()-(house.noFireSaid or -99)>10 then
            house.noFireSaid=GetTime()
            local builder,recipe=house.actor.components.builder,GetValidRecipe(hot and "coldfire" or "campfire")
            local step=recipe and Knowledge.PlanPlacement(house,recipe)
            print(string.format("[Wickerbot] NO_FIRE hot=%s home=%s paid=%s buffered=%s waiting=%s step=%s/%s",tostring(hot),tostring(home~=nil),
                tostring(recipe and builder:HasIngredients(recipe)),tostring(recipe and builder:IsBuildBuffered(recipe.name)),
                tostring(recipe and require("wicker_craft_permission").Waiting(house,recipe.name)),
                tostring(step and step.kind),tostring(step and step.prefab)))
        end
    end
    -- Walking from one shade to the next cooled nothing. She went from 60
    -- degrees to 72 and died with 103 nitre in the chest beside her (E05).
    if hot and home and active() then
        if Survival.BurningHome(house,home,active,true) or emergencyFire(house,true) then return true end
        if supplies() or makeRoom() then return true end
        sayNoFire()
    end
    if Climate.LeaveExposure(house,hot) then return true end
    if hot then
        if emergencyFire(house,true) then return true end
        -- From tree to tree she burned for 75 s, 140 from home, and got there
        -- with 4 health: at noon the shade itself is over 70 (E05). Then she
        -- stood 85 s in the rain at 90 degrees, a third wet, 66 from a chest
        -- with 108 nitre, and died there: the walk comes before the rain (SV1).
        if Survival.BurningHome(house,home,active) then return true end
        local soaked,wait,pause,sign=Survival.Soak(house)
        if soaked~=nil then return soaked,wait,pause,sign end
        local acted,why,delay,signal=getShelter(house)
        -- Shade slows further heating. Continued overheating needs active cooling.
        if acted then return true end
        local t=house.actor.components.temperature
        if why and t.rate<0 and t:GetCurrent()+t.delta<t.overheattemp-2 then return acted,why,delay,signal end
    end
    if not hot then
        local walked,why,delay,signal=furnaceWarmth(house)
        if walked~=nil then return walked,why,delay,signal end
    end
    if star(house,hot) then return true end
    if not hot and active and (supplies() or makeRoom()) then return true end
    -- A Deerclops broke the last hearth. With one log in the pack and none in
    -- the chests she stood 110 seconds and froze, a log lying 34 away and
    -- trees 29 away (E05). Fetch what the campfire still lacks by daylight.
    if not hot and home and active and Survival.FirewoodRun(house,home) then return true end
    if emergencyFire(house,hot) then return true end
    if not hot then
        local up,why,delay,signal=require("wicker_bulb_expedition").ColdReturn(house)
        if up~=nil then return up,why,delay,signal end
    end
    -- The ingredients are at home and she was 40 from it: standing there at 64
    -- degrees she burned to death, one refused errand after another (E05).
    -- Shade holds her near 70 while the home is at 96. She left it for home and
    -- came back twelve times over, and each trip took ten health (SV1).
    local body=house.actor.components.temperature
    if hot and body.sheltered and body:GetCurrent()<body.overheattemp+3 then
        return false,"staying in the shade",1,"temperature"
    end
    if thermalReturn(house,home,active,12,55) then return true end
    sayNoFire()
    return false
end

-- She died dodging a spider queen in the dark, 24 twigs in her pack and a cold
-- pit thirteen paces off: the search stopped at six (E05). With the fuel in
-- hand a pit is worth the run, before nightfall as much as after it.
local PACK_FUEL={"log","driftwood_log","twigs","charcoal","pinecone","cutgrass"}
local PIT_RUN=30
local function pitLight(house,radius,needed,saveTorch)
    local actor=house.actor
    local inv=actor.components.inventory
    local flinger=require("wicker_flingomatic")
    local fire=closest(actor,radius,function(v)
        local f=v.components.fueled
        if not (WARMTH[v.prefab] or COOLING[v.prefab]) or not nightHearth(house,v) or not f or f:GetPercent()>=.25
            or not v.components.burnable or actor._wickerDarkFuel and actor._wickerDarkFuel[v] or flinger.Suppresses(v)
            or v.components.burnable:IsBurning() and Dark.HearthRadius(v)<=0 then return false end
        for _,name in ipairs(PACK_FUEL) do
            local item=inv:FindItem(function(i) return i.prefab==name end)
            if item and f:CanAcceptFuelItem(item) then return true end
        end
        return false
    end)
    if not fire then return false end
    local function demand() return needed() and not flinger.Suppresses(fire) and fire.components.fueled:GetPercent()<.25 end
    -- A running flinger emptied both pits through a whole pack of fuel.
    -- Use the same standby and light checks as an ordinary night at home.
    if not Dark.Unsafe(actor) and useFuel(house,fire,false,saveTorch,demand,true)
        and flinger.PauseForPit(house,fire,false,true) then return true end
    return useFuel(house,fire,false,saveTorch,demand,nil,function()
        actor._wickerDarkFuel=actor._wickerDarkFuel or setmetatable({},{__mode="k"})
        actor._wickerDarkFuel[fire]=true
    end) or false
end

-- A fight that runs into the night needs its light first.
local NIGHTFALL=40
Survival.PIT_FOE=8
function Survival.FightPit(house,threat)
    local actor,state=house.actor,TheWorld.state
    -- A miner hat without a drop of fuel counted as a light. With 23 logs in
    -- hand and the cold pit at her feet she fought a moose 15 s in the dark, and
    -- Charlie struck her (SV1).
    local function carriesLight()
        local _,_,seconds=portable(actor)
        return seconds>0
    end
    -- Hounds at her heels bit 80 health off her while she went to one cold
    -- pit after the other, the spear in her pack (E05). While she can still
    -- see, what bites comes first.
    if threat and threat:IsValid() and actor:IsNear(threat,Survival.PIT_FOE)
        and (not threat:HasTag("epic") or threat.sg and threat.sg:HasStateTag("attack"))
        and not Dark.Unsafe(actor) then return false end
    if TheWorld:HasTag("cave") or not (state.isnight or state.isdusk) then return false end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local function needed()
        if TheWorld.state.isday or Dark.Moonlit(actor) or carriesLight() then return false end
        return Dark.FixedLightAt(actor,actor:GetPosition())==nil
    end
    if state.isdusk and (not clock or clock:GetTimeUntilPhase("night")>NIGHTFALL or Dark.BrightNightForecast()) or not needed() then return false end
    -- A duel keeps taking her outside the fire's glow. Make the torch
    -- during a lull while she can still see, before burning its ingredients.
    local torch=state.isdusk and threat and threat:IsValid() and GetValidRecipe("torch")
    local mobile=torch and actor.components.builder and actor.components.builder:HasIngredients(torch)
        and require("wicker_combat_movement").NightFoe(actor,threat) and not Dark.Unsafe(actor)
    if mobile then
        -- About 31 frames standing still to craft, then room for a dodge.
        if not require("wicker_combat_group").CanPause(actor,47*FRAMES) then return false end
        if Knowledge.Craft(house,"torch",true,needed) then return true end
    end
    -- Once on the way, a step into some other fire's glow does not call it off.
    return pitLight(house,PIT_RUN,function()
        return not TheWorld.state.isday and not Dark.Moonlit(actor) and not carriesLight()
    end,mobile)
end

Survival.TORCH_FIRST=1
Survival.DARK_WALK=4
local function lighting(house)
    local actor=house.actor
    if require("wicker_equipped_light").Settling(actor) then
        return false,"waiting for the equipped lamp to illuminate the player",.6,"lamp_waking"
    end
    local grue=actor.components.grue
    local time=grue and grue.nextHitTime or 5
    local speed=actor.components.locomotor:GetRunSpeed()
    local function wear(seconds)
        local lamps=actor.components.inventory:FindItems(function(i) return seconds(i)>0 end)
        table.sort(lamps,function(a,b)
            local sa,sb=seconds(a),seconds(b)
            if sa~=sb then return sa>sb end
            return a.GUID<b.GUID
        end)
        for _,item in ipairs(lamps) do
            local eq=item.components.equippable
            local worn=eq and eq.equipslot and actor.components.inventory.equipslots[eq.equipslot]
            if spareLamp(actor,item) and not (worn and worn.prefab==item.prefab
                and require("wicker_equipped_light").Active(actor,worn)) and equip(house,item) then
                actor._wickerDarkLampAt=GetTime()
                return true
            end
        end
    end
    local function needed() return Dark.Unsafe(actor) and not require("wicker_equipped_light").Active(actor) end
    -- Overheated beside the only light: carry one away instead of going back.
    local body=actor.components.temperature
    local burning=body and body.overheattemp and body:GetCurrent()>=body.overheattemp-5
    if burning and (wear(lightSeconds) or Knowledge.Craft(house,"torch",true,needed)) then return true end
    -- She walked 3.5 s to a pit that went out on the way, twigs and grass in
    -- her pack all along: 5.5 s dark (E05). With a torch to be made, only the
    -- nearest light is worth walking to first.
    -- With no hit due for nine seconds she ran 42 to a far light, seven of them
    -- in the dark, a torch in the pack and grass for the pit beside her (SV1).
    local reach=math.max(0,math.min(time-.5,Survival.DARK_WALK)*speed)
    local torch=GetValidRecipe and GetValidRecipe("torch")
    if #actor.components.inventory:FindItems(function(i) return lightSeconds(i)>0 and spareLamp(actor,i) end)>0
        or torch and actor.components.builder and actor.components.builder:HasIngredients(torch) then reach=math.min(reach,Survival.TORCH_FIRST*speed) end
    if wear(lastingSeconds) then return true end
    local function couldLight(v)
        return (WARMTH[v.prefab] or COOLING[v.prefab]) and nightHearth(house,v)
            and not (actor._wickerDarkFuel and actor._wickerDarkFuel[v])
            and v.components.fueled and v.components.fueled:GetPercent()<.25
            and v.components.burnable and (not v.components.burnable:IsBurning() or Dark.HearthRadius(v)>0)
    end
    local fire=closest(actor,6,couldLight)
    local function relight() return Dark.Unsafe(actor) and couldLight(fire) end
    -- A fire at hand plus usable fuel beats a distant glow that may
    -- disappear before arrival. A verified refuge keeps its full range.
    local ready=fire and actor:GetPosition():DistSq(fire:GetPosition())<=3.5^2 and useFuel(house,fire,false,false,relight,true)
    if Dark.WalkToLight(house,reach,ready and Survival.TORCH_FIRST*speed)
        or refuelLamp(house,nil,false) or Dark.NearbyLamp(house,lastingSeconds,false,nil,needed) then return true end
    if fire and useFuel(house,fire,false,false,relight,nil,function()
        actor._wickerDarkFuel=actor._wickerDarkFuel or setmetatable({},{__mode="k"})
        actor._wickerDarkFuel[fire]=true
    end) then return true end
    -- A torch from the pack takes a second and rarely fails. The star staff
    -- needs nearly two and can be refused, with the Grue due in five.
    -- The game lights a new torch only in an empty hand: with a pickaxe in it
    -- she made three, one after another, and stood 6 s in the dark (E05).
    if wear(lightSeconds) or Knowledge.Craft(house,"torch",true,needed) then return true end
    if star(house,false) or star(house,true) then return true end
    if pitLight(house,PIT_RUN,needed) then return true end
    -- Summer preparation buffers an endothermic fire. It also gives native
    -- light, including in a crowded camp where an ordinary fire could spread.
    local builder=actor.components.builder
    local cool=builder and builder.IsBuildBuffered and builder:IsBuildBuffered("coldfire") and actor.components.temperature:GetCurrent()>12
    if cool and emergencyFire(house,true) or emergencyFire(house,false) then return true end
    if wear(lightSeconds) or Dark.NearbyLamp(house,lightSeconds,false,nil,needed) then return true end
    local radius=math.max(4,math.min(20,(time-2)*speed))
    if Forage.TorchMaterial(house,radius,false) then return true end
    if Dark.WalkToLight(house) or Dark.LastRun(house) then return true end
    return false,"in darkness; awaiting a reachable light, usable lamp, fuel or torch ingredients",1,"dark_light"
end

function Survival.HoldsLight(actor)
    for _,item in pairs(actor.components.inventory.equipslots or {}) do
        if LIGHTS[item.prefab] and lightSeconds(item)>0 then return item end
    end
end

function Survival.BaseEmergency(house, reason, threat, home)
    local actor = house.actor
    if reason == "ghost" then return Ghost.Work(house) end
    if reason=="boss_transition" then
        -- Runtime.Update owns timeout, cancellation and successor binding.
        return false,"waiting for the next boss phase",.2,"combat_cooldown"
    end
    if reason=="fire" then
        local calm,calmWhy,calmDelay,calmSignal=require("wicker_combat_response").Fire(house)
        if calm or calmSignal then return calm,calmWhy,calmDelay,calmSignal end
        local moved,why,delay,signal,blocked=Retreat.FireEscape(house,home)
        if moved then return true end
        if TheWorld.state.isnight and blocked and Dark.RequiresLight(actor) then
            -- With one torch in hand the other was the spare: she changed them
            -- over 178 times in six seconds, in the flames, until she died (SV1).
            local lamp=Survival.HoldsLight(actor)
            local light=not lamp and portable(actor,true)
            if light and equip(house,light) then return true end
            moved,why,delay,signal,blocked=Retreat.FireEscape(house,home,true)
            if moved then return true end
        end
        if blocked and Retreat.FlameBreak(house,home) then return true end
        return false,why,delay,signal
    end
    if reason=="debris" then return Retreat.Debris(house) end
    if reason=="lureplant" then return require("wicker_combat_lureplant").Work(house,threat) end
    if reason=="brightshade" then
        local acted,why,delay,signal=require("wicker_combat_brightshade").Work(house,threat)
        if acted or signal then return acted,why,delay,signal end
        local fled,no,after,kind=Retreat.Escape(house,threat,home)
        if fled then return true end
        local hit,wait,pause,cue=require("wicker_combat_brightshade").Cornered(house)
        if hit or cue then return hit,wait,pause,cue end
        return false,no,after,kind
    end
    if reason=="lunar_hail" then return Combat.DrawFlock(house,threat,furnaceWarmth) end
    if reason=="mutant_bird" or reason=="guard_flock" then return Combat.ClearBird(house,threat) end
    if reason=="pest" then return require("wicker_pest").Work(house,threat) end
    if reason == "pursuit" then
        if (TheWorld.state.isnight or TheWorld.state.isdusk and (not threat or not actor:IsNear(threat,12))) and Survival.RaidLight(house) then return true end
        if Survival.FightPit(house,threat) then return true end
        -- Fight or leave: decided by the combat layer (wicker_combat_response).
        return require("wicker_combat_response").Pursuit(house,threat,home,lighting)
    end
    if reason == "dark" then
        if TheWorld.state.israining then
            local kind,item=Rain.Plan(house,nil,LIGHTS,portable)
            if kind=="equip" and LIGHTS[item.prefab] and Rain.Work(house,kind,item,LIGHTS) then return true end
        end
        return lighting(house)
    end
    local warm = reason == "cold"
    if Climate.ShedInsulation(house,not warm) then return true end
    -- In the rain that is to cool her the umbrella went up and down every
    -- second, 38 health long (E05).
    local soaking=not warm and actor._wickerSoak and GetTime()<actor._wickerSoak
    if not soaking and clothing(house, warm and SEASONS.WINTER or SEASONS.SUMMER) then return true end
    local function exposed()
        local t=actor.components.temperature
        return warm and t:IsFreezing() or not warm and Climate.Hot(actor)
    end
    local moved,resting=Climate.SeekSource(house,home,reason,exposed,useFuel)
    if moved then return true end
    if resting then return false,warm and "warming by the heat source" or "cooling beside a cold source",1,"temperature" end
    return thermalFallback(house,not warm,home,exposed)
end

function Survival.ObserveForage(house,s)
    local _,seconds=portable(house.actor)
    return Forage.Observe(house,s,seconds>12)
end

Survival.Forage=Forage.Work

local function lightNeed(house,home,checkDeparture)
    local actor=house.actor
    local state=TheWorld.state
    local untilDark,left=Survival.NightWindow()
    if left==0 then return false end
    if Dark.Moonlit(actor) or state.isday and untilDark>math.min(90,TUNING.TOTAL_DAY_TIME*.2) then return false end
    local covered=state.isnight and Dark.NightCover(actor)
    if covered and not checkDeparture then return false end
    local _,_,supply=portable(actor)
    local trip=home and actor:GetPosition():Dist(home)/math.max(1,actor.components.locomotor:GetRunSpeed()) or left
    local shelterLight,here=0,0
    if home then
        for _,v in ipairs(house.nearby or {}) do
            local f=v:IsValid() and v.components.fueled
            local radius=f and (WARMTH[v.prefab] or COOLING[v.prefab]) and v:GetPosition():DistSq(home)<=18^2
                and activeFire(v) and Dark.HearthRadius(v)
            if radius and radius>0 then
                local seconds=f.currentfuel/math.max(.01,f.rate*f.rate_modifiers:Get())
                shelterLight=math.max(shelterLight,seconds-math.max(untilDark,trip))
                if actor:GetPosition():DistSq(v:GetPosition())<=radius^2 then
                    here=math.max(here,seconds-untilDark)
                end
            end
        end
    end
    local back=math.max(12,math.min(left+4,trip+18))
    local goal=math.max(back,left+4-shelterLight)
    -- A pit and a torch only last their combined time if used in sequence.
    -- Do not spend both on another errand after the last safe return.
    local stay=covered or here>0 and supply+here>=left+4 and Survival.NightReturnDue(actor,home,nil,untilDark)
    return not covered and supply<goal,supply,goal,stay and supply<left+4,back
end

function Survival.NightBudget(house,home)
    if home and (TheWorld.state.season or TheWorld.state.issummer or TheWorld.state.isspring)
        and not TheWorld:HasTag("cave") then return lightNeed(house,home,true) end
end

function Survival.NeedsNightSupplies(house,home)
    return (Survival.NightBudget(house,home))
end

local function neededFire(house,home)
    if not TheWorld.state.isnight then return end
    local actor=house.actor
    local cool=TheWorld.state.issummer and actor.components.temperature:GetCurrent()>35
    local function kind(v)
        return (cool and (v.prefab=="coldfire" or v.prefab=="coldfirepit")
            or not cool and (v.prefab=="campfire" or v.prefab=="firepit"))
            and (not home or v:GetPosition():DistSq(home)<=18^2)
    end
    -- One burning pit is enough for one night: tend the nearest.
    local lit=closest(actor,26,function(v) return kind(v) and activeFire(v) end)
    if lit then return nightFireDemand(house,lit) and lit or nil end
    return closest(actor,26,function(v) return kind(v) and nightFireDemand(house,v) end)
end

function Survival.NightFireLow(house,home) return neededFire(house,home)~=nil end

-- Ahead of every errand. As the last reason on the list it stood behind a
-- miner hat with no fuel to be had: that failed all night long, and the pit
-- went out seven steps from her with charcoal in the pack (E05).
function Survival.NightFireReason(house,home)
    if Survival.ShadowHand(house) then return "a shadow hand reaches for the fire" end
    if neededFire(house,home) then return "campfire fuel will run out" end
    if Survival.DimPost(house) then return "the light here is too dim for her mind" end
end

-- Rain cover is worth less than a light. Away from home with night near,
-- nothing lasting in the pack and no lit refuge, a tree held her in the rain
-- until Charlie came, 90 units from a full store. Walk home instead.
function Survival.LightBeforeRain(house,home)
    return home and house.actor:GetPosition():DistSq(home)>144
        and Survival.NeedsNightSupplies(house,home) and not refuge(house,home) or false
end

local function rainPlan(house,home,needsLight)
    local kind,item=Rain.Plan(house,home,LIGHTS,portable)
    if (kind=="hold" or kind=="shelter") and Survival.LightBeforeRain(house,home) then return end
    if kind~="shelter" then return kind,item end
    -- The canopy must also satisfy a competing refuge goal. Otherwise
    -- each successful arrival cancels the previous walk and burns the lamp.
    local minimum
    if (needsLight or Survival.HoldNightLight(house.actor)) and refuge(house,home) then
        local dusk,night=Survival.NightWindow(house.actor)
        minimum=dusk+night
    -- A dark canopy sends her straight back to the light. She went to and
    -- fro between the two until the last glow was gone.
    elseif not Dark.AmbientLit(house.actor) and Dark.WornLightSeconds(house.actor)<=5 then
        minimum=0
    end
    local tree,near=shelterSpot(house,minimum)
    if tree then return kind,{tree=tree,near=near,minimum=minimum} end
end

local coversToPack={umbrella=4,eyebrellahat=5,grass_umbrella=6}

-- Any other worn hat or garment stays on only while it does something now:
-- goggles in a storm, warmth in winter, cooling or rain cover while needed,
-- general armor, or a sanity bonus while her sanity is low. Otherwise it
-- goes back into the pack (tidying takes it home), so she does not walk
-- around in whatever she last picked up.
local function servesNow(house,item)
    local actor=house.actor
    local c=item.components
    if c.equippable.dapperness and c.equippable.dapperness>0 and Sanity.Calms(house,item) then return true end
    if c.insulator and require("wicker_wetcold").KeepWarm(actor,item) then return true end
    if Climate.UnneededWinterHat(actor,item) and not c.armor and not Rain.NeedsWornCover(actor,item) then return false end
    -- Something she put on herself stays on for two minutes, so a passing
    -- forecast does not take it off and put it back on again.
    if item._wickerEquippedAt and GetTime()-item._wickerEquippedAt<120 then return true end
    if item:HasTag("goggles") and require("wicker_season_gear").InStorm(actor) then return true end
    local ins=c.insulator
    if ins then
        local amount,season=ins:GetInsulation()
        local s=TheWorld.state
        local t=actor.components.temperature
        if amount and amount>0 then
            -- The climate forecast that put it on keeps it on.
            local risk=Climate.Local(house)
            if risk and (risk.direction=="cold")==(season==SEASONS.WINTER) then return true end
            -- Warm clothes stay on through the season change and on any cold day.
            if season==SEASONS.WINTER and (require("wicker_season_gear").Phase() or (s.temperature or 30)<15
                or t and t:GetCurrent()<20) then return true end
            if season==SEASONS.SUMMER and (Climate.NeedsCover(house,item) or Rain.NeedsWornCover(actor,item)) then return true end
        end
    end
    if c.waterproofer and (c.waterproofer:GetEffectiveness() or 0)>0 and Rain.NeedsWornCover(actor,item) then return true end
    -- Keep warmth, rain cover and the equip cooldown above. A wet
    -- garment that drains sanity can go in the pack between fights.
    if Sanity.CanStowDraining(house,item) then return false end
    if c.armor and not c.armor.tags then return true end
    local dapper=c.equippable.dapperness or 0
    if dapper>0 and actor.components.sanity and actor.components.sanity:GetPercent()<.95 then return true end
    return false
end

local function idleGarment(house,item)
    local c=item.components
    local eq=c.equippable
    if not eq then return false end
    -- Picking up a night sword puts it in her empty hand, where it cost her
    -- 140 sanity over a quiet day. Armed for a fight, it stays out.
    -- Being wet drains too: a wet hoe went in and out of her hand 734 times
    -- while the beds waited (E05). Only what drains when dry is put away.
    if c.weapon and eq.equipslot==EQUIPSLOTS.HANDS and not c.tool and not Gear.Is(item) then
        if (eq.dapperness or -1)>=0 then return false end
        return Sanity.CanStowDraining(house,item)
    end
    if c.container or c.tool or c.weapon or c.fueled and Dark.Portable[item.prefab] then return false end
    if eq.equipslot~=EQUIPSLOTS.HEAD and eq.equipslot~=EQUIPSLOTS.BODY then return false end
    if Gear.Is(item) or coversToPack[item.prefab] then return false end
    if require("wicker_amulet").Is(item) or item:HasTag("backpack") then return false end
    return not servesNow(house,item)
end

local function expeditionLight(actor)
    local travel=TheWorld.components.wicker_shard_travel
    local trip=travel and travel.trip
    if not trip or trip.kind~="bulbs" then return false end
    -- A lit patch under a shaft says nothing about the next survey or
    -- return step. Respect the expedition's light requirement until exit.
    if TheWorld:HasTag("cave") then return true end
    local descent=trip.phase=="outbound" and not trip.stop and trip.atDescent
    return descent and actor:GetPosition():DistSq(Vector3(descent.x,0,descent.z))<=8^2
end

local function gearToPack(house)
    local actor=house.actor
    local inv=actor.components.inventory
    local best,rank
    local keepLight=expeditionLight(actor)
    for _,item in pairs(inv.equipslots) do
        local wornOut=require("wicker_worn_out").Is(item)
        local priority=wornOut and 0 or Gear.PackRank(item) or coversToPack[item.prefab] or idleGarment(house,item) and 7
        if priority and (not rank or priority<rank) and house:available(item) then
            local ii,eq=item.components.inventoryitem,item.components.equippable
            -- Light gear comes off only through the shared light judgement:
            -- reliable outside light (never her own gear or a moving light),
            -- no dark walk under way, and not needed for IDLE seconds running.
            local idle=Gear.Is(item) and not keepLight and LightControl.Idle(actor,item)
                    and not (item.prefab=="alterguardianhat" and Sanity.Calms(house,item))
                or coversToPack[item.prefab] and not Rain.NeedsWornCover(actor,item) and not Climate.NeedsCover(house,item)
                or priority==7 or wornOut
            if idle and ii.cangoincontainer and not ii.islockedinslot and not eq.preventunequipping
                and not GetGameModeProperty("non_item_equips") then
                if inv:CanAcceptCount(item,1)>0 then
                    best,rank=item,priority
                elseif house.needRoom then
                    house:needRoom(item)
                end
            end
        end
    end
    return best
end

-- A worn lantern or miner hat that daylight or a lasting fire makes idle.
function Survival.IdleLamp(house)
    local gear=gearToPack(house)
    if gear and (Gear.PackRank(gear) or 0)>=2 then return gear end
end

function Survival.DayTorch(h)
    if TheWorld.state.isnight or TheWorld:HasTag("cave") then return end
    local actor=h.actor
    local item=actor.components.inventory.equipslots[EQUIPSLOTS.HANDS]
    if not item or Gear.PackRank(item)~=1 or Survival.NightWindow()<=20 then return end
    if gearToPack(h)==item then return item end
    if h.spaceFor==item and not expeditionLight(actor) and TheWorld.state.isday and Dark.Daylight(actor,Survival.NightWindow)
        and h:available(item) and actor.components.inventory:CanAcceptCount(item,1)==0 then
        local cane=require("wicker_walking_cane").Carried(h)
        if cane then return item,cane end
    end
end

function Survival.StowDayTorch(h,label)
    local torch,cane=Survival.DayTorch(h)
    if not torch then return false end
    return h:inventoryAction(cane or torch,cane and ACTIONS.EQUIP or ACTIONS.UNEQUIP,function()
        local current,swap=Survival.DayTorch(h)
        return current==torch and swap==cane
    end,label or "STOW_DAY_TORCH")
end

-- A lantern or miner hat already at home beats crafting torches: refill it
-- instead of burning a torch to nothing. Look in her pack, the home
-- containers, then the ground inside the home radius.
-- Light that lasts: refillable gear, or gear that needs no fuel at all.
function Survival.HomeLamp(h,home)
    local choice=Recovery.Lamp(h,home)
    if choice and choice.kind~="held" then return choice end
end

function Survival.HomeLampDue(h,home,rows)
    if rows then Recovery.Lamp(h,home,rows) end
    return Survival.HomeLamp(h,home)
end

function Survival.TakeHomeLamp(h,home,chosen)
    local p=chosen or Survival.HomeLampDue(h,home)
    if not p then return false end
    local function needed()
        local rows={}
        Recovery.Lamp(h,home,rows)
        for _,v in ipairs(rows) do if v.item==p.item and v.kind==p.kind then return true end end
        return false
    end
    if p.kind=="pickup" then return Recovery.Take(h,p.item,needed,"PICK_UP_HOME_LAMP") end
    local _,n=h.actor.components.inventory:Has(p.item.prefab,1)
    return h:fetch(p.item.prefab,n+1,needed,function(v) return v==p.item end)
end

local function stockWindow(h,home)
    if not home or not TheWorld.state.season or TheWorld.state.isnight or TheWorld:HasTag("cave")
        or h.actor:GetPosition():DistSq(home)>30^2 or h.actor.components.hunger:GetPercent()<.1 then return end
    local dark,night=Survival.NightWindow()
    if dark>=20 then return night end
end

local function shortageToPack(h,counts,name,goal)
    local wanted=math.min(goal,(counts[name] or 0)-h:reserved(name))
    if wanted>0 and not h.actor.components.inventory:Has(name,wanted) then return name,wanted end
end

-- A lit hearth covers the house, not the field where a raid is intercepted.
function Survival.CampStock(h,home)
    if not TheWorld.state.iswinter or not stockWindow(h,home) then return end
    return shortageToPack(h,h:counts(),"cutgrass",Survival.WinterCampGrass(h.actor))
end

function Survival.TorchStock(h,home)
    local night=stockWindow(h,home)
    if not night or night<=0 then return end
    local recipe=GetValidRecipe("torch")
    if not recipe or not h.actor.components.builder:KnowsRecipe(recipe) then return end
    local _,_,seconds=portable(h.actor)
    if scorching(h) and GetTime()>=(h.scorchLog or 0) then
        h.scorchLog=GetTime()+60
        local counts=h:counts()
        print(string.format("[Wickerbot] SCORCH night=%.0f light=%.0f lamp=%s refuel=%s grass=%s/%s twigs=%s/%s room=%s",night,seconds,
            tostring(Recovery.Lamp(h,home)~=nil),tostring((refuelLamp(h,home,true))),tostring(counts.cutgrass),tostring(h:reserved("cutgrass")),
            tostring(counts.twigs),tostring(h:reserved("twigs")),tostring(h:canReceive("cutgrass"))))
    end
    -- In winter the hearth is not enough: Deerclops drew her 130 from it at
    -- dusk, and without two twigs she stood in the dark until she froze (E05).
    -- And a fallen giant's corpse has to be lit before it rises.
    if (Budget.CoversNight(seconds,night) or Recovery.Lamp(h,home) or not TheWorld.state.iswinter and not scorching(h) and refuge(h,home)
        or refuelLamp(h,home,true)) and (not require("wicker_corpse_fire").Kit() or h:held("torch")) then return end
    local counts=h:counts()
    local kits=math.max(1,Budget.TorchKits(seconds,night))
    for _,ing in ipairs(recipe.ingredients) do
        local goal=kits*torchAmount(h.actor,ing.type)
        if ing.type=="cutgrass" then goal=goal+Survival.WinterCampGrass(h.actor) end
        local name,n=shortageToPack(h,counts,ing.type,goal)
        if name then return name,n end
    end
end

function Survival.BaseReason(house,home)
    local actor=house.actor
    if Survival.NeedsNightSupplies(house,home) then return "insufficient light for the return trip",true end
    local fire=Survival.NightFireReason(house,home)
    if fire then return fire,true end
    local upcoming=Climate.Local(house)
    if upcoming then return upcoming.reason,true,upcoming.direction=="hot" and "cooling" or nil end
    if rainPlan(house,home) then return "rain exposure",true end
    local gear=gearToPack(house)
    if gear then
        return Gear.Is(gear) and "save "..gear.prefab.." fuel for nightfall"
            or require("wicker_worn_out").Is(gear) and "take off worn-out "..gear.prefab
            or coversToPack[gear.prefab] and "pack unused rain gear" or "take off "..gear.prefab.." she does not need now",nil,"stow"
    end
    local fuel=refuelLamp(house,home,true)
    if fuel then return fuel end
    if lightNeed(house,home) then return "insufficient light for the return trip" end
end

function Survival.HoldShelter(actor)
    return Rain.HoldShelter(actor) or Rain.HoldAtLight(actor)
end

-- A torch with three seconds left passed for a light. She made no other with
-- the grass and twigs in her pack, left the lamp she stood by for home, and a
-- hound met her in the dark (SV1).
Survival.SPENT_LIGHT=12
function Survival.HoldNightLight(actor)
    if not TheWorld.state.isnight or not actor:IsInLight() or Dark.AmbientLit(actor) then return false end
    local _,_,supply=portable(actor)
    if supply>=Survival.SPENT_LIGHT or actor.components.playervision and actor.components.playervision:HasNightVision() then return false end
    -- At the start of stock night the daylight fades over several seconds.
    -- Spend that time gathering torch supplies unless a lasting source
    -- actually covers this position. A hostile creature nearby does not make
    -- that light worse than the dark: an actual attack is survival work,
    -- which this hold never restricts.
    if Dark.AtRainRefuge(actor) or Dark.FixedLightAt(actor,actor:GetPosition())~=nil then return true end
    Survival.NightHoldProbe(actor,supply)
    return false
end

-- Dusk or night, no portable light, standing in a lasting fixed light, and
-- home has none: the routine walk home would end in the dark (summer trial
-- 2026-12-17, an endothermic fire 45 units from an unlit camp).
function Survival.KeepDuskLight(actor,home)
    local state=TheWorld.state
    if not (state.isdusk or state.isnight) or not home then return false end
    local _,_,supply=portable(actor)
    if supply>=Survival.SPENT_LIGHT or actor.components.playervision and actor.components.playervision:HasNightVision() then return false end
    if not Dark.FixedLightAt(actor,actor:GetPosition()) then return false end
    return Dark.FixedLightAt(actor,home)==nil
end

-- Diagnostic: at night, lit, without a portable light, and still not holding.
-- One line every 10 s with each nearby fire's native state.
function Survival.NightHoldProbe(actor,supply)
    local t=GetTime and GetTime() or 0
    if actor._wickerHoldProbe and t<actor._wickerHoldProbe then return end
    actor._wickerHoldProbe=t+10
    local p=actor:GetPosition()
    local rows={}
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,24,nil,{"INLIMBO"},{"campfire","structure","daylight"})) do
        local c=v.components
        if c.burnable or (v.Light and v.Light:IsEnabled()) then
            local f=c.fueled
            rows[#rows+1]=string.format("%s:d=%.1f:burn=%s:cons=%s:fuel=%s:r=%s",v.prefab,math.sqrt(p:DistSq(v:GetPosition())),
                tostring(c.burnable and c.burnable:IsBurning()),tostring(f and f.consuming),tostring(f and math.floor(f.currentfuel)),
                tostring(Dark.HearthRadius and Dark.HearthRadius(v)))
        end
    end
    print(string.format("[Wickerbot] NIGHT_HOLD no supply=%.0f safe=%s light=%.2f fires=%s",supply or -1,
        tostring(require("wicker_field_safety").SafePoint(actor,p)),TheSim:GetLightAtPoint(p.x,0,p.z),table.concat(rows," ")))
end

local function restBetweenNights(h)
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    if owner and owner.playerOrder and owner.playerOrder.boxReturning then
        return require("wicker_command_terrarium").Rest(h,owner)
    end
end

function Survival.PrepareClimate(house,home,risk)
    if restBetweenNights(house) then return true end
    return Climate.Work(house,home,risk,useFuel,thermalFallback,require("wicker_summer"))
end

-- Collect live opportunities only. A rejected method is removed and the
-- remaining alternatives are searched again before another native action.
-- Seconds before dark at which a torch is made at home when no fire will last.
Survival.LAST_TORCH=45

-- Packing fuel can start well before the last safe walk. Inside the
-- stock area, walking to a lamp or the centre does not replenish it.
-- Leave the same approach and ignition margin as CampNightFire.
function Survival.NightReturnDue(actor,home,shelter,daylight)
    if not daylight or not home or not actor:IsInLight() then return true end
    local distance=actor:GetPosition():Dist(home)
    local range=require("wicker_home_range")
    -- A field can straddle the storage boundary. RainRefuge has already
    -- checked the approach and the source's lifetime through dawn.
    if distance>range.StorageRadius and not (distance<=range.FieldRadius and shelter and shelter.source
        and shelter.point and shelter.distance<=range.StorageRadius) then return true end
    local travel=(shelter and shelter.distance or distance)/math.max(.1,actor.components.locomotor:GetRunSpeed())
    return daylight<=travel+18
end

function Survival.PrepareOptions(h,home,requiredLight,requiredClimate,rows)
    local a=h.actor
    local needs=requiredLight or lightNeed(h,home)
    local function shortage()
        if type(requiredLight)=="number" then
            local _,_,seconds=portable(a)
            if seconds<requiredLight then return true end
        elseif requiredLight and not portable(a) then return true end
        return lightNeed(h,home)
    end
    local function add(id,verb,name,entity,penalty,run)
        rows[#rows+1]={kind=id,verb=verb,name=name,entity=entity,penalty=penalty,run=run,
            reason="verify "..id.." after actual action"}
    end
    local upcoming=Climate.Local(h) or requiredClimate
    if upcoming and not Survival.NeedsNightSupplies(h,home) and not (Dark.RequiresLight(a) and needs) then
        add("climate","OBSERVE",upcoming.direction or "climate",nil,0,function()
            return Survival.PrepareClimate(h,home,upcoming)
        end)
    end
    local rain,item=rainPlan(h,home,needs)
    if rain and not (needs and Dark.RequiresLight(a) and not portable(a) and (rain=="equip" or rain=="fetch")) then
        local verbs={equip="EQUIP",fetch="FETCH",pickup="PICKUP",craft="BUILD",refuge="WALKTO",
            hold="WAIT",hold_light="WAIT",shelter="WALKTO"}
        add("rain_"..rain,verbs[rain] or "OBSERVE",type(item)=="table" and item.prefab or
            type(item)=="string" and item or "shelter",nil,rain=="hold" and 16 or 1,function()
            if rain=="shelter" then return getShelter(h,item) end
            return Rain.Work(h,rain,item,LIGHTS)
        end)
        if rain=="hold_light" and item.seconds<select(2,Survival.NightWindow())+5 then
            local fire=item.source
            if fire.components.fueled and fire.components.fueled:GetPercent()<.4 then
                add("refuge_fuel","ADDFUEL",fire.prefab,fire,0,function()
                    return useFuel(h,fire,false,false,function() return nightFireDemand(h,fire) end)
                end)
            end
        end
    end
    local hand=Survival.ShadowHand(h)
    if hand then return add("shadow_hand","WALKTO","shadowhand",hand,0,function() return chaseHand(h,hand) end) end
    local post=Survival.DimPost(h)
    if post then add("brighter","WALKTO",post.prefab,post,2,function() return standBy(h,post) end) end
    local gear=gearToPack(h)
    if gear then add("gear","UNEQUIP",gear.prefab,nil,7,function()
        return h:inventoryAction(gear,ACTIONS.UNEQUIP,function() return gearToPack(h)==gear end,"STOW_UNUSED_GEAR")
    end) end
    if refuelLamp(h,home,true) then add("refill","ADDFUEL","lamp",nil,4,function() return refuelLamp(h,home,false) end) end
    if needs and shortage() then
        local daylight=not TheWorld:HasTag("cave") and not TheWorld.state.isnight and Survival.NightWindow() or nil
        local radius=daylight and 80 or nil
        Dark.NearbyLamp(h,lastingSeconds,true,radius,shortage,daylight,function(v,site,verb)
            add("light_"..v.GUID,verb,v.prefab,site,0,function()
                return Dark.NearbyLamp(h,lastingSeconds,true,radius,shortage,daylight,nil,v)
            end)
        end)
        if home then
            h:eachStock(function(v,held)
                local ii=v.components.inventoryitem
                if not held and ii and ii.owner and lastingSeconds(v)>12 and
                    (h:counts()[v.prefab] or 0)>h:reserved(v.prefab) and Dark.WorkAccess(a,ii.owner) then
                    add("stock_light_"..v.GUID,"FETCH",v.prefab,ii.owner,1,function()
                        local _,n=a.components.inventory:Has(v.prefab,1)
                        return h:fetch(v.prefab,n+1,shortage,function(x) return x==v end)
                    end)
                end
            end)
        end
        local shelter=refuge(h,home)
        local recall=requiredLight or Survival.NightReturnDue(a,home,shelter,daylight)
        if not shelter and home and daylight and daylight<math.huge and TheWorld.state.isdusk then
            -- A warning can interrupt ordinary night preparation. Count
            -- only fuel left after paying for a deployable outdoor fire.
            local name=TheWorld.state.issummer and "coldfire" or "campfire"
            local recipe=GetValidRecipe(name)
            local builder=a.components.builder
            local function canPack()
                if not TheWorld.state.isdusk or not shortage() or not recipe or not builder:KnowsRecipe(recipe)
                    or not (builder:IsBuildBuffered(name) or builder:HasIngredients(recipe)) then return false end
                local range=require("wicker_home_range").StorageRadius
                local dist=a:GetPosition():Dist(home)
                return dist<=range and Survival.NightWindow()>(dist+2*range)/a.components.locomotor:GetRunSpeed()+2
            end
            if canPack() then
                local function load(permit)
                    local remaining,night=Survival.NightWindow()
                    return Fuel.FieldLoad(h,recipe,night+math.min(remaining,TUNING.SEG_TIME),permit,remaining+night)
                end
                local _,_,item=load()
                if item then
                    add("field_fuel","FETCH",item,nil,4,function()
                        local _,acted=load(canPack)
                        return acted
                    end)
                end
            end
        end
        if shelter and recall and not shelter.here then
            add("refuge","WALKTO",shelter.source.prefab,shelter.source,0,function()
                return Dark.WorkRainRefuge(h,shelter,"REACH_NIGHT_LIGHT")
            end)
        elseif shelter and recall or Survival.HoldNightLight(a) then
            local near=closest(a,3.5,function(v) return (WARMTH[v.prefab] or COOLING[v.prefab])
                and v.components.fueled and v.components.fueled:GetPercent()<.25 end)
            if near then add("warmth","ADDFUEL",near.prefab,near,1,function()
                return useFuel(h,near,false,false,function() return nightFireDemand(h,near) end)
            end) end
            add("safe_light","WAIT","refuge",nil,15,function() return false,"sheltering in light",2,"dark_light" end)
        elseif not shelter then
            -- At home as well. The fire was low, the lamp empty and her last
            -- grass had gone on the hearth: night fell with 150 grass and 198
            -- twigs in the chests, and she was in the dark for 5.7 s (SV1).
            local function bare() return (select(3,portable(a)) or 0)<Survival.SPENT_LIGHT end
            if bare() and (not home or Survival.NightWindow()<=Survival.LAST_TORCH or require("wicker_raid").Expected()) and Knowledge.Plan(h,"torch") then
                add("torch","BUILD","torch",nil,3,function()
                    return Knowledge.Craft(h,"torch",false,function() return shortage() and bare() end)
                end)
            end
        end
        if shelter or Survival.HoldNightLight(a) then
        elseif not home then
            local material=Forage.LocalTorchMaterial(h,daylight~=nil)
            if material then add("forage",material.kind=="pickup" and "PICKUP" or "PICK","torch_material",
                material.entity,6,function() return Forage.Work(h,nil,material) end) end
            add("torch_supplies","FETCH","torch_material",nil,10,function()
                return Forage.TorchMaterial(h,TheWorld.state.isnight and 15 or 44,false)
            end)
        elseif recall and a:GetPosition():DistSq(home)>144 then
            add("home","WALKTO","hearth",nil,18,function() return h:homeward(home) end)
        end
    end
    if not (needs or requiredClimate or upcoming or rain) then
        local step,run=require("wicker_raid_response").Provision(h,home)
        if step then
            local pickup=step.kind=="pickup"
            local source=pickup and step.item or step.item and step.item.components.inventoryitem.owner
            add("raid_gear",pickup and "PICKUP" or step.kind=="fetch" and "FETCH" or "BUILD",step.name,source,step.eta,run)
        end
    end
    local fire=neededFire(h,home)
    if fire then add("camp_fuel","ADDFUEL",fire.prefab,fire,1,function()
        return useFuel(h,fire,home~=nil,needs,function() return nightFireDemand(h,fire) end)
    end) end
    return needs
end

-- Shadow gear still worn after the fight costs 21 to 29 sanity a minute.
-- As one more thing to tidy it waited while her mind ran out (E05).
-- A wet tool drains as well, 48 a day: a hoe held through two rainy days took
-- her from 146 to nothing (E05). It goes away half a minute after she took it up;
-- sooner, and it went in and out of her hand while the beds waited.
Survival.WET_TOOL_HOLD=25
local function soakedTool(h,item)
    local mind=h.actor.components.sanity
    return (item.components.tool~=nil or item.components.farmtiller~=nil) and item.GetIsWet~=nil and item:GetIsWet()
        and mind.GetPercent~=nil and mind:GetPercent()<.85
        and GetTime()-(item._wickerEquippedAt or 0)>=Survival.WET_TOOL_HOLD
end
local function sparedHat(h,item)
    local t,s=h.actor.components.temperature,TheWorld.state
    return Sanity.Rested~=nil and h.materialHome~=nil and not require("wicker_cold_season")() and not (s.israining or s.isacidraining)
        and (s.temperature or 0)>10 and t~=nil and t:GetCurrent()>20 and Sanity.Rested(h,item)
end
local function draining(h)
    local actor=h.actor
    if not actor.components.sanity then return end
    for _,item in pairs(actor.components.inventory.equipslots) do
        local ii,eq=item.components.inventoryitem,item.components.equippable
        if ((eq.dapperness or 0)<=(TUNING.CRAZINESS_SMALL or -.2) or soakedTool(h,item) or sparedHat(h,item)) and h:available(item) and not Gear.Is(item) and not (item._wickerEquippedAt and GetTime()-item._wickerEquippedAt<8)
            and ii.cangoincontainer and not ii.islockedinslot and not eq.preventunequipping
            and Sanity.CanStowDraining(h,item) then
            local inv=actor.components.inventory
            if inv:CanAcceptCount(item,1)>0 then return item end
            -- A spare hand weapon trades places with the draining one even
            -- when UNEQUIP has nowhere to put it. Never drop combat gear.
            if eq.equipslot==EQUIPSLOTS.HANDS and item.components.weapon then
                for _,v in ipairs(inv:FindItems(function(x) return x~=item and x.components.weapon end)) do
                    local c=v.components
                    local other=c.equippable
                    if other and other.equipslot==EQUIPSLOTS.HANDS and not other:IsRestricted(actor)
                        and not other.preventunequipping and not Gear.Is(v) and h:available(v)
                        and c.inventoryitem and not c.inventoryitem.islockedinslot
                        and other:GetDapperness(actor,actor.components.sanity.no_moisture_penalty)>=0 then
                        return item,v
                    end
                end
            end
        end
    end
end

-- The sword she needs when the shadows come, made while they are not here.
local function shadowArms(h,home)
    local actor=h.actor
    local mind,t=actor.components.sanity,actor.components.temperature
    if not home or not mind or not mind.GetPercent or mind:GetPercent()>=.3 or actor.components.combat.target
        or t and (t:GetCurrent()<10 or t:GetCurrent()>(t.overheattemp or 70)-10) then return end
    return require("wicker_raid_response").Sidearm(h,home)
end

-- A Brightshade in the yard shuts chests, beds and food. While she looked for
-- other food it stood four days beside a new sword and three spears (SV1).
local function plantArms(h,home)
    local actor=h.actor
    local t=actor.components.temperature
    if not home or not require("wicker_brightshade").Present() or actor.components.combat.target
        or t and (t:GetCurrent()<10 or t:GetCurrent()>(t.overheattemp or 70)-10)
        or not require("wicker_combat_brightshade").Unarmed(h,home) then return end
    local step,run=require("wicker_raid_response").Arsenal(h,home)
    if not step and GetTime()>=(h.armsWhy or 0) then
        h.armsWhy=GetTime()+60
        print(string.format("[Wickerbot] PLANT_ARMS none sword_room=%s rest=%.0f home=%.0f",
            tostring(h:canReceive("nightsword")),(h.arsenalRest or 0)-GetTime(),actor:GetPosition():Dist(home)))
    end
    return step,run
end

-- A Deerclops stood 70 off and the lance lay at home: fetching it came after
-- the harvest and the tidying, and it walked in before she had it (SV1).
local function giantArms(h,home)
    local actor=h.actor
    local t=actor.components.temperature
    if not home or not actor.components.combat or actor.components.combat.target or t and t:GetCurrent()<10 then return end
    local giant=require("wicker_raid").Parked(home)
    local response=require("wicker_raid_response")
    if not giant or response.Armed(h,giant,response.SPARE) then return end
    local room=response.ArmsRoom(h,home,giant,function() return giant:IsValid() and not actor.components.combat.target end)
    if room then return {name="room"},room end
    return response.Arsenal(h,home)
end

local Policy=require("wicker_survival_policy")
function Survival.PreparationReason(h,home)
    if draining(h) then return "put away gear that drains sanity",true,"drain" end
    if Survival.GuardLight(h,true,true) then return "maintain light through the night",true end
    if shadowArms(h,home) then return "arm herself before the shadows come",true end
    if plantArms(h,home) then return "arm herself against the Brightshade",true end
    if giantArms(h,home) then return "arm herself while a giant is about",true end
    local reason,urgent,kind=Policy.Reason(Survival,h,home)
    if not urgent and (not reason or kind=="provision") and require("wicker_raid_response").Provision(h,home) then
        return "prepare protective gear for nearby threats",nil,"raid_gear"
    end
    return reason,urgent,kind
end

function Survival.Prepare(h,home,light,climate)
    local worn,swap=draining(h)
    if worn and h:inventoryAction(swap or worn,swap and ACTIONS.EQUIP or ACTIONS.UNEQUIP,function()
        local current,replacement=draining(h)
        return current==worn and replacement==swap
    end,"STOW_DRAINING_GEAR") then return true end
    local acted=Survival.GuardLight(h,true)
    if acted then return acted end
    local step,arm=shadowArms(h,home)
    if step and arm() then return true end
    step,arm=plantArms(h,home)
    if step and arm() then return true end
    step,arm=giantArms(h,home)
    if step and arm() then return true end
    -- Left to the planner beside a meal to pack, the two undid each other: ice in
    -- for the pot, ice out for the sword, sixty times in a day, and neither was
    -- made before the Deerclops came (SV1).
    local _,_,kind=Survival.PreparationReason(h,home)
    if kind=="raid_gear" then
        step,arm=require("wicker_raid_response").Provision(h,home)
        if step and arm() then return true end
    end
    local sent,why,delay,signal,phase=Policy.Prepare(Survival,h,home,light,climate)
    -- A directed walk can own the danger slot. Keep valid local relights,
    -- but never wait in the dark for a refused walk back to the hearth.
    if not sent and signal=="dark_light" and TheWorld.state.isnight and unprotected(h.actor) then
        return Survival.Emergency(h,"dark",nil,home)
    end
    return sent,why,delay,signal,phase
end

function Survival.Emergency(h,why,threat,home)
    if why=="cold" or why=="hot" then
        if restBetweenNights(h) then return true end
        -- Emergency observations skip the chore scan. On entry to a world
        -- the home stores can be unknown, even beside a stocked ice box.
        if home and not h.materialHome and h.actor:GetPosition():DistSq(home)<=require("wicker_home_range").StorageRadius^2 then
            h:scan(home)
        end
    end
    return Policy.Emergency(Survival,h,why,threat,home)
end

return Survival
