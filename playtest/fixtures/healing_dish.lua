-- Exercise the normal injury and meal workers with a real stewer and gland.
assert(TheNet:IsDedicatedOfflineCluster() and #GetPlayerClientTable()==0)
local w=TheWorld
local actor=w.components.wicker_survivor.actor
local inv,hp=actor.components.inventory,actor.components.health
local hearth=w.components.wicker_hearth
local mode=DUEL_CONFIG.cases[1]
local p
for _,n in ipairs(w.topology.nodes) do
    local q=Vector3(n.x,0,n.y)
    if w.Map:IsAboveGroundAtPoint(q:Get()) and w.Map:IsPassableAtPoint(q.x+3,0,q.z) and
        #TheSim:FindEntities(q.x,0,q.z,22,nil,{"INLIMBO"},{"monster","pig","structure","hostile","pond","merm","_inventoryitem"})==0 then p=q break end
end
assert(p and not hp:IsInvincible())
w:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
w:PushEvent("ms_setphase","day")
actor.Physics:Teleport(p:Get())
local function place(name,x,z)
    local v=assert(SpawnPrefab(name))
    v.Transform:SetPosition(p.x+x,0,p.z+z)
    return v
end
local pot=place("cookpot",3,0)
local store=place("icebox",-2,1).components.container
local chest=place("treasurechest",-2,-1).components.container
hearth:SetHome(place("firepit",0,-2):GetPosition())
for _,key in ipairs({"preparedfood","meat","bird_egg","dragonpie","twigs","log","cutgrass","carrot","pierogi"}) do
    hearth:SetTarget(key,0)
    hearth:SetReserve(key,0)
end
local brain=actor._wickerBrain
brain.fixture=nil
inv:GiveItem(SpawnPrefab("spidergland"))
if mode=="ready" or mode=="combat" then
    inv:GiveItem(SpawnPrefab("dragonpie"))
elseif mode=="kitchen" then
    -- Dragonpie. No cooked dishes in the inventory or the fridge.
    assert(store:GiveItem(SpawnPrefab("dragonfruit")))
    local twigs=SpawnPrefab("twigs")
    twigs.components.stackable:SetStackSize(3)
    assert(chest:GiveItem(twigs))
    assert(store:Has("dragonfruit",1) and chest:Has("twigs",3))
    print("[Audit] STOCK fridge dragonfruit=1 chest twigs=3")
else assert(mode=="empty") end
local cooked=false
local function inspect()
    local h=brain.house
    local items=h:counts()
    print("[Audit] PANTRY twigs="..tostring(items.twigs).." dragonfruit="..tostring(items.dragonfruit).." pots="..#require("wicker_cooking").FreePots(h))
end
w:DoTaskInTime(5*FRAMES,inspect)
pot:ListenForEvent("startcooking",function() cooked=true end)
local started=GetTime()
local task
hp:SetCurrentHealth(53)
actor.components.hunger:SetPercent(.8)
actor.components.sanity:SetPercent(.9)
task=w:DoPeriodicTask(.1,function()
    if pot.components.stewer.product=="dragonpie" then cooked=true end
    if hp.currenthealth>53 or GetTime()-started>90 then
        task:Cancel()
        local gland=inv:Has("spidergland",1)
        print("[Duel] TRIAL healing "..mode.." start=53 hp="..hp.currenthealth.." gland="..tostring(gland).." cooked="..tostring(cooked))
        assert(hp.currenthealth>53 and gland==(mode~="empty") and (mode~="kitchen" or cooked))
        if mode=="combat" then assert(w.components.wicker_survivor.playerOrder.kind=="hunt") end
        print("[Duel] DONE")
    end
end)
if mode=="combat" then
    for _,k in ipairs({"spear","footballhat"}) do inv:GiveItem(SpawnPrefab(k)) end
    local v=place("spider_warrior",10,0)
    assert(require("wicker_player_orders").Scripted("food-test","hunt",{x=p.x+10,z=p.z}))
end
brain:WakeForDecision()
TheSim:SetTimeScale(3)
