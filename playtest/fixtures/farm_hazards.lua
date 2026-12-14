assert(TheNet:IsDedicatedOfflineCluster())
local f=TheWorld.components.wicker_test_site.frame
local s=TheWorld.components.wicker_survivor
local a=s.actor
local b=a._wickerBrain
local function pt(u,v) return Vector3(f.x+u*f.dx-v*f.dz,0,f.z+u*f.dz+v*f.dx) end
local function spawn(name,u,v)
    local item=assert(SpawnPrefab(name))
    item.Transform:SetPosition(pt(u,v):Get())
    return item
end
for _,name in ipairs({"torch","torch","farm_hoe","wateringcan","twigs","cutgrass","meatballs"}) do
    local item=SpawnPrefab(name)
    if item.components.stackable then item.components.stackable:SetStackSize(6) end
    a.components.inventory:GiveItem(item)
end
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,46,nil,{"INLIMBO"})) do
    if v.components.pickable and not v:HasTag("farm_plant") or v.prefab=="beefalo" or v.prefab=="birdcage" then v:Remove() end
end
local origin=pt(-8,7)
a.Physics:Teleport(origin:Get())
local l=spawn("fence_electric",.5,4.5)
local r=spawn("fence_electric",.5,13.5)
l.components.electricconnector:ConnectTo(r)
local field=assert(l.components.electricconnector.fields[r])
local plant=spawn("lunarthrall_plant",8,-5.8)
local Shade=require("wicker_brightshade")
local safe,bad={},{}
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,21,nil,{"INLIMBO"})) do
    if v.prefab=="farm_plant_carrot" then
        v.components.growable:DoGrowth()
        assert(v:HasTag("tendable_farmplant"))
        local t=Shade.Near(v:GetPosition()) and bad or safe
        t[#t+1]=v
    end
end
print("[PlotCase] start",#safe,#bad,origin,a.components.inventory:IsInsulated())
assert(#safe==6 and #bad==2)
local n,failed,shocks,detoured,unsafe,tended=0,0,0,0,0,0
local cleared,confirmed=nil,{}
a:ListenForEvent("electrocute",function() shocks=shocks+1 end)
local timer
local start=GetTime()
timer=TheWorld:DoPeriodicTask(.2,function()
    while n<#s.history do
        n=n+1
        local e=s.history[n]
        if e.event=="failed" then failed=failed+1 end
        if e.event=="step" and e.action=="INTERACT_WITH" and e.target=="farm_plant_carrot" then
            confirmed[e.trace.guid]=true
            tended=tended+1
        end
        if e.action=="FOLLOW_COAST" and e.event=="step" then detoured=detoured+1 end
    end
    local act=b.flight and b.flight.action
    if act and act.target and act.target:IsValid() and act.target:HasTag("farm_plant") and Shade.Near(act.target:GetPosition()) then unsafe=unsafe+1 end
    local count=0
    for _,v in ipairs(safe) do
        if confirmed[v.GUID] and not v:HasTag("tendable_farmplant") then count=count+1 end
    end
    local recovered=0
    for _,v in ipairs(bad) do
        if confirmed[v.GUID] and not v:HasTag("tendable_farmplant") then recovered=recovered+1 end
    end
    if not cleared and count==#safe and tended>=#safe then
        print("[PlotCase] safe crops",count,"inside",recovered,"failures",failed,"time",GetTime()-start)
        if recovered>0 then unsafe=unsafe+1 end
        plant:Remove()
        cleared=true
    end
    if tended>=8 or GetTime()-start>75 then
        timer:Cancel()
        local ok=cleared and tended==8 and count==6 and recovered==2 and detoured>0 and unsafe==0 and failed==0 and shocks==0 and not field.targets[a]
        print("[PlotCase] "..(ok and "PASS" or "FAIL"),"safe",count,"resumed",recovered,"tended",tended,"failures",failed,"shocks",shocks,"detours",detoured,"unsafe",unsafe,"contact",field.targets[a],"time",GetTime()-start)
    end
end)
TheSim:SetTimeScale(2)
