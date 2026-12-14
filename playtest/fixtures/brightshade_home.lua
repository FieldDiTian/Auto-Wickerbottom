assert(TheNet:IsDedicatedOfflineCluster())
local w=TheWorld
local f=w.components.wicker_test_site.frame
local owner=w.components.wicker_survivor
local a=assert(owner.actor)
local h=a._wickerBrain.house
local inv=a.components.inventory
local function pt(x,z)
    return Vector3(f.x+x*f.dx-z*f.dz,0,f.z+x*f.dz+z*f.dx)
end
local function spawn(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(pt(x,z):Get())
    return v
end
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
w:PushEvent("ms_forceprecipitation",false)
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,40,nil,{"INLIMBO","player","FX","CLASSIFIED"})) do
    local c=v.components
    if c.pickable or c.inventoryitem or c.watersource or v:HasTag("farm_plant")
        or v.prefab=="beefalo" or v:IsValid() and v:GetPhysicsRadius(0)>0 and not v:HasTag("campfire") then v:Remove() end
end
for x=-24,0,2 do
    for z=-6,6,2 do
        local tx,tz=w.Map:GetTileCoordsAtPoint(pt(x,z):Get())
        w.Map:SetTile(tx,tz,WORLD_TILES.GRASS)
    end
end
a:ClearBufferedAction()
a.components.locomotor:Stop()
a.Physics:Teleport(pt(0,0):Get())
local grass=spawn("grass",-13,0)
grass.components.pickable:OnTransplant()
grass.components.pickable:MakeBarren()
local plant=spawn("lunarthrall_plant",-19,0)
local ice=plant.components.freezable
local shade=require("wicker_brightshade")
assert(shade.Near(grass:GetPosition())==plant and not shade.Near(a:GetPosition()))
local gold=spawn("goldnugget",-2,1)
assert(inv:GiveItem(SpawnPrefab("poop")))
local issuer=spawn("wilson",0,4)
issuer.userid="OU_field"
issuer.components.inventory:Open()
local guide=SpawnPrefab("wicker_command_quill")
issuer.components.inventory:GiveItem(guide)
local order,issue
issue=w:DoPeriodicTask(FRAMES,function()
    if not require("wicker_guide_inventory").HeldBy(guide,issuer) then return end
    issue:Cancel()
    h:RefreshScene()
    local pos=grass:GetPosition()
    local ok,why=require("wicker_player_orders").Issue(issuer,guide,"fertilize",{x=pos.x,z=pos.z})
    assert(ok,why)
    order=assert(owner.playerOrder)
    assert(order.mode=="wild")
end)
local started=GetTime()
local sawWait,picked,fed,unfrozen,timer
a:ListenForEvent("performaction",function(_,data)
    local act=data.action
    if act.action==ACTIONS.PICKUP and act.target==gold then picked=true end
    if act.action==ACTIONS.FERTILIZE and act.target==grass then fed=ice:IsFrozen() end
end)
timer=w:DoPeriodicTask(.1,function()
    local function verdict(result)
        timer:Cancel()
        print("[ChoresCase] "..result)
    end
    if GetTime()-started>55 then
        return verdict("FAIL timeout wait="..tostring(sawWait).." pickup="..tostring(picked).." fertilized="..tostring(fed).." unfreeze="..tostring(unfrozen))
    end
    if not order then return end
    if not sawWait and order.message and order.message:find("Active Brightshade",1,true) then sawWait=true end
    if not unfrozen and not ice:IsFrozen() then
        if shade.Near(a:GetPosition()) then return verdict("FAIL entered active zone") end
        if picked and inv:Has("goldnugget",1) and sawWait then
            if owner.playerOrder~=order then return verdict("FAIL dropped order while blocked") end
            ice:Freeze(90)
            ice:Thaw(90)
            print("[ChoresCase] safe pickup during wait, freezing plant")
        end
    elseif not unfrozen and not owner.playerOrder then
        if not fed or grass.components.pickable:CanBeFertilized() or order.fertilized~=1 then return verdict("FAIL no native fertilizer effect") end
        if not ice:IsThawing() then return verdict("FAIL missing native thaw") end
        ice:Unfreeze()
        if shade.Near(a:GetPosition())~=plant then return verdict("FAIL danger missing") end
        unfrozen=true
    elseif unfrozen and not shade.Near(a:GetPosition()) and not a.components.health:IsDead() then
        return verdict("PASS safe pickup, same order fertilized during thaw, escaped after unfreeze")
    end
end)
