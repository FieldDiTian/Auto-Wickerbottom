"""Read established-home trials. Count confirmed actions and inventory separately."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re

import survival_daily
import light_trial


def first_life(path):
    rows = []
    with path.open() as stream:
        for line in stream:
            if not line.endswith("\n"):
                break  # worker still appending
            row = json.loads(line)
            if row["shard"] != "Master":
                continue
            if not row.get("resident"):
                if rows:
                    break
                continue
            if rows and (row["guid"] != rows[0]["guid"] or row["sim"] <= rows[-1]["sim"]):
                break
            rows.append(row)
            if row.get("ghost") or row.get("deaths") or row["hp"] <= 0:
                break
    return rows


def surface(path):
    with path.open() as stream:
        for line in stream:
            if line.endswith("\n"):
                row = json.loads(line)
                if row.get("shard") == "Master":
                    yield row


def receipts(path, start, end):
    actions, picks, fuel = Counter(), Counter(), Counter()
    pickups, equipped = Counter(), Counter()
    budget = malformed = 0
    with path.open() as stream:
        for line in stream:
            if '"outcome"' not in line and '"budget"' not in line:
                continue
            try:
                event = json.loads(line)
            except ValueError:
                malformed += 1
                continue
            if not start < event.get("sim", -1) <= end:
                continue
            if event.get("type") == "search" and event.get("method") == "meal" and event.get("status") == "budget":
                budget += 1
            if event.get("type") != "outcome" or event.get("status") != "confirmed":
                continue
            action = event["action"]
            task = (event.get("context") or {}).get("task")
            entity = event.get("entity", "?")
            actions[action] += 1
            if action == "PICK":
                picks[entity] += 1
            elif action == "EQUIP":
                equipped[entity] += 1
            elif action == "PICKUP":
                pickups[entity] += 1
                if task == "tidy_ground":
                    actions["tidied"] += 1
            elif action in ("ADDFUEL", "ADDWETFUEL"):
                fuel[entity] += 1
            elif action == "RUMMAGE" and task == "store":
                actions["put_away"] += 1
    return dict(actions=actions, picks=picks, fuel=fuel, pickups=pickups, equipped=equipped,
                meal_budget=budget, malformed=malformed)


def incidents(path):
    death = None
    requests, timeouts, lighting = Counter(), Counter(), Counter()
    errors = placements = 0
    with path.open(errors="replace") as stream:
        for line in stream:
            if not re.match(r"^\[[\d:]+\]: \[(?:Wickerbot|Training)\]", line):
                continue
            if "INCIDENT death entity=wickerbottom " in line and not death:
                death = dict(re.findall(r"(\w+)=(\S+)", line))
            if "CRAFT_REQUEST" in line:
                match = re.search(r"product=(\S+) state=(\d+)", line)
                if match and match[2] in ("0", "4"):
                    (requests if match[2] == "4" else timeouts)[match[1]] += 1
            if " step cause=native action completed " in line:
                # Emergency actions need not have a planner outcome. Keep
                # these receipts separate so a shared action is never added twice.
                step = re.search(r" action=(\S+) run=\d+ target=(torch|minerhat|lantern|lightbulb)\b", line)
                if step:
                    lighting[step[1]+"/"+step[2]] += 1
            placements += "[Training] TEMPLATE_FLINGER " in line
            errors += "RECORDER" in line and ("error" in line or "write failed" in line)
    return dict(death=death, requests=requests, timeouts=timeouts, lighting_steps=lighting,
                template_placements=placements, recorder_errors=errors)


def changes(a, b):
    # Counter subtraction would discard deficits.
    return {k: b.get(k, 0)-a.get(k, 0) for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)}


def night_lights(rows):
    nights = [r for r in rows if r.get("phase") == "night"]
    if not nights or any("lights" not in r["home"] for r in nights):
        return None
    lit = [r for r in nights if any(lamp["on"] for lamp in r["home"]["lights"])]
    # A working fixture anywhere at home need not cover the actor.
    return dict(samples=len(nights), fixed_on=len(lit),
                actor_dark_while_on=sum(r["in_light"] is False for r in lit))


def food_checkpoint(daily):
    """SV1 covers the first ten *elapsed* days only. Keep later evidence separate."""
    if len(daily) < 10 or not all(d["complete"] for d in daily[:10]):
        return None
    tenth = daily[9]
    return dict(ratio=tenth["first10_ratio_to_date"], reserve=tenth["stock_days"],
                passed=tenth["food_gate"], ate=sum(d["ate"] for d in daily[:10])
                if all(d.get("ate") is not None for d in daily[:10]) else None,
                spent=sum(d["spent"] for d in daily[:10])
                if all(d.get("spent") is not None for d in daily[:10]) else None)


def linked_light(root):
    # Keep the original surface census separate. A failed transfer audit
    # must not turn a short initial residency into an apparent pass.
    try:
        return light_trial.audit(root)
    except (KeyError, ValueError, OSError, StopIteration) as exc:
        return dict(sv1_light_ok=False, exposure_ok=False, error=str(exc))


def summarize(root):
    rows = first_life(root/"samples.jsonl")
    if len(rows) < 2:
        raise ValueError(f"{root.name} has no measurable first life")
    a, b = rows[0], rows[-1]
    terminal = bool(b["hp"] <= 0 or b.get("ghost") or b.get("deaths"))
    log = incidents(root/"Master.log")
    # Older animation samples can see pockets before the first house scan.
    # Do not infer a zero opening balance or credit the inherited pantry.
    if a.get("stategraph") == "wicker_shadow_arrival" and "scanned_stores" not in (a.get("stock") or {}):
        a.pop("stock", None)
    # Death drops the pack. Keep that loss separate from normal consumption.
    live = rows[:-1] if terminal else rows
    end = live[-1]
    for r in live:
        h = r.get("home", {})
        if not h.get("settled") or "stores" not in h or (h["x"], h["z"]) != (a["home"]["x"], a["home"]["z"]):
            raise ValueError(f"{root.name} has no continuous home census")
    opening, closing = a["home"], end["home"]
    stores, remaining = opening["stores"] or {}, closing["stores"] or {}
    days = (b["sim"]-a["sim"])/a["daySeconds"]
    method, counters = survival_daily.measure(rows)
    daily = survival_daily.daily(root, rows)
    full = [d for d in daily if d["complete"]]
    elapsed = b["observed_unix"]-a["observed_unix"]
    stock = [r["stock"]["food"]/r["stock"]["demand"] for r in live if (r.get("stock") or {}).get("demand")]
    carried = changes(a["carried"] or {}, end["carried"] or {})
    delta = changes(stores, remaining)
    stock_span = (end["sim"]-a["sim"])/a["daySeconds"]
    per_day = {k:(delta.get(k,0)+carried.get(k,0))/stock_span for k in
               ("log","cutgrass","twigs","rocks","flint","lightbulb") if stock_span}
    return dict(world=root.name, day=a["day"], season=a["season"], days=days,
                dead=terminal or log["death"] is not None, terminal_sample=terminal,
                speed=(b["sim"]-a["sim"])/elapsed if elapsed > 0 else None,
                clean=all(r.get("clients")==0 and r.get("directed") is False and
                          r.get("invincible") is False and r["prefab"]=="wickerbottom" for r in live),
                gap=max(y["sim"]-x["sim"] for x,y in zip(rows, rows[1:])),
                counter_source=method, counters=counters, full_days=len(full),
                minimum={k:min(r[k] for r in live) for k in ("hp","hunger","sanity")},
                food10=food_checkpoint(daily),
                reserves=[d["stock_days"] for d in full if d["day"]>=10],
                surface_sanity=survival_daily.sanity_recovery(live),
                sanity5_min=min((d["sanity_5d"] for d in full if d["sanity_5d"] is not None), default=None),
                dusk_min=min((d["dusk_nights"] for d in daily if d["dusk_nights"] is not None), default=None),
                food_days=[stock[0],min(stock),stock[-1]] if stock else None, late_stock="stock" not in a,
                stores=stores, remaining=remaining, delta=delta, carried_delta=carried,
                materials_per_day=per_day, night_lights=night_lights(live), linked_light=linked_light(root),
                counts=opening["counts"], count_delta=changes(opening["counts"], closing["counts"]),
                losses=survival_daily.home_history(rows), harm=survival_daily.home_harm(surface(root/"samples.jsonl")),
                peaks={k:max(r["home"][k] for r in live) for k in ("burning","burnt","uncovered","ripe")},
                flingers=[opening["flingers"], closing["flingers"]],
                **log, **receipts(root/"Master.trace.jsonl",a["sim"], b["sim"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("batch", type=Path)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    if not json.loads((args.batch/"code.json").read_text()).get("existing_home"):
        parser.error("requires a run captured with --existing-home")
    worlds = [summarize(p.parent) for p in sorted(args.batch.glob("*/samples.jsonl"))]
    if args.json:
        print(json.dumps(worlds, ensure_ascii=False, indent=2))
        return
    for w in worlds:
        cause = w["death"] or {}
        state = (cause.get("stimulus") if cause.get("stimulus") != "-" else None) or cause.get("cause") or ("dead" if w["dead"] else "last sample")
        actions = w["actions"]
        light = w["linked_light"]
        harm = w["harm"]
        if harm["meteors"]:
            print(f"{w['world']} EXEMPT METEOR IMPACTS {len(harm['meteors'])}")
        if not harm["incidents"] and (harm["incomplete"] or not harm["recorded"]):
            print(f"{w['world']} HOME UNVERIFIED")
        elif harm["passed"]:
            print(w["world"], "HOME PASS" if harm["meteors"] else "HOME INTACT")
        else:
            kinds = Counter((e["day"], e["cause"], e["name"], e["by"] or "?") for e in harm["incidents"])
            print(f"{w['world']} HOME FAILED " + "; ".join(
                f"D{d} {cause} {name} x{n} by {by}" for (d, cause, name, by), n in kinds.items()))
        print(f"{w['world']} D{w['day']} +{w['days']:.2f} {state}  "
              f"PICK {actions['PICK']} PLANTSOIL {actions['PLANTSOIL']} store {actions['put_away']}  "
              f"logs {w['delta'].get('log',0):+} grass {w['delta'].get('cutgrass',0):+} "
              f"twigs {w['delta'].get('twigs',0):+} losses {len(w['losses'])}  "
              f"linkedDarkHP={light.get('dark_damage')} rawSec/day={light.get('raw_dark_per_day')} "
              f"arrivalSec={light.get('credited_seconds')} countedSec/day={light.get('dark_per_day')} "
              f"light10={light['sv1_light_ok']} surfaceSanity={w['surface_sanity']}")


if __name__ == "__main__":
    main()
