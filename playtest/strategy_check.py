#!/usr/bin/env python3
"""Strategy S1: compare the daily ledger forecasts with what happened.

    python3 playtest/strategy_check.py training/runs/<run> [--lead 2]

For each world in the run, reads the "[Wickerbot] STRATEGY day N ..." lines
from Master.log and the actual events from samples.jsonl:
  food    first day her hunger reached 0
  sanity  first day sanity fell below 15% of its maximum
  cold    first day her temperature fell below 0
  heat    first day her temperature rose above 70
  fuel    first night with two samples in a row (about 10 s) in the dark (no fire, no torch):
          the ledger's "fuel" day is the first night without anything to burn
A forecast counts once it was made at least --lead days before the event.
"""
import argparse, json, os, re, sys

LINE = re.compile(r"STRATEGY day (\d+) (\w+)\((-?\d+) left\) \| buffer ([^|]+)\| forecast ([^|]+)\|(?: early ([^|]+)\|)?")
KEYS = ["food", "fuel", "sanity", "cold", "heat"]


def parse_pairs(text):
    out = {}
    for part in text.split():
        k, _, v = part.partition("=")
        out[k] = None if v in ("-", "") else int(v)
    return out


def forecasts(log):
    rows = []
    with open(log, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = LINE.search(line)
            if m:
                rows.append({"day": int(m.group(1)), "season": m.group(2),
                             "buffer": parse_pairs(m.group(4)), "forecast": parse_pairs(m.group(5)),
                             "early": parse_pairs(m.group(6)) if m.group(6) else None})
    return rows


def actual(samples):
    first = {}
    last_day = 0
    smax = None
    dark_run = 0
    with open(samples, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                s = json.loads(line)
            except ValueError:
                continue
            if not s.get("resident") or s.get("ghost"):
                continue
            day = s.get("day")
            if day is None:
                continue
            last_day = max(last_day, day)
            if s.get("prefab") == "wickerbottom":
                smax = 250
            events = {
                "food": s.get("hunger") is not None and s["hunger"] <= 0,
                "sanity": s.get("sanity") is not None and s["sanity"] < .15 * (smax or 200),
                "cold": s.get("temperature") is not None and s["temperature"] < 0,
                "heat": s.get("temperature") is not None and s["temperature"] > 70,
            }
            if s.get("phase") == "night" and s.get("in_light") is False:
                dark_run += 1
            elif s.get("phase") == "night" and s.get("in_light") is True:
                dark_run = 0
            events["fuel"] = dark_run >= 2
            for k, hit in events.items():
                if hit and k not in first:
                    first[k] = day
    return first, last_day


def check(world_dir, lead):
    log = os.path.join(world_dir, "Master.log")
    samples = os.path.join(world_dir, "samples.jsonl")
    if not (os.path.exists(log) and os.path.exists(samples)):
        return None
    rows = forecasts(log)
    first, last_day = actual(samples)
    print("== %s  forecasts=%d  observed to day %d" % (os.path.basename(world_dir), len(rows), last_day))
    print("   actual first day: " + " ".join("%s=%s" % (k, first.get(k, "-")) for k in KEYS))
    for k in KEYS:
        errors, misses, false_alarms = [], 0, 0
        # The pessimistic date is a warning: it should not come after the
        # event (late) and, when it does warn, by how many days.
        early_late, early_n, early_lead = 0, 0, []
        for r in rows:
            e = r["early"].get(k) if r.get("early") else None
            a = first.get(k)
            if e is not None and a is not None and a - r["day"] >= lead:
                early_n += 1
                if e > a:
                    early_late += 1
                else:
                    early_lead.append(a - e)
            p = r["forecast"].get(k)
            a = first.get(k)
            if a is not None and a - r["day"] >= lead:
                if p is None:
                    misses += 1
                else:
                    errors.append(p - a)
            elif a is None and p is not None and p <= last_day:
                false_alarms += 1
        if errors or misses or false_alarms:
            mae = sum(abs(e) for e in errors) / len(errors) if errors else None
            within = sum(1 for e in errors if abs(e) <= 2)
            print("   %-6s n=%d  mean|err|=%s  within±2=%d  bias=%s  missed=%d  false_alarm=%d" % (
                k, len(errors), "%.1f" % mae if mae is not None else "-", within,
                "%+.1f" % (sum(errors) / len(errors)) if errors else "-", misses, false_alarms))
            if early_n:
                print("          early n=%d  late=%d  mean warning=%.1f days" % (
                    early_n, early_late, sum(early_lead) / len(early_lead) if early_lead else 0))
    for r in rows[:3] + rows[-3:] if len(rows) > 6 else rows:
        print("   day %d %s  forecast %s" % (r["day"], r["season"],
              " ".join("%s=%s" % (k, r["forecast"].get(k) or "-") for k in KEYS)))
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("run")
    ap.add_argument("--lead", type=int, default=2)
    a = ap.parse_args()
    found = False
    for name in sorted(os.listdir(a.run)):
        d = os.path.join(a.run, name)
        if os.path.isdir(d) and check(d, a.lead):
            found = True
    if not found:
        sys.exit("no world with Master.log and samples.jsonl under " + a.run)


if __name__ == "__main__":
    main()
