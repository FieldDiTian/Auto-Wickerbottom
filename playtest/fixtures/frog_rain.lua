-- Frog rain with the real brain. Run on a smoke-mode server after SMOKE PASS.
-- Spring rain is forced and frogs are dropped the way components/frograin
-- does it (SpawnFrogForPlayer): a homeless, non-persisting frog falls from
-- 35 at a random point within 60 of her every 0.1 to 2 s, while fewer than
-- the local cap stand within 50. Each run lasts DUEL_CONFIG.limit seconds of
-- ordinary brain time and prints what the frogs cost her.
--
-- DUEL_CONFIG = {trials=3, limit=150, timescale=2, kit={...}, count=20}
local cfg=DUEL_CONFIG or {}
TheWorld._wickerDuelTrace=cfg.trace or nil
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")

local function out(...)
    local parts={}
    for i=1,select("#",...) do parts[#parts+1]=tostring((select(i,...))) end
    print("[Duel] "..table.concat(parts," "))
end

TheWorld:PushEvent("ms_setseason","spring")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
-- The stock spawner stays out of it: only this script drops frogs.
if TheWorld.components.frograin then TheWorld.components.frograin:SetMaxFrogs(0) end

local inv=a.components.inventory
local function kit()
    for _,item in ipairs(inv:FindItems(function(i) return i.components.weapon or i.components.armor end)) do
        inv:RemoveItem(item,true):Remove()
    end
    for _,slot in pairs(EQUIPSLOTS) do
        local old=inv:GetEquippedItem(slot)
        if old and slot~=EQUIPSLOTS.BEARD and (old.components.weapon or old.components.armor) then inv:RemoveItem(old,true):Remove() end
    end
    for _,name in ipairs(cfg.kit or {"spear"}) do inv:GiveItem(SpawnPrefab(name)) end
end

local trial,frogs,stats
local results={}
local function begin(i)
    trial=i
    local c=a.components
    c.health:SetCurrentHealth(c.health.maxhealth)
    c.hunger:SetPercent(1)
    c.sanity:SetPercent(1)
    c.temperature:SetTemperature(25)
    if c.moisture then c.moisture:SetPercent(0) end
    kit()
    frogs={}
    stats={raining=true,start=GetTime(),lost=0,taken=0,given=0,kills=0,stolen=0,recovered=0,spawned=0,lowest=c.health.maxhealth,engaged=0}
    TheWorld:PushEvent("ms_forceprecipitation",true)
    TheSim:SetTimeScale(cfg.timescale or 2)
end

-- The rain stops: the frogs go, and she has the settle time to pick up what
-- they took before the trial is scored.
local function stop()
    local s=stats
    s.raining=false
    s.time=GetTime()-s.start
    s.left=0
    for v in pairs(frogs) do if v:IsValid() then s.left=s.left+1 v:Remove() end end
    TheWorld:PushEvent("ms_forceprecipitation",false)
end

local function finish(outcome)
    local s=stats
    if s.raining then stop() end
    out("TRIAL frograin",trial,"outcome="..outcome,string.format("time=%.1f",s.time),
        string.format("hp_lost=%.0f",s.lost),string.format("lowest=%.0f",s.lowest),"hits_taken="..s.taken,"hits_given="..s.given,
        "frogs_spawned="..s.spawned,"frogs_killed="..s.kills,"stolen="..s.stolen,"recovered="..s.recovered,"frogs_left="..s.left)
    results[#results+1]={outcome=outcome,lost=s.lost,taken=s.taken,kills=s.kills,stolen=s.stolen,recovered=s.recovered}
    trial=nil
end

local function drop()
    if not trial or not stats.raining then return end
    local p=a:GetPosition()
    local near=TheSim:FindEntities(p.x,0,p.z,50,{"frog"})
    if #near<(cfg.count or 20) then
        local theta=math.random()*2*math.pi
        local radius=math.random()*60
        local offset=FindValidPositionByFan(theta,radius,12,function(o)
            local q=p+o
            return TheWorld.Map:IsAboveGroundAtPoint(q:Get())
        end)
        if offset then
            local q=p+offset
            local frog=SpawnPrefab("frog")
            frog.persists=false
            if math.random()<.5 then frog.Transform:SetRotation(180) end
            frog.sg:GoToState("fall")
            frog.Physics:Teleport(q.x,35,q.z)
            frog.entity:SetCanSleep(false)
            frogs[frog]=true
            stats.spawned=stats.spawned+1
            frog:ListenForEvent("death",function() if trial then stats.kills=stats.kills+1 end end)
        end
    end
    a:DoTaskInTime(.1+math.random()*1.9,drop)
end

a:ListenForEvent("attacked",function(_,data)
    if not trial or not stats.raining then return end
    stats.taken=stats.taken+1
    stats.lost=stats.lost+(data and (data.damageresolved or data.damage) or 0)
    stats.lowest=math.min(stats.lowest,a.components.health.currenthealth)
end)
a:ListenForEvent("onhitother",function(_,data)
    if trial and data and data.target and data.target:HasTag("frog") then stats.given=stats.given+1 end
end)
a:ListenForEvent("onitemstolen",function(_,data)
    if not trial or not stats.raining then return end
    stats.stolen=stats.stolen+1
    local item=data and data.item
    if item then
        local counted=false
        item:ListenForEvent("onputininventory",function()
            if trial and not counted then counted=true stats.recovered=stats.recovered+1 end
        end)
    end
end)
a:ListenForEvent("death",function() if trial then finish("dead") end end)

local index=0
local function nextTrial()
    index=index+1
    if index>(cfg.trials or 3) then
        local n,dead,lost,stolen,rec,kills=#results,0,0,0,0,0
        for _,r in ipairs(results) do
            if r.outcome=="dead" then dead=dead+1 end
            lost=lost+r.lost stolen=stolen+r.stolen rec=rec+r.recovered kills=kills+r.kills
        end
        out("SUMMARY frograin trials="..n,"deaths="..dead,string.format("hp_lost_avg=%.1f",lost/math.max(1,n)),
            string.format("kills_avg=%.1f",kills/math.max(1,n)),"stolen="..stolen,"recovered="..rec)
        TheSim:SetTimeScale(1)
        out("DONE")
        return
    end
    if a:HasTag("playerghost") then a:PushEvent("respawnfromghost") end
    a:DoTaskInTime(6,function()
        begin(index)
        drop()
        a:DoTaskInTime(cfg.limit or 150,function()
            if trial~=index then nextTrial() return end
            stop()
            a:DoTaskInTime(cfg.settle or 30,function()
                if trial==index then finish("survived") end
                nextTrial()
            end)
        end)
    end)
end
nextTrial()
