-- Read-only estimates choose a short defensive engagement. The stock
-- attack stategraph, combat component and armor still settle every hit.
local Combat={}
local Targets=require("wicker_combat_targets")
local Pursuit=require("wicker_pursuit")
local Gear=require("wicker_combat_gear")
local Access=require("wicker_brightshade_access")
local swappable,melee,canSpend=Gear.Swappable,Gear.Melee,Gear.CanSpend
local absorbs,received,chooseWeapon,armorFor=Gear.Absorbs,Gear.Received,Gear.Weapon,Gear.ArmorFor
local groups={"spider","hound","pig","merm","rabbitman"}
local omit={"INLIMBO","FX","NOCLICK","playerghost"}

-- A beefalo is off limits while it is being tamed: any domestication, a
-- training plan on it (the home beefalo), a rider, a saddle or a bell
-- owner. A wild one that attacks her is fought like any creature.
function Combat.TamedBeefalo(v)
    local c=v.components
    local d=c.domesticatable
    if d and (d:IsDomesticated() or (d:GetDomestication() or 0)>0) then return true end
    local plan=c.wicker_beefalo_training
    if plan and plan.goal then return true end
    local ride=c.rideable
    if ride and (ride:IsBeingRidden() or ride.saddle~=nil) then return true end
    return v.GetBeefBellOwner~=nil and v:GetBeefBellOwner()~=nil
end

local function protected(actor,v)
    if Access.Blocked(actor,v) then return true end
    if v:HasTag("player") or actor.components.combat:IsAlly(v) then return true end
    if v:HasTag("beefalo") and Combat.TamedBeefalo(v) then return true end
    local follower=v.components.follower
    local leader=follower and follower:GetLeader()
    return leader and leader:HasTag("player")
end

local function liveEnemy(actor,v,hunting,pond,recentHound,bird,boss,queenGap)
    if not v or not v:IsValid() or protected(actor,v) or v:HasTag("brightmare_gestalt") then return false end
    local c=v.components
    if v.prefab=="pigman" and v:HasTag("werepig") and require("wicker_pig_claims").Protected(v) then return false end
    return c.health and not c.health:IsDead() and not c.health:IsInvincible() and c.combat and
        (bird or queenGap or c.combat.target==actor or Targets.Hunted(v) or Targets.Assisted(v)
            or not c.combat.target and (hunting and v.prefab=="pigman" and v:HasTag("werepig")
            or pond and (v.prefab=="frog" or v.prefab=="mosquito") or recentHound))
        and not (c.sleeper and c.sleeper:IsAsleep()) and not (c.freezable and c.freezable:IsFrozen())
        -- A profiled boss's splash (the Fuelweaver's 2-radius hit) is in its
        -- profile: refused for it, she never struck it once.
        and not c.damagereflect and not c.explosive and not c.combat.redirectdamagefn and (boss or not c.combat.areahitrange)
        and not v:HasOneOfTags("explosive","reflectdamage","electricdamage","alwaysblock")
        and (boss or not v:HasTag("epic"))
        and actor.components.combat:CanTarget(v)
end

local function isolated(actor,target)
    local p=actor:GetPosition()
    -- Beside the Guide holder the player is in the fight too: others on
    -- them (lavae at a dragonfly) do not make it a group fight of hers.
    local beside=Targets.Assisted(target)
    local hound=false
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,22,{"_combat"},omit)) do
        local c=v.components
        -- Its own followers (a crystal warg's howl hounds) are part of the
        -- duel, which deals with them (wicker_combat_duel Minion): refused,
        -- she stood by the warg looking for a way out and was killed.
        local profiles=require("wicker_combat_profiles")
        local own=profiles.Own(target,v) or v.prefab=="antlion" and profiles.FrozenHunt(actor,v,target)
            or profiles.Champion(target) and profiles.PackIntruder(actor,target,v)
            or profiles.SanityHorror(actor,target,v)
        if not hound and profiles.SurfaceHound(target) and profiles.PackIntruder(actor,target,v,true) then
            own,hound=true,true
        end
        if v~=actor and v~=target and not own and c.combat and c.health and not c.health:IsDead() and not protected(actor,v) then
            local enemy=c.combat.target
            if enemy==actor or enemy and enemy:HasTag("player") and not beside then
                if TheWorld._wickerDuelTrace then
                    print(string.format("[Wickerbot] ISOLATED %s by %s leader=%s d=%.2f",target.prefab,v.prefab,
                        tostring(c.follower and c.follower.leader and c.follower.leader.prefab),math.sqrt(actor:GetDistanceSqToInst(v))))
                end
                return false,v.prefab
            end
            if target:IsNear(v,12) then
                if target.prefab==v.prefab then return false,v.prefab end
                for _,tag in ipairs(groups) do if target:HasTag(tag) and v:HasTag(tag) then return false,v.prefab end end
            end
        end
    end
    return true
end

local function clearLine(actor,target)
    local a,b=actor:GetPosition(),target:GetPosition()
    -- Already in reach, the game's attack asks for no path. A shadow creature
    -- walks through the fence she stands against and hits her across it.
    local c=actor.components.combat
    local Nav=require("wicker_land_navigation")
    local offshore=Nav.Inland(a,b)~=a or Nav.Inland(b,a)~=b
    if (offshore or target.HasTag and target:HasTag("shadowcreature")) and c and c.attackrange
        and a:DistSq(b)<=(c.attackrange+target:GetPhysicsRadius(0))^2 then return true end
    return Nav.Clear(a,b,actor.components.locomotor.pathcaps)
end

local function swinging(actor,target)
    return target.sg and target.sg:HasStateTag("attack") and actor:GetDistanceSqToInst(target)<=target.components.combat:CalcHitRangeSq(actor)
end

-- The step to a bird is judged as her route planner judges it. A flock sat
-- across ground she keeps off: with only walls checked it stayed a target,
-- every attack was refused a route, and she stood there from 13 hunger until
-- she starved with 388 stone fruit in the yard (E05).
local function birdStep(actor,v)
    local a,b=actor:GetPosition(),v:GetPosition()
    local c=actor.components.combat
    local reach=(c and c.attackrange or 0)+(v.GetPhysicsRadius and v:GetPhysicsRadius(0) or 0)
    return a:DistSq(b)<=reach^2 or require("wicker_land_navigation").Leg(actor,a,b)
end

-- A Misshapen Bird sat 3 from the Brightshade the player keeps and spat at her
-- from 10 away. Out of bounds, it was never a target: it took her last 70
-- health in 16 s while she tidied the chests (E05). One blow kills it, and a
-- vine takes longer than that to come: in, strike, out, on the plant's far side.
local DASH_CLEAR,DASH_HEALTH,DASH_SECONDS=4.8,50,3
local function birdDash(actor,v)
    local Shade=require("wicker_brightshade")
    local p,q=actor:GetPosition(),v:GetPosition()
    local c=actor.components
    if v.components.combat.target~=actor or not Shade.Near(q) or c.health.currenthealth<DASH_HEALTH
        or #TheSim:FindEntities(q.x,0,q.z,7,{"lunarthrall_plant_vine_end"})>0 then return false end
    local d=p:Dist(q)
    local stand=d>2 and q+(p-q)*(2/d) or p
    local close=false
    Shade.VisitNearby(stand,14,function(plant)
        if plant.prefab~="lunarthrall_plant" or plant:GetPosition():Dist(stand)<DASH_CLEAR then close=true end
    end)
    return not close and require("wicker_land_navigation").Leg(actor,p,stand,true,nil,true)
end

-- The bird brain works a player skeleton on contact even without a
-- combat target. Only defend hammerable remains in the actual home.
local function remains(p,r,goal)
    local hearth=TheWorld.components and TheWorld.components.wicker_hearth
    local home=hearth and hearth:GetHome()
    if not home then return end
    local range=require("wicker_home_range")
    local best,dist
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,goal and r+p:Dist(goal) or r,{"playerskeleton","HAMMER_workable"},omit)) do
        local q=v:GetPosition()
        local d=q:DistSq(p)
        if (not dist or d<dist) and range.Contains(home,q,range.StorageRadius)
            and (not goal or require("wicker_raid").SegmentGap(p,goal,q)<r) then best,dist=v,d end
    end
    return best,dist
