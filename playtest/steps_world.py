"""Mission-step fixture (E11) with the real brain on a private server.

A fresh surface world: the lunar line's find step leaves an exploration
request standing; a damaged Moon Stone is then placed within sight, she
is set down out of sight of it and given one Moon Rock. Passes when she
walks back to the remembered place, repairs the stone with the vanilla
REPAIR action as the mission_step task, and the node's own criterion
advances the line from celestial_C010 to celestial_C011.

    python3 playtest/steps_world.py --limit 240 --timescale 2

`--case craft` runs the craft-step fixture instead: a TEST step in memory
(make a Luxury Axe beside a Science Machine outside the home scene), to
check the walk up to a station and the vanilla craft.

    python3 playtest/steps_world.py --case craft --limit 240 --timescale 2
"""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import sys
import tempfile

from combat_probe_world import lua_value, send
from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for

# Log lines the game itself must have written for a pass.
REQUIRED = (
    "MISSION fact seen moonbase shard=surface",
    "HOUSEWORK REPAIR moonbase succeeded",
    "STEP celestial_C010#1 REPAIR moonbase done=true",
    "RELAY celestial celestial_C010 ",
)
CASES = {
    "repair": ("steps.lua", REQUIRED),
    "craft": ("steps_craft.lua", (
        "MISSION fact seen researchlab shard=surface",
        "STEP celestial_C003#1 craft approach: stand beside the researchlab to make goldenaxe",
        "STEP celestial_C003#1 craft craft: make goldenaxe",
    )),
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--limit", type=float, default=240, help="game seconds for the repair")
    parser.add_argument("--timescale", type=float, default=2)
    parser.add_argument("--distance", type=float, default=22, help="how far the Moon Stone is placed")
    parser.add_argument("--away", type=float, default=45,
                        help="how far from the stone she is set down before the repair (0: stay)")
    parser.add_argument("--case", choices=sorted(CASES), default="repair")
    parser.add_argument("--trace", action="store_true")
    parser.add_argument("--port", type=int)
    opts = parser.parse_args()
    config = dict(limit=opts.limit, timescale=opts.timescale, distance=opts.distance, away=opts.away)
    fixture, required = CASES[opts.case]
    if opts.case == "craft":
        config = dict(limit=opts.limit, timescale=opts.timescale)
    root = Path(tempfile.mkdtemp(prefix="wicker-steps-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(opts.port or free_port()))
    log = root / "server.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180)
        command(server, "STEPS_CONFIG=" + lua_value(config))
        send(server, (PROJECT / "playtest/fixtures" / fixture).read_text())
        wait_for(server, log, r"^\[[\d:]+\]: \[Steps\] DONE\b", 180 + (opts.limit + 120) / opts.timescale + 60)
    text = log.read_text(errors="replace")
    keep = ["[Steps]", "] STEP ", "] MISSION ", "] RELAY ", "HOUSEWORK REPAIR", "CRAFT_REQUEST", "LUA ERROR"]
    if opts.trace:
        keep += ["TASK", "DECIDE", "EXPLORE", "LONG_ROUTE"]
    lines = [l.split("]: ", 1)[-1] for l in text.splitlines()
             if "RemoteCommandInput" not in l and any(k in l for k in keep)]
    missing = [needle for needle in required if needle not in text]
    for needle in required:
        lines.append(("LOG PASS " if needle not in missing else "LOG FAIL ") + needle.strip())
    out = root / "summary.txt"
    out.write_text("\n".join(lines) + "\n")
    for line in lines:
        if opts.trace or "[Steps] t=" not in line:
            print(line)
    print(out)
    ok = "[Steps] RESULT pass" in text and not missing
    print("PASS" if ok else "FAIL")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
