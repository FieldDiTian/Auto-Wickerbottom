-- One judgement of whether she needs her own light, shared by every
-- decision that puts light gear on or takes it off.
--
-- Only reliable outside light counts: daylight or a bright moon, and fixed
-- sources with known time left (a fire with fuel, a Scaled Furnace, a
-- battery lamp, a lamp left on the ground). Her own gear never counts, and
-- neither does a light that moves (another player's miner hat or torch, a
-- lamp someone carries): it can walk off at any moment. The darkness
-- monster's own rule, "is she in any light now", stays with Dark.Unsafe.
--
-- Putting light on and taking it off read the same answer:
--   * a task about to walk somewhere dark registers that walk (Equip); the
--     light stays on until she arrives or a minute passes;
--   * a light put on against darkness stays on for LASTING seconds;
--   * a light comes off only after the answer has been "not needed" for
--     IDLE seconds in a row, so a passing light cannot flip it.
local Gear=require("wicker_light_gear")
local Control={}

Control.LASTING=30
Control.IDLE=3
Control.WALK_LIMIT=60
local ARRIVED=4
local STALE=10 -- decisions run about once a second

local function dark() return require("wicker_dark") end

-- A walk that needs her light: until she reaches the target or point.
function Control.Request(actor,target,point)
    if not target and not point then return end
    actor._wickerLightFreeSince=nil
    actor._wickerLampWalk={target=target,point=point or target:GetPosition(),expires=GetTime()+Control.WALK_LIMIT}
end

function Control.Walking(actor)
    local walk=actor._wickerLampWalk
    if not walk then return false end
    local p=walk.target and walk.target:IsValid() and walk.target:GetPosition() or not walk.target and walk.point
    if not p or GetTime()>walk.expires or actor:GetPosition():DistSq(p)<=ARRIVED*ARRIVED then
        actor._wickerLampWalk=nil
        return false
    end
    return true
end

-- Light put on against darkness right here.
function Control.Hold(actor)
    actor._wickerDarkLampAt=GetTime()
end

local function holding(actor)
    local at=actor._wickerDarkLampAt
    return at~=nil and GetTime()-at<Control.LASTING
end

-- Reliable outside light at a point for the next `seconds`.
function Control.ReliableAt(actor,pos,seconds)
    local Dark=dark()
    return Dark.FixedLightAt(actor,pos,seconds)~=nil or Dark.ExternalEmitterAt(actor,pos)
end

-- Light all around her that her gear does not provide: daylight with time
-- to spare, a bright moon, a lit cave, or night vision from elsewhere.
local function ambient(actor)
    local vision=actor.components.playervision
    if vision and vision:HasNightVision() and not Gear.OwnNightVision(actor) then return true end
    return dark().Daylight(actor,require("wicker_light_budget").NightWindow)
end

-- Does she need light of her own here, now and for the walk she is on?
function Control.NeedOwn(actor)
    if ambient(actor) then return false end
    if Control.Walking(actor) then return true end
    return not Control.ReliableAt(actor,actor:GetPosition(),Control.LASTING)
end

-- May this worn light gear come off now?
function Control.Idle(actor,item)
    if not Gear.Is(item) then return false end
    -- Ignition uses a torch as a tool even in full daylight. The
    -- movement leg may temporarily replace the buffered LIGHT action.
    local owner=TheWorld and TheWorld.components and TheWorld.components.wicker_survivor
    local pending=owner and owner.actor==actor and owner.machine and owner.machine.pending
    if pending and pending.native=="LIGHT" and Gear.PackRank(item)==1 then return false end
    local now=GetTime()
    local last=actor._wickerLightCheckedAt
    actor._wickerLightCheckedAt=now
    if last and now-last>STALE then actor._wickerLightFreeSince=nil end
    -- Once daylight is measurable beyond her own flame there is no
    -- flicker to debounce. Keep the normal hold at night and underground.
    if Gear.PackRank(item)==1 and TheWorld and TheWorld.state and TheWorld.state.isday
        and not TheWorld:HasTag("cave") and dark().Daylight(actor,require("wicker_light_budget").NightWindow) then
        actor._wickerLightFreeSince=actor._wickerLightFreeSince or now
        return true
    end
    -- The hold guards against a fire that flickers out in the dark; in
    -- daylight there is nothing to guard.
    if Control.NeedOwn(actor) or holding(actor) and not ambient(actor) then
        actor._wickerLightFreeSince=nil
        return false
    end
    local since=actor._wickerLightFreeSince
    if not since then
        actor._wickerLightFreeSince=now
        return false
    end
    return now-since>=Control.IDLE
end

-- Swapping worn light for other gear is judged by Dark.NeedsEquippedLight,
-- which shares this module's gear rules (wicker_light_gear).

-- The one way a task puts light gear on for a walk.
function Control.Equip(house,lamp,target,point,valid,label)
    Control.Request(house.actor,target,point)
    return house:inventoryAction(lamp,ACTIONS.EQUIP,valid,label)
end

return Control
