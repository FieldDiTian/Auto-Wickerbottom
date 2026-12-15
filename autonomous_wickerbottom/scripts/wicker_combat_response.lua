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
function Response.Pursuit(h,threat,home,light)
    local function dark() return light and require("wicker_dark").Unsafe(h.actor) end
    local acted,why,delay,signal=Combat.Work(h,threat)
    if not acted and signal and dark() then return light(h) end
    if acted or signal then return acted,why,delay,signal end
    acted,why,delay,signal=Retreat.Escape(h,threat,home)
    if not acted and dark() then return light(h) end
    return acted,why,delay,signal
end

-- The boss of a giant raid that hunts her (bearger, dragonfly): a duel when
-- it has a profile and her kit allows it. Nothing when the duel declines,
-- and the raid retreat takes over.
function Response.Boss(h,threat,boss)
    if threat and threat==boss and require("wicker_combat_duel").Profile(threat) then
        return Combat.Work(h,threat)
    end
    return false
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
