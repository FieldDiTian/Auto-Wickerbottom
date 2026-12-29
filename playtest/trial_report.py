"""Summarize a training trial: survival, deaths, damage, chores and Guide orders.

    python3 playtest/trial_report.py training/runs/<run>            # every world
    python3 playtest/trial_report.py training/runs/<run> --json     # machine readable

Reads each world's Master.log, Caves.log and samples.jsonl. It reports what the
logs prove; a world that stopped early says so instead of guessing.
"""
import argparse
import collections
import json
import re

import survival_daily
import task_conflicts
from pathlib import Path

STAMP = r"^\[(\d+):(\d+):(\d+)\]: "
TASK = re.compile(STAMP + r"\[Wickerbot\] TASK (\S+) (\S+) cause=(.*?) confirmed=(\d+) action=(\S+) run=(\d+)(?: target=(\S+))?(?: day=(\d+))?")
INCIDENT = re.compile(STAMP + r"\[Wickerbot\] INCIDENT (\S+) (.*)$")
TRAINING = re.compile(STAMP + r"\[Training\] (DEATH|DAMAGE|ORDER|ISSUE|CAMP|DAY)\s*(.*)$")
ERROR = re.compile(STAMP + r"(?:.*LUA ERROR|\[string .+\]:\d+:)")
SAFETY = re.compile(STAMP + r"\[Wickerbot\] SAFETY (.*)$")


def seconds(m):
    return int(m.group(1)) * 3600 + int(m.group(2)) * 60 + int(m.group(3))


def task_event(task, event, reason):
    """The Guide queue also closes cancelled assignments with 'completed'."""
    if task == "player_order" and event == "completed" and reason.strip().lower() in (
            "已取消 / cancelled", "已取消", "cancelled", "canceled"):
        return "cancelled"
    return event


def tail_json(text):
    text = text.strip()
    start = text.find("{")
    if start < 0:
        return None
    try:
        return json.loads(text[start:])
    except ValueError:
        return None


def shard_log(path):
    events = []
    if not path.is_file():
        return events
    with path.open(errors="replace") as stream:
        for line in stream:
            line = line.rstrip("\n").rstrip("\t")
            for kind, pattern in (("task", TASK), ("incident", INCIDENT), ("training", TRAINING), ("safety", SAFETY), ("error", ERROR)):
                m = pattern.match(line)
                if m:
                    events.append((kind, m, line))
                    break
    return events


