"""Run with python3 playtest/test_relay.py. No game processes are started."""
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import launch  # noqa: E402
import relay  # noqa: E402

SESSION = "ABCDEF018921BCDE"


class Relay(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.run_dir = self.root / "run"
        cluster = self.run_dir / "state/DoNotStarveTogether/WickerTest"
        self.master = cluster / "Master"
        self.save = self.master / "save"
        folder = self.save / "session" / SESSION
        user = folder / "C7USER"
        user.mkdir(parents=True)
        (cluster / "cluster.ini").write_text(
            "[NETWORK]\nlan_only_cluster=true\noffline_cluster=true\ncluster_name=Run\n[SHARD]\nshard_enabled=false\n")
        (self.master / "server.ini").write_text(
            "[SHARD]\nis_master=true\n[NETWORK]\nserver_port=11013\n[ACCOUNT]\nencode_user_path=true\n")
        (self.master / "modoverrides.lua").write_text(
            "return { autonomous_wickerbottom = { enabled = true, configuration_options = { mode = \"home\" } } }")
        (self.save / "shardindex").write_text(f'KLEI     1 return {{session_id="{SESSION}"}}')
        target = folder / "0000000004"
        target.write_text('local savedata = {}\nsavedata["map"] = {}\n'
                          f'savedata["meta"] = {{session_identifier="{SESSION}"}}\nreturn savedata\n')
        target.with_suffix(".meta").write_bytes(b"return {clock={},seasons={}}\x00")
        (user / "0000000003").write_bytes(b'\x03\x18\x00return {prefab="wilson"}\x00\xff')
        (user / "0000000003.meta").write_bytes(b'return {character="wilson"}\x00')
        self.log = self.root / "server.log"
        self.log.write_text("[00:01:00]: [Wickerbot] RELAY celestial celestial_C003 day=12 version=0.4.0\n")
        patches = [patch.object(relay, "ROOT", self.root / "relay"),
                   patch.object(relay, "REGISTRY", self.root / "registry.json")]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)

    def test_record_is_a_valid_source_run(self):
        line, node, day, ver = relay.relay_lines(self.log.read_text())[0]
        self.assertEqual((line, node, day, ver), ("celestial", "celestial_C003", 12, "0.4.0"))
        entry = relay.record(self.run_dir, node, line, day, self.log)
        self.assertEqual((entry["session"], entry["generation"]), (SESSION, "0000000004"))
        self.assertEqual(entry["version"], relay.version())
        self.assertIn("cave_entrance", entry["criterion"])
        self.assertTrue(Path(entry["log"]).is_file())
        # launch.py --from-save accepts it, and it can be cloned again.
        dest = self.root / "next"
        dest.mkdir()
        launch.source_settings(Path(entry["path"]))
        self.assertEqual(launch.prepare_saved_world(Path(entry["path"]), dest), (SESSION, "0000000004"))
        # Registered, listed, latest.
        reg = json.loads((self.root / "registry.json").read_text())
        self.assertEqual([e["id"] for e in reg["snapshots"]], [entry["id"]])
        self.assertEqual(relay.latest("celestial")["id"], entry["id"])
        self.assertIsNone(relay.latest("shadow"))
        self.assertEqual(relay.find(entry["id"])["node"], "celestial_C003")

    def test_copy_is_independent_of_later_saves(self):
        entry = relay.record(self.run_dir, "celestial_C003")
        (self.save / "session" / SESSION / "0000000004").write_text("changed")
        copied = Path(entry["path"]) / "state/DoNotStarveTogether/WickerTest/Master/save/session" / SESSION / "0000000004"
        self.assertIn("savedata", copied.read_text())

    def test_damaged_save_is_refused(self):
        (self.save / "session" / SESSION / "0000000004").write_text("garbage")
        with patch.object(relay.time, "sleep"), self.assertRaises(RuntimeError):
            relay.record(self.run_dir, "celestial_C003")
        self.assertEqual(relay.load()["snapshots"], [])

    def test_overlay_criterion(self):
        self.assertIn("hermitLevel", relay.criterion("celestial_C034"))


if __name__ == "__main__":
    unittest.main()
