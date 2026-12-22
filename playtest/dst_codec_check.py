"""Compare decoded observations on identical ticks, then time ABBA blocks."""
import json
import time
from dst_env import Environment


def check():
    with Environment(check_codec=True) as env:
        slot = next(i for i, row in enumerate(env.state["nearby"]) if row[0] == "flower")
        for i in range(799):
            state = env.step(10 + slot if i == 0 else 0)
        assert state["inventory"]["petals"] == 1 and state["receipt"] == "success"
        assert state["idx"] == 800
        print(json.dumps(dict(aligned=state["idx"])), flush=True)
        for block in range(1, 9):
            start = time.perf_counter()
            for i in range(800):
                env.step(2 if i // 40 % 2 == 0 else 6)
            elapsed = time.perf_counter() - start
            print(json.dumps(dict(fast=block % 4 in (0, 1), steps=800,
                                  rate=800 / elapsed, mean_us=elapsed * 1250)), flush=True)


if __name__ == "__main__":
    check()
