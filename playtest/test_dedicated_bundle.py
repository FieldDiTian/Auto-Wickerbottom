"""Verify that only private library copies enter the test signing step."""
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

import launch


class IsolatedSigning(unittest.TestCase):
    def test_private_dependencies(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            originals = base / "Steam.app" / "Contents"
            for part in ("MacOS", "Library", "Resources", "data"):
                (originals / part).mkdir(parents=True)
            for name in (launch.DEDICATED, "dst_crashreporter"):
                (originals / "MacOS" / name).write_bytes(b"original")
            (originals / "Info.plist").write_bytes(plistlib.dumps({}))
            lib = originals / "Library" / "game.dylib"
            lib.write_bytes(b"original")
            (lib.parent / "link.dylib").symlink_to(lib)
            run = base / "isolated"
            def sign(args, check):
                self.assertTrue(check)
                target = Path(args[-1])
                self.assertIn(run.resolve(), target.resolve().parents)
                if target.is_file():
                    target.write_bytes(b"private")
            with patch.object(launch.subprocess, "run", side_effect=sign):
                app = launch.dedicated_bundle(originals.parent, run)
            self.assertEqual(lib.read_bytes(), b"original")
            for name in ("game.dylib", "link.dylib"):
                private = app / "Contents" / "Library" / name
                self.assertFalse(private.is_symlink())
                self.assertEqual(private.read_bytes(), b"private")
