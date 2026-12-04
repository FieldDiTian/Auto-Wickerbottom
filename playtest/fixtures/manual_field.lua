-- Server console fixture for the manual guide and field test world. Can be installed
-- before character selection; only the first connected Wilson receives a kit.
local world=TheWorld
assert(world.ismastersim and TheNet:IsDedicatedOfflineCluster() and not world:HasTag("cave"))
if not world.components.wicker_test_site then world:AddComponent("wicker_test_site") end
local state=world.components.wicker_test_site
if state.frame and state.frame.manualFieldReady then
    print("[ManualField] ALREADY_PREPARED")
    return
end
if world._wickerManualFieldJob then return end
local function pos(frame,u,v)
    return Vector3(frame.x+u*frame.dx-v*frame.dz,0,frame.z+u*frame.dz+v*frame.dx)
end
local function openPoint(frame,spots,spacing)
    local map=world.Map
    for _,uv in ipairs(spots) do
        local p=pos(frame,uv[1],uv[2])
        if map:IsPassableAtPoint(p:Get()) and not map:IsPointNearHole(p)
            and not map:IsGroundTargetBlocked(p) and map:IsDeployPointClear(p,nil,spacing) then return p end
    end
    error("no clear space beside the demo field")
end
local function chestAt(frame)
    if frame.manualFieldChest then
        local p=frame.manualFieldChest
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,.4,{"structure"},{"INLIMBO","burnt"})) do
            if v.prefab=="treasurechest" then return v end
        end
        error("the prepared field chest moved before setup completed")
    end
    local p=openPoint(frame,{{4,6},{4,7},{6,4},{8,4},{10,4},{12,4}},1)
    local chest=assert(SpawnPrefab("treasurechest"))
    chest.Transform:SetPosition(p:Get())
    frame.manualFieldChest={x=p.x,z=p.z}
    return chest
end
local function count(container,name)
    local _,n=container:Has(name,1)
    return n or 0
end
local function grant(container,name,wanted)
    for i=count(container,name)+1,wanted do
        local item=assert(SpawnPrefab(name),name)
        -- A rejected native GiveItem can fall to the ground. Such a test kit
        -- must never activate its papyrus until a player deliberately drops it.
        item._wickerCraftDelivery=true
        if container:CanAcceptCount(item,1)>=1 then container:GiveItem(item) end
        if item.components.inventoryitem:GetGrandOwner()~=container.inst then
            if not item.components.inventoryitem.owner then item:Remove() end
            error("no space for "..name)
        end
        item._wickerCraftDelivery=nil
    end
    assert(count(container,name)>=wanted,name)
end
local function prepareField(frame)
    local nRipe,nYoung,nDry=0,0,0
    local map,farm=world.Map,world.components.farming_manager
    for _,field in ipairs(require("wicker_home_layout").fields) do
        local p=pos(frame,field.x,field.z)
        local plants={}
        for _,plant in ipairs(map:GetEntitiesOnTileAtPoint(p:Get())) do
            if plant.prefab=="farm_plant_carrot" then plants[#plants+1]=plant end
        end
        if #plants>0 then
            table.sort(plants,function(a,b)
                local u,v=a:GetPosition(),b:GetPosition()
                return u.x<v.x or u.x==v.x and u.z<v.z
            end)
            for i,plant in ipairs(plants) do
                if i<=2 then
                    for step=1,7 do
                        if plant:HasTag("pickable") then break end
                        plant.components.growable:DoGrowth()
                    end
                    assert(plant:HasTag("pickable") and not plant:HasTag("farm_plant_killjoy"),"could not prepare ripe carrot")
                    nRipe=nRipe+1
                else
                    if not plant:HasTag("tendable_farmplant") then plant.components.growable:DoGrowth() end
                    assert(plant:HasTag("tendable_farmplant"),"could not prepare growing carrot")
                    nYoung=nYoung+1
                end
            end
            farm:AddSoilMoistureAtPoint(p.x,0,p.z,-TUNING.SOIL_MAX_MOISTURE_VALUE)
            if not farm:IsSoilMoistAtPoint(p:Get()) then nDry=nDry+1 end
        end
    end
    assert(nRipe==4 and nYoung==4 and nDry==2,"expected two dry carrot plots with four ripe and four tendable crops")
    return nRipe,nYoung,nDry
end
local function prepare(wilson)
    local travel=assert(world.components.wicker_shard_travel)
    assert(not travel:HasSummoned() and not world.components.wicker_survivor.actor,"resident already summoned")
    if not state.frame then require("wicker_test_home").Build(wilson,false) end
    local frame=assert(state.frame)
    frame.add_component_if_missing=true -- restore this manually installed fixture in forage mode
    local chest=chestAt(frame)
    local supplies=chest.components.container
    grant(supplies,"wicker_summoning_papyrus",2)
    grant(supplies,"wateringcan",1)
    local can=assert(supplies:FindItem(function(v) return v.prefab=="wateringcan" end))
    can.components.finiteuses:SetPercent(1)
    local p=openPoint(frame,{{8,5},{10,5},{6,6},{12,5},{10,6},{6,8}},.8)
    local ripe,young,dry=prepareField(frame)
    local inv=wilson.components.inventory
    grant(inv,"wicker_command_quill",1)
    grant(inv,"wicker_summoning_papyrus",1)
    wilson.Physics:Teleport(p:Get())
    assert(not travel:HasSummoned() and not world.components.wicker_survivor.actor,"kit unexpectedly triggered a summon")
    frame.manualFieldReady=true
    world:PushEvent("ms_save")
    local c=chest:GetPosition()
    print(string.format("[ManualField] READY wilson=(%.1f,%.1f) guide=%d paper=%d chest=(%.1f,%.1f) spares=%d can_uses=%d ripe=%d tendable=%d dry_plots=%d summoned=false",
        p.x,p.z,count(inv,"wicker_command_quill"),count(inv,"wicker_summoning_papyrus"),c.x,c.z,
        count(supplies,"wicker_summoning_papyrus"),can.components.finiteuses:GetUses(),ripe,young,dry))
end
world._wickerManualFieldJob=world:DoPeriodicTask(.5,function()
    for _,player in ipairs(AllPlayers) do
        if player.prefab=="wilson" and player.userid and player.userid~="" and player:IsValid()
            and not player:IsInLimbo() and not player:HasTag("playerghost") then
            world._wickerManualFieldJob:Cancel()
            world._wickerManualFieldJob=nil
            local ok,why=pcall(prepare,player)
            if not ok then print("[ManualField] FAIL "..tostring(why)) end
            return
        end
    end
end)