def world(root, daily=False):
    report = {"world": root.name}
    samples = []
    path = root / "samples.jsonl"
    if path.is_file():
        for raw in path.read_text(errors="replace").splitlines():
            try:
                samples.append(json.loads(raw))
            except ValueError:
                pass
    if daily:
        report["daily"] = survival_daily.daily(root, samples)
    alive = [s for s in samples if s.get("resident") and not s.get("ghost") and s.get("hp", 0) > 0]
    first = next((s for s in samples if s.get("resident")), None)
    report["start_day"] = first and first["day"]
    report["season"] = first and first.get("season")
    if alive:
        last = alive[-1]
        span = last["sim"] - next(s for s in samples if s.get("resident") and s["shard"] == last["shard"])["sim"]
        report["elapsed_days"] = span / last["daySeconds"]
        report["survived_days"] = round(report["elapsed_days"], 2)
        report["last_alive"] = {k: last.get(k) for k in ("day", "phase", "hp", "hunger", "sanity", "temperature", "task", "shard")}
    ghost = next((s for s in samples if s.get("ghost")), None)
    report["ended_as_ghost"] = ghost is not None

    tasks = collections.Counter()
    failures = collections.Counter()
    selected_at = {}
    durations = collections.defaultdict(list)
    deaths, damage, orders, issues, incidents, errors, safety = [], collections.Counter(), [], [], [], [], []
    native_deaths = []
    for shard in ("Master", "Caves"):
        reported = collections.Counter()
        for kind, m, line in shard_log(root / f"{shard}.log"):
            if kind == "task":
                task, event, cause, run = m.group(4, 5, 6, 9)
                event = task_event(task, event, cause)
                tasks[(task, event)] += 1
                key = (shard, task, run)
                if event == "selected":
                    selected_at[key] = seconds(m)
                elif event in ("completed", "failed", "retired", "cancelled") and key in selected_at:
                    durations[(task, event)].append(seconds(m) - selected_at.pop(key))
                if event == "failed":
                    failures[(task, re.sub(r"\d+(\.\d+)?", "N", cause)[:90])] += 1
            elif kind == "incident":
                incidents.append(line.split("INCIDENT ", 1)[1][:200])
                if m.group(4) == "death" and "entity=wickerbottom" in m.group(5):
                    fields = dict(re.findall(r"(\w+)=(\S+)", m.group(5)))
                    native_deaths.append({k: fields.get(k) for k in ("cause", "source", "stimulus", "day", "phase", "task", "action", "at")})
            elif kind == "safety":
                safety.append(m.group(4)[:160])
            elif kind == "error":
                errors.append(line[:300])
            else:
                what, rest = m.group(4), m.group(5)
                data = tail_json(rest)
                if what == "DEATH":
                    # Morning DAMAGE is already included in this life's DEATH.
                    damage.update(collections.Counter((data or {}).get("losses") or {}) - reported)
                    reported.clear()
                    deaths.append(dict(data or {}, shard=shard, day=re.search(r"day=(\d+)", rest).group(1)))
                elif what == "DAMAGE" and data:
                    damage.update(data)
                    reported.update(data)
                elif what == "ORDER" and data:
                    orders.append(data)
                elif what == "ISSUE" and data:
                    issues.append(data)
                elif what == "CAMP":
                    report["camp"] = rest
    selected = sum(n for (t, e), n in tasks.items() if e == "selected")
    report["conflict_review"] = task_conflicts.world(root)
    report["tasks"] = {
        "selected": selected,
        "completed": sum(n for (t, e), n in tasks.items() if e == "completed"),
        "cancelled": tasks.get(("player_order", "cancelled"), 0),
        "failed": sum(n for (t, e), n in tasks.items() if e == "failed"),
        "interrupted": sum(n for (t, e), n in tasks.items() if e == "interrupted"),
        "by_task": {t: {e: n for (tt, e), n in tasks.items() if tt == t} for t in sorted({t for t, _ in tasks})},
    }
    report["top_failures"] = [{"task": t, "cause": c, "count": n} for (t, c), n in failures.most_common(12)]
    report["median_seconds"] = {f"{t}:{e}": sorted(v)[len(v) // 2] for (t, e), v in durations.items() if v}
    report["deaths"] = deaths
    report["native_deaths"] = native_deaths
    report["damage_by_cause"] = dict(damage.most_common())
    report["incidents"] = incidents[:20]
    report["safety"] = safety[:20]
    report["errors"] = errors[:10]
    report["orders"] = {"issued": issues, "timeline": orders}
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("run", type=Path)
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--daily", action="store_true", help="SV0 six accounts per elapsed day, ? means unavailable")
    opts = parser.parse_args()
    worlds = [world(p, opts.daily) for p in sorted(opts.run.iterdir()) if (p / "samples.jsonl").is_file()]
    if opts.json:
        print(json.dumps(worlds, ensure_ascii=False, indent=2))
        return
    for w in worlds:
        t = w["tasks"]
        print(f"== {w['world']}  start day {w['start_day']} ({w['season']})  survived {w.get('survived_days')} days"
              f"  ghost={w['ended_as_ghost']}")
        print(f"   tasks: {t['selected']} selected, {t['completed']} completed, {t['cancelled']} cancelled, "
              f"{t['failed']} failed, {t['interrupted']} interrupted")
        for trace, review in w["conflict_review"].items():
            if review["unreadable"]:
                print(f"   {trace} unreadable attempts: {review['unreadable']}")
            for row in review["series"][:5]:
                print(f"   review {trace}:{row['first']}-{row['last']} {row['kind']} "
                      f"{row['task']} {row['action']} ×{row['count']} with {row['other']}")
        for d in w.get("daily", []):
            print(survival_daily.render(d))
        for d in w["deaths"]:
            print(f"   DEATH day {d.get('day')}: cause={d.get('cause')} afflicter={d.get('afflicter')} task={d.get('task')} "
                  f"order={d.get('order')} hp/hunger/sanity={d.get('hp')}/{d.get('hunger')}/{d.get('sanity')} "
                  f"temp={d.get('temperature')} wet={d.get('wetness')} phase={d.get('phase')} light={d.get('in_light')}")
        for d in w["native_deaths"]:
            print(f"   native death day {d['day']}: cause={d['cause']} source={d['source']} stimulus={d['stimulus']} "
                  f"phase={d['phase']} task={d['task']} action={d['action']}")
        if w["damage_by_cause"]:
            print("   damage:", ", ".join(f"{k} {v:.0f}" for k, v in list(w["damage_by_cause"].items())[:8]))
        for f in w["top_failures"][:6]:
            print(f"   fail x{f['count']} {f['task']}: {f['cause']}")
        for i in w["orders"]["issued"]:
            print(f"   issue {i['step']}: ok={i['ok']} {i.get('message') or ''}"[:200])
        for o in w["orders"]["timeline"]:
            print(f"   order day {o['day']} sim {o['sim']:.0f}: head={o.get('head')} move={o['move']} queued={o['queued']} last={o.get('last')}"[:220])
        for e in w["errors"]:
            print("   ERROR", e)


if __name__ == "__main__":
    main()
