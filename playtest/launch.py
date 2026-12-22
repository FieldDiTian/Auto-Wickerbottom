"""Launch the dedicated world and the Steam observer on macOS."""
import argparse
import configparser
from contextlib import ExitStack
import fcntl
import json
import os
from pathlib import Path
import plistlib
import re
import secrets
import select
import shutil
import signal
import socket
import stat
import subprocess
import sys
import tempfile
import time

PROJECT = Path(__file__).resolve().parents[1]
STEAM = Path.home() / "Library/Application Support/Steam"
KLEI = Path.home() / "Documents/Klei"
GAME = "dontstarve_steam"
DEDICATED = "dontstarve_dedicated_server_nullrenderer"
SCENARIOS = ("wet_return", "ghost", "dusk_torch", "werepig", "rain_gear", "rain_eyebrella", "home_forage")


def scenario_command(name):
    if name not in SCENARIOS:
        raise ValueError(f"Unknown playtest scenario {name!r}")
    return f"require('wicker_test_scenarios').Start('{name}')"


def installed_game():
    app = Path.home() / "Library/Application Support/DST-Test/DST-Test.app"
    requested = Path(os.environ.get("DST_APP", str(app))).expanduser().resolve()
    if requested != app or app.resolve() != app or (app / "Contents/mods").resolve() != app / "Contents/mods":
        raise RuntimeError("Only the isolated DST-Test copy is allowed.")
    if not all((app / "Contents/MacOS" / exe).is_file() for exe in (GAME, DEDICATED)):
        raise RuntimeError(f"Missing isolated game: {app}")
    return app


def free_port(exclude=(), locks=None, cache=None, *, use_requested=True, span=3):
    requested = os.environ.get("DST_TEST_PORT") if use_requested else None
    if requested and (not requested.isdigit() or not 11000 <= int(requested) <= 11018):
        raise RuntimeError("DST_TEST_PORT must be between 11000 and 11018.")
    for port in ([int(requested)] if requested else [11013, 11016, *range(11000, 11019)]):
        ports = range(port, port + span)
        if any(p in exclude for p in ports):
            continue
        with ExitStack() as stack, ExitStack() as reserved:
            try:
                for p in ports:
                    if locks is not None:
                        lock = reserved.enter_context((cache / f"lan-{p}.lock").open("a"))
                        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    sock = stack.enter_context(socket.socket(socket.AF_INET, socket.SOCK_DGRAM))
                    sock.bind(("", p))
            except OSError:
                continue
            if locks is not None:
                locks.enter_context(reserved.pop_all())
            return port
    raise RuntimeError("隔离测试端口已占用。No free LAN port group.")


def source_settings(run):
    cluster = run.resolve() / "state/DoNotStarveTogether/WickerTest"
    master = cluster / "Master"
    config = configparser.ConfigParser(interpolation=None)
    shard = configparser.ConfigParser(interpolation=None)
    overrides = master / "modoverrides.lua"
    files = [cluster / "cluster.ini", master / "server.ini", overrides, master / "save"]
    if any(path.resolve() != path for path in files) or not all(path.exists() for path in files):
        raise RuntimeError(f"请选择隔离运行目录。Expected a saved isolated run at {run}")
    config.read(files[0])
    shard.read(files[1])
    paired = config.getboolean("SHARD", "shard_enabled", fallback=False)
    allowed = {master, cluster / "Caves"} if paired else {master}
    if paired:
        caves = cluster / "Caves"
        required = [caves / "server.ini", caves / "modoverrides.lua", caves / "save"]
        if not all(p.exists() and p.resolve() == p for p in required):
            raise RuntimeError(f"Missing isolated Caves shard at {cluster}")
        cave_config = configparser.ConfigParser(interpolation=None)
        cave_config.read(required[0])
        if (cave_config.getboolean("SHARD", "is_master", fallback=True)
                or not cave_config.get("SHARD", "id", fallback="").isdigit()
                or not re.search(r'\bautonomous_wickerbottom\s*=\s*\{\s*enabled\s*=\s*true\b', required[1].read_text())):
            raise RuntimeError(f"Invalid isolated Caves shard at {cluster}")
    if not (config.getboolean("NETWORK", "lan_only_cluster", fallback=False)
            and config.getboolean("NETWORK", "offline_cluster", fallback=False)
            and shard.getboolean("SHARD", "is_master", fallback=False)
            and not (cluster / "cluster_token.txt").exists()
            and all(p in allowed for p in cluster.iterdir() if (p / "save").exists() or (p / "server.ini").exists())
            and re.search(r'\bautonomous_wickerbottom\s*=\s*\{\s*enabled\s*=\s*true\b', overrides.read_text())):
        raise RuntimeError(f"需要隔离的测试服。Expected a Wickerbottom offline LAN run at {run}")
    port = shard.getint("NETWORK", "server_port")
    if not 10998 <= port <= 11018:
        raise RuntimeError(f"Expected an isolated LAN port at {master}")
    return master / "save", port, shard.getboolean("ACCOUNT", "encode_user_path", fallback=True)


