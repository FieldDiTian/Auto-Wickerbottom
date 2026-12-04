"""Run a regular hound, an aggressive mosquito and two overlapping hounds in one private world."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from farm_world import send
from launch import PROJECT, dedicated_bundle, free_port, installed_game, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-timed-duel-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(free_port()))
    log = root / "test.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, "Spawning player at:", 110)
        send(server, (PROJECT / "playtest/fixtures/timed_duel.lua").read_text())
        wait_for(server, log, r"^\[[\d:]+\]: \[TimedDuel\] PASS", 120)
    for line in log.read_text(errors="replace").splitlines():
        if "]: [TimedDuel] RESULT" in line:
            print(line)


if __name__ == "__main__":
    run()
