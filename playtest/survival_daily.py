"""SV0. Elapsed surface days from first live sample, ending at first death.

A sampled interval from an older run is an estimate, never a zero-exposure
certificate. Counters are differences over (start, end]. Forecasts are context.
"""
import collections
import json
import re

FORECAST = re.compile(r"\[Wickerbot\] STRATEGY day (\d+) .*? forage=([\d.-]+).*? food=([\d.-]+) fuel=([\d.-]+)s")
SECONDS = ("dark", "cold", "hot", "insane", "starving", "wet")


def sanity_recovery(rows):
    """Episode evidence only. The rolling five-day balance remains a separate gate."""
    longest, last = 0, {}
    complete, safe = True, True
    for r in rows:
        if not r.get("resident"):
            continue
        m, frame = r.get("mind"), r.get("frame")
        total = r.get("totals", {}).get("insane")
        if (not m or not frame or not 0 < frame <= 1 or total is None or r.get("sanity") is None
                or not {"longest", "current", "zero", "fights", "kills"} <= m.keys()):
            complete = False
            continue
        if not (0 <= m["current"] <= m["longest"] <= total and 0 <= m["kills"] <= m["fights"]):
            complete = False
        # JSON writes FRAMES as .033333333333333. Use the native
        # integral tick rate so 600 frames never round below 20 s.
        longest = max(longest, m["longest"] / round(1 / frame))
        safe = safe and not m["zero"] and r["sanity"] > 0
        last[r["shard"], r.get("guid")] = m
    if not complete or not last:
        return dict(recovered=None, longest_seconds=None, fights=None, kills=None)
    fights = sum(m["fights"] for m in last.values())
    kills = sum(m["kills"] for m in last.values())
    recovered = safe and longest < 20 and fights == kills and all(m["current"] == 0 for m in last.values())
    return dict(recovered=recovered, longest_seconds=longest, fights=fights, kills=kills)


def context(root):
    forecast, actions = {}, []
    log = root / "Master.log"
    if log.exists():
        with log.open(errors="replace") as stream:
            for line in stream:
                m = FORECAST.search(line)
                if m:
                    day, rate, stock, fuel = m.groups()
                    forecast[int(day)] = dict(forage=float(rate), food=float(stock), fuel=float(fuel))
    trace = root / "Master.trace.jsonl"
    if trace.exists():
        with trace.open(errors="replace") as stream:
            for line in stream:
                if "outcome" not in line:
                    continue
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                if event.get("type") == "outcome" and event.get("status") == "confirmed" and "sim" in event:
                    actions.append((event["sim"], event.get("native") or event.get("action") or "?"))
    return forecast, actions if trace.exists() else None


def observed(rows, key, predicate):
    if any(key not in r for r in rows):
        return None
    return sum(b["sim"]-a["sim"] for a, b in zip(rows, rows[1:]) if predicate(a))


def measure(rows):
    a, b = rows[0], rows[-1]
    left, right = a.get("totals"), b.get("totals")
    if left and right:
        delta = {k: right[k]-v for k, v in left.items() if k in right}
        if all(v >= 0 for v in delta.values()):
            for k in SECONDS:
                delta[k] *= b["frame"]
            # This report covers one continuous surface residency. Only
            # light_trial audits arrivals across both native shard logs.
            if a.get("shardDarkDamage") is not None and b.get("shardDarkDamage") is not None:
                loss = b["shardDarkDamage"] - a["shardDarkDamage"]
                if loss >= 0:
                    delta["dark_damage"] = loss
            return "native", delta
        return "counter_reset", {}
    # Older 5s observations cannot see short exposures or simultaneous healing.
    # Wickerbottom's default hunger drain is 75/day. Do not extrapolate at zero.
    estimate = dict(
        dark=observed(rows, "in_light", lambda r: r.get("phase") == "night" and not r["in_light"]),
        cold=observed(rows, "temperature", lambda r: r["temperature"] < 0),
        hot=observed(rows, "temperature", lambda r: r["temperature"] > 70),
        wet=observed(rows, "wetness", lambda r: r["wetness"] > 0),
        insane=observed(rows, "sanity", lambda r: r["sanity"] <= .15*250),
        starving=observed(rows, "hunger", lambda r: r["hunger"] <= 0))
    if all(r.get("hunger", 0) > 0 for r in rows):
        spent = (b["sim"]-a["sim"])*75/a["daySeconds"]
        estimate.update(ate=max(0, b["hunger"]-a["hunger"]+spent), spent=spent)
    return "sampled", estimate


