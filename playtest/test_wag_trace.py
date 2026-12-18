import json
from pathlib import Path
import unittest

from boss_report import summarize
from wag_trace import inspect


ROOT = Path(__file__).resolve().parents[1] / "docs/reports/boss-20261217"


class ArenaEvidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.blocks = {b.splitlines()[0]: b.splitlines()[1:]
                      for b in (ROOT / "trials.txt").read_text().split("## ")[1:]
                      if b.startswith("wag_")}

    def test_rear_strikes_require_real_damage_during_the_same_slam(self):
        start = [
            "[Champion] WAR target 12.00 wagboss_robot 22500.00 spawn",
            "[Champion] WAR target 15.00 alterguardian_phase4_lunarrift 16000.00 spawn",
            "[Champion] WAR state 15.00 slam 1.00 963.13",
        ]
        damage = "[Champion] WAR damage 15.00 wickerbottom -63.82 14723.58"
        hit = "[Champion] SCION_HIT 15.00 1.17 3.75 -3.75 63.82 964.30"
        self.assertEqual(inspect(start+[damage,hit,hit])["rear_strikes"], 1)
        for bad in ([hit], [damage.replace("wickerbottom","hound"),hit],
                    [damage,hit.replace("15.00","16.00")], [damage,hit.replace("-3.75","2.75")],
                    [damage,hit.replace("1.17","2.57").replace("964.30","965.70")],
                    [damage,hit.replace("63.82","60.00")], [damage,hit.replace("964.30","969.30")],
                    [damage,"RemoteCommandInput "+hit]):
            self.assertEqual(inspect(start+bad)["rear_strikes"], 0)

    def test_chain(self):
        original = self.blocks["wag_49_1"]
        result = inspect(original)
        self.assertFalse(result["missing"])
        self.assertEqual(result["robot"]["bomb_lunarplant"], 94)
        self.assertEqual(result["scion"]["bomb_lunarplant"], 66)
        self.assertEqual(result["reserve"]["orangestaff"], 22)
        self.assertIn("damage", inspect(self.blocks["wag_50_1"])["missing"])

    def test_no_false_proof(self):
        events = self.blocks["wag_49_1"]
        for tag, reason in [("WAR lever ", "build"), ("WAR transition ", "handoff"),
                            ("WAR end ", "ending"), ("WAR death ", "kills")]:
            self.assertIn(reason, inspect(line for line in events if tag not in line)["missing"])
        copies = events.copy()
        drops = [i for i, line in enumerate(events) if "WAR scion_drop " in line and "lunar_seed" in line]
        copies[drops[0]] = events[drops[1]]
        self.assertIn("drops", inspect(copies)["missing"])

    def test_build_receipts(self):
        events = self.blocks["wag_60_1"]
        self.assertFalse(inspect(events)["missing"])
        bad = [s.replace("gestalt_cage_filled3", "gestalt_cage_filled2") for s in events]
        self.assertIn("build", inspect(bad)["missing"])
        moved = events.copy()
        lever = next(i for i, line in enumerate(events) if "WAR lever " in line)
        moved.insert(0, moved.pop(lever))
        self.assertIn("order", inspect(moved)["missing"])
        idx = next(i for i, line in enumerate(events) if "WAR scion_drop " in line)
        twice = inspect(events[:idx] + events[idx:idx+1] + events[idx:])
        self.assertEqual(twice["duplicate_callbacks"], inspect(events)["duplicate_callbacks"] + 1)
        self.assertFalse(twice["missing"])

    def test_new_worlds(self):
        for row in map(json.loads, (ROOT / "arena.jsonl").read_text().splitlines()):
            name = row["log"].split("#")[1]
            with self.subTest(name=name):
                self.assertFalse(row["changed_during_trial"])
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
                report = inspect(self.blocks[name])
                if row["audit"] == "win":
                    self.assertFalse(report["missing"])
                if row["settings"]["kit"].count("orangestaff") == 4:
                    self.assertNotIn("cane", row["settings"]["kit"])
                    self.assertEqual(row["settings"]["bombs"], 160)

    def test_self_packed_reserve(self):
        events = self.blocks["wag_85_1"]
        proof = inspect(events)
        self.assertFalse(proof["missing"])
        self.assertTrue(proof["wrapped"])
        self.assertEqual(proof["collected"], 4)
        self.assertEqual(proof["reserve"]["orangestaff"], 60)
        self.assertEqual(proof["reserve"]["bomb_lunarplant"], 85)
        for tag in ("WAR packed ", "WAR collected ", "WAR unpacked "):
            self.assertIn("reserve", inspect(s for s in events if tag not in s)["missing"])
        dup = events.copy()
        ids = [i for i, s in enumerate(dup) if "WAR unpacked " in s]
        dup[ids[1]] = dup[ids[0]]
        self.assertIn("reserve", inspect(dup)["missing"])
        for row in map(json.loads, (ROOT / "supply.jsonl").read_text().splitlines()):
            if not row["settings"].get("wagBundle") or row["audit"] != "win":
                continue
            self.assertFalse(inspect(self.blocks[row["log"].split("#")[1]])["missing"])
            for field, value in [("war_packed_casts", "20"), ("war_packed_bombs", "20"), ("bomb_shots", "181")]:
                bad = dict(row, result=dict(row["result"], **{field: value}))
                self.assertEqual(next(summarize([bad]))["outcomes"], {"unverified_reserve": 1})

    def test_assembly_interrupted_by_hound(self):
        for key in ("wag_99_1", "wag_100_1"):
            events = self.blocks[key]
            self.assertEqual(inspect(events)["intercept_after"], [1])
            self.assertIn("guard", inspect(s for s in events if "GUARD hound " not in s)["missing"])
            changed = [s.replace("wickerbottom", "hound") if "GUARD hound " in s else s for s in events]
            self.assertIn("guard", inspect(changed)["missing"])
            trades = [i for i, s in enumerate(events) if "WAR trade " in s]
            changed = events.copy()
            changed[trades[1]] = changed[trades[0]]
            self.assertIn("build", inspect(changed)["missing"])

    def test_climate_and_reinforcement_receipts(self):
        from champion_world import parse_receipt
        for row in map(json.loads, (ROOT / "climate.jsonl").read_text().splitlines()):
            key = row["log"].split("#")[1]
            with self.subTest(trial=key):
                events = self.blocks[key]
                self.assertFalse(row["changed_during_trial"])
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
                proof = inspect(events)
                result = row["result"]
                raw, = (line for line in events if "[Champion] TRIAL " in line)
                receipt = parse_receipt(raw)
                for field in ("war_thermal", "war_guard", "war_last_casts", "war_doses", "order_promoted"):
                    self.assertEqual(receipt.get(field), result.get(field))
                self.assertEqual(proof["guard_phase"], row["settings"].get("wagGuard"))
                if row["audit"] != "win":
                    continue
                self.assertFalse(proof["missing"])
                self.assertNotIn("WAG_RESERVE", proof["casts"])
                if row["settings"].get("wagClimate"):
                    self.assertEqual(len(proof["thermal"]), int(result["war_doses"]))
                    self.assertEqual(80 - sum(proof["casts"].values()), int(result["war_last_casts"]))
                    bad = dict(row, result=dict(result, war_thermal="0"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unverified_climate": 1})
                    for tag in ("WAR thermal ", "WAR charges "):
                        self.assertIn("climate", inspect(s for s in events if tag not in s)["missing"])
                    trimmed = events.copy()
                    trimmed.pop(next(i for i, s in enumerate(events) if "WAR thermal " in s))
                    self.assertIn("climate", inspect(trimmed)["missing"])
                    self.assertIn("climate", inspect(s.replace("WAR charges 40.00", "WAR charges 41.00")
                                                     for s in events)["missing"])
                if proof["guard_phase"]:
                    bad = dict(row, result=dict(result, war_guard="missed"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unconfirmed_guard": 1})
                    for tag in ("WAR guard_due ", "WAR guard_enter ", "WAR guard_finish ", "GUARD hound "):
                        self.assertIn("guard", inspect(s for s in events if tag not in s)["missing"])
                    moved = events.copy()
                    idx = next(i for i, s in enumerate(events) if "WAR guard_due " in s)
                    moved.insert(0, moved.pop(idx))
                    self.assertIn("guard", inspect(moved)["missing"])

    def test_hound_damage_disqualifies_scion_clear(self):
        self.assertTrue({"guard", "damage"} <= set(inspect(self.blocks["wag_104_1"])["missing"]))
        self.assertNotIn("guard", inspect(self.blocks["wag_103_1"])["missing"])
        self.assertIn("kills", inspect(self.blocks["wag_103_1"])["missing"])
        self.assertEqual(sum(inspect(self.blocks["wag_99_1"])["casts"].values()), 79)
        self.assertEqual(sum(inspect(self.blocks["wag_91_1"])["casts"].values()), 76)

    def test_trial_options(self):
        import subprocess
        import sys
        command = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
                   "--dry-run", "--boss", "wagboss_robot", "--wag-arena", "--wag-chain", "--wag-build"]
        for flags in ("--scene summer --wag-climate",
                      "--scene spring --wag-climate --wag-wrap --wag-lunar",
                      "--scene winter --wag-guard robot"):
            with self.subTest(flags=flags):
                bad = subprocess.run(command + flags.split(), capture_output=True, text=True)
                self.assertEqual(bad.returncode, 2)
                self.assertIn("--wag-", bad.stderr.splitlines()[-1])
        for phase in ("robot", "scion"):
            flags = ["--scene", "mixed", "--wag-guard", phase]
            settings = json.loads(subprocess.check_output(command + flags))
            self.assertTrue(settings["adds"])
            self.assertEqual(settings["wagGuard"], phase)
            self.assertEqual(settings["kit"].count("orangestaff"), 5)
            self.assertEqual(settings["kit"].count("cane"), 1)
            self.assertNotIn("bombs", settings)

    def test_timed_interception_and_fifth_staff(self):
        for row in map(json.loads, (ROOT / "guard.jsonl").read_text().splitlines()):
            key = row["log"].split("#")[1]
            with self.subTest(trial=key):
                events = self.blocks[key]
                proof = inspect(events)
                settings, result = row["settings"], row["result"]
                self.assertFalse(row["changed_during_trial"])
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
                self.assertEqual(proof["delay"], settings.get("wagDelay", 12))
                if row["audit"] != "win":
                    continue
                self.assertFalse(proof["missing"])
                n = 5 if settings.get("wagExtraStaff") else 4
                self.assertEqual(n, settings["kit"].count("orangestaff"))
                self.assertEqual(n*20 - sum(proof["casts"].values()), int(result["war_last_casts"]))
                self.assertEqual(settings["bombs"], 160 if n == 5 else 180)
                if n == 5:
                    bad = dict(row, result=dict(result, bomb_shots="161"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unverified_reserve": 1})
                if settings.get("wagDarts"):
                    self.assertEqual(len(proof["dart_hits"]), 2)
                    for tag in ("WAR dart ", "WAR dart_hit ", "WAR hound_damage ", "WAR hound_hp "):
                        self.assertIn("darts", inspect(s for s in events if tag not in s)["missing"])
                    dup = events.copy()
                    first, second = [i for i, s in enumerate(dup) if "WAR dart_hit " in s]
                    dup[second] = dup[first]
                    self.assertIn("darts", inspect(dup)["missing"])
                    bad = dict(row, result=dict(result, war_darts="1"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unconfirmed_darts": 1})
                if settings.get("wagDelay"):
                    bad = dict(row, result=dict(result, war_delay="0"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unconfirmed_guard": 1})
                    tag = "wagDelay=" + str(settings["wagDelay"])
                    self.assertIn("guard", inspect(s.replace(tag, "wagDelay=1") for s in events)["missing"])

    def test_no_credit_for_interruptions_or_collateral_kills(self):
        events = self.blocks["wag_125_1"]
        self.assertEqual(sum("replanned cause=blink interrupted by hit" in s for s in events), 3)
        self.assertEqual(sum(inspect(events)["casts"].values()), 82)
        for key in ("wag_120_1", "wag_122_1"):
            self.assertTrue({"guard", "darts"} <= set(inspect(self.blocks[key])["missing"]))
        self.assertFalse(inspect(self.blocks["wag_126_1"])["missing"])
        bad = (s.replace("wickerbottom -10.00", "hound -10.00") if "WAR hound_damage" in s else s
               for s in self.blocks["wag_126_1"])
        self.assertIn("darts", inspect(bad)["missing"])
