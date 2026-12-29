"""Train the autonomous resident on private copies of pinned public DST worlds."""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import ExitStack
from datetime import datetime
import fcntl
import hashlib
import json
import math
import os
from pathlib import Path
import re
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import quote
from urllib.request import urlopen

import sv_auto
import behavior_audit
from behavior_rules import FAULTS
from training_stats import summarize, world_report
from trial_lines import TrialLines

from launch import (DEDICATED, PROJECT, command, dedicated_bundle, free_port, installed_game,
                    send_script, snapshot_inventory, stop_server, validate_snapshot, wait_for)

ASSETS = PROJECT / "playtest/training"
DATA = PROJECT / "training"
WORLDS = json.loads((ASSETS / "worlds.json").read_text())
private_worlds = DATA / "local-worlds.json"
if private_worlds.is_file():
    local_specs = json.loads(private_worlds.read_text())
    if set(WORLDS).intersection(local_specs):
        raise ValueError("A local save name conflicts with a public training world")
    WORLDS.update(local_specs)
SETS = json.loads((ASSETS / "world_sets.json").read_text())
SHARDS = ("Master", "Caves")
CLUSTER = Path("state/DoNotStarveTogether/WickerTraining")
SAMPLE = re.compile(r"^\[[\d:]+\]: \[Training\] SAMPLE (\{.*\})\s*$", re.M)
TRACE = re.compile(r"^\[[\d:]+\]: \[WickerTrace\] (\{.*\})[ \t]*$", re.M)


def mod_tree_hash(root=None):
    """One digest over every file the mod ships, to prove an acceptance run's code."""
    root = root or PROJECT / "autonomous_wickerbottom"
    h = hashlib.sha256()
    for path in sorted(p for p in root.rglob("*") if p.is_file() and p.name != ".DS_Store"):
        h.update(str(path.relative_to(root)).encode() + b"\0" + path.read_bytes() + b"\0")
    return h.hexdigest()


def expand_sets(names):
    """@homes selects the established bases used in survival trials."""
    out = []
    for n in names:
        out.extend(SETS[n[1:]] if n.startswith("@") and n[1:] in SETS else [n])
    return out


def replicas(names, copies, faults):
    """Map each independent runner to a baseline and one experimental condition."""
    result = {}
    for base in names:
        for i in range(copies):
            label = f"{base}-{i+1:02}" if copies > 1 else base
            result[label] = (base, faults[i % len(faults)] if faults else None)
    return result


def recorded_plan(run, worlds):
    status = run / "status.json"
    previous = json.loads(status.read_text()).get("replicas") if status.is_file() else None
    if not previous:
        return replicas(worlds, 1, [])
    plan = {}
    for label, (base, mode) in previous.items():
        if (base not in WORLDS or not re.fullmatch(re.escape(base) + r"(?:-\d+)?", label)
                or (mode is not None and mode not in FAULTS)):
            raise ValueError("Invalid recorded replica or fault")
        if base in worlds:
            plan[label] = (base, mode)
    if not plan:
        raise ValueError("No matching worlds in the original run")
    return plan


def copy_traces(lines, target, batch, replica, shard):
    for raw in TRACE.findall(lines):
        row = json.loads(raw)
        if (row.get("batch"), row.get("replica"), row.get("shard")) != (batch, replica, shard):
            raise ValueError(f"Unexpected trace identity in {replica}/{shard}")
        target.write(raw + "\n")
    target.flush()


