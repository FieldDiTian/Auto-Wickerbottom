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
-- that to a moving creature with its body active: a physics body moved under
-- another entity and back keeps animating and swinging but no longer moves.
-- Only a giant is woken that way, with its body switched off, an enemy
-- lying in her own yard, and a shadow
-- hand: born asleep at her fire, it could not finish vanishing at dawn and
-- drained 57 sanity a minute from her for days (E05). A gestalt sent for a
-- corpse is born asleep too. It never flew off when she lit the corpse, and
-- the giant rose out of the fire (E05). Creatures a woken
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

-- Two hounds of a past wave stayed asleep in the middle of the yard for
-- days. Neither could come for her, and every chest near them was closed
-- to her as dangerous (E05).
local function yardIntruder(v)
    local hearth=v:HasTag("hostile") and TheWorld and TheWorld.components and TheWorld.components.wicker_hearth
    local o=hearth and hearth.origin
    if not o then return false end
    local x,_,z=v.Transform:GetWorldPosition()
    -- A hound in a registered plot stayed motionless through twelve
    -- days of farm work until a wildfire selected it. The camera still
    -- limits wake-up, and the roads between separate plots stay wild.
    local range=require("wicker_home_range")
    return (x-o.x)^2+(z-o.z)^2<=range.StorageRadius^2 or range.InExtension({x=x,z=z})
end

-- An entity takes over the state of the one it is attached to and keeps it.
local function follow(parent,v)
    local x,y,z=v.Transform:GetWorldPosition()
    local angle=v.Transform:GetRotation()
    -- A raider that arrives on the camera boundary can be asleep before she
    -- closes in: she stood 370 s beside a sleeping Deerclops until her light
    -- ran out. It has a moving body, so take the stock steps for a creature
    -- put in a pack and dropped: body off, attach, detach, body on, teleport.
    local body=not stationary(v) and v.Physics
    if body then body:SetActive(false) end
    v.entity:SetParent(parent.entity)
    -- Falling asleep may be its cue to leave the world.
    if not v:IsValid() then return true end
    v.Transform:SetPosition(parent.entity:WorldToLocalSpace(x,y,z))
    v.entity:SetParent(nil)
    if not v:IsValid() then return true end
    v.Transform:SetPosition(x,y,z)
    if body then
        body:SetActive(true)
        body:Teleport(x,y,z)
    end
    v.Transform:SetRotation(angle)
    return true
end

local function wakeStationary(actor,v)
    if v.entity:GetParent() or not v.Transform or not (stationary(v) or v:HasTag("epic") or v:HasTag("shadowhand")
        or v.prefab=="corpse_gestalt" or yardIntruder(v)) then return false end
    return follow(actor,v)
end

-- With no client connected the engine never puts a giant she has left behind
-- back to sleep. A Deerclops roamed on 600 away, and four days into spring it
-- came back for her, where a player's would have gone for good (E05). Beyond a
-- client's own radius it goes to sleep like the ground it stands on.
Presence.SLEEP_DISTANCE=64
-- Some wake again at once (a Treeguard did, every second for a day): try
-- each a few times, far apart, and then leave it be.
Presence.SLEEP_RETRY,Presence.SLEEP_TRIES=30,4
local function settle(actor)
    local now=GetTime and GetTime() or 0
    for v,state in pairs(actor._wickerGiants or {}) do
        if not v:IsValid() or v:IsAsleep() then actor._wickerGiants[v]=nil
        elseif state.tries<Presence.SLEEP_TRIES and now>=state.at and not owned(v) and not v:IsInLimbo() and not v.entity:GetParent() and not actor:IsNear(v,Presence.SLEEP_DISTANCE) then
            state.tries,state.at=state.tries+1,now+Presence.SLEEP_RETRY
            local x,y,z=v.Transform:GetWorldPosition()
            for _,bed in ipairs(TheSim:FindEntities(x,y,z,40,nil,exclude)) do
                if bed~=v and bed~=actor and bed.entity and bed.Transform and bed:IsAsleep() and stationary(bed)
                    and not bed.entity:GetParent() then
                    v.entity:SetCanSleep(true)
                    follow(bed,v)
                    break
                end
            end
            local slept=not v:IsValid() or v:IsAsleep()
            -- Its own rule for leaving runs when it falls asleep.
            if not slept and v.WantsToLeave and v:WantsToLeave() then v:PushEvent("entitysleep") end
            print(string.format("[Wickerbot] GIANT_SLEEP %s asleep=%s gone=%s",tostring(v.prefab),tostring(slept),tostring(not v:IsValid())))
        end
    end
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
            if v:HasTag("epic") then
                actor._wickerGiants=actor._wickerGiants or setmetatable({},{__mode="k"})
                actor._wickerGiants[v]={tries=0,at=0}
            end
            if woken<Presence.WAKE_PER_PERIOD and v:IsAsleep() and wakeStationary(actor,v) then woken=woken+1 end
        end
    end
    release(actor)
    actor._wickerNearby=nearby
    settle(actor)
    if not actor._wickerWatchingSleep then
        actor._wickerWatchingSleep=true
        actor:ListenForEvent("onremove",release)
    end
end

return Presence
