-- One required twig and an outlying grass patch whose pantry target is met.
-- Only a position between those groups can cover every growable plant.
local world=TheWorld
assert(world.ismastersim and TheNet:IsDedicatedOfflineCluster() and not world:HasTag("cave"))
local survivor,hearth=world.components.wicker_survivor,world.components.wicker_hearth
local actor=assert(survivor.actor)
assert(not hearth:GetHome(),"fresh forage-mode fixture required")
local origin,dx,dz
local function point(x,z)
    return Vector3(origin.x+x*dx-z*dz,0,origin.z+x*dz+z*dx)
end
local function clear(p)
    origin=p
    for i=0,7 do
        dx,dz=math.cos(i*PI/4),math.sin(i*PI/4)
        local pass=true
        for x=-17,39,2 do
            for _,z in ipairs({-3,0,3}) do
                local v=point(x,z)
                if not world.Map:IsPassableAtPoint(v:Get()) or not world.Map:IsAboveGroundAtPoint(v:Get())
                    or world.Map:IsPointNearHole(v) or world.Map:IsGroundTargetBlocked(v) then pass=false; break end
            end
            if not pass then break end
        end
        if pass then return true end
    end
end
if not clear(actor:GetPosition()) then
    local found=false
    for _,n in ipairs(world.topology.nodes) do if clear(Vector3(n.x,0,n.y)) then found=true;break end end
    assert(found,"no suitable dry strip of land")
end
-- Remove independent danger that would legitimately preempt this chore.
for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,64,nil,{"INLIMBO","player"},{"hostile","tentacle","houndmound","spiderden","beehive","pond"})) do v:Remove() end
local function place(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(point(x,z):Get())
    return v
end
-- Control existing wild plants and loose twigs in this private test clearing.
for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,96,nil,{"INLIMBO"},{"silviculture","tree","winter_tree","leif","_inventoryitem"})) do
    if not v:HasTag("player") and (v.prefab=="twigs" or v:HasOneOfTags("silviculture","tree","winter_tree","leif")) then v:Remove() end
end
world:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
world:PushEvent("ms_setphase","day")
world:PushEvent("ms_forceprecipitation",false)
actor.Physics:Teleport(origin:Get())
hearth:SetHome(place("firepit",0,-3):GetPosition())
for _,name in ipairs({"log","cutgrass","dug_sapling","dug_grass","dug_berrybush","rocks","flint","charcoal","lightbulb",
    "poop","fig","glommerfuel","preparedfood","pigskin","goldnugget","meat","berries","seeds","rock_avocado_fruit_ripe"}) do hearth:SetTarget(name,0) end
hearth:SetTarget("twigs",1)
local shelf=place("bookstation",1,0)
local book=assert(SpawnPrefab("book_silviculture"))
book.components.finiteuses:SetUses(2)
assert(shelf.components.container:GiveItem(book))
local inv=actor.components.inventory
assert(inv:GiveItem(assert(SpawnPrefab("lantern"))))
local food=assert(SpawnPrefab("meat_dried"))
food.components.stackable:SetStackSize(4)
assert(inv:GiveItem(food))
actor.components.health:SetPercent(1)
actor.components.hunger:SetPercent(.97)
actor.components.sanity:SetPercent(.98)
local plants={}
local function empty(name,x,z)
    local v=place(name,x,z)
    v.components.pickable:MakeEmpty()
    assert(not v.components.pickable:CanBePicked() and not v:HasTag("barren"))
    plants[#plants+1]=v
end
empty("sapling",-16,0)
for i=-2,2 do empty("grass",39,i*1.3) end
local ripe=place("grass",0,2)
assert(ripe.components.pickable:CanBePicked())
local started=GetTime()
local read={}
local actual
local tick
tick=world:DoPeriodicTask(.1,function()
    if not actual and book.components.finiteuses:GetUses()<1.5 then
        actual=actor:GetPosition()
        local count=0
        for _,v in ipairs(plants) do if v:GetPosition():Dist(actual)<=30 then count=count+1 end end
        print("[Silviculture] CAST",count,#plants,actual:Dist(origin),book.components.finiteuses:GetUses())
        if count~=#plants then tick:Cancel();print("[Silviculture] FAIL cast missed eligible plants");return end
    end
    for _,v in ipairs(plants) do if v:IsValid() and v.components.pickable:CanBePicked() then read[v]=true end end
    for i=#survivor.history,1,-1 do
        local event=survivor.history[i]
        if event.event=="book_result" and event.at.book=="book_silviculture" and book.components.inventoryitem.owner==shelf then
            local advanced=0
            for _ in pairs(read) do advanced=advanced+1 end
            tick:Cancel()
            if actual and advanced==#plants and event.at.affected==#plants and event.at.usesBefore-event.at.usesAfter==1 then
                print("[Silviculture] PASS",advanced.." of "..#plants.." advanced; recorded="..event.at.affected.." used=1 returned=true")
            else print("[Silviculture] FAIL growth receipt",advanced,event.at.affected) end
            return
        end
    end
    if GetTime()-started>200 then tick:Cancel();print("[Silviculture] FAIL timed out");end
end)
print("[Silviculture] READY",#plants)
TheSim:SetTimeScale(4)
