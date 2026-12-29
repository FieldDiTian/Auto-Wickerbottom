-- Danger response: whether a creature on her is fought or left, decided in
-- one place for every danger worker (survive_pursuit, survive_pond_animals,
-- the boss of a giant raid).
--
--   wicker_combat     tactics: the duel, the group director, timed strikes
--                     and the hunt each say whether they take the fight
--   wicker_retreat    routes: where to walk when nobody fights (escape,
--                     pond lanes); it never decides to fight
--
-- Combat speaks first. A route runs only when the combat layer declines:
-- health at the retreat threshold, no kit, odds the
-- duel estimate rejects, or a creature with no playbook that she is not
-- hunting. Neither layer calls the other, so a change to the escape cannot
-- reorder the fight, and a new playbook cannot start a walk.
local Combat=require("wicker_combat")
local Retreat=require("wicker_retreat")
local Response={}

-- A pursuer. light(h) is the survival worker's own lighting step: in unsafe
-- dark a declined fight or a failed escape turns to light first.
local function Duel() return require("wicker_combat_duel") end
local armorUp
local nearBoss -- a boss with a duel profile within 30 (below)

-- A spider queen came to the hearth with her brood. The queen, 1.75 a second,
-- never landed a blow; one or two spiders at a time took 125 health while the
-- blade went to her, 2500 health of it (SV1). They run at 5 and leave her
-- behind: draw them off, kill them there, and meet the queen alone.
Response.LEAD_FROM,Response.LEAD_TO=8,15
local function onHer(actor)
    local x,_,z=actor.Transform:GetWorldPosition()
    local n,near,best=0
    for _,v in ipairs(TheSim:FindEntities(x,0,z,10,{"spider","_combat"},{"INLIMBO","playerghost","spiderqueen"})) do
        local c=v.components
        if c.combat and c.combat.target==actor and c.health and not c.health:IsDead() then
            n=n+1
            local d=actor:GetDistanceSqToInst(v)
            if not best or d<best then near,best=v,d end
        end
    end
    return near,n
end
function Response.QueenLead(h)
    local actor=h.actor
    local x,_,z=actor.Transform:GetWorldPosition()
    local queen
    for _,v in ipairs(TheSim:FindEntities(x,0,z,24,{"spiderqueen","_combat"},{"INLIMBO"})) do
        if v.prefab=="spiderqueen" and v.components.health and not v.components.health:IsDead() and (not queen or actor:GetDistanceSqToInst(v)<actor:GetDistanceSqToInst(queen)) then queen=v end
    end
    if not queen or TheWorld.state.isnight or require("wicker_dark").Unsafe(actor)
        or require("wicker_combat_targets").AtFloor(actor.components.health) then h.queenLead=nil;return false end
    local near,n
    if Duel().Outruns(actor,queen) then near,n=onHer(actor) end
    if not near then h.queenLead=nil;return false end
    local here,there=actor:GetPosition(),queen:GetPosition()
    local gap=here:Dist(there)
    local lead=h.queenLead
    if not lead or lead.v~=queen then
        lead={v=queen,running=gap<Response.LEAD_TO-3};h.queenLead=lead
        print(string.format("[Wickerbot] QUEEN_LEAD spiders=%d gap=%.0f hp=%.0f",n,gap,actor.components.health.currenthealth))
    end
    if lead.running and gap>=Response.LEAD_TO then lead.running=false
    elseif not lead.running and gap<Response.LEAD_FROM then lead.running=true end
    if not lead.running then
        local grouped,acted,why,delay,signal=Combat.Group(h,1)
        if grouped and (acted or signal) then return acted,why,delay,signal end
    end
    local Nav=require("wicker_land_navigation")
    local home=h.materialHome
    local best,score
    for _,r in ipairs({14,10,6}) do
        for i=0,15 do
            local cx,cz=math.cos(i*math.pi/8),math.sin(i*math.pi/8)
            local p=Vector3(here.x+r*cx,0,here.z+r*cz)
            local t=math.max(0,math.min(r,(there.x-here.x)*cx+(there.z-here.z)*cz))
            local pass=math.sqrt((here.x+cx*t-there.x)^2+(here.z+cz*t-there.z)^2)
            local s=p:Dist(there)-gap-(home and .5*math.max(0,p:Dist(home)-35) or 0)
            local last=lead.heading
            if last then s=s+3*(cx*last.x+cz*last.z) end
            if pass>math.min(gap,6)-.3 and (not score or s>score) and Nav.Leg(actor,here,p,true) and Nav.Clearance(actor,p) then
                best,score,lead.next=p,s,{x=cx,z=cz}
            end
        end
    end
    if not best then return false end
    lead.heading=lead.next
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best)
    a.wickerStep="QUEEN_LEAD"
    a.wickerDuelTarget=queen
    local start=GetTime()
    a.validfn=function()
        return queen:IsValid() and GetTime()-start<3
            and (not lead.running or actor:GetPosition():Dist(queen:GetPosition())<Response.LEAD_TO)
    end
    h.submit(a)
    return true
end

-- Uncovered smoke can ignite before a duel ends. Budget the whole trip
-- against the armor she is wearing, including its remaining durability.
local function safeService(actor,threat,seconds)
    local enemy=threat.components.combat
    local profiles=require("wicker_combat_profiles")
    local p=profiles.Get(threat)
    if not p or not enemy or enemy.min_attack_period<=0
        or profiles.Danger(threat,p) and not profiles.Recovering(threat,p) then return false end
    local weapon=enemy:GetWeapon()
    local damage,special=enemy:CalcDamage(actor,weapon)
    if not damage or special then return false end
    local gear=require("wicker_combat_gear")
    local hp,inv=actor.components.health,actor.components.inventory
    local total=gear.Received(actor,threat,weapon,damage)*math.ceil(seconds/enemy.min_attack_period)
    local function cover(slot) return gear.Absorbs(inv:GetEquippedItem(slot),threat,weapon,total) end
    if hp.currenthealth-total+math.max(cover(EQUIPSLOTS.HEAD),cover(EQUIPSLOTS.BODY))<=hp.maxhealth*.5 then return false end
    local pos=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,require("wicker_combat_group").SCAN,{"_combat"},{"INLIMBO","playerghost"})) do
        if v~=threat and v.components.combat and v.components.combat.target==actor then return false end
    end
    return true
end
function Response.SwitchOn(h,threat,home)
    local actor=h.actor
    if not home or not threat or not threat.GetPosition or not TheWorld or not TheWorld.state or not TheWorld.state.issummer
        or threat:HasTag("epic") and threat.prefab~="lordfruitfly" then return false end
    local fire=require("wicker_flingomatic")
    if threat:HasTag("hound") then return false end
    local checked,safe
    local function guard()
        if not threat:IsValid() or actor.components.health:GetPercent()<=.5 then return false end
        local now=GetTime()
        if not checked or now-checked>=.25 then
            local targets=require("wicker_combat_targets")
            checked=now
            safe=not fire.Guarding() and not targets.Hunted(threat) and not targets.Assisted(threat)
                and safeService(actor,threat,require("wicker_survival").SMOKE_SECONDS)
        end
        return safe
    end
    if not actor:IsNear(threat,4) and fire.Alarm(h,home,guard) then return true end
    local alarm=h.smokeAlarm
    if not alarm then return false end
    local seconds=require("wicker_survival").SMOKE_SECONDS
    local v=alarm.target
    if GetTime()-alarm.at>seconds or not v:IsValid() or not v.components.burnable
        or not v.components.burnable:IsSmoldering() then h.smokeAlarm=nil return false end
    -- SGwilson performs POUR_WATER on frame 24. Don't start a new pour
    -- that cannot finish inside the remaining diversion window.
    if not TheWorld.state.isday or GetTime()-alarm.at+24*FRAMES>seconds
        or fire.Covers(v:GetPosition()) or not guard() then return false end
    local plan=fire.ByHand(h,home,alarm)
    if not plan then return false end
    plan.guard=function()
        return h.smokeAlarm==alarm and GetTime()-alarm.at<=seconds and TheWorld.state.isday and guard()
    end
    return fire.Work(h,home,plan)
