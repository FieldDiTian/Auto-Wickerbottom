"""Read-only checks on one DST shard at a time. No simulator or mod imports."""
from collections import Counter, deque
import json
import math
import re
from trial_lines import log_lines

from trial_report import STAMP, TASK, seconds, task_event


LOG = re.compile(STAMP + r"\[(Wickerbot|BulbQA|Training|ClimateCase|ChoresCase|Fault)\] (.*)$")
LUA_ERROR = re.compile(STAMP + r"(LUA ERROR.*|\[string .+?\]:\d+:.*)$")
FRAME = re.compile(r"^\s*(?:\.\./)?mods/autonomous_wickerbottom/([\w/.-]+\.lua:\d+) in ")
DEBUG = re.compile(r"^(D\d+ [a-z]\d+) (.*)$")
VERSION = re.compile(r"Autonomous Wickerbottom(?:\) Version:| )([0-9][\w.-]*)")
NO_PATH = re.compile(r"LONG_ROUTE none .* steps=0 .* to=(-?\d+,-?\d+)")
HOLD = re.compile(r"SAFETY override=(\S+)")
STALL = re.compile(r"TASK (\S+) stalled cause=(.+) failures=(\d+) hold=")
START = re.compile(r"accepted order for (\d+)$")
CLAIM = re.compile(r"order completed (\d+)/(\d+)$")
RECEIPT = re.compile(r"settled epoch=\d+ fridge=(\d+) carried=(\d+) stacks=((?:\d+(?:,\d+)*)?)$")
VITALS = ("sim", "scale", "day", "task", "hp", "hunger", "temperature", "head", "hand", "x", "z")
SIGNALS = ("TASK ", "FEEDBACK ", "INCIDENT ", "SAFETY ", "DECIDE ", "LONG_ROUTE ", "REPORT ", "RECORDER ")
REPORT = re.compile(r"REPORT (\S+) reason=([\w-]+) file=(wicker_report_\d\d\.json)$")
FAULTS = ("control", "remove-target", "relocate-target", "move-interrupt")


