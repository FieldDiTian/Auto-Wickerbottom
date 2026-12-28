"""Measure parallel DST trials using host timestamps, native deaths and action receipts."""
from collections import Counter
import json
import re
from trial_lines import log_lines

from trial_report import task_event

SHARDS = ("Master", "Caves")
TASK = re.compile(r"^\[[\d:]+\]: \[Wickerbot\] TASK (\S+) (\S+) cause=(.*?) confirmed=")
DEATH = re.compile(r"^\[[\d:]+\]: \[Wickerbot\] INCIDENT death .*?cause=(\S+) source=\S+ stimulus=(\S+) day=(\d+)")
RESET = re.compile(r"^\[[\d:]+\]: running worldgen_main\.lua")
STEP = re.compile(r" action=(\S+) run=(\d+)")
STEP_LOCATION = re.compile(r" target=(\S+) day=(\d+)")
DAY = re.compile(r"^\[[\d:]+\]: \[Training\] DAY (\d+)")
SAMPLE_PREFIX = "]: [Training] SAMPLE "


def household_step(task, action, target=None):
    """Count completed work with a household outcome, including single-item deposits."""
    if task in ("farm", "tend", "harvest") and action in {
            "TILL_SLOT", "PLANTSOIL", "INTERACT_WITH", "WATER_TILE", "FERTILIZE_TILE",
            "HARVEST_FIELD_CROP", "PICK", "HARVEST"}:
        return "field"
    # team_meal is the name older logs used before collect_dishes.
    if task in ("collect_dishes", "team_meal") and action == "HARVEST":
        return "shared_meal"
    if task == "store" and action.startswith("STORE_") or task == "food_storage" and action.startswith("PRESERVE_PUT_"):
        return "stocking"
    if task == "resources" and action in {"FERTILIZE", "COLLECT_DRIED", "DRY"}:
        return "resource_care"
    if task == "flingomatic" and action == "ADDFUEL":
        return "fire_protection"
    if task == "prepare_survival" and action in {"ADDFUEL","BUILD"} and target in {"firepit","coldfirepit"}:
        return "shared_hearth"
    if task == "bird_trade" and action.startswith("GIVE_"):
        return "bird_care"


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
    chores = {}
    first_death_limit = None
    for shard in SHARDS:
        log = root / f"{shard}.log"
        if not log.is_file():
            continue
        last_step, count = None, 0
        day, living, first_death, last_alive_time = None, False, False, None
        with log.open("rb") as source:
            for line in log_lines(source):
                if SAMPLE_PREFIX in line and "RemoteCommandInput:" not in line and line.endswith("\n"):
                    state = json.loads(line.split(SAMPLE_PREFIX, 1)[1])
                    day = state["day"]
                    living = state.get("resident") and not state.get("ghost") and state.get("hp", 1) > 0
                    if state.get("resident") and (not living or state.get("deaths", 0)):
                        first_death = True
                    if living:
                        terminal_death[shard] = False
                        if not first_death:
                            last_alive_time = calendar(state)
                marker = DAY.match(line)
                if marker:
                    day = int(marker[1])
                match = DEATH.match(line)
                if match:
                    cause, stimulus, death_day = match.groups()
                    deaths.append(dict(shard=shard, day=int(death_day), cause=cause, stimulus=stimulus))
                    limit = last_alive_time if last_alive_time is not None else int(death_day)-1
                    first_death_limit = limit if first_death_limit is None else min(first_death_limit,limit)
                    terminal_death[shard] = True
                    first_death = True
                if RESET.match(line):
                    resets.add(shard)
                match = TASK.match(line)
                if not match:
                    continue
                task, event, reason = match.groups()
                event = task_event(task, event, reason)
                tasks[event] += 1
                if task == "survive_ghost" and event == "waiting":
                    recovery_wait.add(reason)
                step = STEP.search(line) if event == "step" else None
                if step:
                    location = STEP_LOCATION.search(line)
                    receipt_day = int(location[2]) if location else day
                    chore = household_step(task, step[1], location[1] if location else None)
                    if chore and living and not first_death:
                        chores.setdefault(receipt_day, Counter())[chore] += 1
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
            if row["ghost"] or row.get("hp", 1) <= 0 or row.get("deaths", 0) or (
                    first_death_limit is not None and calendar(row)>first_death_limit):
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
    if first_living:
        start, finish = first_living["day"], last_living["day"]
        # Start and end dates are only partially observed. Preserve their
        # receipts but assess the daily cadence on whole calendar days.
        full_days = range(start+1, finish)
        missed = [d for d in full_days if not chores.get(d)]
        result["household"] = dict(full_days=len(full_days), full_days_with_work=len(full_days)-len(missed),
                                   days_without_confirmed_work=missed,
                                   by_day={d: dict(c) for d,c in sorted(chores.items()) if start <= d <= finish})
    if target_days:
        if first_life_ended or deaths or resets:
            verdict = "failed"
        elif result["snapshots_verified"] and result["last_resident"] == "alive" and first_life_days >= target_days:
            verdict = "passed"
        else:
            verdict = "incomplete"
        result["continuous_survival"] = dict(target_days=target_days, verdict=verdict)
        household = result.get("household")
        if verdict == "passed" and household and household["full_days"] and not household["days_without_confirmed_work"]:
            combined = "passed"
        elif verdict == "failed" or household and household["days_without_confirmed_work"]:
            combined = "failed"
        else:
            combined = "incomplete"
        result["survival_with_daily_housework"] = dict(target_days=target_days, verdict=combined)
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
