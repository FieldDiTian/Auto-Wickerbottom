"""Check native cooking rounds and shared crop care on an isolated shard."""
from contextlib import ExitStack
import os
import re
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, dedicated_bundle, free_port, installed_game, send_script, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-cook-"))
    log = root / "console.log"
    print(log, flush=True)
    with ExitStack() as stack:
        app = dedicated_bundle(installed_game(), root)
        port = free_port(locks=stack, cache=Path.home() / "Library/Caches/WickerbottomPlaytest")
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(port),
                   DST_TEST_AUTO_SUMMON="true", DST_TEST_LEARNING="false")
        srv = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(srv, log, r"^\[[\d:]+\]: \[Wickerbot\] TEST_HOME position=", 145)
        send_script(srv, (Path(__file__).parent / "fixtures/cooking_round.lua").read_text())
        verdict = wait_for(srv, log, r"^\[[\d:]+\]: \[KitchenCase\] (PASS|FAIL)[^\n]*", 125, reject=r"^\[[\d:]+\]: \[string .*\]:\d+:")[0]
        if "[KitchenCase] PASS" not in verdict:
            raise RuntimeError(verdict)
        opened = re.findall(r"^\[[\d:]+\]: \[Wickerbot\] CONTAINER_OPEN (\w+) wait=([\d.]+)s",
                            log.read_text(errors="replace"), re.MULTILINE)
        if sum(name == "cookpot" for name, _ in opened) != 8 or any(not 2 <= float(dt) <= 3 for _, dt in opened):
            raise RuntimeError(f"Unexpected pot openings or delay {opened}")
        print(verdict)


if __name__ == "__main__":
    run()
