"""Observe native sewing, cane travel, tool work and return on one disposable DST server."""
from contextlib import ExitStack
import os
from pathlib import Path
import re
import tempfile

from core_world import start
from farm_world import send
from launch import PROJECT, dedicated_bundle, free_port, installed_game, wait_for


def verify_saved_repairs(root, log):
    folder = root / "state/DoNotStarveTogether/WickerTest/Master/save/session"
    saves = [file for file in folder.glob("*/*") if file.name.isdigit()]
    latest = max(saves, key=lambda file: int(file.name))
    records = re.findall(r'(?<=[,{])repair=\{([^{}]+)\}', latest.read_text())
    native = re.findall(r'^\[[\d:]+\]: \[RepairCaneQA\] SEW\s+(\w+)\s+\d+\s+([.\d]+)\s+([.\d]+)\s+(\d+)\s+(\d+)', log.read_text(), re.M)
    if len(native) != 4 or len({row[0] for row in native}) != 4:
        raise RuntimeError(f"Expected four distinct native sewing receipts in {log}")
    for prefab, before, after, start, end in native:
        expected = dict(before=float(before), after=float(after), usesBefore=float(start), usesAfter=float(end))
        for record in records:
            if f'prefab="{prefab}"' in record and 'tool="sewing_kit"' in record:
                numbers = {k: float(v) for k, v in re.findall(r'(\w+)=(-?[\d.]+)', record)}
                if all(numbers.get(k) == v for k, v in expected.items()):
                    break
        else:
            raise RuntimeError(f"{latest} is missing the measured sewing receipt for {prefab}")
    print(f"Verified four native sewing receipts in world save {latest.name}.", flush=True)


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-repair-cane-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(free_port()))
    log = root / "test.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"Spawning player at:", 120)
        send(server, (PROJECT / "playtest/fixtures/repair_cane.lua").read_text())
        result = wait_for(server, log, r"^\[[\d:]+\]: \[RepairCaneQA\] (PASS|FAIL).*", 230)
        print(result[0], flush=True)
        if result[1] != "PASS":
            raise RuntimeError(str(log))
    verify_saved_repairs(root, log)


if __name__ == "__main__":
    run()
