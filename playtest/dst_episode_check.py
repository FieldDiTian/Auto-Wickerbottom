"""Check natural death, terminal handling and isolation after a cold reset."""
import json
import time
from dst_env import Environment


def check():
    with Environment() as env:
        initial = env.state
        start = time.monotonic()
        for step in range(1, 20001):
            state = env.step()
            if state["done"]:
                break
        if not state["done"]:
            raise RuntimeError("No terminal state by 20000 ticks")
        print(json.dumps(dict(terminal=state, steps=step, seconds=time.monotonic()-start)), flush=True)
        assert state["tick"] - initial["tick"] == step
        try:
            env.step()
        except RuntimeError as error:
            assert "reset required" in str(error)
        else:
            raise AssertionError("action accepted on terminal state")
        old = env.proc
        fresh = env.reset()
        assert old.poll() is not None
        assert not fresh["done"] and fresh["hp"] == initial["hp"]
        assert fresh["inventory"] == initial["inventory"] and fresh["idx"] == 1
        assert env.step()["tick"] == fresh["tick"] + 1
        print(json.dumps(dict(reset=fresh)))


if __name__ == "__main__":
    check()