def write_json(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    tmp.replace(path)


def clean_index(raw, sid):
    # Keep the original map settings. Drop the original server identity,
    # connection settings, password and mod activation list.
    options = raw.split(b"\n  world=", 1)[1]
    return (f'KLEI     1 return {{enabled_mods={{}},server={{game_mode="survival",encode_user_path=true}},'
            f'version=5,session_id="{sid}",world=').encode() + options


def fetch(name):
    worlds = DATA / "worlds"
    worlds.mkdir(parents=True, exist_ok=True)
    spec = WORLDS[name]
    if (worlds / name).is_dir():
        check_baseline(name)
        return
    if "repo" not in spec:
        raise FileNotFoundError(f"Restore the imported local baseline at {worlds / name}")
    with tempfile.TemporaryDirectory(dir=worlds) as tmp:
        stage = Path(tmp) / name
        for shard, info in spec["shards"].items():
            for file, digest in info["sha256"].items():
                source = "/".join(filter(None, (spec["folder"], shard, "save", file)))
                url = f'https://raw.githubusercontent.com/{spec["repo"]}/{spec["revision"]}/{quote(source)}'
                with urlopen(url, timeout=45) as response:
                    raw = response.read()
                if hashlib.sha256(raw).hexdigest() != digest:
                    raise ValueError(f"Source checksum mismatch for {url}")
                dest = stage / shard / "save" / file
                dest.parent.mkdir(exist_ok=True, parents=True)
                dest.write_bytes(clean_index(raw, info["session"]) if file == "shardindex" else raw)
        check_baseline(name, stage)
        stage.rename(worlds / name)


def check_baseline(name, root=None):
    root = root or DATA / "worlds" / name
    for shard, info in WORLDS[name]["shards"].items():
        save = root / shard / "save"
        for file, digest in info["sha256"].items():
            expected = info["clean_index_sha256"] if file == "shardindex" else digest
            if hashlib.sha256((save / file).read_bytes()).hexdigest() != expected:
                raise ValueError(f"Changed baseline: {save / file}")
        validate_snapshot(save, info["session"], info["generation"])


def original_handover(base, replay):
    # Imported snapshots predate the mod. A later dawn already has a
    # resident. Neither kind of replay grants a new home or a pantry.
    return bool(replay and replay.get("existing_home") and base in SETS["homes"] and
                all(spec["generation"] == replay["generation"] for spec in WORLDS[base]["shards"].values()))


def needs_spring_fridge(base, existing_home, fresh, replay):
    return base == "spring" and existing_home and fresh and replay is None


def spring_meat(data):
    """Extract only numeric lot data and known meat names, never execute the save."""
    spec = WORLDS["spring"]["shards"]["Master"]
    key = f"session/{spec['session']}/{spec['generation']}"
    if hashlib.sha256(data).hexdigest() != spec["sha256"][key]:
        raise ValueError("Expected the original spring handover snapshot")
    store = data.decode().split('tablefunctions["ents_storeroom_fn"] = function()\n', 1)[1].split('\nend', 1)[0]
    if not store.startswith('return {{id=112622,x=-410,data={container={items='):
        raise ValueError("Unexpected spring storeroom")
    pattern = (r'\{data=\{perishable=\{time=([0-9.]+)\},stackable=\{stack=(\d+)\}\},'
               r'x=-410,prefab="(meat|smallmeat_dried|meat_dried|plantmeat|monstermeat|meatballs|perogies)",z=-417\.5\}')
    lots = [(name, int(n), float(t)) for t, n, name in re.findall(pattern, store)]
    if len(lots) != 10 or sum(n for _, n, _ in lots) != 125:
        raise ValueError("Missing original meat lots")
    # Keep the eight raw/dried stacks together. Only one prepared dish needs overflow.
    return sorted(lots, key=lambda row: row[0] == "perogies")


def restore_spring_fridge(proc, root, log, snapshot):
    wait_for(proc, log, r"^\[[\d:]+\]: SpawnSaveRecord \[112622, storeroom\] FAILED\s*$", 5)
    lots = spring_meat(snapshot.read_bytes())
    rows = [f'    {{"{name}",{n},{t}}},' for name, n, t in lots]
    script = ("local function restore()\nlocal lots={\n" + "\n".join(rows) + "\n}\n"
              + (ASSETS / "spring_fridge.lua").read_text() + "\nend\nlocal function summon(...)\n"
              + (ASSETS / "resident.lua").read_text() + "\nend\nsummon(restore)")
    send_script(proc, script)
    wait_for(proc, log, r"^\[[\d:]+\]: \[Training\] SPRING_FRIDGE lots=10 units=125 new=9 existing=1\s*$", 15)
    write_json(root / "spring_fridge.json", dict(source=112622, lots=lots, new_slots=9, existing_slots=1,
                                               script_sha256=hashlib.sha256(script.encode()).hexdigest()))


def configure(root, name, ports, steam_ports, link_port):
    cluster = root / CLUSTER
    key = secrets.token_hex(24)
    (cluster / "cluster.ini").write_text(
        f"[GAMEPLAY]\ngame_mode = survival\nmax_players = 1\npause_when_empty = false\n"
        f"[NETWORK]\ncluster_name = WickerTraining {root.name}\ncluster_password = {key}\n"
        f"lan_only_cluster = true\noffline_cluster = true\n"
        f"[SHARD]\nshard_enabled = true\nbind_ip = 127.0.0.1\nmaster_ip = 127.0.0.1\n"
        f"master_port = {link_port}\ncluster_key = {key}\n[MISC]\nconsole_enabled = true\n")
    for shard, port, (query, auth) in zip(SHARDS, ports, steam_ports):
        setting = "is_master = true" if shard == "Master" else f'is_master = false\nname = Caves\nid = {WORLDS[name]["cave_id"]}'
        (cluster / shard / "server.ini").write_text(
            f"[SHARD]\n{setting}\n[NETWORK]\nserver_port = {port}\n"
            f"[STEAM]\nmaster_server_port = {query}\nauthentication_port = {auth}\n")
        (cluster / shard / "modoverrides.lua").write_text(
            'return {autonomous_wickerbottom={enabled=true,configuration_options={mode="forage",'
            'learning=true,test_auto_summon=false,test_observer=false}}}\n')


def ephemeral_port(stack, cache):
    # Reserve separate shard-link and Steam authentication ports. Only the
    # game ports need space in DST's LAN discovery range.
    while True:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("", 0))
            port = probe.getsockname()[1]
            lock = (cache / f"lan-{port}.lock").open("a")
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                lock.close()
                continue
            stack.enter_context(lock)
            return port


