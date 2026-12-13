"""Targeted save/load test for an in-progress long move. Disposable offline shard only."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from farm_world import send
from launch import DEDICATED, PROJECT, dedicated_bundle, free_port, installed_game, wait_for

SETUP = """
assert(TheNet:IsDedicatedOfflineCluster())
local owner=TheWorld.components.wicker_survivor
local a=assert(owner.actor)
local here=a:GetPosition()
local nav=require("wicker_long_route")
local orders=require("wicker_player_orders")
local area=require("wicker_command_area")
for _,node in ipairs(TheWorld.topology.nodes) do
    local p=Vector3(node.x,0,node.y)
    local dist=here:Dist(p)
    if dist>45 and dist<100 and area.IsGround(p.x,p.z) and nav.Walkable(p.x,p.z)
            and TheWorld.Pathfinder:IsClear(here.x,0,here.z,p.x,0,p.z,{allowocean=false}) then
        assert(orders.Scripted("route-check","ROUTE_KIND",{x=p.x,z=p.z}))
        local move=owner.moveOrder
        orders.Move({actor=a})
        local runtime=require("wicker_move_state").Runtime(move)
        assert(not move.longRoute and not move.navCache and not move.boat)
        local status=runtime.longRoute and runtime.longRoute.status
        assert(status=="searching")
        local function save()
            assert(owner.moveOrder==move and not move.longRoute)
            print("[RouteTest] before save",runtime.longRoute.status,move.x,move.z,move.user,tostring(move.logout))
            if STRIP_ROUTE then
                nav.Kill(runtime.longRoute)
                runtime.longRoute=nil
                print("[RouteTest] control dropped longRoute only")
            end
            c_shutdown(true)
        end
        if WAIT_FOUND then
            local timer
            timer=TheWorld:DoPeriodicTask(FRAMES,function()
                if runtime.longRoute and runtime.longRoute.status=="found" then timer:Cancel();save() end
            end)
        else save() end
        return
    end
end
print("[RouteTest] no clear test leg")
"""
OBSERVE = """
assert(TheNet:IsDedicatedOfflineCluster())
local owner=TheWorld.components.wicker_survivor
local o=assert(owner.moveOrder,"move order missing on load")
assert(o.user=="route-check" and (o.logout or false)==EXPECT_LOGOUT)
assert(o.x==GOAL_X and o.z==GOAL_Z and not o.longRoute and not o.navCache and not o.boat)
local p=Vector3(o.x,0,o.z)
local start=GetTime()
local at=owner.actor:GetPosition()
local timer
timer=TheWorld:DoPeriodicTask(1,function()
    local r=require("wicker_move_state").Runtime(o).longRoute
    local a=owner.actor
    local elapsed=GetTime()-start
    if owner.offline then
        local saved=assert(owner.record)
        assert(EXPECT_LOGOUT and not owner.moveOrder and not a)
        assert((saved.x-p.x)^2+(saved.z-p.z)^2<=1)
        print("[RouteTest] logged out")
        timer:Cancel()
        return
    end
    local moved=at:Dist(a:GetPosition())
    if elapsed<3 or elapsed>13 then
        print("[RouteTest] after load",elapsed,r and r.status,r and r.search and r.search.status,
            r and r.search and r.search.work,moved,o.message)
    end
    if not EXPECT_LOGOUT and not owner.moveOrder and a:GetPosition():Dist(p)<=1 then
        print("[RouteTest] arrived")
        timer:Cancel()
    elseif elapsed>=15 and moved<.1 and r and r.status=="searching" then
        print("[RouteTest] stalled")
        timer:Cancel()
    end
end)
TheSim:SetTimeScale(2)
"""


def run(control, found=False, logout=False):
    root = Path(tempfile.mkdtemp(prefix="wicker-route-reload-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    before, after = root / "before.log", root / "after.log"
    with ExitStack() as locks:
        port = free_port(locks=locks, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(port),
                   DST_TEST_AUTO_SUMMON="true")
        with ExitStack() as stack:
            server = start(stack, ["bash", "run-isolated.sh", str(root)], before, env, PROJECT)
            wait_for(server, before, r"Spawning player at:", 150)
            setup = (SETUP.replace("STRIP_ROUTE", str(control).lower())
                     .replace("WAIT_FOUND", str(found).lower())
                     .replace("ROUTE_KIND", "offline" if logout else "move"))
            send(server, setup)
            marker = r"^\[[\d:]+\]: \[RouteTest\] "
            result = wait_for(None, before, marker + r"(before save|no clear)[^\n]*", 15)
            print(result[0], flush=True)
            if result[1] != "before save":
                raise RuntimeError("fixture could not find a clear straight leg")
            status, x, z, issuer, _ = result[0].split("before save", 1)[1].split()
            assert status == ("found" if found else "searching") and issuer == "route-check"
            if server.wait(timeout=40):
                raise RuntimeError("could not save the test world")
        with ExitStack() as stack:
            mod = app / "Contents/mods/autonomous_wickerbottom"
            mod.symlink_to(PROJECT / "autonomous_wickerbottom", target_is_directory=True)
            stack.callback(mod.unlink)
            binary = app / "Contents/MacOS" / DEDICATED
            server = start(stack, [str(binary), "-offline", "-skip_update_server_mods",
                "-persistent_storage_root", str(root / "state"), "-conf_dir", "DoNotStarveTogether",
                "-cluster", "WickerTest", "-shard", "Master", "-ugc_directory", str(root / "ugc")],
                after, env, binary.parent)
            try:
                wait_for(server, after, r"^\[[\d:]+\]: \[Wickerbot\] (?:DECIDE|TASK) ", 110,
                         reject=r"Generating world with preset")
            except RuntimeError:
                for line in after.read_text(errors="replace").splitlines():
                    if "attempt to call global 'loadstring'" in line:
                        raise SystemExit("FAIL reloading the world. " + line[:200]) from None
                raise
            send(server, OBSERVE.replace("EXPECT_LOGOUT", str(logout).lower())
                 .replace("GOAL_X", str(float(x))).replace("GOAL_Z", str(float(z))))
            result = wait_for(server, after, marker + r"(arrived|stalled|logged out)", 70)
            print(result[0], flush=True)
            if result[1] != ("logged out" if logout else "arrived"):
                raise SystemExit("The saved search did not resume")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--control", action="store_true", help="drop the runtime route before saving")
    parser.add_argument("--found", action="store_true", help="save after a path is found")
    parser.add_argument("--logout", action="store_true", help="verify actual logout at the saved mark")
    run(**vars(parser.parse_args()))
