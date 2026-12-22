"""E05 acceptance verdict for a training run on the acceptance world set.

    python3 playtest/acceptance.py training/runs/<run> [--days 100]

Passes a world when she survived the required days without dying, and the
run's frozen mod copy still hashes to the digest recorded when its servers
started (playtest/train.py code.json). Prints one line per world and the
digest, so the plan can cite which code passed.
"""
import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import trial_report  # noqa: E402
from train import SETS, mod_tree_hash  # noqa: E402


def solo_evidence(root, days):
    """Use the shared world calendar across migrations and the surface clock for duration."""
    try:
        return _continuous_life(root, days)
    except (KeyError, TypeError, ValueError, OSError):
        return False


def _continuous_life(root, days):
    first = last = surface_end = previous = None
    with (root / "samples.jsonl").open() as samples:
        for line in samples:
            row = json.loads(line)
            if row.get("clients") != 0 or row.get("deaths") != 0 or row.get("daySeconds") != 480:
                return False
            if row["shard"] not in ("Master", "Caves") or type(row["resident"]) is not bool:
                return False
            if row["shard"] == "Master":
                if surface_end is not None and not 0 < row["sim"] - surface_end <= 6:
                    return False
                surface_end = row["sim"]
            if not row["resident"]:
                continue
            if (row.get("player") is not True or row.get("solo") is not True or row.get("invincible") is not False
                    or row.get("directed") is not False or row.get("prefab") != "wickerbottom"
                    or row.get("ghost") is not False or row.get("hp", 0) <= 0):
                return False
            if (not row["guid"] or not 0 <= row["dayFraction"] < 1
                    or row["day"] != row["cycle"] + 1):
                return False
            if first is None:
                if row.get("cycle") != 0 or row["shard"] != "Master":
                    return False
                first = row
            if previous:
                # Sim clocks are per-shard. Compare player observations on
                # the calendar, allowing one handoff interval at a migration.
                same = previous["shard"] == row["shard"]
                gap = 480 * ((row["cycle"] - previous["cycle"]) +
                             (row["dayFraction"] - previous["dayFraction"]))
                if not 0 < gap <= (6 if same else 12):
                    return False
                if same and previous["guid"] != row["guid"]:
                    return False
            previous = last = row
    return bool(first and last and surface_end - first["sim"] >= 480 * days
                and last["cycle"] + last["dayFraction"] - first["dayFraction"] >= days)


def verdict(run, days):
    code = json.loads((run / "code.json").read_text())
    frozen = mod_tree_hash(run / "mod") == code["mod_tree_sha256"]
    rows = []
    strict = bool(set(code["acceptance"]) & set(SETS["acceptance"]))
    status = json.loads((run / "status.json").read_text()) if (run / "status.json").is_file() else {}
    clean = (code.get("solo") and code.get("approve") is False and status.get("state")=="finished"
             and not status.get("errors") and not status.get("stopped") and status.get("until_death") and not status.get("orders") and not status.get("keep_world")
             and set(code["acceptance"]) == set(SETS["acceptance"]) == set(status.get("completed", [])))
    for name in code["acceptance"]:
        w = trial_report.world(run / name)
        died = bool(w["deaths"] or w["native_deaths"] or w["ended_as_ghost"])
        survived = w.get("survived_days") or 0
        passed = frozen and not died and not w["errors"] and w.get("elapsed_days", 0) >= days
        if strict:
            source = json.loads((run / name / "source.json").read_text())
            passed = bool(frozen and clean and days >= 100 and not died and not w["errors"]
                          and source["world"] == name and not source["fault"]
                          and Path(source["source"]).resolve() == (run.parent.parent / "worlds" / name).resolve()
                          and (w.get("camp") or "").startswith("multiplayer_portal ")
                          and not w["orders"]["issued"] and solo_evidence(run / name, days))
        rows.append(dict(world=name, start_day=w["start_day"], survived_days=survived, died=died,
                         cause=(w["native_deaths"] or w["deaths"] or [{}])[0].get("cause"),
                         errors=len(w["errors"]), passed=passed))
    return dict(mod_tree_sha256=code["mod_tree_sha256"], frozen=frozen, days=days, worlds=rows,
                passed=bool(rows) and all(r["passed"] for r in rows))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run", type=Path)
    p.add_argument("--days", type=float, default=100)
    p.add_argument("--json", action="store_true")
    o = p.parse_args()
    v = verdict(o.run, o.days)
    if {row["world"] for row in v["worlds"]} != set(SETS["acceptance"]):
        p.error("Only the current complete wild acceptance set can certify solo survival")
    if o.json:
        print(json.dumps(v, ensure_ascii=False, indent=2))
        return
    print(f"mod {v['mod_tree_sha256'][:16]}  frozen={v['frozen']}  acceptance set {SETS['acceptance']}")
    for r in v["worlds"]:
        print(f"{r['world']:10} start day {r['start_day']}  survived {r['survived_days']} / {v['days']}  "
              f"{'died: ' + str(r['cause']) if r['died'] else 'alive'}  lua errors {r['errors']}  "
              f"{'PASS' if r['passed'] else 'FAIL'}")
    print("PASS" if v["passed"] else "FAIL")


if __name__ == "__main__":
    main()