end

-- A hound stood on ground she could not walk to, and it could not come to her.
-- They faced each other for two minutes until the cold killed her (SV1). When
-- neither side has lost health for this long she goes home: what can follow
-- is fought there, what cannot is left.
Response.STALE,Response.STALE_WALK=20,12
function Response.Stalemate(h,threat,home)
    local actor=h.actor
    local c=threat and threat.components
    if not home or not c or not c.health or c.health:IsDead() or threat:HasTag("epic") then h.stale=nil return false end
    local now,mine,its=GetTime(),actor.components.health.currenthealth,c.health.currenthealth
    local s=h.stale
    if not s or s.v~=threat or now-s.seen>3 or its<s.its or mine<s.mine-4 then
        h.stale={v=threat,since=now,seen=now,its=its,mine=mine}
        return false
    end
    s.seen=now
    if now-s.since<Response.STALE then return false end
    local p=actor:GetPosition()
    local d=p:Dist(home)
    if d<=Response.STALE_WALK or now-s.since>Response.STALE+20 then h.stale=nil return false end
    local Profiles=require("wicker_combat_profiles")
    local profile=Profiles.Get(threat)
    if profile and Profiles.Danger(threat,profile) and actor:IsNear(threat,6) then return false end
    local goal=home+(p-home)*(Response.STALE_WALK*.7/d)
    local Nav=require("wicker_land_navigation")
    if not Nav.Leg(actor,p,goal,true) then
        local path=Nav.Itinerary(actor,p,goal,true)
        goal=path and path[1]
        if not goal then return false end
    end
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="STALEMATE_HOME"
    h.submit(a)
    return true
end

-- DropWetTool sends unequip before DropItem. Keep the exact object only
-- through this exchange. Check ownership once the native drop has settled.
function Response.Slipped(h,item)
    h.slip=item and item.components.weapon and {item=item,at=GetTime()} or nil
end

local function recoverGrip(h,threat)
    local slip,a=h.slip,h.actor
    local function opening(v,walk,speed)
        local c=v.components.combat
        if v.sg and v.sg:HasStateTag("attack") then return false end
        -- The pickup itself takes half a second. Allow for both sides
        -- closing while she reaches for a replacement.
        local window=.5+walk/speed
        local chase=v.components.locomotor and v.components.locomotor:GetRunSpeed() or 0
        return c:GetCooldown()>window or not a:IsNear(v,math.sqrt(c:CalcHitRangeSq(a))+chase*window+walk)
    end
    local function safe(walk)
        local speed=walk>0 and math.max(.1,a.components.locomotor:GetRunSpeed()) or 1
        if not threat:IsValid() or not opening(threat,walk,speed) then return false end
        local x,_,z=a.Transform:GetWorldPosition()
        for _,v in ipairs(TheSim:FindEntities(x,0,z,12+walk,{"_combat"},{"INLIMBO","playerghost"})) do
            if v~=threat and v.components.combat.target==a and not opening(v,walk,speed) then return false end
        end
        return true
    end
    local gear=require("wicker_combat_gear")
    local function usable(item)
        return gear.Weapon(a,threat,{item},true,true,true,nil,40,false)
    end
    if slip then
        local item=slip.item
        local function ready()
            return h.slip==slip and GetTime()-slip.at<=3 and item:IsValid() and a:IsNear(item,1.5)
                and require("wicker_gear_claims").Unclaimed(h,item) and h:available(item)
                and require("wicker_dark").WorkAccess(a,item) and safe(0)
        end
        if GetTime()-slip.at>3 or not item:IsValid() or item.components.inventoryitem.owner then
            h.slip=nil
        elseif ready() and usable(item) then
            return h:pickup(item,ready,function() if h.slip==slip then h.slip=nil end end,"RECOVER_SLIPPED_WEAPON")
        end
    end
    -- A wet spear can disappear into a lureplant. Look along the
    -- escape for an unclaimed substitute that can finish this enemy.
    local c=a.components
    if not c or not c.inventory or not c.locomotor or h.nextGripScan and GetTime()<h.nextGripScan then return false end
    h.nextGripScan=GetTime()+.5
    if not safe(0) then return false end
    local spare=require("wicker_spare_gear")
    local radius=c.locomotor:GetRunSpeed()
    local function viable(item)
        if not item.components.weapon or not gear.HuntWeapon(h,item,threat.components.health.currenthealth)
            or not usable(item) then return end
        local distance=math.sqrt(a:GetDistanceSqToInst(item))
        if safe(distance) then return 1/(1+distance) end
    end
    local item=spare.Find(h,viable,radius,threat)
    if item then
        return spare.Work(h,item,function()
            return threat:IsValid() and not threat.components.health:IsDead() and viable(item)~=nil
        end,"RECOVER_SPARE_WEAPON",radius,threat)
    end
    return false
end

function Response.Pursuit(h,threat,home,light)
    do
        local acted,why,delay,signal=Response.QueenLead(h)
        if acted or signal then return acted,why,delay,signal end
    end
    local function dark() return light and require("wicker_dark").Unsafe(h.actor) and not require("wicker_combat_movement").Arming(h.actor) end
    if threat and threat.prefab=="eyeofterror_mini" then
        local acted,why,delay,signal=require("wicker_combat_twins").DayGuard(h,threat,armorUp)
        if acted or signal then return acted,why,delay,signal end
    end
    -- A summon belongs to its boss's duel. Select the fight once, before
    -- considering an escape. A nearby unrelated boss never gets a retry.
    local follower=threat and threat.components and threat.components.follower
    local boss
    if threat and (follower and follower.leader or threat.prefab=="mutatedhound" or threat.prefab=="hound" or threat.prefab=="icehound") then
        boss=nearBoss(h.actor,threat)
    end
    if threat and (threat.prefab=="mutateddeerclops" or Response.NightBreak(threat,h.actor) or Response.BareBreak(h.actor,threat)
        or Response.ColdBreak(h.actor,threat)) then
        local left,because,pause,wake=Response.Shake(h,threat)
        if left or wake then return left,because,pause,wake end
    end
    local returning,cooling=require("wicker_survival").WarmRetreat(h,boss or threat,home)
    if returning then return true end
    if Response.Stalemate(h,threat,home) then return true end
    if Response.SwitchOn(h,threat,home) then return true end
    if require("wicker_treeguard").Is(threat) and require("wicker_treeguard").Calm(h) then return true end
    if require("wicker_combat_lureplant").Leave(h,threat) then return true end
    h.coolingPost=cooling
    local acted,why,delay,signal=Combat.Work(h,boss or threat)
    h.coolingPost=nil
    if not acted and signal and dark() then return light(h) end
    if acted or signal then return acted,why,delay,signal end
    -- Restore a grip only during a break in the pursuit.
    if why=="no weapon" and not boss and recoverGrip(h,threat) then return true end
    local source=boss or threat
    if source and source.prefab=="shrouden" and Duel().ShadowRetreat(h,source) then return true end
    if boss and Response.BossGuard(h,boss) then return true end
    if TheWorld and (TheWorld._wickerDuelTrace or h.fledWhy~=why or GetTime()>=(h.fledLog or 0)) then
        h.fledWhy,h.fledLog=why,GetTime()+30
        print(string.format("[Wickerbot] PURSUIT escape threat=%s why=%s boss=%s d=%s",tostring(threat and threat.prefab),tostring(why),
            tostring(boss and boss.prefab),boss and string.format("%.1f",math.sqrt(h.actor:GetDistanceSqToInst(boss))) or "-"))
    end
    local heat=h.actor.components and h.actor.components.temperature
    if heat and heat.IsOverheating and heat:IsOverheating() then h.actor._wickerHeatRefused=GetTime()+8 end
    acted,why,delay,signal=Retreat.Escape(h,threat,home)
    if not acted and dark() then return light(h) end
    return acted,why,delay,signal
