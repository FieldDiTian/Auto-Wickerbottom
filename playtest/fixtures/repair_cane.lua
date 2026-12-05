-- Staging is confined to a disposable forage-mode world. After setup, only
-- stock targets change; equipment, movement, sewing and work belong to the AI.
local world=TheWorld
assert(world.ismastersim and TheNet:IsDedicatedOfflineCluster() and not world:HasTag("cave"))
local owner=world.components.wicker_survivor
local a=assert(owner.actor)
local inv=a.components.inventory
local hearth=world.components.wicker_hearth
assert(not hearth:GetHome(),"new forage-mode sandbox required")
local canWalk={ignorewalls=false,ignorecreep=true,allowocean=false}
local function open(p)
    return world.Map:IsPassableAtPoint(p:Get()) and world.Map:IsAboveGroundAtPoint(p:Get())
        and not world.Map:IsPointNearHole(p) and not world.Map:IsGroundTargetBlocked(p)
end
local origin,direction
local function site(p)
    if not open(p) or #TheSim:FindEntities(p.x,0,p.z,42,nil,{"INLIMBO"},{"hostile","tentacle","pond","beehive"})>0 then return end
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,72,{"_inventoryitem"},{"INLIMBO"})) do
        if v.prefab=="log" or v.prefab=="twigs" and v:GetPosition():DistSq(p)<24^2 then return end
    end
    for n=0,7 do
        local u=Vector3(math.cos(n*PI/4),0,math.sin(n*PI/4))
        local last=p+u*36
        if world.Pathfinder:IsClear(p.x,0,p.z,last.x,0,last.z,canWalk) then
            local clear=true
            for i=0,36,2 do if not open(p+u*i) then clear=false;break end end
            if clear then origin,direction=p,u;return true end
        end
    end
end
if not site(a:GetPosition()) then
    for _,node in ipairs(world.topology.nodes) do if site(Vector3(node.x,0,node.y)) then break end end
end
assert(origin,"expected an open route from a hearth to a safe, wild tree")
world:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
world:PushEvent("ms_setseason","autumn")
world:PushEvent("ms_setphase","day")
world:PushEvent("ms_forceprecipitation",false)
a.Physics:Teleport(origin:Get())
local function place(name,pos)
    local v=assert(SpawnPrefab(name));v.Transform:SetPosition(pos:Get());return v
end
local perpendicular=Vector3(-direction.z,0,direction.x)
hearth:SetHome(place("firepit",origin-perpendicular*2):GetPosition())
for _,key in ipairs({"log","dug_sapling","dug_grass","dug_berrybush","dug_berrybush2","dug_berrybush_juicy",
    "twigs","rocks","flint","charcoal","cutgrass","lightbulb","poop","fig","glommerfuel","preparedfood",
    "pigskin","goldnugget","meat","berries","seeds","rock_avocado_fruit_ripe"}) do hearth:SetTarget(key,0) end
local function give(name)
    local item=assert(SpawnPrefab(name))
    inv:GiveItem(item)
    assert(item.components.inventoryitem:GetGrandOwner()==a,"starting pack has no room for "..name)
    return item
end
local kit=give("sewing_kit")
local cane=give("cane")
local axe=give("axe")
local outfit={}
for _,name in ipairs({"heatrock","umbrella","eyebrellahat","trunkvest_winter"}) do
    local item=give(name)
    item.components.fueled:SetPercent(.15)
    assert(item:HasTag("needssewing"),"native sewing unavailable on "..name)
    outfit[item]={fuel=item.components.fueled.currentfuel}
