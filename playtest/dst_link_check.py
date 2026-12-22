"""Check both shards' visible phases and normalized time through the next dawn."""
import argparse
import json
from dst_env import Environment
from dst_actions_check import check


class LinkedClock(Environment):
    def __init__(self, **options):
        super().__init__(**options)
        self.history = {"Master": [], "Caves": []}
        self.skew = []

    def _merge(self):
        super()._merge()
        # Compare at observation boundaries. Shard process tick origins differ.
        master = self.state
        cave = master["peer"]
        assert master["shard"] == "Master" and cave["cave"]
        for name, state in (("Master", master), ("Caves", cave)):
            changes = self.history[name]
            current = [state["day"], state["clockphase"]]
            if not changes or changes[-1][0] != current:
                changes.append((current, master["tick"]))
                print(json.dumps(dict(shard=name, phase=current, tick=master["tick"],
                                      local_phase=state["phase"], time=state["time"])), flush=True)
        # Compare fractions modulo one day even while the cycle counter is in flight.
        delta = (master["time"] - cave["time"] + .5) % 1 - .5
        self.skew.append(abs(delta) * 480 * 30)


def run(speed):
    env = LinkedClock(paired=True, speed=speed)
    check(paired=True, cycle=True, factory=lambda **kw: env, settle=90)
    a, b = env.history.values()
    expected = [[1, "day"], [1, "dusk"], [1, "night"], [2, "day"]]
    assert [k for k, t in a] == [k for k, t in b] == expected, env.history
    lag = [y[1] - x[1] for x, y in zip(a[1:], b[1:])]
    print(json.dumps(dict(speed=speed, samples=len(env.skew), cave_lag_ticks=lag,
                          max_time_skew_ticks=max(env.skew), end_skew_ticks=env.skew[-1])))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--speed", type=int, default=128)
    run(parser.parse_args().speed)