end

-- The boss of a giant raid that hunts her (bearger, dragonfly): a duel when
-- it has a profile and her kit allows it. Nothing when the duel declines,
-- and the raid retreat takes over.
-- Chased by the boss's own followers (a crystal warg's howl hounds), the
-- boss fight goes on: the duel strikes them down in reach (Duel.Minion).
-- A mutated Deerclops gives a blade no opening until something sets it
-- alight. Without a fire staff nothing does that from outside its ring: she
-- dodged one for a day and a half until it froze her (E05). It gives up a
-- chase at 32 (deerclopsbrain CHASE_DIST) and she runs twice as fast.
local SHAKE={mutateddeerclops=34,deerclops=34}

-- Nearly down, it is finished whatever drives her off: dark, bare or cold.
-- Freezing at 53 health she ran from one with 54 left, two blows of her
-- spear, and died on the way back to the fire (spring, day 238). The cold
-- takes 1.25 a second, so the fewer blows are left, the less she needs.
function Response.NearlyDown(actor,boss)
    local left=boss.components.health.currenthealth
    local own=actor and actor.components.health and actor.components.health.currenthealth
    return left<=200 and (not own or own>10+left*.15)
end

-- Every blow of eight Deerclops fights that ran past dusk landed at night
-- (E05). With more than a few swings left in it she leaves it until morning,
-- unless a torch lights the fight: running from it with that same torch, she
-- went 130 from the last furnace and came back with 11 health (E05).
function Response.NightBreak(boss,actor)
    local health=boss and boss.prefab=="deerclops" and boss.components.health
    if health and actor and actor.components.health and actor.components.health.currenthealth>40
        and require("wicker_combat_movement").Torch(actor) then return false end
    return health and TheWorld.state.isnight and not require("wicker_dark").BrightNightForecast()
        and not Response.NearlyDown(actor,boss) or false
end

-- Armor takes the place of her winter coat. She fought from 22 degrees down to
-- -4 with every furnace broken, and the cold did half the killing (E05).
-- Not by the calendar: on the third day of spring, wet, she fought it from 28
-- degrees down to -15 without a scratch and froze (E05).
local function cooling(t)
    return t~=nil and (TheWorld.state.iswinter or (t.rate or 0)<0) or false
end
-- Seventy blows in, unhurt, she broke off at 22 degrees with a quarter of its
-- health to go. It walked home behind her and took the drying racks (SV1). As
-- long as the cold leaves her the time to finish it, she finishes it.
-- Reckoned at a flat rate she needed 92 seconds and had 91, broke off with 1194
-- of its health left, and it had the kitchen that night (SV1). By day she lands
-- half as many blows again as that rate, by torchlight fewer: what this fight
-- has shown in the same light is the better measure.
Response.PACE_AFTER=25
function Response.Pace(actor,boss)
    local now,left,night=GetTime(),boss.components.health.currenthealth,TheWorld.state.isnight or false
    local p=actor._wickerPace
    if not p or p.boss~=boss or p.night~=night or now-p.seen>5 or left>p.last then
        p={boss=boss,night=night,since=now,from=left}
        actor._wickerPace=p
    end
    p.seen,p.last=now,left
    if now-p.since<Response.PACE_AFTER or left>=p.from then return end
    return (p.from-left)/(now-p.since)
end
Response.FINISH_AT,Response.FINISH_HEALTH,Response.FINISH_RESERVE=6,.5,.65
function Response.CanFinish(actor,boss,heat)
    local mine,theirs=actor.components.health,boss.components.health
    local inv=actor.components.inventory
    if not mine or not mine.GetPercent or mine:GetPercent()<Response.FINISH_HEALTH or not inv or not inv.GetEquippedItem then return false end
    local held=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    local damage=held and held.components.weapon and not held.components.lighter and held.components.weapon.damage
    if type(damage)~="number" then damage=actor._wickerBossBlow end
    if type(damage)~="number" then return false end
    actor._wickerBossBlow=damage
    local Raid=require("wicker_raid_response")
    -- Whole at 125, eleven blows from the end, she broke off at 11 degrees and
    -- brought it home behind her: six buildings (SV1). Below zero the cold takes
    -- 1.25 a second, so what she has above the reserve buys time as well.
    local spare=0
    if mine.currenthealth and mine.maxhealth then
        spare=math.max(0,mine.currenthealth-Response.FINISH_RESERVE*mine.maxhealth)/1.25
    end
    return theirs.currenthealth/(Response.Pace(actor,boss) or damage*Raid.HIT_RATE)<(heat-Response.FINISH_AT)/Raid.CHILL_RATE+spare
end
function Response.ColdBreak(actor,boss)
    if not (boss and boss.prefab=="deerclops") then return false end
    if boss.components.health then Response.Pace(actor,boss) end
    local t=actor.components.temperature
    -- Not hunting her, it is not to be run from until she is as warm as a coal:
    -- at 27 degrees she shook off a giant that was eating the drying racks (SV1).
    local held=actor._wickerColdBreak==boss and not (t and t:GetCurrent()>=25
        and boss.components.combat and boss.components.combat.target~=actor)
    local cold=t and not Response.NearlyDown(actor,boss) and (held or cooling(t)) and t:GetCurrent()<(held and 36 or 22)
        and not (boss.components.combat and boss.components.combat.target==actor and Response.CanFinish(actor,boss,t:GetCurrent()))
        and not require("wicker_survival").FurnaceNear(actor)
    if cold and not held then
        print(string.format("[Wickerbot] COLD_BREAK heat=%.0f hp=%.0f boss=%.0f",t:GetCurrent(),actor.components.health.currenthealth,boss.components.health.currenthealth))
    end
    actor._wickerColdBreak=cold and boss or nil
    return cold or false
end

-- Her suit wore through at dusk with 69 health left. She went on swinging
-- bare, and the next beam took 56 (E05). Nothing left to wear and two blows
-- from death, she runs unless it is nearly down.
local BARE_BLOWS=2
function Response.BareBreak(actor,boss)
    local health=boss and boss.prefab=="deerclops" and boss.components.health
    local inv=health and actor.components.inventory
    if not health or Response.NearlyDown(actor,boss) or not inv or not inv.FindItems then return false end
    local blow=TUNING.DEERCLOPS_DAMAGE*TUNING.DEERCLOPS_DAMAGE_PLAYER_PERCENT
    if actor.components.health.currenthealth>BARE_BLOWS*blow then return false end
    local function stops(item)
        local eq,armor=item.components.equippable,item.components.armor
        return eq and armor and eq.equipslot==EQUIPSLOTS.BODY and armor.condition>0
            and not eq:IsRestricted(actor) and (armor.absorb_percent or 0)>=.5
    end
    local worn=inv:GetEquippedItem(EQUIPSLOTS.BODY)
    return not (worn and stops(worn)) and #inv:FindItems(stops)==0
end

-- It walks at 4.9 to her 5.9. Turning home at a lead of 24 with it still after
-- her gave the lead back each time, and she froze on the fourth lap (E05).
function Response.Shaking(actor)
    local boss=actor._wickerColdBreak
    if not boss or not boss:IsValid() or not boss.components.combat or boss.components.health:IsDead() then return false end
    if actor._wickerShakeLost and GetTime()<actor._wickerShakeLost then return false end
    return boss.components.combat.target==actor and actor:GetPosition():Dist(boss:GetPosition())<SHAKE.deerclops
end

-- Stone armor makes her 4.2 to its 4.9. She ran 280 from home in it with the
-- giant gaining all the way, ruins armor in the pack, and died of the cold or
-- the next blow in every such chase (E05). Off with it before she runs.
local function pace(item)
    local eq=item and item.components.equippable
    return eq and eq.GetWalkSpeedMult and eq:GetWalkSpeedMult() or 1