def snapshot_inventory(save):
    """Fingerprint the active session, including each user's independent generations."""
    entries = {}

    def add(path):
        info = path.lstat()
        if not stat.S_ISREG(info.st_mode) or info.st_size == 0:
            raise ValueError(f"Empty or invalid snapshot file: {path}")
        entries[path.relative_to(save)] = (info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns)

    index = save / "shardindex"
    add(index)
    match = re.search(rb'\bsession_id\s*=\s*"([A-Fa-f0-9]{16})"', index.read_bytes())
    if not match:
        raise ValueError(f"Missing active session in {index}")
    session = match[1].decode()
    if (save / "shardindex_time").exists():
        add(save / "shardindex_time")
    directory = save / "session" / session
    if directory.resolve() != directory:
        raise ValueError(f"Linked session directory: {directory}")
    latest = None
    for folder in [directory, *(p for p in directory.iterdir() if p.is_dir())]:
        if folder.is_symlink():
            raise ValueError(f"Linked player directory: {folder}")
        numbers, metadata = set(), set()
        for item in folder.iterdir():
            m = re.fullmatch(r"(\d{10})(\.meta)?", item.name)
            if m:
                add(item)
                (metadata if m[2] else numbers).add(m[1])
        if metadata != numbers:
            raise ValueError(f"Incomplete snapshot or metadata in {folder}")
        if folder == directory and numbers:
            latest = max(numbers)
    if latest is None:
        raise ValueError(f"No committed world snapshot in {directory}")
    return session, latest, entries


def validate_snapshot(save, session, generation):
    directory = save / "session" / session
    world = (directory / generation).read_bytes().rstrip(b"\0\r\n ")
    if not (world.startswith(b"local savedata = {}") and world.endswith(b"return savedata")
            and b'savedata["map"]' in world and b'savedata["meta"]' in world
            and re.search(rb'\bsession_identifier\s*=\s*"' + session.encode() + b'"', world)):
        raise ValueError(f"Damaged world or mismatched session: {directory / generation}")
    meta = (directory / (generation + ".meta")).read_bytes().rstrip(b"\0\r\n ")
    if not (meta.startswith(b"return {") and meta.endswith(b"}") and b"clock=" in meta):
        raise ValueError(f"Invalid world metadata for {generation}")
    for user in directory.iterdir():
        if user.is_dir():
            versions = sorted(p for p in user.iterdir() if p.suffix == "")
            if versions:
                latest = versions[-1]
                character = re.search(rb'\bcharacter\s*=\s*"([a-z0-9_]+)"', latest.with_suffix(".meta").read_bytes())
                if not character or not re.search(rb'\bprefab\s*=\s*"' + character[1] + b'"', latest.read_bytes()):
                    raise ValueError(f"Invalid saved character at {latest}")


