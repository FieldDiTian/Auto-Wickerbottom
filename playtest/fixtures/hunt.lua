-- Hunt orders with the real brain and the real Guide order path. Run on a
-- smoke-mode (offline) server after SMOKE PASS. Each trial heals her, gives
-- her the kit, spawns one creature 12 away that is not after her, marks it
-- with a scripted "hunt" order and records how the order ends.
--
-- DUEL_CONFIG = {cases={"spider",...}, trials=3, limit=120, timescale=2,
--   kit={"spear"}}
local cfg=DUEL_CONFIG or {}
TheWorld._wickerDuelTrace=cfg.trace or nil
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local Orders=require("wicker_player_orders")
local state=TheWorld.components.wicker_survivor

local function out(...)
    local parts={}
    for i=1,select("#",...) do parts[#parts+1]=tostring((select(i,...))) end
    print("[Duel] "..table.concat(parts," "))
end

local CASES={
    spider={nosleep=true}, spider_warrior={nosleep=true},
    bearger={season="autumn"}, deerclops={season="winter"},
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

local trials={}
for _,name in ipairs(cfg.cases or {"spider"}) do
    for i=1,cfg.trials or 3 do trials[#trials+1]={name=name,index=i} end
end
local results={}

local function summarize(name)
    local n,kills,lost,time,clean=0,0,0,0,0
    for _,r in ipairs(results[name] or {}) do
        n=n+1 lost=lost+r.lost
        if r.outcome=="killed" then
            kills=kills+1 time=time+r.time
            if r.lost==0 and r.taken==0 then clean=clean+1 end
        end
    end
    out("SUMMARY hunt "..name,"trials="..n,"kills="..kills,"no_hit="..clean,"kill_time="..(kills>0 and string.format("%.1f",time/kills) or "-"),
        string.format("hp_lost_avg=%.1f",lost/math.max(1,n)))
end

local index=0
local function nextTrial()
    index=index+1
    local j=trials[index]
    if not j then
        local seen={}
        for _,t in ipairs(trials) do if not seen[t.name] then seen[t.name]=true summarize(t.name) end end
        TheSim:SetTimeScale(1)
        out("DONE")
        return
    end
    if a:HasTag("playerghost") then a:PushEvent("respawnfromghost") end
    a:DoTaskInTime(a:HasTag("playerghost") and 6 or .5,function()
        local c=CASES[j.name] or {}
        TheWorld:PushEvent("ms_setseason",c.season or "autumn")
        TheWorld:PushEvent("ms_setphase","day")
        a.components.locomotor:Stop()
        a:ClearBufferedAction()
        a.Physics:Teleport(origin:Get())
        a.components.health:SetCurrentHealth(a.components.health.maxhealth)
        a.components.hunger:SetPercent(1)
        a.components.sanity:SetPercent(1)
        a.components.temperature:SetTemperature(25)
        kit()
        local spot=origin+Vector3(12,0,0)
        local v=SpawnPrefab(j.name)
        v.entity:SetCanSleep(false)
        v.Physics:Teleport(spot:Get())
        if c.nosleep and v.components.sleeper then v.components.sleeper:SetSleepTest(function() return false end) end
        if v.components.combat then v.components.combat:DropTarget() end
        local start=GetTime()
        TheSim:SetTimeScale(cfg.timescale or 2)
        local ok,message=Orders.Scripted("hunt-test","hunt",{x=spot.x,z=spot.z})
        out("ISSUE",j.name,j.index,"accepted="..tostring(ok),tostring(message))
        local done=false
        local job=state.playerOrder
        local died,deathcb
        local taken,given,lost,swings=0,0,0,0
        -- Measure how far she actually follows a retreating opponent.
        -- Ignore the first frame of each run (the previous step settling).
        local last,chase,windows=nil,0,0
        local follow=a:DoPeriodicTask(FRAMES,function()
            if v:IsValid() and v.sg:HasStateTag("running") and v.components.combat.target==a and v.components.combat:InCooldown() then
                local here,there=a:GetPosition(),v:GetPosition()
                if last then
                    chase=chase+math.max(0,last:Dist(there)-here:Dist(there))
                else windows=windows+1 end
                last=here
            else last=nil end
        end)
        local function trace(event)
            if not cfg.trace or not v:IsValid() then return end
            local act=a:GetBufferedAction()
            out("EXCHANGE",string.format("%.2f",GetTime()-start),event,v.sg.currentstate.name,
                a.sg.currentstate.name,string.format("dist=%.2f",math.sqrt(a:GetDistanceSqToInst(v))),
                act and act.wickerStep or "-",string.format("cd=%.2f",v.components.combat:GetCooldown()))
        end
        local function incoming() taken=taken+1 trace("taken") end
        local function delta(_,d)
            if d and (d.amount or 0)<0 then lost=lost-d.amount end
        end
        local function hit(_,d)
            if d.target==v then given=given+1 trace("given") end
        end
        v:ListenForEvent("newstate",function()
            if done then return end
            if v.sg:HasStateTag("attack") then swings=swings+1 end
            trace("state")
        end)
        a:ListenForEvent("attacked",incoming)
        a:ListenForEvent("healthdelta",delta)
        a:ListenForEvent("onhitother",hit)
        if ok then assert(require("wicker_combat_targets").Current(job)==v) end
        local function finish(outcome)
            if done then return end
            done=true
            follow:Cancel()
            if deathcb then a:RemoveEventCallback("death",deathcb) end
            a:RemoveEventCallback("attacked",incoming)
            a:RemoveEventCallback("healthdelta",delta)
            a:RemoveEventCallback("onhitother",hit)
            results[j.name]=results[j.name] or {}
            table.insert(results[j.name],{outcome=outcome,lost=lost,taken=taken,time=GetTime()-start})
            out("TRIAL hunt",j.name,j.index,"outcome="..outcome,string.format("time=%.1f",GetTime()-start),
                string.format("hp_lost=%.2f",lost),"hits_taken="..taken,"hits_given="..given,
                "windups="..swings,"runs="..windows,string.format("chase=%.2f",chase),"order="..tostring(job and job.id),"receipt="..tostring(state.lastPlayerOrder))
            if v:IsValid() and not v.components.health:IsDead() then v:Remove() end
            if job and state.playerOrder==job then Orders.Scripted("hunt-test","cancel",{}) end
            a:DoTaskInTime(3,nextTrial)
        end
        if not ok then finish("refused") return end
        v:ListenForEvent("death",function() died=GetTime() end)
        deathcb=function() finish("dead") end
        a:ListenForEvent("death",deathcb)
        local sampled=0
        local function poll()
            if done then return end
            if cfg.trace and sampled<GetTime() then
                sampled=GetTime()+.25
                trace("sample")
            end
            if state.playerOrder~=job then
                local receipt=state.lastPlayerOrder or ""
                local matched=receipt:find("#"..job.id.." ",1,true)==1 and receipt:find("Tile cleared",1,true)
                out("RECEIPT",job.id,"death_delay="..(died and string.format("%.2f",GetTime()-died) or "-"),"matched="..tostring(not not matched))
                finish(died and job.kills==1 and not job.cancel and matched and "killed" or "no_receipt")
                return
            end
            if GetTime()-start>(cfg.limit or 120) then finish("timeout") return end
            -- A long boss hunt must not run into the night: darkness is not
            -- what the trial measures.
            if not TheWorld.state.isday then TheWorld:PushEvent("ms_setphase","day") end
            a:DoTaskInTime(.1,poll)
        end
        poll()
    end)
end
nextTrial()
