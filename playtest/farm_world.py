"""Run both planting policies and collect native crop yields on an isolated server."""
import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import DEDICATED, PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def send(server, source):
    command(server, 'FARMCASE=""')
    for line in source.splitlines():
        command(server, 'FARMCASE=FARMCASE..' + json.dumps(line + "\n"))
    command(server, "assert(loadstring(FARMCASE))(); FARMCASE=nil")


VARS = """
local f=TheWorld.components.wicker_test_site.frame
local a=TheWorld.components.wicker_survivor.actor
local map=TheWorld.Map
local fx,fz=8,8
local function tile(u,v) return f.x+u*f.dx-v*f.dz,0,f.z+u*f.dz+v*f.dx end
local x,y,z=tile(fx,fz)
local farm=TheWorld.components.farming_manager
local tx,tz=map:GetTileCoordsAtPoint(x,y,z)
local function give(name,n)
    local v=SpawnPrefab(name)
    if v.components.stackable then v.components.stackable:SetStackSize(n) end
    a.components.inventory:GiveItem(v)
    return v
end
local function current()
    local rows=TheWorld.components.wicker_hearth.farmPlans
    for _,r in pairs(rows.active or {}) do return r end
end
"""

SETUP = VARS + """
for _,u in ipairs({8,12}) do for _,v in ipairs({8,12}) do
    local tx,tz=map:GetTileCoordsAtPoint(tile(u,v))
    for _,ent in ipairs(map:GetEntitiesOnTileAtPoint(tile(u,v))) do
        if ent:HasTag("farm_plant") or ent.prefab=="farm_soil" then ent:Remove() end
    end
    if u~=fx or v~=fz then map:SetTile(tx,tz,WORLD_TILES.GRASS) end
end end
farm:SetTileNutrients(tx,tz,0,0,0)
for _,v in ipairs(TheSim:FindEntities(f.x,0,f.z,30,nil,{"INLIMBO"})) do
    if v:HasTag("pickable") or v.prefab=="beefalo" or v.prefab=="cookpot" then v:Remove() end
end
give("farm_hoe",1)
give("wateringcan",1).components.finiteuses:SetPercent(1)
give("glommerfuel",5)
give("meatballs",4)
give("tomato_seeds",4)
give("potato_seeds",4)
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:DoPeriodicTask(1,function()
    local b=current()
    if b and b.planted==8 then print("[FarmCase] PLANTED id="..b.id) end
end)
TheSim:SetTimeScale(4)
"""

GROWTH = VARS + """
local initial=assert(current())
assert(initial.id==1 and initial.planted==8 and initial.harvested==0)
print("[FarmCase] RESTORED id="..initial.id.." planted="..initial.planted)
local group=TheWorld:DoPeriodicTask(1,function()
    local b=current()
    if not b or b.mode~="giant" or b.planted<8 or b.water<1 or not next(b.fertilizer) then return end
    local crops={}
    for _,v in ipairs(map:GetEntitiesOnTileAtPoint(x,0,z)) do
        if v:HasTag("farm_plant") then
            if v:HasTag("tendable_farmplant") or v:HasTag("pickable") then return end
            table.insert(crops,v)
        end
    end
    if #crops~=8 then return end
    local n1,n2,n3=farm:GetTileNutrients(tx,tz)
    if math.min(n1,n2)<8 or n3<16 or not farm:IsSoilMoistAtPoint(x,0,z) then return end
    for _,v in ipairs(crops) do v.components.growable:DoGrowth() end
end)
TheWorld:ListenForEvent("wicker_farm_batch_settled",function(_,b)
    if b.mode=="giant" and b.harvested==8 then
        group:Cancel()
        assert(b.id==initial.id and b.giant==8 and b.yield.potato_oversized==4 and b.yield.tomato_oversized==4)
        assert(b.tended>=24 and b.tendingSeconds>0)
        print("[FarmCase] GIANT id="..b.id.." water="..b.water.." fertilizer="..b.fertilizer.glommerfuel.." tended="..b.tended)
        TheWorld.components.wicker_hearth:SetTarget("preparedfood",99)
        give("carrot_seeds",1)
    elseif b.mode=="ordinary" and b.harvested>0 then
        assert(b.id>initial.id and b.yield.carrot==1)
        print("[FarmCase] ORDINARY id="..b.id.." carrots="..b.yield.carrot)
    end
end)
TheWorld:DoPeriodicTask(2,function()
    local b=current()
    if not b or b.mode~="ordinary" or b.planted~=1 then return end
    for _,v in ipairs(map:GetEntitiesOnTileAtPoint(x,0,z)) do
        if v.prefab=="farm_plant_carrot" and not v:HasTag("pickable") then v.components.growable:DoGrowth() end
    end
end)
TheSim:SetTimeScale(4)
print("[FarmCase] READY")
"""


def run_guide_round():
    root = Path(tempfile.mkdtemp(prefix="guide-till-check-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    log = root / "console.log"
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    with ExitStack() as stack:
        port = free_port(locks=stack, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(port))
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"Spawning player at:", 150)
        send(server, (PROJECT / "playtest/fixtures/guide_till_round.lua").read_text())
        prefix = r"^\[[\d:]+\]: \[GuideTill\] "
        print(wait_for(server, log, prefix + r"PASS [^\n]+", 160, reject=prefix + "FAIL")[0], flush=True)


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-farm-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(free_port()))
    log = root / "farm.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] TEST_HOME position", 100)
        send(server, SETUP)
        wait_for(server, log, r"^\[[\d:]+\]: \[FarmCase\] PLANTED id=1", 110)
    log=root/"after-reload.log"
    with ExitStack() as stack:
        mod = app / "Contents/mods/autonomous_wickerbottom"
        mod.symlink_to(PROJECT / "autonomous_wickerbottom", target_is_directory=True)
        stack.callback(mod.unlink)
        binary=app/"Contents/MacOS"/DEDICATED
        server=start(stack,[str(binary),"-offline","-skip_update_server_mods","-persistent_storage_root",
            str(root/"state"),"-conf_dir","DoNotStarveTogether","-cluster","WickerTest","-shard","Master",
            "-ugc_directory",str(root/"ugc")],log,env,binary.parent)
        wait_for(server,log,r"TEST_HOME .*restored=true",75)
        send(server,GROWTH)
        wait_for(server, log, r"^\[[\d:]+\]: \[FarmCase\] GIANT id=", 100)
        wait_for(server, log, r"^\[[\d:]+\]: \[FarmCase\] ORDINARY id=", 45)
    print("PASS empty field, irrigation, fertilizer, restored batch, giant and ordinary harvests", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--guide", action="store_true", help="check till, tend and harvest orders in one offline world")
    if parser.parse_args().guide:
        run_guide_round()
    else:
        run()
