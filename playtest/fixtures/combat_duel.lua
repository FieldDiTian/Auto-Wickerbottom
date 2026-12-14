-- Duel trials with the real brain. Run on a smoke-mode server after SMOKE PASS:
-- the household brain is live, so every swing, dodge and retreat below is
-- chosen by the mod. Each trial heals her, gives her the kit, spawns one
-- creature (or a small group) that targets her and records the outcome.
--
-- DUEL_CONFIG = {cases={"spider",...}, trials=5, limit=90, timescale=2,
--   kit={"spear"}, count=1}
local cfg=DUEL_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local brain=a._wickerBrain
assert(brain,"brain not running")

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
    crawlinghorror={insane=true},
    terrorbeak={insane=true},
}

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
    local lost=j.maxhp-math.min(j.lowest,a.components.health.currenthealth)
    local r={outcome=outcome,time=GetTime()-j.start,lost=j.lost,taken=j.taken,given=j.given,
        windups=j.windups,dodged=j.dodged,lowest=j.lowest}
    results[j.name]=results[j.name] or {}
    table.insert(results[j.name],r)
    out("TRIAL",j.name,j.index,"outcome="..outcome,"time="..string.format("%.1f",r.time),"hp_lost="..string.format("%.0f",j.lost),
        "lowest="..string.format("%.0f",j.lowest),"hits_taken="..j.taken,"hits_given="..j.given,
        "windups_near="..j.windups,"dodged="..j.dodged,"steps="..table.concat(j.steps,","))
    current=nil
end

local function summarize(name)
    local list=results[name] or {}
    local n,wins,flee,dead,time,lost,taken,windups,dodged=#list,0,0,0,0,0,0,0,0
    for _,r in ipairs(list) do
        if r.outcome=="win" then wins=wins+1;time=time+r.time end
        if r.outcome=="fled" or r.outcome=="timeout" then flee=flee+1 end
        if r.outcome=="dead" then dead=dead+1 end
        lost=lost+r.lost taken=taken+r.taken windups=windups+r.windups dodged=dodged+r.dodged
    end
    out("SUMMARY",name,"trials="..n,"wins="..wins,"fled="..flee,"deaths="..dead,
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
    j.lowest=j.maxhp j.lost=0 j.taken=0 j.given=0 j.windups=0 j.dodged=0 j.steps={} j.mobs={}
    j.start=GetTime()
    current=j
    TheSim:SetTimeScale(cfg.timescale or 2)
    local c=CASES[j.name] or {}
    for k=1,cfg.count or 1 do
        local angle=(k-1)*1.3
        local v=SpawnPrefab(j.name)
        v.entity:SetCanSleep(false)
        v.Physics:Teleport((origin+Vector3(7*math.cos(angle),0,7*math.sin(angle))):Get())
        if c.setup then c.setup(v) end
        v:DoTaskInTime(0,function() if v:IsValid() then v.components.combat:SetTarget(a) end end)
        j.mobs[#j.mobs+1]=v
        local window
        v:ListenForEvent("newstate",function()
            if current~=j then return end
            local attacking=v.sg:HasStateTag("attack")
            if attacking and not window then
                window={hit=false}
                if a:IsNear(v,math.sqrt(v.components.combat:CalcHitRangeSq(a))+1.5) then
                    j.windups=j.windups+1
                    window.near=true
                end
            elseif not attacking and window then
                if window.near and not window.hit then j.dodged=j.dodged+1 end
                window=nil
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
    j.lost=j.lost+(data and data.damageresolved or data and data.damage or 0)
    j.lowest=math.min(j.lowest,a.components.health.currenthealth)
end)
a:ListenForEvent("healthdelta",function()
    local j=current
    if j then j.lowest=math.min(j.lowest,a.components.health.currenthealth) end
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
        local alive,engaged=0,false
        for _,v in ipairs(j.mobs) do
            if v:IsValid() and not v.components.health:IsDead() then
                alive=alive+1
                if v.components.combat.target==a or a:IsNear(v,16) then engaged=true end
            end
        end
        if a.components.health:IsDead() then finish(j,"dead")
        elseif alive==0 then finish(j,"win")
        elseif not engaged then finish(j,"fled") end
        return
    end
    if pending then return end
    if a.components.health:IsDead() then
        a:PushEvent("respawnfromghost")
        return
    end
    index=index+1
    if index>#trials+1 then return end
    pending=true
    TheWorld:DoTaskInTime(1,function() pending=false start(index) end)
end)
