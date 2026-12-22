"""Validate event pairing and actual post-hit observations in device trials."""
from pathlib import Path
import json
import subprocess
import sys
import unittest

from champion_trace import inspect, trials


class ChampionTraceTests(unittest.TestCase):
    def test_prepared_packs_keep_native_slot_counts_and_settings(self):
        root = Path(__file__).resolve().parent
        records = root.parent / "docs/reports/boss-20261217/device.jsonl"
        rows = {r["log"]: r["settings"] for r in map(json.loads, records.read_text().splitlines())}
        cmd = [sys.executable, str(root / "champion_world.py"), "--boss", "champion",
               "--trace", "--dry-run", "--limit", "3800", "--insert", "60", "--timescale", "24"]
        for name, numbers in [("eyebrella", (49, 50)), ("beefalo", (48,))]:
            wanted = [rows[f"trials.txt#device_{i}_1"] for i in numbers]
            args = ["--moon-device", "--moon-pack", name, "--scene"] + [r["scene"] for r in wanted]
            for cfg in wanted:
                if "mitegland" in cfg["food"]:
                    cfg["food"]["firenettles_dried"]=cfg["food"].pop("mitegland")
            self.assertEqual(list(map(json.loads, subprocess.check_output(cmd + args).splitlines())), wanted)
        for args in [[], ["--moon-device", "--recorded-kit"], ["--moon-device", "--food", "dragonpie=2"]]:
            run = subprocess.run(cmd + ["--moon-pack", "beefalo"] + args, capture_output=True, text=True)
            self.assertNotEqual(run.returncode, 0)
            self.assertIn("error: --moon-pack", run.stderr)

    def test_same_frame_attacks_have_independent_samples(self):
        data = inspect("""RemoteCommandInput: [Champion] HIT t=1.23 injected fake
[Champion] MOON wear 1.23 minerhat=unarmored armor_voidcloth=52.0 24.0 200.0
[Champion] MOON motion 1.23 4.0 true false false 25.0
[Champion] HIT t=1.23 alterguardian_phase3 atk_beam
[Champion] MOON wear 1.23 minerhat=unarmored empty 24.0 200.0
[Champion] HIT t=1.23 alterguardian_phase3 atk_beam
[Champion] HIT t=1.23 alterguardian_phase3 atk_beam
[Champion] MOON meal shroomcake 2.00 3.00 true false false 25.0
[Champion] MOON meal mitegland 2.00 6.00 false false false 9.0
""".splitlines())
        counts = data["counts"]
        self.assertEqual((counts["attacked"], counts["wear_samples"], counts["motion_samples"]), (3, 2, 1))
        self.assertEqual(data["lasers"], {"laser_contacts": 1, "groggy_after_laser": 1})
        self.assertEqual(counts["empty_body_after_hit"], 1)
        self.assertNotIn("awake_and_immune", counts)
        self.assertNotIn("warm_buff", counts)

    def test_native_samples_and_missing_historical_fields(self):
        path = Path(__file__).resolve().parent.parent / "docs/reports/boss-20261217/trials.txt"
        traces = dict(trials(path, set(range(38, 45))))
        self.assertEqual(set(traces), set(range(38, 45)))
        self.assertNotIn("wear_samples", traces[38]["counts"])
        self.assertEqual(traces[39]["first_empty_body"], "2791.20")
        for n in range(39, 45):
            counts = traces[n]["counts"]
            self.assertGreater(counts["attacked"], 0)
            self.assertEqual(counts["attacked"], counts["wear_samples"])
            if n < 42:
                self.assertNotIn("motion_samples", counts)
            else:
                self.assertEqual(counts["attacked"], counts["motion_samples"])
                self.assertEqual(counts["groggy_after_hit"], 0)
        self.assertEqual(traces[42]["counts"]["warm_buff"], 2)

    def test_cake_effect_is_distinct_from_why_it_was_eaten(self):
        path = Path(__file__).resolve().parent.parent / "docs/reports/boss-20261217/trials.txt"
        traces = dict(trials(path, {46, 50}))
        self.assertEqual(traces[46]["counts"]["awake_unconfirmed"], 1)
        self.assertEqual(traces[50]["counts"]["awake_and_immune"], 17)
        self.assertEqual(traces[50]["confirmed_cake_actions"], {"DUEL_AWAKE": 16, "EAT_TRAVEL_FOOD": 1})
        self.assertNotIn("awake_unconfirmed", traces[50]["counts"])

    def test_hound_credit_and_unassisted_boss_are_separate(self):
        from boss_report import summarize
        root = Path(__file__).resolve().parent.parent / "docs/reports/boss-20261217"
        rows = {int(r["log"].split("_")[-2]): r for r in map(json.loads, (root/"device.jsonl").read_text().splitlines())}
        blocks = {s.splitlines()[0]: s for s in (root/"trials.txt").read_text().split("## ")[1:]}
        self.assertEqual(rows[51]["result"]["moon_solo"], "false")
        self.assertEqual(rows[55]["result"]["moon_solo"], "true")
        self.assertEqual(rows[55]["result"]["moon_mined"], "false")
        for n in (51, 55, 59):
            row = rows[n]
            fake = dict(row, result=dict(row["result"], outcome="win"))
            self.assertEqual(next(summarize([fake]))["outcomes"], {"incomplete_moon": 1})
        row = rows[57]
        self.assertEqual(next(summarize([row]))["outcomes"], {"win": 1})
        fake = dict(row, settings=dict(row["settings"], moonHound=True))
        self.assertEqual(next(summarize([fake]))["outcomes"], {"incomplete_moon": 1})
        for n, killer in ((58, "wickerbottom"), (59, "alterguardian_phase3")):
            row = rows[n]
            self.assertTrue(row["settings"]["moonHound"])
            block = blocks[f"device_{n}_1"]
            events = [l.split("MOON ")[1].split() for l in block.splitlines() if "]: [Champion] MOON " in l]
            dog, = [e[1] for e in events if e[0]=="hound" and e[2]=="true"]
            self.assertIn(["intercept",dog,"wickerbottom"], [e[:3] for e in events])
            self.assertIn(["hound_down",dog,killer], [e[:3] for e in events])
            self.assertEqual(row["result"]["moon_hound"], str(killer=="wickerbottom").lower())

    def test_hound_option_requires_native_device(self):
        cmd = [sys.executable, str(Path(__file__).with_name("champion_world.py")),
               "--boss", "champion", "--dry-run", "--moon-hound"]
        invalid = subprocess.run(cmd, capture_output=True, text=True)
        self.assertNotEqual(invalid.returncode, 0)
        self.assertIn("--moon-hound requires --moon-device", invalid.stderr)
        self.assertTrue(json.loads(subprocess.check_output(cmd + ["--moon-device"]))["moonHound"])

    def test_absent_gland_does_not_count_as_refusal(self):
        data = inspect("""
[Champion] MOON heat 0.00 30.00 -12.00 0.00 -1.00 false 20.00 false false
[Champion] MOON heat 30.00 11.00 -12.00 4.00 0.21 true 20.00 false false
[Champion] MOON heat 60.00 -1.00 -12.00 4.00 0.20 true 20.00 false false false
[Champion] MOON meal firenettles_dried 62.00 6.00 false false true -1.00
[Champion] MOON heat 90.00 28.00 -12.00 4.00 0.19 true 19.00 false true false
""".splitlines())
        self.assertEqual(data["first_inedible_gland"]["elapsed"], 60)
        self.assertEqual(data["last_heat"]["nettles"], 19)
        self.assertEqual(data["counts"]["freezing_samples"], 1)
        self.assertEqual(data["counts"]["nettle_buff"], 1)

    def test_long_winter_and_slot_ownership(self):
        root = Path(__file__).resolve().parent.parent / "docs/reports/boss-20261217"
        path = root / "trials.txt"
        traces = dict(trials(path, {58, 64, 70}))
        self.assertIsNone(traces[58]["last_heat"])
        self.assertEqual(traces[64]["last_heat"]["glands"], 10)
        self.assertTrue(traces[64]["last_heat"]["gland_type_allowed"])
        self.assertIsNone(traces[64]["last_heat"]["prefers_gland"])
        self.assertEqual(traces[70]["counts"]["nettle_buff"], 15)
        block = path.read_text().split("## device_70_1\n")[1].split("\n## ")[0]
        slots = [l.split("MOON slots ")[1].split() for l in block.splitlines() if "MOON slots " in l]
        self.assertEqual([int(float(r[1])) for r in slots], list(range(10, 15)))
        self.assertTrue(all(r[2:]==["15.00", "false"] for r in slots))
        self.assertNotIn("TASK gather step", block.split("MOON death 3.00")[1].split("MOON end")[0])