def home_history(rows):
    """Match losses to restoration of the same facility count, FIFO by prefab.

    Record the first sampled recovery. Never infer a fire or a boss from a
    missing entity. Harvested crops are separate from persistent farm tiles.
    """
    events = []
    pending = collections.defaultdict(collections.deque)
    previous = None
    for row in rows:
        home = row.get("home")
        if not home or not home.get("settled"):
            previous = None
            continue
        counts = home.get("counts") or {}
        if previous:
            old = previous.get("counts") or {}
            changes = list(home["events"][previous["losses"]:])
            for _ in range(max(0, old.get("fields", 0)-counts.get("fields", 0))):
                changes.append(dict(name="fields", sim=row["sim"], cause="tile_missing"))
            for lost in changes:
                item = dict(lost, restored_days=None)
                events.append(item)
                pending[item["name"]].append(item)
            for name, queue in pending.items():
                added = counts.get(name, 0)-old.get(name, 0)+sum(x["name"] == name for x in changes)
                for _ in range(min(added, len(queue))):
                    item = queue.popleft()
                    item["restored_days"] = (row["sim"]-item["sim"])/row["daySeconds"]
        previous = home
    return events


def meteor_damage(event):
    if event["cause"] == "worked":  # legacy facility loss
        return event.get("source") == "shadowmeteor"
    return event["cause"] in ("hit", "smashed") and event.get("by") == "shadowmeteor"


def home_harm(rows):
    """Keep direct meteor impacts separate from damage that ends a trial.

    Older recordings have no harm list. Read their losses instead: a burnt
    thing was on fire, and a facility worked down by anyone but her was smashed.
    """
    found, meteors, seen = [], [], set()
    incomplete = False
    recorded = False
    # Every surface sample: a trip to the caves ends her first stay, not the trial.
    for row in rows:
        home = row.get("home") or {}
        recorded |= "harm" in home
        for e in home.get("harm") or home.get("events") or []:
            cause = e["cause"]
            if cause == "burnt":
                cause = "fire"
            elif cause == "worked" and e.get("source") not in (None, "wickerbottom"):
                cause = "smashed"
            if cause not in ("fire", "smashed", "hit"):
                continue
            exempt = meteor_damage(e)
            key = (cause, e["guid"], e["sim"], exempt)
            if key in seen:
                continue
            seen.add(key)
            if exempt and home.get("guardVersion", 0) < 3:
                # The old observer disarmed itself after the first impact.
                incomplete = True
            target = meteors if exempt else found
            target.append(dict(guid=e["guid"], day=e.get("day",row["day"]), sim=e["sim"], name=e["name"], cause=cause,
                               x=e.get("x"), z=e.get("z"), by=e.get("by") or e.get("source")))
    return dict(passed=not found and not incomplete, recorded=recorded, incidents=found,
                meteors=meteors, incomplete=incomplete)


def food_progress(days):
    """Apply the first-ten-day gate once, then keep checking the reserve each day."""
    supply = spent = 0
    reliable = alive = reserves = True
    for day in days:
        reliable &= (day["source"] == "native" and day["complete"] and
                     day.get("starving") is not None and day["hunger_min"] is not None)
        if day.get("starving") or day["hunger_min"] == 0:
            alive = False
        if day["day"] <= 10:
            if day["stock_change"] is None or day.get("ate") is None or day.get("spent") is None:
                reliable = False
            else:
                supply += day["ate"] + day["stock_change"]
                spent += day["spent"]
        if day["day"] >= 10:
            if day["stock_days"] is None:
                reliable = False
            elif day["stock_days"] < 3:
                reserves = False
        ratio = supply/spent if reliable and spent else None
        day["first10_ratio_to_date"] = ratio
        day["first10_gap_to_date"] = 1.3*spent-supply if ratio is not None else None
        day["food_gate"] = (alive and reserves and ratio >= 1.3
                            if day["day"] >= 10 and ratio is not None else None)


