-- She plays as a real player: whatever a player can see stays awake. The
-- server's sleep radius follows network clients, and she has none, so on
-- her own she walked through a suspended world: spider dens never released
-- their spiders, monsters neither moved nor attacked, pig brains stood
-- still. Every entity within the camera's reach of her (PLAYER_CAMERA_SEE_
-- DISTANCE) is held awake while she is near and released once she leaves,
-- as a client's own sleep radius would.
-- The stock "can sleep" switch keeps an awake entity awake but does not
-- wake one already asleep (a spider den stayed asleep beside her). A
-- stationary one (a den, a structure, a plant: no physics or a static
-- body) is woken by attaching it to her for an instant and restoring its
-- exact place, as wicker_equipped_light does for fire lights. Never do
-- that to a moving creature: a physics body moved under another entity and
-- back keeps animating and swinging but no longer moves. Creatures a woken
-- den releases are born awake and stay so.
local Presence={}
Presence.PERIOD=1
local exclude={"INLIMBO","playerghost"}

-- Kept awake by its own owner (a deployed plow, a test prop): not ours to
-- release.
local function owned(v) return v._wickerAwake or v._wickerHold end

Presence.WAKE_PER_PERIOD=24

local function stationary(v)
    local ph=v.Physics
    return not ph or (ph.GetMass and ph:GetMass()==0)
end

local function wakeStationary(actor,v)
    if not v.Transform or v.entity:GetParent() or not stationary(v) then return false end
    local x,y,z=v.Transform:GetWorldPosition()
    local angle=v.Transform:GetRotation()
    v.entity:SetParent(actor.entity)
    v.Transform:SetPosition(actor.entity:WorldToLocalSpace(x,y,z))
    v.entity:SetParent(nil)
    v.Transform:SetPosition(x,y,z)
    v.Transform:SetRotation(angle)
    return true
end

local function release(actor)
    for v in pairs(actor._wickerNearby or {}) do
        if v:IsValid() and not owned(v) then v.entity:SetCanSleep(true) end
    end
    actor._wickerNearby=nil
end

function Presence.Update(actor)
    if not actor.Network or not actor.Transform then return end
    if actor:HasTag("playerghost") or actor.components.health:IsDead() then
        release(actor)
        return
    end
    local now=GetTime and GetTime() or 0
    if actor._wickerPresenceAt and now-actor._wickerPresenceAt<Presence.PERIOD then return end
    actor._wickerPresenceAt=now
    local previous=actor._wickerNearby
    local x,y,z=actor.Transform:GetWorldPosition()
    local nearby,woken={},0
    for _,v in ipairs(TheSim:FindEntities(x,y,z,PLAYER_CAMERA_SEE_DISTANCE,nil,exclude)) do
        if v~=actor and v:IsValid() and v.entity and not owned(v) then
            nearby[v]=true
            if previous then previous[v]=nil end
            -- Re-asserted each period: a module that let it sleep again
            -- (a finished boat trip) must not put it to sleep beside her.
            v.entity:SetCanSleep(false)
            if woken<Presence.WAKE_PER_PERIOD and v:IsAsleep() and wakeStationary(actor,v) then woken=woken+1 end
        end
    end
    release(actor)
    actor._wickerNearby=nearby
    if not actor._wickerWatchingSleep then
        actor._wickerWatchingSleep=true
        actor:ListenForEvent("onremove",release)
    end
end

return Presence
