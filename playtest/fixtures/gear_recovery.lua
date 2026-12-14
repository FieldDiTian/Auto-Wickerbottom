assert(TheNet:IsDedicatedOfflineCluster())
local o=TheWorld.components.wicker_survivor
local a=o.actor
local b=a._wickerBrain
local h=b.house
local home=b:Home()
local inv=a.components.inventory
local permit=require("wicker_craft_permission")
local builder=a.components.builder
local orders=require("wicker_player_orders")
local knowledge=require("wicker_knowledge")
assert(o._craftChat and builder._wickerCraftGuard)
local count=0
local send=o._craftChat
o._craftChat=function(id,item,answer)
    send(id,item,answer)
    print("[GearCase] chat",id,item,answer)
    if answer==4 then count=count+1 end
end
local function give(name,n)
    local v=SpawnPrefab(name)
    if n then v.components.stackable:SetStackSize(n) end
    inv:GiveItem(v)
    return v
end
local function ground(name,pos)
    local v=SpawnPrefab(name)
    v.Transform:SetPosition(pos:Get())
    return v
end
local p={userid="isolated-reply",HasTag=function()return false end,IsValid=function()return true end}
give("twigs",12)
give("cutgrass",14)
local function amount(name) return select(2,inv:Has(name,1)) end
local before=amount("twigs")
assert(not builder:DoBuild("torch") and amount("twigs")==before)
assert(o._craftQuestion and o._craftQuestion.item=="torch")
assert(permit.Reply(o,p,o._craftQuestion.id,2))
assert(builder:DoBuild("torch"))
assert(not builder:DoBuild("torch") and o._craftQuestion.item=="torch")
assert(permit.Reply(o,p,o._craftQuestion.id,3))
assert(not builder:DoBuild("torch") and not o._craftQuestion and count==2)
print("[GearCase] authorization",before,amount("twigs"),count)
local pt
for i=0,23 do
    local d=Vector3(math.cos(i*math.pi/12),0,math.sin(i*math.pi/12))
    local pos=home+d*14
    if TheWorld.Map:IsPassableAtPoint(pos:Get()) and TheWorld.Map:IsPassableAtPoint((pos+d*5):Get())
        and TheWorld.Pathfinder:IsClear(home.x,0,home.z,pos.x,0,pos.z,{}) then pt=pos;break end
end
assert(pt)
-- Start with the actual stock death drops. Scatter her original hat
-- beyond the mark on accessible ground and temporarily delay its pickup.
a._wickerPackViewers={[p]=true}
b:PauseForInspection()
a.Physics:Teleport(pt:Get())
local eye=SpawnPrefab("eyebrellahat")
inv:Equip(eye)
print("[GearCase] worn",eye.GUID)
a.components.health:Kill()
local function collect()
    assert(a._wickerDeathGear and a._wickerDeathGear[eye])
    eye.Transform:SetPosition((pt+(pt-home):GetNormalized()*5):Get())
    print("[GearCase] revived",eye.GUID,eye:GetPosition():Dist(pt))
    h:failed(eye,6)
    local hammer=ground("hammer",pt+Vector3(0,0,1))
    local lamp=ground("lantern",pt)
    lamp.components.inventoryitem:OnDropped()
    local hat=ground("walrushat",pt+Vector3(-1,0,0))
    local sister=ground("hammer",home+Vector3(-7,0,0))
    local function stocked(n,dx)
        local chest=ground("treasurechest",home+Vector3(dx,0,-4))
        local silk=SpawnPrefab("silk")
        silk.components.stackable:SetStackSize(n)
        chest.components.container:GiveItem(silk)
        return silk
    end
    local small=stocked(3,2)
    local large=stocked(15,7)
    local delivery=ground("silk",pt+Vector3(0,0,-1))
    delivery.components.stackable:SetStackSize(2)
    h:RefreshScene()
    h.materialHome=home
    assert(require("wicker_recovery").Existing(h,"eyebrellahat")==eye)
    assert(require("wicker_survival").HomeLamp(h,home).item==lamp)
    assert(select(2,knowledge.Plan(h,"eyebrellahat"))=="recover_existing_gear")
    assert(select(2,knowledge.Plan(h,"torch"))=="use_existing_light")
    a._wickerPackViewers=nil
    b:WakeForDecision()
    assert(orders.Scripted("fixture","collect",{x=pt.x,z=pt.z}))
    local function remaining(v)
        return v:IsValid() and not v.components.inventoryitem.owner and v:GetPosition():Dist(pt)<4
    end
    local start=GetTime()
    local paused,at,pos,check
    check=TheWorld:DoPeriodicTask(.1,function()
        local t=GetTime()-start
        if h.actor.components.inventory:Has("silk",1) then
            assert(not lamp.components.machine:IsOn(),"lantern still burning while clearing the mark")
        end
        if not paused and b.flight and o.playerOrder and o.machine.phase=="travel" then
            a._wickerPackViewers={[p]=true}
            b:PauseForInspection()
            at,pos,paused=t,a:GetPosition(),true
        elseif at and t-at>=2 then
            local moved=pos:Dist(a:GetPosition())
            print("[GearCase] paused",t-at,moved)
            assert(moved<.5 and not b.flight)
            a._wickerPackViewers=nil
            b:WakeForDecision()
            at=nil
        end
        if not o.playerOrder or t>100 then
            check:Cancel()
            local c=lamp.components
            local stored=c.inventoryitem.owner
            local ok=not o.playerOrder and paused and stored and not c.machine:IsOn() and not remaining(eye) and not remaining(hammer) and not remaining(hat) and hammer:GetPosition():Dist(eye:GetPosition())>2
            local near=hammer:GetPosition():Dist(sister:GetPosition())
            local smallN,largeN=small.components.stackable:StackSize(),large.components.stackable:StackSize()
            print("[GearCase] sorted",near,smallN,largeN)
            ok=ok and near<1.5 and smallN==3 and largeN==17 and eye:IsValid()
                and not a._wickerDeathGear[eye] and not eye.components.inventoryitem.owner
                and eye:GetPosition():Dist(pt)>5.4 and not (o._craftQuestion and o._craftQuestion.item=="eyebrellahat")
            print("[GearCase] "..(ok and "PASS" or "FAIL"),"time",t,"lamp",stored and stored.prefab,c.machine:IsOn(),"left",remaining(eye),remaining(hammer),remaining(hat),"dist",hammer:GetPosition():Dist(eye:GetPosition()),"last",o.lastPlayerOrder)
        end
    end)
end
local revived,watch
watch=TheWorld:DoPeriodicTask(.2,function()
    if not revived and a:HasTag("playerghost") then
        revived=true
        a:PushEvent("respawnfromghost")
    elseif revived and not a:HasTag("playerghost") and not a:HasTag("reviving")
        and not a.components.health:IsDead() and not a.sg:HasStateTag("busy") then
        watch:Cancel()
        collect()
    end
end)
TheSim:SetTimeScale(2)
