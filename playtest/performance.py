"""Run one isolated dedicated process with inherited stdin and capture its performance windows."""
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys
import threading
import time


def rss_kib(pid):
    # Both Darwin and Linux ps report the resident set in KiB for one PID.
    try:
        proc = subprocess.run(["ps", "-p", str(pid), "-o", "rss="], capture_output=True, timeout=2)
        if proc.returncode == 0:
            return int(proc.stdout.strip())
    except (OSError, ValueError, subprocess.TimeoutExpired):
        pass


class Recorder:
    def __init__(self, out, pid):
        self.out = out
        self.pid = pid
        self.lock = threading.Lock()
        self.samples = []
        self.scenario = "default"
        self.started = self.window = time.monotonic()

    def write(self, row):
        row.update(pid=self.pid, observed_utc=datetime.now(timezone.utc).isoformat(),
                   run_elapsed_s=round(time.monotonic() - self.started, 3))
        self.out.write(json.dumps(row, ensure_ascii=False, separators=(",", ":")) + "\n")
        self.out.flush()

    def flush_rss(self):
        with self.lock:
            self._flush_rss()

    def _flush_rss(self):
        if self.samples:
            self.write({"kind": "process_rss", "scenario": self.scenario,
                        "window_start_s": round(self.window-self.started, 3), "count": len(self.samples),
                        "last_kib": self.samples[-1], "peak_kib": max(self.samples),
                        "mean_kib": round(sum(self.samples)/len(self.samples), 1)})
        self.samples.clear()
        self.window = time.monotonic()

    def sample(self, stop):
        while not stop.is_set():
            with self.lock:
                window = self.window
            value = rss_kib(self.pid)
            with self.lock:
                if value is not None and self.window == window:
                    self.samples.append(value)
                if time.monotonic() - self.window >= 30:
                    self._flush_rss()
            stop.wait(5)

    def lua_line(self, line):
        marker = b"[WickerPerf] "
        if marker not in line:
            return
        try:
            row = json.loads(line.partition(marker)[2])
            if not isinstance(row, dict) or row.get("kind") not in ("scenario", "timing"):
                return
        except (UnicodeError, ValueError):
            return
        with self.lock:
            if row["kind"] == "scenario":
                self._flush_rss()
                self.scenario = row["scenario"]
            elif row.get("clock_source") != "walltime":
                # Old modules reported 0/1000 ms frame intervals on this host.
                # Keep workload counts, but do not publish those quantized
                # samples as millisecond latency measurements.
                row = {"kind": "unavailable_timing", "scenario": row.get("scenario"),
                       "reason": "high_resolution_wall_clock_missing",
                       "task_ticks": row.get("task_ticks", {})}
            self.write(row)


def run(destination, argv):
    # The child inherits the original interactive DST console. Relay its output
    # byte-for-byte so the existing launchers and world scenarios keep their logs.
    with Path(destination).open("a", encoding="utf-8") as output:
        child = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        recorder = Recorder(output, child.pid)
        stop = threading.Event()
        thread = threading.Thread(target=recorder.sample, args=(stop,))
        thread.start()
        try:
            for line in child.stdout:
                sys.stdout.buffer.write(line)
                sys.stdout.buffer.flush()
                recorder.lua_line(line)
            return child.wait()
        finally:
            stop.set()
            if child.poll() is None:
                child.terminate()
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()
            thread.join()
            recorder.flush_rss()
            child.stdout.close()


if __name__ == "__main__":
    sys.exit(run(sys.argv[1], sys.argv[2:]))
