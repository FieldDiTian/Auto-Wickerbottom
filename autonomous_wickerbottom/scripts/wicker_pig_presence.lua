-- The server's sleep radius follows network clients. A village visited only
-- by the server-driven player still needs its stock pig brains to simulate.
local Presence={}
local exclude={"INLIMBO","playerghost"}
local pigs={"pig"}

local function wake(actor,pig)
    pig.entity:SetCanSleep(false)
    if not pig:IsAsleep() or actor:IsAsleep() or pig.entity:GetParent() or pig:GetCurrentPlatform() then return end
    -- SetCanSleep alone does not wake an already dormant network root. Hand
    -- it to the awake stock player and restore its world transform in the same
    -- call, before the physics or replication tick. The sleeper component still
    -- controls ordinary naps, nighttime behaviour and eating.
    local x,y,z=pig.Transform:GetWorldPosition()
    local rotation=pig.Transform:GetRotation()
    pig.entity:SetParent(actor.entity)
    pig.Transform:SetPosition(actor.entity:WorldToLocalSpace(x,y,z))
    pig.entity:SetParent(nil)
    pig.Transform:SetPosition(x,y,z)
    pig.Transform:SetRotation(rotation)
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
