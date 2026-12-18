"""Exercise 0.4.0 interruption and cancellation on the offline home shard."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile
from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, send_script, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-priority-"))
    print(root, flush=True)
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    app = dedicated_bundle(installed_game(), root)
    log = root / "console.log"
    with ExitStack() as stack:
        port = free_port(locks=stack, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home",
                   DST_TEST_PORT=str(port), DST_TEST_LEARNING="true")
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] TEST_HOME position", 140)
        send_script(server, (PROJECT/"playtest/fixtures/priority_040.lua").read_text())
        command(server, "TheSim:SetTimeScale(2)")
        for step in ("autonomous", "accepted", "distant", "contact", "interrupted", "resumed", "completed", "cancel", "PASS"):
            match = wait_for(server, log, r"^\[[\d:]+\]: \[Priority040\] " + step + r"[^\n]*", 100)
            print(match[0], flush=True)


if __name__ == "__main__":
    run()
