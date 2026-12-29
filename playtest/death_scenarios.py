"""Replay pinned dawns or exact original home handovers on private copies.

python3 playtest/death_scenarios.py [case] [--check] [--snapshots-only] [--parallel N]
A pass requires surviving through the original death day's end. Lighting permits
gaps up to five seconds with no damage. Brief insanity requires recovery. A replay is not a natural survival trial.
"""
import argparse
import hashlib
import json
import re
import sys
import tempfile
from pathlib import Path
from types import SimpleNamespace

import train
import survival_daily
import trial_report

BANK = train.ASSETS / "deaths.json"


def handover_matches(base, code, generation, pinned):
    # Some imported worlds began at dusk. Never accept a later checkpoint
    # merely because it has the right day number or an incidental phase.
    replay = dict(existing_home=code.get("existing_home"), generation=generation)
    if not pinned or not train.original_handover(base, replay):
        return False
    train.check_baseline(base)
    for shard in train.SHARDS:
        session = train.WORLDS[base]["shards"][shard]["session"]
        path = train.DATA / "worlds" / base / shard / "save/session" / session / generation
        if hashlib.sha256(path.read_bytes() + path.with_suffix(".meta").read_bytes()).hexdigest() != pinned.get(shard):
            return False
    return True


def evidence_root(root, metadata):
    # A retained save may contain just the cluster and the original source
    # record. Keep its exact generation, but read the event from its own run.
    if (root.parent / "code.json").exists():
        return root
    batch, replica = metadata["batch"], metadata["replica"]
    if any(not part or part in (".", "..") or Path(part).name != part for part in (batch, replica)):
        raise ValueError("Invalid original run path")
    original = train.DATA / "runs" / batch / replica
    if json.loads((original / "source.json").read_text()) != metadata:
        raise ValueError("Retained save does not match original source")
    return original


def resolve(case):
    saved = train.DATA / "runs" / case["case"]
    metadata = json.loads((saved/"source.json").read_text())
    base = metadata["world"]
    if base not in train.SETS["development"]:
        raise ValueError("Not a development world")
    source = saved / train.CLUSTER
    root = evidence_root(saved, metadata)
    if root != saved and not case.get("pinned"):
        raise ValueError("Retained saves require both shard digests")
    generation = f"{case['generation']:010}"
    code = json.loads((root.parent/"code.json").read_text())
    original = handover_matches(base, code, generation, case.get("pinned"))
    snapshots = {}
    for shard in train.SHARDS:
        save = source/shard/"save"
        session = train.WORLDS[base]["shards"][shard]["session"]
        train.validate_snapshot(save, session, generation)
        path = save/"session"/session/generation
        info = path.with_suffix(".meta").read_bytes()
        day = int(re.search(rb"cycles=(\d+)", info)[1])+1
        if day > case["day"] or (b'phase="day"' not in info and not original):
            raise ValueError(f"Wrong start for {shard}")
        snapshots[shard] = dict(day=day, digest=hashlib.sha256(path.read_bytes()+info).hexdigest())
    if case.get("pinned") and any(snapshots[s]["digest"] != case["pinned"][s] for s in train.SHARDS):
        raise ValueError("Changed historical save")
    if snapshots["Master"]["day"] != snapshots["Caves"]["day"]:
        raise ValueError("Mismatched clocks")
    shard = case.get("death_shard", "Master")
    if shard not in train.SHARDS:
        raise ValueError("Unknown death shard")
    # A home smashed or on fire fails the trial with her alive.
    if case["avoid"] == "home":
        with (root/"samples.jsonl").open() as stream:
            rows = [json.loads(line) for line in stream if '"home"' in line]
        evidence = survival_daily.home_harm(rows)
        if not any(i["day"] == case["day"] and i["cause"] == case["cause"]
                   for i in evidence["incidents"] + evidence["meteors"]):
            raise ValueError("No harm to the home")
    else:
      with (root/(shard+".log")).open(errors="replace") as stream:
        for line in stream:
            match = re.match(r"^\[[\d:]+\]: \[Training\] DEATH day=(\d+) (\{.*\})", line)
            if match:
                detail = json.loads(match[2])
                if int(match[1]) != case["day"] or detail["cause"] != case["cause"]:
                    raise ValueError("Mismatched death")
                if case["avoid"] == "dark" and (detail["in_light"] or detail["phase"] != "night"):
                    raise ValueError("No evidence of darkness")
                break
        else:
            raise ValueError("No death")
    solo = code.get("solo", False)
    portal = case.get("portal",False)
    if portal and not (solo and snapshots["Master"]["day"]==1 and base=="wild-dev"):
        raise ValueError("Portal replays require a day-zero solo development start")
    return dict(source=source, until=case["until"], generation=generation, solo=solo, base=base,
                snapshots=snapshots, portal=portal, existing_home=code.get("existing_home", False))


def linked_return(root, rows, require_light=False):
    # Local entity IDs are valid for one residency, not across portals.
    # Keep the five-second continuity check on both original shard clocks.
    if root is None:
        return False
    from light_trial import audit
    for shard in train.SHARDS:
        previous = None
        last_epoch = None
        for row in rows:
            if row["shard"] != shard:
                continue
            if previous and not 0 < row["sim"] - previous["sim"] <= 5.01:
                return False
            if row.get("resident"):
                epoch = row.get("travelEpoch")
                if epoch is None or row.get("guid") is None:
                    return False
                if last_epoch is not None and (epoch < last_epoch or
                        (epoch == last_epoch and not previous.get("resident"))):
                    return False
                last_epoch = epoch
            previous = row
    try:
        result = audit(root)
    except (KeyError, ValueError, OSError, StopIteration):
        return False
    return (bool(result["trips"]) and not result["terminal"] and not result["unmatched_transfers"]
            and (not require_light or result["exposure_ok"])
            and all(t["returned"] for t in result["trips"]))


