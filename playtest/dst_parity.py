"""Replay native inputs on the same save and compare with a repeat at 1x."""

import json
import math
import time
from dst_env import Environment


def replay(speed):
    with Environment(speed=speed) as env:
        start = env.state
        assert start["inventory"] == {"papyrus": 2}
        slot = next(
            i
            for i, obj in enumerate(start["nearby"])
            if obj[0] == "flower" and obj[3] == 1
        )
        time.sleep(0.35)
        frames = []
        for i in range(180):
            action = 10 + slot if i == 0 else 0 if i < 90 else (2, 6, 1)[(i - 90) // 30]
            frames.append(env.step(action))
        final = frames[-1]
        assert final["receipt"] == "success" and final["inventory"].get("petals") == 1
        assert (
            not final["done"]
            and final["hp"] == start["hp"]
            and final["hunger"] < start["hunger"]
        )
        print(
            json.dumps(
                dict(
                    speed=speed,
                    first=start,
                    final=final,
                    pick_tick=next(
                        i + 1 for i, s in enumerate(frames) if s["receipt"] == "success"
                    ),
                )
            ),
            flush=True,
        )
        return frames


def delta(a, b):
    diff = {
        k: sum(x[k] != y[k] for x, y in zip(a, b))
        for k in (
            "sg",
            "inventory",
            "receipt",
            "hp",
            "hunger",
            "sanity",
            "phase",
            "season",
            "done",
        )
    }
    return dict(
        different_frames=diff,
        max_position_error=max(
            math.hypot(x["x"] - y["x"], x["z"] - y["z"]) for x, y in zip(a, b)
        ),
        max_hunger_error=max(abs(x["hunger"] - y["hunger"]) for x, y in zip(a, b)),
    )


if __name__ == "__main__":
    reference = replay(1)
    for speed in [1, 128, 256]:
        print(
            json.dumps(dict(speed=speed, comparison=delta(reference, replay(speed)))),
            flush=True,
        )
