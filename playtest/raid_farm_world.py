"""Exercise the reported farm, beefalo, temperature and raid cases in one disposable world."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from farm_world import send
from launch import PROJECT, dedicated_bundle, free_port, installed_game, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-raid-farm-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(free_port()))
    log = root / "test.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] TEST_HOME position", 110)

        def stage(source, expected, timeout=65):
            offset = len(log.read_text(errors="replace"))
            send(server, source)
            result = wait_for(server, log, r"^\[[\d:]+\]: " + expected, timeout, offset=offset)
            print(result[0], flush=True)

        stage("""
local a=TheWorld.components.wicker_survivor.actor
local f=TheWorld.components.wicker_test_site.frame
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,50,{"watersource"},{"INLIMBO"})) do
    if v.components.watersource then v.components.watersource.available=false end
end
local inv=a.components.inventory
local can=SpawnPrefab("wateringcan")
can.components.finiteuses:SetUses(0)
inv:GiveItem(can)
local ice=SpawnPrefab("ice")
ice.components.stackable:SetStackSize(4)
inv:GiveItem(ice)
local probe
probe=TheWorld:DoPeriodicTask(.25,function()
    local state=TheWorld.components.wicker_survivor
    local history=state.history
    local filled,watered=false,false
    for _,v in ipairs(history) do
        if v.event=="step" and v.action=="FILL_CAN_FROM_ICE" then filled=true end
        if filled and v.event=="step" and v.action=="WATER_TILE" then watered=true end
    end
    if watered then
        probe:Cancel()
        print("[RaidFarm] watered dry field with stock ice and native can")
    end
end)
TheSim:SetTimeScale(4)
""", r"\[RaidFarm\] watered dry field.*")

        stage("""
local s=TheWorld.components.wicker_survivor
local f=TheWorld.components.wicker_test_site.frame
local h=TheWorld.components.wicker_hearth
h:SetReserve("ice",4)
local function point(u,v) return Vector3(f.x+u*f.dx-v*f.dz,0,f.z+u*f.dz+v*f.dx) end
local pond
for _,uv in ipairs({{4,14},{2,17},{0,15},{-2,13},{-4,15}}) do
    local p=point(uv[1],uv[2])
    if TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsPointNearHole(p) and not TheWorld.Map:IsGroundTargetBlocked(p) then
        pond=SpawnPrefab("pond_mos")
        pond.Transform:SetPosition(p:Get())
        break
    end
end
assert(pond,"no freshwater bank in the test fixture")
for _,tile in ipairs(require("wicker_home_layout").fields) do
    local p=point(tile.x,tile.z)
    TheWorld.components.farming_manager:AddSoilMoistureAtPoint(p.x,0,p.z,-100)
end
local filled,watered=false,false
-- The stock fillable consumes the source before raising the can's uses.
-- Record the source and verify both later confirmations in the task history.
local source=pond.components.watersource
local previous=source.onusefn
source.onusefn=function(v) filled=true; if previous then previous(v) end end
local probe
probe=TheWorld:DoPeriodicTask(.25,function()
    if not filled then return end
    local haveFill=false
    for _,row in ipairs(s.history) do
        if row.task=="farm" and row.event=="step" then
            if row.action=="FILL_WATERING_CAN" and row.target=="pond_mos" then haveFill=true end
            if haveFill and row.action=="WATER_TILE" then watered=true end
        end
    end
    if watered then
        probe:Cancel()
        source.onusefn=previous
        h:SetReserve("ice",0)
        print("[RaidFarm] native pond fill followed by watering the field")
    end
end)
""", r"\[RaidFarm\] native pond fill followed by watering the field")

        stage("""
local s=TheWorld.components.wicker_survivor
local a=s.actor
local cow=FindEntity(a,45,function(v)return v.prefab=="beefalo" end,{"beefalo"})
local b=cow.components.brushable
b.lastbrushcycle=TheWorld.state.cycles-math.max(1,b.cyclesperprize)
cow.components.hunger:SetPercent(.65)
a.components.inventory:GiveItem(SpawnPrefab("brush"))
local probe
probe=TheWorld:DoPeriodicTask(.25,function()
    local row=s.lastBeefaloCare
    if row and row.kind=="brushing" and row.after>row.before then
        probe:Cancel()
        print(string.format("[RaidFarm] native brushing raised domestication %.5f -> %.5f",row.before,row.after))
    end
end)
""", r"\[RaidFarm\] native brushing raised domestication [0-9.]+ -> [0-9.]+")

        for season, gear, outside, body in [
            ("winter", "winterhat", -20, 11),
            ("summer", "eyebrellahat", 85, 60),
        ]:
            stage(f"""
