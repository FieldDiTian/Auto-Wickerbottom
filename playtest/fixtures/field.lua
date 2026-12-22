-- Field opening fixture (E05). Run on a smoke-mode server after SMOKE PASS:
-- the household brain is live. Her home moves to open grassland with no
-- farm soil; she must open farm tiles herself with a Garden Digamajig
-- (wicker_field_expand), then till and sow them (wicker_farm).
--
-- FIELD_CONFIG = {mode="plow"|"raw"|"none", limit=900, timescale=4,
--   seeds={prefab=n}}
--   plow: she is given a farm_plow_item
--   raw:  the raw bill (12 logs, 6 cut grass, 2 flint) and a science machine
--   none: only the science machine; she gathers everything herself
local cfg=FIELD_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
assert(a._wickerBrain,"brain not running")
local function out(...)
    local parts={}
    for i=1,select("#",...) do parts[#parts+1]=tostring((select(i,...))) end
    print("[Field] "..table.concat(parts," "))
end
local map=TheWorld.Map
local function grassy(p)
    if not map:IsAboveGroundAtPoint(p:Get()) then return false end
    local cx,cz=map:GetTileCoordsAtPoint(p:Get())
    local good=0
    for x=cx-4,cx+4 do for z=cz-4,cz+4 do
        local t=map:GetTile(x,z)
        if t==WORLD_TILES.FARMING_SOIL then return false end
        local px,_,pz=map:GetTileCenterPoint(x,z)
        if map:CanPlantAtPoint(px,0,pz) then good=good+1 end
    end end
    if good<60 then return false end
    return #TheSim:FindEntities(p.x,0,p.z,30,nil,{"INLIMBO"},{"structure","hostile","monster","epic","pig","merm","beefalo"})==0
end
local origin
for _,n in ipairs(TheWorld.topology.nodes) do
    local p=Vector3(map:GetTileCenterPoint(map:GetTileCoordsAtPoint(n.x,0,n.y)))
    if grassy(p) then origin=p break end
end
assert(origin,"no open grassland")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
if TheWorld.state.season=="winter" then TheWorld:PushEvent("ms_setseason","spring") end
TheWorld.components.wicker_hearth:SetHome(origin)
-- This fixture is about fields: no mission exploration.
TheWorld.components.wicker_hearth.noExploration=true
a.Physics:Teleport(origin.x+1,0,origin.z+1)
local inv=a.components.inventory
local function give(name,n)
    for _=1,n or 1 do
        local item=SpawnPrefab(name)
        if item then inv:GiveItem(item) else out("MISSING",name) end
    end
end
local mode=cfg.mode or "plow"
if mode=="plow" then give("farm_plow_item") end
if mode=="raw" then give("log",12) give("cutgrass",6) give("flint",2) end
if mode~="plow" then
    -- The Guide holder's answer to her craft requests (wicker_craft_permission:
    -- 1 = always allow), as a player would give it.
    local owner=TheWorld.components.wicker_survivor
    owner.craftPermissions=owner.craftPermissions or {}
    for _,name in ipairs({"boards","rope","farm_plow_item"}) do owner.craftPermissions[name]=1 end
    local lab=SpawnPrefab("researchlab")
    lab.Transform:SetPosition(origin.x-8,0,origin.z-8)
end
give("farm_hoe")
for name,n in pairs(cfg.seeds or {carrot_seeds=6,potato_seeds=6}) do give(name,n) end
give("meatballs",10)
-- No client is connected: everything near her would hibernate, and the
-- plow drills on animation events (prefabs/farm_plow). Keep the plow and
-- the soil it makes awake, as a nearby player would.
-- The plow itself is kept awake by the mod (wicker_field_expand).
local AWAKE={farm_soil=true}
TheWorld:DoPeriodicTask(.25,function()
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,40)) do
        if AWAKE[v.prefab] or v:HasTag("farm_plant") then v.entity:SetCanSleep(false) end
    end
end)
TheSim:SetTimeScale(cfg.timescale or 4)
local hx,hz=map:GetTileCoordsAtPoint(origin:Get())
local function survey()
    local tiles,plants,holes=0,0,0
    for x=hx-6,hx+6 do for z=hz-6,hz+6 do
        if map:GetTile(x,z)==WORLD_TILES.FARMING_SOIL then
            tiles=tiles+1
            local px,_,pz=map:GetTileCenterPoint(x,z)
            for _,e in ipairs(map:GetEntitiesOnTileAtPoint(px,0,pz)) do
                if e:HasTag("farm_plant") then plants=plants+1 elseif e.prefab=="farm_soil" then holes=holes+1 end
            end
        end
    end end
    return tiles,plants,holes
end
local start=GetTime()
local limit=cfg.limit or 900
local firstTile,firstPlant
local task
task=TheWorld:DoPeriodicTask(10,function()
    local t=GetTime()-start
    local tiles,plants,holes=survey()
    local owner=TheWorld.components.wicker_survivor
    local m=owner.machine
    local cur=m and m.current and m.current.id or "-"
    local e=owner.fieldExpansion
    if tiles>0 and not firstTile then firstTile=t end
    if plants>0 and not firstPlant then firstPlant=t end
    local plow=inv:FindItem(function(v) return v.prefab=="farm_plow_item" end)
    for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,40)) do
        if v.prefab=="farm_plow" or v.prefab=="farm_plow_item" and not v.components.inventoryitem.owner then
            local x,_,z=v.Transform:GetWorldPosition()
            out("PLOW",v.prefab,string.format("%.0f,%.0f",x,z),"asleep="..tostring(v:IsAsleep()),
                "timer="..tostring(v.components.timer and v.components.timer:GetTimeLeft("drilling")),
                "pickable="..tostring(v.components.inventoryitem and v.components.inventoryitem.canbepickedup),
                "anim="..tostring(v.AnimState and (v.AnimState:IsCurrentAnimation("drill_pre") and "pre" or v.AnimState:IsCurrentAnimation("drill_loop") and "loop" or v.AnimState:IsCurrentAnimation("idle_packed") and "packed" or "other")),
                "canplow="..tostring(TheWorld.Map:CanPlowAtPoint(x,0,z)),"tile="..tostring(TheWorld.Map:GetTileAtPoint(x,0,z)))
        end
    end
    out(string.format("t=%.0f",t),"tiles="..tiles,"holes="..holes,"plants="..plants,"task="..cur,
        "plow="..tostring(plow~=nil),"expansion="..tostring(e and (e.source or "blocked")),
        "log="..select(2,inv:Has("log",1)),"grass="..select(2,inv:Has("cutgrass",1)),"flint="..select(2,inv:Has("flint",1)))
    if tiles>=2 and plants>=4 or t>limit then
        out("RESULT",tiles>=2 and plants>=4 and "pass" or "timeout",string.format("time=%.0f",t),"tiles="..tiles,"plants="..plants,
            "first_tile="..tostring(firstTile and math.floor(firstTile)),"first_plant="..tostring(firstPlant and math.floor(firstPlant)))
        task:Cancel()
        TheSim:SetTimeScale(1)
        out("DONE")
    end
end)