def prepare_saved_world(source_run, dest_run):
    save, _, _ = source_settings(source_run)
    sources = {save: dest_run.resolve() / "restored-save"}
    caves = save.parents[1] / "Caves/save"
    if caves.is_dir():
        sources[caves] = dest_run.resolve() / "restored-caves"
    if source_run.resolve() == dest_run.resolve() or source_run.resolve() in dest_run.resolve().parents or any(t.exists() or t.is_symlink() for t in sources.values()):
        raise RuntimeError("副本需要独立的新目录。Choose a fresh, separate destination.")
    for attempt in range(5):
        try:
            with tempfile.TemporaryDirectory(dir=dest_run) as tmp:
                snapshots = {src: snapshot_inventory(src) for src in sources}
                for src, (session, generation, before) in snapshots.items():
                    stage = Path(tmp) / sources[src].name
                    for relative in before:
                        out = stage / relative
                        out.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(src / relative, out)
                    validate_snapshot(stage, session, generation)
                if snapshots != {src: snapshot_inventory(src) for src in sources}:
                    raise ValueError("Source snapshot changed during copy")
                for target in sources.values():
                    (Path(tmp) / target.name).rename(target)
                return snapshots[save][:2]
        except (FileNotFoundError, ValueError) as exc:
            if attempt == 4:
                raise RuntimeError(f"没有稳定完整的存档。No consistent saved snapshot at {save}: {exc}") from exc
            time.sleep(.3)


def dedicated_bundle(app, run):
    # Give the headless process its own identity and mods directory so macOS
    # can run the stock Steam client alongside it.
    contents = app / "Contents"
    private = run / "WickerDedicated.app/Contents"
    (private / "MacOS").mkdir(parents=True)
    (private / "mods").mkdir()
    (private / "Resources").symlink_to(contents / "Resources", target_is_directory=True)
    # The private headless app has a different signing identity. Keep
    # matching local copies of its dependencies. Never sign a Steam link.
    libraries = private / "Library"
    shutil.copytree(contents / "Library", libraries, symlinks=False)
    for library in libraries.glob("*.dylib"):
        subprocess.run(["codesign", "--force", "--sign", "-", str(library)], check=True)
    # DST resolves ../mods from data. Share the assets inside that directory.
    (private / "data").mkdir()
    for source in (contents / "data").iterdir():
        (private / "data" / source.name).symlink_to(source, target_is_directory=source.is_dir())
    for binary in (DEDICATED, "dst_crashreporter"):
        shutil.copy2(contents / "MacOS" / binary, private / "MacOS" / binary)
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    info.update(CFBundleIdentifier="local.dst.wickerdedicated", CFBundleName="WickerDedicated",
                CFBundleExecutable=DEDICATED, LSBackgroundOnly=True)
    (private / "Info.plist").write_bytes(plistlib.dumps(info))
    (private / "mods/modsettings.lua").touch()
    subprocess.run(["codesign", "--force", "--sign", "-", str(private.parent)], check=True)
    return private.parent


def command(process, lua):
    process.stdin.write(lua + "\n")
    process.stdin.flush()


def send_script(process, source):
    # The native console accepts one short statement per line.
    command(process, 'WICKER_TEST_SCRIPT = ""')
    for line in source.splitlines():
        command(process, "WICKER_TEST_SCRIPT = WICKER_TEST_SCRIPT .. " + json.dumps(line + "\n"))
    command(process, 'assert(loadstring(WICKER_TEST_SCRIPT))(); WICKER_TEST_SCRIPT = nil')


def close_observer(process):
    if process.poll() is None:
        try:
            command(process, "RequestShutdown()")
            process.wait(timeout=8)
        except (BrokenPipeError, subprocess.TimeoutExpired):
            if process.poll() is None:
                process.terminate()
                process.wait(timeout=10)
    process.stdin.close()


def contents(path):
    return path.read_text(errors="replace") if path.is_file() else ""


def wait_for(server, path, pattern, timeout, offset=0, client=None, reject=None):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        data = contents(path)[offset:]
        if client is not None and client.poll() is not None:
            raise RuntimeError(f"客户端已退出。Client exited. {path}")
        if server is not None and server.poll() is not None:
            raise RuntimeError(f"测试服务器已退出。Server exited. {path}")
        if re.search(r"^(?:\[[\d:]+\]: )?(?:\[WickerTest\] ERROR|LUA ERROR|\[Wickerbot\] FAIL)", data, re.M):
            raise RuntimeError(f"游戏报告错误。See {path}")
        if reject and re.search(reject, data, re.M):
            raise RuntimeError(f"存档加载失败。Game did not restore the requested snapshot. {path}")
        result = re.search(pattern, data, re.M)
        if result:
            return result
        time.sleep(0.3)
    raise RuntimeError(f"等待超时。Timed out waiting for {pattern} in {path}")


