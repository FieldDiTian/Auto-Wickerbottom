"""Compare V13 runs using disposable mod copies. Only the copies enable perf_sampling."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GYM = ROOT.parent / "DST Gym"
MOD = ROOT / "autonomous_wickerbottom"

PROBE = """
local world=TheWorld
assert(TheNet:IsDedicatedOfflineCluster() and world._wickerPerformance)
local survivor=world.components.wicker_survivor
local function audit(phase)
    local loaded={}
    for name in pairs(package.loaded) do
        if name:match("^wicker_combat") or name:match("^wicker_boss") or name:match("^wicker_mission")
            or name:match("^robot/mission") or name=="robot/guide_index" or name=="robot/ledger" then
            table.insert(loaded,name)
        end
    end
    table.sort(loaded)
    print("[C1] "..phase.." "..table.concat(loaded,","))
end
audit("start")
world:DoTaskInTime(118,function()
    world._wickerPerformance:Flush()
    audit("end")
end)
"""


def stage(target, variant, orders, original):
    shutil.copytree(original if variant == "before" else MOD, target)
    if variant == "before":
        # Identical instrumentation on the unmodified decision logic.
        shutil.copyfile(MOD / "scripts/wicker_performance.lua", target / "scripts/wicker_performance.lua")
    with (target / "modinfo.lua").open("a") as out:
        out.write('\nfor i=1,#configuration_options do local o=configuration_options[i]\n'
                  '    if o.name=="perf_sampling" then o.default=true end\n')
        if variant == "on":
            out.write('    if o.name=="autonomous_missions" then o.default=true end\n')
        out.write("end\n")
    with (target / "modmain.lua").open("a") as out:
        out.write('\nAddSimPostInit(function() require("companion_probe") end)\n')
    probe = PROBE
    if orders:
        training = (ROOT / "playtest/training/observe.lua").read_text()
        start = training.index('    local Orders = require("wicker_player_orders")')
        end = training.index('\nend', training.index('    world:DoTaskInTime(30, start)', start))
        probe += training[start:end] + "\n"
    (target / "scripts/companion_probe.lua").write_text(probe)


def run(target, mode, seed):
    command = [sys.executable, "v13/run.py", "--fast", "--workers", "1", "--ticks", "3600",
               "--mode", mode, "--mod", str(target), "--seed", str(seed)]
    result = subprocess.run(command, cwd=GYM, text=True, stdout=subprocess.PIPE)
    if not result.stdout.strip():
        result.check_returncode()
        raise RuntimeError("V13 returned no batch directory")
    batch = Path(result.stdout.splitlines()[0])
    print(target.name, batch, flush=True)
    result.check_returncode()
    return inspect_batch(batch, target.name)


def inspect_batch(batch, variant):
    world = json.loads((batch / "summary.json").read_text())["worlds"][0]
    if not world["ok"] or world["ticks"] != 3600:
        raise RuntimeError(world)
    folder = batch / "world-1"
    log = (folder / "server_log.txt").read_text()
    rows = [json.loads(line.split("[WickerPerf] ")[1]) for line in log.splitlines() if "[WickerPerf] " in line]
    if not any(row.get("lua_heap_kib", {}).get("count") for row in rows):
        raise RuntimeError("Missing Lua heap samples in " + str(folder))
    audits, receipts, issues = {}, [], []
    for line in log.splitlines():
        if "[C1] " in line:
            phase, modules = line.split("[C1] ", 1)[1].strip().split(" ", 1)
            audits[phase] = set(modules.split(","))
            print(line)
        elif "[Training] ISSUE " in line:
            issues.append(json.loads(line.split("[Training] ISSUE ", 1)[1]))
            print(line)
        elif "[Wickerbot] " in line:
            event = line.split("[Wickerbot] ", 1)[1]
            if event.startswith(("TASK ", "HOUSEWORK ")):
                receipts.append(event)
            elif event.startswith("DECIDE "):
                # The unselected mission candidates intentionally differ.
                receipts.append(event.split(" | ", 1)[0])
    if set(audits) != {"start", "end"}:
        raise RuntimeError("Incomplete module audit in " + str(folder))
    for modules in audits.values():
        if "robot/ledger" not in modules:
            raise RuntimeError("Missing strategy ledger")
        if variant == "off" and any(m.startswith(("wicker_boss", "wicker_mission", "robot/mission",
                                                   "robot/guide_index")) for m in modules):
            raise RuntimeError("Unexpected autonomous modules: " + str(modules))
        if variant == "on" and "robot/guide_index" not in modules:
            raise RuntimeError("Mission layer did not load")
    print(json.dumps(rows, ensure_ascii=False), flush=True)
    frames = [json.loads(line) for line in (folder / "trace.jsonl").read_text().splitlines()]
    if len(frames) != 3601:
        raise RuntimeError("Incomplete trace")
    return frames, receipts, issues


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=["home", "forage"], default="home")
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--orders", action="store_true")
    parser.add_argument("--original", type=Path, help="Optional pre-change mod for behavioral comparison")
    args = parser.parse_args()
    reference = None
    with tempfile.TemporaryDirectory() as tmp:
        for variant in (["before", "off", "on"] if args.original else ["off", "on"]):
            target = Path(tmp) / variant
            stage(target, variant, args.orders, args.original)
            frames, receipts, issues = run(target, args.mode, args.seed)
            if args.orders and not issues:
                raise RuntimeError("Missing scripted Guide orders")
            if reference is None:
                reference, actions, orders = frames, receipts, issues
            elif frames != reference:
                for left, right in zip(reference, frames):
                    if left != right:
                        print("First difference", left["tick"],
                              sorted(k for k in left.keys() | right.keys() if left.get(k) != right.get(k)))
                        break
                raise RuntimeError("Different frame traces")
            else:
                if actions != receipts or orders != issues:
                    raise RuntimeError("Different task or Guide receipts")
                print("Matched", len(frames), "observations and", len(receipts), "task records", flush=True)


if __name__ == "__main__":
    main()
