"""Compare decoders and poll overhead in the same running native worlds."""
import argparse
import json
import statistics
import time
from unittest.mock import patch

import dst_env
from dst_scale import sweep


ORDER = (True, False, False, True, False, True, True, False)


def decoder_check():
    import orjson

    def both(raw):
        expected = json.loads(raw)
        assert expected == orjson.loads(raw)
        return expected

    def walk(env):
        for i in range(800):
            env.step(2 if i // 40 % 2 else 6)

    clock = time.perf_counter_ns
    with dst_env.Environment() as env:
        with patch.object(dst_env, "decode_observation", both):
            walk(env)
        print(json.dumps(dict(aligned=800)), flush=True)
        for fast in ORDER:
            decode = orjson.loads if fast else json.loads
            costs = []

            def measure(raw):
                start = clock()
                state = decode(raw)
                costs.append(clock() - start)
                return state

            with patch.object(dst_env, "decode_observation", measure):
                start = clock()
                walk(env)
                elapsed = clock() - start
            assert len(costs) == 800
            print(json.dumps(dict(orjson=fast, decode_us=statistics.mean(costs)/1000,
                                  step_us=elapsed/800000)), flush=True)


def compare(count):
    import orjson

    original = dst_env.Environment.recv
    fast = True

    def receive(env):
        if not fast:
            env._readable = False
        return original(env)

    def configure(block):
        nonlocal fast
        fast = ORDER[block]
        dst_env.decode_observation = orjson.loads if fast else json.loads
        print(json.dumps(dict(fast=fast)), flush=True)

    with patch.object(dst_env.Environment, "recv", receive), patch.object(
        dst_env, "decode_observation", dst_env.decode_observation
    ):
        sweep([count] * len(ORDER), before_pass=configure, loaders=6)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workers", type=int, choices=range(1, 20), default=17)
    parser.add_argument("--decoder", action="store_true")
    args = parser.parse_args()
    if args.decoder:
        decoder_check()
    else:
        compare(args.workers)
