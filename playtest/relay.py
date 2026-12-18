"""Save relay (E09): each Boss-line stage reached in natural progress
leaves a world snapshot that the next stage starts from.

A snapshot is a complete isolated run (cluster.ini, the Master shard and,
when present, the Caves shard) copied consistently from a run directory,
so `launch.py --from-save <path>` and prepare_saved_world accept it as is.
Snapshots live in evidence/relay/<id>/ (not versioned: worlds are large);
the registry docs/reports/relay_registry.json records for each one the mod
version, the line and node reached, the in-game day, the node's completion
criterion, the server log kept beside it, the session and generation.

    python3 playtest/relay.py list
    python3 playtest/relay.py record RUN --node celestial_C003 [--line celestial] [--day 12] [--log server.log]
    python3 playtest/relay.py path ID        # for launch.py --from-save
    python3 playtest/relay.py latest [--line celestial]

The mod prints `[Wickerbot] RELAY <line> <node> day=<d> version=<v>` when
a node is completed in play (wicker_mission); capture() turns such a line
into a snapshot during a run: it asks the server to save, waits for the
new generation and records it.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import launch  # noqa: E402

PROJECT = Path(__file__).resolve().parents[1]
ROOT = Path(os.environ.get("WICKER_RELAY_DIR", PROJECT / "evidence/relay"))
REGISTRY = Path(os.environ.get("WICKER_RELAY_REGISTRY", PROJECT / "docs/reports/relay_registry.json"))
CRITERIA = PROJECT / "autonomous_wickerbottom/scripts/robot/mission_criteria.lua"
MODINFO = PROJECT / "autonomous_wickerbottom/modinfo.lua"
LINE = re.compile(r"\[Wickerbot\] RELAY (\S+) (\S+) day=(\d+) version=(\S+)")


def version():
    m = re.search(r'^version\s*=\s*"([^"]+)"', MODINFO.read_text(), re.M)
    return m[1] if m else "unknown"


def criterion(node):
    """The node's criterion: the mission overlay first (as robot/mission
    reads it), else the generated rule in robot/mission_criteria."""
    mission = (PROJECT / "autonomous_wickerbottom/scripts/robot/mission.lua").read_text(encoding="utf-8")
    m = re.search(r"^\s*" + re.escape(node) + r"\s*=\s*(.+?),?\s*(?:--.*)?$", mission, re.M)
    if m:
        return m[1].rstrip(",")
    for line in CRITERIA.read_text(encoding="utf-8").splitlines():
        if line.strip().startswith(f'["{node}"]='):
            return line.split("=", 1)[1].rstrip(",").strip()
    return None


def load():
    if REGISTRY.exists():
        return json.loads(REGISTRY.read_text(encoding="utf-8"))
    return {"version": 1, "snapshots": []}


def save(registry):
    REGISTRY.parent.mkdir(parents=True, exist_ok=True)
    REGISTRY.write_text(json.dumps(registry, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def copy_run(source_run, dest):
    """Consistent copy of an isolated run's cluster into dest (a new run)."""
    save_dir, _, _ = launch.source_settings(source_run)
    cluster = save_dir.parents[1]
    target = dest / "state/DoNotStarveTogether/WickerTest"
    shards = [p for p in (cluster / "Master", cluster / "Caves") if (p / "save").is_dir()]
    for attempt in range(5):
        stage = Path(tempfile.mkdtemp(dir=dest.parent, prefix=".relay-"))
        try:
            out = stage / "state/DoNotStarveTogether/WickerTest"
            out.mkdir(parents=True)
            shutil.copy2(cluster / "cluster.ini", out / "cluster.ini")
            snaps = {}
            for shard in shards:
                (out / shard.name).mkdir()
                for name in ("server.ini", "modoverrides.lua"):
                    if (shard / name).exists():
                        shutil.copy2(shard / name, out / shard.name / name)
                session, generation, files = launch.snapshot_inventory(shard / "save")
                snaps[shard.name] = (session, generation, files)
                for relative in files:
                    f = out / shard.name / "save" / relative
                    f.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(shard / "save" / relative, f)
                launch.validate_snapshot(out / shard.name / "save", session, generation)
            if snaps != {s.name: launch.snapshot_inventory(s / "save") for s in shards}:
                raise ValueError("snapshot changed during copy")
            dest.mkdir(parents=True)
            (stage / "state").rename(dest / "state")
            return snaps["Master"][:2]
        except (FileNotFoundError, ValueError) as exc:
            if attempt == 4:
                raise RuntimeError(f"No consistent snapshot in {source_run}: {exc}") from exc
            time.sleep(.3)
        finally:
            shutil.rmtree(stage, ignore_errors=True)


