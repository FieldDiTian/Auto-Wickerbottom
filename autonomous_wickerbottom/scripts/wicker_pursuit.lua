-- A combat target may stay set long after an animal has stopped following.
-- Use the same distance and progress checks for danger and the walk home.
local Pond=require("wicker_pond_threat")
local Pursuit={range=15}
local RETAIN=24
local STALEMATE=30

function Pursuit.Bird(v)
    return v and (v.prefab=="bird_mutant" or v.prefab=="bird_mutant_spitter")
end

-- Only hostile horsemen share targets. The whole group keeps chasing
-- while any one member is still inside the native flee radius.
function Pursuit.Knight(v)
    return v and v.prefab=="knight_yoth" and v:HasTag("hostile")
end

-- BLINK temporarily hides the player. Accept only a brief loss of
-- target, never a switch to another creature or an expired pursuit.
function Pursuit.Landing(actor)
    local landing=actor._wickerVargLanding
    if not landing then return end
    local v=landing.boss
    if GetTime()>=landing.expires or not v:IsValid() or v.components.health:IsDead()
        or not actor:IsNear(v,15) or v.components.combat.target and v.components.combat.target~=actor then
        actor._wickerVargLanding=nil
        return
    end
    return v
end

function Pursuit.Active(actor,v)
    if not v or not v:IsValid() or Pursuit.Bird(v) or Pond.Kind(v) or v:HasTag("brightmare_gestalt") then return false end
    local c=v.components
    if not c.combat or c.health and c.health:IsDead() or c.sleeper and c.sleeper:IsAsleep()
        or c.freezable and c.freezable:IsFrozen() or require("wicker_brightshade").Frozen(v) then return false end
    local hit=v==actor._wickerLastAttacker and actor._wickerHitTime or -math.huge
    local now=GetTime()
    -- A creature the Guide holder ordered hunted stays a pursuer between its
    -- bites once it has come after her: a tallbird drops her as a target
    -- after each one. Before that the hunt order opens on it (a pig never
    -- turns on her until struck).
    local hunted=v==actor._wickerPursuer and require("wicker_combat_targets").Hunted(v)
    local inTransit=actor._wickerVargLanding and Pursuit.Landing(actor)==v
    if c.combat.target~=actor and now-hit>=2 and not hunted and not inTransit then return false end
    local d=actor:GetPosition():Dist(v:GetPosition())
    local knight=Pursuit.Knight(v)
    local limit=knight and TUNING.YOTH_KNIGHT_FLEE_RADIUS or v==actor._wickerPursuer and RETAIN or Pursuit.range
    if d>limit then return false end
    local watch=actor._wickerPursuitWatch or setmetatable({},{__mode="k"})
    actor._wickerPursuitWatch=watch
    return Pursuit.Progress(actor,v,watch,d,now,hit,knight)
end

-- Raid arrivals use their own per-wave history. A distant lock must not
-- start or extend the close-range pursuit timer for the defender.
function Pursuit.Progress(actor,v,watch,d,now,hit,knight)
    local w=watch[v]
    -- The Terrarium brings the very same entity back. Its previous
    -- night's closest approach and 30-second timer are no longer live.
    if w and v.prefab=="eyeofterror" and v.sg and v.sg.currentstate.name=="flyback"
        and now-w.since>STALEMATE then w=nil end
    -- A windup aimed at her is an attack even when the duel dodges it: a
    -- flawless bearger duel otherwise read as a stalemate after 30 s.
    local swing=v==actor._wickerWindupBy and actor._wickerWindupTime or -math.huge
    if not w or hit>w.hit or swing>(w.swing or -math.huge) or d<w.closest-2
        or knight and (not w.pos or w.pos:DistSq(v:GetPosition())>4) then
        watch[v]={since=now,closest=d,hit=hit,swing=swing,pos=knight and v:GetPosition() or nil}
        return true
    end
    return now-w.since<STALEMATE
end

return Pursuit
