"""Reconcile Varg combat receipts against the native events kept in trials.txt."""
import json
import unittest

from boss_coverage import ARCHIVE
from boss_report import season_matrix, summarize
from champion_world import parse_receipt


def events(block, channel):
    prefix = "[Champion] " + channel + " "
    return [line[len(prefix):].split() for line in block if line.startswith(prefix)]


class VargTraceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.blocks = {b.splitlines()[0]: b.splitlines()[1:]
                      for b in (ARCHIVE / "trials.txt").read_text().split("## ")[1:]
                      if b.startswith("pack_")}
        cls.rows = [json.loads(s) for s in (ARCHIVE / "varg.jsonl").read_text().splitlines()]

    def test_damage_and_guard_credit(self):
        self.assertTrue(self.rows)
        self.assertEqual(len({row["seed"] for row in self.rows}), len(self.rows))
        self.assertEqual({row["log"].split("#")[1] for row in self.rows}, set(self.blocks))
        for row in self.rows:
            ref = row["log"].split("#")[1]
            with self.subTest(ref=ref):
                block, result = self.blocks[ref], row["result"]
                if row.get("recovered_from_server_log"):
                    self.assertIsNone(row["revision"])
                    self.assertIsNone(row["changed_during_trial"])
                    self.assertIn("recovered from server log", block[1])
                else:
                    self.assertIs(row["changed_during_trial"], False)
                    self.assertIn(row["revision"], block[1])
                self.assertIn("using seed: " + row["seed"], block[0])
                receipt, = [s for s in block if s.startswith("[Champion] TRIAL ")]
                self.assertEqual(parse_receipt(receipt), result)
                self.assertEqual(next(summarize([row]))["outcomes"], {row["audit"]: 1})
                mutant = events(block, "MUTANT")
                target, = [e for e in mutant if e[0] == "target"]
                self.assertEqual(target[2:], ["mutatedwarg", "3000.00", "true"])
                self.assertTrue(all(e[1] == target[1] for e in mutant))
                hits = [e for e in mutant if e[0] == "damage"]
                own = [e for e in hits if e[2] == "wickerbottom" and e[6] == "true"]
                self.assertEqual(len(own), int(result["mutant_hits"]))
                self.assertEqual(len(hits) - len(own), int(result["mutant_other"]))
                foreign = [e for e in events(block, "PACK") if e[0] == "foreign"]
                self.assertEqual([(e[1], e[3], e[4]) for e in foreign],
                                 [(e[1], e[4], e[8]) for e in hits if e[6] == "false"])
                warmed = [e for e in events(block, "TEMP_MEAL") if e[0] == "mitegland" and e[-1] == "true"]
                self.assertEqual(len(warmed), int(result["mutant_glands"]))
                self.assertLessEqual(len(warmed), row["settings"]["food"].get("mitegland", 0))
                if row["audit"] != "win":
                    continue
                self.assertFalse(foreign)
                self.assertEqual(hits[-1][5], "0.00")
                self.assertEqual([e[:3] for e in mutant if e[0] == "death"], [["death", target[1], "true"]])
                bad = dict(row, result=dict(result, mutant_other="1"))
                self.assertEqual(next(summarize([bad]))["outcomes"], {"unverified_mutant": 1})
                if row["settings"].get("adds"):
                    self.assertTrue(any(e[0] == "hound" and e[2] == "true" and e[-1] == "wickerbottom"
                                        for e in events(block, "GUARD")))
                    bad = dict(row, result=dict(result, guard_own="false"))
                    self.assertEqual(next(summarize([bad]))["outcomes"], {"unconfirmed_guard": 1})

    def test_hound_turns_on_its_leader(self):
        block = self.blocks["pack_2_1"]
        pack = events(block, "PACK")
        bites = [e for e in pack if e[0] == "foreign"]
        self.assertEqual(len(bites), 3)
        boss, dog = bites[0][1:3]
        self.assertTrue(all(e[1:4] == [boss, dog, "-16.00"] for e in bites))
        hit = next(i for i, e in enumerate(pack) if e[:7] ==
                   ["hit", dog, "hound", boss, boss, "mutatedwarg", "-50.00"])
        switch = next(i for i, e in enumerate(pack) if e[:6] ==
                      ["target", dog, "hound", boss, boss, "mutatedwarg"])
        self.assertLess(hit, switch)
        self.assertLess(switch, pack.index(bites[0]))

    def test_confirmed_sleep_and_failed_read_are_distinct(self):
        block = self.blocks["pack_24_1"]
        self.assertTrue(any("native action completed" in s and "action=DUEL_VARG_READ " in s for s in block))
        self.assertEqual(len({e[1] for e in events(block, "PACK") if e[0] == "sleep"}), 2)
        self.assertTrue(any("NOSLEEPTARGETS" in s for s in self.blocks["pack_17_1"]))

    def test_four_seasons_and_warming(self):
        batch = [r for r in self.rows if r["log"].startswith(("trials.txt#pack_39_", "trials.txt#pack_40_"))]
        series, = season_matrix(batch)
        self.assertTrue(series["distinct_tracked_worlds"])
        self.assertEqual(series["missing"], [])
        for cell in series["seasons"].values():
            self.assertEqual(cell["outcomes"], {"win": 1})
        self.assertEqual({r["settings"]["timescale"] for r in batch}, {16})
        winter = self.blocks["pack_44_1"]
        self.assertTrue(any(e[0] == "mitegland" and e[-1] == "true" for e in events(winter, "TEMP_MEAL")))
        self.assertTrue(any("native action completed" in s and "action=DUEL_TEMP " in s for s in winter))

    def test_intercept_after_hound_retargets(self):
        block = self.blocks["pack_49_1"]
        switch = next(i for i, s in enumerate(block) if s.startswith("[Champion] PACK target 114544.00 ")
                      and " mutatedwarg " in s)
        wait = next(i for i, s in enumerate(block) if "waiting cause=intercept hound turning on Varg" in s)
        death = next(i for i, s in enumerate(block) if s.startswith("[Champion] PACK death 114544.00 ")
                     and " wickerbottom " in s)
        self.assertLess(switch, wait)
        self.assertLess(wait, death)
        self.assertFalse(any("PACK foreign " in s for s in block))
