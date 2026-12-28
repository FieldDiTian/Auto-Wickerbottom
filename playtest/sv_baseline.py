"""Run only the five SV0 development replicas, from the pinned Git tree."""
from datetime import datetime
import argparse
import json
import fcntl
import subprocess
import tempfile
from pathlib import Path
from types import SimpleNamespace

import acceptance
import train
import trial_report

REVISION = "c022a4c6c2d3e119c64b68b4229cfc41d1a5f222"


def report(run):
    """Independent checks for a completed development batch, never a certificate."""
    record = json.loads((run/"baseline.json").read_text())
    code = json.loads((run/"code.json").read_text())
    status = json.loads((run/"status.json").read_text())
    expected = sorted(train.replicas(["wild-dev"], 5, []))
    if (record["revision"] != REVISION or record["mod_tree_sha256"] != code["mod_tree_sha256"]
            or train.mod_tree_hash(run/"mod") != code["mod_tree_sha256"]
            or not code["solo"] or code["approve"] or status["errors"] or status["active"]
            or status["days"] != 10 or sorted(status["completed"]) != expected):
        raise ValueError("Incomplete baseline or mismatched build")
    worlds = {}
    for name in expected:
        path = run/name
        w = trial_report.world(path, daily=True)
        days = w["daily"][:10]
        complete = sum(d["complete"] for d in days)
        if w["errors"] or not days or (complete < 10 and not w["deaths"]):
            raise ValueError(f"Missing evidence for {name}")
        if complete == 10 and not acceptance.solo_evidence(path, 10):
            raise ValueError(f"Continuity failed for {name}")
        for d in days:
            if d["source"] != "native" or d["home"] is None or d["confirmed"] is None:
                raise ValueError(f"Missing observation in {name}")
            if d["complete"] and (d["dusk_nights"] is None or d["stock_days"] is None):
                raise ValueError(f"Missing inventory in {name}")
            if abs(d["ate"]-d["spent"]+d["hunger_start"]-d["hunger_end"]) > .001:
                raise ValueError(f"Hunger deltas do not balance in {name}")
        worlds[name] = dict(days=days, complete=complete, deaths=w["deaths"])
        last = days[-1]
        print(name, complete, "full days", len(w["deaths"]), "deaths",
              "supply", last["first10_ratio_to_date"], "reserve", last["stock_days"],
              "food gate", last["food_gate"])
    train.write_json(run/"daily.json", worlds)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, help="Check a closed batch and export daily.json")
    args = parser.parse_args()
    if args.report:
        report(args.report)
        return
    runs = train.DATA / "runs"
    train.check_baseline("wild-dev")
    with (runs/"worker.lock").open("a") as lock, tempfile.TemporaryDirectory() as stage:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        repo = train.PROJECT
        archive = Path(stage)/"checkpoint.tar"
        subprocess.run(["git", "archive", "-o", str(archive), REVISION, "autonomous_wickerbottom"],
                       cwd=repo, check=True)
        subprocess.run(["tar", "-xf", str(archive), "-C", stage], check=True)
        run = Path(tempfile.mkdtemp(dir=runs, prefix=datetime.now().strftime("sv0-%Y%m%d-%H%M%S-")))
        print(run, flush=True)
        replicas = train.replicas(["wild-dev"], 5, [])
        opts = SimpleNamespace(trial=True, fresh=True, until_death=True, solo=True, instances=replicas,
            parallel=5, speed=16, days=10, repeat=None, keep_world=False, orders=False, approve=False,
            minutes=None, frozen_mod=Path(stage)/"autonomous_wickerbottom")
        train.write_json(run/"baseline.json", dict(revision=REVISION, template="standby flingers after settlement",
            mod_tree_sha256=train.mod_tree_hash(opts.frozen_mod)))
        train.worker(run, list(replicas), opts)
        report(run)


if __name__ == "__main__":
    main()
