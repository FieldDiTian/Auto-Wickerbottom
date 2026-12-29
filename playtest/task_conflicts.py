"""Flag repeated, interleaved native attempts for review. No scoring decisions."""
import json
from collections import deque
from pathlib import Path
import re

ATTEMPT = re.compile(rb'"type"\s*:\s*"attempt"')
WINDOW = 30  # simulation seconds, between consecutive attempts


def scan(path: Path):
    """Each series includes its first and last lines in the original trace."""
    recent, open_series, transfers = deque(), {}, {}
    pickups = {}
    report = dict(attempts=0, unreadable=0, series=[])
    previous = None
    with path.open("rb") as stream:
        for line, raw in enumerate(stream, 1):
            if not ATTEMPT.search(raw):
                continue
            try:
                r = json.loads(raw)
                now, task, action, result = r["sim"], r["task"], r["action"], r["result"]
            except (ValueError, KeyError, TypeError):
                report["unreadable"] += 1
                continue
            report["attempts"] += 1
            if previous != r.get("session") or recent and now < recent[-1][0]:
                recent.clear()
                open_series.clear()
                transfers.clear()
                pickups.clear()
            previous = r.get("session")
            while recent and now - recent[0][0] > WINDOW:
                recent.popleft()
            guid = r.get("guid")
            key = (task, action, guid, r.get("target"))
            kind, peer = None, None
            if result == "confirmed":
                # A ground DROP has no target GUID. Require a matching bag
                # delta and group by the GUID of the preceding pickup. A
                # second cycle must have retrieved that same object again.
                if r.get("native") not in ("WALKTO", "DROP", "PICKUP"):
                    pickups.pop(r.get("item"), None)
                    pickups.pop(r.get("held"), None)
                # Only count the same measured quantity going back into the
                # same container. Consuming or changing the stack breaks it.
                for item, amount in (r.get("changes", {}).get("items") or {}).items():
                    picked = pickups.pop(item, None)
                    if guid and r.get("native") == "PICKUP" and r.get("target") == item and amount > 0:
                        pickups[item] = (task, guid, now, amount)
                    elif picked and r.get("native") == "DROP" and r.get("item") == item and picked[0] != task \
                            and now - picked[2] <= WINDOW and picked[3] == -amount:
                        kind, peer, guid = "redropped", picked[0], picked[1]
                        key = (task, action, guid, item)
                    old = transfers.pop(item, None)
                    if guid and action == "WITHDRAW_" + item and amount > 0:
                        transfers[item] = (task, guid, now, amount)
                    elif old and action == "STORE_" + item and old[1] == guid and old[0] != task \
                            and now - old[2] <= WINDOW and old[3] == -amount:
                        kind, peer = "returned", old[0]
            elif result == "interrupted":
                kind = "interrupted"
            elif result == "failed" and r.get("check") == "route_hazard" and guid:
                # A completed escape can separate failed trips to the same
                # object. Keep different hazards and different objects apart.
                kind = "blocked"
            elif result == "failed" and (r.get("check") == "night_light"
                                         or r.get("reason") == "work route leaves night light"):
                kind = "unlit"
            event = (kind, r.get("reason"), peer)
            if kind:
                for _, other, other_event, start in reversed(recent):
                    if other == key:
                        if peer and event == other_event:
                            group = (key, event, peer)
                            row = open_series.get(group)
                            if not row or row["last"] != start:
                                row = dict(kind=kind, task=task, action=action, guid=guid, other=peer,
                                           reason=r.get("reason"), day=r.get("day"), count=1, first=start)
                                report["series"].append(row)
                                open_series[group] = row
                            row.update(count=row["count"] + 1, last=line)
                        break
                    if other[0] != task and not peer:
                        peer = other[0]
            recent.append((now, key, event, line))
    report["series"].sort(key=lambda row: -row["count"])
    return report


def world(root):
    return {path.name: scan(path) for path in sorted(root.glob("*.trace.jsonl"))
            if path.name in ("Master.trace.jsonl", "Caves.trace.jsonl")}
