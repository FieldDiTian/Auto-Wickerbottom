"""Run the bookshelf and harvest chores together in a disposable, stock DST world."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from farm_world import send
from launch import PROJECT, dedicated_bundle, free_port, installed_game, wait_for


def run(silviculture=False, giants=False):
    root = Path(tempfile.mkdtemp(prefix="wicker-harvest-library-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(free_port()))
    log = root / "server.log"
    with ExitStack() as cleanup:
        server = start(cleanup, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"Spawning player at:", 120)
        fixture, marker = ("silviculture_coverage", "Silviculture") if silviculture else ("harvest_library", "HarvestLibrary")
        if giants:
            fixture, marker = "ripe_giants", "GiantField"
        send(server, (PROJECT / "playtest/fixtures" / (fixture + ".lua")).read_text())
        result = wait_for(server, log, rf"^\[[\d:]+\]: \[{marker}\] (PASS|FAIL).*", 240)
        print(result[0], flush=True)
        if result[1] != "PASS":
            raise RuntimeError(str(log))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--silviculture", action="store_true", help="exercise coverage from an offset reading position")
    parser.add_argument("--giants", action="store_true", help="exercise a Guide move, crop maturity, hammering, and backpack pickup")
    args = parser.parse_args()
    run(args.silviculture, args.giants)