end
local function shedWeight(h,boss)
    local inv=h.actor.components.inventory
    local worn=inv:GetEquippedItem(EQUIPSLOTS.BODY)
    if not worn or pace(worn)>=.95 or worn.components.equippable:ShouldPreventUnequipping() then return false end
    local Gear=require("wicker_combat_gear")
    local best,score
    for _,item in ipairs(Gear.Items(h)) do
        local eq=item.components.equippable
        if item~=worn and eq and eq.equipslot==EQUIPSLOTS.BODY and not eq:IsRestricted(h.actor) and pace(item)>=.95 then
            local n=Gear.Absorbs(item,boss,nil,75)
            if not score or n>score then best,score=item,n end
        end
    end
    -- A coat stops no blow, but it is warm and she is out of reach in it.
    if not best then
        for _,item in pairs(inv.itemslots or {}) do
            local eq=item.components.equippable
            if eq and eq.equipslot==EQUIPSLOTS.BODY and not item.components.container and not eq:IsRestricted(h.actor)
                and item.components.insulator and pace(item)>=.95 then best=item break end
        end
    end
    return best and h:inventoryAction(best,ACTIONS.EQUIP,function() return best:IsValid() end,"SHED_HEAVY_ARMOR") or false
end

-- If a run stalls, fight only while another escape and the trip home
-- still fit before freezing. ColdBreak already lets her finish a short duel.
local SHAKE_TRIAL,SHAKE_REST=25,60
local function losing(h,boss,gap)
    local now,run=GetTime(),h.shakeRun
    if not run or run.boss~=boss or now-run.seen>4 then
        run={boss=boss,start=now,best=gap}
        h.shakeRun=run
    end
    run.seen=now
    if gap>run.best+3 then run.best,run.start=gap,now end
    if now-run.start<SHAKE_TRIAL then return false end
    h.shakeRun,h.shakeHeading=nil,nil
    local actor,rest=h.actor,SHAKE_REST
    local t=actor.components.temperature
    if cooling(t) then
        local home=h.currentHome and h.currentHome() or h.materialHome
        local back=home and require("wicker_wetcold").ReturnSeconds(actor:GetPosition():Dist(home),
            actor.components.locomotor:GetRunSpeed()) or 0
        local rate=math.max(-(t.rate or 0),require("wicker_raid_response").CHILL_RATE)
        rest=math.min(rest,math.max(0,t:GetCurrent()/rate-SHAKE_TRIAL-back))
    end
    actor._wickerShakeLost=now+rest
    print(string.format("[Wickerbot] SHAKE lost boss=%s gap=%.1f best=%.1f rest=%.1f",tostring(boss.prefab),gap,run.best,rest))
    return rest>0
end

-- The lamp she carries goes on before she leaves the furnace's glow.
local function nightLamp(h)
    local actor=h.actor
    local Dark,Gear=require("wicker_dark"),require("wicker_light_gear")
    if Dark.WornLightSeconds(actor)>=15 then return false end
    local best
    for _,item in pairs(actor.components.inventory.itemslots) do
        if item.components.equippable and not item.components.equippable:IsRestricted(actor)
            and Gear.Seconds(item,actor)>=15 and (not best or Gear.Prefer(item,best)) then best=item end
    end
    return best and h:inventoryAction(best,ACTIONS.EQUIP,function() return best:IsValid() and Gear.Working(best,actor) end,"EQUIP_NIGHT_LAMP") or false
end

-- A camp without a furnace still has its pit. With 520 twigs in the chests she
-- ran from the giant until she froze, twice within sight of it (E05).
local function hearth(h,boss)
    local actor=h.actor
    local home=h.currentHome and h.currentHome()
    if not home then return end
    local Survival=require("wicker_survival")
    local here=actor:GetPosition()
    local best,dist
    -- The fire at her post first: warming at home brings the giant there.
    local post=require("wicker_wetcold").PostFire(here)
    if post and post:GetPosition():Dist(boss:GetPosition())>=30 then
        local fuel=post.components.fueled
        local function low() return fuel.currentfuel<fuel.maxfuel*.5 and fuel.maxfuel*.75-fuel.currentfuel or nil end
        if fuel.currentfuel>=60 or Survival.UseFuel(h,post,false,false,low,true) then
            return {pit=post,low=low,lit=true},here:Dist(post:GetPosition())
        end
    end
    for _,v in ipairs(TheSim:FindEntities(home.x,0,home.z,24,{"campfire"},{"INLIMBO","burnt"})) do
        local fuel=v.prefab=="firepit" and v.components.fueled
        if fuel and h:available(v) then
            local function low() return fuel.currentfuel<fuel.maxfuel*.5 and fuel.maxfuel*.75-fuel.currentfuel or nil end
            local d=here:Dist(v:GetPosition())
            local lit=v.components.burnable and v.components.burnable:IsBurning()
            if d<130 and (not dist or d<dist) and (lit or Survival.UseFuel(h,v,true,false,low,true)) then
                best,dist={pit=v,low=low,lit=lit},d
            end
        end
    end
    return best,dist
end

-- Only once the giant has been shaken off: with it 14 behind she had a second
-- at the flames before its beam, and died there in three fights of four (E05).
-- Second value: what she does beside the pit.
local PIT_CLEAR,PIT_LEAD=30,24
local function hearthLeg(h,boss,site,dist)
    local actor=h.actor
    local Nav=require("wicker_land_navigation")
    local here,q=actor:GetPosition(),site.pit:GetPosition()
    local function clear()
        local there=boss:IsValid() and boss:GetPosition()
        return not there or not Response.Shaking(actor) and q:Dist(there)>=PIT_CLEAR and actor:GetPosition():Dist(there)>=PIT_LEAD
    end
    if not clear() then return end
    if dist<=20 and require("wicker_survival").UseFuel(h,site.pit,site.pit.prefab=="firepit",false,function() return clear() and site.low() end) then return nil,"fuel" end
    if dist<=2.5 then return nil,site.lit and "warm" or nil end
    local there=boss:GetPosition()
    local goal=q+(here-q)*(2/dist)
    local dx,dz=goal.x-here.x,goal.z-here.z
    local t=math.max(0,math.min(1,((there.x-here.x)*dx+(there.z-here.z)*dz)/math.max(.01,dx*dx+dz*dz)))
    if math.sqrt((here.x+dx*t-there.x)^2+(here.z+dz*t-there.z)^2)<PIT_LEAD-4 then
        -- The giant stands on the way. Round it, keeping the same distance.
        local best,score
        for i=0,15 do
            local p=Vector3(here.x+12*math.cos(i*math.pi/8),0,here.z+12*math.sin(i*math.pi/8))
            local n=p:Dist(q)
            if p:Dist(there)>=PIT_LEAD and (not score or n<score) and Nav.Leg(actor,here,p,true) and Nav.Clearance(actor,p) then best,score=p,n end
        end
        return best
    end
    if Nav.Leg(actor,here,goal,true) then return goal end
    local path=Nav.Itinerary(actor,here,goal,true)
    return path and path[1]
end

-- Round the camp's furnaces at night: the one she reaches with the giant
-- farthest behind. Run straight out instead, she was at -20 a minute later.
local function warmLeg(h,boss,reach,search)
    local actor=h.actor
    local Nav=require("wicker_land_navigation")
    local here,there=actor:GetPosition(),boss:GetPosition()
    local gap=here:Dist(there)
    local best,score
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,search or 60,{"HASHEATER"},{"INLIMBO","burnt"})) do
        if v.prefab=="dragonflyfurnace" and v.components.heater then
            local q=v:GetPosition()
            local d=here:Dist(q)
            if d<=4 and gap>=14 then return nil,true end
            local goal=d>4 and q+(here-q)*(2.5/d)
            if goal and d<=reach and q:Dist(there)>=20 and not require("wicker_brightshade").Near(goal) then
                local dx,dz=goal.x-here.x,goal.z-here.z
                local t=math.max(0,math.min(1,((there.x-here.x)*dx+(there.z-here.z)*dz)/math.max(.01,dx*dx+dz*dz)))
                local pass=math.sqrt((here.x+dx*t-there.x)^2+(here.z+dz*t-there.z)^2)
                local n=q:Dist(there)-.5*d
                if pass>math.min(gap-.3,11) and (not score or n>score) then
                    local point=goal
                    if not Nav.Leg(actor,here,goal,true) then
                        local path=Nav.Itinerary(actor,here,goal,true)
                        point=path and path[1]
                    end
                    if point then best,score=point,n end
                end
            end
        end
    end
    return best
