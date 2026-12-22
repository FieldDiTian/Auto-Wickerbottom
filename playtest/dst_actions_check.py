"""Exercise the action API using only natural resources on wild-dev."""
import argparse
import json
import time
from dst_env import Environment


def check(paired=False, cycle=False, *, factory=Environment, settle=0):
    with factory(paired=paired) as env:
        initial = env.state
        start = time.perf_counter()

        def apply(action, expected="success"):
            seq = env.state["seq"]
            state = env.step(action)
            assert state["seq"] == seq + 1
            for _ in range(360):
                if state["receipt"] != "pending":
                    break
                state = env.step()
            print(json.dumps(dict(action=action, tick=state["tick"], result=state["receipt"],
                                  inventory=state["inventory"], hand=state["hand"])), flush=True)
            assert state["receipt"] == expected and not state["done"]
            for _ in range(25):
                env.step()

        def target(name, kind):
            return next((i for i, obj in enumerate(env.state["nearby"])
                         if obj[0] == name and obj[3] == kind), None)

        def collect(name, kind=1):
            i = target(name, kind)
            assert i is not None, (name, env.state)
            apply(f"scene:{i}:PICK" if kind == 1 else 10+i)

        def travel(heading, name, kind, limit):
            for _ in range(limit):
                if target(name, kind) is not None:
                    break
                env.step(heading)
            env.step(1)
            for _ in range(15):
                env.step()

        apply("craft:torch", "invalid")
        assert env.state["inventory"] == initial["inventory"]
        collect("flower")
        apply("eat:petals")
        assert "petals" not in env.state["inventory"]
        collect("sapling")
        collect("sapling")
        assert env.state["inventory"]["twigs"] == 2
        # This map has flint west of the entrance and grass farther west.
        travel(4, "flint", 2, 135)
        travel(6, "flint", 2, 360)
        collect("flint", 2)
        apply("craft:axe")
        assert env.state["hand"] == "axe"
        tree = target("evergreen", 0)
        if tree is None:
            tree = target("deciduoustree", 0)
        assert tree is not None
        apply(f"scene:{tree}:CHOP")
        travel(6, "grass", 1, 550)
        collect("grass")
        collect("grass")
        if target("sapling", 1) is None:
            travel(2, "sapling", 1, 280)
        collect("sapling")
        apply("craft:torch")
        if env.state["hand"] != "torch":
            apply("equip:torch")
        assert env.state["hand"] == "torch" and env.state["inventory"]["axe"] == 1
        apply("equip:axe")
        assert env.state["hand"] == "axe" and env.state["inventory"]["torch"] == 1
        if cycle:
            # Retain the same player, world and naturally crafted torch.
            phases = []
            previous = None
            while env.state["idx"] < 30000:
                state = env.state
                phase = (state["day"], state["phase"])
                if phase != previous or state["done"]:
                    previous = phase
                    phases.append(phase[1])
                    print(json.dumps({k: state.get(k) for k in (
                        "idx", "day", "phase", "hand", "fuel", "hp", "hunger",
                        "sanity", "done", "cause", "lit")}), flush=True)
                    if state["done"] or state["day"] > initial["day"]:
                        break
                    if phase[1] == "night":
                        apply("equip:torch")
                        assert env.state["hand"] == "torch"
                        continue
                env.step(0)
            assert not state["done"] and state["phase"] == "day"
            assert phases == ["day", "dusk", "night", "day"]
            assert state["day"] == initial["day"]+1
            assert state["hunger"] < initial["hunger"]
            for _ in range(settle):
                assert not env.step()["done"]
        elapsed = time.perf_counter()-start
        n = env.state["idx"]-1
        assert env.state["tick"]-initial["tick"] == n
        print(json.dumps(dict(steps=n, seconds=elapsed, rate=n/elapsed, paired=paired)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--paired", action="store_true")
    parser.add_argument("--cycle", action="store_true")
    args = parser.parse_args()
    check(args.paired, args.cycle)
