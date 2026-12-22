"""Sweep active native worlds without reloading or advancing idle worlds."""
import argparse
import json
import statistics
import time

from dst_async import AsyncWorlds


def sweep(widths=(1, 2, 4, 6, 8, 8, 6, 4, 2, 1), count=800, *, before_pass=None, loaders=3):
    size = max(widths)
    before = time.perf_counter()
    with AsyncWorlds(size, loaders=loaders) as pool:
        initial = {}
        while len(initial) < size:
            for i, episode, reset, state in pool.receive():
                assert episode == 1 and reset
                initial[i] = state["tick"]
        print(json.dumps(dict(boot=time.perf_counter()-before, worlds=size)), flush=True)
        cursor = 0
        totals = [0]*size
        for block, width in enumerate(widths):
            if before_pass:
                before_pass(block)
            indices = [(cursor+j) % size for j in range(width)]
            cursor = (cursor + width) % size
            for j in indices:
                pool.envs[j].step(1)
                totals[j] += 1
            remaining = {i: count for i in indices}
            samples = []
            sent = {}
            start = time.perf_counter_ns()
            for j in indices:
                sent[j] = time.perf_counter_ns()
                pool.send(j, 2)
            while remaining:
                for i, ep, reset, state in pool.receive():
                    samples.append((time.perf_counter_ns() - sent[i]) / 1000)
                    totals[i] += 1
                    assert not reset and ep == 1 and not state["done"]
                    assert state["tick"] == initial[i]+totals[i]
                    remaining[i] -= 1
                    if not remaining[i]:
                        del remaining[i]
                    else:
                        sent[i] = time.perf_counter_ns()
                        pool.send(i, 2 if (count-remaining[i])//40 % 2 == 0 else 6)
            seconds = (time.perf_counter_ns()-start)*1e-9
            print(json.dumps(dict(worlds=width, steps=len(samples), seconds=seconds,
                                  rate=len(samples)/seconds, mean_us=statistics.mean(samples),
                                  p95_us=sorted(samples)[int(len(samples)*.95)])), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--widths", type=int, nargs="+", choices=range(1,20),
                        default=[1,2,4,6,8,8,6,4,2,1])
    args = parser.parse_args()
    sweep(args.widths)
