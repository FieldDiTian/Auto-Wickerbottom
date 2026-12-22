"""The reference adviser client's mailbox (tools/wicker_adviser.py), offline."""
import importlib.util
import json
import tempfile
import threading
import time
import unittest
from pathlib import Path

SPEC = importlib.util.spec_from_file_location(
    "wicker_adviser", Path(__file__).resolve().parents[1] / "tools/wicker_adviser.py")
adviser = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(adviser)


class MailboxTest(unittest.TestCase):
    def setUp(self):
        holder = tempfile.TemporaryDirectory()
        self.addCleanup(holder.cleanup)
        self.folder = Path(holder.name)
        self.box = adviser.Mailbox(self.folder)

    def write(self, name, value, header=True):
        (self.folder / name).write_bytes((adviser.HEADER if header else b"") + json.dumps(value).encode())

    def test_reads_with_and_without_the_game_header(self):
        self.write(adviser.BRIEF, {"schema": 1, "seq": 3})
        self.assertEqual(self.box.brief()["seq"], 3)
        self.write(adviser.TOOLS, {"mode": "advise", "tools": []}, header=False)
        self.assertEqual(self.box.tools()["mode"], "advise")

    def test_send_waits_for_its_own_reply(self):
        self.write(adviser.BRIEF, {"inbox": {"replies": [{"id": "someone-else", "results": []}]}})

        def game():
            deadline = time.monotonic() + 5
            while time.monotonic() < deadline and not (self.folder / adviser.INBOX).exists():
                time.sleep(0.05)
            raw = (self.folder / adviser.INBOX).read_bytes()
            self.assertTrue(raw.startswith(adviser.HEADER))
            message = json.loads(raw[len(adviser.HEADER):])
            self.assertEqual(message["author"], "unit")
            self.assertEqual(message["calls"][0]["tool"], "say")
            self.write(adviser.BRIEF, {"inbox": {"replies": [{"id": message["id"], "results": [{"tool": "say", "ok": True}]}]}})

        thread = threading.Thread(target=game)
        thread.start()
        results = self.box.send([{"tool": "say", "args": {"text": "你好"}}], author="unit", timeout=5)
        thread.join()
        self.assertEqual(results, [{"tool": "say", "ok": True}])
        self.assertFalse((self.folder / (adviser.INBOX + ".tmp")).exists())

    def test_send_times_out_when_the_game_is_silent(self):
        self.write(adviser.BRIEF, {"inbox": {"replies": []}})
        with self.assertRaises(TimeoutError):
            self.box.send([], timeout=0.6)


if __name__ == "__main__":
    unittest.main()
