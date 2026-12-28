"""Check food shortfalls on the same original-save run as SV1, without a second launch."""
import argparse
from collections import Counter
import json
from pathlib import Path

import home_trial
import train


def check(root, case):
    train.check_baseline(case["world"])
    source = json.loads((root / "source.json").read_text())
    assert Path(source["source"]).resolve() == (train.DATA / "worlds" / case["world"]).resolve()
    rows = home_trial.first_life(root / "samples.jsonl")
    start = rows[0]
    assert start["day"] == case["day"]
    end = start["sim"] + 10 * start["daySeconds"]
    events = Counter()
    with (root / "Master.trace.jsonl").open() as f:
        for line in f:
            if '"outcome"' not in line:
                continue
            ev = json.loads(line)
            if ev["type"] == "outcome" and ev["status"] == "confirmed" and start["sim"] < ev["sim"] <= end:
                events[ev["action"], ev.get("entity")] += 1
    result = home_trial.summarize(root)
    fields = start["home"]["counts"]["fields"]
    sown = sum(n for (a, _), n in events.items() if a == "PLANTSOIL")
    eaten = events["EAT", "garlic_seeds"]
    ok = (result["clean"] and result["food10"] is not None and not result["dead"]
          and not result["malformed"] and fields > 0 and sown > 0 and eaten == 0)
    return dict(fields=fields, sown=sown, garlic_seed_meals=eaten,
                mechanism_pass=ok, food10=result["food10"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path, nargs="?", help="omit to reproduce the historical failure")
    batch = parser.parse_args().batch
    passed = True
    for name, case in json.loads((train.ASSETS / "food_scenarios.json").read_text()).items():
        root = batch / case["world"] if batch else train.DATA / "runs" / case["source"]
        row = check(root, case)
        print(name, json.dumps(row))
        passed &= row["mechanism_pass"]
    raise SystemExit(0 if passed else 1)