end

-- With one, and fit to win (Corpse.Winnable), she stays and fights it. Once
-- begun, the fight goes on while the staff, her blood and her warmth last.
-- Its ring takes a degree a second: a dried nettle in the pack buys the cold back.
Response.CRYSTAL_HEALTH,Response.CRYSTAL_COLD=.4,1
function Response.CrystalReady(h,boss)
    local c=h.actor.components
    local Gear=require("wicker_combat_gear")
    local hand=c.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    local function charged(i) return Gear.Igniter(i,boss) end
    if not (hand and charged(hand) or c.inventory.FindItem and c.inventory:FindItem(charged)
        or require("wicker_combat_duel").Torch(h)) then h.crystalFight=nil return false end
    if h.crystalFight~=boss then
        local ok,why=require("wicker_corpse_fire").Winnable(h,boss)
        if not ok then
            if h.crystalWhy~=why then h.crystalWhy=why;print("[Wickerbot] CRYSTAL_LEAVE why="..tostring(why)) end
            return false
        end
        h.crystalFight=boss
        print("[Wickerbot] CRYSTAL_FIGHT armed")
    end
    local warm=c.inventory.FindItem and c.inventory:FindItem(function(i) return i.prefab=="firenettles_dried" end)
    if c.health:GetPercent()<Response.CRYSTAL_HEALTH or c.temperature
        and c.temperature:GetCurrent()<(warm and -8 or Response.CRYSTAL_COLD) then
        h.crystalFight=nil
        return false
    end
    return true
end

function Response.Shake(h,boss)
    local far=boss and SHAKE[boss.prefab]
    if far and boss.prefab=="mutateddeerclops" and Response.CrystalReady(h,boss) then return false end
    if not far or boss.prefab=="deerclops" and not Response.NightBreak(boss,h.actor)
        and not Response.BareBreak(h.actor,boss) and not Response.ColdBreak(h.actor,boss) then return false end
    local actor=h.actor
    local sg=boss.sg
    local target=boss.components.combat.target
    -- Cold, she is not done when it is lost: the pit comes next.
    local pit,pitDist
    if actor._wickerColdBreak==boss then pit,pitDist=hearth(h,boss) end
    if actor._wickerShakeLost and GetTime()<actor._wickerShakeLost then return false end
    if target and target~=actor or not pit and actor:GetPosition():Dist(boss:GetPosition())>=far or not sg or sg:HasStateTag("staggered")
        or require("wicker_combat_targets").Active() then return false end
    if Duel().Guard(h,boss) then return true end
    if actor._wickerColdBreak==boss and require("wicker_survival").FightFire(h,boss) then return true end
    if shedWeight(h,boss) then return true end
    if boss.prefab=="deerclops" and losing(h,boss,actor:GetPosition():Dist(boss:GetPosition())) then return false end
    if TheWorld.state.isnight and nightLamp(h) then return true end
    local Dark=require("wicker_dark")
    local seconds=TheWorld.state.isnight and Dark.WornLightSeconds(actor) or math.huge
    -- Unlit, she still crosses from one furnace's glow to the next.
    local Nav=require("wicker_land_navigation")
    local here,there=actor:GetPosition(),boss:GetPosition()
    local home=h.currentHome and h.currentHome() or h.materialHome
    local Raid=require("wicker_raid")
    local function safe(p) return Raid.SafeLead(actor,boss,home,here,p) end
    local best,score
    if pit then
        local point,state=hearthLeg(h,boss,pit,pitDist)
        if state=="fuel" then return true end
        if state=="warm" then return false,"warming at the pit with the giant far behind",.25,"combat_cooldown" end
        if point and safe(point) then
            local d=math.max(.01,here:Dist(point))
            best={p=point,x=(point.x-here.x)/d,z=(point.z-here.z)/d}
        elseif here:Dist(there)>=far then return false end
    end
    -- Killed at dusk, it rose again beside her as the crystal one and struck
    -- her down in the dark or the cold in four fights of eight.
    -- With her armor gone at dusk she ran on outward, and night found her 200
    -- from home with a flat lamp and a giant to fight by its own glow (E05).
    local late=TheWorld.state.isdusk and require("wicker_survival").NightWindow()<60 and Response.BareBreak(actor,boss)
    if not best and (late or TheWorld.state.isnight or cooling(actor.components.temperature) and actor.components.temperature:GetCurrent()<20) then
        local point,warm=warmLeg(h,boss,late and 160 or seconds<15 and 4*math.max(1,actor.components.locomotor:GetRunSpeed()) or 60,late and 160 or nil)
        if warm then return false,"warming at a furnace with the giant far behind",.25,"combat_cooldown" end
        if point and safe(point) then
            local d=math.max(.01,here:Dist(point))
            best={p=point,x=(point.x-here.x)/d,z=(point.z-here.z)/d}
        end
    end
    if not best and seconds<15 then
        return TheWorld.state.isnight and here:Dist(there)>=14 and require("wicker_survival").Star(h) or false
    end
    -- Losing heat, she turns back toward the camp's fires, but only once it has
    -- given up. It does so after 20 s without a hit, and she gains a pace a
    -- second only in a straight line: circling back with it behind her gave the
    -- lead away lap after lap, and she froze in two homes of two (E05).
    local chased=target==actor
    local chilled=cooling(actor.components.temperature) and actor.components.temperature:GetCurrent()<20
    if not best then for _,r in ipairs({16,12,8}) do
        for i=0,15 do
            local x,z=math.cos(i*math.pi/8),math.sin(i*math.pi/8)
            local p=Vector3(here.x+r*x,0,here.z+r*z)
            local gap=here:Dist(there)
            local gain=p:Dist(there)-gap
            -- Not across its ring, which halves her speed.
            local t=math.max(0,math.min(r,(there.x-here.x)*x+(there.z-here.z)*z))
            local pass=math.sqrt((here.x+x*t-there.x)^2+(here.z+z*t-there.z)^2)
            -- Off the camp, and on in the direction she is already running.
            local n=gain+(home and (chased and 0 or chilled and -.8 or .4)*(p:Dist(home)-here:Dist(home)) or 0)
            local last=h.shakeHeading
            if last and GetTime()-last.at<4 then n=n+(chased and 8 or 4)*(x*last.x+z*last.z) end
            if gain>2 and pass>math.min(gap,8)-.3 and (not score or n>score) and safe(p) and Nav.Leg(actor,here,p,true) and Nav.Clearance(actor,p) then
                best,score={p=p,x=x,z=z},n
            end
        end
    end end
    if not best then return false end
    h.shakeHeading={x=best.x,z=best.z,at=GetTime()}
    require("wicker_combat_movement").Equip(h,require("wicker_combat_gear").Cane(h))
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,best.p)
    a.wickerStep="GIANT_SHAKE"
    a.wickerDuelTarget=boss
    local start=GetTime()
    a.validfn=function()
        return boss:IsValid() and GetTime()-start<3 and not Duel().SwingSince(h,start)
            and Raid.SafeLead(actor,boss,home,actor:GetPosition(),best.p)
    end
    h.submit(a)
    return true
end

