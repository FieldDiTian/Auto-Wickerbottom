-- Start a new, private headless forage fixture before running this script.
-- Each target is primed to pursue once. Its own brain runs the encounter.
local s=TheWorld.components.wicker_survivor
local a=s.actor
local function open(p)
    if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or #TheSim:FindEntities(p.x,0,p.z,42,nil,{"INLIMBO"},{"hostile","frog","mosquito","epic","beefalo","tentacle"})>0 then return end
    for i=0,11 do
        local theta=i*math.pi/6
        local x,z=p.x+18*math.cos(theta),p.z+18*math.sin(theta)
        if not TheWorld.Map:IsAboveGroundAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return end
    end
    return true
end
local origin=a:GetPosition()
if not open(origin) then
    origin=nil
    for _,n in ipairs(TheWorld.topology.nodes) do
        local p=Vector3(n.x,0,n.y)
        if open(p) then origin=p;break end
    end
end
assert(origin,"no open area for ordinary wave")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
local function equip(name)
    local v=SpawnPrefab(name)
    a.components.inventory:GiveItem(v)
    a.components.inventory:Equip(v)
    return v
end
local weapon=equip("spear")
equip("footballhat")
local food=SpawnPrefab("meat_dried")
food.components.stackable:SetStackSize(6)
a.components.inventory:GiveItem(food)
local q={a=a,actor=a,origin=origin,active={},stage=0}
DUEL_CASE=q
local function nextCase()
    for _,mob in ipairs(q.active) do if mob:IsValid() then mob:Remove() end end
    q.active={}
    q.stage=q.stage+1
    if q.stage>3 then print("[TimedDuel] PASS");q.probe:Cancel();return end
    q.name=({"hound","mosquito","pair"})[q.stage]
    q.started=GetTime();q.last=0;q.hits=0;q.dodges=0;q.retreats=0;q.misses=0;q.killed=false;q.taken=0;q.maxTravel=0
    q.steps={}
    for _,r in ipairs(s.history) do q.steps[r]=true end
    a.Physics:Teleport(origin:Get())
    for i=1,(q.name=="pair" and 2 or 1) do
        local v=SpawnPrefab(q.name=="pair" and "hound" or q.name)
        v.entity:SetCanSleep(false)
        v.Physics:Teleport(origin.x+(i==1 and 5 or 8),0,origin.z+(i==1 and 0 or 3))
        v.components.combat:SetTarget(a)
        v:ListenForEvent("death",function(_,data) if data.afflicter==a then q.killed=true end end)
        v:ListenForEvent("onmissother",function(_,data) if data and data.target==a then q.misses=q.misses+1 end end)
        q.active[#q.active+1]=v
    end
    print("[TimedDuel] START",q.name,weapon.prefab,a.components.health.currenthealth)
end
a:ListenForEvent("onhitother",function(_,data)
    if data and data.weapon==weapon and data.target==q.active[1] and data.from_doattack and not data.redirected and (data.damageresolved or 0)>0 then
        q.hits=q.hits+1
        print("[TimedDuel] HIT",q.name,q.hits,data.target.components.health.currenthealth,q.dodges)
    end
end)
a:ListenForEvent("attacked",function(_,data)
    if data and (data.attacker==q.active[1] or data.attacker==q.active[2]) then q.taken=q.taken+1 end
end)
q.probe=TheWorld:DoPeriodicTask(.15,function()
    if not q.started then return end
    for _,r in ipairs(s.history) do
        if not q.steps[r] then
            q.steps[r]=true
            if r.event=="step" and r.action then
                if string.sub(r.action,1,6)=="DODGE_" then q.dodges=q.dodges+1 end
                if r.action=="RETREAT_ESCAPE" then q.retreats=q.retreats+1 end
            end
        end
    end
    q.maxTravel=math.max(q.maxTravel,a:GetPosition():Dist(origin))
    local elapsed=GetTime()-q.started
    local v=q.active[1]
    local released=q.name=="mosquito" and not q.killed and q.hits>0 and q.dodges>0 and q.misses>0 and q.taken==0 and v:IsValid() and
        v.components.combat.target==nil and not a:IsNear(v,require("wicker_pond_threat").Range(v)+2)
    if q.killed and q.hits>=2 and q.dodges>0 or released or q.name=="pair" and q.retreats>0 and q.maxTravel>4 and q.hits==0 then
        print("[TimedDuel] RESULT",q.name,q.hits,q.dodges,q.misses,q.retreats,q.maxTravel,q.taken,a.components.health.currenthealth,released and "disengaged" or q.killed and "killed" or "escaped")
        q.started=nil
        TheWorld:DoTaskInTime(.5,nextCase)
    elseif q.last+5<elapsed then
        q.last=elapsed
        local v=q.active[1]
        print("[TimedDuel] TRACE",q.name,v:IsValid() and v.sg.currentstate.name,v:IsValid() and a:GetPosition():Dist(v:GetPosition()),q.hits,q.dodges,q.misses,s.machine.current and s.machine.current.id,s.machine.pending and s.machine.pending.name,a.components.health.currenthealth)
    end
end)
TheSim:SetTimeScale(2)
nextCase()
