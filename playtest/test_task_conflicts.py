import json
from pathlib import Path
import tempfile
import unittest

import trial_report


class ConflictTest(unittest.TestCase):
    def review(self, attempts):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "Master.trace.jsonl"
            path.write_text("".join(json.dumps(dict(type="attempt", sim=i, day=270, **row)) + "\n"
                                    for i, row in enumerate(attempts)))
            return trial_report.world(path.parent)["conflict_review"][path.name]["series"]

    def test_repeated_approach_and_escape(self):
        pour = dict(task="flingomatic", action="DOUSE_FIRE", guid=149616, result="interrupted", reason="fire")
        flee = dict(task="survive_fire", action="RETREAT_FIRE", result="interrupted", reason="danger cleared")
        rows = self.review([pour, flee, pour, flee, pour])
        self.assertEqual([(r["task"], r["count"], r["first"], r["last"]) for r in rows],
                         [("flingomatic", 3, 1, 5), ("survive_fire", 2, 2, 4)])
        self.assertFalse(self.review([pour, flee, dict(pour, guid=1)]))
        self.assertFalse(self.review([pour, flee, dict(pour, session="reload")]))
        self.assertFalse(self.review([pour, dict(pour, result="confirmed"), flee, pour]))
        self.assertFalse(self.review([pour] + [dict(flee, result="confirmed")] * 30 + [pour]))

    def test_refusal_and_completed_work(self):
        meal = dict(task="dragonpie", action="WITHDRAW_log", result="failed", check="night_light")
        pickup = dict(task="recover_stolen", action="PICKUP", result="failed", check="night_light")
        self.assertEqual([r["kind"] for r in self.review([meal, pickup] * 2)], ["unlit", "unlit"])
        self.assertFalse(self.review([dict(meal, result="confirmed"), dict(pickup, result="confirmed")] * 3))

    def test_rejected_source_between_successful_escapes(self):
        box = dict(task="flingomatic", action="WITHDRAW_spoiled_food", guid=7, result="failed",
                   reason="route blocked by brightshade", check="route_hazard")
        flee = dict(task="survive_pursuit", action="RETREAT_ESCAPE", result="confirmed")
        rows = self.review([box, flee] * 3)
        self.assertEqual([(r["kind"], r["count"], r["other"]) for r in rows],
                         [("blocked", 3, "survive_pursuit")])
        self.assertFalse(self.review([box, flee, dict(box, guid=8)]))
        self.assertFalse(self.review([box, flee, dict(box, reason="route blocked by electric fence")]))
        self.assertFalse(self.review([box, box]))
        self.assertFalse(self.review([box, flee, dict(box, result="confirmed"), flee, box]))

    def test_repeated_ground_reversals(self):
        pick = dict(task="harvest", action="PICKUP", native="PICKUP", guid=7, result="confirmed",
                    target="axe", changes={"items": {"axe": 1}})
        drop = dict(task="store", action="SORT_tool", native="DROP", item="axe", result="confirmed",
                    changes={"items": {"axe": -1}})
        rows = self.review([pick, drop] * 3)
        self.assertEqual([(r["kind"], r["other"], r["guid"], r["count"]) for r in rows],
                         [("redropped", "harvest", 7, 3)])
        self.assertFalse(self.review([pick, drop, dict(pick, guid=8), drop]))
        self.assertFalse(self.review([pick, drop, pick, dict(drop, session="restart")]))
        self.assertFalse(self.review([pick, dict(drop, changes={})] * 3))
        self.assertFalse(self.review([pick, dict(drop, native="CHOP", changes={}, held="axe"), drop] * 3))
        self.assertFalse(self.review([pick, dict(drop, task="harvest")] * 3))

    def test_reversals_require_corresponding_item_deltas(self):
        take = dict(task="bird_trade", action="WITHDRAW_meat", guid=9, result="confirmed",
                    changes={"items": {"meat": 1}})
        store = dict(task="store", action="STORE_meat", guid=9, result="confirmed",
                     changes={"items": {"meat": -1}})
        self.assertEqual(self.review([take, store] * 3)[0]["count"], 3)
        self.assertFalse(self.review([take, store]))
        self.assertFalse(self.review([take, dict(store, guid=8)] * 2))
        self.assertFalse(self.review([take, dict(store, changes={"items": {"meat": -2}})] * 2))
        self.assertFalse(self.review([take, dict(store, action="EAT"), store] * 2))
