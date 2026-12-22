"""Walk to an open portal, harvest a light bulb and return on linked native servers."""
import argparse
import json
import time
from dst_env import Environment


def check(speed=128, trips=2):
    with Environment("spring", paired=True, speed=speed) as env:
        first = env.state
        start = time.perf_counter()
        transfers = []
        steps = 0

        def step(action=0):
            nonlocal steps
            state = env.step(action)
            steps += 1
            if state["hp"] != step.hp:
                print(json.dumps(dict(health=state["hp"], lit=state["lit"], step=steps,
                    fuel=state.get("fuel"), events=[str(x) for e in (env,env.peer) for x in e.tail if b"DST_ATTACK" in x])),flush=True)
                step.hp=state["hp"]
            assert not state["done"], state
            assert state["tick"] == first["tick"] + steps
            assert state["idx"] == state["peer"]["idx"] == steps + 1
            here = state["shard"]
            ticks = {here: state["shard_tick"], "Caves" if here == "Master" else "Master": state["peer"]["tick"]}
            assert ticks["Master"] == first["tick"] + steps
            assert ticks["Caves"] == first["peer"]["tick"] + steps
            for shard in (state, state["peer"]):
                assert 0 <= shard["time"] <= 1
                assert shard["clockphase"] in ("day", "dusk", "night")
            if "portal" in state:
                diff = {k: state[k]-v for k,v in state["departure_vitals"].items()}
                transfers.append(dict(step=steps, destination=here, portal=state["portal"],
                                      local_phase=state["phase"], clockphase=state["clockphase"],
                                      peer_clockphase=state["peer"]["clockphase"],
                                      time=state["time"], peer_time=state["peer"]["time"],
                                      delta=diff, items=state["inventory"], hand=state["hand"],
                                      fuel=state["fuel"], fuel_change=state["fuel"]-state["departure_fuel"]))
                print(json.dumps(transfers[-1]),flush=True)
                assert max(map(abs,diff.values())) < 1e-4, diff
                assert abs(transfers[-1]["fuel_change"]) < 1e-4, transfers[-1]
            return state

        step.hp=first["hp"]

        def run(action):
            state = step(action)
            for _ in range(480):
                if state["receipt"] != "pending":
                    break
                state = step()
            assert state["receipt"] == "success", (action, state)
            return state

        def find(names, harvest=False):
            return next((i for i,t in enumerate(env.state["nearby"])
                         if t[0] in names and (not harvest or t[3] == 1)), None)

        def idle(n):
            for _ in range(n):
                step()

        run("craft:torch")
        idle(30)
        if env.state["hand"] != "torch":
            run("equip:torch")
            idle(20)
        for _ in range(320):
            if find(["cave_entrance_open"]) is not None:
                break
            step(4)
        step(1)
        idle(20)
        for trip in range(trips):
            for target, name in (("Caves","cave_entrance_open"), ("Master","cave_exit")):
                slot = find([name])
                assert slot is not None, (name, env.state)
                after = run(f"scene:{slot}:MIGRATE")
                assert after["shard"] == target and "portal" in after and after["hand"] == "torch", after
                idle(65)
                assert env.state["lit"] and env.state["hp"] == first["hp"], env.state
                if target == "Caves" and not trip:
                    flower = find(["flower_cave"], True)
                    assert flower is not None, env.state
                    before = env.state["inventory"].get("lightbulb",0)
                    run(f"scene:{flower}:PICK")
                    idle(30)
                    assert env.state["inventory"]["lightbulb"] == before + 1
            assert env.state["inventory"].get("lightbulb",0) > 0
        assert len(transfers) == trips*2
        assert env.state["hp"] == first["hp"] and env.state["fuel"] < transfers[0]["fuel"]
        assert len({r["portal"] for r in transfers}) == 1
        print(json.dumps(dict(speed=speed, trips=trips, steps=steps,
                              seconds=time.perf_counter()-start, inventory=env.state["inventory"])))


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--speed", type=int, default=128)
    parser.add_argument("--trips", type=int, default=2)
    args=parser.parse_args()
    check(args.speed,args.trips)