local a=TheWorld.components.wicker_survivor.actor
local net=TheWorld.net.components.worldtemperature
TheWorld:PushEvent("ms_setseason","{season}")
net:SetTemperatureMod(0,{outside})
a.components.inventory:GiveItem(SpawnPrefab("{gear}"))
a.components.temperature:SetTemperature({body})
local function equipped(_,data)
    if data.item.prefab=="{gear}" then
        a:RemoveEventCallback("equip",equipped)
        local c=a.components.temperature
        print(string.format("[RaidFarm] {season} {gear} at %.2f safe=%s",c:GetCurrent(),tostring(not c:IsOverheating() and not c:IsFreezing())))
    end
end
a:ListenForEvent("equip",equipped)
""", rf"\[RaidFarm\] {season} {gear} at [-\d.]+ safe=true")

        stage("""
local a=TheWorld.components.wicker_survivor.actor
local hearth=TheWorld.components.wicker_hearth
local p,pit=TheWorld.components.wicker_test_site.resolveHome()
TheWorld.net.components.worldtemperature:SetTemperatureMod(0,22)
a.components.temperature:SetTemperature(30)
TheWorld:PushEvent("ms_setseason","winter")
local start=GetTime()
local s=TheWorld.components.wicker_survivor
local function growl()
    SpawnPrefab("deerclopswarning_lvl1").Transform:SetPosition(a.Transform:GetWorldPosition())
end
growl()
local warnings=TheWorld:DoPeriodicTask(14,growl)
local probe
probe=TheWorld:DoPeriodicTask(.2,function()
    if GetTime()-start>60 then
        warnings:Cancel(); probe:Cancel()
        print("[RaidFarm] evacuation missed the warning period")
        return
    end
    local raid=s.retreat and s.retreat.raid
    if not raid then return end
    local confirmed=false
    for _,r in ipairs(s.history) do
        if r.task=="giant_raid" and r.event=="step" and r.action=="RETREAT_RAID" then confirmed=true end
    end
    local distance=a:GetPosition():Dist(p)
    local nearBase=false
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,30,{"structure"},{"INLIMBO"})) do
        if a:IsNear(v,41) then nearBase=true;break end
    end
    if confirmed and not nearBase and not a.components.health:IsDead() and pit:IsValid() then
        warnings:Cancel(); probe:Cancel()
        print(string.format("[RaidFarm] evacuated %.1f before giant spawn in %.1f seconds",distance,GetTime()-start))
    end
end)
""", r"\[RaidFarm\] evacuated [0-9.]+ before giant spawn in [0-9.]+ seconds")

        stage("""
local s=TheWorld.components.wicker_survivor
local a=s.actor
local hearth=TheWorld.components.wicker_hearth
local home,pit=TheWorld.components.wicker_test_site.resolveHome()
local origin=a:GetPosition()
local angle=math.atan2(origin.z-home.z,origin.x-home.x)
local offset=FindWalkableOffset(origin,-angle,12,16,true,false)
assert(offset,"expected land beside the evacuated actor")
local pos=origin+offset
local boss=SpawnPrefab("deerclops")
boss.Physics:Teleport(pos:Get())
local minimum=math.huge
local start=GetTime()
local seen=false
local initialLosses=#s.incidents
local probe
probe=TheWorld:DoPeriodicTask(.2,function()
    minimum=math.min(minimum,a:GetPosition():Dist(home))
    local raid=s.retreat and s.retreat.raid
    seen=seen or (raid and raid.bossX~=nil)
    if GetTime()-start>15 then
        probe:Cancel()
        if seen and boss:IsValid() and minimum>40 and pit:IsValid()
            and not a.components.health:IsDead() and #s.incidents==initialLosses then
            print(string.format("[RaidFarm] live Deerclops, minimum hearth distance %.1f, bot alive, hearth intact",minimum))
        else
            print("[RaidFarm] encounter failed",seen,boss:IsValid(),minimum,#s.incidents)
        end
    end
end)
""", r"\[RaidFarm\] live Deerclops, minimum hearth distance [0-9.]+, bot alive, hearth intact")
    print("PASS raid, watering, domestication, winter and summer in one isolated world", flush=True)


if __name__ == "__main__":
    run()