def verdict(case, rows, report, root=None):
    living = [r for r in rows if r["shard"] == "Master" and r.get("resident")]
    if not living or report["errors"] or report["native_deaths"] or report["deaths"]:
        return False
    linked = any(r["shard"] == "Caves" and r.get("resident") for r in rows)
    light = case["avoid"] == "dark"
    sanity = case["avoid"] == "insane"
    home = case["avoid"] == "home"
    if home:
        harm = survival_daily.home_harm(rows)
        if not harm["recorded"] or not harm["passed"]:
            return False
    if sanity and survival_daily.sanity_recovery(rows)["recovered"] is not True:
        return False
    if any(r.get("ghost") or r["hp"] <= 0 or r.get("invincible") or r.get("deaths") or
           r.get("prefab") != "wickerbottom" or r.get("clients") or
           (not (sanity or light or home) and r.get("totals", {}).get(case["avoid"]) != 0)
           for r in rows if r.get("resident")):
        return False
    if living[0]["day"] != case["start"] or living[-1]["day"] < case["until"]:
        return False
    if case.get("defense"):
        if linked or not survival_daily.home_harm(rows)["passed"]:
            return False
        for row in living:
            settlement = row.get("home", {})
            losses = settlement.get("events") or []
            if (not settlement.get("settled") or settlement.get("losses") != len(losses)
                    or any(not survival_daily.meteor_damage(e) for e in losses)):
                return False
        d = living[-1].get("defense") or {}
        stamps = [d.get(k) for k in ("targeted", "atPost", "killed")]
        if any(not isinstance(t, (int, float)) for t in stamps) or not (stamps[0] <= stamps[1] <= stamps[2]):
            return False
    if linked:
        return linked_return(root, rows, light)
    if light:
        from light_trial import FPS, dark_bound, within_limit
        for shard in train.SHARDS:
            series = [r for r in rows if r["shard"] == shard]
            if not within_limit(dark_bound(series)[0]):
                return False
        if any(r.get("shardDarkDamage") != 0 for r in rows):
            return False
        if any(r.get("totals", {}).get("dark") is None or
               r["totals"]["dark"] > round(r["shardDark"] * FPS) for r in living):
            return False
        if root:
            from light_trial import DARK_DAMAGE, TRANSFER
            for shard in train.SHARDS:
                with (root/(shard+".log")).open(errors="replace") as stream:
                    if any(DARK_DAMAGE.match(line) or TRANSFER.match(line) for line in stream):
                        return False
    return all(0 < b["sim"]-a["sim"] <= 5.01 and a.get("guid")==b.get("guid")
               for a,b in zip(living, living[1:]))


def selected(bank, name, snapshots_only):
    cases = {name: bank[name]} if name else bank
    return {k: c for k,c in cases.items()
            if not (snapshots_only and c.get("portal"))
            and Path(c.get("case","")).name not in train.SETS["retired"]}


def check_sources(bank):
    """Diagnose every unavailable source without admitting a partial replay."""
    failures = 0
    for name, case in bank.items():
        try:
            source = resolve(case)
        except (OSError, ValueError, KeyError, RuntimeError) as exc:
            failures += 1
            print(f"{name} ({case.get('case')}): {exc}", file=sys.stderr, flush=True)
            continue
        print(name, source["snapshots"]["Master"]["day"], "through", case["until"], case["avoid"], flush=True)
    print(f"Sources verified {len(bank)-failures}/{len(bank)}", file=sys.stderr)
    return int(failures != 0)


def main():
    bank = json.loads(BANK.read_text())
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", nargs="?", choices=tuple(bank))
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--snapshots-only", action="store_true", help="Exclude day-one portal starts")
    parser.add_argument("--parallel", type=int, choices=range(1,10), default=9)
    parser.add_argument("--parallel-loads", type=int, choices=(1, 2), default=1,
                        help="Pairs loading saves at once within --parallel. Two needs extra RAM.")
    args = parser.parse_args()
    bank = selected(bank, args.case, args.snapshots_only)
    if not bank:
        parser.error("No eligible saved snapshots (retired or excluded start)")
    if args.check:
        return check_sources(bank)
    sources = {name: resolve(case) for name, case in bank.items()}
    for name, case in bank.items():
        r = sources[name]
        case.update(start=r["snapshots"]["Master"]["day"], snapshots=r["snapshots"])
        print(name, case["start"], "through", case["until"], case["avoid"], flush=True)
    opts = SimpleNamespace(trial=True, fresh=False, replays=sources, until_death=True, solo=False,
        instances={name: (r["base"], None) for name,r in sources.items()}, repeat=None,
        parallel=min(args.parallel,len(bank)), parallel_loads=args.parallel_loads,
        speed=16, keep_world=False, orders=False, approve=False, minutes=None,
        days=max(c["until"]-c["start"] for c in bank.values())+.03)
    run = Path(tempfile.mkdtemp(dir=train.DATA/"runs", prefix="sv0-replay-"))
    print(run, flush=True)
    train.write_json(run/"cases.json", bank)
    train.worker(run, list(bank), opts)
    status = json.loads((run/"status.json").read_text())
    passed = {}
    for name, case in bank.items():
        root = run/name
        passed[name] = False
        if name in status["completed"]:
            with (root/"samples.jsonl").open() as stream:
                rows = [json.loads(line) for line in stream]
            passed[name] = verdict(case, rows, trial_report.world(root), root)
    train.write_json(run/"verdict.json", passed)
    print(passed, status["errors"])
    return 0 if all(passed.values()) else 1


if __name__ == "__main__":
    raise SystemExit(main())
