"""Inspect one Wickerbottom shard, either live JSONL or a DST persistent report."""
import argparse
from collections import deque
import json
from pathlib import Path
import re


def capture(path):
    data = path.read_bytes()
    if data.startswith(b"KLEI     1 "):
        data = data[11:]
    record = json.loads(data)
    if record["meta"]["schema"] != 1:
        raise ValueError("Unsupported recorder format")
    return record


def rows(path, expected=None):
    """Keep the live reader bounded. Ignore a partial last write until the next read."""
    identity = expected
    with path.open("rb") as stream:
        for number, line in enumerate(stream, 1):
            if not line.endswith(b"\n"):
                break
            row = json.loads(line)
            actual = row["batch"], row["replica"], row["shard"]
            if identity is None:
                identity = actual
            if actual != identity:
                raise ValueError(f"Mixed simulations in {path} line {number}")
            yield row


def describe(row):
    ctx = row.get("context") or {}
    kind = row["type"]
    order = row.get("order", ctx.get("order", "-"))
    run = row.get("run", ctx.get("run", "-"))
    prefix = f"{row['sim']:8.2f}s #{row['seq']:<5} order={order} run={run} {kind}"
    if kind == "plan":
        ranking = [f"{o['id']}({o['status']}, {o.get('score',0):.2f}, {o.get('reason','-')})"
                   for o in row["candidates"]]
        rejected = [f"{o['id']}({o['reason']})" for o in row["rejected"]]
        return f"{prefix} → {row['chosen']}  " + " / ".join(ranking + rejected)
    keys = {"state": "hp hunger sanity temperature x z equipment wait",
            "pickup": "guid prefab before after",
            "action": "action step target guid x z", "task": "task event reason action target confirmed items detail",
            "attempt": "task action target guid distance held seconds result reason detail changes",
            "stuck": "rule task action target count seconds state reason detail chain",
            "fault": "mode stage reason gotFirst gotSecond moveReached", "marker": "id reason",
            "death": "cause stimulus source", "trial": "version"}
    return prefix + " " + " ".join(f"{k}={row[k]}" for k in keys.get(kind, "").split() if k in row)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path", type=Path, help="batch, replica directory, .trace.jsonl or wicker_*.json")
    parser.add_argument("--replica")
    parser.add_argument("--shard", choices=("Master", "Caves"), default="Master")
    parser.add_argument("--order", type=int)
    parser.add_argument("--run", type=int, help="task run number")
    parser.add_argument("--last", type=int, default=30)
    parser.add_argument("--json", action="store_true", help="emit complete event lines")
    args = parser.parse_args()
    if args.last <= 0:
        parser.error("--last must be positive")
    path = args.path.resolve()
    expected = None
    if args.replica:
        if not re.fullmatch(r"[\w-]+", args.replica) or not path.is_dir():
            parser.error("Provide a batch directory and one replica label")
        expected = path.name, args.replica, args.shard
        path /= args.replica
    if path.is_dir():
        path /= args.shard + ".trace.jsonl"
    try:
        if path.suffix == ".jsonl":
            events = rows(path, expected)
            label = str(path)
        else:
            report = capture(path)
            events = report["events"]
            label = json.dumps(report["meta"], ensure_ascii=False)
        selected = deque(maxlen=args.last)
        for row in events:
            ctx = row.get("context") or {}
            if args.order is not None and row.get("order", ctx.get("order")) != args.order:
                continue
            if args.run is not None and row.get("run", ctx.get("run")) != args.run:
                continue
            selected.append(row)
        if not args.json:
            print(label)
        for row in selected:
            print(json.dumps(row, ensure_ascii=False) if args.json else describe(row))
        if not selected:
            parser.error("No matching events")
    except (KeyError, TypeError, ValueError, OSError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
