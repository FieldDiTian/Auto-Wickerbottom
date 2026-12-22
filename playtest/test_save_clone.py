"""Run with python3 playtest/test_save_clone.py. No game processes are started."""
import configparser
from contextlib import ExitStack
import io
import os
import shutil
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import Mock, patch

import launch


SESSION = "ABCDEF018921BCDE"


class SaveClone(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.source = self.root / "source"
        self.cluster = self.source / "state/DoNotStarveTogether/WickerTest"
        self.master = self.cluster / "Master"
        self.save = self.master / "save"
        self.folder = self.save / "session" / SESSION
        self.user = self.folder / "C7USER"
        self.user.mkdir(parents=True)
        self.dest = self.root / "copy"
        self.dest.mkdir()
        (self.cluster / "cluster.ini").write_text(
            "[NETWORK]\nlan_only_cluster=true\noffline_cluster=true\ncluster_name=Old Name\n[SHARD]\nshard_enabled=false\n")
        (self.master / "server.ini").write_text(
            "[SHARD]\nis_master=true\n[NETWORK]\nserver_port=11013\n[ACCOUNT]\nencode_user_path=true\n")
        (self.master / "modoverrides.lua").write_text(
            "return { autonomous_wickerbottom = { enabled = true, configuration_options = { mode = \"home\" } } }")
        (self.save / "shardindex").write_text(f'KLEI     1 return {{session_id="{SESSION}"}}')
        (self.save / "shardindex_time").write_text("KLEI     1 return {created=1,saved=2}")
        self.world(4)
        (self.user / "0000000003").write_bytes(b'\x03\x18\x00return {prefab="wilson"}\x00\xff')
        (self.user / "0000000003.meta").write_bytes(b'return {character="wilson"}\x00')

    def world(self, n):
        target = self.folder / f"{n:010}"
        target.write_text('local savedata = {}\nsavedata["map"] = {}\n'
                          f'savedata["meta"] = {{session_identifier="{SESSION}"}}\nreturn savedata\n')
        target.with_suffix(".meta").write_bytes(b"return {clock={},seasons={}}\x00")

    def prepare(self):
        return launch.prepare_saved_world(self.source, self.dest)

    def rejected(self):
        with patch.object(launch.time, "sleep"), self.assertRaises((RuntimeError, ValueError)):
            self.prepare()
        self.assertFalse((self.dest / "restored-save").exists())

    def test_independent_copy_and_new_lan_config(self):
        (self.save / "server_temp").mkdir()
        (self.save / "server_temp/server_save").write_bytes(b"transient")
        def fingerprint():
            return {p.relative_to(self.source): (p.read_bytes(), p.stat().st_mtime_ns)
                    for p in self.source.rglob("*") if p.is_file()}
        before = fingerprint()
        self.assertEqual(self.prepare(), (SESSION, "0000000004"))
        app = self.dest / "WickerDedicated.app/Contents"
        (app / "mods").mkdir(parents=True)
        (app / "MacOS").mkdir()
        stub = self.root / "python3"
        stub.write_text('#!/bin/sh\nexit 0\n')
        stub.chmod(0o755)
        env = dict(os.environ, PATH=str(self.root) + ":" + os.environ["PATH"], DST_APP=str(app.parent),
                   DST_TEST_PORT="11016", DST_TEST_CLUSTER_NAME="Cold Clone", DST_TEST_MODE="home",
                   DST_TEST_ENCODE_USERS="true")
        subprocess.run([str(launch.PROJECT / "run-isolated.sh"), str(self.dest), "--prepared-save"],
                       env=env, check=True, capture_output=True)
        clone = self.dest / "state/DoNotStarveTogether/WickerTest"
        config = configparser.ConfigParser()
        config.read([clone / "cluster.ini", clone / "Master/server.ini"])
        self.assertEqual(config["NETWORK"]["cluster_name"], "Cold Clone")
        self.assertEqual(config.getint("NETWORK", "server_port"), 11016)
        self.assertTrue(config.getboolean("NETWORK", "offline_cluster"))
        self.assertTrue(config.getboolean("ACCOUNT", "encode_user_path"))
        self.assertFalse((clone / "Master/save/server_temp").exists())
        copyuser = clone / f"Master/save/session/{SESSION}/C7USER/0000000003"
        self.assertEqual(copyuser.read_bytes(), (self.user / "0000000003").read_bytes())
        copyuser.write_bytes(b"clone-only")
        self.assertEqual(fingerprint(), before)

    def test_racing_source(self):
        copy = launch.shutil.copy2
        called = False
        def racing(src, dest):
            nonlocal called
            copy(src, dest)
            if not called:
                called = True
                self.world(5)
        with patch.object(launch.shutil, "copy2", racing), patch.object(launch.time, "sleep") as retry:
            self.assertEqual(self.prepare(), (SESSION, "0000000005"))
            retry.assert_called_once()
        self.assertTrue((self.dest / "restored-save/session" / SESSION / "0000000005.meta").exists())

    def test_paired_clone_preserves_both_shards(self):
        config = self.cluster / "cluster.ini"
        config.write_text(config.read_text().replace("shard_enabled=false", "shard_enabled=true"))
        cave = self.cluster / "Caves"
        shutil.copytree(self.master, cave)
        (cave / "server.ini").write_text("[SHARD]\nis_master=false\nid=82356\n[NETWORK]\nserver_port=11016\n")
        cave_user = cave / "save/session" / SESSION / "C7USER/0000000003"
        cave_user.write_bytes(b'return {prefab="wilson", marker="in-cave"}')
        self.assertEqual(self.prepare(), (SESSION, "0000000004"))
        preserved = self.dest / "restored-caves" / cave_user.relative_to(cave / "save")
        self.assertEqual(cave_user.read_bytes(), preserved.read_bytes())
        self.assertNotEqual(preserved.read_bytes(), (self.dest / "restored-save" / cave_user.relative_to(cave / "save")).read_bytes())

    def test_incomplete_or_damaged(self):
        self.world(5)
        latest = self.folder / "0000000005"
        latest.unlink()
        self.rejected()  # An orphaned .meta must not fall back to generation 4.
        latest.write_bytes(b"not savedata")
        self.rejected()
        self.world(5)
        latest.write_bytes(latest.read_bytes().replace(SESSION.encode(), b"F" * 16))
        self.rejected()
        self.world(5)
        (self.user / "0000000003").write_bytes(b"corrupt")
        self.rejected()

    def test_user_saved_again_in_same_generation(self):
        player = self.user / "0000000003"
        copy = launch.shutil.copy2
        changed = False

        def resave(src, dest):
            nonlocal changed
            copy(src, dest)
            if not changed and src == player.resolve():
                changed = True
                player.write_bytes(player.read_bytes() + b"\x01")

        with patch.object(launch.shutil, "copy2", resave), patch.object(launch.time, "sleep") as retry:
            self.prepare()
            retry.assert_called_once()
        self.assertEqual((self.dest / "restored-save" / player.relative_to(self.save)).read_bytes(), player.read_bytes())

    def test_public_multishard_linked_or_empty(self):
        cfg = self.cluster / "cluster.ini"
        original = cfg.read_text()
        cfg.write_text(original.replace("offline_cluster=true", "offline_cluster=false"))
        self.rejected()
        cfg.write_text(original)
        other = self.cluster / "Caves/server.ini"
        other.parent.mkdir()
        other.touch()
        self.rejected()
        other.unlink()
        old = self.user / "0000000003.meta"
        elsewhere = self.root / "elsewhere"
        old.rename(elsewhere)
        old.symlink_to(elsewhere)
        self.rejected()
        self.source = self.root / "empty"
        self.source.mkdir()
        self.rejected()

    def test_running_steam_client_prevents_observer(self):
        with patch.object(launch.subprocess, "run", return_value=Mock(returncode=0)), \
                patch.object(launch.subprocess, "Popen") as start, ExitStack() as jobs:
            with self.assertRaisesRegex(RuntimeError, "Steam game running"):
                launch.join(jobs, None, self.root, self.dest, self.root / "profile", 11016, "copy", "wilson")
            start.assert_not_called()

    def test_lobby_paths_and_failed_native_load(self):
        profile = self.root / "profile"
        log = profile / "DoNotStarveTogether/client_log.txt"
        log.parent.mkdir(parents=True)
        proc = Mock(stdin=io.StringIO())
        proc.poll.return_value = 0
        def path(selected, reconnect, allow_saved):
            proc.stdin = io.StringIO()
            def wait(server, filepath, pattern, *args, **kwargs):
                if "IN_WORLD" in pattern:
                    log.write_text("[00:00:05]: [WickerTest] SELECT wilson\n" if selected else "")
                return {1: "542"}
            with patch.object(launch.subprocess, "run", return_value=Mock(returncode=1)), \
                    patch.object(launch.subprocess, "Popen", return_value=proc), patch.object(launch, "wait_for", wait), \
                    patch.object(launch, "start_observer_ticket", return_value=None), ExitStack() as jobs:
                return launch.join(jobs, None, self.root, self.dest, profile, 11016, "copy", "wilson", reconnect, allow_saved)[1]
        self.assertEqual(path(False, False, True), "542")
        self.assertEqual(path(True, False, True), "542")
        self.assertEqual(path(False, True, False), "542")
        with self.assertRaises(RuntimeError):
            path(True, True, False)
        log.write_text(f"[00:00:01]: running worldgen_main.lua\n[00:00:09]: Loading world: session/{SESSION}/0000000004\n")
        with self.assertRaisesRegex(RuntimeError, "did not restore"):
            launch.wait_for(None, log, "Loading world:", 1, reject=r"running worldgen_main\.lua")

    def test_only_this_observer_can_finish_registration(self):
        ticket = launch.start_observer_ticket(self.source)
        path, token = ticket
        self.assertEqual(path.read_bytes(), f"KLEI     1 wait {token}".encode())
        launch.remove_observer_ticket(path, "not_the_owner")
        self.assertTrue(path.exists())
        log = self.root / "client.log"
        log.write_text("[00:00:06]: [WickerTest] OBSERVER_ID 815 OU_test_local\n")
        original = launch.wait_for
        def wait(server, location, pattern, *args, **kwargs):
            if location == self.master.resolve() / "server_log.txt":
                self.assertEqual(path.read_bytes(), f"KLEI     1 grant {token} 815 OU_test_local".encode())
                location.write_text(f"[00:00:07]: [WickerTest] OBSERVER_PROTECTED 815 {token}\n")
            return original(server, location, pattern, *args, **kwargs)
        with patch.object(launch, "wait_for", wait):
            launch.register_observer(None, None, log, r"^\[[\d:]+\]: \[WickerTest\] ", ticket)
        self.assertFalse(path.exists())

    def test_launcher_arguments(self):
        shell = str(launch.PROJECT / "run-isolated.sh")
        result = subprocess.run([shell, "--from-save", str(self.source), "--attach", str(self.source)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        result = subprocess.run([shell, "--from-save", str(self.root / "missing"), "--check-reconnect"],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Expected a saved isolated run", result.stderr)
        with patch.dict(os.environ, DST_TEST_PORT="11013"), self.assertRaises(RuntimeError):
            launch.free_port(exclude=range(11013, 11016))

    def test_attach_keeps_observer_on_stdin_eof(self):
        for data in ("", "q\n"):
            with self.subTest(stdin=data):
                client = Mock()
                client.poll.side_effect = [None, None, 0]
                with patch.object(launch.sys, "stdin", io.StringIO(data)), \
                        patch.object(launch.select, "select", return_value=([True], [], [])), \
                        patch.object(launch, "installed_game"), patch.object(launch, "observer_profile"), \
                        patch.object(launch, "join", return_value=(client, None)), \
                        patch.object(launch.time, "sleep") as sleep, ExitStack() as cleanup:
                    launch.attach(Mock(attach=self.source, character="wilson"), cleanup)
                if data:
                    sleep.assert_not_called()
                else:
                    sleep.assert_called_once_with(1)


if __name__ == "__main__":
    unittest.main()