-- Refused, the raid retreat took her 14 off after every flame, and the
-- warg had to chase her back (trials: 8-15 swings on it in 300 s).
function Response.Boss(h,threat,boss)
    -- Raid.Destructive needs an active player target. In transit the
    -- remembered raid can outlive that target for several frames.
    if not boss and threat and h.actor._wickerVargLanding then
        local v=require("wicker_pursuit").Landing(h.actor)
        if v and (threat==v or require("wicker_combat_profiles").Own(v,threat)) then
            if not v.components.combat.target then
                if threat==v and require("wicker_combat_varg").Refocus(h,v,Duel().ClearLeg) then return true end
                return false,"waiting for Varg focus after blink",2*FRAMES,"combat_cooldown"
            end
            boss=v
        end
    end
    if not (threat and boss and boss:IsValid() and Duel().Profile(boss)) then return false end
    if boss.prefab=="antlion" and threat.prefab=="hound" then
        local profiles=require("wicker_combat_profiles")
        if profiles.FrozenHunt(h.actor,boss,threat) then return Combat.Work(h,threat) end
        -- A bite can clear the hound's target just before the ice breaks.
        -- Recheck the short recovery window without starting a raid escape.
        local targets=require("wicker_combat_targets")
        if targets.HuntTarget()==boss and boss.components.freezable and boss.components.freezable:IsFrozen()
            and not targets.AtFloor(h.actor.components.health) and profiles.PackIntruder(h.actor,boss,threat) then
            return false,"waiting for the bite recovery or thaw",.1,"combat_cooldown"
        end
    end
    -- A hound may be closer than the arriving Eye and win the
    -- pursuit scan. Let the Eye make its own normal offer before
    -- choosing a raid escape. No commitment for a bystander's Eye.
    if boss.prefab=="eyeofterror" and (threat.prefab=="hound" or threat.prefab=="eyeofterror_mini")
        and boss.sg and (boss.sg.currentstate.name=="arrive" or boss.sg.currentstate.name=="flyback")
        and h.actor:IsNear(boss,15) and boss.components.combat.target==h.actor
        and require("wicker_boss_commitment").Offer(h.actor,boss) then
        return false,"preparing for the incoming Eye",.1,"combat_cooldown"
    end
    if boss.prefab=="shrouden" and not require("wicker_commitment_live").Bound(boss)
        and Duel().ShadowRetreat(h,boss) then return true end
    -- Rejected commitment (e.g. blocked exit): protect against darkness
    -- before falling through to retreat. The boss is already active.
    if boss.prefab=="stalker_atrium" and not h.actor:IsInLight() and armorUp(h,boss) then return true end
    if threat==boss then
        local left,because,pause,wake=Response.Shake(h,boss)
        if left or wake then return left,because,pause,wake end
        local acted,why,delay,signal=Combat.Work(h,threat)
        if GetTime and not acted and not signal and (h.declinedWhy~=why or GetTime()>=(h.declinedLog or 0)) then
            h.declinedWhy,h.declinedLog=why,GetTime()+20
            print(string.format("[Wickerbot] DUEL_DECLINED boss=%s why=%s d=%.1f hp=%d",boss.prefab,tostring(why),
                math.sqrt(h.actor:GetDistanceSqToInst(boss)),h.actor.components.health.currenthealth or 0))
        end
        if boss.prefab=="mutatedwarg" and TheWorld and TheWorld._wickerDuelTrace and not acted and not signal then
            print("[Wickerbot] MUTANT declined",why,boss.sg.currentstate.name)
        end
        -- The gate may block the withdrawal. Keep reacting to incoming
        -- strikes while looking for a route, even without a commitment.
        if not acted and not signal and boss.prefab=="stalker_atrium" and Duel().Guard(h,boss) then
            return true
        end
        return acted,why,delay,signal
    end
    local profiles=require("wicker_combat_profiles")
    -- Pursuit retains the most recent attacker for two seconds even
    -- after SGhound clears its target. A dodge can put that dog outside
    -- melee reach. Keep the existing duel without authorizing a new hit
    -- on the dog. Normal isolation and withdrawal checks still apply.
    local bite=boss.prefab=="deerclops" and threat.prefab=="hound" and h.duel and h.duel.v==boss
        and boss.components.combat.target==h.actor and h.actor._wickerLastAttacker==threat
        and h.actor._wickerHitTime and GetTime()-h.actor._wickerHitTime<2
        and threat.components.combat and not threat.components.combat.target
        and not (threat.components.follower and threat.components.follower.leader)
    if (bite or profiles.Own(boss,threat) or profiles.SurfaceHound(boss) and profiles.PackIntruder(h.actor,boss,threat))
        and h.actor:IsNear(boss,15) then
        local acted,why,delay,signal=Combat.Work(h,boss)
        if acted or signal then return acted,why,delay,signal end
        if boss.prefab=="deerclops" and TheWorld and TheWorld._wickerDuelTrace then
            print("[Wickerbot] DEER intercept declined",why,boss.sg.currentstate.name)
        end
        if Response.BossGuard(h,boss) then return true end
    end
    if boss.prefab=="deerclops" and TheWorld and TheWorld._wickerDuelTrace then
        print("[Wickerbot] DEER other pursuer",threat.prefab,threat.sg and threat.sg.currentstate.name,
            boss.sg.currentstate.name,h.actor:GetPosition():Dist(boss:GetPosition()))
    end
    if boss.prefab=="mutatedwarg" and TheWorld and TheWorld._wickerDuelTrace then
        print("[Wickerbot] MUTANT threat",threat.prefab,profiles.Own(boss,threat),boss.sg.currentstate.name)
    end
    return false
end

-- The committed boss (E01): fight it when the duel can act, else hold off
-- at its keep ring. Never the raid retreat: leaving ends the commitment
-- only by its own floor or a recall.
-- The eye puddle (script.finale="stomp"): a step counts when she is
-- walking within 0.75 of its centre, so she walks straight through it,
-- turning 1.8 past it each time (SGshrouden OnUpdatePuddle).
local function stomp(h,v)
    local actor=h.actor
    local here,centre=actor:GetPosition(),v:GetPosition()
    local dir=centre-here
    if dir:LengthSq()<.04 then dir=Vector3(1,0,0) end
    local goal=centre+dir:GetNormalized()*1.8
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
    a.wickerStep="COMMIT_STOMP"
    local issued=GetTime()
    a.validfn=function() return v:IsValid() and GetTime()-issued<3 end
    h.submit(a)
    return true
end

-- Use the exposed core belonging to this exact Revenant. It is a
-- separate entity, briefly enabled while the parent has NOCLICK.
local function captureCore(h,v,c)
    local actor=h.actor
    local core=v.sg.statemem and v.sg.statemem.gestalt
    if not (core and core:IsValid() and core.PARENT==v and core:HasTag("gestaltcapturable"))
        or actor.sg:HasStateTag("busy") then
        return false,"waiting for the exposed core",.1,"combat_cooldown"
    end
    local inv=actor.components.inventory
    local cage=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not cage or cage.prefab~="gestalt_cage" then
        cage=inv:FindItem(function(i) return i.prefab=="gestalt_cage" end)
        if not cage or not require("wicker_combat_gear").CanSpend(h,cage) then
            return false,"no free gestalt cage",.5,"combat_cooldown"
        end
        require("wicker_combat_movement").Equip(h,cage)
    end
    if inv:GetEquippedItem(EQUIPSLOTS.HANDS)==cage then
        local picker=actor.components.playeractionpicker
        local action=h.findAction(picker:GetEquippedItemActions(core,cage,true),ACTIONS.POUNCECAPTURE)
        if action then
            if not c or not require("wicker_combat_gear").CanSpend(h,cage) then
                return false,"reserved cage",.5,"combat_cooldown"
            end
            local original=action.validfn
            action.wickerStep="DUEL_CAPTURE"
            action.wickerDuelTarget=v
            action.validfn=function()
                return (not original or original(action)) and require("wicker_commitment_live").Bound(v)
                    and require("wicker_combat_gear").CanSpend(h,cage)
                    and core:IsValid() and core.PARENT==v and core:HasTag("gestaltcapturable")
                    and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==cage
            end
            require("wicker_combat_revenant").Arm(c,actor,v,cage,action)
            h.submit(action)
            return true
        end
    end
    return false,"preparing the cage",.1,"combat_cooldown"
