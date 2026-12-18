"""Exploration fixture (E06) with the real brain on a private server.

Exploration is requested at her home; passes when she has seen at least 8
new cells (32 units each) within the limit.

    python3 playtest/explore_world.py --limit 600 --timescale 4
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
    root = Path(tempfile.mkdtemp(prefix="wicker-explore-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(opts.port or free_port()))
    log = root / "server.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180)
        command(server, "EXPLORE_CONFIG=" + lua_value(config))
        send(server, (PROJECT / "playtest/fixtures/explore.lua").read_text())
        wait_for(server, log, r"^\[[\d:]+\]: \[Explore\] DONE\b", 180 + opts.limit / opts.timescale + 60)
    keep = ("[Explore]", "EXPLORE", "LONG_ROUTE", "TASK", "DECIDE") if opts.trace else ("[Explore]", "EXPLORE", "LONG_ROUTE")
    lines = [l.split("]: ", 1)[-1] for l in log.read_text(errors="replace").splitlines()
             if "RemoteCommandInput" not in l and any(k in l for k in keep)]
    out = root / "summary.txt"
    out.write_text("\n".join(lines) + "\n")
    for line in lines:
        print(line)
    print(out)


if __name__ == "__main__":
    main()