def episode(run, name, binary, opts, stopping, startup):
    base, fault = opts.instances[name]
    root = run / name
    root.mkdir()
    pointer = DATA / f"checkpoint-{base}.json"
    fresh = opts.fresh or not pointer.exists()
    source = DATA / "worlds" / base if fresh else DATA / "runs" / json.loads(pointer.read_text()) / base / CLUSTER
    replay = getattr(opts, "replays", {}).get(name)
    existing_home = getattr(opts, "existing_home", False) or bool(replay and replay.get("existing_home"))
    if replay:
        if not opts.trial or base not in SETS["development"] or opts.repeat or opts.solo:
            raise ValueError("Death replays require a separate development trial")
        fresh = replay.get("portal", False)
        source = DATA / "worlds" / base if fresh else replay["source"]
    if opts.repeat:
        source = Path(json.loads((opts.repeat / name / "source.json").read_text())["source"])
        fresh = source == DATA / "worlds" / base
    write_json(root / "source.json", dict(source=str(source), world=base, batch=run.name, replica=name, fault=fault))
    if fresh:
        check_baseline(base)
    snapshots = {}
    digests = {}
    for shard in SHARDS:
        dest = root / CLUSTER / shard / "save"
        shutil.copytree(source / shard / "save", dest,
                        ignore=shutil.ignore_patterns("wicker_report_*.json", "wicker_decisions.json", "wickerbot_debug.txt"))
        if replay:
            # Only the new private save copy is trimmed. Never edit a save body.
            for item in (dest / "session").glob("*/*"):
                if item.is_file() and re.fullmatch(r"\d{10}(?:\.meta)?", item.name) and item.stem > replay["generation"]:
                    item.unlink()
        sid, gen, _ = snapshot_inventory(dest)
        if replay and gen != replay["generation"]:
            raise ValueError(f"Missing pinned snapshot in {shard}")
        if sid != WORLDS[base]["shards"][shard]["session"]:
            raise ValueError(f"Unexpected {shard} session {sid}")
        validate_snapshot(dest, sid, gen)
        snapshot = dest/"session"/sid/gen
        digest = hashlib.sha256(snapshot.read_bytes()+snapshot.with_suffix(".meta").read_bytes()).hexdigest()
        digests[shard] = digest
        if replay and (fresh or original_handover(base, replay)):
            if digest != replay["snapshots"][shard]["digest"]:
                raise ValueError("Start differs from the pinned pre-death snapshot")
            if not fresh:
                original = DATA / "worlds" / base / shard / "save/session" / sid / gen
                if digest != hashlib.sha256(original.read_bytes()+original.with_suffix(".meta").read_bytes()).hexdigest():
                    raise ValueError("Replay differs from the original home handover")
        snapshots[shard] = (sid, gen)
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    logs = {s: root / f"{s}.log" for s in SHARDS}
    with ExitStack() as stack:
        # Several training batches can coexist with a player's LAN server.
        # Release a partial reservation before waiting for two free ports.
        while not stopping():
            with ExitStack() as reserved:
                try:
                    master = free_port(locks=reserved, cache=cache, use_requested=False, span=1)
                    cave = free_port((master,), reserved, cache, use_requested=False, span=1)
                except RuntimeError:
                    pass
                else:
                    stack.enter_context(reserved.pop_all())
                    break
            time.sleep(.5)
        else:
            return
        steam_ports = [(ephemeral_port(stack, cache), ephemeral_port(stack, cache)) for _ in SHARDS]
        configure(root, base, (master, cave), steam_ports, ephemeral_port(stack, cache))
        traces = {s: stack.enter_context((root / f"{s}.trace.jsonl").open("w")) for s in SHARDS}
        offsets = {s: 0 for s in SHARDS}
        readers = {s: TrialLines() for s in SHARDS} if existing_home or replay else {}

        def decode(shard, data, final=False):
            return readers[shard].feed(data, final) if readers else data.decode(errors="replace")

        def drain_trace(shard):
            # Keep receipts emitted after the last sample, including on failure.
            with logs[shard].open("rb") as log:
                log.seek(offsets[shard])
                copy_traces(decode(shard, log.read(), True), traces[shard], run.name, name, shard)

        servers = {}
        # Hold a restore slot until BOTH shards report a first sample.
        boot = stack.enter_context(ExitStack())
        boot.enter_context(startup)
        for shard in SHARDS:
            log = stack.enter_context(logs[shard].open("w"))
            ugc = root / ("ugc-" + shard)
            ugc.mkdir()
            proc = subprocess.Popen([str(binary), "-offline", "-skip_update_server_mods",
                "-persistent_storage_root", str(root / "state"), "-conf_dir", "DoNotStarveTogether",
                "-cluster", "WickerTraining", "-shard", shard, "-ugc_directory", str(ugc)],
                stdin=subprocess.PIPE, stdout=log, stderr=log, cwd=binary.parent, text=True, start_new_session=True)
            servers[shard] = proc
            stack.callback(drain_trace, shard)
            stack.callback(stop_server, proc, 90)
        for shard, (sid, gen) in snapshots.items():
            reject = rf"running worldgen_main\.lua|Corrupt Save file|^\[[\d:]+\]: Loading world: (?!session/{sid}/{gen}\s*$)"
            wait_for(servers[shard], logs[shard], rf"^\[[\d:]+\]: Loading world: session/{sid}/{gen}\s*$", 300, reject=reject)
        wait_for(servers["Master"], logs["Master"], r"World .*\(Caves\) is now connected", 300)
        for shard, proc in servers.items():
            if readers:
                send_script(proc, (ASSETS / "long_records.lua").read_text())
            if (run / "mod/scripts/wicker_recorder.lua").is_file():
                command(proc, 'require("wicker_recorder").Trial(' + json.dumps(run.name) + ',' + json.dumps(name) + ')')
                wait_for(proc, logs[shard], TRACE.pattern, 20)
            if opts.keep_world:
                command(proc, 'require("worldsettings_overrides").Post.resettime("none"); assert(not GetResetTime()); print("[Training] RESET_DISABLED")')
                wait_for(proc, logs[shard], r"^\[[\d:]+\]: \[Training\] RESET_DISABLED\s*$", 20)
            # Set before resident setup or the first accelerated decision, on both shards.
            command(proc, "local s=TheWorld.components.wicker_survivor; "
                          "s._developmentTest=true; s._scriptedHolder=" + str(bool(opts.approve)).lower())
            command(proc, f"SetDefaultTimeScale({opts.speed!r}); TheSim:SetTimeScale({opts.speed!r})")
            command(proc, "WICKER_TRAINING_ORDERS = " + str(opts.orders).lower())
            command(proc, "WICKER_TRAINING_SOLO = " + str(bool(opts.solo or replay and not existing_home)).lower())
            if replay and replay["solo"] and not fresh:
                command(proc, "TheWorld.components.wicker_survivor.soloPlayer=true")
            if shard == "Master" and needs_spring_fridge(base, existing_home, fresh, replay):
                src = root / CLUSTER / shard / "save/session"
                restore_spring_fridge(proc, root, logs[shard], src.joinpath(*snapshots[shard]))
            elif fresh or original_handover(base, replay):
                send_script(proc, (ASSETS / "resident.lua").read_text())
            if shard == "Master" and (opts.solo or replay or existing_home):
                if existing_home:
                    command(proc, "WICKER_EXISTING_HOME = true")
                command(proc, "WICKER_SV_TEMPLATE = " + str(bool(opts.solo or replay and fresh)).lower())
                send_script(proc, (run / "sv_home.lua").read_text())
            send_script(proc, (run / "observe.lua").read_text())
            if opts.approve:
                send_script(proc, (ASSETS / "holder.lua").read_text())
                wait_for(proc, logs[shard], r"^\[[\d:]+\]: \[Training\] HOLDER ", 20)
            wait_for(proc, logs[shard], r"^\[[\d:]+\]: \[Training\] SAMPLE " if readers else SAMPLE.pattern, 35)
            if fault and shard == "Master":
                command(proc, "WICKER_TRAINING_FAULT = " + json.dumps(fault))
                send_script(proc, (run / "fault.lua").read_text())
                wait_for(proc, logs[shard], r"^\[[\d:]+\]: \[Fault\] armed ", 20)
        boot.close()
        # Native spawning can finish after the first world tick. Start the
        # requested training interval once either shard reports the resident.
        started = None
        start_sim = None
        solo_start = solo_last = None
        resident_last_seen = None
        spawn_deadline = time.monotonic() + 45
        death_seen = False
        first = {}
        latest = {}
        heard = {s: time.monotonic() for s in SHARDS}
        clocks = time.time() - time.monotonic()
        with (root / "samples.jsonl").open("w") as samples:
            while True:
                # The Mac slept: the monotonic clock stood still, the wall clock did
                # not, and the servers need a moment to come back. Not a hang.
                if abs(time.time() - time.monotonic() - clocks) > 5:
                    clocks = time.time() - time.monotonic()
                    heard = {s: time.monotonic() for s in SHARDS}
                for shard, proc in servers.items():
                    with logs[shard].open("rb") as log:
                        log.seek(offsets[shard])
                        data = log.read()
                        complete = data.rfind(b"\n") + 1
                        offsets[shard] += complete
                    lines = decode(shard, data[:complete])
                    copy_traces(lines, traces[shard], run.name, name, shard)
                    if re.search(r"^\[[\d:]+\]: (?:.*running worldgen_main\.lua|Serializing world: session/(?!"
                                 + snapshots[shard][0] + r"/))", lines, re.M):
                        raise RuntimeError(f"Original {shard} world reset during training, see {logs[shard]}")
                    if re.search(r"^\[[\d:]+\]: World .*\(Caves\) is now disconnected", lines, re.M):
                        raise RuntimeError(f"Caves disconnected, see {logs[shard]}")
                    if proc.poll() is not None or re.search(r"^\[[\d:]+\]: (?:.*LUA ERROR|\[string .+\]:\d+:)", lines, re.M):
                        raise RuntimeError(f"Server failed, see {logs[shard]}")
                    death_seen |= bool(re.search(r"^\[[\d:]+\]: \[Training\] DEATH day=", lines, re.M))
                    for raw in SAMPLE.findall(lines):
                        row = json.loads(raw)
                        if row["clients"] or not row["learning"]:
                            raise RuntimeError(f"Expected offline training with zero clients in {shard}")
                        if opts.solo and row["resident"]:
                            if (not row.get("solo") or not row.get("player") or row.get("prefab")!="wickerbottom"
                                    or row.get("invincible") or row.get("directed")) and not row.get("ghost"):
                                raise RuntimeError(f"Solo player invariant failed in {shard}: {row}")
                            if solo_start is None:
                                if shard!="Master" or row["cycle"]!=0:
                                    raise RuntimeError("Solo run did not start on surface cycle zero")
                                solo_start = row["dayFraction"]
                            solo_last = row["cycle"] + row["dayFraction"]
                        row["observed_monotonic"] = time.monotonic()
                        first.setdefault(shard, row)
                        latest[shard] = row
                        heard[shard] = time.monotonic()
                        samples.write(json.dumps(dict(row, shard=shard, observed_unix=time.time())) + "\n")
                    if time.monotonic() - heard[shard] > 45:
                        raise RuntimeError(f"Simulation stopped ticking, see {logs[shard]}")
                samples.flush()
                now = time.monotonic()
                if any(r["resident"] for r in latest.values()):
                    resident_last_seen = now
                    if started is None and "Master" in latest:
                        started = now
                        start_sim = latest["Master"]["sim"]
                if started is None and now > spawn_deadline:
                    raise RuntimeError(f"Resident failed to appear, see {root}")
                if resident_last_seen is not None and now - resident_last_seen > 45:
                    raise RuntimeError(f"Resident absent from both shards, see {root}")
                done = False
                if started is not None:
                    master_row = latest["Master"]
                    done = (master_row["sim"] - start_sim >= opts.days * master_row["daySeconds"]
                            if opts.days else now - started >= opts.minutes * 60)
                    if replay:
                        done = master_row["day"] >= replay["until"]
                if done and opts.solo and opts.days:
                    done = solo_start is not None and solo_last - solo_start >= opts.days
                if opts.until_death and (death_seen or any(r.get("ghost") or r.get("resident") and r.get("hp",1)<=0 for r in latest.values())):
                    break
                if stopping() or done:
                    break
                time.sleep(.5)
        if started is None:
            raise RuntimeError(f"No resident in either shard, see {root}")
        # The exit stack waits for each shutdown. Restore real time on both
        # shards first, so the surface cannot run another accelerated night.
        for proc in servers.values():
            command(proc, "SetDefaultTimeScale(1); TheSim:SetTimeScale(1)")
    result = {}
    for shard, (sid, before) in snapshots.items():
        dest = root / CLUSTER / shard / "save"
        saved_sid, after, _ = snapshot_inventory(dest)
        validate_snapshot(dest, saved_sid, after)
        if sid != saved_sid or after <= before:
            raise RuntimeError(f"Missing shutdown checkpoint for {shard}")
        initial, final = first[shard], latest[shard]
        sim = final["sim"] - initial["sim"]
        wall = final["observed_monotonic"] - initial["observed_monotonic"]
        result[shard] = dict(session=sid, loaded=before, digest=digests[shard], saved=after, first=initial, last=final,
                             simulated_seconds=sim, real_seconds=wall, effective_speed=sim/wall if wall > 0 else None)
    write_json(root / "result.json", result)
    if not opts.trial and not stopping() and world_report(root)[0]["last_resident"] == "alive":
        write_json(pointer, run.name)


