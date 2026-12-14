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
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
w:PushEvent("ms_forceprecipitation",false)
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,43,nil,{"INLIMBO","player","FX","CLASSIFIED"})) do
    local c=v.components
    if c.watersource or c.container or c.pickable or c.inventoryitem or v:HasTag("farm_plant") or v:HasTag("soil")
        or v.prefab=="beefalo" or v.prefab=="birdcage" then v:Remove() end
end
local center=pt(8,8)
local x,z=w.Map:GetTileCoordsAtPoint(center:Get())
center=Vector3(w.Map:GetTileCenterPoint(x,z))
for dx=-6,6 do for dz=-6,6 do
    if w.Map:GetTile(x+dx,z+dz)==WORLD_TILES.FARMING_SOIL then w.Map:SetTile(x+dx,z+dz,WORLD_TILES.GRASS) end
end end
give("meatballs",4)
give("pickaxe")
give("cane")
local fridge=spawn("icebox",pt(2,3)).components.container
local ward=spawn("deerclopseyeball_sentryward",pt(-9,0))
local rock=spawn("rock_ice_temperature",pt(-5,4))
ward.components.periodicspawner.onspawn(ward,rock)
rock:SetStage("medium")
local natural=spawn("rock_ice",pt(-5,-4))
local reserve=spawn("rock_ice_temperature",pt(12,0))
reserve:SetStage("short")
local n=#owner.history
local timer,stored,cracked,grass,cleared,planted,shells
local hits,iceHits,got,early,collected=0,0,0,false,0
-- Natural glaciers set their seasonal work count on the next frame.
-- Check which entity was actually struck, independent of stage changes.
local wrongTarget=false
a:ListenForEvent("working",function(_,data)
    if data.target==natural or data.target==reserve then wrongTarget=true end
end)
local start=GetTime()
local function field()
    w.Map:SetTile(x,z,WORLD_TILES.FARMING_SOIL)
    for dx=-1,1 do for dz=-1,1 do
        if dx~=0 or dz~=0 then
            local v=spawn("farm_plant_carrot",center+Vector3(dx*TILE_SCALE/3,0,dz*TILE_SCALE/3))
            v.components.growable:SetStage(2)
        end
    end end
    assert(w.Map:CanTillSoilAtPoint(center:Get()))
    grass=spawn("cutgrass",center)
    assert(not w.Map:CanTillSoilAtPoint(center:Get()))
    give("farm_hoe")
    give("carrot_seeds",1)
    h:RefreshScene()
    print("[ChoresCase] grass blocks only vacant spot")
end
local function fruits()
    spawn("saltbox",pt(-3,1))
    shells=spawn("rock_avocado_fruit",pt(-2,3),12)
    h:RefreshScene()
    print("[ChoresCase] batch started")
end
h:RefreshScene()
timer=w:DoPeriodicTask(.1,function()
    local now=GetTime()
    while n<#owner.history do
        n=n+1
        local r=owner.history[n]
        if r.event=="step" then
            print("[ChoresCase] step",r.task,r.action,r.target)
            if r.action=="MINE" then
                if r.target=="rock_ice_temperature" then iceHits=iceHits+1 end
                if r.target=="rock_avocado_fruit" then hits=hits+1 end
            end
            if r.action=="COLLECT_CRYSTAL_ICE" then got=got+1 end
            if r.action=="CHILL_CRYSTAL_ICE" and rock.stage=="empty" and not stored then
                assert(fridge:Has("ice",1) and not inv:Has("ice",1))
                stored=now
                print("[ChoresCase] ice stored",select(2,fridge:Has("ice",1)))
                fruits()
            end
            if r.action=="COLLECT_STONE_FRUIT_OUTPUT" then
                if hits<6 then early=true end
                collected=collected+1
                if hits>=6 and not cracked then cracked=now; field() end
            end
            if r.action=="CLEAR_FARM_SLOT" then cleared=now end
        end
    end
    if cleared then
        for _,v in ipairs(w.Map:GetEntitiesOnTileAtPoint(center:Get())) do
            if v:HasTag("farm_plant") and v:GetPosition():DistSq(center)<.05 then planted=now end
        end
    end
    if planted or now-start>175 then
        timer:Cancel()
        local ok=planted and stored and cracked and cleared and not early and iceHits>0 and got>0 and hits==6
            and collected==6 and not wrongTarget
            and not inv:Has("ice",1) and not (grass:IsValid() and not grass.components.inventoryitem.owner)
            and not owner.playerOrder
        print("[ChoresCase] "..(ok and "PASS" or "FAIL"),"ice",iceHits,got,stored,"wrong target",wrongTarget,
            "fruit",hits,collected,early,"field",cleared,planted)
    end
end)
TheSim:SetTimeScale(2)
