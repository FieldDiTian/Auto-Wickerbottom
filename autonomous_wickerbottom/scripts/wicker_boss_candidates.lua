-- Optional openers. An incoming attacker and a marked Terrarium use
-- Runtime.Offer independently of mission progress.
local Candidates={}
-- The virtual room has no escape back to camp. During the entrance
-- animation the boss is still untargetable, but the player has already
-- crossed the threshold. Run the normal checks before a raid retreat
-- walks into a corner. Never infer this from a surface encounter.
local prepared=setmetatable({},{__mode="k"})
local function prepareArena(actor,Runtime,refusedUntil)
    local map=TheWorld.Map
    if not (map and map.IsPointInCharlieBossArena and actor.Transform
        and map:IsPointInCharlieBossArena(actor.Transform:GetWorldPosition())) then return end
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,30,{"_combat"})) do
        if (v.prefab=="shrouden" or v.prefab=="charlie_boss") and v:IsInArena()
            and v.sg:HasStateTag("spawning") and Runtime.Spec(v)
            and not prepared[v] and (refusedUntil[v] or 0)<=GetTime() then
            local ok=Runtime.Engage(actor,v)
            if ok then prepared[v]=true else refusedUntil[v]=GetTime()+1 end
            return
        end
    end
end

-- Once loaded, Arrived must also see departures to reset its latch.
local wag
local function arrived(actor,arena)
    local station=arena and arena.workstation
    if not station then return end
    if not wag and station:IsValid() and actor:IsNear(station,12) then wag=require("wicker_combat_wag") end
    return wag and wag.Arrived(actor,arena)
end

function Candidates.Update(s,actor,Runtime,refusedUntil)
    local stage=s.missionStage
    local arena=TheWorld.components.wagpunk_arena_manager
    if arrived(actor,arena) then
        stage=require("wicker_mission").Update(true)
    end
    if stage and stage.status=="active" and (stage.node=="shadow_S031" or stage.node=="shadow_S035"
        or stage.node=="shadow_S036" or stage.node=="shadow_S037" or stage.node=="shadow_S038")
        and (refusedUntil[actor] or 0)<=GetTime() then
        if Runtime.OpenAtrium(actor) then return end
        refusedUntil[actor]=GetTime()+5
    end
    -- C072 may already be satisfied by the orb in her pack,
    -- leaving C073 active while the device still needs that orb.
    if stage and stage.status=="active" and (stage.node=="celestial_C071" or stage.node=="celestial_C073")
        and (refusedUntil[actor] or 0)<=GetTime() then
        if Runtime.OpenMoonDevice(actor) then return end
        refusedUntil[actor]=GetTime()+5
    end
    if stage and stage.status=="active" and stage.node=="celestial_C058"
        and actor:GetCurrentPlatform() and (refusedUntil[actor] or 0)<=GetTime() then
        if Runtime.OpenCrabKing(actor) then return end
        refusedUntil[actor]=GetTime()+10
    end
    if stage and stage.status=="active" and stage.node=="side_custom_bc32889bd51659f486cb30d84ffb5d80"
        and actor:GetCurrentPlatform() and (refusedUntil[actor] or 0)<=GetTime() then
        if Runtime.OpenMalbatross(actor) then return end
        refusedUntil[actor]=GetTime()+10
    end
    -- Optional Guide task "Trade for a Bootleg". Proximity to an
    -- unmarked pond alone never authorizes a new boss fight.
    if stage and stage.status=="active" and stage.node=="side_custom_82e02a1693615b31be9de89ef90a58ce" then
        local m=TheWorld.components.sharkboimanager
        local hole=m and m.arena and m.arena.fishinghole
        if hole and actor:IsNear(hole,12) and (refusedUntil[hole] or 0)<=GetTime() then
            if Runtime.OpenFrostjaw(actor,true) then return end
            refusedUntil[hole]=GetTime()+5
        end
    end
    if stage and stage.status=="active" and stage.node=="celestial_C098" and arena
        and arena.wagboss and (refusedUntil[arena.wagboss] or 0)<=GetTime() then
        local spec=require("wicker_combat_revenant").Plan(actor,arena)
        if spec then
            if Runtime.Engage(actor,arena.wagboss,spec) then return end
            refusedUntil[arena.wagboss]=GetTime()+5
        end
    end
    if stage and stage.status=="active" and (stage.node=="celestial_C101" or stage.node=="celestial_C102") then
        local m=TheWorld.components.wagpunk_arena_manager
        if m and m.wagboss and (refusedUntil[m.wagboss] or 0)<=GetTime()
            and require("wicker_combat_wag").Prepared(actor,m) then
            local started,reasons=Runtime.OpenWag(actor)
            if started then return end
            if TheWorld._wickerDuelTrace then print("[Wickerbot] WAR declined",table.concat(reasons,",")) end
            refusedUntil[m.wagboss]=GetTime()+5
        end
    end
    prepareArena(actor,Runtime,refusedUntil)
    if not s.commitment and TheSim and TheWorld.HasTag and TheWorld:HasTag("cave") and actor.Transform then
        local x,_,z=actor.Transform:GetWorldPosition()
        local dirt=TheSim:FindEntities(x,0,z,30,{"worm_boss_dirt"},{"INLIMBO"})
        if not dirt[1] then return end
        local v,spec=require("wicker_combat_worm").Discover(actor,dirt)
        if v and not prepared[v] and (refusedUntil[v] or 0)<=GetTime() then
            if Runtime.Engage(actor,v,spec) then prepared[v]=true else refusedUntil[v]=GetTime()+5 end
        end
    end
end

return Candidates
