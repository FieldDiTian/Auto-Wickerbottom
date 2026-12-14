"""Check home chores and blocked Guide orders on an isolated shard."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, dedicated_bundle, free_port, installed_game, send_script, wait_for


def run(brightshade=False):
    root = Path(tempfile.mkdtemp(prefix="wicker-chores-"))
    log = root / "console.log"
    print(log, flush=True)
    with ExitStack() as stack:
        app = dedicated_bundle(installed_game(), root)
        port = free_port(locks=stack, cache=Path.home() / "Library/Caches/WickerbottomPlaytest")
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(port),
                   DST_TEST_AUTO_SUMMON="true", DST_TEST_LEARNING="false")
        srv = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(srv, log, r"^\[[\d:]+\]: \[Wickerbot\] TEST_HOME position=", 145)
        fixture="brightshade_home.lua" if brightshade else "home_chores.lua"
        send_script(srv, (Path(__file__).parent / "fixtures" / fixture).read_text())
        verdict = wait_for(srv, log, r"^\[[\d:]+\]: \[ChoresCase\] (PASS|FAIL)[^\n]*", 205, reject=r"^\[[\d:]+\]: \[string .*\]:\d+:")[0]
        if "[ChoresCase] PASS" not in verdict:
            raise RuntimeError(verdict)
        print(verdict)


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--brightshade", action="store_true", help="block then resume a wild fertilize order")
    run(parser.parse_args().brightshade)
