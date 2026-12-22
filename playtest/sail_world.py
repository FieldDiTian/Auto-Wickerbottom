"""Sailing fixture (E07) with the real brain on a private server.

She starts on the mainland coast nearest the Lunar Island with an oar and
a boat kit; a move order marks the island. Passes when she stands on it.

    python3 playtest/sail_world.py --limit 900 --timescale 4
"""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from combat_probe_world import lua_value, send
from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--limit", type=float, default=900, help="game seconds")
    parser.add_argument("--timescale", type=float, default=4)
    parser.add_argument("--trace", action="store_true")
    parser.add_argument("--port", type=int)
    opts = parser.parse_args()
    config = dict(limit=opts.limit, timescale=opts.timescale)
    root = Path(tempfile.mkdtemp(prefix="wicker-sail-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(opts.port or free_port()))
    log = root / "server.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180)
        command(server, "SAIL_CONFIG=" + lua_value(config))
        send(server, (PROJECT / "playtest/fixtures/sail.lua").read_text())
        wait_for(server, log, r"^\[[\d:]+\]: \[Sail\] DONE\b", 180 + opts.limit / opts.timescale + 60)
    keep = ("[Sail]", "SEA_ROUTE", "LONG_ROUTE", "TASK", "DECIDE") if opts.trace else ("[Sail]", "SEA_ROUTE", "LONG_ROUTE")
    lines = [l.split("]: ", 1)[-1] for l in log.read_text(errors="replace").splitlines()
             if "RemoteCommandInput" not in l and any(k in l for k in keep)]
    out = root / "summary.txt"
    out.write_text("\n".join(lines) + "\n")
    for line in lines:
        print(line)
    print(out)


if __name__ == "__main__":
    main()
