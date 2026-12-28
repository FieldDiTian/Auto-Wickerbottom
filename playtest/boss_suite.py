"""Plan or run one fresh offline world per supported boss and environment.

This selects the strongest existing route for each encounter. It never
substitutes a spawned opponent when a requested native scenario is invalid.
"""
import argparse
import json
import math
from pathlib import Path
import subprocess
import sys

from boss_cases import CASES, CAVES, SCENES, SPECIAL
from boss_report import summarize
from melee_audit import audit
from champion_world import code_id

RUNNER = Path(__file__).with_name("champion_world.py")
# Flags, game seconds, optional order time. Separate runs by actual loadout.
ROUTES = {
    "abomination": ("--shadow-arena", 1400, 60),
    "bat_boss": ("--bat-cave", 480, 8),
    "bat_boss_shadow": ("--bat-cave --raise-stalker", 480, 8),
    "moose": ("--field-light", 480, -1),
    "leif": ("--field-light", 520, -1),
    "leif_sparse": ("--field-light", 520, -1),
    "lordfruitfly": ("--field-light", 350, -1),
    "antlion": ("--field-light", 850, -1),
    "mutateddeerclops": ("--field-light --deer-warmth --fire-staff", 1200, -1),
    "mutatedwarg": ("--varg-blink --varg-warmth", 540, -1),
    "mutatedbearger": ("--field-light", 950, -1),
    "deerclops": ("--field-light --deer-warmth", 480, -1),
    "spiderqueen": ("--field-light", 480, -1),
    "bearger": ("--bear-cakes --field-light", 480, -1),
    "beequeen": ("--hive", 760, 30),
    "champion": ("--moon-device", 3800, 60),
    "charlie_boss": ("--shadow-chain", 3200, 60),
    "chess": ("--new-moon", 500, 30),
    "crabking": ("--reef", 580, 8),
    "daywalker": ("--prison", 680, 30),
    "daywalker2": ("--junkyard", 680, 30),
    "dragonfly": ("--lava-field", 940, 30),
    "eyeofterror": ("--terrarium --hunt-box", 800, -1),
    "fuelweaver": ("--atrium-ritual", 1600, 60),
    "klaus": ("--stash", 550, 30),
    "malbatross": ("--shoal --leak", 420, 8),
    "minotaur": ("--garden", 500, 30),
    "rocky_boss": ("--rock-herd", 600, 8),
    "rocky_boss_shadow": ("--rock-herd --raise-stalker", 600, 8),
    "sharkboi": ("--ice-hole --ice-trade", 530, 8),
    "stalker": ("--fossils", 200, 15),
    "stalker_forest": ("--fossils", 165, 15),
    "toadstool": ("--cap --cap-pack", 3600, 30),
    "toadstool_dark": ("--cap --cap-pack", 3600, 30),
    "towers": ("--vault-trial --vault-key", 1200, 8),
    "twins": ("--terrarium --hunt-box --shore --night-segs 12", 1900, -1),
    "alterguardian_phase1_lunarrift": ("--revenant-site", 1100, 8),
    "wagboss_robot": ("--wag-arena --wag-build --wag-chain", 1800, 8),
    "warg": ("--hunt --field-light", 220, -1),
    "worm_boss": ("--worm-wave", 750, 8),
    "worm_boss_shadow": ("--worm-wave", 750, 8),
}


def incompatible(key, scene):
    if key == "moose" and scene in {"summer", "winter", "autumn"}:
        return "Moose/Goose flies away outside spring"
    if scene == "dusk" and key in CAVES | {"stalker_forest", "chess"}:
        return "route requires a night start"
    if scene == "mixed" and key in {"abomination", "charlie_boss", "fuelweaver", "minotaur"}:
        return "this underground arena excludes the mixed scenario"


def route(key, scene):
    flags, limit, insert = ROUTES.get(key, ("", 3800, 60 if key in SPECIAL else -1))
    if key == "wagboss_robot":
        if scene=="mixed":
            flags += " --wag-guard scion"
    return flags, limit, insert


def command(key, scenes, speed):
    flags, limit, insert = route(key, scenes[0])
    if any(route(key, scene)[0] != flags for scene in scenes):
        raise ValueError("each invocation needs one arena loadout")
    return [sys.executable, str(RUNNER), "--boss", key, *flags.split(),
            *([] if key == "fuelweaver" else ["--recorded-kit"]),
            "--trace", "--limit", str(limit), "--insert", str(insert), "--timescale", str(speed),
            "--scene", *scenes]


def plan(keys, scenes, speed):
    for key in keys:
        supported = [scene for scene in scenes if not incompatible(key, scene)]
        configs = {}
        groups = {}
        for scene in supported:
            groups.setdefault(route(key, scene), []).append(scene)
        for group in groups.values():
            raw = subprocess.check_output(command(key, group, speed) + ["--dry-run"], text=True)
            configs.update((s["scene"], s) for s in map(json.loads, raw.splitlines()))
        for scene in scenes:
            reason = incompatible(key, scene)
            if reason:
                yield dict(boss=key, scene=scene, skip=reason)
            else:
                yield dict(boss=key, scene=scene, settings=configs[scene],
                           flags=route(key, scene)[0].split(),
                           scope="route" if key in ROUTES and key!="mutatedwarg" and (key=="warg" or "--field-light" not in ROUTES[key][0]) else "combat")


def run(cases, speed, path):
    # Abort at the first gap. Never add new attempts to an old batch.
    path.parent.mkdir(parents=True, exist_ok=True)
    path.touch(exist_ok=False)
    revision = code_id()
    seeds = set()
    build = None
    with path.open() as results:
        for case in cases:
            if "skip" in case:
                continue
            if code_id() != revision:
                raise SystemExit("sources changed between trials")
            cmd = command(case["boss"], [case["scene"]], speed)
            subprocess.run(cmd + ["--results", str(path)], check=True)
            row = json.loads(results.readline())
            seed = str(row.get("seed") or "").strip()
            build = build or row.get("build")
            if (not seed or seed in seeds or not build or row.get("build") != build
                    or row["settings"] != case["settings"] or row.get("revision") != revision
                    or row.get("changed_during_trial") is not False):
                raise SystemExit("world, build, kit or source mismatch")
            seeds.add(seed)
            audit(row)
            group = next(summarize([row]))
            if group["outcomes"] != {"win": 1}:
                raise SystemExit(f'{case["boss"]}/{case["scene"]} {group["outcomes"]}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--boss", nargs="+", choices=[*CASES, "all"], default=["all"])
    parser.add_argument("--scene", nargs="+", choices=SCENES, default=["baseline"])
    parser.add_argument("--timescale", type=float, default=1)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--results", type=Path, help="run and write a new JSONL file")
    args = parser.parse_args()
    if not math.isfinite(args.timescale) or args.timescale <= 0:
        parser.error("timescale must be positive")
    keys = CASES if "all" in args.boss else dict.fromkeys(args.boss)
    cases = list(plan(keys, list(dict.fromkeys(args.scene)), args.timescale))
    # Preserve the full packing matrix. No automatic endurance trials
    # for either cap while the objective is limited to individual moves.
    if "all" in args.boss and args.results:
        for case in cases:
            if case["boss"] in {"toadstool", "toadstool_dark"} and "skip" not in case:
                case["skip"] = "Toadstool kill trials paused, technique only"
    for case in cases:
        print(json.dumps(case), flush=True)
    if args.results:
        if not any("settings" in case for case in cases):
            parser.error("no supported cases")
        run(cases, args.timescale, args.results)


if __name__ == "__main__":
    main()