def record(source_run, node, line=None, day=None, log=None, note=None, mod_version=None):
    source_run = Path(source_run)
    line = line or node.split("_")[0]
    registry = load()
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    ident = f"{node}-{stamp}"
    dest = ROOT / ident
    if dest.exists():
        raise RuntimeError(f"relay {ident} exists")
    ROOT.mkdir(parents=True, exist_ok=True)
    session, generation = copy_run(source_run, dest)
    kept = None
    if log and Path(log).is_file():
        kept = dest / "server.log"
        shutil.copy2(log, kept)
    launch.source_settings(dest)  # the copy must itself be a valid source run
    entry = {"id": ident, "line": line, "node": node, "version": mod_version or version(), "day": day,
             "criterion": criterion(node), "path": str(dest), "log": str(kept) if kept else None,
             "session": session, "generation": generation, "source": str(source_run),
             "created": stamp, "note": note}
    registry["snapshots"].append(entry)
    save(registry)
    return entry


def find(ident):
    for e in load()["snapshots"]:
        if e["id"] == ident:
            return e
    raise KeyError(ident)


def latest(line=None):
    rows = [e for e in load()["snapshots"] if not line or e["line"] == line]
    return rows[-1] if rows else None


def relay_lines(text):
    """(line, node, day, version) for every RELAY line in a server log."""
    return [(m[1], m[2], int(m[3]), m[4]) for m in LINE.finditer(text)]


def capture(server, run, log, line, node, day, mod_version, timeout=60):
    """During a run: save now, wait for the new generation, record it."""
    save_dir, _, _ = launch.source_settings(run)
    before = launch.snapshot_inventory(save_dir)[1]
    launch.command(server, "c_save()")
    deadline = time.time() + timeout
    while time.time() < deadline:
        time.sleep(1)
        try:
            if launch.snapshot_inventory(save_dir)[1] != before:
                return record(run, node, line, day, log, mod_version=mod_version)
        except (FileNotFoundError, ValueError):
            pass
    raise RuntimeError(f"No new save generation in {timeout}s at {save_dir}")


def main(argv=None):
    p = argparse.ArgumentParser()
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list")
    r = sub.add_parser("record")
    r.add_argument("run")
    r.add_argument("--node", required=True)
    r.add_argument("--line")
    r.add_argument("--day", type=int)
    r.add_argument("--log")
    r.add_argument("--note")
    for name in ("path", "show"):
        sub.add_parser(name).add_argument("id")
    sub.add_parser("latest").add_argument("--line")
    opts = p.parse_args(argv)
    if opts.cmd == "list":
        for e in load()["snapshots"]:
            print(f'{e["id"]}\t{e["version"]}\tday={e["day"]}\t{e["line"]}/{e["node"]}\t{e["log"] or "-"}')
    elif opts.cmd == "record":
        print(json.dumps(record(opts.run, opts.node, opts.line, opts.day, opts.log, opts.note), ensure_ascii=False, indent=2))
    elif opts.cmd == "path":
        print(find(opts.id)["path"])
    elif opts.cmd == "show":
        print(json.dumps(find(opts.id), ensure_ascii=False, indent=2))
    elif opts.cmd == "latest":
        e = latest(opts.line)
        print(e["path"] if e else "")


if __name__ == "__main__":
    main()
