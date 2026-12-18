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

function Response.Pursuit(h,threat,home,light)
    local function dark() return light and require("wicker_dark").Unsafe(h.actor) end
    if threat and threat.prefab=="eyeofterror_mini" then
        local acted,why,delay,signal=require("wicker_combat_twins").DayGuard(h,threat,armorUp)
        if acted or signal then return acted,why,delay,signal end
    end
    -- A summon belongs to its boss's duel. Select the fight once, before
    -- considering an escape. A nearby unrelated boss never gets a retry.
    local follower=threat and threat.components and threat.components.follower
    local boss
    if threat and (follower and follower.leader or threat.prefab=="mutatedhound" or threat.prefab=="hound") then
        boss=nearBoss(h.actor,threat)
    end
    local acted,why,delay,signal=Combat.Work(h,boss or threat)
    if not acted and signal and dark() then return light(h) end
    if acted or signal then return acted,why,delay,signal end
    local source=boss or threat
    if source and source.prefab=="shrouden" and Duel().ShadowRetreat(h,source) then return true end
    if boss and Response.BossGuard(h,boss) then return true end
    if TheWorld and TheWorld._wickerDuelTrace then
        print(string.format("[Wickerbot] PURSUIT escape threat=%s why=%s boss=%s d=%s",tostring(threat and threat.prefab),tostring(why),
            tostring(boss and boss.prefab),boss and string.format("%.1f",math.sqrt(h.actor:GetDistanceSqToInst(boss))) or "-"))
    end
    acted,why,delay,signal=Retreat.Escape(h,threat,home)
    if not acted and dark() then return light(h) end
    return acted,why,delay,signal
end

-- The boss of a giant raid that hunts her (bearger, dragonfly): a duel when
-- it has a profile and her kit allows it. Nothing when the duel declines,
-- and the raid retreat takes over.
-- Chased by the boss's own followers (a crystal warg's howl hounds), the
-- boss fight goes on: the duel strikes them down in reach (Duel.Minion).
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
        local acted,why,delay,signal=Combat.Work(h,threat)
        if boss.prefab=="deerclops" and TheWorld and TheWorld._wickerDuelTrace and not acted and not signal then
            print("[Wickerbot] DEER declined",why,boss.sg.currentstate.name)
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
        if not (protected and slot==EQUIPSLOTS.HEAD or keepBody and slot==EQUIPSLOTS.BODY) and best.item~=worn and best.n>Gear.Absorbs(worn,boss,enemy:GetWeapon(),raw)+.5 then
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
    if Response.BossGuard(h) then return true end
    local acted,why,delay,signal=Assist.Work(h,player,anchor)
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
    local Duel=require("wicker_combat_duel")
    local busy,left=Duel.Committed(h)
    if busy then return false,"calming it",math.max(FRAMES,left),"combat_cooldown" end
    local owner=TheWorld.components.wicker_survivor
    local c=owner and owner.commitment
    if c and c.key=="dragonfly" and require("wicker_combat_dragonfly").Fire(h,c) then return true end
    local v=h.actor._wickerPursuer or h.duel and h.duel.v
    if not v then return false end
    if Duel.Calm(h,v) then return true end
    -- Not yet safe to calm: keep dodging it rather than walk out of the
    -- flames in a line it catches.
    if Duel.NeedsCalm(h,v) then return Combat.Work(h,v) end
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