def record_behavior(run, names):
    """Read only closed shard logs, including evidence left by failed episodes."""
    logs = [run / name / f"{shard}.log" for name in names for shard in SHARDS]
    audit = behavior_audit.review([path.resolve() for path in logs if path.is_file()])
    behavior_audit.save(audit, run)
    return audit["summary"]


def restore_slots(opts):
    # Loading large player maps concurrently can exhaust RAM before the
    # first tick. Only the snapshot runner can opt into a second loader.
    return min(opts.parallel, getattr(opts, "parallel_loads", 1))


def worker(run, names, opts):
    interrupted = False

    def interrupt(*_):
        nonlocal interrupted
        interrupted = True

    signal.signal(signal.SIGTERM, interrupt)
    signal.signal(signal.SIGINT, interrupt)
    def stopping():
        return interrupted or (run / "stop").exists()

    completed, errors, active, stopped = [], {}, set(), []
    behavior = None
    scores = {}

    def report(state):
        write_json(run / "status.json", dict(state=state, active=sorted(active), completed=completed, scores=scores,
                   errors=errors, parallel=opts.parallel, parallel_loads=restore_slots(opts),
                   speed=opts.speed, days=opts.days, minutes=opts.minutes,
                   trial=opts.trial, keep_world=opts.keep_world, until_death=opts.until_death,
                   orders=opts.orders, behavior=behavior, stopped=stopped,
                   replicas=getattr(opts, "instances", {})))

    try:
        with ExitStack() as resources:
            tmp = resources.enter_context(tempfile.TemporaryDirectory(prefix="wicker-headless-"))
            # Sleeping between shard heartbeats can disconnect Caves and
            # reload the world. Keep the Mac awake only for this worker.
            caffeinate = shutil.which("caffeinate") if sys.platform == "darwin" else None
            if caffeinate:
                guard = resources.enter_context(subprocess.Popen([caffeinate, "-i", "-w", str(os.getpid())]))
                resources.callback(guard.terminate)
            app = dedicated_bundle(installed_game(), Path(tmp))
            mod = opts.repeat / "mod" if opts.repeat else PROJECT / "autonomous_wickerbottom"
            shutil.copytree(getattr(opts, "frozen_mod", mod), run / "mod")
            if any(mode for _, mode in getattr(opts, "instances", {}).values()):
                shutil.copyfile((opts.repeat or ASSETS) / "fault.lua", run / "fault.lua")
            (app / "Contents/mods/autonomous_wickerbottom").symlink_to((run / "mod").resolve())
            # Keep the same observation rules across queued worlds and both shards.
            for observer in ("observe.lua", "sv_home.lua"):
                shutil.copyfile(ASSETS / observer, run / observer)
            # The servers load this frozen copy; acceptance.py rehashes it.
            write_json(run / "code.json", dict(mod_tree_sha256=mod_tree_hash(run / "mod"),
                                               acceptance=sorted(set(names) & set(SETS["acceptance"])),
                                               development_permissions=not opts.approve,
                                               approve=bool(opts.approve), solo=bool(getattr(opts, "solo", False)),
                                               existing_home=bool(getattr(opts, "existing_home", False)),
                                               started=datetime.now().isoformat(timespec="seconds")))
            binary = app / "Contents/MacOS" / DEDICATED
            pending = iter(names)
            startup = threading.BoundedSemaphore(restore_slots(opts))
            with ThreadPoolExecutor(max_workers=opts.parallel) as pool:
                futures = {}
                def submit():
                    name = next(pending, None)
                    if name and not stopping():
                        active.add(name)
                        def should_stop():
                            return stopping() or (run / ("stop-" + name)).exists()
                        futures[pool.submit(episode, run, name, binary, opts, should_stop, startup)] = name
                for _ in range(min(opts.parallel, len(names))):
                    submit()
                report("training")
                while futures:
                    future = next(as_completed(futures))
                    name = futures.pop(future)
                    active.remove(name)
                    try:
                        future.result()
                        (stopped if (run / ("stop-" + name)).exists() else completed).append(name)
                    except Exception as exc:
                        errors[name] = str(exc)
                    submit()
                    scores[name] = sv_auto.finish(run, name, opts, name in completed and not stopping())
                    report("training")
        behavior = record_behavior(run, names)
        metrics = summarize(run)
        metrics["scores"] = scores
        write_json(run / "stability.json", metrics)
        incidents = any(world["deaths"] or world["world_reset"] or world["last_resident"] in ("ghost", "dead")
                        for world in metrics["worlds"].values())
        incidents |= any(f["verdict"] != "verified" for f in behavior["faults"])
        report("failed" if errors else "stopped" if stopping() else "finished_with_incidents" if incidents else "finished")
    except Exception as exc:
        errors["worker"] = str(exc)
        report("failed")
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["fetch", "start", "status", "stop", "report", "_worker"])
    parser.add_argument("worlds", nargs="*", help="world names (default: all public and registered local worlds)")
    duration = parser.add_mutually_exclusive_group()
    duration.add_argument("--minutes", type=float, help="wall-clock minutes per world (default: 10)")
    duration.add_argument("--days", type=float, help="simulated DST days per world")
    parser.add_argument("--speed", type=float, default=1, help="native world time scale on both shards")
    parser.add_argument("--parallel", type=int, default=1, help="number of concurrent worlds")
    parser.add_argument("--copies", type=int, default=1, help="isolated replicas per world, implies trial mode if >1")
    parser.add_argument("--fault", choices=FAULTS, action="append", default=[],
                        help="one collection scenario per replica, cycled in order, always a fresh trial")
    parser.add_argument("--replica", help="select one replica for status, stop or --repeat")
    parser.add_argument("--trial", action="store_true", help="save the trial without promoting its checkpoints")
    parser.add_argument("--until-death", action="store_true", help="end each trial at the first native death or the duration limit")
    parser.add_argument("--keep-world", action="store_true", help="disable DST's all-dead world reset in the training copy")
    parser.add_argument("--repeat", type=Path, help="repeat a recorded run from the same mod and initial saves, as a trial")
    parser.add_argument("--fresh", action="store_true", help="start from the original world save, not the last checkpoint (implies --trial)")
    parser.add_argument("--orders", action="store_true", help="have a scripted Guide holder issue a queue of orders")
    parser.add_argument("--solo", action="store_true", help="cycle zero at the portal, autonomous crafting, no Guide or assistance")
    parser.add_argument("--existing-home", action="store_true", help="observe an imported base and its stores without placing fixtures")
    parser.add_argument("--approve", action="store_true", help="have a scripted Guide holder answer every crafting question with 1 (always allow)")
    parser.add_argument("--run", type=Path, help=argparse.SUPPRESS)
    opts = parser.parse_args()
    opts.worlds = expand_sets(opts.worlds)
    names = opts.worlds or (SETS["homes"] if opts.existing_home else
                            [n for n in WORLDS if n not in SETS["retired"]])
    if opts.action in ("start", "_worker") and set(names).intersection(SETS["retired"]):
        parser.error("Retired world. Use @homes for established-home trials.")
    if len(set(names)) != len(names) or any(n not in WORLDS for n in names):
        parser.error("Choose distinct catalog worlds")
    if opts.existing_home and (not opts.fresh or not opts.until_death or opts.solo or opts.fault
                               or opts.repeat or not set(names).issubset(SETS["homes"])):
        parser.error("--existing-home needs imported saves with --fresh --until-death")
    if opts.solo and (not opts.fresh or not opts.until_death or opts.orders or opts.approve or opts.repeat
                      or opts.keep_world or opts.fault or any(not n.startswith("wild-") for n in names)):
        parser.error("--solo requires wild worlds, --fresh --until-death and no interventions")
    if opts.action == "start" and set(names) & set(SETS["acceptance"]):
        if not opts.solo or set(names) != set(SETS["acceptance"]) or opts.copies != 1 or (opts.days or 0)<100:
            parser.error("Use @acceptance --solo --fresh --until-death --days 100 with one copy per world")
        if not (opts.fresh and opts.until_death) or opts.repeat or opts.fault or set(names) - set(SETS["acceptance"]):
            parser.error("Acceptance worlds run alone, from their original save, with --fresh --until-death")
    if opts.copies < 1 or len(opts.fault) > opts.copies or (opts.fault and opts.orders):
        parser.error("Choose positive --copies, at most one --fault per copy, and no --orders with faults")
    if opts.fault:
        opts.fresh = True
    if opts.copies > 1:
        opts.trial = True
    opts.instances = replicas(names, opts.copies, opts.fault)
    if opts.repeat and not opts.fault and opts.copies == 1:
        try:
            opts.instances = recorded_plan(opts.repeat, names)
        except (OSError, ValueError) as exc:
            parser.error(str(exc))
    if opts.replica and opts.action not in ("status", "stop"):
        if not opts.repeat or opts.replica not in opts.instances:
            parser.error("--replica requires a matching --repeat plan, status or stop")
        opts.instances = {opts.replica: opts.instances[opts.replica]}
    if opts.action in ("start", "_worker"):
        names = list(opts.instances)
    if opts.until_death or opts.fresh:
        opts.trial = True
    if opts.repeat:
        opts.repeat = opts.repeat.resolve()
        opts.trial = True
        if not (opts.repeat / "mod").is_dir() or not all((opts.repeat / name / "source.json").is_file() for name in names):
            parser.error("Repeat requires a recorded mod and a source snapshot for each selected world")
        if any(mode for _, mode in opts.instances.values()):
            if opts.orders or not (opts.repeat / "fault.lua").is_file():
                parser.error("A fault replay needs the original fault script and no --orders")
    if opts.days is None and opts.minutes is None:
        opts.minutes = 10
    if any(not math.isfinite(x) or x <= 0 for x in (opts.speed, opts.days if opts.days is not None else opts.minutes)) or opts.parallel < 1:
        parser.error("Choose a positive finite speed and duration and at least one parallel world")
    if opts.action == "_worker":
        return worker(opts.run, names, opts)
    if opts.action == "fetch":
        for name in names:
            fetch(name)
            print(name, DATA / "worlds" / name)
        return
    runs = DATA / "runs"
    runs.mkdir(exist_ok=True, parents=True)
    active = runs / "latest.json"
    if opts.action == "report":
        if not opts.run and not active.exists():
            parser.error("No training runs yet")
        run = opts.run or runs / json.loads(active.read_text())
        metrics = summarize(run)
        if (run / "status.json").is_file():
            status = json.loads((run / "status.json").read_text())
            metrics["scores"] = status.get("scores", {})
            behavior = status.get("behavior")
            if behavior:
                metrics["behavior"] = behavior
        print(json.dumps(metrics, ensure_ascii=False, indent=2))
        return
    if opts.action in ("status", "stop"):
        if not active.exists():
            print("No training runs yet.")
            return
        run = runs / json.loads(active.read_text())
        status = json.loads((run / "status.json").read_text())
        if opts.replica and opts.replica not in status.get("replicas", {}):
            parser.error("Unknown replica for this training batch")
        if status["state"] in ("starting", "training"):
            with (runs / "worker.lock").open("a") as lock:
                try:
                    fcntl.flock(lock, fcntl.LOCK_SH | fcntl.LOCK_NB)
                except BlockingIOError:
                    pass
                else:
                    status = json.loads((run / "status.json").read_text())
                    if status["state"] in ("starting", "training"):
                        status["state"] = "interrupted"
        if opts.action == "stop" and status["state"] in ("starting", "training"):
            (run / ("stop-" + opts.replica if opts.replica else "stop")).touch()
            print("Stopping after saving both shards.", opts.replica or "all")
        if opts.replica:
            name = opts.replica
            for field in ("active", "completed", "stopped"):
                status[field] = [n for n in status.get(field, []) if n == name]
            status["replicas"] = {name: status["replicas"][name]}
            status["scores"] = {name: status["scores"][name]} if name in status.get("scores", {}) else {}
            status["errors"] = {k:v for k,v in status.get("errors", {}).items() if k in (name,"worker")}
            behavior = status.pop("behavior", None)
            if behavior:
                status["faults"] = [f for f in behavior.get("faults", []) if f["replica"] == name]
        print(run, json.dumps(status, ensure_ascii=False))
        active_worlds = status.get("active", [status["world"]] if status.get("world") else [])
        if opts.action == "stop":
            return
        for name in active_worlds:
            if opts.replica and opts.replica != name:
                continue
            samples = run / name / "samples.jsonl"
            if samples.is_file():
                with samples.open("rb") as stream:
                    offset = max(0, samples.stat().st_size - 8192)
                    stream.seek(offset)
                    if offset:
                        stream.readline()
                    rows = stream.read().splitlines(keepends=True)
                for line in reversed(rows):
                    if line.endswith(b"\n"):
                        row = json.loads(line)
                        if row.get("resident"):
                            print(name, json.dumps(row, ensure_ascii=False))
                            break
        return
    for base in dict.fromkeys(spec[0] for spec in opts.instances.values()):
        check_baseline(base)
    with (runs / "worker.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            parser.error("A training run is already active. Use status or stop.")
        run = Path(tempfile.mkdtemp(prefix=datetime.now().strftime("%Y%m%d-%H%M%S-"), dir=runs))
        write_json(run / "status.json", dict(state="starting", replicas=opts.instances))

        with (run / "worker.log").open("w") as out:
            subprocess.Popen([sys.executable, "-u", __file__, "_worker", *opts.worlds, "--run", str(run),
                              "--copies", str(opts.copies), *[v for f in opts.fault for v in ("--fault", f)],
                              *(["--replica", opts.replica] if opts.replica else []),
                              "--speed", str(opts.speed), "--parallel", str(opts.parallel),
                              *(["--days", str(opts.days)] if opts.days else ["--minutes", str(opts.minutes)]),
                              *(["--trial"] if opts.trial else []),
                              *(["--repeat", str(opts.repeat)] if opts.repeat else []),
                              *(["--keep-world"] if opts.keep_world else []),
                              *(["--fresh"] if opts.fresh else []),
                              *(["--orders"] if opts.orders else []),
                              *(["--solo"] if opts.solo else []),
                              *(["--existing-home"] if opts.existing_home else []),
                              *(["--approve"] if opts.approve else []),
                              *(["--until-death"] if opts.until_death else [])], stdin=subprocess.DEVNULL, stdout=out, stderr=out,
                             start_new_session=True, pass_fds=(lock.fileno(),))
        write_json(active, run.name)
        print(run)


if __name__ == "__main__":
    main()