end

-- The initial hail wave and subsequent drops are centred on the player.
-- Allow for the native 12-unit spawn radius, sliding and the first hop.
-- Keep an exit through the far side of the ring open to other emergencies.
local buffer=22
function Combat.HailGuard(actor)
    if not TheWorld.state.islunarhailing or actor.components.hunger.current<20 then return end
    local bone=remains(actor:GetPosition(),buffer+4)
    return bone
end

function Combat.DrawFlock(h,bone,warmth)
    local actor=h.actor
    local p,q=actor:GetPosition(),bone:GetPosition()
    local dist=p:Dist(q)
    if dist>=buffer then
        -- Keep the whole approach outside the drop ring, even when both
        -- endpoints are safe. Otherwise the next wave can land on a grave.
        if warmth and actor.components.temperature and require("wicker_wetcold").Risk(actor,p,true) then
            local moved,why,delay,cue=warmth(h,nil,function(from,stand)
                return TheWorld.state.islunarhailing and bone:IsValid() and not remains(from,buffer,stand)
                    and require("wicker_dark").WorkAccess(actor,nil,stand)
            end)
            if moved~=nil then return moved,why,delay,cue end
        end
        return false,"waiting out lunar hail",.5,"combat_cooldown"
    end
    local nav=require("wicker_land_navigation")
    local dark=require("wicker_dark")
    local angle=math.atan2(p.z-q.z,p.x-q.x)
    for _,turn in ipairs({0,1,-1,2,-2,3,-3,4,-4}) do
        local a=angle+turn*math.pi/8
        local step=math.min(12,buffer+2-dist)
        local goal=p+Vector3(math.cos(a)*step,0,math.sin(a)*step)
        local function safe()
            local current=actor:GetPosition()
            return TheWorld.state.islunarhailing and bone:IsValid()
                and nav.Leg(actor,current,goal,true) and dark.WorkAccess(actor,nil,goal)
        end
        if not remains(goal,dist+.5) and safe() then
            local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
            walk.wickerStep="DRAW_FLOCK"
            walk.validfn=safe
            h.submit(walk)
            return true
        end
    end
    return false,"no safe step away from remains",.5,"combat_cooldown"
end

-- A Moonblind Crow or Misshapen Bird has only 10 native health. Let the
-- stock ATTACK close the gap, including with empty hands. Never follow a
-- distant combat lock or start a separate trip for gear.
function Combat.BirdTarget(actor,v)
    if not Pursuit.Bird(v) or not v:IsValid() or not v.components.combat
        or not actor:IsNear(v,Pursuit.range)
        or v.components.inventoryitem and v.components.inventoryitem.owner
        or actor.components.rider and actor.components.rider:IsRiding() then return false end
    local skip=actor._wickerBirdRetry
    if skip and skip[v] and GetTime()<skip[v] then return false end
    local bone=remains(v:GetPosition(),8)
    local locked=v.components.combat.target==actor
    local spitter=v.prefab=="bird_mutant_spitter"
    -- A distant melee bird can keep its lock while she reaches medicine.
    -- Only close contact, a shooter or a threatened grave justifies leaving
    -- recovery at the health floor.
    if not bone and not actor:IsNear(v,8) and (not locked or not spitter and Targets.AtFloor(actor.components.health)) then return false end
    local firing=locked and spitter and actor:IsNear(v,TUNING.MUTANT_BIRD_SPIT_RANGE or 10)
        and not (v.components.timer and v.components.timer:TimerExists("spit_cooldown"))
    return liveEnemy(actor,v,nil,nil,nil,true) and clearLine(actor,v) and (birdStep(actor,v) or birdDash(actor,v))
        and require("wicker_dark").WorkAccess(actor,v),bone,bone and 2 or firing and 1 or 0
end

local function skipBird(actor,v)
    actor._wickerBirdRetry=actor._wickerBirdRetry or setmetatable({},{__mode="k"})
    actor._wickerBirdRetry[v]=GetTime()+3
end

