"""Check actual equipment, movement and meals in a Moon Device combat trace."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re


def inspect(lines):
    """Pair samples in event order. Several attacks may share the same frame."""
    counts = Counter()
    hits = Counter()
    hats = Counter()
    cake_actions = Counter()
    first_empty = None
    first_refused = None
    last_heat = None
    wear = motion = None
    for line in lines:
        if "RemoteCommandInput" in line:
            continue
        if "[Wickerbot] TASK " in line and " target=shroomcake " in line:
            if "cause=native action completed " in line:
                cake_actions[line.partition(" action=")[2].split()[0]] += 1
            elif "cause=expected change missing " in line and " action=DUEL_AWAKE " in line:
                counts["awake_unconfirmed"] += 1
        if "[Champion] " not in line:
            continue
        parts = line.partition("[Champion] ")[2].split()
        if parts[:2] == ["MOON", "slip"]:
            counts["slips"] += 1
        elif parts[:2] == ["MOON", "wear"] and len(parts) == 7:
            wear, motion = parts[2:], None
        elif parts[:2] == ["MOON", "motion"] and len(parts) == 8:
            motion = parts[2:]
        elif parts[:2] == ["MOON", "heat"] and len(parts) in (11, 12):
            elapsed, body, ambient, glands, remaining, edible, nettles, gland_buff, nettle_buff = parts[2:11]
            counts["heat_samples"] += 1
            last_heat = dict(elapsed=float(elapsed), body=float(body), ambient=float(ambient),
                             glands=int(float(glands)), nettles=int(float(nettles)),
                             freshness=float(remaining) if float(glands)>0 else None,
                             gland_type_allowed=edible=="true",
                             prefers_gland=(parts[11]=="true" if len(parts)==12 and float(glands)>0 else None),
                             gland_buff=gland_buff=="true",
                             nettle_buff=nettle_buff=="true")
            if last_heat["prefers_gland"] is False:
                first_refused = first_refused or last_heat
            if last_heat["body"] <= 0:
                counts["freezing_samples"] += 1
        elif parts[:2] == ["MOON", "meal"] and len(parts) == 9:
            food, elapsed, speed, groggy, immune, warm, temperature = parts[2:]
            counts[food + "_sampled"] += 1
            if food == "shroomcake" and immune == "true" and groggy == "false":
                counts["awake_and_immune"] += 1
            if food == "mitegland" and warm == "true":
                counts["warm_buff"] += 1
            if food == "firenettles_dried" and warm == "true":
                counts["nettle_buff"] += 1
        elif parts[:1] == ["HIT"] and len(parts) >= 4:
            counts["attacked"] += 1
            elapsed = parts[1].removeprefix("t=")
            if wear and wear[0] == elapsed:
                counts["wear_samples"] += 1
                hats[wear[1].partition("=")[0]] += 1
                if wear[2] == "empty":
                    counts["empty_body_after_hit"] += 1
                    first_empty = first_empty or elapsed
            if motion and motion[0] == elapsed:
                counts["motion_samples"] += 1
                slow = motion[2] == "true"
                counts["groggy_after_hit"] += int(slow)
                if parts[2] == "alterguardian_phase3" and parts[3] in ("atk_beam", "atk_sweep"):
                    hits["laser_contacts"] += 1
                    hits["groggy_after_laser"] += int(slow)
            wear = motion = None
    return dict(counts=counts, lasers=hits, head_after_hit=hats, first_empty_body=first_empty,
                confirmed_cake_actions=cake_actions, first_inedible_gland=first_refused, last_heat=last_heat)


def trials(path, selected):
    tag = None
    block = []
    with path.open(errors="replace") as stream:
        for line in stream:
            if line.startswith("## "):
                if tag:
                    yield tag, inspect(block)
                match = re.fullmatch(r"## device_(\d+)_1", line.strip())
                tag = int(match[1]) if match and (not selected or int(match[1]) in selected) else 0
                block = []
            elif tag is None or tag:
                if ("[Champion] " in line or " target=shroomcake " in line) and "RemoteCommandInput" not in line:
                    block.append(line)
    if tag or tag is None and not selected:
        yield tag, inspect(block)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="single device server.log or archived trials.txt")
    parser.add_argument("trial", type=int, nargs="*", help="device trial numbers in the archive")
    args = parser.parse_args()
    found = set()
    for number, details in trials(args.log, args.trial):
        found.add(number)
        print(json.dumps(dict(trial=number, **details), sort_keys=True))
    missing = set(args.trial) - found
    if missing:
        parser.error(f"no device records for {sorted(missing)}")
