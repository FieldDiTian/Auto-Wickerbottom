"""Check independent cold resets, controller stalls and mixed tick horizons."""

import json, time
from dst_env import VectorEnv

if __name__ == "__main__":
    with VectorEnv(2) as v:
        initial = [e.state for e in v.envs]
        t = time.perf_counter()
        for i in range(2400):
            s = v.step([2, 6] if i // 40 % 2 else [6, 2])
        wall = time.perf_counter() - t
        print(
            json.dumps(
                dict(
                    wall=wall,
                    steps=4800,
                    rate=4800 / wall,
                    ticks=[r["tick"] - b["tick"] for r, b in zip(s, initial)],
                )
            ),
            flush=True,
        )
        old = v.envs[1].state["tick"]
        v.envs[0].reset()
        for n in (1, 2, 3, 6, 15, 30, 60, 120, 300):
            s = v.step([1, 1], n)
            old += n
            assert s[1]["tick"] == old
        print(json.dumps(dict(after_reset=[r["tick"] for r in s], other_expected=old)))
