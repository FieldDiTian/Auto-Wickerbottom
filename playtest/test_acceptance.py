import json
from pathlib import Path
import tempfile
import unittest

import acceptance
import train


class AcceptanceTest(unittest.TestCase):
    def run_dir(self, root, samples, deaths=""):
        run = Path(root)
        (run / "mod").mkdir()
        (run / "mod" / "modmain.lua").write_text("-- x\n")
        (run / "code.json").write_text(json.dumps(dict(mod_tree_sha256=train.mod_tree_hash(run / "mod"), acceptance=["fresh-a"])))
        w = run / "fresh-a"
        w.mkdir()
        (w / "samples.jsonl").write_text("".join(json.dumps(s) + "\n" for s in samples))
        (w / "Master.log").write_text(deaths)
        return run

    def sample(self, day, sim):
        return dict(resident=True, ghost=False, hp=100, day=day, sim=sim, daySeconds=480, shard="Master", season="autumn")

    def test_hundred_days_alive_passes(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = self.run_dir(tmp, [self.sample(1, 0), self.sample(101, 480 * 100)])
            self.assertTrue(acceptance.verdict(run, 100)["passed"])

    def test_short_or_edited_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = self.run_dir(tmp, [self.sample(1, 0), self.sample(60, 480 * 59)])
            self.assertFalse(acceptance.verdict(run, 100)["passed"])
        with tempfile.TemporaryDirectory() as tmp:
            run = self.run_dir(tmp, [self.sample(1, 0), self.sample(101, 480 * 100)])
            (run / "mod" / "modmain.lua").write_text("-- edited\n")
            v = acceptance.verdict(run, 100)
            self.assertFalse(v["frozen"] or v["passed"])

    def test_rounding_cannot_finish_a_day(self):
        with tempfile.TemporaryDirectory() as tmp:
            run = self.run_dir(tmp, [self.sample(1, 0), self.sample(100, 47999)])
            self.assertFalse(acceptance.verdict(run, 100)["passed"])

    def test_solo_requires_continuous_unassisted_life_from_cycle_zero(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            def check(change, at=0):
                rows = []
                for i in range(97):
                    s = self.sample(1+i//96, i*5)
                    s.update(solo=True, player=True, prefab="wickerbottom", invincible=False, guid=1,
                             deaths=0, clients=0, directed=False, cycle=i//96, dayFraction=(i%96)/96)
                    if i == at:
                        s.update(change)
                    rows.append(json.dumps(s))
                (root / "samples.jsonl").write_text("\n".join(rows))
                return acceptance.solo_evidence(root, 1)
            self.assertTrue(check({}))
            self.assertFalse(check(dict(resident=False), 50))
            self.assertFalse(check(dict(guid=2), 50))
            self.assertFalse(check(dict(dayFraction=.01), 50))
            self.assertFalse(check(dict(guid=None), 50))
            for change in (dict(cycle=1),dict(dayFraction=.001),dict(clients=1),dict(invincible=True),
                           dict(guid=2),dict(player=False),dict(directed=True),dict(ghost=True),
                           dict(prefab="wilson"),dict(deaths=1),dict(sim=-3)):
                self.assertFalse(check(change),change)

    def test_sets_are_disjoint(self):
        self.assertFalse(set(train.SETS["development"]) & set(train.SETS["acceptance"]))
        self.assertEqual(train.expand_sets(["@acceptance"]), train.SETS["acceptance"])


if __name__ == "__main__":
    unittest.main()
