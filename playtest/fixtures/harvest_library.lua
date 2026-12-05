local w=TheWorld
assert(w.ismastersim and TheNet:IsDedicatedOfflineCluster() and not w:HasTag("cave"))
local owner,hearth=w.components.wicker_survivor,w.components.wicker_hearth
local a=assert(owner.actor)
assert(not hearth:GetHome(),"fresh forage fixture required")
local offsets={{0,-3},{5,0},{-4,0},{0,4},{5,4},{-5,4},{-3,-6},{-1,-6},{1,-6},{3,-6},{6,-6}}
local function walkable(p)
    if #TheSim:FindEntities(p.x,0,p.z,32,nil,{"INLIMBO"},{"hostile","tentacle","pond","beehive","spiderden"})>0 then return false end
    for _,d in ipairs(offsets) do
        local q=Vector3(p.x+d[1],0,p.z+d[2])
        if not w.Map:IsPassableAtPoint(q:Get()) or not w.Map:IsAboveGroundAtPoint(q:Get()) or w.Map:IsPointNearHole(q)
            or w.Map:IsGroundTargetBlocked(q) or not w.Pathfinder:IsClear(p.x,0,p.z,q.x,0,q.z,{ignorewalls=false,ignorecreep=true,allowocean=false}) then return false end
    end
    return true
end
local home=a:GetPosition()
if not walkable(home) then
    home=nil
    for _,node in ipairs(w.topology.nodes) do
        local p=Vector3(node.x,0,node.y)
        if walkable(p) then home=p;break end
    end
