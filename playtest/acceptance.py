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


def verdict(run, days):
    code = json.loads((run / "code.json").read_text())
    frozen = mod_tree_hash(run / "mod") == code["mod_tree_sha256"]
    rows = []
    for name in code["acceptance"]:
        w = trial_report.world(run / name)
        died = bool(w["deaths"] or w["native_deaths"] or w["ended_as_ghost"])
        survived = w.get("survived_days") or 0
        rows.append(dict(world=name, start_day=w["start_day"], survived_days=survived, died=died,
                         cause=(w["native_deaths"] or w["deaths"] or [{}])[0].get("cause"),
                         errors=len(w["errors"]), passed=frozen and not died and survived >= days))
    return dict(mod_tree_sha256=code["mod_tree_sha256"], frozen=frozen, days=days, worlds=rows,
                passed=bool(rows) and all(r["passed"] for r in rows))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run", type=Path)
    p.add_argument("--days", type=float, default=100)
    p.add_argument("--json", action="store_true")
    o = p.parse_args()
    v = verdict(o.run, o.days)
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