end

function Response.Committed(h)
    local survivor=TheWorld.components and TheWorld.components.wicker_survivor
    local c=survivor and survivor.commitment
    if c and c.revenantStep then return require("wicker_combat_revenant").Work(h,c) end
    if c and c.atriumStep then return require("wicker_combat_fuelweaver").Work(h,c) end
    if c and c.moonStep then return require("wicker_combat_champion").Work(h,c) end
    if c and c.key=="wagboss_robot" then return require("wicker_combat_wag").Work(h,c,armorUp) end
    if c and c.key=="crabking" then return require("wicker_combat_crabking").Work(h,c) end
    if c and c.key=="malbatross" then return require("wicker_combat_malbatross").Work(h,c) end
    if c and c.key=="sharkboi" then return require("wicker_combat_frostjaw").Work(h,c) end
    if c and c.key=="towers" then return require("wicker_combat_towers").Work(h,c) end
    if c and (c.key=="bat_boss" or c.key=="bat_boss_shadow") then return require("wicker_combat_bat").Work(h,c) end
    if c and (c.key=="rocky_boss" or c.key=="rocky_boss_shadow") then return require("wicker_combat_rock").Work(h,c) end
    if c and (c.key=="worm_boss" or c.key=="worm_boss_shadow") then return require("wicker_combat_worm").Work(h,c) end
    if c and (c.key=="toadstool" or c.key=="toadstool_dark") then return require("wicker_combat_toad").Work(h,c) end
    if c and c.key=="daywalker2" then return require("wicker_combat_scrappy").Work(h,c,armorUp) end
    if c and c.key=="daywalker" then return require("wicker_combat_daywalker").Work(h,c,armorUp) end
    if c and c.key=="beequeen" then return require("wicker_combat_beequeen").Work(h,c,armorUp) end
    if c and c.key=="dragonfly" then return require("wicker_combat_dragonfly").Work(h,c,armorUp) end
    if c and (c.key=="stalker_forest" or c.key=="stalker") then
        return require("wicker_combat_stalker").Work(h,c,armorUp)
    end
    if c and c.key=="klaus" then return require("wicker_combat_klaus").Work(h,c,armorUp) end
    if c and c.key=="minotaur" then return require("wicker_combat_guardian").Work(h,c,armorUp) end
    if c and c.key=="chess" then return require("wicker_combat_chess").Work(h,c,armorUp) end
    local Live=require("wicker_commitment_live")
    local finale=Live.Finale()
    if finale then
        if not finale:IsValid() then return false end
        local profile=require("wicker_combat_profiles").Get(finale)
        local script=profile and profile.commit
        if script and script.finale=="stomp" then return stomp(h,finale) end
        return false,"waiting for the boss to finish",.5,"combat_cooldown"
    end
    local v=Live.Boss()
    if not (v and v:IsValid()) or v.components.health:IsDead() then return false end
    -- Keep both slots covered. A broken single piece during a volley
    -- exposes her to an entire raw hit before the next attack window.
    local p=Duel().Profile(v)
    if p and p.twins then
        return require("wicker_combat_twins").Work(h,v,TheWorld.components.wicker_survivor.commitment,armorUp)
    end
    if (v.prefab=="shrouden" or v.prefab=="charlie_boss") and Live.SeekingCover(v) then
        if Duel().ShadowRetreat(h,v) or armorUp(h,v) then return true end
        -- Do not approach a distant boss while withdrawing.
        if h.actor:IsNear(v,p.keep) then return Duel().KeepOff(h,v,p,p.keep) end
        return false,"waiting for a safe meal",.15,"combat_cooldown"
    end
    if p and p.commit and p.commit.capture and v.sg then
        local state=v.sg.currentstate.name
        if state=="death_lunar" or state=="death_lunar_loop" then return captureCore(h,v,c) end
    end
    local move=p and require("wicker_combat_profiles").Move(v,p)
    if not (move and move.boostAfter) and armorUp(h,v) then return true end
    if (v.prefab=="shrouden" or v.prefab=="charlie_boss") and v.sg and v.sg:HasStateTag("spawning")
        and not move then
        local shadow=require("wicker_combat_shadow")
        if Duel().Heal(h,v,p) or shadow.Ration(h,v) or shadow.Repair(h,v,require("wicker_combat_gear").CanSpend) then return true end
        return false,"waiting for the arena boss to emerge",.2,"combat_cooldown"
    end
    local acted,why,delay,signal=Combat.Work(h,v)
    if acted or signal then return acted,why,delay,signal end
    if Response.BossGuard(h,v) then return true end
    if not p then return false end
    return Duel().KeepOff(h,v,p,p.keep or 12)
end

-- Beside the Guide holder (follow or stand-by): a creature they are
-- fighting near her post is joined, a boss included, instead of the raid
-- retreat (a dragonfly at a walled arena: the player leads, she helps).

-- A boss with a playbook within 30 of her.
nearBoss=function(actor,summon)
    -- The ordinary Warg has no epic tag. Check the actual follower
    -- relationship before looking for an epic summoner near the actor.
    local follower=summon and summon.components and summon.components.follower
    local leader=follower and follower.leader
    if leader and leader.prefab=="warg" and leader:IsValid() and not leader.components.health:IsDead()
        and actor:IsNear(leader,15) and Duel().Profile(leader) then return leader end
    if summon and summon.prefab=="hound" and not leader then
        local mark=require("wicker_combat_targets").HuntTarget()
        if mark and mark.prefab=="warg" and mark:IsValid() and not mark.components.health:IsDead()
            and require("wicker_combat_profiles").PackIntruder(actor,mark,summon) then return mark end
    end
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,summon and 15 or 30,{"epic","_combat"},{"INLIMBO"})) do
        if not v.components.health:IsDead() and Duel().Profile(v)
            and (not summon or require("wicker_combat_profiles").Own(v,summon)
                or v.prefab=="mutatedwarg" and require("wicker_combat_profiles").PackIntruder(actor,v,summon)) then return v end
    end
end

