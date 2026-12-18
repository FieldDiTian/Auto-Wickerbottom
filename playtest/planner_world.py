"""Check alternative meal plans, actual payments and a native wood delivery."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, send_script, wait_for


def run(case):
    root = Path(tempfile.mkdtemp(prefix="wicker-planner-"))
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
        wait_for(server, log, r"^\[[\d:]+\]: \[Wickerbot\] TEST_HOME position", 150)

        def check(name, label, timeout):
            send_script(server, (PROJECT / "playtest/fixtures" / (name + ".lua")).read_text())
            pattern = r"^\[[\d:]+\]: \[" + label + r"\] PASS[^\n]*"
            print(wait_for(server, log, pattern, timeout)[0], flush=True)

        if case != "wood":
            check("planner_meal", "Meal040", 15)
        command(server, "TheSim:SetTimeScale(3)")
        if case != "wood":
            check("meal_receipts_040", "MealLive", 120)
        if case != "meals":
            check("wood_receipts_040", "WoodLive", 300)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=["wood", "meals", "all"], default="all")
    run(parser.parse_args().case)
