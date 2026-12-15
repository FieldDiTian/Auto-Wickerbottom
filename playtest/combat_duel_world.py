"""Duel trials with the real brain on a private server.

Smoke mode starts the household brain after SMOKE PASS. The fixture
playtest/fixtures/combat_duel.lua spawns one creature per trial that targets
Wickerbottom and prints a TRIAL line per fight and a SUMMARY per creature.

    python3 playtest/combat_duel_world.py --cases spider tallbird --trials 5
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
    parser.add_argument("--cases", nargs="+", default=["spider", "spider_warrior", "tallbird", "bunnyman", "merm"])
    parser.add_argument("--trials", type=int, default=5)
    parser.add_argument("--limit", type=float, default=90)
    parser.add_argument("--timescale", type=float, default=2)
    parser.add_argument("--kit", nargs="+", default=["spear"])
    parser.add_argument("--count", type=int, default=1)
    parser.add_argument("--trace", action="store_true")
    parser.add_argument("--port", type=int, help="first of three UDP ports; lets several runs share the machine")
    parser.add_argument("--stance", default="normal", choices=["hold", "normal", "survive"])
    parser.add_argument("--fixture", default="combat_duel.lua", help="fixture under playtest/fixtures (frog_rain.lua: a forced frog rain)")
    opts = parser.parse_args()

    config = dict(cases=opts.cases, trials=opts.trials, limit=opts.limit, timescale=opts.timescale,
                  kit=opts.kit, count=opts.count, trace=opts.trace, stance=opts.stance)
    root = Path(tempfile.mkdtemp(prefix="wicker-combat-duel-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(opts.port or free_port()))
    log = root / "server.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180)
        command(server, "DUEL_CONFIG=" + lua_value(config))
        send(server, (PROJECT / "playtest/fixtures" / opts.fixture).read_text())
        wait_for(server, log, r"\[Duel\] DONE", 120 + len(opts.cases) * opts.trials * (opts.limit / opts.timescale + 5))
    lines = [l.split("]: ", 1)[-1] for l in log.read_text(errors="replace").splitlines()
             if "[Duel] TRIAL" in l or "[Duel] SUMMARY" in l or "[Duel] ISSUE" in l or "DUEL leave" in l or "DUEL decline" in l or "GROUP leave" in l]
    out = root / "summary.txt"
    out.write_text("\n".join(lines) + "\n")
    for line in lines:
        print(line)
    print(out)


if __name__ == "__main__":
    main()
