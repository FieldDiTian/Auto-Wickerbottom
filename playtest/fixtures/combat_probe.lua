-- Combat timing probe. Run on a fresh smoke-mode server after SMOKE PASS.
-- The household brain is silenced; this script drives the server-controlled
-- Wickerbottom with stock BufferedActions only and logs what each creature
-- does frame by frame.
--
-- PROBE_CONFIG = {cases={"hound",...}, modes={"stand","brawl","react"},
--   delays={0,2,4,6}, attacks=12, limit=80, timescale=3, margin=1.2}
--
-- Modes
--   stand  she stands still and is healed after every hit: the creature's own rhythm
--   brawl  she attacks without dodging: does hitting it interrupt its attacks?
--   react  she attacks, and steps out the moment a danger state begins
--          (after `delay` frames): how many hits fit, and does the dodge work?
local cfg=PROBE_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local brain=a._wickerBrain
if brain then
    local noop=function() end
    brain.Tick,brain.RunTick,brain.Step,brain.WakeForDecision=noop,noop,noop,noop
end
a:ClearBufferedAction()
a.components.locomotor:Stop()

local function out(...)
    local parts={}
    for i=1,select("#",...) do
        local v=select(i,...)
        parts[#parts+1]=type(v)=="number" and string.format("%.3f",v) or tostring(v)
    end
    print("[Probe] "..table.concat(parts," "))
end

-- Per-creature setup. escape: distance from the creature's centre that clears
-- every part of its attack (area attacks reach past the combat hit range).
-- extra: state names that are dangerous without carrying the "attack" tag.
local CASES={
    deerclops={season="winter",escape=10.5,offset=9},
    bearger={season="autumn",escape=8.5,offset=8},
    dragonfly={escape=7.5,offset=8},
    moose={season="spring",escape=7,offset=8,landpoint=true},
    -- A mossling fights only beside its mother or once she is dead (mossling.lua:41-58).
    mossling={season="spring",setup=function(v) v.mother_dead=true end},
    crawlinghorror={insane=true},
    terrorbeak={insane=true},
    rook={extra={run_start=true,run=true}},
    rook_nightmare={extra={run_start=true,run=true}},
    tentacle={offset=3},
    werepig={prefab="pigman",were=true},
    leif={escape=5},
    spiderqueen={escape=6.5,offset=6},
    warg={escape=6,offset=6},
}
local EXTRA={pound_pre=true,pound=true,disarm=true,spin_pre=true,spin_loop=true,yawn=true,discharge=true,
    attack_pre=true,runningattack=true,joust_pre=true,pounceattack=true,attack_leap=true,icelance=true,
    throw=true,butt_pre=true,running_butt_pre=true,flamethrower_pre=true,warrior_attack=true,spitter_attack=true}

local function open(p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,40,nil,{"INLIMBO"},{"hostile","monster","animal","epic","beefalo","tentacle","structure"})>0 then return end
    for i=0,11 do
        local t=i*math.pi/6
        local x,z=p.x+18*math.cos(t),p.z+18*math.sin(t)
        if not TheWorld.Map:IsAboveGroundAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
    end
    return true
end
local origin=a:GetPosition()
if not open(origin) then
    origin=nil
    for _,n in ipairs(TheWorld.topology.nodes) do
        local p=Vector3(n.x,0,n.y)
        if open(p) then origin=p break end
    end
end
assert(origin,"no open area")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")

local inv=a.components.inventory
for _,slot in pairs(EQUIPSLOTS) do
    local old=inv:GetEquippedItem(slot)
    if old then inv:RemoveItem(old,true):Remove() end
end
local weapon
local function arm()
    if weapon and weapon:IsValid() and inv:GetEquippedItem(EQUIPSLOTS.HANDS)==weapon then return end
    if not weapon or not weapon:IsValid() or weapon.components.inventoryitem.owner and weapon.components.inventoryitem.owner~=a then
        weapon=SpawnPrefab(cfg.weapon or "spear")
        if weapon.components.finiteuses then weapon.components.finiteuses:SetIgnoreCombatDurabilityLoss(true) end
    end
    if weapon.components.inventoryitem.owner~=a then inv:GiveItem(weapon) end
    inv:Equip(weapon)
end
arm()

local function spawn(name,at)
    local c=CASES[name] or {}
    local v=SpawnPrefab(c.prefab or name)
    v.entity:SetCanSleep(false)
    v.Physics:Teleport(at:Get())
    if c.landpoint and v.components.knownlocations then v.components.knownlocations:RememberLocation("landpoint",at) end
    if c.setup then c.setup(v) end
    v:DoTaskInTime(0,function()
        if c.were and v.components.werebeast then v.components.werebeast:SetWere() end
    end)
    v:DoTaskInTime(c.were and 1 or 0,function()
        if v:IsValid() and v.components.combat then v.components.combat:SetTarget(a) end
    end)
    return v
end

local P={}
PROBE_STATE=P
local jobs={}
for _,name in ipairs(cfg.cases or {"hound"}) do
    for _,mode in ipairs(cfg.modes or {"stand","brawl","react"}) do
        if mode=="react" or mode=="space" or mode=="side" then
            for _,d in ipairs(cfg.delays or {0}) do jobs[#jobs+1]={name=name,mode=mode,delay=d} end
        else jobs[#jobs+1]={name=name,mode=mode,delay=0} end
    end
end

local function dist(v) return math.sqrt(a:GetDistanceSqToInst(v)) end
local function hitRange(v) return math.sqrt(v.components.combat:CalcHitRangeSq(a)) end
local function danger(j,v)
    local s=v.sg and v.sg.currentstate
    if not s then return false end
    local extra=(CASES[j.name] or {}).extra
    return v.sg:HasStateTag("attack") or EXTRA[s.name] or extra and extra[s.name] or false
end
local function submit(act) a.components.playercontroller:DoAction(act) end

local function upkeep(j)
    local h=a.components.health
    if h:IsDead() then return end
    -- A mutated boss lands 175 and more in one hit: a deep pool lets the
    -- stand mode watch every move instead of the first.
    if j and tostring(j.name):find("^mutated") and h.maxhealth<3000 then h:SetMaxHealth(3000) end
    h:SetCurrentHealth(h.maxhealth)
    a.components.hunger:SetPercent(1)
    a.components.sanity:SetPercent(j and (CASES[j.name] or {}).insane and .05 or 1)
    a.components.temperature:SetTemperature(25)
    if a.components.moisture then a.components.moisture:SetPercent(0) end
    if a.components.freezable and a.components.freezable:IsFrozen() then a.components.freezable:Unfreeze() end
end

local function list(t)
    local r={}
    for k,c in pairs(t) do r[#r+1]=k.."x"..c end
    table.sort(r)
    return table.concat(r,",")
end
local function stats(t)
    if #t==0 then return "-" end
    local s,mn,mx=0,math.huge,-math.huge
    for _,x in ipairs(t) do s=s+x mn=math.min(mn,x) mx=math.max(mx,x) end
    return string.format("%.3f/%.3f/%.3f",mn,s/#t,mx)
end

local function summary(j)
    local hist={}
    for _,n in ipairs(j.hitsPerWindow) do hist[n]=(hist[n] or 0)+1 end
    local intervals={}
    for i=2,#j.windows do intervals[#intervals+1]=j.windows[i].start-j.windows[i-1].start end
    local landed,firstHit=0,{}
    for _,w in ipairs(j.windows) do
        if w.damage>0 then landed=landed+1 firstHit[#firstHit+1]=w.firstDamage end
    end
    local kinds={}
    for _,w in ipairs(j.windows) do kinds[w.state]=(kinds[w.state] or 0)+1 end
    out("SUMMARY",j.name,j.mode,"delay="..j.delay,
        "windows="..#j.windows,"landed="..landed,"hits="..j.hits,"cancelled_swings="..j.cancelled,"kills="..j.kills,
        "damage_at="..stats(firstHit),"resolve_at="..stats(j.resolveTimes),
        "interval="..stats(intervals),"hits_per_window="..list(hist),
        "min_margin="..(j.minMargin<math.huge and string.format("%.2f",j.minMargin) or "-"),
        "retargets="..j.retargets,"removed="..(j.removed or 0),"danger_states="..list(kinds),"states="..list(j.stateCounts))
end

local stepTask
local function startJob(i)
    local j=jobs[i]
    if not j then
        if stepTask then stepTask:Cancel() end
        TheSim:SetTimeScale(1)
        out("DONE")
        return
    end
    P.job=j
    j.index=i
    j.windows={} j.resolveTimes={} j.hitsPerWindow={} j.stateCounts={}
    j.hits,j.cancelled,j.kills,j.retargets=0,0,0,0
    j.windowHits=0 j.minMargin=math.huge j.started=GetTime()
    TheWorld:PushEvent("ms_setseason",(CASES[j.name] or {}).season or "autumn")
    a.components.locomotor:Stop()
    a:ClearBufferedAction()
    a.Physics:Teleport(origin:Get())
    upkeep(j)
    arm()
    TheSim:SetTimeScale(cfg.timescale or 3)
    out("START",j.name,j.mode,"delay="..j.delay)
    P.respawn(j)
end

local function attachMonster(j,v)
    j.v=v
    j.phase="engage"
    local window
    local function escape()
        return math.max(hitRange(v),(CASES[j.name] or {}).escape or 0)+(cfg.margin or 1.2)
    end
    v:ListenForEvent("newstate",function(_,data)
        if P.job~=j or j.v~=v then return end
        local name=data and data.statename or "?"
        j.stateCounts[name]=(j.stateCounts[name] or 0)+1
        if cfg.trace then out("STATE",j.name,name,GetTime()-j.started,dist(v)) end
        local d=danger(j,v)
        if d and not window then
            window={start=GetTime(),state=name,damage=0}
            j.windows[#j.windows+1]=window
            j.hitsPerWindow[#j.hitsPerWindow+1]=j.windowHits
            j.windowHits=0
            if j.mode=="react" or j.mode=="space" or j.mode=="side" then
                local this=window
                local function dodge()
                    if P.job~=j or j.v~=v or not v:IsValid() or this.closed then return end
                    local here,there=a:GetPosition(),v:GetPosition()
                    local dir=here-there
                    if dir:LengthSq()<.01 then dir=Vector3(1,0,0) end
                    dir=dir:GetNormalized()
                    local goal
                    if j.mode=="side" then
                        -- Step across the creature's facing line, keeping a little
                        -- distance gain; pick the side that is open ground.
                        local side=Vector3(-dir.z,0,dir.x)
                        local best
                        for _,sgn in ipairs({1,-1}) do
                            local p=here+(side*sgn*.85+dir*.5):GetNormalized()*escape()*.8
                            if TheWorld.Map:IsPassableAtPoint(p:Get()) and (not best or sgn==j.lastSide) then best=p end
                        end
                        goal=best or there+dir*escape()
                    else
                        goal=there+dir*escape()
                    end
                    j.phase="dodge"
                    submit(BufferedAction(a,nil,ACTIONS.WALKTO,nil,goal))
                end
                if j.delay>0 then a:DoTaskInTime(j.delay*FRAMES,dodge) else dodge() end
            end
        elseif not d and window then
            local closing=window
            -- Area effects spawned in the attack can land just after it ends.
            a:DoTaskInTime(.3,function() closing.closed=true end)
            window=nil
            if j.phase=="dodge" then
                a:DoTaskInTime(.3,function() if P.job==j and j.phase=="dodge" then j.phase="engage" end end)
            end
        end
    end)
    local function resolved(_,data)
        if P.job~=j or j.v~=v or not data or data.target~=a then return end
        if window and not window.resolved then
            window.resolved=true
            j.resolveTimes[#j.resolveTimes+1]=GetTime()-window.start
        end
        j.minMargin=math.min(j.minMargin,dist(v)-hitRange(v))
        if (j.mode=="space" or j.mode=="side") and j.phase=="dodge" then j.phase="engage" end
    end
    v:ListenForEvent("onattackother",resolved)
    v:ListenForEvent("onmissother",resolved)
    v:ListenForEvent("death",function()
        if P.job~=j or j.v~=v then return end
        j.kills=j.kills+1
        j.v=nil
        TheWorld:DoTaskInTime(1,function() if P.job==j then P.respawn(j) end end)
    end)
end

function P.respawn(j)
    if #j.windows>=(cfg.attacks or 12) or GetTime()-j.started>(cfg.limit or 80) then
        if j.v and j.v:IsValid() then j.v:Remove() end
        j.v=nil
        summary(j)
        TheWorld:DoTaskInTime(1,function() startJob(j.index+1) end)
        return
    end
    local c=CASES[j.name] or {}
    attachMonster(j,spawn(j.name,a:GetPosition()+Vector3(c.offset or 4,0,0)))
end

a:ListenForEvent("onhitother",function(_,data)
    local j=P.job
    if j and j.v and data and data.target==j.v then
        j.hits=j.hits+1
        j.windowHits=j.windowHits+1
    end
end)
a:ListenForEvent("attacked",function(_,data)
    local j=P.job
    if j and j.v then
        -- Attribute damage to the newest window still open (including its
        -- short tail for area effects). A single creature is in the arena.
        local w=j.windows[#j.windows]
        if w and not w.closed then
            if w.damage==0 then w.firstDamage=GetTime()-w.start end
            w.damage=w.damage+1
        end
    end
    a:DoTaskInTime(0,function() upkeep(P.job) arm() end)
end)
local swinging=false
a:ListenForEvent("newstate",function(_,data)
    local name=data and data.statename
    if name=="attack" then swinging={hit=false}
    elseif swinging then
        if not swinging.hit and P.job then P.job.cancelled=P.job.cancelled+1 end
        swinging=false
    end
end)
a:ListenForEvent("onhitother",function() if swinging then swinging.hit=true end end)

stepTask=TheWorld:DoPeriodicTask(FRAMES,function()
    local j=P.job
    if not j or not j.v then return end
    if not j.v:IsValid() then
        -- Removed without a death event (a mosquito bursting, a creature leaving).
        j.removed=(j.removed or 0)+1
        j.v=nil
        P.respawn(j)
        return
    end
    local v=j.v
    if #j.windows>=(cfg.attacks or 12) and not danger(j,v) or GetTime()-j.started>(cfg.limit or 80) then
        P.respawn(j)
        return
    end
    upkeep(j)
    arm()
    if v.components.combat and not v.components.combat.target then
        j.untargeted=j.untargeted or GetTime()
        if GetTime()-j.untargeted>3 then
            j.retargets=j.retargets+1
            j.untargeted=nil
            v.components.combat:SetTarget(a)
        end
    else j.untargeted=nil end
    if j.mode=="stand" or j.phase=="dodge" then return end
    if danger(j,v) and j.mode~="brawl" then
        -- space/side punish the recovery of a single-hit attack: once the hit has
        -- resolved the creature is stuck in its attack state for a moment.
        local w=j.windows[#j.windows]
        local punish=(j.mode=="space" or j.mode=="side") and w and w.resolved and not v:HasTag("epic")
        if not punish then return end
    end
    if a.sg:HasStateTag("busy") then return end
    if j.mode=="space" or j.mode=="side" then
        -- Fight from the edge of her own reach so a dodge has less ground to cover.
        local reach=a.components.combat:CalcAttackRangeSq(v)^.5
        local d=dist(v)
        local swinging=a.sg:HasStateTag("abouttoattack")
        if d<reach-.6 and not swinging then
            local dir=(a:GetPosition()-v:GetPosition())
            if dir:LengthSq()<.01 then dir=Vector3(1,0,0) end
            if not a.components.locomotor:WantsToMoveForward() then
                submit(BufferedAction(a,nil,ACTIONS.WALKTO,nil,v:GetPosition()+dir:GetNormalized()*(reach-.25)))
            end
            return
        end
    end
    if a.sg:HasStateTag("attack") or a:GetBufferedAction() then return end
    submit(BufferedAction(a,v,ACTIONS.ATTACK))
end)

startJob(1)
