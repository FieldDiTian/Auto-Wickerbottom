"""Audit native day phase changes under concurrent single-tick stepping."""
import argparse
import json
import time
from dst_async import AsyncWorlds


def audit(count, paired, speed):
    total = 8800
    before = time.perf_counter()
    with AsyncWorlds(count, paired=paired, speed=speed, loaders=6) as pool:
        ready = {}
        while len(ready)<count:
            for i, _, reset, obs in pool.receive():
                assert reset and obs["clockphase"] == "day"
                ready[i] = obs
        changes = [{} for _ in range(count)]
        skew = [0.0]*count
        completed = 0
        start = time.perf_counter()
        for i in range(count):
            pool.send(i, 2)
        while completed < count:
            for i, ep, reset, obs in pool.receive():
                n = obs["idx"]-1
                assert ep == 1 and not reset and not obs["done"]
                assert obs["tick"] == ready[i]["tick"]+n
                phase = obs["clockphase"]
                if phase != "day":
                    changes[i].setdefault(phase, obs["tick"])
                if paired:
                    peer = obs["peer"]
                    assert peer["tick"] == ready[i]["peer"]["tick"]+n
                    phase = peer["clockphase"]
                    if phase != "day":
                        changes[i].setdefault("cave_"+phase, obs["tick"])
                    delta = (obs["time"]-peer["time"]+.5)%1-.5
                    skew[i] = max(skew[i], abs(delta)*14400)
                if n == total:
                    completed += 1
                else:
                    pool.send(i, 2 if n//40%2 == 0 else 6)
        finish = time.perf_counter()
    assert all("night" in row and "dusk" in row for row in changes)
    if paired:
        assert all("cave_night" in row and "cave_dusk" in row for row in changes)
    print(json.dumps(dict(speed=speed, paired=paired, count=count, changes=changes,
                          max_skew_ticks=skew, samples=count*total,
                          rate=count*total/(finish-start),
                          inclusive=count*total/(time.perf_counter()-before))))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--workers", type=int, default=4)
    p.add_argument("--paired", action="store_true")
    p.add_argument("--speed", type=int, default=128)
    args = p.parse_args()
    audit(args.workers, args.paired, args.speed)
