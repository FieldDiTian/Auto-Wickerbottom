"""Audit linked saves using native transfer epochs, samples and confirmed actions.

Surface time is the elapsed clock. Light exposure is sampled separately on
both shards. A missing transfer receipt must never count as a round trip.
"""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import re


TORCH_REQUEST = re.compile(r"^\[[\d:]+\]: \[Wickerbot\] CRAFT_REQUEST id=\d+ product=torch state=4\b")
DEATH = re.compile(r"^\[[\d:]+\]: \[Training\] DEATH day=\d+ \{")
TRANSFER = re.compile(r"^\[[\d:]+\]: \[Wickerbot\] SHARD (departure|arrival)\s+(\d+)\s+")


def read_rows(path):
    with path.open() as stream:
        for line in stream:
            if line.endswith("\n"):
                yield json.loads(line)


def bulb_deposit(row):
    return row.get("target") == "icebox" and (
        row.get("action") == "CHILL_EXPEDITION_LIGHTBULBS"
        or (row.get("action") == "STORE_lightbulb" and row.get("native") == "RUMMAGE"))


def receipts(path, windows):
    pending = {}
    torch_tokens = set()
    bulb_tokens = set()
    for row in read_rows(path):
        if row["type"] not in ("action", "attempt", "outcome") or row.get("sim") is None:
            continue
        # The shard session survives a round trip, the actor's token counter
        # does not. Match the verified residence before joining receipts.
        matches = [e for e, (start, end) in windows.items() if start <= row["sim"] <= end]
        if len(matches) != 1:
            continue
        epoch, = matches
        key = epoch, row.get("session"), row.get("token")
        if row["type"] == "action":
            pending[key] = row.get("item")
        elif (row["type"] == "attempt" and row.get("result") == "confirmed"
              and row.get("native") in ("BUILD", "EQUIP", "PICKUP")
              and "torch" in (row.get("item"), row.get("target"))):
            # Emergency equips may have an attempt receipt only.
            if key not in torch_tokens:
                torch_tokens.add(key)
                yield epoch, row, row.get("item")
        elif (row["type"] == "attempt" and row.get("result") == "confirmed"
              and (row.get("action") == "EXPEDITION_PICK_LIGHTBULB" or bulb_deposit(row))
              and key not in bulb_tokens and key[-1] is not None):
            bulb_tokens.add(key)
            yield epoch, row, None
        elif row["type"] == "outcome":
            item = pending.pop(key, None)
            if row.get("status") == "confirmed":
                if "torch" in (row.get("entity"), item) and (row.get("native") or row["action"]) in ("BUILD", "EQUIP", "PICKUP"):
                    if key in torch_tokens:
                        continue
                    torch_tokens.add(key)
                yield epoch, row, item


DARK_DAMAGE = re.compile(r"^\[[\d:]+\]: \[Training\] DARK_DAMAGE ([\d.eE+-]+)")


def arrival_credit(leg, previous):
    """One continuous registration interval per verified arrival, never a time budget."""
    proof = next((r.get("arrivalLight") for r in leg if r.get("arrivalLight")), None)
    if not proof or not previous or previous.get("resident"):
        return 0
    first = leg[0]
    if (not isinstance(proof, dict) or proof.get("epoch") != first["travelEpoch"]
            or proof.get("guid") != first["guid"] or not proof.get("item")
            or proof.get("lamp") not in ("lantern", "minerhat")
            or proof.get("before") != previous["shardDark"]):
        return 0
    if any(type(proof.get(k)) is not int for k in ("ticks", "frames", "start")):
        return 0
    start, ticks, frames = proof["start"], proof["ticks"], proof["frames"]
    if not (0 < frames <= ticks <= 90 and previous.get("tick", start+1) <= start <= first.get("tick", -1)):
        return 0
    if any(type(r.get("tick")) is not int or not isinstance(r.get("frame"), (int, float)) for r in leg):
        return 0
    seconds = frames/30
    for row in leg:
        if abs(row.get("frame", 0)-1/30)>1e-8:
            return 0
        if row.get("arrivalLight"):
            if (row["arrivalLight"] != proof or row["tick"] < start+ticks
                    or row["shardDark"]+1e-7 < proof["before"]+seconds):
                return 0
        elif row["tick"] > start+ticks:
            return 0
    return seconds


DARK_LIMIT_SECONDS = 5
FPS = 30  # FRAMES in the native simulation, independent of time scale