class Observer:
    """Keep the first trigger and bounded surrounding evidence for each incident."""

    def __init__(self, path):
        self.source = dict(path=str(path), versions=[], counts=Counter(), findings=[], deliveries=[], checks=[], markers=[])
        manifest = path.parent / "source.json"
        if path.name == "Master.log" and manifest.is_file():
            spec = json.loads(manifest.read_text())
            if spec.get("fault"):
                self.source["fault"] = dict(batch=spec.get("batch"), replica=spec.get("replica"),
                                             mode=spec["fault"], verdict="incomplete", stage="missing")
        self.counts = self.source["counts"]
        self.before = deque(maxlen=24)
        self.pending = []
        self.session = 0
        self.reset()

    def reset(self):
        self.session += 1
        self.now = None
        self.before.clear()
        self.pending.clear()
        self.sample = None
        self.gear_seen = self.gathered = False
        self.blocked = self.fertilized = None
        self.gear = deque(maxlen=12)
        self.route = self.destination = None
        self.switches = deque(maxlen=3)
        self.hold = self.last_clear = self.switch_issue = None
        self.active = {}
        self.traceback_until = 0
        self.stalls = {}
        self.delivery = None

    def flag(self, rule, **details):
        item = dict(rule=rule, session=self.session, trigger=self.entry,
                    before=[e for t, e in self.before if self.now is None or self.now-t <= 60],
                    after=[], sample=self.sample, **details)
        self.source["findings"].append(item)
        self.pending.append((self.now, item))
        return item

    def feed(self, line_no, line):
        line = line.rstrip()
        if line_no <= self.traceback_until and (frame := FRAME.match(line)):
            self.active["error"]["frame"] = frame[1]
            self.traceback_until = 0
            return
        match = LOG.match(line)
        if match:
            clock, now, channel, message = line[1:line.index("]")], seconds(match), match[4], match[5]
        elif (error := LUA_ERROR.match(line)):
            clock, now, channel, message = line[1:line.index("]")], seconds(error), "error", error[4]
        else:
            debug = DEBUG.match(line)
            if not debug:
                if "Autonomous Wickerbottom" in line:
                    version = VERSION.search(line)
                    if version and version[1] not in self.source["versions"]:
                        self.source["versions"].append(version[1])
                return
            clock, now, channel, message = debug[1], None, "Wickerbot", debug[2]
            if not message.startswith(SIGNALS):
                return
            # The rolling log has a day/phase bucket, not a seconds clock.
            line = "[00:00:00]: [Wickerbot] " + message
            self.source["coarse_clock"] = True
        clock_changed = (self.now is None) != (now is None)
        if (self.before and clock_changed) or (self.now is not None and now is not None and now < self.now):
            self.reset()
        self.now = now
        if channel == "Training":
            if message.startswith("SAMPLE "):
                try:
                    row = json.loads(message[7:])
                except ValueError:
                    return
                if isinstance(row, dict):
                    self.sample = {k: row[k] for k in VITALS if k in row} if row.get("resident") else None
            return
        if channel == "Wickerbot" and not message.startswith(SIGNALS):
            return
        self.entry = dict(line=line_no, clock=clock, text=message[:360])
        self.pending = [(t, item) for t, item in self.pending
                        if len(item["after"]) < 12 and (now is None or now-t <= 30)]
        for _, item in self.pending:
            item["after"].append(self.entry)
        if channel == "error":
            if "error" not in self.active:
                self.active["error"] = self.flag("runtime_error")
                self.traceback_until = line_no + 16
        elif channel == "Fault":
            self.fault(message)
        elif channel in ("ClimateCase", "ChoresCase"):
            if message.startswith("FAIL"):
                self.flag("fixture_failed", fixture=channel)
            elif channel == "ClimateCase" and message.startswith("PASS"):
                if self.gathered and re.search(r"collected\s+true\b", message):
                    self.source["checks"].append(dict(name="climate", line=line_no))
                self.gear_seen = self.gathered = False
            elif channel == "ChoresCase" and message.startswith("PASS safe pickup, same order fertilized"):
                if self.fertilized and self.blocked == self.fertilized:
                    self.source["checks"].append(dict(name="brightshade", line=line_no, run=self.blocked))
                self.blocked = self.fertilized = None
        elif channel == "BulbQA":
            self.bulbs(message)
        elif message.startswith("RECORDER "):
            self.flag("recorder_error")
        elif (marker := REPORT.fullmatch(message)):
            data = dict(id=marker[1], reason=marker[2], file=marker[3], line=line_no)
            self.source["markers"].append(data)
            if data["reason"] == "guide":
                self.flag("guide_report", marker=data)
        elif message.startswith("TASK "):
            task = TASK.match(line)
            if task:
                self.task(task)
            else:
                self.gear.clear()
                stall = STALL.match(message)
                if stall and int(stall[3]) >= 5:
                    key = stall[1], stall[2]
                    if key not in self.stalls:
                        self.stalls[key] = self.flag("stall", task=stall[1], reason=stall[2],
                                                     notices=0, peak_failures=0)
                    item = self.stalls[key]
                    item["notices"] += 1
                    item["peak_failures"] = max(int(stall[3]), item["peak_failures"])
        elif message.startswith("SAFETY "):
            self.safety(message)
        elif message.startswith("LONG_ROUTE "):
            self.route_result(message)
        elif message.startswith("INCIDENT death entity=wickerbottom "):
            self.counts["deaths"] += 1
            self.flag("death", **dict(re.findall(r"\b(cause|source|stimulus|task|action)=(\S+)", message)))
        self.before.append((now, self.entry))

    def fault(self, message):
        stage, _, raw = message.partition(" ")
        try:
            row = json.loads(raw)
        except ValueError:
            row = {}
        if not isinstance(row, dict):
            row = {}
        case = self.source.setdefault("fault", dict(batch=row.get("batch"), replica=row.get("replica"),
                                     mode=row.get("mode"), verdict="incomplete", stage="missing"))
        if case["verdict"] == "failed":
            return

        def fail(reason):
            case.update(verdict="failed", reason=reason, line=self.entry["line"])
            self.flag("fault_failed", reason=reason, mode=case["mode"])

        sim = row.get("sim")
        if (stage != row.get("stage") or row.get("shard") != "Master" or case["mode"] not in FAULTS
                or any(not case[k] or case[k] != row.get(k) for k in ("mode", "batch", "replica"))
                or not isinstance(sim, (float, int)) or not math.isfinite(sim) or sim < case.get("sim", 0)):
            return fail("invalid_event_or_identity")
        if stage == "failed":
            return fail(row.get("reason", "unknown"))
        previous = {"armed": "missing", "started": "armed", "triggered": "started", "verified": "triggered"}
        if previous.get(stage) != case["stage"] or case.get("session", self.session) != self.session:
            return fail("invalid_stage_sequence")
        case.update(stage=stage, line=self.entry["line"], sim=sim, session=self.session)
        if stage == "armed":
            return
        keys = ("order", "first", "second")
        if stage == "started":
            if not all(row.get(k) for k in keys) or row["first"] == row["second"]:
                return fail("missing_order_or_targets")
            case.update({k: row[k] for k in keys})
        elif any(row.get(k) != case[k] for k in keys):
            return fail("different_order_or_targets")
        elif stage == "triggered":
            case.update(triggered=sim, marker=row.get("reason"))
        else:
            if (row.get("reason") != "same_order_completed" or row.get("gotSecond") is not True
                    or row.get("gotFirst") is not (case["mode"] != "remove-target")
                    or (case["mode"] == "move-interrupt" and row.get("moveReached") is not True)):
                return fail("missing_recovery_evidence")
            case.update(verdict="verified", seconds=round(sim-case["triggered"], 3))

    def task(self, m):
        task, raw, reason, confirmed, action, run, target = m.group(4, 5, 6, 7, 8, 9, 10)
        event = task_event(task, raw, reason)
        key = (task, int(run))
        self.counts["task_events"] += 1
        if task == "player_order":
            if event == "waiting" and ("Active Brightshade" in reason or "未冻住的亮茄" in reason):
                self.blocked, self.fertilized = int(run), None
            if event == "step" and action == "FERTILIZE_MARKED_PLANT":
                self.fertilized = int(run)
            if event in ("cancelled", "completed", "failed"):
                self.counts[{"cancelled": "cancelled", "completed": "reported_complete",
                             "failed": "failed_attempts"}[event]] += 1
            if event == "failed" and ("Gave up after waiting" in reason or "等待过久" in reason):
                self.flag("order_timeout", task=task, run=key[1])
            if event in ("selected", "completed", "cancelled", "step"):
                self.switches.clear()
                self.switch_issue = self.hold = None
        if event in ("selected", "completed", "cancelled", "retired"):
            self.active.pop(key, None)
        if event == "step":
            self.counts["steps"] += 1
            if self.gear_seen and action in ("PICK", "PICKUP", "HARVEST"):
                self.gathered = True
        if event == "step" and action == "EQUIP_CLIMATE_GEAR" and target not in (None, "-"):
            self.gear_seen = True
            self.equip(key, int(confirmed), target)
        else:
            self.gear.clear()

        # Planning receipts are not proof that the actor reached the destination.
        if event == "step" and action == "FIND_ROUTE" and target not in (None, "-"):
            if self.route != (key, target):
                self.destination = None
            self.route = (key, target)
        elif event not in ("waiting", "resumed") or not self.route or self.route[0] != key:
            self.route = self.destination = None

    def equip(self, key, confirmed, target):
        self.counts["gear_changes"] += 1
        issues = self.active.setdefault(key, {})
        issues["changes"] = issues.get("changes", 0) + 1
        if "gear" in issues:
            issues["gear"]["changes"] = issues["changes"]
        history = self.gear
        if history and (history[-1][0] != key or confirmed != history[-1][1]+1):
            history.clear()
        clock = self.entry["clock"]
        sim = (self.sample or {}).get("sim")
        history.append((key, confirmed, target, self.now, clock, sim))
        # Use a stricter, same-bucket rule when exact elapsed seconds are absent.
        n = 6 if self.now is not None else 12
        if len(history) < n:
            return
        if self.now is None:
            if history[-n][4] != clock:
                return
        elif self.now - history[-n][3] > 3:
            return
        # At 16x a short wall-clock burst can span many seconds of game time.
        # The training sampler has five-second resolution.
        if sim is not None and history[-n][5] is not None and sim-history[-n][5] > 5:
            return
        a, b = history[-2][2], history[-1][2]
        if a == b or any(history[i][2] != (a, b)[i % 2] for i in range(-n, 0)):
            return
        if "gear" not in issues:
            issues["gear"] = self.flag("gear_loop", task=key[0], run=key[1], pair=sorted((a, b)),
                                       threshold=n, changes=issues["changes"], longest=n)
        issue = issues["gear"]
        streak = n
        # Keep the length of the full uninterrupted alternating streak even
        # after its first steps have rolled out of the context buffer.
        if issues.get("last_confirmed") == confirmed-1:
            streak = issues["current"] + 1
        issues.update(last_confirmed=confirmed, current=streak)
        issue.update(longest=max(issue["longest"], streak), last_line=self.entry["line"])

    def route_result(self, text):
        failure = NO_PATH.match(text)
        if not failure or not self.route:
            self.route = self.destination = None
            return
        key, target = self.route
        if self.destination == failure[1]:
            issues = self.active.setdefault(key, {})
            if "route" not in issues:
                issues["route"] = self.flag("route_retry", task=key[0], run=key[1],
                                            destination=failure[1], target=target, searches=1)
            issues["route"]["searches"] += 1
        self.destination = failure[1]

    def safety(self, text):
        hold = HOLD.match(text)
        if hold:
            self.hold = hold[1]
        elif text.startswith("SAFETY cleared") and self.hold and self.now is not None:
            if self.switches and (self.switches[-1][0] != self.hold or self.now-self.last_clear > 10):
                self.switches.clear()
                self.switch_issue = None
            sim = (self.sample or {}).get("sim")
            self.switches.append((self.hold, self.now, sim))
            _, first_clock, first_sim = self.switches[0]
            span = sim-first_sim if sim is not None and first_sim is not None else self.now-first_clock
            if len(self.switches) == 3 and span <= 10.01:
                if self.switch_issue is None:
                    self.switch_issue = self.flag("safety_loop", reason=self.hold, cycles=2)
                self.switch_issue["cycles"] += 1
            self.last_clear, self.hold = self.now, None

    def bulbs(self, text):
        # One request per cold-start fixture. The game and the QA script may
        # publish the two receipts in either order.
        start = START.fullmatch(text)
        if start:
            self.delivery = dict(expected=int(start[1]), line=self.entry["line"], verdict="incomplete")
            self.source["deliveries"].append(self.delivery)
            return
        result = self.delivery
        if not result:
            return
        claim, receipt = CLAIM.fullmatch(text), RECEIPT.fullmatch(text)
        if claim:
            result["claim"] = list(map(int, claim.groups()))
        elif receipt:
            result.update(fridge=int(receipt[1]), carried=int(receipt[2]),
                          stacks=sum(map(int, receipt[3].split(","))) if receipt[3] else 0)
        if "fridge" in result and "claim" in result:
            expected = result["expected"]
            ok = result["claim"] == [expected, expected] and result["fridge"] == result["stacks"] == expected
            result["verdict"] = "verified" if ok else "mismatch"
            result["end_line"] = self.entry["line"]
            if ok:
                self.source["checks"].append(dict(name="bulbs", line=self.entry["line"]))
            else:
                self.flag("delivery_mismatch", **result)
            self.delivery = None


def scan(path):
    observer = Observer(path)
    with path.open("rb") as stream:
        for i, line in enumerate(log_lines(stream), 1):
            observer.feed(i, line)
    return observer.source
