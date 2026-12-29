local Need={}
Need.CALMS,Need.CRITICAL=12,.3

-- Ordinary recovery must not spend the next day's meals for a few
-- points of sanity. A book still short of its cost or a mind near
-- collapse can justify that trade. No household means a safety query
-- (for instance, a raid snack), not a self-meal decision.
function Need.Serving(actor,h,sanity,hunger)
    if sanity<=0 or hunger<0 then return false end
    if not h or sanity>=Need.CALMS then return true end
    local stomach,mind=actor.components.hunger,actor.components.sanity
    return stomach.max-stomach.current>=hunger*.5
        or mind:GetPercentWithPenalty()<Need.CRITICAL
        or h.bookSanityTarget~=nil and mind.current<h.bookSanityTarget
end

function Need.Deficit(actor,h)
    local stat=actor.components.sanity
    if not stat or stat.ignore or stat.inducedinsanity or stat.inducedlunacy
        or stat.IsLunacyMode and stat:IsLunacyMode() then return 0 end
    local book=h and h.bookSanityTarget
    if stat:GetPercentWithPenalty()>=.55 and not book and not (h and h.recoveringSanity) then return 0 end
    local max=stat:GetMaxWithPenalty()
    local target=math.min(max,book or 0)
    if stat:GetPercentWithPenalty()<.55 or h and h.recoveringSanity then target=math.max(target,max*.65) end
    return math.max(0,target-stat.current)
end

-- Cooked green caps and some sanity dishes cost a small amount of health.
-- Trips, team food and other needs keep their own stricter no-damage rule.
function Need.HealthBudget(actor,delta)
    if delta>=0 then return true end
    local c=actor.components
    local hp=c.health
    local loss=-delta*(c.eater.healthabsorption or 1)
    local waves=TheWorld.components and TheWorld.components.hounded
    return loss<=TUNING.HEALING_SMALL and hp.currenthealth-loss>=hp:GetMaxWithPenalty()*.65
        and not (c.combat and c.combat.target) and not (waves and (waves:GetWarning() or waves:GetAttacking()))
end

return Need