-- No health floor here. Lantern in hand by the night fire, each blow refused as
-- leaving the light, she was spat at from 125 health to 25; then the floor
-- stopped her for good, and she stood 24 s until the last spit (SV1). One blow
-- kills a bird, and nothing outruns its spit.
function Combat.ClearBird(h,v)
    local actor=h.actor
    local c=actor.components.combat
    if not Combat.BirdTarget(actor,v) then return false,"bird out of reach",.25,"combat_cooldown" end
    if c:InCooldown() then return false,"waiting for native attack cooldown",c:GetCooldown(),"combat_cooldown" end
    local w=c:GetWeapon()
    if w and (not melee(w) or not canSpend(h,w)) then
        local function canStow()
            return c:GetWeapon()==w and w.components.equippable and not w.components.equippable:ShouldPreventUnequipping()
                and not require("wicker_dark").NeedsEquippedLight(actor,w) and Combat.BirdTarget(actor,v)
        end
        if canStow() and h:inventoryAction(w,ACTIONS.UNEQUIP,canStow) then return true end
        skipBird(actor,v)
        return false,"keep current equipment",.25,"combat_cooldown"
    end
    local a=BufferedAction(actor,v,ACTIONS.ATTACK)
    a.wickerDuelTarget=v
    a.wickerCombat={target=v,weapon=w,unarmed=not w,bird=true}
    if not birdStep(actor,v) then
        a.wickerShadeFight=true
        actor._wickerHeapDash=GetTime()+DASH_SECONDS
        local function out() actor._wickerHeapDash=nil end
        a:AddFailAction(out)
        a:AddSuccessAction(out)
    end
    a.wickerEffect=false
    a.validfn=function()
        return c:GetWeapon()==w and (not w or canSpend(h,w)) and Combat.BirdTarget(actor,v)
    end
    h.submit(a)
    return true
end

local function singleStrikeKit(h,pig,field,intent)
    local actor=h.actor
    local c=actor.components
    if not liveEnemy(actor,pig,field,intent and intent.kind=="clear_pond",not field and Combat.Lingering(h)==pig)
        or field and not isolated(actor,pig) or not clearLine(actor,pig)
        or Targets.AtFloor(c.health) or c.health.takingfiredamage or c.rider and c.rider:IsRiding()
        or c.hunger and c.hunger:GetPercent()<.25 or c.sanity and c.sanity:GetPercent()<.25
        or c.temperature and (c.temperature:IsFreezing() or c.temperature:IsOverheating())
        or field and (not TheWorld.state.isday or TheWorld:HasTag("cave")) then return end
    local items=Gear.Items(h)
    local p=chooseWeapon(actor,pig,items,true,true,not field)
    if not p then return end
    local enemy=pig.components.combat
    local incoming,special=enemy:CalcDamage(actor,enemy:GetWeapon())
    if not incoming or incoming<=0 or special and next(special) then return end
    local raw=received(actor,pig,enemy:GetWeapon(),incoming)
    local protection,best,gear=Gear.BestArmor(actor,pig,items,raw,enemy:GetWeapon())
    local maximum=math.min(field and raw*.55 or 12,c.health.currenthealth*.16)
    if raw-math.max(best,protection)>maximum then return end
    p.equip=raw-protection>maximum and gear or p.weapon~=c.combat:GetWeapon() and p.weapon or nil
    p.cane=Gear.Cane(h)
    local duration=p.hits*(math.max(enemy.min_attack_period,c.combat.min_attack_period)+.5)+2
    local revert=pig.components.werebeast and pig.components.werebeast._reverttask
    if revert and GetTaskRemaining(revert)<duration then return end
    return p
end