def stop_server(server, grace=15):
    if server.poll() is None:
        try:
            server.stdin.write("if TheWorld and TheWorld._wickerPerformance then TheWorld._wickerPerformance:Flush() end\nc_shutdown(true)\n")
            server.stdin.flush()
            server.wait(timeout=grace)
        except (BrokenPipeError, subprocess.TimeoutExpired):
            if server.poll() is None:
                try:
                    os.killpg(server.pid, signal.SIGTERM)
                except ProcessLookupError:
                    return
                try:
                    server.wait(timeout=15)
                except subprocess.TimeoutExpired:
                    server.kill()
                    server.wait()


def write_observer_ticket(path, message):
    # The uncompressed native persistent-string header is also used by
    # shardindex_time. Rename so the simulator sees a complete request.
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as writer:
        tmp = Path(writer.name)
        try:
            writer.write(b"KLEI     1 " + message.encode("ascii"))
            writer.flush()
            tmp.replace(path)
        finally:
            tmp.unlink(missing_ok=True)


def start_observer_ticket(run):
    save, _, _ = source_settings(run)
    temp = save / "server_temp"
    if temp.resolve() != temp:
        raise RuntimeError(f"Invalid isolated server temp directory: {temp}")
    temp.mkdir(exist_ok=True)
    path = temp / "wicker_test_observer"
    token = secrets.token_hex(16)
    write_observer_ticket(path, f"wait {token}")
    return path, token


def remove_observer_ticket(path, token):
    if path.is_file() and token.encode() in path.read_bytes().split():
        path.unlink(missing_ok=True)


def register_observer(server, process, log, marker, ticket):
    path, token = ticket
    identity = wait_for(server, log, marker + r"OBSERVER_ID ([1-9]\d*) ([A-Za-z0-9_-]{1,96})\s*$", 15, client=process)
    master_log = path.parents[2] / "server_log.txt"
    before = len(contents(master_log))
    write_observer_ticket(path, f"grant {token} {identity[1]} {identity[2]}")
    wait_for(server, master_log, marker + rf"OBSERVER_PROTECTED {identity[1]} {token}\s*$", 25, offset=before, client=process)
    remove_observer_ticket(*ticket)
    print("本局测试威尔逊已无敌 / Test Wilson protected")


