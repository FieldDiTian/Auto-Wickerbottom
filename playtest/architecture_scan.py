"""Structural checks on the shipped mod. Requires the Lua 5.1 compiler (LUAC).

Counts potential module dependencies, not observed calls. The main-chunk
graph is a subset: only global require("...") with a direct string argument
compiled in the outer chunk, excluding nested function bodies and callbacks.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
from graphlib import TopologicalSorter, CycleError

MOD = Path(__file__).resolve().parents[1] / "autonomous_wickerbottom"
SCRIPTS = MOD / "scripts"
COMPAT = "components/wicker_paper_decoration"
SCENARIOS = "wicker_test_scenarios"


def reachable(edges, roots):
    todo = list(roots)
    seen = set()
    while todo:
        src = todo.pop()
        if src not in seen:
            seen.add(src)
            todo.extend(edges[src] - seen)
    return seen


def cycles(edges):
    # Each group contains exactly the nodes reachable from one another.
    back = {k: set() for k in edges}
    for src, dsts in edges.items():
        for dst in dsts:
            back[dst].add(src)
    remaining = set(edges)
    while remaining:
        key = min(remaining)
        group = reachable(edges, [key]) & reachable(back, [key])
        remaining -= group
        if len(group) > 1 or key in edges[key]:
            yield sorted(group)


def dispatch_ids(text):
    """Compare this version's named options and producer tables with runTask."""
    policy = text["wicker_decision"]
    options = set(re.findall(r'\badd\("([a-z_]+)"', policy))
    options.discard("survive_")
    for pair in re.findall(r'\badd\([^,\n]+? and "(\w+)" or "(\w+)"', policy):
        options.update(pair)
    options.update(re.findall(r'\bid="(\w+)"', text["wicker_retreat"]))
    options.update(re.findall(r'^\s*(\w+)=\{target="', text["wicker_trade"], re.M))
    options.update(re.findall(r'local ID="(\w+)"', text["wicker_trade_search"]))
    danger = text["wicker_survival"].split("local function immediateDanger(", 1)[1].split("local function portable(", 1)[0]
    emergencies = {"survive_" + value for value in re.findall(r'return "(\w+)"', danger)}
    worker = text["wicker_worker_dispatch"]
    dispatched = set(re.findall(r'^def\("(\w+)"', worker, re.M))
    # Every survive_<danger> without its own entry uses the shared emergency runner.
    if not emergencies or not re.search(r'^def\(FAMILY,\{run=emergency\}\)', worker, re.M) \
            or "Survival.Emergency(" not in worker:
        raise ValueError("review emergency dispatch")
    if options != dispatched - emergencies:
        raise ValueError("review producer/worker mismatch " + str(sorted(options ^ (dispatched - emergencies))))
    # The policy catalog names the same tasks, so a new task cannot be
    # scheduled with only half of its facts.
    catalog = set(re.findall(r'^task\("(\w+)"', text["robot/tasks"], re.M))
    if not re.search(r'^task\(FAMILY,', text["robot/tasks"], re.M):
        raise ValueError("robot/tasks lacks the survive_ family entry")
    if options != catalog - emergencies:
        raise ValueError("review policy/worker catalog mismatch " + str(sorted(options ^ (catalog - emergencies))))
    return sorted(options | emergencies)