-- Kit for a profiled duel (wicker_combat_duel): the weapon with the fewest
-- hits, and the incoming hit after the worn and the best carried armor.
local function duelKit(h,v,p,intercept)
    local actor=h.actor
    local c=actor.components
    -- Profiled bosses (bearger, dragonfly) carry per-move data for the duel.
    local gap=v.prefab=="spiderqueen" and require("wicker_combat_duel").QueenGap(h,v)
    if not liveEnemy(actor,v,nil,nil,nil,nil,p.boss,gap) then return nil,"not a live enemy" end
    if not intercept and not clearLine(actor,v) then return nil,"no clear line" end
    -- Burning beside a creature she is about to calm (an enraged dragonfly's
    -- flames) is part of that fight: the dodge holds until the calm.
    local burning=c.health.takingfiredamage and not (p.calm and p.calm(v))
    -- Freezing is no reason to refuse: in a fight it is mostly the boss's
    -- own, and brief (an armored deerclops's ring, a crystal warg's breath,
    -- Klaus's ice). Refused, she walked out each time she came in, and once
    -- stood still inside a regrown ring and froze for 50 s. A cold spell is
    -- left to survival's cold worker, which outranks a fight she can leave;
    -- its freezing damage is counted with the rest against her floor.
    if c.rider and c.rider:IsRiding() or burning
        or c.temperature and c.temperature:IsOverheating() and not require("wicker_climate").HeatFight(actor,v) then return nil,"her condition" end
    if p.class~="lock" and not Targets.Hunted(v) then
        local alone,other=isolated(actor,v)
        if not alone then return nil,"not isolated: "..tostring(other) end
    end
    local items=Gear.Items(h,true)
    local kit=p.queen and Gear.QueenShot(h,v) or p.volley and Gear.PipeShot(h,v)
        or p.boss and Gear.LongFight(actor,v,items,40) or not p.boss and chooseWeapon(actor,v,items,true,true,true,nil,40,false)
    -- During an actual pull a broken weapon does not end the chase.
    -- Finish the usable swings, then re-evaluate the native empty hand.
    if not kit and p.boss and require("wicker_raid_response").Holding(actor,v) then
        kit=chooseWeapon(actor,v,items,true,true,true,1,math.huge,false)
        if not kit and not c.combat:GetWeapon() then
            local damage=c.combat:CalcDamage(v,nil)
            -- Fists finish a fight; they do not carry one.
            if damage and damage>0 and v.components.health.currenthealth<=20*damage then
                kit={unarmed=true,damage=damage,hits=math.ceil(v.components.health.currenthealth/damage),
                    reach=c.combat.attackrange+v:GetPhysicsRadius(0)}
            end
        end
    end
    if not kit then return nil,"no weapon" end
    local enemy=v.components.combat
    local incoming,special=enemy:CalcDamage(actor,enemy:GetWeapon())
    if p.hazardDamage and (not incoming or incoming<=0) then incoming=p.hazardDamage() end
    if not incoming or incoming<=0 then return nil,"no incoming damage" end
    local raw=received(actor,v,enemy:GetWeapon(),incoming)
    local planar=special and special.planar or 0
    for k,x in pairs(special or {}) do if k~="planar" then raw=raw+x end end
    local worn,best,piece=Gear.BestArmor(actor,v,items,raw,enemy:GetWeapon(),planar)
    kit.hit=raw+planar-worn
    -- The committed response owns both slots in the trial room. A
    -- separate single-hit estimate was swapping away its Grue helmet
    -- every tick when a fresh hood had more durability left.
    if (p.queen or p.volley) and v.IsInArena and v:IsInArena()
        and require("wicker_commitment_live").Bound(v) then piece=nil end
    if piece and best>worn+.5 and not piece.components.equippable:IsEquipped() then kit.armor,kit.armored=piece,raw+planar-best end
    kit.cane=Gear.Cane(h)
    return kit
end

-- Kit for a group fight (wicker_combat_group): the weapon against the closest
-- creature, both armor slots (absorption does not stack, but two pieces of the
-- best grade halve the wear over a long fight), the hit each creature lands
-- through them, and the walking cane for long steps.
local function groupKit(h,list)
    local actor=h.actor
    local c=actor.components
    if c.rider and c.rider:IsRiding() or c.health.takingfiredamage then return nil,"her condition" end
    local near,nd
    for _,e in ipairs(list) do
        -- The group still tracks a recent barker while SGhound clears
        -- its target. Keep the kit, without granting a new attack.
        if not liveEnemy(actor,e.v,nil,nil,Pursuit.Taunting(actor,e.v),nil,e.p and e.p.boss) then return nil,"not a live enemy" end
        local d=actor:GetDistanceSqToInst(e.v)
        if not nd or d<nd then near,nd=e.v,d end
    end
    local items=Gear.Items(h)
    -- A spin can carry every chick past 16 while still in the
    -- engaged group. Keep the kit for the approach, not a longer reach.
    local range=near.prefab=="mossling" and require("wicker_combat_group").SCAN or 16
    local kit=chooseWeapon(actor,near,items,true,true,true,10,range)
    if not kit or kit.dart then return nil,"no weapon" end
    local worst=0
    for _,e in ipairs(list) do
        local enemy=e.v.components.combat
        local incoming=enemy:CalcDamage(actor,enemy:GetWeapon()) or 0
        worst=math.max(worst,received(actor,e.v,enemy:GetWeapon(),incoming))
    end
    local best=Gear.ArmorBySlot(actor,near,items,worst)
    kit.armor={}
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local b=best[slot]
        if b and b.n>0 then kit.armor[#kit.armor+1]=b.item end
    end
    -- The hit she takes now, through what she is wearing (the group director
    -- takes cheap bites only once the armor is on).
    local absorbed,left=0,0
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local worn=c.inventory:GetEquippedItem(slot)
        if worn and worn.components.armor then
            absorbed=math.max(absorbed,absorbs(worn,near,nil,worst)/math.max(1,worst))
            left=left+(worn.components.armor.condition or math.huge)
        end
    end
    kit.absorbed,kit.armorLeft=absorbed,left
    kit.hits={}
    for _,e in ipairs(list) do
        local enemy=e.v.components.combat
        local incoming=received(actor,e.v,enemy:GetWeapon(),enemy:CalcDamage(actor,enemy:GetWeapon()) or 0)
        kit.hits[e.v]=incoming*(1-absorbed)
    end
    kit.cane=Gear.Cane(h)
    kit.sleep=Gear.SleepBook(h)
    return kit
end
Combat.GroupKit=groupKit

-- Armor goes on before anything else, whether she then fights, dodges or runs:
-- putting it on takes no time. It used to wait for a frame with no bite coming,
-- and in a pack there is none. Twelve hounds took 90 health with two grass suits
-- in her pack before the first was on, and she died of the rest (SV1).
local function dress(h,list)
    local actor,inv=h.actor,h.actor.components.inventory
    local near,nd,worst=nil,nil,0
    for _,e in ipairs(list) do
        local enemy=e.v.components.combat
        local d=actor:GetDistanceSqToInst(e.v)
        if not nd or d<nd then near,nd=e.v,d end
        if enemy then worst=math.max(worst,received(actor,e.v,enemy:GetWeapon(),enemy:CalcDamage(actor,enemy:GetWeapon()) or 0)) end
    end
    if not near or worst<=0 or nd>16^2 then return end
    local best=Gear.ArmorBySlot(actor,near,Gear.Items(h),worst)
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local b=best[slot]
        if b and b.n>0 and inv:GetEquippedItem(slot)~=b.item then require("wicker_combat_movement").Equip(h,b.item) end
    end
    -- A weapon will displace the umbrella. Use a free head slot after
    -- armor selection, never replacing protection or an equipped light.
    local t=actor.components.temperature
    if t and t.rate and t.rate>0 and TheWorld.state.issummer and not inv:GetEquippedItem(EQUIPSLOTS.HEAD) then
        local hat=Gear.SummerHat(h)
        if hat then require("wicker_combat_movement").Equip(h,hat) end
    end
end
Combat.Dress=dress

-- Two or more profiled creatures on her: the group director, before any
-- single-creature routine (hounds and frogs otherwise refuse company).
function Combat.Group(h,min)
    local Group=require("wicker_combat_group")
    local list,unknown=Group.Engaged(h.actor)
    if #list>=2 then dress(h,list) end
    if #list>=(min or 2) and not unknown then
        for _,e in ipairs(list) do
            if e.p.arrival and e.v.sg and e.p.arrival[e.v.sg.currentstate.name]
                and e.v.components.health:IsInvincible() then
                return true,false,"waiting for landing",.15,"combat_cooldown"
            end
        end
        return true,Group.Work(h,list,groupKit)
    end
    Group.Release(h)
    return false
end

-- Can the Guide holder order her to hunt v? A creature that fights back,
-- is not hers or a player's, and has a playbook when it is a boss.
function Combat.Huntable(actor,v,assistMode)
    if not v or not v:IsValid() or v==actor or protected(actor,v) or v:HasTag("brightmare_gestalt") then return false,"protected" end
    local c=v.components
    if not (c.health and c.combat) or c.health:IsDead() or c.health:IsInvincible() then return false,"not a creature" end
    -- The angry Antlion deals damage through sand spikes. Use the same
    -- hazard source as duelKit, only for an assist on an active combatant.
    local p=require("wicker_combat_profiles").Get(v)
    if (c.combat.defaultdamage or 0)<=0 and not (assistMode=="duel" and p and p.hazardDamage
        and p.hazardDamage()>0) then return false,"harmless" end
    if v:HasTag("wall") or v:HasTag("structure") then return false,"structure" end
    if c.damagereflect or c.explosive or c.combat.redirectdamagefn
        or v:HasOneOfTags("explosive","reflectdamage","electricdamage","alwaysblock") then return false,"unsafe" end
    if v.prefab=="pigman" and v:HasTag("werepig") and require("wicker_pig_claims").Protected(v) then return false,"protected" end
    if v:HasTag("epic") and not assistMode and not (p and p.boss) then return false,"no playbook" end
    if not actor.components.combat:CanTarget(v) and not (c.sleeper and c.sleeper:IsAsleep()) then return false,"untargetable" end
    return true
end

-- The first move on a hunted creature that is not fighting her yet: her
-- best armor and weapon for it, then the stock ATTACK, which walks her in.
-- Once it answers, the duel or group director takes the fight.
local function openFight(h,v,valid,bare)
    local actor=h.actor
    local c=actor.components
    if c.rider and c.rider:IsRiding() then return false,"riding" end
    -- Far off (a boss wanders once it drops her): walk up to it first.
    -- A den stays where it is: one goal, and any way round to it (SV1).
    local rooted=v:HasTag("spiderden")
    local d=math.sqrt(actor:GetDistanceSqToInst(v))
    if d>30 and not rooted then
        local here,there=actor:GetPosition(),v:GetPosition()
        local goal=there+(here-there):GetNormalized()*12
        local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,goal)
        require("wicker_combat_movement").Equip(h,Gear.Cane(h))
        a.wickerStep="HUNT_APPROACH"
        a.wickerDuelTarget=v
        local issued=GetTime()
        a.validfn=function() return valid() and v:IsValid() and GetTime()-issued<4 end
        h.submit(a)
        return true
    end
    local items=Gear.Items(h)
    local plan=chooseWeapon(actor,v,items,true,true,true,20,40)
    if bare and (not plan or plan.dart) then plan={weapon=c.combat:GetWeapon()} end
    if not plan or plan.dart then return false,"no weapon" end
    local enemy=v.components.combat
    local raw=enemy:CalcDamage(actor,enemy:GetWeapon()) or 0
    local best=Gear.ArmorBySlot(actor,v,items,math.max(1,raw),enemy:GetWeapon())
    local gear
    for _,slot in ipairs({EQUIPSLOTS.BODY,EQUIPSLOTS.HEAD}) do
        local b=best[slot]
        -- To a far den she goes in her winter coat. In log armor from the door
        -- on, the walk was at once too cold to make, every morning (SV1).
        if not gear and b and b.n>0 and not (rooted and d>30) and not b.item.components.equippable:IsEquipped()
            and not require("wicker_amulet").Is(b.item) then gear=b.item end
    end
    if not gear and c.combat:GetWeapon()~=plan.weapon then gear=plan.weapon end
    local a
    if gear then
        local picker=c.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(gear,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(gear,true),ACTIONS.EQUIP)
        if not a then return false,"cannot equip" end
        a.wickerStep="HUNT_EQUIP"
    elseif c.combat:InCooldown() or v.prefab=="pigman" and v.sg and v.sg:HasStateTag("running") then
        -- Before the first hit a pig runs from nearby players. Let it stop
        -- at the end of that short run instead of driving it across the map.
        local delay=c.combat:InCooldown() and math.max(FRAMES,c.combat:GetCooldown()) or .25
        if h.wakeForDecision then actor:DoTaskInTime(delay,function()
            if valid() then h.wakeForDecision() end
        end) end
        return false,"waiting to open the fight",delay,"combat_cooldown"
    else
        a=BufferedAction(actor,v,ACTIONS.ATTACK)
        a.wickerStep="HUNT_STRIKE"
        a.wickerEffect=false
        a.wickerLongWay=rooted or nil
        -- The walk halts here, for her armor.
        a.wickerHalt=rooted and d>30 and 26 or nil
        a.wickerCombat={target=v,weapon=plan.weapon}
        local native=a.validfn
        a.validfn=function(act)
            if native and not native(act) then return false end
            return valid() and v:IsValid() and not v.components.health:IsDead()
                and not (v.prefab=="pigman" and v.sg and (v.sg:HasStateTag("running") or v.sg:HasStateTag("attack")))
                and c.combat:GetWeapon()==plan.weapon
        end
    end
    a.wickerDuelTarget=v
    h.submit(a)
    return true
end

function Combat.FedKit(h,pig)
    return singleStrikeKit(h,pig,true)
end

function Combat.Assess(h,target,intent)
    return require("wicker_combat_timing").Assess(h,target,intent,singleStrikeKit)
end

-- On leaving a bite the stock hound sometimes clears its own target as it
-- taunts. Keep the nearby animal in sight until the animation ends.
function Combat.Lingering(h)
    local duel=h.timedDuel
    local v=duel and duel.v
    if v and v.prefab=="hound" and v:IsValid() and not v.components.health:IsDead() and v.components.combat.target==nil
        and v.sg and v.sg.currentstate.name=="taunt" and duel.focused and GetTime()-duel.focused<3
        and h.actor:IsNear(v,10) then return v end
end

function Combat.Encounter(h,target,intent)
    return require("wicker_combat_timing").Work(h,target,intent,singleStrikeKit)
end

function Combat.Plan(h,target,hunting)
    local actor=h.actor
    local c=actor.components
    if h.huntWithdrawal and h.huntWithdrawal.target==target and GetTime()<h.huntWithdrawal.untilTime then return end
    if h.combatRetry and h.combatRetry.target==target and GetTime()<h.combatRetry.untilTime then return end
    if not liveEnemy(actor,target,hunting) or Targets.AtFloor(c.health) or c.rider and c.rider:IsRiding() or not clearLine(actor,target)
        or not isolated(actor,target) then return end
    if hunting and swinging(actor,target) then return end
    local items=Gear.Items(h)
    local plan=chooseWeapon(actor,target,items,hunting)
    if not plan then return end
    local enemy=target.components.combat
    local enemyWeapon=enemy:GetWeapon()
    if enemyWeapon and enemyWeapon.components.weapon and enemyWeapon.components.weapon.stimuli=="electric" then return end
    local damage,special=enemy:CalcDamage(actor,enemyWeapon)
    if not damage or damage<=0 then return end
    local extra=0
    for _,v in pairs(special or {}) do extra=extra+v end
    local armor,risk=armorFor(actor,target,items,plan.weapon,plan.hits,{damage=received(actor,target,enemyWeapon,damage),special=extra},hunting)
    if risk>c.health.currenthealth*(hunting and .16 or .28) then return end
    local gear=armor or (plan.weapon~=c.combat:GetWeapon() and plan.weapon)
    if gear then
        if swinging(actor,target) then return end
        return {equip=gear,weapon=plan.weapon}
    end
    if actor:GetDistanceSqToInst(target)<=plan.reach^2 and c.combat:CanAttack(target) then return {weapon=plan.weapon} end
    if hunting and c.combat:InCooldown() and not swinging(actor,target) and enemy:GetCooldown()>c.combat:GetCooldown()+.15 then
        return {wait=math.min(.5,c.combat:GetCooldown()),weapon=plan.weapon}
    end
    if hunting and actor:GetDistanceSqToInst(target)>plan.reach^2 and not c.combat:InCooldown() and not swinging(actor,target) then
        return {weapon=plan.weapon,approach=true}
    end
end

-- Only a missing tactic can authorize a generic opening. A director that
-- returns false without a reason still owns its refusal.
local NO_TACTIC={}
local function tactics(h,target,forHunt)
    if not target or not target:IsValid() then return false end
    if Targets.AtFloor(h.actor.components.health) then return false,"health floor" end
    if Access.IsShade(target) then
        if Access.Blocked(h.actor,target) then return false,"protected" end
        return require("wicker_combat_brightshade").Work(h,target)
    end
    local feeding=h.feedingHunt
    if not forHunt and feeding and feeding.pig==target then
        return feeding.work(h,target,feeding.context)
    end
    local guard=forHunt or h.werepigHunt and h.werepigHunt.pig==target and h.werepigHunt.guard
    if guard and not guard() then
        h.werepigHunt=nil
        h.huntWithdrawal={target=target,untilTime=GetTime()+8}
        return false
    end
    local hunting=type(guard)=="function"
    if not hunting then
        -- Bind assistance to the selected enemy before a group director
        -- can substitute a different target. Never start a solo ritual here.
        local mode=Targets.AssistMode(target)
        if mode and not Targets.Hunted(target) then
            if mode=="generic" then return false,NO_TACTIC end
            return require("wicker_combat_duel").Work(h,target,duelKit)
        end
        local grouped,acted,why,delay,signal=Combat.Group(h)
        if grouped then return acted,why,delay,signal end
        local timing=require("wicker_combat_timing")
        local duel=require("wicker_combat_duel")
        if timing.Kind(target) then
            if target.prefab=="pigman" and (h.manurePig==target or
                (require("wicker_pig_claims").Trip() or {}).pig==target) then return false end
            local acted,why,delay,signal=Combat.Encounter(h,target)
            if acted or signal or why then return acted,why,delay,signal end
            -- A lone hound the single-strike routine will not touch is a
            -- duel (its profile dodges the bite and trades in the gap):
            -- refused, she ran round the base for a whole minute with it
            -- on her heels (home round h1: 0 hits in 60 s, twice).
            if not (target.prefab=="hound" and duel.Profile(target)) then return false end
            -- Only a truly lone one: beside its pack the group logic and
            -- the escape keep their say (a pack of three cost 100 health
            -- with this fallback on).
            local x,_,z=target.Transform:GetWorldPosition()
            for _,o in ipairs(TheSim:FindEntities(x,0,z,20,{"hound"},{"INLIMBO"})) do
                if o~=target and not (o.components.health and o.components.health:IsDead()) then return false end
            end
        end
        if duel.Profile(target) then return duel.Work(h,target,duelKit) end
        -- Refused, one fire hound chased her round the base from noon to midnight
        -- and took 186 health, a lance in her pack the whole time (E05).
        local profile=require("wicker_combat_profiles").Get(target)
        if profile and profile.groupOnly then
            grouped,acted,why,delay,signal=Combat.Group(h,1)
            return acted or false,why or "a stranger beside it",delay,signal
        end
        if Targets.Hunted(target) or Targets.Assisted(target) then return false,NO_TACTIC end
    end
    local p=Combat.Plan(h,target,hunting)
    if not p then return false end
    if p.wait then return false,"waiting for native attack cooldown",p.wait,"combat_cooldown" end
    local actor=h.actor
    local a
    if p.equip and require("wicker_amulet").Is(p.equip) then return false
    elseif p.equip then
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(p.equip,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(p.equip,true),ACTIONS.EQUIP)
    elseif p.approach then
        local dest=target:GetPosition()
        local delta=actor:GetPosition()-dest
        local reach=math.max(.5,actor.components.combat:CalcAttackRangeSq(target)^.5-.3)
        a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,dest+delta:GetNormalized()*reach)
        a.wickerStep="APPROACH_WILD_WEREPIG"
    else a=BufferedAction(actor,target,ACTIONS.ATTACK) end
    if not a then return false end
    local enemyHealth=target.components.health.currenthealth
    a.wickerCombat={target=target,weapon=p.weapon,hunting=hunting}
    if not p.equip and not p.approach then a.wickerEffect=false end
    local native=a.validfn
    a.validfn=function(action)
        if native and not native(action) or guard and not guard() or Targets.AtFloor(actor.components.health) or not liveEnemy(actor,target,hunting)
            or target.components.health.currenthealth>enemyHealth or not clearLine(actor,target) or not isolated(actor,target) then return false end
        if p.equip then return not swinging(actor,target) and p.equip:IsValid() and p.equip.components.inventoryitem:GetGrandOwner()==actor
            and canSpend(h,p.equip) and swappable(actor,p.equip) end
        if p.approach then return not swinging(actor,target) end
        local c=actor.components.combat
        -- StartAttack starts the native cooldown before the damage frame.
        return c:GetWeapon()==p.weapon and canSpend(h,p.weapon) and actor:GetDistanceSqToInst(target)<=c:CalcHitRangeSq(target)
    end
    if guard and a.action==ACTIONS.ATTACK then
        target._wickerHuntedBy,target._wickerHuntUntil=h,GetTime()+3
    end
    h.submit(a)
    return true