def daily(root, samples):
    """First life only. No bridging gaps, shard changes or rolled-back clocks."""
    rows = []
    for r in samples:
        if r.get("shard") != "Master":
            continue
        if not r.get("resident"):
            if rows:
                break
            continue
        if rows and (r["sim"] <= rows[-1]["sim"] or r.get("guid") != rows[0].get("guid")):
            break
        if r.get("ghost") or r.get("hp", 0) <= 0 or r.get("deaths", 0):
            if rows and r.get("totals"):
                rows.append(r)
            break
        rows.append(r)
    if len(rows) < 2:
        return []
    forecast, actions = context(root)
    history = home_history(rows)
    start, length = rows[0]["sim"], rows[0]["daySeconds"]
    result, first = [], 0
    for i in range(1, len(rows)):
        elapsed = rows[i]["sim"]-start
        day = len(result)+1
        if elapsed < day*length-.001 and i != len(rows)-1:
            continue
        window = rows[first:i+1]
        a, b = window[0], window[-1]
        gap = max(y["sim"]-x["sim"] for x, y in zip(window, window[1:]))
        full = abs(elapsed-day*length) < .01 and abs(a["sim"]-start-(day-1)*length) < .01 and gap <= 5.01
        method, values = measure(window)
        stock = b.get("stock") or {}
        opening = (a.get("stock") or {}).get("food")
        stock_change = stock["food"]-opening if "food" in stock and opening is not None else None
        dusk = b.get("dusk") or {}
        nights = None
        if a["sim"] < dusk.get("sim", -1) <= b["sim"] and dusk.get("night"):
            nights = dusk["fuel"]/dusk["night"]
        sanity = [s.get("sanity") for s in window]
        roll = None
        if day >= 5 and full and all(d["complete"] for d in result[-4:]):
            base = result[-4]["sanity_start"]
            if base is not None and sanity[-1] is not None:
                roll = sanity[-1]-base
        receipts = None if actions is None else dict(collections.Counter(
            name for t, name in actions if a["sim"] < t <= b["sim"]))
        spent = values.get("spent")
        ratio = values["ate"]/spent if spent else None
        home = b.get("home")
        if home is not None:
            changes = [ev for ev in history if a["sim"] < ev["sim"] <= b["sim"]]
            home = dict(home, events=changes, losses=len(changes),
                        burning_peak=max((r.get("home") or {}).get("burning", 0) for r in window),
                        uncovered_peak=max((r.get("home") or {}).get("uncovered", 0) for r in window))
        result.append(dict(day=day, calendar_start=a["day"], seconds=b["sim"]-a["sim"], complete=full,
            source=method, forecast=forecast.get(a["day"]), confirmed=receipts,
            hunger_min=min((r["hunger"] for r in window if "hunger" in r), default=None),
            hunger_start=a.get("hunger"), hunger_end=b.get("hunger"), intake_ratio=ratio,
            stock_points=stock.get("food"), demand=stock.get("demand"), stock_change=stock_change,
            supply_ratio=(values["ate"]+stock_change)/spent if spent and stock_change is not None else None,
            stock_days=stock["food"]/stock["demand"] if stock.get("demand") else None,
            sanity_start=sanity[0], sanity_end=sanity[-1], sanity_min=min(sanity) if None not in sanity else None,
            sanity_net=sanity[-1]-sanity[0] if None not in sanity else None, sanity_5d=roll,
            dusk_nights=nights, home=home,
            hp_drop_sampled=sum(max(0,x["hp"]-y["hp"]) for x,y in zip(window,window[1:])),
            **values))
        first = i
    food_progress(result)
    return result


def render(d):
    def show(*keys):
        return "/".join("?" if d.get(k) is None else f"{d[k]:.3f}" for k in keys)
    state = "full" if d["complete"] else "partial"
    return (f"   D{d['day']} {state} {d['seconds']:.1f}s {d['source']} "
            f"ate/spent/stockDelta/supplyRatio/stockDays={show('ate','spent','stock_change','supply_ratio','stock_days')} "
            f"first10Ratio/gap={show('first10_ratio_to_date','first10_gap_to_date')} foodGate={d['food_gate']} "
            f"starvingSec={show('starving')} sanityNet/5d/min/insaneSec={show('sanity_net','sanity_5d','sanity_min','insane')} "
            f"darkSec/fuelNights={show('dark','dusk_nights')} darkHP={show('dark_damage')} cold/hot/wetSec={show('cold','hot','wet')} "
            f"hpCombat/other/sampledDrop={show('combat','other','hp_drop_sampled')} "
            f"home={json.dumps(d['home'], ensure_ascii=False) if d['home'] is not None else '?'}")
