"""Measure parallel DST trials using host timestamps, native deaths and action receipts."""
from collections import Counter
import json
import re

SHARDS = ("Master", "Caves")
TASK = re.compile(r"^\[[\d:]+\]: \[Wickerbot\] TASK (\S+) (\S+) cause=(.*?) confirmed=")
DEATH = re.compile(r"^\[[\d:]+\]: \[Wickerbot\] INCIDENT death .*?cause=(\S+) source=\S+ stimulus=(\S+) day=(\d+)")
RESET = re.compile(r"^\[[\d:]+\]: running worldgen_main\.lua")
STEP = re.compile(r" action=(\S+) run=(\d+)")


def samples(root):
    path = root / "samples.jsonl"
    if path.is_file():
        with path.open("rb") as stream:
            for line in stream:
                # An active worker may still be writing the final line.
                if line.endswith(b"\n"):
                    row = json.loads(line)
                    if "sim" in row and "observed_unix" in row:
                        yield row


def stamp(row):
    return row.get("observed_monotonic", row["observed_unix"])


def speed(first, last):
    wall = stamp(last) - stamp(first)
    if wall > 0:
        return round((last["sim"] - first["sim"]) / wall, 2)


def calendar(row):
    return row["day"] - 1 + row["dayFraction"]


def world_report(root, target_days=None):
    deaths, tasks, resets, recovery_wait = [], Counter(), set(), set()
    longest = {}
    terminal_death = {}
    for shard in SHARDS:
        log = root / f"{shard}.log"
        if not log.is_file():
            continue
        last_step, count = None, 0
        with log.open(errors="replace") as source:
            for line in source:
                match = DEATH.match(line)
                if match:
                    cause, stimulus, day = match.groups()
                    deaths.append(dict(shard=shard, day=int(day), cause=cause, stimulus=stimulus))
                    terminal_death[shard] = True
                # Shutdown also writes observations after the host stops polling.
                # A later native living observation can confirm a recovery.
                if terminal_death.get(shard) and "]: [Training] SAMPLE {" in line:
                    state = json.loads(line.split("[Training] SAMPLE ", 1)[1])
                    if state.get("resident") and not state.get("ghost") and state.get("hp", 1) > 0:
                        terminal_death[shard] = False
                if RESET.match(line):
                    resets.add(shard)
                match = TASK.match(line)
                if not match:
                    continue
                task, event, reason = match.groups()
                tasks[event] += 1
                if task == "survive_ghost" and event == "waiting":
                    recovery_wait.add(reason)
                step = STEP.search(line) if event == "step" else None
                if step:
                    identity = (task, step[1], step[2])
                    count = count + 1 if identity == last_step else 1
                    last_step = identity
                    if count > longest.get("receipts", 0):
                        longest = dict(task=task, action=step[1], run=int(step[2]), receipts=count, shard=shard)

    first, last = {}, {}
    ghost = resident = clients = first_living = last_living = None
    first_life_ended = False
    recovered = False
    for row in samples(root):
        shard = row["shard"]
        first.setdefault(shard, row)
        last[shard] = row
        clients = max(clients or 0, row["clients"])
        if row["resident"]:
            resident = row
            if row["ghost"] or row.get("hp", 1) <= 0 or row.get("deaths", 0):
                first_life_ended = True
            if not first_life_ended:
                first_living = first_living or row
                last_living = row
            if row["ghost"] and ghost is None:
                ghost = row
            if not row["ghost"] and ghost is not None and stamp(row) > stamp(ghost):
                recovered = True
    shards, windows = {}, {}
    for shard, begin in first.items():
        end = last[shard]
        shards[shard] = dict(effective_speed=speed(begin,end),
                             simulated_days=round((end["sim"]-begin["sim"])/begin["daySeconds"], 3))
        windows[shard] = (stamp(begin), stamp(end))

    result = dict(shards=shards, deaths=deaths, world_reset=sorted(resets), sampled_clients_max=clients,
                  last_resident=("ghost" if resident["ghost"] else "alive") if resident else "unknown",
                  tasks=dict(tasks), longest_same_step=longest, recovery_wait=sorted(recovery_wait),
                  snapshots_verified=(root / "result.json").is_file())
    if resident and (resident.get("hp", 1) <= 0 or terminal_death.get(resident["shard"])) and not resident["ghost"]:
        result["last_resident"] = "dead"
    first_life_days = max(0, calendar(last_living) - calendar(first_living)) if first_living else 0
    result["observed_first_life_days"] = round(first_life_days, 3)
    if target_days:
        if first_life_ended or deaths or resets:
            verdict = "failed"
        elif result["snapshots_verified"] and result["last_resident"] == "alive" and first_life_days >= target_days:
            verdict = "passed"
        else:
            verdict = "incomplete"
        result["continuous_survival"] = dict(target_days=target_days, verdict=verdict)
    if "Master" in first:
        begin, end = first["Master"], last["Master"]
        result.update(start_day=begin["day"], last_day=end["day"], calendar_days=round(calendar(end)-calendar(begin), 3))
        if ghost:
            result.update(days_to_first_ghost_sample=round(calendar(ghost)-calendar(begin),3),
                          living_sample_after_first_ghost=recovered)
    return result, windows


def summarize(run):
    # Two streaming passes keep memory bounded during overnight runs. Never
    # add the cave rate to the surface rate of the same world.
    report, windows = {}, []
    status_path = run / "status.json"
    target = json.loads(status_path.read_text()).get("days") if status_path.is_file() else None
    for root in sorted(run.iterdir()):
        if (root / "Master.log").is_file():
            report[root.name], times = world_report(root, target)
            windows.extend(times.values())
    result = dict(worlds=report)
    if not report or len(windows) != len(report) * len(SHARDS):
        return result
    start = max(lo for lo, _ in windows)
    end = min(hi for _, hi in windows)
    if end > start:
        rates = {}
        for name in report:
            first = last = None
            for row in samples(run / name):
                if row["shard"] == "Master" and start <= stamp(row) <= end:
                    if first is None:
                        first = row
                    last = row
            rates[name] = speed(first,last) if first else None
        result["concurrent"] = dict(seconds=round(end-start,2), surface_speed=rates,
            combined_world_speed=round(sum(rates.values()),2) if all(v is not None for v in rates.values()) else None)
    return result