end

-- The worker contract stays (acted, reason, delay, signal). Taking a step,
-- waiting on a signal and declining all end the decision. Only a Guide
-- target with no matching tactic reaches the stock opening attack.
-- A fruit fly does 5 damage, has 100 health and flies faster than she runs.
-- Below freezing she fled from one for 130 s, round and round the yard, with
-- 125 health at the start and none at the end (E05). Something that small on
-- its own is struck down with whatever is in her hand, at any health.
local PETTY_DAMAGE,PETTY_HEALTH=6,150
function Combat.Petty(actor,v)
    if not v or not v:IsValid() or v:HasTag("epic") or v:HasTag("player") then return false end
    local c=v.components
    if not (c.combat and c.health) or c.health:IsDead() or c.combat.target~=actor
        or (c.combat.defaultdamage or 0)<=0 or c.combat.defaultdamage>PETTY_DAMAGE or c.health.maxhealth>PETTY_HEALTH
        or require("wicker_combat_timing").Kind(v) or require("wicker_combat_profiles").Get(v) then return false end
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,o in ipairs(TheSim:FindEntities(x,0,z,14,{"_combat"},{"INLIMBO","player"})) do
        local oc=o~=v and o.components.combat
        if oc and oc.target==actor and (oc.defaultdamage or 0)>PETTY_DAMAGE then return false end
    end
    return (Combat.Huntable(actor,v))
