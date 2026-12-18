-- Boss commitment window (E01). Once a scripted boss fight opens, the
-- Guide's new orders wait as candidates until the fight is won, the
-- script withdraws her, or she dies. A forced move and the first recall
-- still act at once. Pure data: no entities, no actions, so the state is
-- saved as it stands and a reload re-observes the current stage.
local Commitment={Limit=6,FLOOR=.20,SUCCESSOR=20,LOST=60}

function Commitment.Active(owner)
    return owner and owner.commitment or nil
end

-- What a fight may not start without. Every unmet item is returned, so a
-- caller can report all of them at once.
--   facts.heal    health restored by the food she carries
--   facts.weapon  a melee weapon is at hand
--   facts.armor   armor is at hand
--   facts.phase   "day", "dusk" or "night"
--   facts.lit     she carries or stands by a light source
--   facts.exit    the retreat leg to the exit point is passable
--   facts.health  her health share (nil: not checked); she opens a fight
--                 only well above the retreat line, or she would withdraw
--                 and re-engage in a loop (fixture: five binds in 14 s)
function Commitment.Check(owner,spec,facts)
    local failed={}
    local o=owner.playerOrder
    local queued=owner.orderQueue and #owner.orderQueue>0
    if owner.moveOrder or owner.standby or owner.follow or queued
        or o and not (spec.order and o.id==spec.order and not o.cancel) then
        failed[#failed+1]="pending orders"
    end
    if (facts.heal or 0)<(spec.heal or 0) then failed[#failed+1]="supplies" end
    if not facts.weapon or spec.armor and not facts.armor then failed[#failed+1]="equipment" end
    local phases=spec.phases or {day=true,dusk=true,night=true}
    if not phases[facts.phase] or (facts.phase=="night" or facts.cave) and not (facts.lit or facts.darkHelm) then
        failed[#failed+1]="time"
    end
    if not facts.exit then failed[#failed+1]="retreat route" end
    if facts.health and facts.health<(spec.floor or Commitment.FLOOR)+.4 then failed[#failed+1]="health" end
    return #failed==0,failed
end

function Commitment.Begin(owner,spec,at,now)
    local chain=spec.chain or {spec.boss}
    local stage=1
    for i,name in ipairs(chain) do if name==spec.boss then stage=i end end
    local c={boss=chain[stage],chain=chain,stage=stage,x=at and at.x,z=at and at.z,
        floor=spec.floor or Commitment.FLOOR,order=spec.order,key=spec.key or chain[1],
        exit=spec.exit,waiting={},since=now or 0,seen=now or 0}
    owner.commitment=c
    return c
end

function Commitment.Floor(c)
    return c and c.floor or Commitment.FLOOR
end

-- Room for one more candidate: the fight's own queue counts too.
function Commitment.Accepts(owner)
    local c=owner.commitment
    local queued=owner.orderQueue and #owner.orderQueue or 0
    return c~=nil and #c.waiting+queued<Commitment.Limit
end

function Commitment.Defer(owner,order)
    local c=owner.commitment
    c.waiting[#c.waiting+1]=order
    return #c.waiting
end

-- Stand-by, hold and follow keep only the latest request. false clears
-- the setting at release; nil leaves it alone.
function Commitment.DeferControl(owner,kind,value)
    local c=owner.commitment
    c.control=c.control or {}
    if kind=="standby" then c.control.standby,c.control.follow=value,false
    elseif kind=="follow" then c.control.follow,c.control.standby=value,false
    elseif kind=="end_standby" then c.control.standby=false
    elseif kind=="end_follow" then c.control.follow=false end
end

-- A second recall withdraws the newest candidate, never one already done.
function Commitment.Withdraw(owner)
    local c=owner.commitment
    return c and table.remove(c.waiting) or nil
end

-- The next stage of the chain appeared: bind it. Not a victory.
function Commitment.Advance(c,name,at,now)
    for i=c.stage+1,#c.chain do
        if c.chain[i]==name then
            c.stage,c.boss=i,name
            if at then c.x,c.z=at.x,at.z end
            c.awaiting,c.seen=nil,now or c.seen
            return true
        end
    end
    return false
end

function Commitment.Final(c)
    return c.stage>=#c.chain
end

-- Ends the window. Returns the candidates in arrival order and the latest
-- deferred control; the caller hands them to the real queue.
function Commitment.Release(owner,reason,now)
    local c=owner.commitment
    if not c then return end
    owner.commitment=nil
    owner.lastCommitment={boss=c.boss,key=c.key,stage=c.stage,reason=reason,time=now}
    return c
end

-- Saved as is; the live boss is bound again by observation after a load.
function Commitment.Load(c)
    if type(c)~="table" or type(c.chain)~="table" then return nil end
    c.waiting=c.waiting or {}
    c.reobserve=true
    c.awaiting=nil
    return c
end

return Commitment
