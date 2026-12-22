-- Sailing fixture (E07). Run on a smoke-mode server after SMOKE PASS: the
-- household brain is live. She stands on the mainland coast nearest the
-- Lunar Island with an oar and a boat kit; a move order marks a point on
-- the island. The trip itself is all hers: launch, the sea route
-- (wicker_sea_route), rowing, landing.
--
-- SAIL_CONFIG = {limit=900, timescale=4}
local cfg=SAIL_CONFIG or {}
local a
for _,p in ipairs(AllPlayers) do
    if p.prefab=="wickerbottom" and (p.userid or "")=="" then a=p end
end
assert(a,"no server-controlled Wickerbottom")
local function out(...)
    local parts={}
    for i=1,select("#",...) do parts[#parts+1]=tostring((select(i,...))) end
    print("[Sail] "..table.concat(parts," "))
end
local map=TheWorld.Map
-- The mainland: land tiles reachable from the spawn portal without water.
local portal=TheSim:FindFirstEntityWithTag("multiplayer_portal") or c_findnext and c_findnext("multiplayer_portal")
assert(portal,"no spawn portal")
local w,h=map:GetSize()
local function land(x,z)
    local t=map:GetTile(x,z)
    return t and not TileGroupManager:IsOceanTile(t) and not TileGroupManager:IsInvalidTile(t) and t~=WORLD_TILES.IMPASSABLE
end
local px,pz=map:GetTileCoordsAtPoint(portal.Transform:GetWorldPosition())
local main={}
local queue,head={{px,pz}},1
main[px*10000+pz]=true
while head<=#queue do
    local c=queue[head];head=head+1
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local x,z=c[1]+d[1],c[2]+d[2]
        local k=x*10000+z
        if x>=0 and z>=0 and x<w and z<h and not main[k] and land(x,z) then main[k]=true;queue[#queue+1]={x,z} end
    end
end
-- The Lunar Island: topology nodes of its tasks, not joined to the mainland.
local island={}
for i,n in ipairs(TheWorld.topology.nodes) do
    local id=TheWorld.topology.ids[i] or ""
    if id:find("MoonIsland",1,true) then
        local tx,tz=map:GetTileCoordsAtPoint(n.x,0,n.y)
        if land(tx,tz) and not main[tx*10000+tz] and map:IsPassableAtPoint(n.x,0,n.y) then island[#island+1]=Vector3(n.x,0,n.y) end
    end
end
assert(#island>0,"no lunar island in this world")
local function onIslandTile(p)
    local tx,tz=map:GetTileCoordsAtPoint(p:Get())
    return land(tx,tz) and not main[tx*10000+tz]
end
-- The mainland shore tile nearest the island.
local shore,i,bd
for k in pairs(main) do
    local x,z=math.floor(k/10000),k%10000
    local coast=false
    for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
        local t=map:GetTile(x+d[1],z+d[2])
        if t and TileGroupManager:IsOceanTile(t) then coast=true end
    end
    if coast then
        local cx,_,cz=map:GetTileCenterPoint(x,z)
        local p=Vector3(cx,0,cz)
        for _,isl in ipairs(island) do
            local d=p:DistSq(isl)
            if not bd or d<bd then shore,i,bd=p,isl,d end
        end
    end
end
assert(shore,"no mainland shore")
local dir=(i-shore):GetNormalized()
local start=shore-dir*6
-- The goal: an island point well inland (a passable lunar tile).
local goal=i
out("SETUP mainland",string.format("%.0f,%.0f",start.x,start.z),"island",string.format("%.0f,%.0f",goal.x,goal.z),
    string.format("gap=%.0f",shore:Dist(goal)))
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
TheWorld.components.wicker_hearth:SetHome(start)
a.Physics:Teleport(start.x,0,start.z)
local inv=a.components.inventory
for _,name in ipairs({"oar","boat_item","meatballs","meatballs","meatballs"}) do inv:GiveItem(SpawnPrefab(name)) end
local owner=TheWorld.components.wicker_survivor
require("wicker_move_state").Replace(owner,{x=goal.x,z=goal.z,user="fixture"})
TheSim:SetTimeScale(cfg.timescale or 4)
local t0=GetTime()
local limit=cfg.limit or 900
local aboard,landedAt
local task
task=TheWorld:DoPeriodicTask(10,function()
    local t=GetTime()-t0
    local p=a:GetPosition()
    local plat=a:GetCurrentPlatform()
    if plat and not aboard then aboard=t end
    local onIsland=onIslandTile(p) and not plat
    if onIsland and aboard and not landedAt then landedAt=t end
    out(string.format("t=%.0f pos=%.0f,%.0f d=%.0f aboard=%s move=%s msg=%s",t,p.x,p.z,p:Dist(goal),tostring(plat~=nil),
        tostring(owner.moveOrder~=nil),tostring(owner.moveOrder and owner.moveOrder.message)))
    if landedAt or t>limit then
        out("RESULT",landedAt and "pass" or "timeout",string.format("time=%.0f",t),"first_aboard="..tostring(aboard and math.floor(aboard)),
            "landed="..tostring(landedAt and math.floor(landedAt)))
        task:Cancel()
        TheSim:SetTimeScale(1)
        out("DONE")
    end
end)