end

function Combat.Work(h,target,forHunt)
    if not forHunt and Combat.Petty(h.actor,target) then
        return openFight(h,target,function() return Combat.Petty(h.actor,target) end,true)
    end
    local acted,why,delay,signal=tactics(h,target,forHunt)
    if acted or signal then return acted,why,delay,signal end
    if why~=NO_TACTIC then return false,why or "declined" end
    local ok,reason=Combat.Huntable(h.actor,target,Targets.AssistMode(target))
    if not ok then return false,reason end
    local hunted=Targets.Hunted(target)
    local function valid()
        if hunted then return Targets.Hunted(target) end
        return Targets.Assisted(target)
    end
    return openFight(h,target,valid)
end

Combat.Open=openFight

-- No way past the giant that hunts her, and no footing for a duel (its brood
-- is on her too): she stood 25 seconds under a spider queen waiting for a
-- route, every blow landing, a night sword in her pack (E05). With nowhere
-- to go the only way out is through it.
function Combat.Cornered(h,boss)
    local actor=h.actor
    local function valid()
        local c=boss:IsValid() and boss.components
        return c and c.combat and c.health and not c.health:IsDead() and c.combat.target==actor
            and actor:IsNear(boss,8) or false
    end
    if not valid() then return false end
    return openFight(h,boss,valid)
