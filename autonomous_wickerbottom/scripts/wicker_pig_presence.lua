-- The server's sleep radius follows network clients. A village visited only
-- by the server-driven player still needs its stock pig brains to simulate.
local Presence={}
local exclude={"INLIMBO","playerghost"}
local pigs={"pig"}

-- The stock "can sleep" switch wakes the pig on the next update. Never
-- re-parent it to wake it faster: a physics body moved under another entity
-- and back keeps animating and swinging but no longer moves.
local function wake(actor,pig)
    pig.entity:SetCanSleep(false)
end

local function release(actor)
    for animal in pairs(actor._wickerNearbyPigs or {}) do
        if animal:IsValid() then animal.entity:SetCanSleep(true) end
    end
    actor._wickerNearbyPigs=nil
end

function Presence.Update(actor)
    if not actor.Network or not actor.Transform then return end
    if actor:HasTag("playerghost") or actor.components.health:IsDead() then
        release(actor)
        return
    end
    local previous=actor._wickerNearbyPigs
    local x,y,z=actor.Transform:GetWorldPosition()
    local nextPigs
    for _,pig in ipairs(TheSim:FindEntities(x,y,z,PLAYER_CAMERA_SEE_DISTANCE,nil,exclude,pigs)) do
        if pig.prefab=="pigman" and pig:IsValid() and not pig.components.health:IsDead()
            and (previous and previous[pig] or pig:IsAsleep()) then
            nextPigs=nextPigs or {}
            nextPigs[pig]=true
            if previous and previous[pig] then previous[pig]=nil else wake(actor,pig) end
        end
    end
    release(actor)
    actor._wickerNearbyPigs=nextPigs
    if nextPigs and not actor._wickerWatchingPigSleep then
        actor._wickerWatchingPigSleep=true
        actor:ListenForEvent("onremove",release)
    end
end

return Presence
