"""Verify two linked native clocks across controller stalls, a pickup and death."""
import argparse
import json
import time

from dst_env import Environment


def trial(world, shard, steps):
    with Environment(world, paired=True, shard=shard) as env:
        initial = env.state
        assert initial["shard"] == shard
        assert initial["peer"]["cave"] == (shard == "Master")
        time.sleep(.2)
        target = None
        if world == "wild-dev":
            name, item = ("grass", "cutgrass") if shard == "Caves" else ("flower", "petals")
            target = next(i+10 for i, v in enumerate(initial["nearby"]) if v[0] == name and v[3] == 1)
        picked = None
        start = time.perf_counter()
        for i in range(steps):
            action = target if target and i == 0 else 0 if i < 120 else (2 if i//45%2 else 6)
            obs = env.step(action)
            assert obs["tick"] - initial["tick"] == obs["peer"]["tick"] - initial["peer"]["tick"] == i+1
            if target and picked is None and obs["receipt"] == "success":
                assert obs["inventory"].get(item, 0) > initial["inventory"].get(item, 0)
                picked = i+1
            if obs["done"]:
                break
        duration = time.perf_counter()-start
        print(json.dumps(dict(world=world, shard=shard, season=initial["season"],
            first=[initial["tick"], initial["peer"]["tick"]], last=[obs["tick"], obs["peer"]["tick"]],
            cause=obs.get("cause"), done=obs["done"], hp=obs["hp"], picked=picked,
            steps=i+1, seconds=duration, rate=(i+1)/duration)), flush=True)
        if target:
            assert picked
        if obs["done"]:
            assert obs["hp"] == 0 and obs["cause"]
            try:
                env.step()
            except RuntimeError as err:
                assert "reset required" in str(err)
            else:
                raise AssertionError("accepted action after death")
            old = env.proc, env.peer.proc
            reset = env.reset()
            assert all(p.poll() is not None for p in old)
            assert not reset["done"] and reset["idx"] == reset["peer"]["idx"] == 1
            assert env.step()["idx"] == 2
            print(json.dumps(dict(world=world, shard=shard, reset=True)), flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--world", default="wild-dev")
    cli.add_argument("--shard", choices=["Master","Caves"], default="Master")
    cli.add_argument("--steps", type=int, default=6000)
    args = cli.parse_args()
    trial(args.world,args.shard,args.steps)
