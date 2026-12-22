-- Local growls and live giants can interrupt work before the bot takes a hit.
-- Store only positions and world time; native entities are observed again on load.
local Raid={}
local timers={deerclops="deerclops_timetoattack",bearger="bearger_timetospawn"}
local wreckers={deerclops=true,mutateddeerclops=true,bearger=true,mutatedbearger=true}
local epic={"epic"}
local exclude={"INLIMBO","FX","playerghost"}
local quiet=12

local function now()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end

function Raid.RegisterWarnings(add)
    for kind in pairs(timers) do
        local function onSpawn(fx)
            if TheWorld.ismastersim then
                -- Both vanilla spawners position the sound proxy after SpawnPrefab.
                fx:DoTaskInTime(0,function(v)
                    TheWorld:PushEvent("wicker_giant_warning",{kind=kind,point=v:GetPosition()})
                end)
            end
        end
        for level=1,4 do add(kind.."warning_lvl"..level,onSpawn) end
    end
    add("antlion_sinkhole",function(inst)
        if not TheWorld.ismastersim then return end
        local function track(v)
            if v.collapsetask then
                local holes=TheWorld._wickerCollapsingGround or {}
                TheWorld._wickerCollapsingGround=holes
                holes[v]=true
            end
        end
        inst:ListenForEvent("startcollapse",track)
        inst:DoTaskInTime(0,track) -- OnLoad resumes an in-progress collapse directly.
    end)
end

local function remember(owner,kind,origin,home)
    owner.retreat=owner.retreat or {}
    local st=owner.retreat
    st.raid=st.raid or {originX=origin.x,originZ=origin.z,guardHome=home~=nil}
    st.raid.kind=kind
    return st.raid
end

function Raid.Hear(actor,home,event)
    local timer=event and timers[event.kind]
    if not timer or not event.point then return false end
    local here=actor:GetPosition()
    -- Same area as the stock spawners' warning speech to nearby players.
    local range=2*PLAYER_CAMERA_SEE_DISTANCE
    if here:DistSq(event.point)>range^2 and (not home or home:DistSq(event.point)>range^2) then return false end
    local owner=TheWorld.components.wicker_survivor
    local raid=remember(owner,event.kind,home or event.point,home)
    local worldTimer=TheWorld.components.worldsettingstimer
    local left=worldTimer and worldTimer:GetTimeLeft(timer)
    -- Native sounds repeat at most nineteen seconds apart during a warning.
    raid.warnUntil=math.max(raid.warnUntil or 0,now()+(left and math.min(left,60) or 20))
    raid.lastSeen=now()
    return true
end

function Raid.Destructive(v)
    if not v or not v.components or not v.components.health or not v:HasTag("epic") or not v:IsValid() or v.components.health:IsDead() then return false end
    if wreckers[v.prefab] then return true end
    local target=v.components.combat and v.components.combat.target
    return target and target:IsValid() and (target:HasTag("player") or target:HasTag("structure"))
end

local function segmentGap(from,to,p)
    local dx,dz=to.x-from.x,to.z-from.z
    local f=math.max(0,math.min(1,((p.x-from.x)*dx+(p.z-from.z)*dz)/math.max(.01,dx*dx+dz*dz)))
    return p:Dist(Vector3(from.x+f*dx,0,from.z+f*dz))
end

local function near(point,range)
    local closest,distance
    for _,v in ipairs(TheSim:FindEntities(point.x,0,point.z,range,epic,exclude)) do
        if Raid.Destructive(v) then
            local d=point:DistSq(v:GetPosition())
            if d<=range^2 and (not closest or d<distance) then closest,distance=v,d end
        end
    end
    return closest
end

-- The forest spawner tracks real network players. Other survivors near its
-- current target can be hit even if their own userid was never selected.
local function fissures(here,center,visit)
    local spawner=TheWorld.components.sinkholespawner
    if not spawner then return end
    for _,wave in ipairs(spawner.targets) do
        local p=wave.pos
        if p and (wave.next_warning or wave.next_attack) and
            (here:DistSq(p)<30^2 or center and center:DistSq(p)<35^2) then visit(p,14) end
    end
    -- Collapsing fissures have NOCLICK. Old sunken turf only slows movement.
    for v in pairs(TheWorld._wickerCollapsingGround or {}) do
        if v:IsValid() and v.collapsetask then
            local p=v:GetPosition()
            if here:DistSq(p)<25^2 or center and center:DistSq(p)<32^2 then visit(p,TUNING.ANTLION_SINKHOLE.RADIUS+2) end
        else TheWorld._wickerCollapsingGround[v]=nil end
    end
end