-- Near a boss, the best head and body armor against its hit go on before
-- it comes to her (the duel only swaps armor once she fights).
armorUp=function(h,boss)
    local actor=h.actor
    local Gear=require("wicker_combat_gear")
    local enemy=boss.components.combat
    local raw=enemy:CalcDamage(actor,enemy:GetWeapon()) or 0
    if raw<=0 then return false end
    local inv=actor.components.inventory
    local items=Gear.Items(h)
    local head=inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    local dark=TheWorld:HasTag("cave") or TheWorld.state.isnight
    local twins=boss.prefab=="twinofterror1" or boss.prefab=="twinofterror2"
    -- Glow berries free the head but occupy no slot. Only a worn
    -- light amulet prevents putting body armor back over the chest.
    local keepBody=twins and Gear.GlowAmulet(inv:GetEquippedItem(EQUIPSLOTS.BODY))
    local glowBody=keepBody
        or dark and (boss.prefab=="beequeen" or boss.prefab=="beeguard" or boss.prefab=="daywalker" or boss.prefab=="daywalker2") and require("wicker_combat_shadow").Lit(actor)
    local protected=dark and not glowBody and Gear.DarkHelm(actor,head)
    local champion=boss.prefab=="alterguardian_phase1" or boss.prefab=="alterguardian_phase2" or boss.prefab=="alterguardian_phase3"
    if dark and not glowBody and (champion or boss.prefab=="alterguardian_phase1_lunarrift" or boss.prefab=="eyeofterror" or boss.prefab=="minotaur" or boss.prefab=="klaus" or boss.prefab=="dragonfly" or boss.prefab=="beequeen" or boss.prefab=="beeguard" or boss.prefab=="daywalker" or boss.prefab=="daywalker2" or boss.prefab=="stalker" or twins or boss.HasTag and boss:HasTag("shadowchesspiece")) and not protected and not require("wicker_dark").Moonlit(actor) then
        protected=Gear.ChaseLamp(actor,head)
        if not protected then
            local lamp=inv:FindItem(function(i) return Gear.ChaseLamp(actor,i) and Gear.CanSpend(h,i) end)
            if lamp then
                local picker=actor.components.playeractionpicker
                local action=h.findAction(picker:GetInventoryActions(lamp,false),ACTIONS.EQUIP)
                    or h.findAction(picker:GetInventoryActions(lamp,true),ACTIONS.EQUIP)
                if action then
                    action.wickerStep="BOSS_LAMP"
                    h.submit(action)
                    return true
                end
            end
        end
    end
    if champion and not protected and (not dark or require("wicker_dark").Moonlit(actor))
        and require("wicker_combat_champion").WeatherHat(h) then protected=true end
    local arena=(boss.prefab=="shrouden" or boss.prefab=="charlie_boss") and boss.IsInArena and boss:IsInArena()
    local glow=arena and require("wicker_combat_shadow").Lit(actor)
    if glow and (not head or head.prefab~="voidclothhat") then
        -- Never replace a sound helmet with a nearly spent set piece.
        -- Otherwise ArmorBySlot puts the old one back on the next tick.
        local cover=Gear.Absorbs(head,boss,enemy:GetWeapon(),raw)
        for _,item in ipairs(items) do
            if item.prefab=="voidclothhat" and item.components.armor and item.components.armor.condition>0
                and Gear.Swappable(actor,item) and Gear.Absorbs(item,boss,enemy:GetWeapon(),raw)>=cover-.5 then
                local picker=actor.components.playeractionpicker
                local a=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EQUIP)
                    or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EQUIP)
                if a then
                    a.wickerStep="BOSS_HELM"
                    h.submit(a)
                    return true
                end
            end
        end
    end
    if dark and not glowBody and not protected and not glow and (arena or not actor:IsInLight()) then
        for _,item in ipairs(items) do
            if Gear.DarkHelm(actor,item) then
                local picker=actor.components.playeractionpicker
                local a=h.findAction(picker:GetInventoryActions(item,false),ACTIONS.EQUIP)
                    or h.findAction(picker:GetInventoryActions(item,true),ACTIONS.EQUIP)
                if a then
                    a.wickerStep="BOSS_HELM"
                    h.submit(a)
                    return true
                end
            end
        end
    end
    for slot,best in pairs(Gear.ArmorBySlot(actor,boss,items,raw,enemy:GetWeapon())) do
        local worn=inv:GetEquippedItem(slot)
        if not (protected and slot==EQUIPSLOTS.HEAD or keepBody and slot==EQUIPSLOTS.BODY)
            and not require("wicker_combat_movement").Snaps(h,boss,best.item) and best.item~=worn and best.n>Gear.Absorbs(worn,boss,enemy:GetWeapon(),raw)+.5 then
            local picker=actor.components.playeractionpicker
            local a=h.findAction(picker:GetInventoryActions(best.item,false),ACTIONS.EQUIP)
                or h.findAction(picker:GetInventoryActions(best.item,true),ACTIONS.EQUIP)
            if a then
                a.wickerStep="BOSS_ARMOR"
                h.submit(a)
                return true
            end
        end
    end
    return false
end

-- On stand-by or follow: armor on and out of a near boss's moves.
function Response.BossGuard(h,boss)
    boss=boss or nearBoss(h.actor)
    return boss~=nil and (Duel().Guard(h,boss) or armorUp(h,boss))
end

function Response.Beside(h)
    local s=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local post=s and (s.standby or s.follow)
    if not post or post.defend then return false end
    local Assist=require("wicker_combat_assist")
    local player=Assist.Player(post.user)
    if not Assist.Usable(player) then return false end
    local anchor=s.standby and Vector3(post.x,0,post.z) or player:GetPosition()
    local acted,why,delay,signal=Assist.Work(h,player,anchor,nil,Response.BossGuard)
    if acted or signal then return acted,why,delay,signal end
    -- Nothing of theirs to join within the leash. Unless something is on
    -- her (the pursuit and raid logic then decide), she keeps to the post
    -- the player chose, or to the player, instead of the raid's retreat
    -- (a stand-by trial ran 80 from the post after a wandering dragonfly).
    local actor=h.actor
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,16,{"_combat"},{"INLIMBO","player","FX"})) do
        if v.components.combat.target==actor and not (v.components.health and v.components.health:IsDead()) then return false end
    end
    local near=s.standby and 1.5 or 6
    if p:DistSq(anchor)<=near*near then return false,"守在原地 / Holding her post",.5,"combat_cooldown" end
    local a=s.standby and BufferedAction(actor,nil,ACTIONS.WALKTO,nil,anchor) or BufferedAction(actor,player,ACTIONS.WALKTO)
    a.wickerStep="BESIDE_HOLDER"
    a.wickerBeside=true
    a.validfn=function() return (s.standby or s.follow)==post end
    h.submit(a)
    return true
end

-- Burning beside a creature that calming ends (an enraged dragonfly sets
-- the ground alight and hits for 300 at 7 speed): calm it first when it is
-- safe, before the walk out of the flames that it would catch (round r2:
-- killed on the fire escape). Nothing when there is nothing to calm.
function Response.Fire(h)
    if h.duelCalm then
        local busy,left=Duel().Committed(h)
        if busy then return false,"calming it",math.max(FRAMES,left),"combat_cooldown" end
    end
    local owner=TheWorld.components.wicker_survivor
    local c=owner and owner.commitment
    if c and c.key=="dragonfly" and require("wicker_combat_dragonfly").Fire(h,c) then return true end
    local v=h.actor._wickerPursuer or h.duel and h.duel.v
    if not v then return false end
    local duel=Duel()
    if duel.Calm(h,v) then return true end
    -- Not yet safe to calm: keep dodging it rather than walk out of the
    -- flames in a line it catches.
    if duel.NeedsCalm(h,v) then return Combat.Work(h,v) end
    return false
end

-- Pond animals (frogs, mosquitoes). raidLight() is the survival worker's
-- raid lighting step and intent() the pond work she was doing (farm water),
-- both owned by their tasks and asked for here in the original order.
function Response.Pond(h,animal,home,raidLight,intent)
    local Pond=require("wicker_pond_threat")
    local Group=require("wicker_combat_group")
    -- Frogs on her: a pack, or a rain frog (it cannot be outrun, hopping 8,
    -- and a frog rain keeps dropping more) is fought, not fled.
    local grouped,acted,why,delay,signal=Combat.Group(h,Pond.RainFrog(animal) and 1 or 2)
    if grouped and (acted or signal) then return acted,why,delay,signal end
    local pressed=animal and Pond.Pressed(h.actor)
    if not pressed and raidLight and raidLight() then return true end
    local work=animal and intent and intent()
    -- A rain frog with idle frogs around is walked away from, not fought:
    -- each hit calls five more (Group.Recruits).
    local recruits=Pond.RainFrog(animal) and Group.Recruits(animal)>0
    if not grouped and animal and not recruits and (work or animal.components.combat and animal.components.combat.target==h.actor) then
        local hit,reason,wait,cue=Combat.Encounter(h,animal,work)
        if hit or cue then return hit,reason,wait,cue end
    end
    local moved,reason,wait,cue=Retreat.PondEscape(h,home)
    if moved or not recruits then return moved,reason,wait,cue end
    -- No lane clear of every frog in a frog rain: standing still and waiting
    -- is the worst choice (group round g5, 35 frogs: 62 bites, dead in 97 s),
    -- and fighting calls five more per hit (round g6: dead in 32-70 s). Keep
    -- walking along the leg that passes fewest frogs.
    if Group.EvadeWork(h,"frog",require("wicker_combat_gear").Cane(h)) then return true end
    -- Nowhere to walk: fight the frogs on her rather than stand.
    h.groupStayUntil=GetTime()+8
    grouped,acted,why,delay,signal=Combat.Group(h,1)
    if grouped and (acted or signal) then return acted,why,delay,signal end
    return moved,reason,wait,cue
end

return Response