end

-- Short combat legs expire as an enemy moves or starts a windup. A cancelled
-- swing and an unconfirmed hit earn no credit. Leave explicit game errors,
-- path failures and repeated attempts without progress to normal recovery.
function Combat.Replan(h,a,ok,why)
    local target=a.wickerDuelTarget
    -- A rejected route normally parks a duel. In a flock that holds up
    -- every other target behind a single inaccessible bird.
    if not ok and a.wickerCombat and a.wickerCombat.bird and why==require("wicker_land_navigation").NoRoute then
        skipBird(h.actor,target)
        return "bird route blocked"
    end
    -- SGwilson.mine_recoil clears the buffered action before DoToolWork
    -- calls WorkedBy_Internal. Replan only on an actual vibration made
    -- by this actor. A missed hit still follows normal failure handling.
    if not ok and a.wickerStep=="PRISON_MINE" and a.target and a.target:IsValid()
        and a.target.prefab=="daywalker_pillar" and a.target:GetPrisoner()==target
        and a.target.components.workable.lastworker==h.actor and a.target:IsResonating() then
        return "pillar resonating"
    end
    if a.wickerStep=="HUNT_STRIKE" then
        if ok then
            h.missedOpening=nil
        elseif why=="expected change missing" then
            local last=h.missedOpening
            local count=last and last.target==target and last.count+1 or 1
            h.missedOpening={target=target,count=count}
            -- Walking is not progress if every strike still misses.
            if count%4==0 then return end
        end
    end
    local interrupted=a.wickerBlinkInterrupted and a.action==ACTIONS.BLINK and target
        and why=="native action failed" and require("wicker_commitment_live").Bound(target)
    if ok or not target or a.wickerRouteReason or a.wickerMissingEffect
        or (not interrupted and a.action~=ACTIONS.ATTACK and a.action~=ACTIONS.WALKTO) then
        h.combatStall=nil
        return
    end
    local reason
    if interrupted then
        reason="blink interrupted by hit"
    elseif why=="expected change missing" and a.action==ACTIONS.ATTACK then
        reason="strike not confirmed"
    elseif why=="target changed" or why=="native action failed" or why=="target removed" then
        reason=a.wickerReaim and "combat window changed" or "combat action cancelled"
    else
        h.combatStall=nil
        return
    end
    local stall=h.combatStall
    local now=GetTime()
    local pos=h.actor:GetPosition()
    if not stall or stall.target~=target or now-stall.last>2 or pos:DistSq(stall.pos)>=1 then
        stall={target=target,pos=pos,since=now}
        h.combatStall=stall
    elseif now-stall.since>=4 then
        h.combatStall=nil
        return
    end
    stall.last=now
    return reason
end

function Combat.Failed(h,action)
    if action.wickerCombat.bird then skipBird(h.actor,action.wickerCombat.target); return end
    if action.wickerDuelTarget then return end
    h.combatRetry={target=action.wickerCombat.target,untilTime=GetTime()+2}
end

