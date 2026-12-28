"""Run a fresh, offline Wilson + companion encounter for each requested boss."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
import os
from pathlib import Path
import re
import tempfile
import time

from boss_suite import CASES
from champion_world import config
from combat_probe_world import lua_value, send
from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def matrix():
    report = PROJECT / "docs/reports/companion_c3.md"
    rows = re.findall(r"^\| `(\w+)` \| (候选|通用) \|", report.read_text(), re.M)
    assert len(rows) == len(CASES) == 42 and set(dict(rows)) == set(CASES)
    return {key: "duel" if mode == "候选" else "generic" for key, mode in rows}


def run(case):
    key, mode, order, observe = case
    cfg = dict(boss=CASES[key][0], mode=mode, order=order, observe=observe, season=config(key, "baseline")["season"])
    root = Path(tempfile.mkdtemp(prefix="wicker-assist-"+key+"-"))
    print(key, root, flush=True)
    log = root / "server.log"
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    with ExitStack() as stack:
        deadline = time.monotonic() + 180
        while True:
            try:
                port = free_port(exclude={11019, 11020}, locks=stack, cache=cache)
                break
            except RuntimeError as exc:
                if "No free LAN port group" not in str(exc) or time.monotonic() >= deadline:
                    raise
                time.sleep(2)
        app = dedicated_bundle(installed_game(), root)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(port))
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180, reject="SOCKET_PORT_ALREADY_IN_USE")
        command(server, "DUEL_CONFIG=" + lua_value(cfg))
        send(server, (PROJECT / "playtest/fixtures/companion_assist.lua").read_text())
        # Game time is bounded in Lua. A heavily loaded headless shard can
        # take longer than one wall second to process a simulation second.
        wait_for(server, log, r"^\[[\d:]+\]: \[Duel\] DONE", 240,
                 reject=r"^\[[\d:]+\]: (?:\[string .*\]:\d+:|LUA ERROR)")
    text = log.read_text(errors="replace")
    line = re.search(r"^\[[\d:]+\]: (\[Duel\] TRIAL .*)", text, re.M)[1]
    step = "DUEL_STRIKE" if mode == "duel" else "HUNT_STRIKE"
    completed = re.findall(r"^\[[\d:]+\]: \[Wickerbot\] TASK .*?step cause=native action completed .*?"
                           r"action=(\w+) .*?target=(\S+)", text, re.M)
    strikes = completed.count((step, cfg["boss"]))
    dodges = sum(action == "DUEL_DODGE" for action, _ in completed)
    print(root.name, line.strip(), f"confirmed={strikes} dodges={dodges}", flush=True)
    return "result=pass " in line and strikes > 0


if __name__ == "__main__":
    modes = matrix()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cases", nargs="+", choices=list(modes))
    parser.add_argument("--workers", type=int, choices=range(1, 5), default=3)
    parser.add_argument("--order", choices=["follow", "standby"])
    parser.add_argument("--observe", type=int, choices=range(0, 21), default=0,
                        help="continue observing after the first shared hit, in game seconds")
    args = parser.parse_args()
    keys = args.cases or [k for k in modes if modes[k] == "duel"] + ["dragonfly"]
    with ThreadPoolExecutor(args.workers) as pool:
        jobs = [pool.submit(run, (k, modes[k], args.order or ("follow", "standby")[i % 2], args.observe))
                for i, k in enumerate(keys)]
        results = []
        for key, job in zip(keys, jobs):
            try:
                results.append(job.result())
            except Exception as exc:
                print(f"{key} fixture error {exc}", flush=True)
                results.append(False)
    raise SystemExit(0 if all(results) else 1)
