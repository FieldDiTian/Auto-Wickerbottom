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
give("meatballs",4)
give("cane")
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
local q=pt(-59,0)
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
for _,v in ipairs(TheSim:FindEntities(q.x,0,q.z,10,nil,{"INLIMBO","player","structure"})) do
    if v.Physics and v:GetPhysicsRadius(0)>0 then v:Remove() end
end
local spring=spawn("hermithotspring",q)
-- The isolated coastal test base has no Pearl house. Keep the fixture
-- filled when DST wakes it as the player walks into range.
spring:ListenForEvent("entitywake",function(v) v.components.watersource.available=true end)
hearth:ToggleArea(q,TILE_SCALE)
local can=give("wateringcan")
local uses=can.components.finiteuses
uses:SetUses(0)
local manager=w.components.farming_manager
local started=GetTime()
local n=#owner.history
local timer,depart,arrival,fill,pour,interrupted,charged,waypoint,melon,plot
w:DoTaskInTime(.5,function()
    spring.components.watersource.available=true
    local count=0
    for _,v in ipairs(TheSim:FindEntities(center.x,0,center.z,10,{"farm_plant"},{"INLIMBO"})) do
        local p=v:GetPosition()
        manager:AddSoilMoistureAtPoint(p.x,0,p.z,-1000)
        count=count+1
    end
    print("[SpringCase] crops",count,"distance",q:Dist(center))
    h:RefreshScene()
end)
timer=w:DoPeriodicTask(.1,function()
    local now=GetTime()
    local distance=a:GetPosition():Dist(q)
    if not depart and h.waterOutbound and h.waterOutbound.source==spring then
        depart=now
        plot=h.waterOutbound.tile
        print("[SpringCase] departed",distance)
    end
    if depart and not arrival and distance<9 then
        arrival=now
        -- A rotten watermelon becomes eligible for DIG just as she reaches
        -- the spring. Let the actual farm observer choose the next action.
        give("shovel")
        melon=spawn("farm_plant_watermelon",plot)
        local grow=melon.components.growable
        for i,stage in ipairs(grow.stages) do
            if stage.name=="rotten" then grow:SetStage(i);break end
        end
        assert(melon:HasTag("farm_plant_killjoy"))
        assert(melon.components.workable:CanBeWorked() and h:held("shovel"))
        h:RefreshScene()
        print("[SpringCase] arrived",distance)
    end
    while n<#owner.history do
        n=n+1
        local r=owner.history[n]
        if arrival and not pour and r.task=="farm" and (r.event=="waiting" or r.event=="failed") then interrupted=r.event end
        if r.event=="step" then
            print("[SpringCase] step",r.task,r.action,distance,uses:GetUses())
            if r.task=="farm" and r.action=="FOLLOW_COAST" and depart and not fill then waypoint=true end
            if r.task=="farm" and r.action=="FILL_WATERING_CAN" and uses:GetUses()>0 then
                fill,charged=now,uses:GetUses()
            elseif fill and r.task=="farm" and r.action=="WATER_TILE" and uses:GetUses()<charged
                and manager:IsSoilMoistAtPoint(plot:Get()) then pour=now end
        end
    end
    if arrival and not fill and distance>15 and uses:GetUses()==0 then interrupted="empty return" end
    if pour or interrupted=="empty return" or now-started>110 then
        timer:Cancel()
        local ok=depart and arrival and waypoint and fill and pour and melon:IsValid() and not interrupted and not owner.playerOrder
        print("[SpringCase] "..(ok and "PASS" or "FAIL"),"depart",depart,"arrive",arrival,"fill",fill,"pour",pour,"interruption",interrupted)
    end
end)
TheSim:SetTimeScale(2)