def join(stack, server, app, run, profile, port, cluster, survivor, reconnect=False, allow_saved=False, manual=False):
    if subprocess.run(["pgrep", "-f", r"^.*[/]steamapps/common/Don't Starve Together/.*[/]dontstarve_steam( |$)"]).returncode == 0:
        raise RuntimeError("Steam game running. Use --headless to avoid a second Steam client.")
    # The guide uses a networked prefab and client action picker. A raw local
    # server mod has no Workshop ID from which Steam could fetch this copy.
    source = PROJECT / "autonomous_wickerbottom"
    link = app / "Contents/mods" / source.name
    # macOS may refuse writes inside the app bundle (App Management), so
    # reuse a link that already points at this checkout.
    if link.is_symlink() and link.resolve() == source.resolve():
        pass
    else:
        link.parent.mkdir(parents=True, exist_ok=True)
        try:
            link.symlink_to(source, target_is_directory=True)
        except FileExistsError:
            if link.resolve() != source.resolve():
                raise RuntimeError(f"同名模组已占用客户端目录。Another installation occupies {link}")
    log = profile / "DoNotStarveTogether/client_log.txt"
    if log.is_file():
        log.rename(run / f"client-before-join-{time.time_ns()}.log")
    binary = app / "Contents/MacOS" / GAME
    ticket = start_observer_ticket(run) if survivor == "wilson" else None
    if ticket:
        stack.callback(remove_observer_ticket, *ticket)
    with (run / "observer-console.log").open("a") as output:
        process = subprocess.Popen([str(binary), "-persistent_storage_root", str(profile),
                                    "-conf_dir", "DoNotStarveTogether", "-offline", "-console",
                                    "+connect", f"127.0.0.1:{port}"], cwd=binary.parent,
                                   env=dict(os.environ, SteamAppId="322330", SteamGameId="322330"),
                                   stdin=subprocess.PIPE, stdout=output, stderr=output, text=True,
                                   start_new_session=True)
    stack.callback(close_observer, process)
    wait_for(server, log, r"^\[[\d:]+\]: ReceiveResumeNotification", 150, client=process)
    # The game's stdin console takes one Lua statement per line. Send the
    # source in short strings to fit its native line buffer.
    source = (PROJECT / "playtest/observe.lua").read_text()
    script = f"local cluster, survivor = {json.dumps(cluster)}, {json.dumps(survivor)}\nlocal manual = {str(manual).lower()}\n" + source
    send_script(process, script)
    marker = r"^\[[\d:]+\]: \[WickerTest\] "
    wait_for(server, log, marker + "IN_WORLD " + survivor + r"\b", 45, client=process)
    if ticket:
        register_observer(server, process, log, marker, ticket)
    if reconnect is None:
        return process, None
    replica = wait_for(server, log, marker + r"REPLICA (\d+)", 35, client=process)[1]
    selected = re.search(marker + "SELECT " + survivor + r"\b", contents(log), re.M)
    if not allow_saved and bool(selected) == reconnect:
        raise RuntimeError(f"选角或恢复结果与预期不符。Unexpected lobby path. {log}")
    print(f"{'首次自动选角 / Selected' if selected else '已恢复角色 / Restored'} {survivor}, Wickerbottom #{replica}")
    return process, replica


def observer_profile(run):
    profile = run / "observer"
    profile.mkdir(exist_ok=True)
    # This preference is per Steam user even in an offline LAN session.
    users = {p.name for folder in (STEAM / "userdata", KLEI / "DoNotStarveTogether")
             if folder.exists() for p in folder.iterdir() if p.name.isdigit()}
    logins = STEAM / "config/loginusers.vdf"
    if logins.is_file():
        users.update(str(int(uid) & 0xffffffff) for uid in
                     re.findall(r'"(\d{17})"\s*\{', logins.read_text()))
    for user in users:
        config = profile / "DoNotStarveTogether" / user
        config.mkdir(parents=True, exist_ok=True)
        (config / "client.ini").write_text("[MISC]\nconsole_enabled = true\nwarn_mods_enabled = false\n")
    accepted = KLEI / "Agreements/DoNotStarveTogether"
    if accepted.is_dir() and not (profile / "Agreements/DoNotStarveTogether").exists():
        shutil.copytree(accepted, profile / "Agreements/DoNotStarveTogether")
    if subprocess.run(["pgrep", "-qx", "steam_osx"]).returncode:
        subprocess.run(["open", "-g", "-a", "Steam"], check=True)
    return profile


def wait_for_player_exit(client, server=None):
    """A launcher without a terminal stays with the game until its window closes."""
    while client.poll() is None and (server is None or server.poll() is None):
        time.sleep(1)


def attach(opts, cleanup):
    run = opts.attach.resolve()
    state = run / "state/DoNotStarveTogether/WickerTest"
    config = configparser.ConfigParser(interpolation=None)
    config.read([state / "cluster.ini", state / "Master/server.ini"])
    if not (config.getboolean("NETWORK", "lan_only_cluster", fallback=False) and
            config.getboolean("NETWORK", "offline_cluster", fallback=False)):
        raise RuntimeError(f"请选择隔离测试运行目录。Expected an offline LAN test run at {state}")
    port = config.getint("NETWORK", "server_port")
    cluster = config.get("NETWORK", "cluster_name")
    profile = observer_profile(run)
    client, _ = join(cleanup, None, installed_game(), run, profile, port, cluster, opts.character, reconnect=None)
    print("观察者已加入。按 q 关闭观察者。Observer connected. Enter q to leave the running server.")
    while client.poll() is None:
        if select.select([sys.stdin], [], [], 1)[0]:
            line = sys.stdin.readline()
            if not line:
                wait_for_player_exit(client)
                return
            if line.strip().lower() == "q":
                return


