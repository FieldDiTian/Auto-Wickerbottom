"""Cross-check the two arena fights against ordered server events."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import re

ROBOT = "wagboss_robot"
SCION = "alterguardian_phase4_lunarrift"


def valid_build(events):
    trades, placed, levers = events["trade"], events["placed"], events["lever"]
    if (len(trades) != 7 or len(placed) != 7 or len(levers) != 1
            or len({row[1] for row in trades}) != 7 or levers[0][-2:] != ["true", "true"]):
        return False
    counts = Counter()
    for n, (trade, receipt) in enumerate(zip(trades, placed), 1):
        cage = trade[2].removeprefix("gestalt_cage_filled")
        if cage not in {"1", "2", "3"} or trade[2] != "gestalt_cage_filled" + cage:
            return False
        counts[cage] += 1
        if (trade[3] != f"{n:.2f}" or receipt != [trade[3], f"{n-counts['3']:.2f}",
                                                "true" if counts["3"] else "false"]):
            return False
    return (counts["3"] == 1 and min(counts["1"], counts["2"]) > 0
            and levers[0][2:4] == [f"{counts['1']:.2f}", f"{counts['2']:.2f}"])


def valid_reserve(events, wrapped, extra):
    """Match package, released stack IDs and post-pickup inventory gains."""
    packed, released, gained = events["packed"], events["unpacked"], events["collected"]
    if len(released) != 4 or len(gained) != 4 or len({e[1] for e in released}) != 4:
        return False
    expected = Counter({"bomb_lunarplant": 2, "orangestaff": 2})
    package = released[0][0]
    if wrapped:
        if (events["parcel"] or len(packed) != 4 or len({e[1] for e in packed}) != 4
                or Counter(e[2] for e in packed) != expected
                or any(e[0] != package or e[3] != "20.00" or float(e[4]) >= float(released[0][4]) for e in packed)):
            return False
    elif packed or events["parcel"] != [[package, "40.00", "40.00"]]:
        return False
    if Counter(e[2] for e in released) != expected or any(e[0] != package or e[3] != "20.00" for e in released):
        return False
    by_id = {e[1]: e for e in released}
    if len({e[0] for e in gained}) != 4:
        return False
    for guid, name, count, at in gained:
        if guid not in by_id or [name, count] != by_id[guid][2:4] or float(at) < float(by_id[guid][4]):
            return False
    return len(events["ready"]) == 1 and events["ready"][0][-1] == ("120.00" if extra else "140.00")


def valid_guard(events, phase, boss, delay):
    try:
        due, = events["guard_due"]
        enter, = events["guard_enter"]
        finish, = events["guard_finish"]
        guard, = events["hound"]
        death, = [e for e in events["death"] if e[0] == boss]
        sequence = [marker for guid, marker in events["guard_order"] if guid == boss]
        return (phase in {"robot", "scion"}
                and sequence == ["target", "first_hit", "guard_due", "guard_enter", "guard_finish", "death"]
                and due[:2] == enter[:2] == finish[:2] == [phase, boss]
                and enter[2] == finish[2] == guard[0] and finish[3] == guard[1] == "true"
                and guard[-1] == "wickerbottom" and guard[2] == finish[-1]
                and delay > 0 and delay - .02 <= float(enter[-1]) - float(due[-1]) <= delay + .1
                and float(enter[-1]) <= float(finish[-1]) < float(death[-1]))
    except (ValueError, IndexError):
        return False


def valid_charges(events, casts, receipt, extra):
    # Both loadouts seal two staves, recover both and spend
    # one charge per blink. A package pickup is not a cast.
    try:
        initial = 100 if extra else 80
        levels = [float(row[0]) for row in events["charges"]]
        changes = Counter(v-u for u, v in zip(levels, levels[1:]))
        return (levels[:2] == [initial, initial - 40] and changes == Counter({-40: 1, 20: 2, -1: casts})
                and levels[-1] == initial - casts and min(levels) >= 0
                and receipt.get("war_last_casts") == str(initial - casts)
                and receipt.get("war_empty") == ("true" if min(levels) == 0 else "false"))
    except (ValueError, IndexError):
        return False


def valid_darts(events, receipt):
    """Prove both projectiles hit this hound before the boss could kill it."""
    try:
        enter, = events["guard_enter"]
        finish, = events["guard_finish"]
        initial, = events["hound_hp"]
        guid = enter[2]
        if (initial[:2] != [guid, "150.00"] or finish[2] != guid
                or any(receipt.get(k) != "2" for k in ("darts", "dart_shots", "war_darts"))
                or any(len(events[k]) != 2 for k in ("dart", "dart_hit"))
                or len({hit[1] for hit in events["dart_hit"]}) != 2):
            return False
        last = float(enter[-1])
        for shot, hit in zip(events["dart"], events["dart_hit"]):
            if (shot[:2] != [guid, "true"] or hit[0] != guid or hit[2] != "100.00"
                    or not 0 <= float(shot[2]) <= 8.01
                    or not last <= float(shot[-1]) <= float(hit[-1]) <= float(finish[-1])):
                return False
            last = float(hit[-1])
        # The lunar suit can retaliate for 10 before a shot. Every
        # decrement must still belong to her and reconcile with live HP.
        hp = 150.0
        last = float(enter[-1])
        impacts = []
        for victim, source, loss, remaining, at in events["hound_damage"]:
            if (victim != guid or source != "wickerbottom" or hp <= 0
                    or loss not in ("-10.00", "-100.00")
                    or not last <= float(at) <= float(finish[-1])):
                return False
            hp = max(0.0, hp + float(loss))
            if hp != float(remaining):
                return False
            if loss == "-100.00":
                impacts.append(at)
            last = float(at)
        return hp == 0 and impacts == [hit[-1] for hit in events["dart_hit"]]
    except (ValueError, IndexError):
        return False


def rear_strike(fields, damage, state, scion):
    """Confirm a melee hit before f76 against this Scion in this slam."""
    if not damage or not state or len(fields) != 6 or len(damage) != 4:
        return False
    guid, age, distance, projection, amount, now = fields
    try:
        age, distance, projection, amount, now = map(float, fields[1:])
        return (guid == scion == damage[0] == state[0] and state[1] == "slam"
                and damage[1] == "wickerbottom" and 0 < amount == -float(damage[2])
                and 0 <= age < 76/30 and abs(now-float(state[-1])-age) < .021
                and 0 < distance <= 4.01 and -distance-.01 <= projection < -.9*distance)
    except (ValueError, IndexError):
        return False


def inspect(lines):
    events = defaultdict(list)
    order = []
    bundled = wrapped = adds = False
    intercepts = []
    guard_phase = climate = None
    dart_kit = extra = False
    delay = 12
    state = {}
    hits = defaultdict(Counter)
    takeoff = early = 0
    casts = Counter()
    rear = leap_walks = cover_walks = 0
    nova = None
    last_damage = slam = scion_id = None
    for line in lines:
        if "RemoteCommandInput" in line:
            if "CHAMPION_CONFIG=" in line:
                bundled = "wagBundle=true" in line
                wrapped = "wagWrap=true" in line
                adds = "adds=true" in line
                dart_kit = "wagDarts=true" in line
                extra = "wagExtraStaff=true" in line
                timing = re.search(r'wagDelay=(\d+)', line)
                delay = int(timing[1]) if timing else 12
                mode = re.search(r'wagGuard="(\w+)"', line)
                guard_phase = mode[1] if mode else None
                meal = re.search(r'wagClimate="(\w+)"', line)
                climate = meal[1] if meal else None
            continue
        done = re.search(r"native action completed .*?action=(WAG_\w+) .*?target=orangestaff\b", line)
        if done and done[1] != 'WAG_RESERVE':
            casts[done[1]] += 1
        if nova is not None:
            if "native action completed " in line and " action=WAG_COVER_WALK " in line:
                nova["walk"] = True
            if "waiting cause=sheltered by a leg " in line and nova.get("walk"):
                nova["covered"] = True
            if done:
                nova["blink"] = True
        if "native action completed " in line and " action=WAG_LEAP_WALK " in line:
            leap_walks += 1
        if "[Champion] SCION_HIT " in line:
            fields = line.split("[Champion] SCION_HIT ", 1)[1].split()
            if rear_strike(fields, last_damage, slam, scion_id):
                rear += 1
            last_damage = None
        if "[Champion] TRIAL " in line:
            events["receipt"].append(dict(re.findall(r"\b(\w+)=(\S+)", line)))
        if "[Champion] GUARD hound " in line:
            fields = line.split("[Champion] GUARD hound ", 1)[1].split()
            events["hound"].append(fields)
            if len(fields) == 4 and fields[1] == "true" and fields[3] == "wickerbottom" and not events["lever"]:
                intercepts.append(len(events["trade"]))
        if "[Champion] WAR " not in line:
            continue
        name, *args = line.split("[Champion] WAR ", 1)[1].split()
        events[name].append(args)
        if name == "target" and args[1] == SCION:
            scion_id = args[0]
        if name == "state" and args[0] == scion_id:
            slam, last_damage = args, None
            if args[1] == "supernova":
                nova = {}
            elif args[1] == "supernova_burst_pst":
                if nova and nova.get("covered") and not nova.get("blink") and nova.get("burst"):
                    cover_walks += 1
                nova = None
            elif nova is not None and args[1] == "supernova_burst_loop":
                nova["burst"] = True
            elif not args[1].startswith("supernova"):
                nova = None
        elif name == "damage":
            last_damage = args
        if name in {"mission", "trade", "placed", "lever", "target", "death", "transition", "unlock", "end"}:
            order.append(name)
        if name in {"target", "death"}:
            events["guard_order"].append((args[0], name))
        elif name in {"guard_due", "guard_enter", "guard_finish"} and len(args) >= 2:
            events["guard_order"].append((args[1], name))
        if name == "state":
            state[args[0]] = args[1]
        elif name == "damage":
            guid, source = args[:2]
            if not hits[guid] and source in {"wickerbottom", "bomb_lunarplant"}:
                events["guard_order"].append((guid, "first_hit"))
            hits[guid][source] += 1
            takeoff += state.get(guid) == "leap_pre" and source == "wickerbottom"
            early += state.get(guid) == "dash_pre" and source == "bomb_lunarplant"
    targets = events["target"]
    robot = targets[0][0] if targets else None
    scion = targets[1][0] if len(targets) > 1 else None
    drops = {}
    conflict = False
    repeated = 0
    for owner, guid, prefab in events["scion_drop"]:
        if scion == owner:
            repeated += guid in drops
            conflict |= drops.setdefault(guid, prefab) != prefab
    loot = Counter(drops.values())
    reserve = {k: float(v) for k, v in events["reserve"]}
    death = events["death"]
    transition = events["transition"]
    legs = {guid for guid, owner, _ in events["leg"] if owner == scion}
    reasons = []
    bundled = bundled or bool(events["parcel"] or events["packed"] or events["unpacked"] or events["collected"])
    receipt = events["receipt"][0] if len(events["receipt"]) == 1 else {}
    charges_ok = valid_charges(events, sum(casts.values()), receipt, extra)
    if extra and (not wrapped or not (dart_kit or climate) or receipt.get("bombs") != "160"):
        reasons.append("loadout")
    doses = events["thermal"]
    if (climate or doses or events["charges"] and not dart_kit) and (
            climate not in {"mitegland", "frozenbananadaiquiri"}
            or not charges_ok or not 0 < len(doses) <= 20
            or not all(e[:2] == [climate, "true"] for e in doses)
            or not receipt.get("war_thermal") == receipt.get("war_doses") == str(len(doses))):
        reasons.append("climate")
    if (dart_kit or events["dart"] or events["hound_hp"]) and (
            not dart_kit or not guard_phase or not charges_ok or not valid_darts(events, receipt)):
        reasons.append("darts")
    if (guard_phase or events["guard_enter"]) and (
            not adds or not valid_guard(events, guard_phase, robot if guard_phase == "robot" else scion, delay)):
        reasons.append("guard")
    if adds and not guard_phase and len(intercepts) != 1:
        reasons.append("guard")
    if bundled and not valid_reserve(events, wrapped, extra):
        reasons.append("reserve")
    if len(events["mission"]) != 1 or events["mission"][0][:2] != ["celestial_C101", ROBOT]:
        reasons.append("mission")
    if not valid_build(events):
        reasons.append("build")
    if order != (["mission"] + ["trade", "placed"] * 7
                 + ["lever", "target", "death", "transition", "target", "death", "unlock", "end"]):
        reasons.append("order")
    if (len(targets) != 2 or robot == scion or targets[0][1:3] != [ROBOT, "22500.00"]
            or targets[1][1:3] != [SCION, "16000.00"] or len(transition) != 1
            or transition[0][:3] != [robot, scion, "16000.00"] or len(legs) != 3):
        reasons.append("handoff")
    if (len(death) != 2 or [e[:2] for e in death] != [[robot, "true"], [scion, "true"]]
            or not transition or not float(death[0][-1]) < float(transition[0][-1]) < float(death[1][-1])):
        reasons.append("kills")
    if not robot or not scion or not hits[robot] or not hits[scion] or set(hits) != {robot, scion} or any(
            set(sources) - {"wickerbottom", "bomb_lunarplant"} for sources in hits.values()):
        reasons.append("damage")
    if (conflict or loot["lunar_seed"] != 5 or loot["chesspiece_wagboss_lunar_sketch"] != 1
            or loot["wagstaff_item_1"] != 1 or loot["wagstaff_item_2"] != 1):
        reasons.append("drops")
    if events["unlock"] != [[scion, "true"]] or events["end"] != [["victory", "CONSTRUCT", "true"]]:
        reasons.append("ending")
    return dict(guard_phase=guard_phase, delay=delay, dart_hits=events["dart_hit"],
                hound_damage=events["hound_damage"], thermal=events['thermal'], charges=events['charges'], intercept_after=intercepts, bundled=bundled, wrapped=wrapped, collected=len(events["collected"]), robot=hits.get(robot, {}), scion=hits.get(scion, {}), reserve=reserve, casts=casts,
                rear_strikes=rear, leap_walks=leap_walks, cover_walks=cover_walks,
                takeoff=takeoff, dash_pre=early, drops=loot, duplicate_callbacks=repeated, missing=reasons)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--trial", help="section ID in trials.txt, e.g. wag_49_1")
    args = parser.parse_args()
    raw = args.log.read_text(errors="replace")
    if args.trial:
        blocks = {b.splitlines()[0]: b for b in raw.split("## ")[1:]}
        if args.trial not in blocks:
            parser.error("trial not found")
        raw = blocks[args.trial]
    print(json.dumps(inspect(raw.splitlines()), indent=2))


if __name__ == "__main__":
    main()
