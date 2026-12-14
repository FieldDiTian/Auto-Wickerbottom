"""Measure creature attack timing and windup-reactive dodging on a private server.

The mod brain stays off (smoke mode). playtest/fixtures/combat_probe.lua drives
the server-controlled Wickerbottom with stock actions and prints one SUMMARY
line per creature, mode and reaction delay. Modes: stand (its own rhythm),
brawl (no dodging: is it interruptible?), react (step back at the windup),
space (fight from the reach edge, short step, counter in the recovery), side.

    python3 playtest/combat_probe_world.py --cases hound tallbird --delays 0 6
"""
import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import re
import tempfile

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for

DEFAULT_CASES = ["hound", "tallbird", "beefalo", "koalefant_summer", "spider", "spider_warrior",
                 "pigman", "merm", "bunnyman", "killerbee", "mosquito", "frog", "werepig", "krampus"]


def lua_value(value):
    if isinstance(value, dict):
        return "{" + ",".join(f"{k}={lua_value(v)}" for k, v in value.items()) + "}"
    if isinstance(value, (list, tuple)):
        return "{" + ",".join(lua_value(v) for v in value) + "}"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, str):
        return json.dumps(value)
    return repr(value)


def send(server, source):
    command(server, 'PROBECASE=""')
    for line in source.splitlines():
        command(server, "PROBECASE=PROBECASE.." + json.dumps(line + "\n"))
    command(server, "assert(loadstring(PROBECASE))(); PROBECASE=nil")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cases", nargs="+", default=DEFAULT_CASES)
    parser.add_argument("--modes", nargs="+", default=["stand", "brawl", "react"])
    parser.add_argument("--port", type=int, help="first of three UDP ports; lets several probes run at once")
    parser.add_argument("--delays", nargs="+", type=int, default=[0, 3, 6])
    parser.add_argument("--attacks", type=int, default=12)
    parser.add_argument("--limit", type=float, default=90)
    parser.add_argument("--timescale", type=float, default=2)
    parser.add_argument("--margin", type=float, default=1.2)
    parser.add_argument("--weapon", default="spear")
    parser.add_argument("--trace", action="store_true")
    opts = parser.parse_args()

    config = dict(cases=opts.cases, modes=opts.modes, delays=opts.delays, attacks=opts.attacks,
                  limit=opts.limit, timescale=opts.timescale, margin=opts.margin, weapon=opts.weapon,
                  trace=opts.trace)
    root = Path(tempfile.mkdtemp(prefix="wicker-combat-probe-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(opts.port or free_port()))
    log = root / "server.log"
    jobs = len(opts.cases) * sum(len(opts.delays) if m in ("react", "space", "side") else 1 for m in opts.modes)
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180)
        command(server, "PROBE_CONFIG=" + lua_value(config))
        send(server, (PROJECT / "playtest/fixtures/combat_probe.lua").read_text())
        wait_for(server, log, r"\[Probe\] DONE", 60 + jobs * (opts.limit + 10))
    out = root / "summary.txt"
    lines = [l.split("[Probe] ", 1)[1] for l in log.read_text(errors="replace").splitlines()
             if "[Probe] SUMMARY" in l or (opts.trace and "[Probe]" in l)]
    out.write_text("\n".join(lines) + "\n")
    for line in lines:
        print(line)
    print(out)


if __name__ == "__main__":
    main()
