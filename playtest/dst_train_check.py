"""Time a one-tick closed loop including a shared tabular Q update.

The navigation task exercises the simulator boundary. It does not change
the bot mod, place entities, regenerate resources or modify player stats.
"""
import argparse
import json
import random
import time
from dst_async import AsyncWorlds


def train(count=4, steps=6000, loaders=2, paired=False, episodes=1, prefetch=0):
    rng = random.Random(42)
    # State is the sign of the lateral error and last commanded direction.
    q = [[0.0, 0.0] for _ in range(4)]
    visits = [0] * count
    reached = [0] * count
    origin, previous = {}, {}
    terminal = []
    completed = [0]*count
    local = [0]*count
    reset_delays = []
    reset_start = {}
    phases = set()
    seen = set()
    initial = {}
    ready = None
    started = time.perf_counter()
    with AsyncWorlds(count, loaders=loaders, paired=paired, prefetch=prefetch,
                     episode_limit=count*episodes) as pool:
        def issue(i, state, x, target):
            values = q[state]
            move = rng.randrange(2) if rng.random() < .1 else int(values[1] > values[0])
            previous[i] = (state, move, x, target)
            pool.send(i, 6 if move else 2)

        # A single episode retains the cold-start barrier for reproducible
        # hot-rate comparisons. Multi-episode training uses each ready shard
        # immediately, including during independent load/reset operations.
        if episodes == 1:
            while len(origin) < count:
                for i, ep, reset, obs in pool.receive():
                    assert ep == 1 and reset
                    origin[i] = obs["x"]
            ready = time.perf_counter()
            for i, x in origin.items():
                issue(i, 0, x, x+5)

        while min(completed) < episodes:
            for i, ep, reset, obs in pool.receive():
                assert ep == completed[i]+1
                if reset:
                    if ready is None:
                        ready = time.perf_counter()
                    if ep > 1:
                        reset_delays.append(time.perf_counter()-reset_start.pop(i))
                    assert obs["idx"] == 1 and not obs["done"]
                    process = pool.envs[i].proc
                    assert process not in seen and process.poll() is None
                    seen.add(process)
                    snapshot = {k: obs[k] for k in ("hp", "inventory", "day", "hand", "seq")}
                    assert initial.setdefault(i, snapshot) == snapshot
                    origin[i] = obs["x"]
                    local[i] = 0
                    issue(i, 0, origin[i], origin[i]+5)
                    continue
                phases.add(obs["phase"])
                local[i] += 1
                assert obs["idx"] == local[i]+1
                state, move, x, target = previous[i]
                pos = obs["x"]
                reward = abs(x-target) - abs(pos-target)
                if abs(pos-target) < .5:
                    reached[i] += 1
                    target = 2 * origin[i] - target
                nxt = 2 * int(pos > target) + move
                bootstrap = 0 if obs["done"] else .95 * max(q[nxt])
                q[state][move] += .05 * (reward + bootstrap - q[state][move])
                visits[i] += 1
                if obs["done"] or local[i] == steps:
                    completed[i] += 1
                    terminal.append(dict(worker=i, episode=ep, steps=local[i],
                                         cause=obs.get("cause") if obs["done"] else "horizon"))
                    if episodes == 1 and obs["done"]:
                        raise RuntimeError(("episode ended before benchmark horizon",i,visits[i]))
                    if completed[i] < episodes:
                        reset_start[i] = time.perf_counter()
                        pool.reset(i)
                else:
                    issue(i, nxt, pos, target)
        finished = time.perf_counter()
    assert all(p.poll() is not None for p in seen)
    assert not reset_start and len(reset_delays) == count*(episodes-1)
    assert any(reached) and any(any(row) for row in q)
    print(json.dumps(dict(paired=paired, prefetch=prefetch, phases=sorted(phases),
                          reset_seconds=reset_delays, boot_seconds=ready-started,
                          streaming_seconds=finished-ready, episodes=episodes, terminal=terminal, updates=visits, arrivals=reached, q=q,
                          steps_per_second=sum(visits)/(finished-ready),
                          inclusive_rate=sum(visits)/(time.perf_counter()-started))))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, choices=range(1,20), default=4)
    parser.add_argument("--steps", type=int, default=6000)
    parser.add_argument("--loaders", type=int, default=2)
    parser.add_argument("--paired", action="store_true")
    parser.add_argument("--episodes",type=int,default=1,
                        help="multiple episodes stream through natural deaths and cold resets")
    parser.add_argument("--prefetch", type=int, default=0)
    args = parser.parse_args()
    if args.steps < 1 or args.episodes < 1:
        parser.error("steps and episodes must be positive")
    if args.paired and args.workers > 9:
        parser.error("each pair needs two isolated game ports")
    train(args.workers, args.steps, args.loaders, args.paired, args.episodes, args.prefetch)
