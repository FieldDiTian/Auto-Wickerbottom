"""Measure verified native tick round trips including observation and Python IPC."""

import argparse
import json
import statistics
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from threading import Barrier
from dst_env import Environment


def benchmark(workers, speeds, count, full=True, *, paired=False, world='wild-dev'):
    with ExitStack() as stack:
        start = time.perf_counter()
        envs = [
            stack.enter_context(Environment(world, speed=speeds[0], full=full, paired=paired))
            for _ in range(workers)
        ]
        print(
            json.dumps(
                dict(
                    boot_seconds=time.perf_counter() - start, workers=workers, full=full, paired=paired, world=world
                )
            ),
            flush=True,
        )
        pool = stack.enter_context(ThreadPoolExecutor(workers))
        barrier = Barrier(workers, timeout=30)

        def run(env):
            for i in range(90):
                env.step(1, speed=speed)
            barrier.wait()
            start = time.perf_counter_ns()
            prev = start
            times = []
            tick = env.state["tick"]
            for i in range(count):
                state = env.step(2 if (i // 45) % 2 == 0 else 6)
                now = time.perf_counter_ns()
                times.append((now - prev) / 1000)
                prev = now
            assert state["tick"] == tick + count and not state["done"]
            return start, prev, times

        for speed in speeds:
            result = list(pool.map(run, envs))
            wall = (max(r[1] for r in result) - min(r[0] for r in result)) * 1e-9
            latency = sorted(t for r in result for t in r[2])
            print(
                json.dumps(
                    dict(
                        speed=speed,
                        steps=len(latency),
                        seconds=wall,
                        steps_per_s=len(latency) / wall,
                        mean_us=statistics.mean(latency),
                        p50_us=statistics.median(latency),
                        p95_us=latency[int(0.95 * len(latency))],
                        p99_us=latency[int(0.99 * len(latency))],
                    )
                ),
                flush=True,
            )


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--workers", type=int, choices=range(1, 10), default=1)
    p.add_argument("--speeds", type=int, nargs="+", default=[64, 128, 256, 128, 64])
    p.add_argument("--count", type=int, default=1200)
    p.add_argument("--compact", action="store_true")
    p.add_argument("--paired", action="store_true")
    p.add_argument("--world", default="wild-dev")
    args = p.parse_args()
    benchmark(args.workers, args.speeds, args.count, not args.compact, paired=args.paired, world=args.world)
