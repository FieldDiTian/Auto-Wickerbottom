"""Keep the historical direct summon separate from the player-action ritual."""
import copy
import json
import subprocess
import sys
import unittest

from boss_coverage import ARCHIVE
from boss_report import summarize
from boss_suite import RUNNER, plan


def verdict(row):
    return next(iter(next(summarize([row]))["outcomes"]))


class AtriumRitual(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = [json.loads(line) for line in (ARCHIVE/"atrium.jsonl").read_text().splitlines()]
        cls.good = next(r for r in cls.rows if r["audit"] == "win" and "mitegland" in r["settings"]["food"]
                        and "replay" not in r["settings"])

    def test_command(self):
        cfg = self.good["settings"]
        case = next(plan(["fuelweaver"], [cfg["scene"]], 18))
        self.assertEqual(case["flags"], ["--atrium-ritual"])
        food=dict(cfg["food"])
        food.pop("mitegland")
        self.assertEqual(case["settings"], dict(cfg,food=dict(food,firenettles_dried=10),kit=[i for i in cfg["kit"] if i!="staff_lunarplant"]))
        self.assertEqual(cfg["kit"].count("fossil_piece"), 8)
        self.assertEqual(cfg["kit"].count("shadowheart"), 1)
        self.assertEqual(cfg["kit"].count("atrium_key"), 1)

    def test_archive(self):
        for row in self.rows:
            self.assertEqual(verdict(row), row["audit"], row["log"])
            if row["audit"] == "win":
                self.assertEqual(row["result"]["insert"], "true/committed/head_kept=true/candidates=1")

    def test_refuses_missing_or_conflicting_evidence(self):
        for key in ("gate_socket", "native_atrium", "fossil_deploy", "fossil_repairs", "fossil_heart",
                    "resurrect", "stalker_last_hit", "gate_solo", "gate_amulet", "gate_owned",
                    "mission_kill", "loot_confirmed", "commit", "commit_end", "kit", "worn", "books"):
            row = copy.deepcopy(self.good)
            del row["result"][key]
            self.assertNotEqual(verdict(row), "win", key)
        for key, value in (("gate_owned","2"), ("gate_solo","false"), ("gate_amulet","true"),
                           ("fossil_repairs","6"), ("commit_end","withdraw")):
            row = copy.deepcopy(self.good)
            row["result"][key] = value
            self.assertNotEqual(verdict(row), "win", key)

    def test_cannot_supply_materials_or_rewards_twice(self):
        for field, name in (("kit","fossil_piece"), ("worn","purpleamulet"), ("books","skeletonhat"),
                            ("kit","armorskeleton"), ("kit","thurible"), ("kit","shadowheart_infused")):
            row = copy.deepcopy(self.good)
            row["settings"][field].append(name)
            row["result"][field] += ("," if row["result"][field] else "") + name
            self.assertNotEqual(verdict(row), "win", name)

    def test_incompatible_starts(self):
        base = [sys.executable, str(RUNNER), "--dry-run", "--atrium-ritual", "--boss"]
        for args in (["champion"], ["fuelweaver","--scene","dusk"], ["fuelweaver","--recorded-kit"],
                     ["fuelweaver","--kit","purpleamulet"], ["fuelweaver","--food","thurible=1"],
                     ["fuelweaver","--worn","armorskeleton"], ["fuelweaver","--kit","shadowheart"]):
            self.assertNotEqual(subprocess.run(base+args, capture_output=True).returncode, 0, args)
