"""Run the task scheduler through a saved cooking job in a fresh headless DST world."""
from contextlib import ExitStack
import os
from pathlib import Path
import subprocess
import tempfile

from launch import DEDICATED, PROJECT, command, dedicated_bundle, free_port, installed_game, stop_server, wait_for


def start(stack, args, log, env, cwd):
    output = stack.enter_context(log.open("w"))
    server = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=output, stderr=output,
                              text=True, start_new_session=True, env=env, cwd=cwd)
    stack.callback(stop_server, server)
    return server


def run():
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    # Keep the same private port group through both processes and the reload gap.
    with ExitStack() as locks:
        run_world(free_port(locks=locks, cache=cache))


def run_world(port):
    root = Path(tempfile.mkdtemp(prefix="wicker-core-world-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(port))
    first, second = root / "before-save.log", root / "after-load.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], first, env, PROJECT)
        wait_for(server, first, r"\[Wickerbot\] TEST_HOME position", 100, reject="SOCKET_PORT_ALREADY_IN_USE")
        # A teammate removes the target chest during the walk. A second chest
        # has supplies and the bot already has one of the four required twigs.
        command(server, 'local a=TheWorld.components.wicker_survivor.actor a.components.inventory:GiveItem(SpawnPrefab("twigs"))')
        command(server, 'WICKER_CHEST = TheWorld:DoPeriodicTask(.05,function() local w=TheWorld.components.wicker_survivor local m=w.machine if not (m and m.pending and m.pending.name=="WITHDRAW_twigs") then return end local a=w.actor local act=a:GetBufferedAction() or a.components.locomotor.bufferedaction local c=act and act.target if not (c and c.prefab=="treasurechest") then return end local x,y,z=c.Transform:GetWorldPosition() for _,other in ipairs(TheSim:FindEntities(x,y,z,20,{"_container"})) do if other~=c and other.prefab=="treasurechest" then WICKER_CHEST:Cancel() local sticks=SpawnPrefab("twigs") sticks.components.stackable:SetStackSize(8) other.components.container:GiveItem(sticks) c:Remove() print("[CoreTest] CHEST_REMOVED") return end end end)')
        command(server, "TheSim:SetTimeScale(2)")
        wait_for(server, first, r"\[CoreTest\] CHEST_REMOVED\s*$", 30)
        # A generated camp can have enough ripe plants for a full harvest and
        # storage trip before the first feeding. Keep the cook assertion exact.
        wait_for(server, first, r"HOUSEWORK COOK beefalofeed", 120)
        assert "WITHDRAW twigs x3 target_total=4" in first.read_text(errors="replace")
        # Close while the native stewer owns the ingredients.
    with ExitStack() as stack:
        # run-isolated removes its temporary link when the first process exits.
        mod = app / "Contents/mods/autonomous_wickerbottom"
        mod.symlink_to(PROJECT / "autonomous_wickerbottom", target_is_directory=True)
        stack.callback(mod.unlink)
        binary = app / "Contents/MacOS" / DEDICATED
        server = start(stack, [str(binary), "-offline", "-skip_update_server_mods",
                         "-persistent_storage_root", str(root / "state"), "-conf_dir", "DoNotStarveTogether",
                         "-cluster", "WickerTest", "-shard", "Master", "-ugc_directory", str(root / "ugc")],
                       second, env, binary.parent)
        wait_for(server, second, r"TEST_HOME .*restored=true", 65)
        # Introduce a temporary pursuer during the walk to the finished pot.
        command(server, 'WICKER_FIX = TheWorld:DoPeriodicTask(.1,function() local w=TheWorld.components.wicker_survivor local m=w.machine if m and m.current and m.current.id=="feed_beefalo" and m.pending and (m.pending.name=="HARVEST" or m.pending.name=="ACTIVATE") then WICKER_FIX:Cancel() local x,y,z=w.actor.Transform:GetWorldPosition() local h=SpawnPrefab("hound") h.Transform:SetPosition(x+3,y,z) h.components.combat:SetTarget(w.actor) h:DoTaskInTime(4,h.Remove) end end)')
        command(server, "TheSim:SetTimeScale(2)")
        wait_for(server, second, r"TASK survive_pursuit selected", 50)
        wait_for(server, second, r"TASK feed_beefalo completed", 60)
        data = second.read_text(errors="replace")
        assert "HOUSEWORK COOK beefalofeed" not in data, "cooked a duplicate batch after reload"
        assert data.count("HOUSEWORK GIVE beefalo succeeded") == 1
        # All pots have an ingredient claimed by a teammate. Provide a ready ration.
        command(server, 'local a=TheWorld.components.wicker_survivor.actor local x,y,z=a.Transform:GetWorldPosition() for _,p in ipairs(TheSim:FindEntities(x,y,z,45,{"stewer"})) do local c=p.components.container if c:IsEmpty() then c:GiveItem(SpawnPrefab("twigs")) end end a.components.inventory:GiveItem(SpawnPrefab("berries")) a.components.hunger:SetPercent(.12) print("[CoreTest] HUNGRY_OCCUPIED")')
        wait_for(server, second, r"TASK self_meal completed", 25, offset=len(data))
    print("PASS saved cooking job, pursuit preemption, one feeding, eating with occupied pots", flush=True)


if __name__ == "__main__":
    run()
