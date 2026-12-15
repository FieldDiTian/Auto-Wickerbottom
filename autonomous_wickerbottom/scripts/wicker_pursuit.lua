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

function Pursuit.Active(actor,v)
    if not v or not v:IsValid() or Pursuit.Bird(v) or Pond.Kind(v) or v:HasTag("brightmare_gestalt") then return false end
    local c=v.components
    if not c.combat or c.health and c.health:IsDead() or c.sleeper and c.sleeper:IsAsleep()
        or c.freezable and c.freezable:IsFrozen() or require("wicker_brightshade").Frozen(v) then return false end
    local hit=v==actor._wickerLastAttacker and actor._wickerHitTime or -math.huge
    local now=GetTime()
    if c.combat.target~=actor and now-hit>=2 then return false end
    local d=actor:GetPosition():Dist(v:GetPosition())
    local knight=Pursuit.Knight(v)
    local limit=knight and TUNING.YOTH_KNIGHT_FLEE_RADIUS or v==actor._wickerPursuer and RETAIN or Pursuit.range
    if d>limit then return false end
    local watch=actor._wickerPursuitWatch or setmetatable({},{__mode="k"})
    actor._wickerPursuitWatch=watch
    local w=watch[v]
    if not w or hit>w.hit or d<w.closest-2 or knight and (not w.pos or w.pos:DistSq(v:GetPosition())>4) then
        watch[v]={since=now,closest=d,hit=hit,pos=knight and v:GetPosition() or nil}
        return true
    end
    return now-w.since<STALEMATE
end

return Pursuit