def dark_bound(rows):
    """Longest continuous gap in seconds, or a conservative upper bound for old logs."""
    exact = any("maxDarkFrames" in r for r in rows)
    previous = peak = block = 0
    for row in rows:
        raw = row.get("shardDark")
        if not isinstance(raw, (int, float)) or not 0 <= raw < float("inf"):
            return None, False
        frames = round(raw * FPS)
        delta = frames - previous
        if delta < 0 or abs(frames - raw * FPS) > .001:
            return None, False
        if exact:
            longest = row.get("maxDarkFrames")
            if (type(longest) is not int or not peak <= longest <= peak + delta
                    or (frames > 0 and longest == 0)):
                return None, False
            peak = longest
        else:
            # A complete interval with no new exposure separates two gaps.
            # Never assume the actor saw light at the report boundary.
            block = block + delta if delta else 0
            peak = max(peak, block)
        previous = frames
    return peak / FPS, exact


def within_limit(seconds):
    return seconds is not None and seconds <= DARK_LIMIT_SECONDS


def linked_dark_bound(samples, epochs, credited):
    """Join adjacent dark runs in travel order, without adding shard clocks."""
    peaks = {s: dark_bound(rows) for s, rows in samples.items()}
    if any(value is None for value, _ in peaks.values()):
        return None, False
    peak = max((round(value * FPS) for value, _ in peaks.values()), default=0)
    exact = all(valid for _, valid in peaks.values())
    if len(epochs) < 2:
        return peak / FPS, exact

    edges = {}
    for shard, rows in samples.items():
        limit = round(peaks[shard][0] * FPS)
        active = None
        previous = 0
        for row in rows:
            total = round(row["shardDark"] * FPS)
            delta, previous = total - previous, total
            # The first vacant sample includes frames since the last
            # resident report, up to and including departure.
            if row.get("resident"):
                active = row["travelEpoch"]
            if active is None:
                continue
            edge = row.get("darkEdge")
            if edge is not None:
                if not isinstance(edge, dict) or edge.get("epoch") != active:
                    return None, False
                head, tail, lit = (edge.get(k) for k in ("head", "tail", "lit"))
                if (type(lit) is not bool or any(type(v) is not int or not 0 <= v <= limit
                                                for v in (head, tail))
                        or (not lit and head != tail)):
                    return None, False
            else:
                # Old logs can bound the end runs by local peaks. Only
                # a witnessed light or a full clear interval splits them.
                exact = False
                head, tail, lit = edges.get(active, (0, 0, False))
                if not lit:
                    head = min(limit, head + delta)
                tail = min(limit, tail + delta)
                if row.get("resident") and (row.get("in_light") or (not delta and active in edges)):
                    lit, tail = True, 0
            edges[active] = head, tail, lit
            if not row.get("resident"):
                active = None

    carry = 0
    for epoch in epochs:
        if epoch not in edges:
            return None, False
        head, tail, lit = edges[epoch]
        # A verified arrival ended in light. Its short registration lag
        # cannot extend the outgoing tail or mask any subsequent gap.
        if epoch in credited:
            head, lit = 0, True
        peak = max(peak, carry + head)
        carry = tail if lit else carry + head
    return peak / FPS, exact


def exposure(samples, legs, epochs, raw, damage, complete):
    credits = {s: 0 for s in samples}
    credited = set()
    for shard, rows in samples.items():
        last_epoch = None
        for i, row in enumerate(rows):
            if row.get("shardDarkDamage") is None or row["shardDark"] < 0:
                complete = False
            if i:
                prev = rows[i-1]
                if (not 0 < row["sim"]-prev["sim"] <= 5.01
                        or row["shardDark"] < prev["shardDark"]):
                    complete = False
            if not row.get("resident"):
                continue
            epoch = row["travelEpoch"]
            if (not row.get("guid") or row.get("invincible") or row.get("clients")
                    or row.get("prefab") != "wickerbottom"
                    or (row.get("totals") or {}).get("dark", 0)/30 > row["shardDark"]+1e-7):
                complete = False
            if legs[epoch][0] is row:
                if last_epoch is not None and epoch <= last_epoch:
                    complete = False
                last_epoch = epoch
                if epoch != epochs[0] and i and damage == 0:
                    seconds = arrival_credit(legs[epoch], rows[i-1])
                    if seconds:
                        credited.add(epoch)
                        credits[shard] += seconds
            elif not i or not rows[i-1].get("resident") or rows[i-1]["travelEpoch"] != epoch:
                complete = False
    counted = {s: round(raw[s] - credits[s], 8) for s in raw}
    longest, exact = linked_dark_bound(samples, epochs, credited)
    return dict(dark_bound_seconds=longest, dark_bound_exact=exact,
                credited_seconds=sum(credits.values()), credited_by_shard=credits,
                counted_darkness=counted, dark_damage=damage,
                exposure_ok=complete and damage == 0 and within_limit(longest))


