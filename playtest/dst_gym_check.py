"""Integration checks for real terminal states and partial vector resets."""
import argparse
from contextlib import closing
import json
import time

import gymnasium as gym
from gymnasium.utils.env_checker import check_env
import numpy as np

from dst_gym import DSTEnv, DSTVector


def single():
    with gym.make("DSTNative-v0") as env:
        check_env(env.unwrapped)
    print(json.dumps(dict(check_env=True)), flush=True)


def horizon():
    with DSTEnv(horizon=300, extra_actions=("eat:petals",)) as env:
        start, info = env.reset(seed=41)
        assert env.observation_space.contains(start)
        slot = next(i for i,t in enumerate(env.native.state["nearby"]) if t[0]=="flower")
        assert info["action_mask"][10+slot] and not info["action_mask"][34]
        tick = info["tick"]
        gains = []
        ate = False
        for n in range(1,301):
            action = 10+slot if n == 1 else 0
            if info["action_mask"][34] and n > 120 and not ate:
                action = 34
                ate = True
            obs, reward, done, cut, info = env.step(action)
            assert info["tick"] == tick+n and not done and cut == (n==300)
            assert env.observation_space.contains(obs) and not np.shares_memory(start, obs)
            if reward:
                gains.append(reward)
        assert ate and gains == [1., -1.]
        try:
            env.step(0)
        except gym.error.ResetNeeded:
            pass
        else:
            raise AssertionError("step accepted after truncation")
        print(json.dumps(dict(truncated=cut, steps=n, rewards=gains)), flush=True)


def latency():
    with DSTEnv() as env:
        env.reset()
        for _ in range(90):
            env.step(1)
        times = []
        last = time.perf_counter_ns()
        for i in range(7200):
            _, _, terminal, cut, info = env.step(2 if i//45%2 == 0 else 6)
            now = time.perf_counter_ns()
            times.append((now-last)*.001)
            last = now
            assert not terminal and not cut
        print(json.dumps(dict(steps=len(times), mean_us=float(np.mean(times)),
                              p50_us=float(np.median(times)), p95_us=float(np.percentile(times,95)),
                              rate=1e6/float(np.mean(times)))))


def vector():
    with closing(DSTVector(2, loaders=4, prefetch=2)) as env:
        rows, info = env.reset(seed=41)
        assert env.observation_space.contains(rows)
        assert info["is_reset"].all() and (info["episode"] == 1).all()
        start = time.perf_counter()
        idx = info["tick"].copy()
        try:
            env.step([0, 34])
        except ValueError:
            pass
        else:
            raise AssertionError("invalid batch accepted")
        for n in range(1,15001):
            prev = info
            rows, rewards, done, cut, info = env.step([0, 0])
            assert not cut.any() and not info["is_reset"].any()
            assert (info["tick"] == prev["tick"] + 1).all()
            if n == 2000:
                rows2, info2 = env.reset(options={"reset_mask": [True,False]})
                assert info2["is_reset"].tolist() == [True,False]
                assert info2["episode"].tolist() == [2,1]
                assert info2["tick"][1] == idx[1]+2000
                assert np.array_equal(rows2[1], rows[1])
                assert np.array_equal(info2["action_mask"][1], info["action_mask"][1])
                info = info2
            if done.any():
                assert done.tolist() == [False,True]
                assert env.states[1]["cause"] == "darkness" and rows[1,0] == 0
                terminal = rows.copy()
                new, rew, term, trunc, after = env.step([0,0])
                assert after["is_reset"].tolist() == [False,True]
                assert not term.any() and not trunc.any() and rew[1] == 0
                assert after["episode"].tolist() == [2,2]
                assert after["tick"][0] == info["tick"][0]+1
                assert new[1,0] > 0 and np.array_equal(terminal, rows)
                elapsed = time.perf_counter()-start
                print(json.dumps(dict(terminal_at=n, cause="darkness", real_steps=2*n+1,
                                      elapsed=elapsed, rate=(2*n+1)/elapsed,
                                      episodes=after["episode"].tolist())),flush=True)
                return
        raise AssertionError("no natural death observed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("test", choices=["single","horizon","vector","latency"])
    tests = {f.__name__: f for f in (single, horizon, vector, latency)}
    tests[parser.parse_args().test]()
