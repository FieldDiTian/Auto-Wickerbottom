"""Compare lighting replays against a fixed manifest. Diagnostics only, never an SV verdict."""
import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
from statistics import mean

import light_trial


def read(root, name):
    return json.loads((root / (name + ".json")).read_text())


def cohort(root):
    cases = read(root, "cases")
    fixed = {k: c for k, c in cases.items() if c["account"] == "light"}
    if not fixed:
        raise ValueError(f"{root}: no lighting cases")
    for name, case in fixed.items():
        for shard in ("Master", "Caves"):
            snap = case["snapshots"][shard]
            if not snap["digest"] or snap["day"] != case["start"] or case["until"] <= case["start"]:
                raise ValueError(f"{name}: missing snapshot or invalid window")
    return fixed


def conditions(root):
    code = read(root, "code")
    status = read(root, "status")
    return ([code[k] for k in ("development_permissions", "approve", "solo", "existing_home")],
            [status[k] for k in ("speed", "trial", "orders", "until_death")])


def measure(path, case):
    result = light_trial.audit(path)
    # Compare game-day boundaries, not an assumed number of five-second samples.
    # A native death may be logged before another sample arrives.
    first = last = None
    previous = {}
    for row in light_trial.read_rows(path / "samples.jsonl"):
        shard = row["shard"]
        if row.get("shardDarkDamage") is None or (
                shard in previous and not 0 < row["sim"] - previous[shard] <= 5.01):
            raise ValueError(f"{path}: missing damage or discontinuous {shard} samples")
        previous[shard] = row["sim"]
        if shard == "Master":
            last = row["day"]
            if row.get("resident") and first is None:
                first = row
        if row.get("ghost") or row.get("deaths") or row.get("hp", 1) <= 0:
            break
    if (first is None or first["day"] != case["start"]
            or (not result["terminal"] and last < case["until"])):
        raise ValueError(f"{path}: wrong starting day or truncated replay")
    seconds, length = result["seconds"], first["daySeconds"]
    dark = sum(result["counted_darkness"].values())
    hp = result["dark_damage"]
    if (hp is None or not all(math.isfinite(x) and x >= 0 for x in (seconds, length, dark, hp))
            or not seconds or not length):
        raise ValueError(f"{path}: invalid duration, exposure or unknown damage")
    return dict(days=seconds / length, seconds=seconds, dark=dark, damage=hp,
                raw=sum(result["darkness"].values()), credit=result["credited_seconds"],
                terminal=result["terminal"], exposure_ok=result["exposure_ok"])


def rate(rows, key):
    return sum(r[key] for r in rows) / sum(r["days"] for r in rows)


def compare(reference, run):
    fixed = cohort(reference)
    cases, status, verdict = (read(run, x) for x in ("cases", "status", "verdict"))
    if (status["state"] not in ("finished", "finished_with_incidents")
            or status["active"] or status["errors"] or status["stopped"]
            or set(status["completed"]) != cases.keys() or verdict.keys() != cases.keys()
            or any(type(v) is not bool for v in verdict.values())):
        raise ValueError(f"{run}: incomplete replay or verdict")
    if conditions(reference) != conditions(run):
        raise ValueError(f"{run}: trial settings differ")
    groups = defaultdict(list)
    details = {}
    for name, case in fixed.items():
        other = cases.get(name)
        if not other or any(case[k] != other[k] for k in ("account", "start", "until", "snapshots", "avoid")):
            raise ValueError(f"{run}/{name}: missing or changed case")
        pair = tuple(case["snapshots"][s]["digest"] for s in ("Master", "Caves"))
        groups[pair].append(name)
        details[name] = measure(run / name, case)
    rows = details.values()
    grouped = [rate([details[k] for k in keys], "dark") for keys in groups.values()]
    return dict(run=run.name, mod=read(run, "code")["mod_tree_sha256"],
                fixed=len(fixed), sources=len(groups), duplicates=[v for v in groups.values() if len(v) > 1],
                days=sum(r["days"] for r in rows), dark_per_day=rate(rows, "dark"),
                damage_per_day=rate(rows, "damage"), source_mean=mean(grouped),
                terminal=sum(r["terminal"] for r in rows),
                worst_case=max(details, key=lambda k: details[k]["dark"]),
                bank_passed=sum(verdict.values()), bank_total=len(cases),
                other_light={k: verdict[k] for k in cases if k not in fixed and cases[k]["account"] == "light"},
                details=details)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path, help="defines the fixed lighting cases and settings")
    parser.add_argument("runs", type=Path, nargs="+", help="completed replay directories, in order")
    parser.add_argument("--json", action="store_true", help="include individual observations and aliases")
    args = parser.parse_args()
    try:
        reports = [compare(args.reference, r) for r in args.runs]
        if args.json:
            print(json.dumps(reports, indent=2, allow_nan=False))
            return
    except (OSError, ValueError, KeyError, TypeError, StopIteration, IndexError) as exc:
        parser.error(f"cannot compare replays: {exc}")
    print("run  fixed/sources  observed_days  dark_s/day  HP_loss/day  source_mean_s/day  terminal  bank  worst_total_dark_s")
    for a in reports:
        worst = a["worst_case"]
        print(f'{a["run"]}  {a["fixed"]}/{a["sources"]}  {a["days"]:.3f}  {a["dark_per_day"]:.3f}  '
              f'{a["damage_per_day"]:.3f}  {a["source_mean"]:.3f}  {a["terminal"]}  '
              f'{a["bank_passed"]}/{a["bank_total"]}  {worst}={a["details"][worst]["dark"]:.2f}')


if __name__ == "__main__":
    main()
