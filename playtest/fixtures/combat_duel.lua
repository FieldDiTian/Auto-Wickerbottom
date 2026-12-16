-- Duel trials with the real brain. Run on a smoke-mode server after SMOKE PASS:
-- the household brain is live, so every swing, dodge and retreat below is
-- chosen by the mod. Each trial heals her, gives her the kit, spawns one
-- creature (or a small group) that targets her and records the outcome.
--
-- DUEL_CONFIG = {cases={"spider",...}, trials=5, limit=90, timescale=2,
--   kit={"spear"}, count=1}
local cfg=DUEL_CONFIG or {}
TheWorld._wickerDuelTrace=cfg.trace or nil
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local brain=a._wickerBrain
assert(brain,"brain not running")
local Profiles=require("wicker_combat_profiles")

local function out(...)
    local parts={}
    for i=1,select("#",...) do
        local v=select(i,...)
        parts[#parts+1]=type(v)=="number" and string.format("%.2f",v) or tostring(v)
    end
    print("[Duel] "..table.concat(parts," "))
end

local CASES={
    mossling={season="spring",setup=function(v) v.mother_dead=true end},
    deerclops={season="winter",keep=true},
    moose={season="spring",keep=true},
    crawlinghorror={insane=true},
    terrorbeak={insane=true},
    lightninggoat={provoke=true},
    -- Bosses drop a target after a chase (bearger: 9.5 s); keep them on her
    -- so a trial measures a whole fight.
    bearger={season="autumn",keep=true},
    dragonfly={keep=true},
    catcoon={provoke=true},
    -- A seasonal hound wave: plain, fire and ice hounds together.
    houndmix={prefabs={"hound","firehound","icehound","hound"}},
    -- A hound attack as hounded.lua delivers it: the pack starts 22 away and
    -- runs in, rather than appearing in melee.
    houndraid={prefabs={"hound"},spawn=22},
    -- Spiders sleep through the day without a den: keep them awake.
    spider={nosleep=true},
    spider_warrior={nosleep=true},
    spider_hider={nosleep=true},
    -- A wild beefalo after her, alone, and with three idle herd mates about
    -- 11 from it (within the 30 a hit on it calls up to 5 from).
    beefalo={keep=true},
    beefaloherd={prefabs={"beefalo"},herd=3},
    -- Enraged (300 damage, 7 speed) 15 s in and again 25 s after each calm.
    dragonflyrage={prefabs={"dragonfly"},keep=true,enrage=15},
    -- Frog rain frogs: homeless and not persisted (components/frograin).
    frog={nosleep=true,setup=function(v) v.persists=false end},
}
-- The moon-mutated bosses, fought by her alone. No client is connected, so
-- a deerclops would leave the moment the world around it sleeps; and her
-- fire-staff balls would sleep where they spawn and miss (components/projectile
-- Throw, DelayOffscreenMiss). In play the Guide holder keeps the ground awake.
local function awakeProjectiles()
    local P=require("components/projectile")
    if P._wickerAwake then return end
    P._wickerAwake=true
    local throw=P.Throw
    P.Throw=function(self,...)
        self.inst.entity:SetCanSleep(false)
        return throw(self,...)
    end
end
-- Howl hounds would sleep where they spawn, no client being near, and
-- never bite (trials: not one hound hit her in eight warg fights).
local function awakeHounds(v,count)
    if not v.SpawnHounds then return end
    local spawn=v.SpawnHounds
    v.SpawnHounds=function(...)
        local hounds=spawn(...)
        for _,h in ipairs(hounds or {}) do
            h.entity:SetCanSleep(false)
            if count then count(h) end
        end
        return hounds
    end
end
local function stays(v)
    if v.WantsToLeave then v.WantsToLeave=function() return false end end
    awakeProjectiles()
end
CASES.mutateddeerclops={keep=true,setup=stays,boss=true}
CASES.mutatedwarg={keep=true,setup=stays,boss=true}
CASES.mutatedbearger={keep=true,setup=stays,boss=true}

local function open(p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,40,nil,{"INLIMBO"},{"hostile","monster","animal","epic","beefalo","tentacle","structure","pig","merm"})>0 then return end
    for i=0,11 do
        local t=i*math.pi/6
        local x,z=p.x+20*math.cos(t),p.z+20*math.sin(t)
        if not TheWorld.Map:IsAboveGroundAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
    end
    return true
end
local origin
for _,n in ipairs(TheWorld.topology.nodes) do
    local p=Vector3(n.x,0,n.y)
    if open(p) then origin=p break end
end
assert(origin,"no open area")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")

local inv=a.components.inventory
local function kit()
    for _,slot in pairs(EQUIPSLOTS) do
        local old=inv:GetEquippedItem(slot)
        if old and slot~=EQUIPSLOTS.BEARD then inv:RemoveItem(old,true):Remove() end
    end
    for _,item in ipairs(inv:FindItems(function(i) return i.components.weapon or i.components.armor end)) do
        inv:RemoveItem(item,true):Remove()
    end
    for _,name in ipairs(cfg.kit or {"spear"}) do inv:GiveItem(SpawnPrefab(name)) end
end

local function prime(j)
    local c=a.components
    c.health:SetCurrentHealth(c.health.maxhealth)
    c.hunger:SetPercent(1)
    c.sanity:SetPercent((CASES[j.name] or {}).insane and .05 or 1)
    c.temperature:SetTemperature(25)
    if c.moisture then c.moisture:SetPercent(0) end
end

local trials={}
for _,name in ipairs(cfg.cases or {"spider"}) do
    for i=1,cfg.trials or 5 do trials[#trials+1]={name=name,index=i} end
end
local results={}
local current
local index,pending=0,false

local function finish(j,outcome)
    if j.done then return end
    j.done=true
    for _,v in ipairs(j.mobs) do if v:IsValid() and not v.components.health:IsDead() then v:Remove() end end
    local recruited=0
    for _,v in ipairs(j.herd or {}) do
        if v:IsValid() then
            if v._calledOnHer then recruited=recruited+1 end
            v:Remove()
        end
    end
    if j.herd then out("HERD",j.name,j.index,"recruited="..recruited) end
    if j.rages then out("RAGE",j.name,j.index,"enraged="..j.rages,"calmed="..(j.calms or 0)) end
    local r={outcome=outcome,time=GetTime()-j.start,lost=j.lost,taken=j.taken,given=j.given,
        windups=j.windups,dodged=j.dodged,lowest=j.lowest}
    results[j.name]=results[j.name] or {}
    table.insert(results[j.name],r)
    out("TRIAL",j.name,j.index,"outcome="..outcome,"time="..string.format("%.1f",r.time),"hp_lost="..string.format("%.0f",j.lost),"max_from_start="..string.format("%.1f",j.farthest or 0),
        "lowest="..string.format("%.0f",j.lowest),"hits_taken="..j.taken,"hits_given="..j.given,
        "windups_near="..j.windups,"dodged="..j.dodged,"moves="..(function()
            local parts={}
            for name,m in pairs(j.moves) do parts[#parts+1]=name..":"..m.near.."/"..m.hit end
            table.sort(parts)
            return table.concat(parts,",")
        end)(),"boss_hp="..string.format("%.0f",j.bossHp or -1),
        "hounds="..(j.hounds or 0).."/killed="..(j.houndKills or 0).."/bites="..(j.houndBites or 0),
        "lost_by="..(function()
            local parts={}
            for k,n in pairs(j.causes or {}) do parts[#parts+1]=k..":"..string.format("%.0f",n) end
            table.sort(parts)
            return table.concat(parts,",")
        end)(),"steps="..table.concat(j.steps,","))
    current=nil
end

local function summarize(name)
    local list=results[name] or {}
    local timeout=0
    local n,wins,flee,dead,time,lost,taken,windups,dodged=#list,0,0,0,0,0,0,0,0
    for _,r in ipairs(list) do
        if r.outcome=="win" then wins=wins+1;time=time+r.time end
        if r.outcome=="fled" then flee=flee+1 end
        if r.outcome=="timeout" then timeout=timeout+1 end
        if r.outcome=="dead" then dead=dead+1 end
        lost=lost+r.lost taken=taken+r.taken windups=windups+r.windups dodged=dodged+r.dodged
    end
    out("SUMMARY",name,"trials="..n,"wins="..wins,"fled="..flee,"timeouts="..timeout,"deaths="..dead,
        "win_time="..(wins>0 and string.format("%.1f",time/wins) or "-"),
        "hp_lost_avg="..string.format("%.1f",lost/math.max(1,n)),"hits_taken_avg="..string.format("%.2f",taken/math.max(1,n)),
        "windups_near="..windups,"dodged="..dodged)
end

local function start(i)
    local j=trials[i]
    if not j then
        if index>#trials+1 then return end
        local seen={}
        for _,t in ipairs(trials) do if not seen[t.name] then seen[t.name]=true summarize(t.name) end end
        TheSim:SetTimeScale(1)
        out("DONE")
        return
    end
    TheWorld:PushEvent("ms_setseason",(CASES[j.name] or {}).season or "autumn")
    TheWorld:PushEvent("ms_setphase","day")
    a.components.locomotor:Stop()
    a:ClearBufferedAction()
    a.Physics:Teleport(origin:Get())
    kit()
    prime(j)
    j.maxhp=a.components.health.maxhealth
    j.lowest=j.maxhp j.lost=0 j.taken=0 j.given=0 j.windups=0 j.dodged=0 j.steps={} j.mobs={} j.moves={}
    j.start=GetTime()
    current=j
    TheSim:SetTimeScale(cfg.timescale or 2)
    local c=CASES[j.name] or {}
    j.herd=nil
    for k=1,c.herd or 0 do
        j.herd=j.herd or {}
        local mate=SpawnPrefab("beefalo")
        mate.entity:SetCanSleep(false)
        -- About 11 from the angry one (spawned 7 out at angle 0), 18 from her.
        local t=(k-2)*.35
        mate.Physics:Teleport((origin+Vector3(18*math.cos(t),0,18*math.sin(t))):Get())
        mate:ListenForEvent("newcombattarget",function(_,data) if data and data.target==a then mate._calledOnHer=true end end)
        j.herd[#j.herd+1]=mate
    end
    for k=1,cfg.count or 1 do
        local angle=(k-1)*1.3
        local v=SpawnPrefab(c.prefabs and c.prefabs[(k-1)%#c.prefabs+1] or j.name)
        v.entity:SetCanSleep(false)
        local r=c.spawn or 7
        v.Physics:Teleport((origin+Vector3(r*math.cos(angle),0,r*math.sin(angle))):Get())
        if c.setup then c.setup(v) end
        if c.boss then
            j.hounds,j.houndKills,j.houndBites=0,0,0
            awakeHounds(v,function(h)
                j.hounds=j.hounds+1
                h:ListenForEvent("death",function() if current==j then j.houndKills=j.houndKills+1 end end)
                h:ListenForEvent("onattackother",function(_,d) if current==j and d and d.target==a then j.houndBites=j.houndBites+1 end end)
            end)
            local was
            v:DoPeriodicTask(.1,function()
                local st=v:IsValid() and v.sg:HasStateTag("staggered") or false
                if st and not was and current==j then out("STAGGER",j.name,string.format("%.1f",GetTime()-j.start)) end
                was=st
            end)
            v:ListenForEvent("onignite",function() if current==j then out("IGNITED",j.name,string.format("%.1f",GetTime()-j.start)) end end)
            v:ListenForEvent("healthdelta",function()
                if current==j then j.bossHp=v.components.health.currenthealth end
            end)
        end
        if c.enrage then
            j.rages,j.calms=0,0
            local function rage()
                if current~=j or not v:IsValid() or v.components.health:IsDead() then return end
                if v.enraged then v:DoTaskInTime(2,rage) return end
                j.rages=j.rages+1
                v:PushEvent("transform",{transformstate="fire"})
                out("ENRAGE",j.name,GetTime(),"d="..string.format("%.1f",math.sqrt(a:GetDistanceSqToInst(v))))
            end
            v:DoTaskInTime(c.enrage,rage)
            if cfg.trace then
                v:ListenForEvent("newstate",function(_,data)
                    if current==j and data then out("DFSTATE",data.statename,string.format("%.3f",GetTime()),"enraged="..tostring(v.enraged)) end
                end)
            end
            v:ListenForEvent("gotosleep",function() if current==j then out("SLEEP",j.name,string.format("%.3f",GetTime())) end end)
            a:ListenForEvent("newstate",function(_,data)
                if current==j and data and (data.statename=="book" or data.statename=="play_flute") then out("CAST",data.statename,string.format("%.3f",GetTime())) end
            end)
            local was=false
            v:ListenForEvent("newstate",function()
                if was and not v.enraged and current==j then
                    -- Asleep: calmed by her. Anything else: the 60 s revert.
                    if v.sg:HasStateTag("sleeping") or v.components.sleeper:IsAsleep() then j.calms=j.calms+1 end
                    out("CALMED",j.name,GetTime(),"state="..v.sg.currentstate.name)
                    v:DoTaskInTime(25,rage)
                end
                was=v.enraged==true
            end)
        end
        if c.nosleep and v.components.sleeper then
            v.components.sleeper:SetSleepTest(function() return false end)
        end
        v:DoTaskInTime(0,function()
            if not v:IsValid() then return end
            -- Neutral creatures (volt goats, catcoons) only keep a target that
            -- provoked them: a 1-damage hit from her stands in for that.
            if c.provoke then v.components.combat:GetAttacked(a,1) end
            v.components.combat:SetTarget(a)
        end)
        j.mobs[#j.mobs+1]=v
        local window
        local profile=Profiles.Get(v)
        local function close()
            if window.near and not window.hit then j.dodged=j.dodged+1 end
            local m=j.moves[window.state] or {near=0,hit=0}
            j.moves[window.state]=m
            if window.near then m.near=m.near+1 end
            if window.hit then m.hit=m.hit+1 end
            window=nil
        end
        v:ListenForEvent("newstate",function()
            if current~=j then return end
            -- Moves with their own data (boss pounds) count as their own windows.
            local attacking=profile and Profiles.Danger(v,profile) or not profile and v.sg:HasStateTag("attack")
            local name=v.sg.currentstate.name
            if window and attacking and profile and profile.moves and profile.moves[name] and name~=window.state
                and not (window.state=="pound_pre" or window.state=="run_start" or window.state=="run") then close() end
            if attacking and not window then
                window={hit=false,state=name}
                if cfg.trace and v.Physics then
                    local function speeds(tag)
                        local vx,_,vz=v.Physics:GetVelocity()
                        local ax,_,az=a.Physics:GetVelocity()
                        local hand=a.components.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
                        out("MOTION",tag,name,GetTime(),"d="..string.format("%.2f",math.sqrt(a:GetDistanceSqToInst(v))),
                            "its="..string.format("%.2f",math.sqrt(vx*vx+vz*vz)),"hers="..string.format("%.2f",math.sqrt(ax*ax+az*az)),
                            "hand="..tostring(hand and hand.prefab),"rot="..string.format("%.0f",v.Transform:GetRotation()))
                    end
                    speeds("start")
                    for f=3,15,3 do v:DoTaskInTime(f*FRAMES,function() if current==j then speeds("f"..f) end end) end
                end
                local radius=profile and Profiles.ThreatRadius(a,v,profile) or math.sqrt(v.components.combat:CalcHitRangeSq(a))
                if a:IsNear(v,radius+1.5) then
                    j.windups=j.windups+1
                    window.near=true
                end
            elseif attacking and window and not window.near then
                local radius=profile and Profiles.ThreatRadius(a,v,profile) or math.sqrt(v.components.combat:CalcHitRangeSq(a))
                if a:IsNear(v,radius+1.5) then j.windups=j.windups+1 window.near=true end
            elseif not attacking and window then
                close()
            end
        end)
        v:ListenForEvent("onattackother",function(_,data)
            if current==j and data and data.target==a and window then window.hit=true end
        end)
    end
    j.timer=TheWorld:DoTaskInTime(cfg.limit or 90,function() if current==j then finish(j,"timeout") end end)
end

a:ListenForEvent("attacked",function(_,data)
    local j=current
    if not j then return end
    j.taken=j.taken+1
    if cfg.trace then
        local v=data and data.attacker
        out("HIT",GetTime(),v and v.prefab or "?",v and v.sg and v.sg.currentstate.name or "-",
            v and v:IsValid() and math.sqrt(a:GetDistanceSqToInst(v)) or -1,"her="..a.sg.currentstate.name,
            "act="..tostring(a:GetBufferedAction() and (a:GetBufferedAction().wickerStep or a:GetBufferedAction().action.id)))
    end
    j.lowest=math.min(j.lowest,a.components.health.currenthealth)
end)
a:ListenForEvent("healthdelta",function(_,data)
    local j=current
    if j then
        j.lowest=math.min(j.lowest,a.components.health.currenthealth)
        local amount=data and data.amount
        if amount and amount<0 then
            -- Count actual health loss once, including cold and damage over time.
            j.lost=j.lost-amount
            j.causes=j.causes or {}
            local cause=tostring(data.cause or "?")
            if data.afflicter and data.afflicter.prefab then cause=data.afflicter.prefab end
            j.causes[cause]=(j.causes[cause] or 0)-amount
        end
    end
end)
a:ListenForEvent("onhitother",function(_,data)
    local j=current
    if j and data and data.target then
        for _,v in ipairs(j.mobs) do if v==data.target then j.given=j.given+1 end end
    end
end)
a:ListenForEvent("death",function() if current then finish(current,"dead") end end)
local lastStep
a:ListenForEvent("performaction",function()
    local j=current
    local act=a:GetBufferedAction()
    local step=act and (act.wickerStep or act.action.id)
    if j and step and step~=lastStep then
        j.steps[#j.steps+1]=step
        if #j.steps>40 then table.remove(j.steps,1) end
    end
    lastStep=step
end)

TheWorld:DoPeriodicTask(.25,function()
    local j=current
    if j then
        j.farthest=math.max(j.farthest or 0,a:GetPosition():Dist(origin))
        local alive,engaged=0,false
        for _,v in ipairs(j.mobs) do
            if v:IsValid() and not v.components.health:IsDead() then
                alive=alive+1
                if (CASES[j.name] or {}).keep and v.components.combat.target~=a then v.components.combat:SetTarget(a) end
                if v.components.combat.target==a or a:IsNear(v,16) then engaged=true end
            end
        end
        if a.components.health:IsDead() then finish(j,"dead")
        elseif alive==0 then finish(j,"win")
        elseif not engaged then finish(j,"fled") end
        return
    end
    if pending then return end
    -- A death leaves her a ghost (health not dead): revive and let the
    -- respawn finish before the next trial, or hounds ignore the ghost.
    if a:HasTag("playerghost") or a.components.health:IsDead() then
        if not a._duelReviving then
            a._duelReviving=true
            a:PushEvent("respawnfromghost")
            a:DoTaskInTime(6,function() a._duelReviving=nil end)
        end
        return
    end
    if a.sg:HasStateTag("busy") then return end
    index=index+1
    if index>#trials+1 then return end
    pending=true
    TheWorld:DoTaskInTime(1,function() pending=false start(index) end)
end)
