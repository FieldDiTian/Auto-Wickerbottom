-- Use the isolated forage-mode world only. Observe real attacks, fill and pour.
local state=TheWorld.components.wicker_survivor
local a=assert(state.actor)
local hearth=TheWorld.components.wicker_hearth
assert(not hearth:GetHome(),"fresh forage sandbox required")
local map=TheWorld.Map
local function open(p)
    return map:IsPassableAtPoint(p:Get()) and map:IsAboveGroundAtPoint(p:Get()) and not map:IsPointNearHole(p)
        and not map:IsGroundTargetBlocked(p)
end
local centre,dir
local function test(p)
    if not open(p) or #TheSim:FindEntities(p.x,0,p.z,50,nil,{"INLIMBO"},{"pond","frog","mosquito","hostile","beehive","tentacle"})>0 then return end
    for n=0,7 do
        local u=Vector3(math.cos(n*PI/4),0,math.sin(n*PI/4))
        local endpt=p+u*15
        local good=open(endpt) and TheWorld.Pathfinder:IsClear(p.x,0,p.z,endpt.x,0,endpt.z,{ignorewalls=false})
        for i=-4,19 do
            if not good or not open(p+u*i) then good=false;break end
        end
        if good then centre,dir=p,u;return true end
    end
end
if not test(a:GetPosition()) then
    for _,node in ipairs(TheWorld.topology.nodes) do if test(Vector3(node.x,0,node.y)) then break end end
end
assert(centre,"no clear inland pond test location")
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
local offset=Vector3(-dir.z,0,dir.x)
local function place(name,p)
    local v=assert(SpawnPrefab(name));v.Transform:SetPosition(p:Get());return v
end
local home=place("firepit",centre-offset*3);hearth:SetHome(home:GetPosition())
for _,key in ipairs({"preparedfood","log","twigs","cutgrass","rocks","flint","charcoal","lightbulb","dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy","fig","glommerfuel","goldnugget","pigskin","meat","poop"}) do hearth:SetTarget(key,0) end
a.Physics:Teleport(centre:Get())
local p=centre+offset*4
local tx,tz=map:GetTileCoordsAtPoint(p:Get())
local tile=Vector3(map:GetTileCenterPoint(tx,tz))
map:SetTile(tx,tz,WORLD_TILES.FARMING_SOIL)
TheWorld.components.farming_manager:SetTileNutrients(tx,tz,80,80,80)
local plant=place("farm_plant_potato",tile)
plant.components.growable:SetStage(2)
local manager=TheWorld.components.farming_manager
manager:AddSoilMoistureAtPoint(tile.x,0,tile.z,-100)
assert(not manager:IsSoilMoistAtPoint(tile:Get()))
local bag=a.components.inventory
local can=SpawnPrefab("wateringcan");can.components.finiteuses:SetUses(0);bag:GiveItem(can)
for _,n in ipairs({"spear","footballhat","torch","meat_dried"}) do
    local v=SpawnPrefab(n)
    if n=="meat_dried" then v.components.stackable:SetStackSize(6) end
    bag:GiveItem(v)
end
local pond=place("pond",centre+dir*14)
local brood=pond.components.childspawner
-- The fixture supplies exactly one live ordinary frog. Suppress additional
-- births on this one test pond so the distinct group-escape case cannot race it.
brood:SetMaxChildren(0)
local record={actor=a,can=can,pond=pond,plant=plant,tile=tile,hits=0,started=GetTime()}
rawset(_G,"FROG_IRRIGATION_QA",record)
local used=pond.components.watersource.onusefn
pond.components.watersource.onusefn=function(v,...)
    if record.target then record.nativeFill=true end
    if used then return used(v,...) end
end
record.release=TheWorld:DoPeriodicTask(FRAMES,function()
    local next=state.machine and state.machine.pending
    if not next or next.name~="FILL_WATERING_CAN" or a:GetDistanceSqToInst(pond)>7^2 then return end
    record.release:Cancel()
    local frog=assert(SpawnPrefab("frog"))
    frog.entity:SetCanSleep(false)
    local bank=a:GetPosition()+(pond:GetPosition()-a:GetPosition()):GetNormalized()*1.8+offset*.85
    frog.Physics:Teleport(bank:Get())
    record.target=frog
    print("[PondClearQA] BLOCK",frog.GUID,a:GetDistanceSqToInst(frog),next.name)
    frog:ListenForEvent("attacked",function(_,d)
        if d.attacker==a then
            record.hits=record.hits+1
            local weapon=a.components.combat:GetWeapon()
            print("[PondClearQA] HIT",record.hits,frog.components.health.currenthealth,weapon and weapon.prefab)
        end
    end)
    frog:ListenForEvent("death",function(_,d)
        record.killed=d.afflicter==a
        print("[PondClearQA] KILL",record.killed,record.hits)
    end)
end)
local last
record.watch=TheWorld:DoPeriodicTask(.35,function()
    local cur=state.machine and state.machine.current
    local line=cur and cur.id.."/"..tostring(cur.reason)
    if line~=last then last=line;print("[PondClearQA] TASK",line) end
    if record.nativeFill and can.components.finiteuses:GetUses()>0 then record.filled=true end
    if record.filled and record.killed and record.hits>0 and manager:IsSoilMoistAtPoint(tile:Get()) then
        for _,row in ipairs(state.history) do
            if row.event=="step" and row.action=="WATER_TILE" then
                print("[PondClearQA] PASS",record.hits,can.components.finiteuses:GetUses(),GetTime()-record.started)
                record.watch:Cancel();return
            end
        end
    end
end)
print("[PondClearQA] START",a.GUID,pond.GUID,centre,tile)
TheSim:SetTimeScale(2)
