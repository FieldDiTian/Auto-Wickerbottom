assert(TheNet:IsDedicatedOfflineCluster())
local w=TheWorld
local f=w.components.wicker_test_site.frame
local owner=w.components.wicker_survivor
local hearth=w.components.wicker_hearth
local a=assert(owner.actor)
local h=a._wickerBrain.house
local inv=a.components.inventory
local function pt(x,z)
    return Vector3(f.x+x*f.dx-z*f.dz,0,f.z+x*f.dz+z*f.dx)
end
local function spawn(name,p,n)
    local v=assert(SpawnPrefab(name))
    if p then v.Transform:SetPosition(p:Get()) end
    if n then v.components.stackable:SetStackSize(n) end
    return v
end
local function give(name,n)
    local v=spawn(name,nil,n)
    inv:GiveItem(v)
    assert(v.components.inventoryitem:GetGrandOwner()==a)
    return v
end
local center=pt(8,8)
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,54,nil,{"INLIMBO"})) do
    if v.components.watersource or v.components.container or v.components.pickable and not v:HasTag("farm_plant")
        or v.prefab=="beefalo" or v.prefab=="birdcage" then v:Remove() end
end
local function box(name,x,z) return spawn(name,pt(x,z)).components.container end
local small=box("treasurechest",0,4)
local large=box("treasurechest",-4,4)
local salt=box("saltbox",-5,0)
local fridge=box("icebox",-7,2)
local shelf=box("bookstation",-9,4)
large:GiveItem(spawn("rocks",nil,20))
small:GiveItem(spawn("rocks",nil,2))
local light=spawn("torch")
assert(inv:Equip(light))
give("cane")
give("meatballs",4)
give("rocks",6)
local book=give("book_sleep")
give("red_cap",4)
give("dragonfruit_seeds",4)
give("torch")
for _,id in ipairs({"rope","silk","flint","goldnugget","cutstone","boards","marble","nitre","charcoal","gears","papyrus","cutreeds","pinecone","acorn","ice","poop","beefalowool","pigskin","honey","stinger","feather_crow","petals","houndstooth","log"}) do
    if h:freeSlots()==0 then break end
    give(id,1)
end
assert(h:freeSlots()==0)
h:RefreshScene()
w:PushEvent("ms_setphase","day")
local started=GetTime()
local timer,stowed,sorted,can,spring,plant,fill,pour,lit
local failures=0
local minDistance=math.huge
local function water()
    -- Reproduce the online distances on a known passable test strip.
    local q=pt(-53,0)
    for u=-72,-24,4 do
        for v=-24,24,4 do
            local p=pt(u,v)
            local x,y=w.Map:GetTileCoordsAtPoint(p:Get())
            w.Map:SetTile(x,y,WORLD_TILES.GRASS)
        end
    end
    for _,v in ipairs(TheSim:FindEntities(q.x,0,q.z,34,nil,{"INLIMBO","player"})) do
        if v.Physics and v:GetPhysicsRadius(0)>0 and (v:HasTag("tree") or v:HasTag("boulder") or v:HasTag("blocker")) then v:Remove() end
    end
    local side=pt(0,0)-q
    side:Normalize()
    local across=Vector3(-side.z,0,side.x)
    local z=q+side*8+across*7
    for _,v in ipairs(TheSim:FindEntities(q.x,0,q.z,10,nil,{"INLIMBO","player","structure"})) do
        if v.Physics and v:GetPhysicsRadius(0)>0 then v:Remove() end
    end
    spring=spawn("hermithotspring",q)
    -- The isolated coastal test base has no Pearl house. Keep the fixture
    -- filled when DST wakes it as the player walks into range.
    spring:ListenForEvent("entitywake",function(v) v.components.watersource.available=true end)
    plant=spawn("lunarthrall_plant",z)
    hearth:ToggleArea(q,TILE_SCALE)
    can=give("wateringcan")
    can.components.finiteuses:SetUses(0)
    w:DoTaskInTime(.5,function()
        -- Supply the same water-source state as the spring at Pearl's house.
        spring.components.watersource.available=true
        local manager=w.components.farming_manager
        for _,v in ipairs(TheSim:FindEntities(center.x,0,center.z,10,{"farm_plant"},{"INLIMBO"})) do
            local p=v:GetPosition()
            manager:AddSoilMoistureAtPoint(p.x,0,p.z,-1000)
        end
        h:RefreshScene()
        local orders=require("wicker_player_orders")
        assert(orders.Scripted("home-check","water",{x=center.x,z=center.z}))
        print("[HomeCase] water",q:Dist(pt(0,0)),q:Dist(z),spring:GetPhysicsRadius(0),a:GetPhysicsRadius(0),spring:HasTag("watersource"))
    end)
end
local n=#owner.history
timer=w:DoPeriodicTask(.1,function()
    local now=GetTime()
    if not lit and require("wicker_dark").AmbientLit(a) then lit=now end
    if not stowed and inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=light then
        assert(light:IsValid() and light.components.inventoryitem:GetGrandOwner()==a and not light.components.fueled.consuming)
        stowed=now
        print("[HomeCase] stowed",now-(lit or started),h:freeSlots())
    end
    if not sorted and large:Has("rocks",26) and not small:Has("rocks",3) and salt:Has("red_cap",4)
        and fridge:Has("dragonfruit_seeds",4) and shelf:GetItemSlot(book) then
        sorted=now
        print("[HomeCase] sorted",now-started,h:freeSlots())
    end
    if stowed and sorted and not spring then
        water()
    end
    if plant and plant:IsValid() then
        local dist=math.sqrt(a:GetDistanceSqToInst(plant))
        if dist<14 and dist<minDistance then
            local rim=h.waterRim
            local flight=a._wickerBrain.flight
            print("[HomeCase] approach",dist,a:GetPosition(),plant:GetPosition(),spring:GetPosition(),rim and rim.point,
                rim and rim.untilTime-now,flight and flight.action.wickerStep)
        end
        minDistance=math.min(minDistance,dist)
    end
    while n<#owner.history do
        n=n+1
        local r=owner.history[n]
        if can and (r.task=="survive_brightshade" and r.event=="selected" or r.task=="player_order" and
            (r.event=="failed" or r.event=="waiting" and (r.reason or ""):find("native action failed",1,true))) then
            failures=failures+1
        end
        if r.event=="step" and r.action=="FILL_WATERING_CAN" and can and can.components.finiteuses:GetUses()>0 then
            fill=now
            print("[HomeCase] filled",can.components.finiteuses:GetUses(),minDistance)
        elseif fill and r.event=="step" and r.action=="WATER_TILE" then pour=now end
    end
    if pour and not owner.playerOrder or now-started>92 then
        timer:Cancel()
        local ok=stowed and lit and stowed-lit<3 and sorted and fill and pour and failures==0 and not owner.playerOrder
            and minDistance>TUNING.LUNARTHRALL_PLANT_RANGE
        print("[HomeCase] "..(ok and "PASS" or "FAIL"),"slots",h:freeSlots(),"stowed",stowed,"sorted",sorted,"water",fill,pour,"failures",failures,"closest",minDistance)
    end
end)
TheSim:SetTimeScale(2)