def launch(opts):
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    with ExitStack() as cleanup:
        if not opts.from_save:
            lock = cleanup.enter_context((cache / "launcher.lock").open("a"))
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                print("测试已在运行。在原窗口输入 r 并回车即可重连。Already running. Enter r in its terminal to rejoin.")
                return
        if opts.attach:
            return attach(opts, cleanup)
        exclude = set()
        cave_id = "2"
        encode_users = True
        if opts.from_save:
            previous, source_port, encode_users = source_settings(opts.from_save)
            exclude.update(range(source_port, source_port + 3))
            previous_cave = previous.parents[1] / "Caves/server.ini"
            if previous_cave.is_file():
                config = configparser.ConfigParser(interpolation=None)
                config.read(previous_cave)
                cave_id = config["SHARD"]["id"]
                previous_port = config.getint("NETWORK", "server_port")
                exclude.update(range(previous_port, previous_port + 3))
        port = free_port(exclude, cleanup, cache)
        exclude.update(range(port, port + 3))
        cave_port = free_port(exclude, cleanup, cache, use_requested=False)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
            probe.bind(("127.0.0.1", 0))
            link_port = probe.getsockname()[1]
        run = Path(tempfile.mkdtemp(prefix="dst-wicker-playtest-", dir="/tmp"))
        restore = prepare_saved_world(opts.from_save, run) if opts.from_save else None
        app = installed_game()
        print(f"测试目录 / Test run  {run}\n性能记录 / Metrics  {run / 'performance.jsonl'}\nLAN  127.0.0.1:{port}")
        cluster = "Wickerbottom Test " + run.name.split("-")[-1]
        dedicated = dedicated_bundle(app, run)
        # A real save keeps its own base: no fixture home, and she is summoned
        # at its busiest camp the way the survival trials start.
        fixtureless = opts.manual_summon or opts.real_home
        env = dict(os.environ, DST_APP=str(dedicated), DST_TEST_PORT=str(port),
                   DST_TEST_CAVE_PORT=str(cave_port), DST_TEST_LINK_PORT=str(link_port),
                   DST_TEST_LINK_KEY=secrets.token_hex(24), DST_TEST_CAVE_ID=cave_id,
                   DST_TEST_MODE="forage" if fixtureless else "home", DST_TEST_CLUSTER_NAME=cluster,
                   DST_TEST_AUTO_SUMMON="false" if fixtureless else "true",
                   DST_TEST_LEARNING="true",
                   DST_TEST_ENCODE_USERS=str(encode_users).lower())
        console = cleanup.enter_context((run / "console.log").open("w"))
        args = [str(PROJECT / "run-isolated.sh"), str(run)]
        if restore:
            args.append("--prepared-save")
        server = subprocess.Popen(args, env=env,
                                  stdin=subprocess.PIPE, stdout=console, stderr=console, text=True,
                                  start_new_session=True)
        cleanup.callback(stop_server, server)
        wait_for(server, run / "console.log", r"^Test root:", 15)
        binary = dedicated / "Contents/MacOS" / DEDICATED
        cave_output = cleanup.enter_context((run / "caves-console.log").open("w"))
        caves = subprocess.Popen([str(binary), "-offline", "-skip_update_server_mods",
                                  "-persistent_storage_root", str(run / "state"), "-conf_dir", "DoNotStarveTogether",
                                  "-cluster", "WickerTest", "-shard", "Caves", "-ugc_directory", str(run / "ugc-caves")],
                                 cwd=binary.parent, env=env, stdin=subprocess.PIPE, stdout=cave_output,
                                 stderr=cave_output, text=True, start_new_session=True)
        cleanup.callback(stop_server, caves)
        serverlog = run / "state/DoNotStarveTogether/WickerTest/Master/server_log.txt"
        rejected = r"running worldgen_main\.lua|Corrupt Save file|ShardIndex:GetSaveData.*(?:failed|empty|NIL)"
        if restore:
            session, generation = restore
            rejected += rf"|^\[[\d:]+\]: Loading world: (?!session/{session}/{generation}\s*$)"
            wait_for(server, serverlog, rf"^\[[\d:]+\]: Loading world: session/{session}/{generation}\s*$",
                     150, reject=rejected)
        startup = r"Telling Client our new session identifier" if opts.manual_summon else r"\[Wickerbot\] TEST_HOME position="
        if not opts.real_home:
            wait_for(server, serverlog, startup, 150, reject=rejected if restore else None)
        wait_for(caves, serverlog, r"World .*\(Caves\) is now connected", 210)
        print("洞穴已连接 / Caves connected")
        if restore:
            print(f"已加载独立副本 / Loaded snapshot  {session}/{generation}")
        if opts.real_home:
            send_script(server, (PROJECT / "playtest/training/resident.lua").read_text())
        profile = None if opts.headless else observer_profile(run)
        if opts.headless:
            # Servers and console only: she keeps house without a player, and
            # c LUA lines reach the master shard.
            client = bot = None
            print("无客户端运行 / Headless: no client. c LUA 发送服务器命令，q 保存退出。c LUA for server Lua, q to quit.")
        else:
            client, bot = join(cleanup, server, app, run, profile, port, cluster, opts.character,
                               reconnect=None if opts.manual_summon else False, allow_saved=bool(restore), manual=opts.manual_summon)
        if opts.manual_summon:
            fixture = PROJECT / "playtest/fixtures/manual_field.lua"
            send_script(server, fixture.read_text())
            send_script(client, """
local checks, task = 0, nil
task = ThePlayer:DoPeriodicTask(.5,function(player)
    local inv = player.replica.inventory
    local _, paper = inv:Has("wicker_summoning_papyrus", 1)
    local _, guide = inv:Has("wicker_command_quill", 1)
    if paper == 1 and guide == 1 then
        print("[ManualField] CLIENT_KIT " .. player.prefab .. " paper=1 guide=1")
        task:Cancel()
    else
        checks = checks + 1
        if checks >= 120 then task:Cancel() end
    end
end)
""")
            # Let the player take over immediately. A missing fixture receipt
            # must not close a playable client or trigger another join.
            print("手动召唤模式 / Manual summoning. Close the game window when finished.")
            while client.poll() is None and server.poll() is None:
                if select.select([sys.stdin], [], [], 1)[0]:
                    line = sys.stdin.readline()
                    if not line:
                        wait_for_player_exit(client, server)
                        break
                    if line.strip() == "setup":
                        send_script(server, fixture.read_text())
            return
        connected = len(contents(serverlog))

        def rejoin():
            nonlocal client, connected
            close_observer(client)
            wait_for(server, serverlog, r"SendUserDisconnect for '[^']+'", 35, offset=connected)
            wait_for(server, serverlog, r"Serializing user:", 35, offset=connected)
            resume_start = len(contents(serverlog))
            client, current = join(cleanup, server, app, run, profile, port, cluster,
                                   opts.character, reconnect=True)
            wait_for(server, serverlog, r"Spawning player at: \[Load\]", 10, offset=resume_start)
            connected = len(contents(serverlog))
            if current != bot:
                raise RuntimeError("重连后机器人 ID 改变。Bot replica ID changed on rejoin.")

        if opts.check_reconnect:
            def verify_scene():
                log = profile / "DoNotStarveTogether/client_log.txt"
                marker = r"^\[[\d:]+\]: \[WickerTest\] "
                wait_for(server, log, marker + "MOVED ", 45, client=client)
                wait_for(server, log, marker + r"ANIMATION (build_loop|pickup|give)\b", 75, client=client)
                wait_for(server, serverlog, r"\[Wickerbot\] HOUSEWORK (PICK|GIVE|HARVEST) \w+ succeeded",
                         45, offset=connected, client=client)
                print("已核对位移、客户端动画和家务动作。Movement, animation and housework confirmed.")

            verify_scene()
            rejoin()
            verify_scene()
            return
        report = cleanup.enter_context(serverlog.open(errors="replace"))
        report.seek(0, os.SEEK_END)
        print("s 湿冷返程遇袭，s ghost 死亡复活，s dusk_torch 制火把过夜，s werepig 疯猪产肥，s rain_gear 普通伞与矿工帽，s rain_eyebrella 眼球伞与提灯，s home_forage 家园缺粮外出觅食，m 名称 标记，c LUA 发送一行服务器命令，r 重连，q 保存退出。"
              "Enter s for a wet return, s ghost for revival, s dusk_torch for overnight light, s werepig for manure, s rain_gear for umbrella and miner hat, s rain_eyebrella for eyebrella and lantern, s home_forage for a hungry foraging trip, m NAME to mark, c LUA for one line of server Lua, r to rejoin, q to quit.")
        while server.poll() is None:
            for event in report.readlines():
                if re.match(r"^(?:\[[\d:]+\]: )?\[WickerScenario\]", event):
                    print(event.rstrip())
            if select.select([sys.stdin], [], [], 1)[0]:
                line = sys.stdin.readline()
                if not line:
                    if client:
                        wait_for_player_exit(client, server)
                    if server.poll() is not None:
                        break
                    return
                if line.strip().lower() == "q":
                    return
                if line.strip().lower() == "r" and client:
                    rejoin()
                elif line.strip().lower().split()[:1] == ["s"]:
                    args = line.strip().lower().split()[1:]
                    if len(args) > 1 or args and args[0] not in SCENARIOS:
                        print("可用场景 / Scenarios: s, " + ", ".join("s " + name for name in SCENARIOS))
                    else:
                        command(server, scenario_command(args[0] if args else "wet_return"))
                elif line.strip().lower().startswith("c "):
                    # One line of server Lua, for probes in a disposable test world.
                    command(server, line.strip()[2:])
                elif line.strip().lower().startswith("m "):
                    label = line.strip()[2:].strip()
                    if 1 <= len(label) <= 40 and all(ch.isalnum() or ch in " _-." for ch in label):
                        command(server, "TheWorld._wickerPerformance:Mark(" + json.dumps(label, ensure_ascii=False) + ")")
                        print(f"场景标记已发送 / Scenario marker sent  {label}")
                    else:
                        print("场景名限 1–40 个字母、数字、空格或 _-.。Use 1–40 letters, digits, spaces, underscores, dashes or dots.")
        raise RuntimeError(f"测试服已退出。See {serverlog}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--character", default="wilson", type=str.lower, help="stock survivor prefab")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--manual-summon", action="store_true", help="open a fresh field with Wilson, a Singularity and a Guide")
    mode.add_argument("--attach", type=Path, metavar="RUN", help="join an existing isolated LAN world using its run directory")
    mode.add_argument("--from-save", type=Path, metavar="RUN", help="cold-load a copy of an isolated save on a separate LAN port")
    parser.add_argument("--headless", action="store_true",
                        help="run the servers and console without joining a client")
    parser.add_argument("--real-home", action="store_true",
                        help="with --from-save: summon her at the save's own camp instead of building the test home")
    parser.add_argument("--check-reconnect", action="store_true", help="verify first join and reconnect, then exit")
    parser.add_argument("--scenario-command", choices=SCENARIOS, help="print a one-line command for a running offline test server")
    options = parser.parse_args()
    if options.manual_summon and (options.character != "wilson" or options.check_reconnect):
        parser.error("--manual-summon uses Wilson and leaves the window open")
    if options.headless and (options.manual_summon or options.check_reconnect or options.attach):
        parser.error("--headless runs a fresh or saved world without a client")
    if options.real_home and not options.from_save:
        parser.error("--real-home needs --from-save")
    if options.attach and options.check_reconnect:
        parser.error("--check-reconnect works with a fresh run or --from-save, not --attach")
    if options.scenario_command:
        print(scenario_command(options.scenario_command))
        sys.exit(0)
    if not re.fullmatch("[a-z][a-z0-9_]{0,38}", options.character):
        parser.error("Invalid character prefab")
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    signal.signal(signal.SIGHUP, lambda *_: sys.exit(129))
    try:
        launch(options)
    except KeyboardInterrupt:
        sys.exit(130)
    except (OSError, ValueError, configparser.Error, RuntimeError, subprocess.SubprocessError) as exc:
        sys.exit(str(exc))
