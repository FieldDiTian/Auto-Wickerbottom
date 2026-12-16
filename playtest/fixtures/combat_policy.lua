-- Two real enemies on the selected tile. A neutral neighbour stays untouched.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
local w=TheWorld
local owner=w.components.wicker_survivor
local a=owner.actor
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
local Targets=require("wicker_combat_targets")
local area=require("wicker_command_area")
local mark=Vector3(w.Map:GetTileCenterPoint(origins[1]:Get()))
local function spawn(k,x,z)
    local v=SpawnPrefab(k)
    v.entity:SetCanSleep(false)
    v.Physics:Teleport(mark.x+x,0,mark.z+z)
    return v
end
local hit=0
a:ListenForEvent("attacked",function() hit=hit+1 end)
a.Physics:Teleport(mark.x-12,0,mark.z)
local x,y=spawn("spider",1.7,1.7),spawn("spider",-.7,-1)
local bystander=spawn("beefalo",-2.4,0)
local areaKills=0
local function down() areaKills=areaKills+1 end
x:ListenForEvent("death",down)
y:ListenForEvent("death",down)
local function order(kind)
    local ok,msg=orders.Scripted("tile-test",kind,{x=mark.x-1.9,z=mark.z})
    assert(ok,msg)
    return owner.playerOrder
end
local job=order("hunt")
assert(job.x==mark.x and job.z==mark.z)
assert(area.InTile(job,x:GetPosition()) and not area.InTile(job,bystander:GetPosition()))
assert(Targets.HuntTarget()~=bystander)
local function checkRetreat()
    a.Physics:Teleport(mark:Get())
    a.components.health:SetCurrentHealth(25)
    order("hold")
    local attacker=spawn("pigman",7,0)
    attacker.components.combat:SetTarget(a)
    local since=GetTime()
    local retreating
    local monitor
    monitor=w:DoPeriodicTask(FRAMES,function()
        local flight=a._wickerBrain.flight
        if flight and flight.action.wickerRetreat then retreating=true end
        assert(attacker.components.health:GetPercent()==1 and GetTime()-since<6,"expected retreat at 20%")
        if retreating and a:GetPosition():DistSq(mark)>4 then
            monitor:Cancel()
            print("[Duel] TRIAL retreat from attacker at 25/125, no counter")
            print("[Duel] DONE")
        end
    end)
end
local start=GetTime()
local task
task=w:DoPeriodicTask(.1,function()
    if owner.playerOrder==job then
        assert(GetTime()-start<115,"tile timed out")
        return
    end
    task:Cancel()
    print("[Duel] TRIAL tile kills="..areaKills.." hp="..a.components.health.currenthealth.." hits="..hit.." outside="..bystander.components.health:GetPercent().." "..tostring(owner.lastPlayerOrder))
    assert(areaKills==2 and job.kills==2 and bystander.components.health:GetPercent()==1 and owner.lastPlayerOrder:find("Tile cleared",1,true))
    bystander:Remove()
    local empty=order("hunt")
    w:DoTaskInTime(2,function()
        assert(not owner.playerOrder and not empty.kills and owner.lastPlayerOrder:find("Tile cleared",1,true))
        print("[Duel] TRIAL empty tile completed")
        a.components.health:SetCurrentHealth(25)
        local target=spawn("pigman",0,0)
        local low=order("hunt")
        w:DoTaskInTime(2,function()
            assert(not low.kills and target.components.health:GetPercent()==1 and owner.playerOrder==low)
            print("[Duel] TRIAL floor 25/125 no attack")
            orders.Scripted("tile-test","cancel",{})
            w:DoTaskInTime(2,function()
                assert(not Targets.HuntTarget() and owner.playerOrder~=low)
                target:Remove()
                a.components.health:SetCurrentHealth(125)
                a.Physics:Teleport(mark.x-10,0,mark.z)
                order("hold")
                local wait
                wait=w:DoPeriodicTask(FRAMES,function()
                    local flight=a._wickerBrain.flight
                    if flight and flight.action.wickerPost and area.InTile(owner.standby,a:GetPosition()) then
                        wait:Cancel()
                        orders.Scripted("tile-test","cancel",{})
                        w:DoTaskInTime(1,function()
                            assert(not owner.standby)
                            print("[Duel] TRIAL cancelled post on entry")
                            checkRetreat()
                        end)
                    end
                end)
            end)
        end)
    end)
end)
