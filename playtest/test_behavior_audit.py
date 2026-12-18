"""Deterministic log replays. These tests never start DST or need private saves."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import behavior_audit as audit
import train
import training_stats
import trial_report


def event(text, sec=1, channel="Wickerbot"):
    return f"[00:{sec//60:02}:{sec%60:02}]: [{channel}] {text}\n"


def task(n, action, target="-", run=1, job="player_order", phase="step", reason="native action completed", sec=1):
    return event(f"TASK {job} {phase} cause={reason} confirmed={n} action={action} run={run} target={target} day=7", sec)


def gear(n, start=1, run=1, sec=1):
    return "".join(task(i, "EQUIP_CLIMATE_GEAR", ("walrushat", "eyebrellahat")[i%2], run,
                        "prepare_survival", sec=sec) for i in range(start, start+n))


REQUEST = event("accepted order for 40", channel="BulbQA")
CLAIM = event("order completed 40/40", channel="BulbQA")
STORED = event("settled epoch=2 fridge=40 carried=2 stacks=30,10", channel="BulbQA")


class Replay(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.shard = self.root / "world"
        self.shard.mkdir()
        self.master = self.shard / "Master.log"
        self.caves = self.shard / "Caves.log"

    def replay(self, text, require=()):
        self.master.write_text(text)
        return audit.review([self.master], require)

    def test_alternation_detected_early_and_merged_across_pause(self):
        text = gear(120) + task(121, "WALKTO", job="prepare_survival") + gear(1177, 122)
        report = self.replay(text)
        finding, = report["sources"][0]["findings"]
        self.assertEqual(finding["rule"], "gear_loop")
        self.assertEqual((finding["trigger"]["line"], finding["changes"], finding["longest"]), (6, 1297, 1177))
        self.assertEqual(len(finding["after"]), 12)
        self.assertEqual(report["summary"]["status"], "review")

    def test_no_false_loop_on_fuel_harvest_slow_changes_and_gaps(self):
        work = "".join(task(i, ("WITHDRAW_log", "ADDFUEL")[i%2]) for i in range(60))
        picks = "".join(task(i, "EXPEDITION_PICK_LIGHTBULB", "flower_cave_double") for i in range(21))
        for text in (work, picks, gear(5)+gear(1, 6, sec=9), gear(3)+gear(3, 4, run=2),
                     gear(5)+gear(1, 8), gear(4, sec=12)+gear(2, 5, sec=1),
                     gear(4)+task(4, "-", phase="waiting")+gear(2, 5)):
            with self.subTest(text=text[:80]):
                self.assertEqual(self.replay(text)["summary"]["status"], "no_flags")

    def test_coarse_debug_log_needs_twelve_changes_in_one_bucket(self):
        def debug(n):
            return gear(n).replace("[00:00:01]: [Wickerbot] ", "D15 d03 ")
        self.assertEqual(self.replay(debug(11))["summary"]["findings"], 0)
        self.assertEqual(self.replay(debug(12))["summary"]["by_rule"], {"gear_loop": 1})

    def test_route_retry_requires_same_destination_and_no_intervening_work(self):
        bad = event("LONG_ROUTE none by=nil nodes=8963 steps=0 length=0 to=136,-572")
        first = task(1, "FIND_ROUTE", "goldnugget") + bad
        second = task(2, "FIND_ROUTE", "goldnugget") + bad
        report = self.replay(first+task(1, "-", phase="waiting")+task(1, "-", phase="resumed")+second)
        self.assertEqual(report["summary"]["by_rule"], {"route_retry": 1})
        for changed in (first+task(2, "PLANTSOIL")+second, first+second.replace("136,", "140,"),
                        first+second.replace("goldnugget", "flint"), first+second.replace("run=1", "run=2")):
            self.assertEqual(self.replay(changed)["summary"]["findings"], 0)

    def test_guide_cancel_is_not_a_delivery_in_any_report(self):
        line = task(10, "-", phase="completed", reason="已取消 / Cancelled")
        counts = self.replay(line)["summary"]["counts"]
        self.assertEqual((counts["cancelled"], counts["reported_complete"]), (1, 0))
        old = trial_report.world(self.shard)["tasks"]
        self.assertEqual((old["cancelled"], old["completed"]), (1, 0))
        self.assertEqual(training_stats.world_report(self.shard)[0]["tasks"], {"cancelled": 1})

    def test_order_timeout_and_engine_backoff_are_not_ordinary_waiting(self):
        waiting = task(0, "-", phase="waiting", reason="Waiting for crafting permission")
        self.assertEqual(self.replay(waiting)["summary"]["findings"], 0)
        timeout = task(0, "-", phase="failed", reason="Gave up after waiting: no axe")
        backoff = event("TASK farm stalled cause=native action failed failures=5 hold=20s")
        report = self.replay(waiting + timeout + backoff*4)
        self.assertEqual(report["summary"]["by_rule"], {"order_timeout": 1, "stall": 1})
        self.assertEqual(report["sources"][0]["findings"][1]["notices"], 4)

    def test_safety_burst_and_normal_progress(self):
        pair = event("SAFETY override=cold pausing the Guide order")+event("SAFETY cleared, rechecking the Guide order")
        self.assertEqual(self.replay(pair*12)["summary"]["by_rule"], {"safety_loop": 1})
        self.assertEqual(self.replay((pair+task(1, "CHOP"))*5)["summary"]["findings"], 0)
        accelerated = "".join(event("SAMPLE "+json.dumps(dict(sim=sim, resident=True)), channel="Training")
                              + pair for sim in (1, 16, 31))
        self.assertEqual(self.replay(accelerated)["summary"]["findings"], 0)

    def test_bulbs_need_matching_physical_evidence(self):
        for text in (REQUEST+CLAIM+STORED, REQUEST+STORED+CLAIM):
            self.assertEqual(self.replay(text, ["bulbs"])["summary"]["verified"], {"bulbs": 1})
        for changed in (STORED.replace("40", "39"), STORED.replace("30,10", "30,9"),
                        STORED.replace("30,10", "")):
            result = self.replay(REQUEST+CLAIM+changed)["summary"]
            self.assertEqual(result["by_rule"], {"delivery_mismatch": 1})
        self.assertEqual(self.replay(REQUEST+CLAIM+task(1,"PICK"))["summary"]["status"], "incomplete")
        self.assertEqual(self.replay(task(1,"PICK"), ["bulbs"])["summary"]["status"], "incomplete")

    def test_positive_fixture_assertions_and_missing_evidence(self):
        climate = event("PASS moved 11 changes 1 collected true 1", channel="ClimateCase")
        a = gear(1) + task(2, "PICK") + climate
        b = (task(0, "-", phase="waiting", reason="Active Brightshade") + task(1, "FERTILIZE_MARKED_PLANT") +
             event("PASS safe pickup, same order fertilized during thaw, escaped after unfreeze", channel="ChoresCase"))
        cases = ["climate", "brightshade"]
        self.assertEqual(self.replay(a+b, cases)["summary"]["status"], "no_flags")
        self.assertEqual(self.replay(a, cases)["summary"]["missing"], ["brightshade"])
        self.assertEqual(self.replay(climate, ["climate"])["summary"]["status"], "incomplete")
        self.assertEqual(self.replay(b.replace("FERTILIZE_MARKED_PLANT run=1", "FERTILIZE_MARKED_PLANT run=2"),
                                     ["brightshade"])["summary"]["status"], "incomplete")
        self.assertEqual(self.replay(a+b.replace("PASS", "FAIL"))["summary"]["status"], "review")
        self.assertEqual(self.replay("")["summary"]["status"], "incomplete")

    def test_context_is_filtered_and_time_bounded(self):
        sample = event('SAMPLE {"sim":33,"resident":true,"hp":4,"private":"unused"}', 62, "Training")
        death = event("INCIDENT death entity=wickerbottom cause=cold", 64)
        log = (task(1,"WALKTO") + sample + event("unrelated chat",63,"Say") +
               task(2,"EQUIP",sec=63) + death + task(3,"DROP",sec=65) + task(4,"PICK",sec=98))
        item, = self.replay(log)["sources"][0]["findings"]
        self.assertEqual(item["sample"], {"sim":33,"hp":4})
        self.assertEqual([r["line"] for r in item["before"]+item["after"]], [4,6])

    def test_shards_are_separate_and_trainer_writes_reusable_reports(self):
        self.master.write_text(gear(3))
        self.caves.write_text(gear(3, 4))
        self.assertEqual(train.record_behavior(self.root, ["world"])["findings"], 0)
        self.caves.write_text(gear(6))
        status = train.record_behavior(self.root, ["world"])
        self.assertEqual(status["by_rule"], {"gear_loop": 1})
        self.assertIn("world/Caves.log#L6", (self.root/"behavior.md").read_text())
        self.assertEqual(json.loads((self.root/"behavior.json").read_text())["summary"], status)
        self.assertEqual(self.caves.read_text(), gear(6))
        self.assertEqual(len(audit.inputs([self.root,self.shard,self.caves])), 2)

    def test_cli_distinguishes_missing_failed_and_verified(self):
        for text, expected in [(REQUEST+CLAIM,2), (REQUEST+CLAIM+STORED,0),
                               (REQUEST+CLAIM+STORED+gear(6),1), ("[00:00:01]: LUA ERROR boom\n",1)]:
            self.master.write_text(text)
            args = [sys.executable,"-B",audit.__file__,str(self.master),"--require","bulbs"]
            result = subprocess.run(args, capture_output=True, text=True)
            self.assertEqual(result.returncode, expected, result.stderr)

    def test_worker_keeps_audit_even_if_episode_fails(self):
        opts = SimpleNamespace(trial=True, orders=True, approve=False, days=1, minutes=None, keep_world=False,
                               until_death=False, repeat=None, parallel=1, speed=1)
        app = self.root / "dummy"
        (app / "Contents/mods").mkdir(parents=True)
        (app / "autonomous_wickerbottom").mkdir()
        def fail(*_):
            self.master.write_text(gear(6))
            raise RuntimeError("mock episode failed")
        with patch.object(train, "PROJECT", app), patch.object(train, "episode", fail), \
                patch.object(train, "dedicated_bundle", return_value=app), patch.object(train, "installed_game"), \
                patch.object(train.signal, "signal"), patch.object(train.shutil, "which", return_value=None):
            train.worker(self.root, ["world"], opts)
        state = json.loads((self.root/"status.json").read_text())
        self.assertEqual(state["state"], "failed")
        self.assertEqual(state["errors"], {"world": "mock episode failed"})
        self.assertEqual(state["behavior"]["by_rule"], {"gear_loop": 1})
        self.assertTrue((self.root/"behavior.md").is_file())
