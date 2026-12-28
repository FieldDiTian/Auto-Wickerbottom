import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

import sv_compare


class ReplayComparison(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.ref, self.run = (Path(tmp.name) / key for key in ("ref", "run"))
        for root in (self.ref, self.run):
            root.mkdir()
            names = ["a", "alias", "b"] + (["added"] if root == self.run else [])
            cases = {}
            for key in names:
                snapshots = {s: dict(day=1, digest=s + ("a" if key == "alias" else key))
                             for s in ("Master", "Caves")}
                cases[key] = dict(start=1, until=3 if key == "alias" else 2, snapshots=snapshots,
                                  account="light", avoid="dark")
            self.write(root, "cases", cases)
            self.write(root, "code", dict(mod_tree_sha256=root.name, development_permissions=True,
                                          approve=False, solo=False, existing_home=False))
            self.write(root, "status", dict(state="finished", active=[], errors={}, stopped=[],
                                            completed=names, trial=True, orders=False, speed=16,
                                            until_death=True))
            self.write(root, "verdict", {k: k != "added" for k in names})

    @staticmethod
    def write(root, key, obj):
        (root / (key + ".json")).write_text(json.dumps(obj))

    def check_rejected(self, key, obj):
        self.write(self.run, key, obj)
        with self.assertRaises(ValueError):
            sv_compare.compare(self.ref, self.run)

    def test_early_death_and_aliases_keep_real_observation_time(self):
        def observation(path, case):
            return dict(days={"a": .5, "alias": 2, "b": 1}[path.name], terminal=path.name == "a",
                        dark=5 if path.name == "a" else 0, damage=0)
        with patch.object(sv_compare, "measure", observation):
            r = sv_compare.compare(self.ref, self.run)
        self.assertAlmostEqual(r["dark_per_day"], 5/3.5)
        self.assertEqual(r["source_mean"], 1)
        self.assertEqual((r["sources"], r["fixed"], r["terminal"]), (2, 3, 1))
        self.assertEqual(r["other_light"], {"added": False})
        self.assertEqual((r["bank_passed"], r["bank_total"]), (3, 4))

    def test_changed_snapshot_or_window(self):
        for shard in ("Master", "Caves"):
            cases = sv_compare.read(self.ref, "cases")
            cases["a"]["snapshots"][shard]["digest"] = "different"
            self.check_rejected("cases", cases)
        cases = sv_compare.read(self.ref, "cases")
        cases["a"]["until"] += 1
        self.check_rejected("cases", cases)

    def test_missing_case_even_if_run_finished(self):
        for file in ("cases", "verdict", "status"):
            obj = sv_compare.read(self.run, file)
            if file == "status":
                obj["completed"].remove("a")
            else:
                del obj["a"]
            self.write(self.run, file, obj)
        self.check_rejected("cases", sv_compare.read(self.run, "cases"))

    def test_permission_drift(self):
        self.check_rejected("code", dict(sv_compare.read(self.run, "code"), solo=True))

    def test_partial_batch_or_missing_verdict(self):
        self.check_rejected("status", dict(sv_compare.read(self.run, "status"), active=["b"]))
        self.write(self.run, "status", dict(sv_compare.read(self.run, "status"), active=[]))
        self.check_rejected("verdict", dict(sv_compare.read(self.run, "verdict"), b=None))

    def test_incomplete_measurements(self):
        case = dict(start=1, until=2)
        start = dict(shard="Master", resident=True, daySeconds=480, sim=5, day=1, shardDarkDamage=0)
        audit = dict(dark_damage=0, seconds=475, counted_darkness={"Master": 0}, terminal=False,
                     darkness={"Master": 0}, credited_seconds=0, exposure_ok=True)
        end = dict(start, day=2, sim=10)
        for row, change in ((dict(end, day=1), {}), (dict(end, sim=20), {}),
                            (dict(end, shardDarkDamage=None), {}), (end, dict(dark_damage=None)),
                            (end, dict(seconds=0)), (end, dict(seconds=float("nan")))):
            with self.subTest(row=row, change=change), patch.object(
                    sv_compare.light_trial, "audit", return_value=dict(audit, **change)), patch.object(
                    sv_compare.light_trial, "read_rows", return_value=[start, row]):
                with self.assertRaises(ValueError):
                    sv_compare.measure(self.run, case)

    def test_log_only_death_may_end_before_dawn(self):
        row = dict(shard="Master", resident=True, daySeconds=480, sim=5, day=1, shardDarkDamage=0)
        audit = dict(dark_damage=125, seconds=90, counted_darkness={"Master": 20}, terminal=True,
                     darkness={"Master": 20}, credited_seconds=0, exposure_ok=False)
        with patch.object(sv_compare.light_trial, "audit", return_value=audit), patch.object(
                sv_compare.light_trial, "read_rows", return_value=[row]):
            self.assertTrue(sv_compare.measure(self.run, dict(start=1, until=2))["terminal"])