end
assert(home,"no suitable clearing")
a.Physics:Teleport(home:Get())
local function place(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(home.x+x,0,home.z+z)
    return v
end
local function stock(c,name,n)
    local v=assert(SpawnPrefab(name))
    if n then v.components.stackable:SetStackSize(n) end
    assert(c:GiveItem(v))
    return v
end
local function count(c,name)
    local _,n=c:Has(name,1)
    return n
end
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
w:PushEvent("ms_forceprecipitation",false)
local pit=place("firepit",0,-3)
hearth:SetHome(pit:GetPosition())
for _,name in ipairs({"log","cutgrass","dug_sapling","dug_grass","dug_berrybush","twigs","rocks","flint",
    "charcoal","lightbulb","poop","fig","glommerfuel","preparedfood","pigskin","goldnugget","meat","berries",
    "seeds","rock_avocado_fruit_ripe"}) do hearth:SetTarget(name,0) end
local shelf=place("bookstation",5,0)
local cold=place("icebox",-4,0).components.container
local salt=place("saltbox",0,4).components.container
local pot=place("cookpot",5,4)
local chest=place("treasurechest",-5,4).components.container
local inv=a.components.inventory
stock(inv,"lantern")
stock(inv,"meat_dried",5)
a.components.hunger:SetPercent(.95);a.components.sanity:SetPercent(.95)
stock(inv,"pickaxe")
stock(chest,"rock_avocado_fruit",18)
local book=stock(shelf.components.container,"book_silviculture")
book.components.finiteuses:SetUses(2)
local mark={uses=2,time=GetTime()}
local function chore(label,...) print("[HarvestLibrary] "..label,...) end
for i=1,5 do
    local v=place("sapling",-5+i*2,-6)
    v.components.pickable:MakeEmpty()
end
hearth:SetTarget("twigs",80)
local function mature(name,x,z)
    local v=place("farm_plant_"..name,x,z)
    v.no_oversized=true
    local growth=v.components.growable
    for i,stage in ipairs(growth.stages) do if stage.name=="full" then growth:SetStage(i);break end end
    assert(v.components.pickable:CanBePicked())
    return v
end
local fruit=mature("dragonfruit",3,2)
local potato=mature("potato",-3,2)
stock(chest,"dragonfruit_seeds",2)
a:ListenForEvent("picksomething",function(_,data)
    if data and data.object==fruit then mark.harvest=true;chore("PICK",fruit.prefab) end
    if data and data.object==mark.mushroom then mark.pickedCap=true;chore("PICK_GREEN_CAP") end
end)
a:ListenForEvent("finishedwork",function(_,data)
    if data and data.target and data.target.prefab=="rock_avocado_fruit" then
        mark.mined=(mark.mined or 0)+1
    end
end)
a:ListenForEvent("sanitydelta",function(_,d)
    if mark.pickedCap and d and not d.overtime and d.newpercent>d.oldpercent+.03 then
        mark.sanityGain=(d.newpercent-d.oldpercent)*a.components.sanity.max
        chore("SANITY_GAIN",mark.sanityGain)
    end
end)
a:ListenForEvent("oneat",function(_,d)
    if d and d.food and d.food.prefab=="green_cap_cooked" then mark.ateCap=true;chore("ATE_COOKED_GREEN_CAP") end
end)
a:ListenForEvent("builditem",function(_,d)
    if mark.ateCap and d and d.item and d.item.prefab=="tophat" then mark.hat=d.item;chore("CRAFTED_TOP_HAT") end
end)
local tick
tick=w:DoPeriodicTask(.2,function()
    if mark.sanityTest and GetTime()-(mark.reported or mark.time)>45 then
        mark.reported=GetTime()
        local task=owner.machine and owner.machine.current
        chore("SANITY_STATUS",a.components.sanity.current,mark.mushroom.components.pickable:CanBePicked(),pit.components.fueled.currentfuel,
            count(inv,"green_cap"),count(inv,"green_cap_cooked"),count(inv,"silk"),task and task.id)
    end
    local f=book:IsValid() and book.components.finiteuses
    if not f then tick:Cancel();chore("FAIL book destroyed");return end
    local uses=f:GetUses()
    if not mark.read and uses<mark.uses-.5 then
        mark.read=true
        chore("READ",book.prefab,uses)
        hearth:SetTarget("twigs",0)
    end
    if mark.read and book.components.inventoryitem.owner==shelf then
        if not mark.returned then mark.returned=uses;chore("RETURNED",uses) end
        if not mark.recharged and uses>mark.returned+.001 then mark.recharged=true;chore("RECHARGED",uses) end
    end
    if not mark.cooked and pot.components.stewer.product=="dragonpie" then mark.cooked=true;chore("COOKED",mark.mined) end
    if not mark.sanityTest and mark.harvest and mark.mined and mark.cooked and count(cold,"dragonpie")>=1 and count(cold,"dragonfruit_seeds")>=2
        and count(salt,"potato")>=1 and mark.recharged then
        mark.sanityTest=true
        chore("PIE_AND_SHELF",count(cold,"dragonpie"),count(cold,"dragonfruit_seeds"),count(salt,"potato"),uses)
        hearth:SetReserve("meat_dried",5)
        hearth:SetReserve("dragonpie",1)
        w:PushEvent("ms_setclocksegs",{day=0,dusk=16,night=0})
        w:PushEvent("ms_setphase","dusk")
        stock(chest,"log",4)
        mark.mushroom=place("green_mushroom",1,-4)
        a.components.sanity:SetPercent(.45)
    elseif mark.ateCap and mark.sanityGain and not mark.hatStock then
        mark.hatStock=true
        stock(chest,"silk",6)
        place("researchlab",-2,5)
        chore("SIX_SILK_SUPPLIED")
    elseif mark.hat and inv:GetEquippedItem(EQUIPSLOTS.HEAD)==mark.hat then
        tick:Cancel()
        chore("PASS",mark.sanityGain,mark.hat.prefab,count(cold,"dragonpie"),count(cold,"dragonfruit_seeds"),count(salt,"potato"))
    elseif GetTime()-mark.time>630 then
        tick:Cancel()
        chore("FAIL timed out",mark.harvest,mark.mined,mark.cooked,mark.read,mark.recharged,count(cold,"dragonpie"),count(cold,"dragonfruit_seeds"),count(salt,"potato"))
    end
end)
chore("READY",book.GUID)
TheSim:SetTimeScale(4)
