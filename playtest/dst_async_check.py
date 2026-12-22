"""Benchmark asynchronous native actions and verify overlap with a cold load."""
import argparse
import json
import time
from dst_async import AsyncWorlds


def check(workers, steps):
    start = time.perf_counter()
    with AsyncWorlds(workers) as pool:
        initial = {}
        while len(initial) < workers:
            for i, episode, reset, state in pool.receive():
                assert episode == 1 and reset and state["idx"] == 1
                initial[i] = state["tick"]
        loaded = time.perf_counter()
        counts = [0] * workers
        for i in range(workers):
            pool.send(i, 2)
        while min(counts) < steps:
            for i, episode, reset, state in pool.receive():
                assert episode == 1 and not reset and not state["done"]
                counts[i] += 1
                assert state["tick"] == initial[i] + counts[i]
                if counts[i] < steps:
                    pool.send(i, 2 if counts[i] // 45 % 2 == 0 else 6)
        wall = time.perf_counter() - loaded
        print(json.dumps(dict(boot=loaded-start, counts=counts, seconds=wall,
                              rate=sum(counts)/wall)), flush=True)
        pool.reset(0)
        pool.send(1, 1)
        overlap = 0
        fresh = False
        while not fresh or overlap < 1000:
            for i, episode, reset, state in pool.receive():
                if i == 0:
                    assert reset and episode == 2 and state["idx"] == 1
                    assert overlap > 0, "no concurrent samples while resetting"
                    fresh = True
                else:
                    assert i == 1 and not reset and episode == 1
                    overlap += 1
                    assert state["tick"] == initial[i] + steps + overlap
                    if overlap < 1000:
                        pool.send(i, 1)
        print(json.dumps(dict(reset_index=0, other_steps=overlap,
                              other_episode=pool.episodes[1])), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, choices=range(2, 10), default=4)
    parser.add_argument("--steps", type=int, default=6000)
    args = parser.parse_args()
    check(args.workers, args.steps)
