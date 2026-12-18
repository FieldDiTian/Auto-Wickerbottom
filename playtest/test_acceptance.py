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

    def test_sets_are_disjoint(self):
        self.assertFalse(set(train.SETS["development"]) & set(train.SETS["acceptance"]))
        self.assertEqual(train.expand_sets(["@acceptance"]), train.SETS["acceptance"])


if __name__ == "__main__":
    unittest.main()
