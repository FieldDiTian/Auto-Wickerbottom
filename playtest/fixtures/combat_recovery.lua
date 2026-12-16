-- Offline, one world. Inject a pursuer only when the original pickup is in flight.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
local w=TheWorld
local owner=w.components.wicker_survivor
local a=owner.actor
local brain=a._wickerBrain
local orders=require("wicker_player_orders")
local inv=a.components.inventory
local function out(...) print("[Audit]",...) end
local function clear(p)
    if not w.Map:IsAboveGroundAtPoint(p:Get()) or
        #TheSim:FindEntities(p.x,0,p.z,29,nil,{"INLIMBO"},{"hostile","monster","animal","epic","beefalo","tentacle","structure","pig","merm"})>0 then return false end
    for i=0,7 do
        local x,z=p.x+16*math.cos(i*PI/4),p.z+16*math.sin(i*PI/4)
        if not w.Map:IsAboveGroundAtPoint(x,0,z) or not w.Pathfinder:IsClear(p.x,0,p.z,x,0,z,{ignorewalls=false}) then return false end
    end
    return #TheSim:FindEntities(p.x+10,0,p.z,5,{"_inventoryitem"},{"INLIMBO"})==0
end
local origins={}
for _,n in ipairs(w.topology.nodes) do
    local p=Vector3(n.x,0,n.y)
    if clear(p) and (not origins[1] or p:DistSq(origins[1])>2500) then origins[#origins+1]=p end
    if #origins>=2 then break end
end
assert(origins[1],"no strip")
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
for _,k in ipairs({"spear","armorwood","footballhat","cane"}) do inv:GiveItem(SpawnPrefab(k)) end
TheSim:SetTimeScale(2)
local cases={"spider","hound"}
local function ground(name,p)
    local i=SpawnPrefab(name)
    i.Transform:SetPosition(p:Get())
    return i
end
local index=0
local function start()
    index=index+1
    local kind=cases[index]
    if not kind then print("[Duel] ".."DONE") return end
    local p=origins[index] or origins[1]
    a.Physics:Teleport(p:Get())
    local center=p+Vector3(10,0,0)
    local first=ground("flint",center-Vector3(2,0,0))
    local second=ground("rocks",center+Vector3(2,0,0))
    local accepted,why=orders.Scripted("local-test","collect",{x=center.x,z=center.z})
    assert(accepted,why)
    local job=owner.playerOrder
    local t=GetTime()
    local enemy,death,combat,returned,timer
    local got={}
    local function pickup(_,d)
        local act=d.action
        if not act or act.action~=ACTIONS.PICKUP or owner.playerOrder~=job then return end
        local item=act.target
        if item~=first and item~=second then return end
        local key=item.prefab
        local _,old=inv:Has(key,1)
        act:AddSuccessAction(function()
            local _,after=inv:Has(key,1)
            if after>old and death then got[key]=true end
            out("PICKUP",job.id,key,item.GUID,old,after,"post_death",death~=nil)
        end)
    end
    a:ListenForEvent("performaction",pickup)
    timer=w:DoPeriodicTask(FRAMES,function()
        local cur=brain.machine.current
        local flight=brain.flight
        if not enemy and flight and flight.action.action==ACTIONS.PICKUP and flight.action.target==first and a:GetDistanceSqToInst(first)>4 then
            enemy=ground(kind,a:GetPosition()+Vector3(4,0,0))
            enemy.entity:SetCanSleep(false)
            if enemy.components.sleeper then enemy.components.sleeper:SetSleepTest(function()return false end) end
            enemy:ListenForEvent("death",function() death=GetTime() out("DEATH",job.id,kind,death-t) end)
            enemy.components.combat:SetTarget(a)
            out("INTERRUPT",job.id,kind,enemy.GUID,flight.action.action.id,first.GUID,second.GUID,a.components.health:IsInvincible())
        end
        if enemy and cur and cur.id=="survive_pursuit" then combat=true end
        if death and not returned and cur and cur.id=="player_order" and owner.playerOrder==job then returned=GetTime()-death end
        if owner.playerOrder~=job or GetTime()-t>55 or a.components.health:IsDead() then
            timer:Cancel()
            a:RemoveEventCallback("performaction",pickup)
            local ok=combat and death and returned and got.flint and got.rocks and owner.playerOrder~=job and not job.cancel and job.message and job.message:find("Marked area cleared",1,true)
            print("[Duel] ".."TRIAL recovery "..kind.." order="..job.id.." verified="..tostring(not not ok).." resumed_after="..tostring(returned).." hp="..a.components.health.currenthealth.." msg="..tostring(job.message))
            assert(ok,"interrupted pickup did not resume and complete")
            w:DoTaskInTime(2,start)
        end
    end)
end
w:DoTaskInTime(1,start)
