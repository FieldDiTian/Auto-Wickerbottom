-- Hunt orders with the real brain and the real Guide order path. Run on a
-- smoke-mode (offline) server after SMOKE PASS. Each trial heals her, gives
-- her the kit, spawns one creature 12 away that is not after her, marks it
-- with a scripted "hunt" order and records how the order ends.
--
-- DUEL_CONFIG = {cases={"spider",...}, trials=3, limit=120, timescale=2,
--   kit={"spear"}, stance="normal"}
local cfg=DUEL_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local Orders=require("wicker_player_orders")
local state=TheWorld.components.wicker_survivor
assert(require("wicker_combat_stance").Set(cfg.stance or "normal"))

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
    local n,kills,lost,time=0,0,0,0
    for _,r in ipairs(results[name] or {}) do
        n=n+1 lost=lost+r.lost
        if r.outcome=="killed" then kills=kills+1 time=time+r.time end
    end
    out("SUMMARY hunt "..name,"trials="..n,"kills="..kills,"kill_time="..(kills>0 and string.format("%.1f",time/kills) or "-"),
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
        local maxhp=a.components.health.maxhealth
        local start=GetTime()
        TheSim:SetTimeScale(cfg.timescale or 2)
        local ok,message=Orders.Scripted("hunt-test","hunt",{x=spot.x,z=spot.z})
        out("ISSUE",j.name,j.index,"accepted="..tostring(ok),tostring(message))
        local done=false
        local function finish(outcome)
            if done then return end
            done=true
            local lost=maxhp-a.components.health.currenthealth
            if outcome=="dead" then lost=maxhp end
            results[j.name]=results[j.name] or {}
            table.insert(results[j.name],{outcome=outcome,lost=lost,time=GetTime()-start})
            out("TRIAL hunt",j.name,j.index,"outcome="..outcome,string.format("time=%.1f",GetTime()-start),
                string.format("hp_lost=%.0f",lost),"order="..tostring(state.lastPlayerOrder))
            if v:IsValid() and not v.components.health:IsDead() then v:Remove() end
            if state.playerOrder then Orders.Scripted("hunt-test","cancel",{}) end
            a:DoTaskInTime(3,nextTrial)
        end
        if not ok then finish("refused") return end
        v:ListenForEvent("death",function() a:DoTaskInTime(1,function() finish("killed") end) end)
        local deathcb=function() finish("dead") end
        a:ListenForEvent("death",deathcb)
        local function poll()
            if done then return end
            if not state.playerOrder and GetTime()-start>1 then
                finish(v:IsValid() and not v.components.health:IsDead() and "order_ended" or "killed")
                return
            end
            if GetTime()-start>(cfg.limit or 120) then finish("timeout") return end
            -- A long boss hunt must not run into the night: darkness is not
            -- what the trial measures.
            if not TheWorld.state.isday then TheWorld:PushEvent("ms_setphase","day") end
            a:DoTaskInTime(.5,poll)
        end
        poll()
    end)
end
nextTrial()
