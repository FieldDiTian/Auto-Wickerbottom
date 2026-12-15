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
-- the survival-first stance with a creature she outruns, no kit, odds the
-- duel estimate rejects, or a creature with no playbook that she is not
-- hunting. Neither layer calls the other, so a change to the escape cannot
-- reorder the fight, and a new playbook cannot start a walk.
local Combat=require("wicker_combat")
local Retreat=require("wicker_retreat")
local Response={}

-- A pursuer. light(h) is the survival worker's own lighting step: in unsafe
-- dark a declined fight or a failed escape turns to light first.
local function Duel() return require("wicker_combat_duel") end
local nearBoss -- a boss with a duel profile within 30 (below)

function Response.Pursuit(h,threat,home,light)
    local function dark() return light and require("wicker_dark").Unsafe(h.actor) end
    local acted,why,delay,signal=Combat.Work(h,threat)
    if not acted and signal and dark() then return light(h) end
    if acted or signal then return acted,why,delay,signal end
    -- Chased by its summons (a crystal warg's howl hounds) beside a boss
    -- she fights: stay on the boss, circling it, rather than run off (a
    -- raid retreat took her 46-270 away from the Guide holder).
    local boss=nearBoss(h.actor)
    if boss and boss~=threat and h.actor:IsNear(boss,15) then
        acted,why,delay,signal=Combat.Work(h,boss)
        if acted or signal then return acted,why,delay,signal end
        if Response.BossGuard(h) then return true end
        if threat:HasTag("hound") and Duel().Profile(threat) then
            acted,why,delay,signal=Duel().Work(h,threat,Combat.DuelKit)
            if acted or signal then return acted,why,delay,signal end
        end
    end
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
    if not (threat and boss and boss:IsValid() and Duel().Profile(boss)) then return false end
    if threat==boss then return Combat.Work(h,threat) end
    if require("wicker_combat_profiles").Own(boss,threat) and h.actor:IsNear(boss,15) then
        local acted,why,delay,signal=Combat.Work(h,boss)
        if acted or signal then return acted,why,delay,signal end
        if Response.BossGuard(h) then return true end
    end
    return false
end

-- Beside the Guide holder (follow or stand-by): a creature they are
-- fighting near her post is joined, a boss included, instead of the raid
-- retreat (a dragonfly at a walled arena: the player leads, she helps).

-- A boss with a playbook within 30 of her.
nearBoss=function(actor)
    local x,_,z=actor.Transform:GetWorldPosition()
    for _,v in ipairs(TheSim:FindEntities(x,0,z,30,{"epic","_combat"},{"INLIMBO"})) do
        if not v.components.health:IsDead() and Duel().Profile(v) then return v end
    end
end

-- Near a boss, the best head and body armor against its hit go on before
-- it comes to her (the duel only swaps armor once she fights).
local function armorUp(h,boss)
    local actor=h.actor
    local Gear=require("wicker_combat_gear")
    local enemy=boss.components.combat
    local raw=enemy:CalcDamage(actor,enemy:GetWeapon()) or 0
    if raw<=0 then return false end
    local inv=actor.components.inventory
    for slot,best in pairs(Gear.ArmorBySlot(actor,boss,Gear.Items(h),raw,enemy:GetWeapon())) do
        local worn=inv:GetEquippedItem(slot)
        if best.item~=worn and best.n>Gear.Absorbs(worn,boss,enemy:GetWeapon(),raw)+.5 then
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
function Response.BossGuard(h)
    local boss=nearBoss(h.actor)
    return boss~=nil and (Duel().Guard(h,boss) or armorUp(h,boss))
end

function Response.Beside(h)
    local s=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local post=s and (s.standby or s.follow)
    if not post then return false end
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

-- A brightshade that one ice-staff shot freezes (frozen it cannot attack,
-- 10 s frozen and 10 s thawing, measured): freeze it rather than walk
-- round it. Six shots from nothing (resistance 6, 1 coldness a shot) puts
-- her inside its vines' reach for six swings, so only the last shot is
-- hers to take. shade may be a vine: its plant is the one that freezes.
function Response.Brightshade(h,shade)
    local Gear=require("wicker_combat_gear")
    local plant=shade and (shade.parentplant or shade.headplant and shade.headplant.parentplant or shade)
    if not plant or not plant:IsValid() or plant.prefab~="lunarthrall_plant" then return false end
    local f=plant.components.freezable
    if not f or f:IsFrozen() or plant.components.health:IsDead() then return false end
    local staff,cold=Gear.IceStaff(h)
    if not staff or f.coldness+cold<f:ResolveResistance() then return false end
    local actor=h.actor
    local inv=actor.components.inventory
    local a
    if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=staff then
        local picker=actor.components.playeractionpicker
        a=h.findAction(picker:GetInventoryActions(staff,false),ACTIONS.EQUIP)
            or h.findAction(picker:GetInventoryActions(staff,true),ACTIONS.EQUIP)
        if not a then return false end
        a.wickerStep="FREEZE_SHADE_EQUIP"
    else
        a=BufferedAction(actor,plant,ACTIONS.ATTACK)
        a.wickerStep="FREEZE_SHADE"
        a.wickerEffect=false
        -- A shot from the staff's range (8) lands inside the ground she
        -- keeps from it (its 12 plus clearance), as a duel's target does.
        a.wickerDuelTarget=plant
        a.wickerShadeShot=true
        local native=a.validfn
        a.validfn=function(act)
            if native and not native(act) then return false end
            return plant:IsValid() and not f:IsFrozen() and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==staff
        end
    end
    print(string.format("[Wickerbot] FREEZE_SHADE step=%s cold=%.1f resist=%.1f",a.wickerStep,f.coldness,f:ResolveResistance()))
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
    if animal and not recruits and (work or animal.components.combat and animal.components.combat.target==h.actor) then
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
