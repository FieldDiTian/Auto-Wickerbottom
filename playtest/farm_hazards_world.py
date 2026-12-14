"""Run farm work around a Brightshade and a live fence in an isolated world."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, dedicated_bundle, free_port, installed_game, send_script, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-field-"))
    log = root / "console.log"
    print(log, flush=True)
    with ExitStack() as stack:
        app = dedicated_bundle(installed_game(), root)
        port = free_port(locks=stack, cache=Path.home() / "Library/Caches/WickerbottomPlaytest")
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(port),
                   DST_TEST_AUTO_SUMMON="true", DST_TEST_LEARNING="false")
        srv = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(srv, log, r"^\[[\d:]+\]: \[Wickerbot\] TEST_HOME position=", 145)
        send_script(srv, (Path(__file__).parent / "fixtures/farm_hazards.lua").read_text())
        verdict = wait_for(srv, log, r"^\[[\d:]+\]: \[PlotCase\] (PASS|FAIL)[^\n]*", 125)[0]
        if "[PlotCase] PASS" not in verdict:
            raise RuntimeError(verdict)
        print(verdict)


if __name__ == "__main__":
    run()
