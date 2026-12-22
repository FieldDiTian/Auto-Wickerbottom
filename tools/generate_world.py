"""Generate a fresh day-1 world (Master + Caves) as a training baseline.

    python3 tools/generate_world.py NAME [--base]

Starts both shards in an isolated run with the default SURVIVAL_TOGETHER
and DST_CAVE presets, no resident summoned (forage mode, no auto summon),
saves once the caves are connected, stops, and imports the run's save with
tools/import_world.py (latest generation, cleaned shardindex, registered in
training/local-worlds.json). With --base, playtest/training/starter_base.lua
first builds a player's starter base (structures only) beside the Florid
Postern; train.py later summons her there, as if the player had built it.
"""
from contextlib import ExitStack
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "playtest"))
sys.path.insert(0, str(ROOT / "tools"))
from launch import DEDICATED, PROJECT, command, send_script, dedicated_bundle, free_port, installed_game, snapshot_inventory, stop_server, wait_for  # noqa: E402
import import_world  # noqa: E402


def main(name, base=False):
    run = Path(tempfile.mkdtemp(prefix="wicker-genworld-"))
    print(run, flush=True)
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    with ExitStack() as cleanup:
        port = free_port(set(), cleanup, cache)
        cave_port = free_port(set(range(port, port + 3)), cleanup, cache, use_requested=False)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            link_port = probe.getsockname()[1]
        app = dedicated_bundle(installed_game(), run)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_PORT=str(port), DST_TEST_CAVE_PORT=str(cave_port),
                   DST_TEST_LINK_PORT=str(link_port), DST_TEST_LINK_KEY=secrets.token_hex(24), DST_TEST_CAVE_ID="2",
                   DST_TEST_MODE="forage", DST_TEST_AUTO_SUMMON="false", DST_TEST_LEARNING="false",
                   DST_TEST_CLUSTER_NAME="Wicker Worldgen " + name, DST_TEST_ENCODE_USERS="true")
        console = cleanup.enter_context((run / "console.log").open("w"))
        server = subprocess.Popen([str(PROJECT / "run-isolated.sh"), str(run)], env=env, stdin=subprocess.PIPE,
                                  stdout=console, stderr=console, text=True, start_new_session=True)
        cleanup.callback(stop_server, server)
        wait_for(server, run / "console.log", r"^Test root:", 15)
        binary = app / "Contents/MacOS" / DEDICATED
        cave_out = cleanup.enter_context((run / "caves-console.log").open("w"))
        caves = subprocess.Popen([str(binary), "-offline", "-skip_update_server_mods", "-persistent_storage_root",
                                  str(run / "state"), "-conf_dir", "DoNotStarveTogether", "-cluster", "WickerTest",
                                  "-shard", "Caves", "-ugc_directory", str(run / "ugc-caves")],
                                 cwd=binary.parent, env=env, stdin=subprocess.PIPE, stdout=cave_out,
                                 stderr=cave_out, text=True, start_new_session=True)
        cleanup.callback(stop_server, caves)
        log = run / "state/DoNotStarveTogether/WickerTest/Master/server_log.txt"
        wait_for(caves, log, r"World .*\(Caves\) is now connected", 600)
        save = run / "state/DoNotStarveTogether/WickerTest/Master/save"
        cave_save = run / "state/DoNotStarveTogether/WickerTest/Caves/save"
        time.sleep(5)
        if base:
            send_script(server, (ROOT / "playtest/training/starter_base.lua").read_text())
            wait_for(server, log, r"\[Training\] STARTER_BASE ", 60)
        command(server, "c_save()")
        deadline = time.time() + 120
        while time.time() < deadline:
            try:
                snapshot_inventory(save)
                snapshot_inventory(cave_save)
                break
            except (FileNotFoundError, ValueError):
                time.sleep(2)
        time.sleep(5)
    import_world.main(run / "state/DoNotStarveTogether/WickerTest", name)


if __name__ == "__main__":
    main(sys.argv[1], base="--base" in sys.argv[2:])
