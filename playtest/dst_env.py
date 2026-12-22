"""Offline, headless native DST simulation. Independent of bot mods."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack, contextmanager
from pathlib import Path
import re
import subprocess, shutil, tempfile, time, os, json, select
from collections import deque

try:
    from orjson import loads as decode_observation
except ImportError:
    decode_observation = json.loads

from launch import free_port, command
from dst_host import prepare
from train import SETS, DATA, CLUSTER, check_baseline, ephemeral_port, WORLDS


NAMED = re.compile(r"(?:(?:craft|equip|eat):[a-z0-9_]{1,60}|scene:(?:[0-9]|1[0-9]|2[0-3]):(?:CHOP|MINE|DIG|HAMMER|PICK|PICKUP|MIGRATE))")


def dispose(proc):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
    proc.stdin.close()


@contextmanager
def native(world="wild-dev", paired=False):
    if world not in SETS["development"]:
        raise ValueError(world)
    check_baseline(world)
    with ExitStack() as stack:
        root = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="dst-env-")))
        binary, prefix, cache, child_env = prepare(root)
        cache.mkdir(parents=True, exist_ok=True)
        cluster = root / CLUSTER
        cluster.mkdir(parents=True)
        link = ""
        if paired:
            link = (
                "bind_ip = 127.0.0.1\nmaster_ip = 127.0.0.1\n"
                f"master_port = {ephemeral_port(stack,cache)}\ncluster_key = {os.urandom(24).hex()}\n"
            )
        (cluster / "cluster.ini").write_text(
            "[GAMEPLAY]\ngame_mode = survival\nmax_players = 1\npause_when_empty = false\n"
            "[NETWORK]\ncluster_name = LocalSim\nlan_only_cluster = true\noffline_cluster = true\n"
            f"cluster_password = {os.urandom(16).hex()}\n[SHARD]\n"
            f"shard_enabled = {str(paired).lower()}\n{link}[MISC]\nconsole_enabled = true\n"
        )
        procs = {}
        for shard in (("Master", "Caves") if paired else ("Master",)):
            port = free_port(locks=stack, cache=cache, use_requested=False, span=1)
            base = cluster / shard
            base.mkdir()
            (base / "server_log.txt").symlink_to(os.devnull)
            shutil.copytree(DATA / "worlds" / world / shard / "save", base / "save")
            role = "is_master = true" if shard == "Master" else (
                f"is_master = false\nname = Caves\nid = {WORLDS[world]['cave_id']}"
            )
            (base / "server.ini").write_text(
                f"[SHARD]\n{role}\n[NETWORK]\nserver_port = {port}\n"
                f"[STEAM]\nmaster_server_port = {ephemeral_port(stack,cache)}\n"
                f"authentication_port = {ephemeral_port(stack,cache)}\n"
            )
            (base / "modoverrides.lua").write_text("return {}\n")
            ugc = root / ("ugc-" + shard)
            ugc.mkdir()
            proc = subprocess.Popen(
                [
                    *prefix,
                    "-offline",
                    "-skip_update_server_mods",
                    "-persistent_storage_root",
                    str(root / "state"),
                    "-conf_dir",
                    "DoNotStarveTogether",
                    "-cluster",
                    "WickerTraining",
                    "-shard",
                    shard,
                    "-ugc_directory",
                    str(ugc),
                ],
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                cwd=binary.parent,
                env=child_env,
                text=True,
                start_new_session=True,
            )
            stack.callback(proc.stdout.close)
            stack.callback(dispose, proc)
            procs[shard] = proc
        yield procs, binary.parent.parent / "data"


class Environment:
    def __init__(self, world="wild-dev", speed=128, full=True, *, check_codec=False, paired=False, shard="Master"):
        if type(speed) is not int or not 1 <= speed <= 512:
            raise ValueError(speed)
        if shard not in ("Master", "Caves") or (shard == "Caves" and not paired):
            raise ValueError("Caves requires a paired world")
        self.paired, self.shard, self.peer = paired, shard, None
        self.world, self.speed = world, speed
        self.full = bool(full)
        self.check_codec = bool(check_codec)
        self.stack = None

    def __enter__(self):
        self.reset()
        return self

    def __exit__(self, *args):
        self.close()

    def close(self):
        if self.stack:
            self.stack.close()
            self.stack = None

    def reset(self):
        self.close()
        self.stack = ExitStack()
        try:
            procs, data = self.stack.enter_context(native(self.world, self.paired))
            self.peer = None
            if self.paired:
                other = "Caves" if self.shard == "Master" else "Master"
                self.peer = Environment(self.world, self.speed, self.full, paired=True, shard=other, check_codec=self.check_codec)
                self.peer.stack = self.stack.enter_context(ExitStack())
                # Drain both stdout pipes while the servers negotiate the link.
                with ThreadPoolExecutor(2) as pool:
                    peer = pool.submit(self.peer._connect, procs[other])
                    self._connect(procs[self.shard])
                    peer.result()
                self.peer._attach(data, active=False)
            else:
                self._connect(procs[self.shard])
            self._attach(data, active=True)
            if self.peer:
                self.peer.state = self.peer._receive()
            self.state = self._receive()
            self._merge()
            return self.state
        except BaseException:
            self.close()
            raise

    def _connect(self, proc):
        self.proc = proc
        self.buf = b""
        self._readable = False
        self.tail = deque(maxlen=45)
        self.lines = self._lines()
        sid = WORLDS[self.world]["shards"][self.shard]["session"]
        self.deadline = time.monotonic() + 65
        loaded = False
        marker = b"Validating portal"
        if self.paired:
            marker = b"(Caves) is now connected" if self.shard == "Master" else b"(Master) is now connected"
        for line in self.lines:
            if b"Begin Session: " in line:
                if not line.endswith(sid.encode()):
                    raise RuntimeError(line)
                loaded = True
            if loaded and marker in line:
                break

    def _script(self):
        return Path(__file__).with_suffix(".lua").read_text()

    def _attach(self, data, active):
        self.timeout = 12
        name = f"sim_{self.shard}.txt"
        path = data / name
        os.mkfifo(path, 0o600)
        self.request = os.open(path, os.O_RDWR | os.O_NONBLOCK)
        self.stack.callback(os.close, self.request)
        partner = ""
        if self.paired:
            partner = str(WORLDS[self.world]["cave_id"]) if self.shard == "Master" else "1"
            if not partner.isdigit():
                raise ValueError("non-numeric shard ID")
        command(self.proc, f'SIM_ACTIVE={str(active).lower()}; SIM_PEER="{partner}"; SIM_INPUT="{name}"; '
                f'SIM_CHECK={str(self.check_codec).lower()}; SIM_FULL={str(self.full).lower()}; '
                f'SIM_SPEED={self.speed}')
        # A single trusted bootstrap avoids echoing the script through two
        # finite pipe buffers while the controller is waiting for startup.
        script = f"step_{self.shard}.txt"
        # Use only the project's native lamp wake-up support, without
        # installing the bot mod, an AI controller, or workshop dependencies.
        src = Path(__file__).resolve().parents[1] / "autonomous_wickerbottom/scripts"
        gear = (src / "wicker_light_gear.lua").read_text()
        light = (src / "wicker_equipped_light.lua").read_text()
        support = (
            "local SimLight=(function()\n"
            "local function require(name) assert(name=='wicker_light_gear')\n"
            + gear + "\nend\n" + light + "\nend)()\n"
        )
        (data / script).write_text(support + self._script())
        command(self.proc, f'local f=assert(io.open("{script}","r")); local src=f:read("*a"); '
                'f:close(); assert(loadstring(src))()')
        self.pending = None
        self._migrating = False
        self._away = False
        self._record = bytearray()
        self._depart = None

    def _deliver(self, source):
        # Transfer data only. No world advances until both sides acknowledge.
        if source._depart["size"] != len(source._record) or not source._record:
            raise RuntimeError("incomplete migration record")
        view = memoryview(b"!" + bytes(source._record) + b"\n")
        deadline = time.monotonic()+self.timeout
        while view:
            if not select.select([], [self.request], [], max(0,deadline-time.monotonic()))[1]:
                raise TimeoutError("migration FIFO stalled")
            view = view[os.write(self.request, view):]
        arrived = self._receive()
        for k in ("tick","idx","prev"):
            if arrived[k] != self.state[k]:
                raise RuntimeError("arrival advanced the world")
        for key in ("inventory", "hand", "seq"):
            if arrived.get(key) != source._depart[key]:
                raise RuntimeError(("migration changed", key, source._depart[key], arrived.get(key)))
        values = dict(source._depart["vital"])
        if "fuel" in source._depart or "fuel" in arrived:
            values["fuel"] = source._depart["fuel"]
        for key, expected in values.items():
            if key not in arrived or not abs(arrived[key] - expected) < 1e-4:
                raise RuntimeError(("migration changed", key, expected, arrived.get(key)))
        if "fuel" in source._depart:
            arrived["departure_fuel"] = source._depart["fuel"]
        arrived["portal"] = source._depart["portal"]
        arrived["departure_vitals"] = source._depart["vital"]
        source._depart = None
        source._record.clear()
        self.state = arrived

    def _merge(self):
        if not self.peer:
            return
        primary, secondary = self, self.peer
        active, idle = (secondary,primary) if self._away else (primary,secondary)
        if active._depart:
            idle._deliver(active)
            self._away = not self._away
            active, idle = idle, active
        if (primary.state["idx"] != secondary.state["idx"]
                or idle.state.get("cave") != (idle.shard == "Caves")
                or "hp" not in active.state or "hp" in idle.state):
            raise RuntimeError("unexpected shard or player ownership")
        self.state = dict(active.state, shard=active.shard, peer=idle.state,
                          shard_tick=active.state["tick"], tick=primary.state["tick"],
                          prev=primary.state["prev"], sim=primary.state["sim"])

    def _lines(self):
        fd = self.proc.stdout.fileno()
        while True:
            if not self._readable and not select.select(
                [fd], [], [], max(0, self.deadline - time.monotonic())
            )[0]:
                raise TimeoutError(list(self.tail))
            self._readable = False
            chunk = os.read(fd, 65536)
            if not chunk:
                raise RuntimeError(list(self.tail))
            lines = (self.buf + chunk).split(b"\n")
            self.buf = lines.pop()
            for line in lines:
                if b": DST_REPLY{" not in line and b": DST_RECORD " not in line:
                    self.tail.append(line[-300:])
                if (b"LUA ERROR" in line or b": Corrupt Save file" in line
                        or (self.paired and b"A shard has disconnected" in line)):
                    raise RuntimeError(list(self.tail))
                yield line.strip()

    def _receive(self):
        self.deadline = time.monotonic() + self.timeout
        reference = None
        for line in self.lines:
            if b": DST_RECORD " in line:
                if not line.endswith(b"|"):
                    raise RuntimeError("truncated migration record")
                self._record.extend(line.split(b": DST_RECORD ",1)[1][:-1])
                if len(self._record) >= 1048576:
                    raise RuntimeError("oversized migration record")
                continue
            if b": DST_DEPART " in line:
                self._depart = json.loads(line.split(b": DST_DEPART ",1)[1])
                if self._depart["inventory"] == []:
                    self._depart["inventory"] = {}
                continue
            if self.check_codec and b": DST_REF{" in line:
                reference = json.loads(line.split(b"DST_REF", 1)[1])
            if b": DST_REPLY{" in line:
                state = decode_observation(line.split(b"DST_REPLY", 1)[1])
                if self.check_codec and "hp" in state and state["idx"] <= 800 and state != reference:
                    raise RuntimeError(("observation mismatch", state, reference))
                # Native Lua encodes a table with no keys as []. Death drops
                # carried items. Keep the public inventory a mapping even then.
                if state.get("inventory") == []:
                    state["inventory"] = {}
                self._observed_at = time.monotonic()
                return state

    def send(self, action=0, ticks=1, speed=None):
        """Submit one action. Multiple independent worlds can run before recv()."""
        if not self.stack or self.state["done"]:
            raise RuntimeError("reset required")
        if self.pending is not None:
            raise RuntimeError("previous action still pending")
        speed = self.speed if speed is None else speed
        numeric = type(action) is int and 0 <= action <= (33 if self.full else 9)
        named = self.full and type(action) is str and NAMED.fullmatch(action)
        if not (numeric or named) or type(ticks) is not int or type(speed) is not int or not (
            1 <= ticks <= 300 and 1 <= speed <= 512
        ):
            raise ValueError((action, ticks, speed))
        migrating = isinstance(action, str) and action.endswith(":MIGRATE")
        if self._migrating and action != 0:
            raise ValueError("continue the pending portal action with step(0)")
        if (migrating or self._migrating) and (ticks != 1 or not self.paired):
            raise ValueError("migration requires paired single-tick stepping")
        self._migrating = self._migrating or migrating
        try:
            if self.peer:
                self.peer.send(action if self._away else 0, ticks, speed)
                if self._away:
                    action = 0
            late = "!" if time.monotonic() - self._observed_at > .010 else ""
            os.write(self.request, f"{action} {ticks} {speed}{late}\n".encode())
        except BaseException:
            self.close()
            raise
        self.pending = (ticks, speed)

    def recv(self):
        if not self.stack or self.pending is None:
            raise RuntimeError("no pending action")
        ticks, speed = self.pending
        before = self.state["tick"]
        try:
            if self.peer:
                self.peer.recv()
            state = self._receive()
            if (
                state["tick"] != before + ticks
                or state["prev"] != before
                or state["idx"] != self.state["idx"] + 1
            ):
                raise RuntimeError((before, ticks, state, list(self.tail)))
            self.state = state
            self._merge()
        except BaseException:
            self.close()
            raise
        if self._migrating and self.state.get("receipt") != "pending":
            self._migrating = False
        self.pending = None
        self.speed = speed
        return self.state

    def step(self, action=0, ticks=1, speed=None):
        self.send(action, ticks, speed)
        return self.recv()


class VectorEnv:
    """Each index has its own native process, clock and reset boundary."""

    def __init__(self, count, **kwargs):
        if type(count) is not int or count < 1:
            raise ValueError(count)
        self.envs = [Environment(**kwargs) for _ in range(count)]

    def __enter__(self):
        with ExitStack() as stack:
            for e in self.envs:
                stack.enter_context(e)
            self.stack = stack.pop_all()
        return self

    def __exit__(self, *args):
        self.stack.close()

    def step(self, actions, ticks=1):
        if len(actions) != len(self.envs):
            raise ValueError("one action per world")
        if any(e.state["done"] for e in self.envs):
            raise RuntimeError("reset finished worlds before stepping")
        try:
            for e, a in zip(self.envs, actions):
                e.send(a, ticks)
            return [e.recv() for e in self.envs]
        except BaseException:
            self.stack.close()
            raise
