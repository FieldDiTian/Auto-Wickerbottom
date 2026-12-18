"""Check capture provenance against the independent trial event stream."""
import json
import unittest

from boss_coverage import ARCHIVE
from boss_report import summarize
from boss_suite import route


def score(row, **changes):
    trial = dict(row, result={**row["result"], **changes})
    return next(summarize([trial]))["outcomes"]


class Revenant(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = [json.loads(s) for s in (ARCHIVE / "cores.jsonl").read_text().splitlines()]
        cls.blocks = {s.splitlines()[0]: s for s in (ARCHIVE / "trials.txt").read_text().split("## ")[1:]}

    def test_installation(self):
        self.assertEqual(route("alterguardian_phase1_lunarrift", "summer")[0], "--revenant-site")
        sites = []
        for row in self.rows:
            self.assertEqual(score(row), {row["audit"]: 1})
            if row["audit"] != "win" or not row["settings"].get("revenantSite"):
                continue
            sites.append(row)
            r = row["result"]
            log = self.blocks[row["log"].split("#")[1]]
            events = [s.split() for s in log.splitlines() if s.startswith("[Champion] ")]
            def find(kind, event):
                return [e[3:] for e in events if e[1:3] == [kind, event]]
            (target,), (cap,), (pickup,) = [find("CORE", e) for e in ("target","capture","pickup")]
            self.assertEqual(target[2:], ["8000.00", "true", "true"])
            self.assertEqual(cap[0], target[0])
            self.assertEqual(cap[2], r["core_empty"]+".00")
            self.assertEqual(cap[3], pickup[0])
            self.assertEqual(pickup[0], r["core_new"]+".00")
            damage = find("CORE", "damage")
            self.assertEqual(len(damage), int(r["core_hits"]))
            self.assertTrue(all(d[0]==target[0] and d[1]=="wickerbottom" and d[-1]=="true" for d in damage))
            self.assertEqual(damage[-1][3], "1.00")
            trades = find("WAR", "trade")
            self.assertEqual([t[2] for t in trades], ["gestalt_cage_filled1"] + ["gestalt_cage_filled2"]*5 + ["gestalt_cage_filled3"])
            self.assertEqual(trades[-1][1], cap[3])
            self.assertEqual([e[-1] for e in find("WAR","placed")], ["false"]*6+["true"])
            self.assertEqual(find("CORE","end"), [["victory","true",pickup[0]]])
            self.assertEqual((r["order_promoted"],r["order_early"]), ("true","false"))
            self.assertNotIn("gestalt_cage_filled3",row["settings"]["kit"])
            if row["settings"].get("noSiteLamp"):
                self.assertEqual(find("CORE","night"), [["lunarplanthat","no","fixture","lantern"]])
            if row["settings"].get("adds"):
                self.assertEqual(find("GUARD","hound")[0][-1], "wickerbottom")
                self.assertEqual(score(row,guard_own="false"), {"unconfirmed_guard":1})
        self.assertTrue(sites)

    def test_reject_false_positive(self):
        row = next(r for r in self.rows if r["settings"].get("revenantSite") and r["audit"]=="win")
        for key, value in [("core_empty",row["result"]["core_new"]), ("core_pick","0"), ("core_hits","0"),
                           ("core_other","true"), ("core_full","false"), ("core_victory","false")]:
            self.assertEqual(score(row, **{key:value}), {"missing_cage":1})
        for key, value in [("war_placed","6"), ("core_give","1"), ("war_perimeter","false"),
                           ("war_mission","celestial_C101"), ("core_installed","false")]:
            self.assertEqual(score(row, **{key:value}), {"missing_installation":1})