function Raid.FissureHazards(scene)
    fissures(scene.here,nil,function(p,r)
        scene.hazards[#scene.hazards+1]={pos=p,radius=r}
        scene.cracks[#scene.cracks+1]={pos=p,radius=r}
    end)
end

function Raid.Observe(actor,home)
    local owner=TheWorld.components.wicker_survivor
    local st=owner.retreat
    local raid=st and st.raid
    local here=actor:GetPosition()
    local center=raid and Vector3(raid.originX,0,raid.originZ) or home
    local boss=near(here,raid and 29 or 24)
    local worksite=raid and raid.guardHome and center or home
    if not boss and worksite then boss=near(worksite,48) end
    if not boss and home and home~=worksite and home:DistSq(worksite)>4 then boss=near(home,48) end
    if not boss and raid and raid.bossX then
        -- The giant may be between the two scan circles on the return path.
        local p=Vector3(raid.bossX,0,raid.bossZ)
        local known=near(p,30)
        if known then
            p=known:GetPosition()
            if known.components.combat and known.components.combat.target==actor or
                home and segmentGap(here,home,p)<=24 then boss=known end
        end
    end
    local crack
    fissures(here,worksite,function(p) crack=p end)
    if boss then
        raid=remember(owner,boss.prefab,center or here,home)
        local p=boss:GetPosition()
        raid.bossX,raid.bossZ=p.x,p.z
        raid.lastSeen=now()
    elseif crack then
        raid=remember(owner,"antlion sinkholes",center or crack,home)
        raid.lastSeen=now()
    end
    if not raid then return end
    local t=now()
    if t<raid.lastSeen then raid.warnUntil,raid.lastSeen=nil,t end
    -- Once the mother dies, her chicks immediately inherit her
    -- attacker. The old raid cooldown sent the survivor 40 units away
    -- even with all five already pursuing her. A live giant, fissure
    -- or separate warning still takes precedence.
    if not boss and not crack and raid.kind=="moose" and t>(raid.warnUntil or 0) then
        -- A distant brood can take longer to reach her than it takes to
        -- run out of rod range. Confirm the death at the last sighting
        -- while still in melee range, even before the chicks arrive.
        if raid.bossX then
            local last=Vector3(raid.bossX,0,raid.bossZ)
            for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,8,{"moose"},exclude)) do
                if v.prefab=="moose" and v.components.health and v.components.health:IsDead()
                    and v:GetPosition():DistSq(last)<=3^2 then
                    owner.retreat.raid=nil
                    return
                end
            end
        end
        for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,24,{"mossling"},exclude)) do
            if v.mother_dead and v.components.combat and v.components.combat.target==actor
                and v.components.health and not v.components.health:IsDead() then
                owner.retreat.raid=nil
                return
            end
        end
    end
    if not boss and t>math.max(raid.warnUntil or 0,raid.lastSeen)+quiet then
        owner.retreat.raid=nil
        return
    end
    owner.retreat.lastDanger=t
    return {id="giant_raid",tier=4,urgency=99,eta=2,home=home,
        center=center or Vector3(raid.originX,0,raid.originZ),boss=boss,
        reason=boss and raid.kind.." near the survivor or hearth" or crack and "targeted Antlion ground collapse" or
            t<=(raid.warnUntil or 0) and raid.kind.." warning" or "check the base after the giant raid"}
end

function Raid.AllowsApproach(plan,from,to)
    if not to or from:DistSq(to)<=2^2 then return true end
    local center=plan.center
    if segmentGap(from,to,center)<math.min(PLAYER_CAMERA_SEE_DISTANCE+16,from:Dist(center))-.5 then return false end
    local boss=plan.boss
    if boss and boss:IsValid() then
        local p=boss:GetPosition()
        return segmentGap(from,to,p)>=math.min(18,p:Dist(from))-.3
    end
    return true
end

-- A spawn is about one camera diagonal from the selected player. Stage farther
-- than that from the hearth, leave space for the boss and protect other players.
function Raid.Exposure(scene,p,center)
    local loss=math.min(0,center:Dist(p)-(PLAYER_CAMERA_SEE_DISTANCE+16))
    local function clearance(set,radius)
        local gap=math.huge
        for _,v in ipairs(set) do gap=math.min(gap,p:Dist(v)) end
        return math.min(0,gap-radius)
    end
    -- ReleaseHassler acquires a vanilla structure within 40 of its target player.
    loss=loss+clearance(scene.protected,45)+clearance(scene.inhabitants,18)
    for _,b in ipairs(scene.giants) do loss=loss+math.min(0,p:Dist(b)-30) end
    for _,v in ipairs(scene.cracks) do loss=loss+math.min(0,p:Dist(v.pos)-v.radius-3) end
    return loss
end

return Raid
