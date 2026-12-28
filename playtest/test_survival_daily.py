import json
import tempfile
import unittest
from pathlib import Path

import survival_daily as ledger
import trial_report


def sample(i):
    return dict(shard="Master", day=1+i//96, sim=i*5, daySeconds=480, hp=100, resident=True,
                guid=12, hunger=120, sanity=245-i*.25, temperature=25, phase="day", in_light=True)


class Daily(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def test_native_day_receipts_and_rolling_window(self):
        rows = [sample(i) for i in range(481)]
        for i, r in enumerate(rows):
            counts = dict.fromkeys(ledger.SECONDS, 0)
            counts.update(ate=i, spent=i, combat=i/10, other=0, dark=i, hot=0)
            r.update(totals=counts, shardDarkDamage=10 if i>=96 else 0, frame=1/30, stock=dict(food=225, demand=75),
                     dusk=dict(sim=300, fuel=360, night=150))
        (self.root/"Master.log").write_text("[Wickerbot] STRATEGY day 1 autumn(20 left) | forage=70±0/d food=2 fuel=30s n=0\n")
        (self.root/"Master.trace.jsonl").write_text(json.dumps(dict(type="outcome", native="EAT", sim=480, status="confirmed")))
        days = ledger.daily(self.root, rows)
        self.assertEqual(len(days), 5)
        self.assertTrue(all(d["complete"] for d in days))
        self.assertEqual(days[0]["confirmed"], {"EAT": 1})
        self.assertEqual(days[1]["confirmed"], {})
        self.assertEqual(days[0]["forecast"]["forage"], 70)
        self.assertEqual(days[0]["stock_days"], 3)
        self.assertEqual(days[0]["supply_ratio"], 1)
        self.assertEqual(days[0]["stock_change"], 0)
        self.assertEqual(days[0]["intake_ratio"], 1)
        self.assertAlmostEqual(days[0]["first10_gap_to_date"], 28.8)
        self.assertIsNone(days[-1]["food_gate"])
        self.assertEqual(days[0]["dusk_nights"], 2.4)
        self.assertIsNone(days[1]["dusk_nights"])
        self.assertAlmostEqual(days[1]["dark"], 3.2)
        self.assertEqual(days[0]["dark_damage"], 10)
        self.assertEqual(days[1]["dark_damage"], 0)
        self.assertIsNone(days[3]["sanity_5d"])
        self.assertEqual(days[4]["sanity_5d"], -120)

    def test_food_uses_net_stock_and_locks_first_ten_days(self):
        rows = [dict(day=i, source="native", complete=True, ate=75, spent=75,
                     stock_change=0, stock_days=3, starving=0, hunger_min=90) for i in range(1,13)]
        rows[0].update(stock_change=225, ate=50, spent=50)
        rows[1].update(ate=100, spent=100)
        rows[10].update(stock_change=-75, stock_days=2)
        rows[11].update(stock_change=75)
        ledger.food_progress(rows)
        self.assertIsNone(rows[8]["food_gate"])
        self.assertTrue(rows[9]["food_gate"])
        self.assertEqual(rows[11]["first10_ratio_to_date"],1.3)
        self.assertFalse(rows[11]["food_gate"])
        rows[2]["starving"] = 1/30
        ledger.food_progress(rows)
        self.assertFalse(rows[9]["food_gate"])
        rows[2]["complete"] = False
        ledger.food_progress(rows)
        self.assertIsNone(rows[9]["food_gate"])

    def test_partial_legacy_and_ghost(self):
        rows = [sample(i) for i in range(5)]
        rows[0].update(phase="night", in_light=False, temperature=-1)
        rows[1].update(temperature=71, hunger=0)
        rows[3]["ghost"] = True
        d, = ledger.daily(self.root, rows)
        self.assertFalse(d["complete"])
        self.assertEqual(d["seconds"], 10)
        for k in ("intake_ratio","home","other","combat","dusk_nights","confirmed"):
            self.assertIsNone(d.get(k))
        for k in ("cold","hot","dark","starving"):
            self.assertEqual(d[k], 5)

    def test_missing_sample(self):
        rows = [sample(i) for i in range(97) if i != 10]
        self.assertFalse(ledger.daily(self.root,rows)[0]["complete"])

    def test_facility_losses_and_restoration(self):
        rows = [sample(i) for i in range(4)]
        event = dict(name="cookpot", cause="burnt", sim=4)
        for i, r in enumerate(rows):
            r["home"] = dict(settled=True, counts=dict(cookpot=int(i in (0,3)), fields=int(i==0)),
                             events=[event] if i else [], losses=int(i>0))
        d, = ledger.daily(self.root, rows)
        self.assertEqual(d["home"]["losses"], 2)
        pot, field = d["home"]["events"]
        self.assertAlmostEqual(pot["restored_days"], 11/480)
        self.assertIsNone(field["restored_days"])
        self.assertEqual(field["cause"], "tile_missing")
        self.assertNotIn("restored_days", event)

    def test_death_cumulative_damage(self):
        (self.root/"Master.log").write_text(
            '[00:01:02]: [Training] DAMAGE day=2 {"cold":5}\n'
            '[00:01:03]: [Training] DEATH day=2 {"losses":{"cold":8,"hound":10}}\n')
        self.assertEqual(trial_report.world(self.root)["damage_by_cause"], {"cold":8,"hound":10})


if __name__ == "__main__":
    unittest.main()
