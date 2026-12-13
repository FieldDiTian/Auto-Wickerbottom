import json
import tempfile
import unittest
from pathlib import Path

from training_stats import world_report


class HouseholdEvidence(unittest.TestCase):
    def test_first_life_and_confirmed_work(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            rows = [dict(shard="Master", sim=i*480, day=10+i, dayFraction=.25,
                         daySeconds=480, clients=0, observed_unix=100+i*20,
                         resident=True, hp=125, ghost=False) for i in range(3)]
            sample = lambda row: "[00:00:01]: [Training] SAMPLE " + json.dumps(row) + "\n"
            def step(task, action, target):
                return (f"[00:00:02]: [Wickerbot] TASK {task} step cause=native action completed "
                        f"confirmed=1 action={action} run=1 target={target} day=11\n")
            (root/"result.json").write_text("{}")
            (root/"samples.jsonl").write_text("".join(json.dumps(r)+"\n" for r in rows))
            log = root/"Master.log"
            prefix = sample(rows[0]) + sample(rows[1]) + step("farm","WALKTO","farm_plant")
            log.write_text(prefix+sample(rows[2]))
            report = world_report(root,2)[0]
            self.assertEqual(report["continuous_survival"]["verdict"],"passed")
            self.assertEqual(report["household"]["days_without_confirmed_work"],[11])
            self.assertEqual(report["survival_with_daily_housework"]["verdict"],"failed")
            log.write_text(prefix+step("collect_dishes","HARVEST","cookpot")+sample(rows[2]))
            report = world_report(root,2)[0]
            self.assertEqual(report["household"]["by_day"],{11: {"shared_meal":1}})
            self.assertEqual(report["survival_with_daily_housework"]["verdict"],"passed")
            death = "[00:00:02]: [Wickerbot] INCIDENT death entity=wickerbottom cause=hunger source=- stimulus=- day=11\n"
            log.write_text(prefix+death+step("farm","PLANTSOIL","farm_soil")+sample(rows[2]))
            report = world_report(root,2)[0]
            self.assertFalse(report["household"]["by_day"])
            self.assertEqual(report["survival_with_daily_housework"]["verdict"],"failed")