def inspect(compiler):
    version = subprocess.check_output([compiler, "-v"], stderr=subprocess.STDOUT, text=True)
    if not version.startswith("Lua 5.1."):
        raise ValueError("This scan reads Lua 5.1 bytecode listings. Set LUAC to luac5.1.")
    files = {p.relative_to(SCRIPTS).with_suffix("").as_posix(): p for p in sorted(SCRIPTS.rglob("*.lua"))}
    files.update({p.stem: p for p in sorted(MOD.glob("*.lua"))})
    text = {k: p.read_text() for k, p in files.items()}
    edges = {k: set() for k in files}
    outer = {k: set() for k in files}
    errors = []
    for key, p in files.items():
        listing = subprocess.check_output([compiler, "-l", "-p", str(p)], text=True)
        main = listing.split("\nfunction <", 1)[0]
        # Scan the disassembly so comments and example strings cannot add imports.
        pattern = r'\bGETGLOBAL\s+\d+ -?\d+\s+; require\n[^\n]*?\bLOADK\s+\d+ -?\d+\s+; "([^"]+)"'
        for graph, region in [(edges, listing), (outer, main)]:
            for target in re.findall(pattern, region):
                if target in files:
                    graph[key].add(target)
                elif target.startswith("robot/") or target.split("/")[-1].startswith("wicker_"):
                    errors.append(f"{key} missing {target}")
        # Guard against a compiler listing format change and new dynamic imports.
        for target in re.findall(r'''\brequire\s*\(\s*["']([^"']+)["']''', text[key]):
            if target in files and target not in edges[key]:
                errors.append(f"{key} check unresolved literal import {target}")
        for expr in re.findall(r'''\brequire\((?!["'])([^)]+)\)''', text[key]):
            if (key, expr) not in {(SCENARIOS, "fixtures[r.name]"), (SCENARIOS, "fixtures[name]"),
                                   ("wicker_player_orders", "tasks[o.kind].worker")}:
                errors.append(f"{key} unclassified dynamic import {expr}")
        # Reading another mod module from the loader cache bypasses require
        # and can hide a cycle. Native container config is the only lookup.
        for lookup in re.finditer(r"\bpackage\s*\.\s*loaded\b", text[key]):
            match = re.match(r"""\s*(?:\.\s*(\w+)|\[\s*["']([^"']+)["']\s*\])""", text[key][lookup.end():])
            target = (match[1] or match[2]) if match else None
            if target in files:
                edges[key].add(target)
            if target != "containers":
                errors.append(f"{key} hidden package.loaded dependency {target or 'dynamic'}")
        # Stock component loading and PrefabFiles are not literal require calls.
        for component in re.findall(r':AddComponent\("?(wicker_\w+)"?\)', text[key]):
            edges[key].add("components/" + component)
    prefabs = re.search(r'PrefabFiles\s*=\s*{([^}]+)}', text["modmain"])[1]
    edges["modmain"].update("prefabs/" + name for name in re.findall(r'"(\w+)"', prefabs))
    # The two dynamic require tables in this version.
    orders = text["wicker_player_orders"]
    aliases = dict(re.findall(r'local (\w+)\s*=\s*"(wicker_command_\w+)"', orders))
    rows = re.findall(r'^\s*(\w+)=\{label=[^\n]+?worker="?([\w/]+)"?\}', orders, re.M)
    workers = {task: aliases.get(worker, worker) for task, worker in rows}
    if not rows or len(workers) != len(rows):
        errors.append("empty or duplicate order registry")
    for target in set(workers.values()):
        if target not in files or not re.search(r'function \w+\.Work\(', text[target]):
            errors.append(f"missing worker entry {target}")
        edges["wicker_player_orders"].add(target)
    fixtures = re.search(r'local fixtures=\{([^}]+)\}', text[SCENARIOS])[1]
    edges[SCENARIOS].update(re.findall(r'"(wicker_test_\w+)"', fixtures))
    for src, targets in edges.items():
        for name in targets - files.keys():
            errors.append(f"{src} missing {name}")
    if errors:
        raise ValueError(sorted(set(errors)))
    try:
        list(TopologicalSorter(outer).static_order())
    except CycleError as exc:
        errors.append(str(exc))
    for group in cycles(edges):
        errors.append("cycle including delayed imports: " + ", ".join(group))
    pure = {"wicker_decision", "robot/homeostasis", "robot/governor", "robot/arbitration",
            "wicker_task_state", "robot/planning", "robot/observation", "robot/task_inputs", "robot/tasks"}
    for src in pure:
        if edges[src] & {"robot/actuator", "wicker_brain", "wicker_worker_dispatch"}:
            errors.append("policy calls controller or actuator: " + src)
        if re.search(r'\b(?:BufferedAction|DoAction|SpawnPrefab|SetInvincible)\s*\(', text[src]):
            errors.append("actuation inside policy/state " + src)
    for src in ("wicker_command_chores", "wicker_pig_village", "wicker_bulb_expedition", "wicker_pasture"):
        if "wicker_trade_search" in edges[src] or "s.exchange" in text[src]:
            errors.append(f"{src} must not dispatch an unrelated trade survey")
    for src in ("wicker_brain", "robot/actuator", "robot/planning", "robot/observation"):
        if re.search(r"\.(?:blocked|paused|stuck|stalls|retries)(?:\.\w+|\[[^\]]+\])(?:\.chore)?\s*=(?!=)", text[src]):
            errors.append(f"{src} changes task state outside wicker_task_state")
    for src in ("wicker_rain", "wicker_walking_cane"):
        if re.search(r"\b(?:m|machine)\.(?:current|choice|paused)\b", text[src]):
            errors.append(f"{src} must query the task machine for tool ownership")
    if re.search(r"\b(?:order|o)\.(?:remaining|pastureDue|pastureStored)\s*=(?!=)", text["wicker_inventory"]):
        errors.append("Guide delivery accounting belongs in wicker_order_delivery")
    # Shared hunger bands live in robot/homeostasis (Homeostasis.Hunger).
    bands = re.findall(r'^\s+[A-Z]+=(\.\d+),', text["robot/homeostasis"].split("Homeostasis.Hunger={", 1)[1].split("}", 1)[0], re.M)
    band_values = {float(v) for v in bands}
    if len(band_values) < 8:
        errors.append("robot/homeostasis lost its hunger bands")
    literal = re.compile(r'hunger[\w.:()]*?(?:GetPercent\(\)|\.pct)\s*[<>]=?\s*(\.\d+)(?!\d)')
    for src, code in text.items():
        if src in ("robot/homeostasis", "wicker_test_werepig"):
            continue
        for value in literal.findall(code):
            if float(value) in band_values:
                errors.append(f"{src} compares hunger with {value}; use Homeostasis.Hunger")
    # Per-task scheduling rules live in robot/tasks. The scheduling core
    # compares task IDs only for the Guide channel, the farm save migration
    # and the resource kind it records with each native step.
    task_ids = set(re.findall(r'^(?:task|member)\("(\w+)"', text["robot/tasks"], re.M))
    # wicker_decision builds the trade options and lets the resource job
    # that watches the spot keep its turn; the brain matches the danger's
    # own survive_<danger> task.
    allowed = {"wicker_brain": {"player_order", "force_move", "survive_"},
               "robot/actuator": {"player_order", "force_move", "resources"},
               "wicker_task_state": {"farm"}, "robot/planning": set(),
               "wicker_decision": {"resources", "scout_pig_king", "gold_trade"},
               "wicker_history": set()}
    for src, ok in allowed.items():
        for name in set(re.findall(r'\bid\s*[~=]=\s*"(\w+)"', text[src])):
            if (name in task_ids or name.startswith("survive")) and name not in ok:
                errors.append(f"{src} checks task {name}; add the rule to robot/tasks")
    for src, code in text.items():
        if ':SetInvincible(' in code and src != "wicker_test_observer":
            errors.append("unexpected invincibility call in " + src)
    missing = set(files) - reachable(edges, ["modmain", "modinfo", SCENARIOS, COMPAT])
    if missing:
        errors.append("unclassified " + str(sorted(missing)))
    # All skills obtain requests through dispatch, never by re-entering the brain.
    for src in ("wicker_worker_dispatch", "wicker_cook_job", "wicker_order_queue",
                "wicker_stock", "wicker_inventory", "wicker_move_state", "wicker_native_actions"):
        forbidden = reachable(edges, [src]) & {"robot/planning", "robot/actuator", "wicker_brain"}
        if forbidden:
            errors.append(f"{src} imports orchestration {sorted(forbidden)}")
    # The ranker may read only the pure task catalog, which reads nothing.
    allowed = {"wicker_decision": {"robot/tasks"}}
    for src in ("wicker_order_queue", "wicker_cook_job", "wicker_decision", "robot/tasks",
                "wicker_garden", "wicker_order_delivery", "wicker_pig_claims"):
        if edges[src] - allowed.get(src, set()):
            errors.append(f"{src} must stay independent of workers and components")
    if errors:
        raise ValueError(errors)
    report = dict(files=len(files), lines=sum(len(code.splitlines()) for code in text.values()),
                  outer_edges=sum(map(len, outer.values())), all_edges=sum(map(len, edges.values())),
                  cycles=list(cycles(edges)), workers=workers, scheduling_options=dispatch_ids(text),
                  outside_entry=sorted(set(files) - reachable(edges, ["modmain", "modinfo"])),
                  edges={name: sorted(deps) for name, deps in sorted(edges.items())},
                  main_chunk={name: sorted(deps) for name, deps in sorted(outer.items())})
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", type=Path, help="write the edge lists and full groups")
    args = parser.parse_args()
    data = inspect(os.environ.get("LUAC", "luac5.1"))
    print("files={files} lines={lines} main-chunk edges={outer_edges} (acyclic) all edges={all_edges}".format(**data))
    print("orders", len(data["workers"]), "worker modules", len(set(data["workers"].values())))
    print("scheduling options", len(data["scheduling_options"]))
    print("potential cycle group sizes", sorted(map(len, data["cycles"]), reverse=True))
    print("outside modmain/modinfo", *data["outside_entry"])
    if args.json:
        args.json.write_text(json.dumps(data, indent=2) + "\n")