end
local food=give("meat_dried")
food.components.stackable:SetStackSize(6)
a.components.health:SetPercent(1);a.components.hunger:SetPercent(.98);a.components.sanity:SetPercent(.98)
a.components.temperature:SetTemperature(24)
local trial={phase="repair",repaired=0,kitUses=kit.components.finiteuses:GetUses(),start=GetTime(),chops=0,travel=0}
rawset(_G,"WICKER_REPAIR_CANE_QA",trial)
local function hands() return inv:GetEquippedItem(EQUIPSLOTS.HANDS) end
local function step() return owner.machine and owner.machine.pending and owner.machine.pending.name or "-" end
local function record(label,...) print("[RepairCaneQA] "..label,...) end
local function fail(message) trial.error=trial.error or message end
local sewn=kit.components.sewing.onsewn
kit.components.sewing.onsewn=function(tool,item,doer)
    if sewn then sewn(tool,item,doer) end
    local row=outfit[item]
    if not row or doer~=a then return end
    local fuel=item.components.fueled
    local uses=tool:IsValid() and tool.components.finiteuses:GetUses() or 0
    if step()~="REPAIR_GEAR" or fuel.currentfuel<=row.fuel or uses~=trial.kitUses-1 then fail("sewing did not raise target durability and spend one kit use") end
    if not row.confirmed then row.confirmed=true;trial.repaired=trial.repaired+1 end
    record("SEW",item.prefab,item.GUID,row.fuel,fuel.currentfuel,trial.kitUses,uses,step())
    row.fuel,trial.kitUses=fuel.currentfuel,uses
end
a:ListenForEvent("equip",function(_,d)
    if d.item==cane then
        trial.worn=(trial.worn or 0)+1
        record("CANE",trial.phase,cane.GUID,step())
    end
end)
a:ListenForEvent("working",function(_,d)
    if trial.phase~="work" or not d or not d.target then return end
    local w=d.target.components.workable
    if w and w:GetWorkAction()==ACTIONS.CHOP then
        if hands()~=axe then fail("a native chop did not use the supplied axe");return end
        trial.chops=trial.chops+1;trial.tree=d.target
        if trial.chops==1 then record("CHOP",d.target.prefab,d.target.GUID,axe.GUID,step()) end
    end
end)
a:ListenForEvent("finishedwork",function(_,d)
    if trial.phase=="work" and trial.chops>0 and d.target==trial.tree then
        trial.phase="resume";trial.homeward=0;trial.felledAt=a:GetPosition()
        hearth:SetTarget("log",0)
        record("FELLED",trial.chops,trial.tree.GUID,axe.components.finiteuses:GetUses())
    end
end)
local function count(name) local _,num=inv:Has(name,1);return num end
local function goal(name,qty) hearth:SetTarget(name,count(name)+qty) end
local previous=a:GetPosition()
local lastPhase
local lastReport=0
local poll
poll=world:DoPeriodicTask(.1,function()
    if trial.phase~=lastPhase then lastPhase=trial.phase;record("PHASE",trial.phase,GetTime()-trial.start) end
    if GetTime()-lastReport>=14 then
        lastReport=GetTime()
        local task=owner.machine and owner.machine.current
        record("STATUS",trial.phase,trial.repaired,hands() and hands().prefab,task and task.id,step())
    end
    if trial.error or a.components.health:IsDead() or GetTime()-trial.start>270 then
        record("FAIL",trial.phase,trial.error or "timeout/death",trial.repaired,step(),hands() and hands().prefab)
        poll:Cancel();return
    end
    local here=a:GetPosition()
    local dist=here:Dist(previous)
    previous=here
    local moving=hands()==cane and a.sg:HasStateTag("moving") and dist>0 and dist<3
    if trial.phase=="repair" then
        if trial.repaired<4 or hands()~=cane or not trial.worn then return end
        trial.phase="travel"
        -- The return stock target and tree are changed only when each part has
        -- settled. No simulated equipment exchange or action is submitted.
        trial.twig=count("twigs")
        place("twigs",origin+direction*21)
        goal("twigs",1)
    elseif trial.phase=="travel" then
        if moving then trial.travel=trial.travel+dist end
        if count("twigs")<=trial.twig or trial.travel<3 then return end
        record("TRAVEL",trial.travel,cane.components.equippable:GetWalkSpeedMult(),inv:GetEquippedItem(EQUIPSLOTS.HANDS) and inv:GetEquippedItem(EQUIPSLOTS.HANDS).prefab)
        hearth:SetTarget("twigs",0)
        place("evergreen_short",origin+direction*34)
        trial.phase="work";goal("log",2)
    elseif trial.phase=="resume" then
        if moving then trial.homeward=trial.homeward+dist end
        if trial.homeward<3 or here:Dist(origin)>13 or (trial.worn or 0)<2 then return end
        record("PASS",trial.repaired,trial.travel,trial.chops,trial.homeward,trial.worn,GetTime()-trial.start)
        poll:Cancel()
    end
end)
record("START",a.GUID,kit.GUID,cane.GUID,axe.GUID,origin)
TheSim:SetTimeScale(2)