def audit(root):
    samples = defaultdict(list)
    legs = defaultdict(list)
    stopped = False
    for row in read_rows(root/"samples.jsonl"):
        if row.get("deaths") or row.get("ghost") or row.get("hp", 1) <= 0:
            stopped = True
        samples[row["shard"]].append(row)
        if row.get("resident"):
            legs[row["travelEpoch"]].append(row)
        if stopped:
            break
    primary = samples["Master"]
    start = next(r for r in primary if r.get("resident"))
    elapsed = primary[-1]["sim"] - start["sim"]
    dark, transfers, counts = {}, set(), Counter()
    requests = 0
    damage = {}
    for shard in ("Master", "Caves"):
        series = samples[shard]
        if not series:
            raise ValueError("missing shard samples")
        # Shard counters begin at observer installation. A first resident
        # sample can already include exposure before the five-second report.
        dark[shard] = series[-1]["shardDark"]
        damage[shard] = max((r.get("shardDarkDamage") or 0 for r in series))
        with (root/(shard+".log")).open(errors="replace") as stream:
            for line in stream:
                # A death can terminate the trial before another periodic
                # sample. Keep the measured exposure interval unchanged.
                if DEATH.match(line):
                    stopped = True
                hit = DARK_DAMAGE.match(line)
                if hit:
                    damage[shard] = max(damage[shard], float(hit[1]))
                if TORCH_REQUEST.match(line):
                    requests += 1
                match = TRANSFER.match(line)
                if match:
                    transfers.add((shard, match[1], int(match[2])))
    epochs = sorted(legs)
    if not epochs or legs[epochs[0]][0]["shard"] != "Master":
        raise ValueError("missing surface handover")
    verified = set()
    times = {}
    refills = Counter()
    first_stock = {}
    yields = defaultdict(Counter)
    chilled = Counter()
    for i, epoch in enumerate(epochs):
        leg = legs[epoch]
        shard = leg[0]["shard"]
        if len({(r["shard"], r["guid"]) for r in leg}) != 1:
            raise ValueError("identity changed within one epoch")
        if i:
            prev = epochs[i-1]
            src = legs[prev][0]["shard"]
            if (epoch != prev+1 or src == shard or (src, "departure", epoch) not in transfers
                    or (shard, "arrival", epoch) not in transfers):
                raise ValueError("unverified shard transfer")
            verified.update(((src, "departure", epoch), (shard, "arrival", epoch)))
        times[epoch] = leg[0]["sim"], leg[-1]["sim"]
        if "carried" in leg[0]:
            first_stock[epoch] = (leg[0]["carried"] or {}).get("lightbulb", 0)
    for shard in samples:
        windows = {e: times[e] for e in epochs if legs[e][0]["shard"] == shard}
        for epoch, row, item in receipts(root/(shard+".trace.jsonl"), windows):
            if row["type"] == "attempt":
                items = (row.get("changes") or {}).get("items") or {}
                delta = items.get("lightbulb", 0)
                if (shard == "Caves" and row.get("action") == "EXPEDITION_PICK_LIGHTBULB"
                        and (row.get("target") or "").startswith("flower_cave") and delta > 0):
                    yields[epoch][delta] += 1
                # Gross deposits in this surface stay, not unique bulbs or net production.
                if shard == "Master" and bulb_deposit(row) and delta < 0:
                    chilled[epoch] -= delta
            action = row.get("native") or row["action"]
            entity = row.get("entity")
            if action in ("ADDFUEL", "ADDWETFUEL") and entity in ("lantern", "minerhat"):
                counts["refill_"+str(item)] += 1
                if item == "lightbulb":
                    refills[epoch] += 1
            if "torch" in (entity, item, row.get("target")) and action in ("BUILD", "EQUIP", "PICKUP"):
                counts["torch_"+action] += 1
            if shard == "Caves" and action == "PICK" and (entity or "").startswith("flower_cave") and (
                    row.get("context") or {}).get("task") == "bulb_expedition":
                counts["picks_"+str(epoch)] += 1
    trips = []
    for e in epochs:
        if legs[e][0]["shard"] == "Caves":
            picks = counts["picks_"+str(e)]
            amounts = yields[e]
            complete = sum(amounts.values()) == picks
            departure = legs[e-1][-1]
            before = (departure["carried"] or {}).get("lightbulb", 0) if "carried" in departure else first_stock.get(e)
            after = first_stock.get(e+1)
            trips.append(dict(epoch=e, lighting=any(r.get("lightTrip") for r in legs[e]),
                              goal=next((r["bulbGoal"] for r in legs[e] if r.get("bulbGoal")), None),
                              picks=picks, returned=e+1 in legs, carried_on_return=after,
                              harvested=sum(n*k for n,k in amounts.items()) if complete else None,
                              triple_picks=amounts[3] if complete else None,
                              net_carried=after-before if None not in (before, after) else None,
                              chilled=chilled[e+1] if e+1 in legs else None,
                              bulb_refills_in_cave=refills[e], bulb_refills_after_return=refills[e+1]))
    # Never sum local simulation clocks. A dormant surface still advances
    # during the excursion. If dawn/dusk was not sampled, leave it unknown.
    length = start["daySeconds"]
    full_days = int((elapsed + .001) / length)
    dusk, seen = {}, set()
    # On some handovers the first resident arrives after observer startup.
    # Her actual inventory at takeover counts only if it is still dusk.
    stock = start.get("stock") or {}
    if start.get("phase") == "dusk" and stock.get("night") and stock.get("fuel") is not None:
        dusk[1] = stock["fuel"] / stock["night"]
    for row in primary:
        snapshot = row.get("dusk") or {}
        stamp = snapshot.get("sim", -1)
        delta = stamp - start["sim"]
        if delta < 0 or stamp in seen or not snapshot.get("night"):
            continue
        seen.add(stamp)
        # Seasonal changes can put two dusks in one elapsed day. Older
        # observers dated only the enclosing sample, not the transition.
        day = snapshot.get("day")
        if day is None and row.get("phase") == "dusk" and 0 <= row["sim"] - stamp <= 5.01:
            day = row.get("day")
        if day is not None and "day" in start:
            index = day - start["day"] + (start.get("phase") != "night")
        else:
            index = int(delta / length) + 1
        supply = snapshot["fuel"] / snapshot["night"]
        dusk[index] = min(dusk.get(index, supply), supply)
    observed = {name: rows[-1]["spoiledBulbs"] - rows[0]["spoiledBulbs"]
                for name, rows in samples.items() if "spoiledBulbs" in rows[0] and "spoiledBulbs" in rows[-1]}
    spoiled = sum(observed.values()) if all(leg[0]["shard"] in observed for leg in legs.values()) else None
    cold = [r["stock"]["coldBulbs"] for r in primary if "coldBulbs" in (r.get("stock") or {})]
    known = all(r.get("shardDarkDamage") is not None for rows in samples.values() for r in rows)
    hp = sum(damage.values()) if known or any(damage.values()) else None
    complete = (not stopped and transfers == verified and all(t["returned"] for t in trips)
                and primary[-1].get("resident") is True and not samples["Caves"][-1].get("resident"))
    light = exposure(samples, legs, epochs, dark, hp, complete)
    nights = [dusk.get(day) for day in range(1, full_days+1)]
    return dict(seconds=elapsed, terminal=stopped, darkness=dark, spoiled_observed=spoiled, **light,
                sv1_light_ok=light["exposure_ok"] and full_days>=10 and all(
                    n is not None and n>=2 for n in nights[:10]),
                cold_first_last=[cold[0], cold[-1]] if cold else None,
                raw_dark_per_day=sum(dark.values())*length/elapsed if elapsed else None,
                dark_per_day=sum(light["counted_darkness"].values())*length/elapsed if elapsed else None,
                dusk_nights=nights,
                trips=trips, receipts=dict(counts), unmatched_transfers=len(transfers-verified),
                torch_requests=requests,
                light_before_descent=[legs[t["epoch"]-1][-1].get("light_seconds") for t in trips],
                torch_pending_samples=sum(r.get("craft_request") == "torch" for r in primary),
                waits=Counter(r["lightWait"] for r in primary if r.get("lightWait")).most_common(3))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    for p in sorted(parser.parse_args().run.glob("*/samples.jsonl")):
        print(p.parent.name, json.dumps(audit(p.parent), ensure_ascii=False))