function Combat.WatchHit(actor,action,wake)
    local expected=action.wickerCombat
    local launching=false
    local function started(_,data)
        if data and data.target==expected.target and data.weapon==expected.weapon and not data.projectile then
            launching=true
            if expected.pipe or expected.returning then
                expected.deadline=GetTime()+1.4
            end
        end
    end
    local function launched(_,data)
        if launching and data and data.attacker==actor and data.target==expected.target
            and data.projectile and (expected.pipe and data.projectile.prefab=="houndstooth_proj"
                or expected.returning and data.projectile._boomerang==expected.weapon) then
            expected.shot=data.projectile
            launching=false
        end
    end
    local function dropped(_,data)
        local shot=data and data.item
        if launching and shot and shot.prefab==expected.weapon.prefab then
            -- Native DropItem splits a single dart off a held stack before Throw.
            launching=false
            expected.shot=shot
            if expected.bomb then
                Gear.TrackBomb(actor,shot,expected.target)
                expected.deadline=GetTime()+1.5
                return
            end
            local speed=shot.components.projectile.speed
            expected.deadline=GetTime()+.4+math.sqrt(actor:GetDistanceSqToInst(expected.target))/math.max(1,speed)
        end
    end
    local function hit(_,data)
        local weapon=expected.weapon
        if expected.dart or expected.pipe or expected.returning then weapon=expected.shot end
        local matched=data and data.target==expected.target
        if expected.worm then
            -- Vanilla emits the real damage from the controller inside
            -- GetAttacked_Internal, then a second redirected proxy event.
            matched=data and data.target==expected.worm and expected.worm.components.combat.redirected_from==expected.target
        end
        if data and (weapon or expected.unarmed) and matched and data.weapon==weapon and data.from_doattack
            and not data.redirected and not action.wickerEffect and (data.damageresolved or 0)>0 then
            action.wickerEffect=true
            if expected.onConfirmed then expected.onConfirmed(data) end
            if (expected.dart or expected.pipe or expected.returning or expected.onConfirmed) and wake then wake() end
        end
    end
    if expected.bomb then
        -- Explosive:GetAttacked names the split bomb as the attacker.
        -- Matching the held stack or any nearby explosion is insufficient.
        local function blast(_,data)
            if not expected.shot or not data or data.attacker~=expected.shot or data.redirected
                or (data.damageresolved or 0)<=0 or action.wickerEffect then return end
            local e=data.attacker.components.explosive
            if not e or (e.pvpattacker or e.attacker)~=actor then return end
            action.wickerEffect=true
            if wake then wake() end
        end
        actor:ListenForEvent("onattackother",started)
        actor:ListenForEvent("dropitem",dropped)
        expected.target:ListenForEvent("attacked",blast)
        return function()
            actor:RemoveEventCallback("onattackother",started)
            actor:RemoveEventCallback("dropitem",dropped)
            expected.target:RemoveEventCallback("attacked",blast)
        end
    end
    actor:ListenForEvent("onhitother",hit)
    if expected.dart or expected.pipe or expected.returning then actor:ListenForEvent("onattackother",started) end
    if expected.pipe or expected.returning then expected.weapon:ListenForEvent("weapononprojectilelaunched",launched) end
    if expected.dart then actor:ListenForEvent("dropitem",dropped) end
    return function()
        actor:RemoveEventCallback("onhitother",hit)
        if expected.dart or expected.pipe or expected.returning then actor:RemoveEventCallback("onattackother",started) end
        if expected.pipe or expected.returning then expected.weapon:RemoveEventCallback("weapononprojectilelaunched",launched) end
        if expected.dart then actor:RemoveEventCallback("dropitem",dropped) end
    end
end

function Combat.Awaiting(actor,a,threat)
    local plan=a.wickerCombat
    if plan and plan.freezeUntil then
        local f=plan.target:IsValid() and plan.target.components.freezable
        a.wickerEffect=f and f:IsFrozen() or false
        return f and not a.wickerEffect and GetTime()<plan.freezeUntil
    end
    if plan and (plan.pipe or plan.returning or plan.bomb) then
        return plan.deadline and GetTime()<plan.deadline and not a.wickerEffect and plan.target==threat
            and plan.target:IsValid() and not plan.target.components.health:IsDead()
            and not plan.target.sg:HasStateTag("attack") and not Targets.AtFloor(actor.components.health)
    end
    -- The hound is usually not isolated. Once the dart has split, the
    -- nearest pursuer may be its leader again before the projectile lands.
    if plan and plan.arena and plan.dart then
        local v=plan.arena
        return not a.wickerEffect and plan.shot and plan.shot:IsValid() and GetTime()<plan.deadline
            and (threat==v or threat==plan.target) and v:IsValid() and not v.components.health:IsDead()
            and require("wicker_commitment_live").Bound(v) and require("wicker_combat_wag").DartWindow(v,actor)
            and plan.target:IsValid() and not plan.target.components.health:IsDead()
            and not Targets.AtFloor(actor.components.health)
    end
    if plan and plan.varg and plan.dart then
        return not a.wickerEffect and plan.shot and plan.shot:IsValid() and GetTime()<plan.deadline
            and (threat==plan.varg or threat==plan.target)
            and plan.varg:IsValid() and not plan.varg.components.health:IsDead()
            and plan.target:IsValid() and not plan.target.components.health:IsDead()
            and not Targets.AtFloor(actor.components.health)
    end
    -- A hive, prison or heap shot is aimed at an explicitly assigned individual. A
    -- neighbouring guard or the target falling asleep does not cancel
    -- a dart already in flight. WatchHit still requires the split dart
    -- and positive damage to this exact entity, within its deadline.
    if plan and plan.worm and plan.dart then
        return not a.wickerEffect and plan.shot and plan.shot:IsValid() and GetTime()<plan.deadline
            and require("wicker_commitment_live").Bound(plan.worm)
            and require("wicker_combat_worm").Linked(plan.target,plan.worm)
            and not Targets.AtFloor(actor.components.health)
    end
    if plan and (plan.hive or plan.prison or plan.scrap) and plan.dart then
        return not a.wickerEffect and plan.shot and plan.shot:IsValid() and GetTime()<plan.deadline
            and plan.target:IsValid() and not plan.target.components.health:IsDead()
            and require("wicker_commitment_live").Bound(plan.target)
            and not Targets.AtFloor(actor.components.health)
    end
    -- In a managed pair the closest threat may be the other twin or
    -- a hatchling. Keep the exact split projectile until impact/expiry.
    local twin=plan and (plan.twins or plan.chess) and plan.boss
    return plan and plan.dart and not a.wickerEffect and (twin or plan.target==threat or (plan.hunting or plan.pond) and not threat)
        and not Targets.AtFloor(actor.components.health) and liveEnemy(actor,plan.target,plan.hunting,plan.pond,nil,nil,plan.boss)
        and plan.shot and plan.shot:IsValid() and GetTime()<plan.deadline and (twin or isolated(actor,plan.target))
end

return Combat
