"""Reconcile live attack events with the submitted kit and the receipt.

The old archive predates this evidence. Never count its missing fields as zeros.
"""
from collections import Counter
from pathlib import Path
import re
import math

from champion_world import forbidden, parse_receipt


def events(log):
    """Keep only real server events, never the injected Lua source."""
    for line in log.splitlines():
        if "RemoteCommandInput" in line:
            continue
        clean = re.sub(r"^\[[\d:]+\]: ", "", line).rstrip()
        if clean.startswith("[Champion] "):
            yield clean


def spin_counts(fields, result):
    spinning, totals = set(), Counter()
    for event in fields:
        if event[1:3] == ["NEST","spin_pre"]:
            spinning.add(event[3])
        elif event[1]=="NEST" and event[2] in {"spin_pst_loop", "death"}:
            spinning.discard(event[3])
        elif event[1]=="SPIN":
            if len(event)!=8 or event[2] not in {"miss","hit"} or event[3] not in spinning:
                raise ValueError("unmatched spin event")
            d, offset, rod, t = map(float,event[4:])
            if (not all(map(math.isfinite,(d,offset,rod,t))) or d<0 or offset<0 or offset>d+.02
                    or rod<0 and rod!=-1 or t<0):
                raise ValueError("invalid spin geometry")
            totals[event[2]] += 1
            totals["near"] += int(0<=rod<=37)
    for kind in ("miss","hit"):
        if result.get("spin_"+kind) != str(totals[kind]):
            raise ValueError("spin totals do not match receipt")
    return totals


def check_box(fields, settings, result, log):
    twins = settings["boss"] == "twins"
    hunt = settings.get("huntBox")
    kind = ("hunt_" if hunt else "summon_") + ("twins" if twins else "eye")
    if (not settings.get("terrarium") or settings["boss"] not in ("twins","eyeofterror")
            or settings["kit"].count("nightmarefuel") != int(twins)):
        raise ValueError("unexpected Terrarium setup")
    box = [f[2:] for f in fields if f[1]=="BOX"]
    orders = [x for x in box if x[0]=="order"]
    if not orders or len(orders[0])!=6:
        raise ValueError("missing Terrarium order")
    _, item, actor, _, _, _ = orders[0]
    if item==actor or not all(re.fullmatch(r"[1-9]\d*\.00",x) for x in (item,actor)):
        raise ValueError("invalid box or actor")
    resumes = [x for x in box if x[0]=="resume"]
    if hunt and len(orders)!=1 or not hunt and resumes:
        raise ValueError("unexpected repeat order")
    nights = len(orders)+len(resumes)
    expected, actions = [], []
    for index, order in enumerate(orders):
        if len(order)!=6 or order[4] in {o[4] for o in orders[:index]}:
            raise ValueError("duplicate Terrarium order")
        red = "true" if twins else "false"
        expected.append(["order",item,actor,kind,order[4],red if index else "false"])
        if twins and not index:
            expected.append(["trade",item,actor,"nightmarefuel","true"])
            actions.append("TERRARIUM_FUEL")
        expected.append(["on",item,actor,order[4],red])
        actions.append("TERRARIUM_ON")
    if hunt:
        serial = orders[0][4]
        for _ in resumes:
            expected.extend([["resume",item,actor,serial],["on",item,actor,serial,red]])
            actions.append("TERRARIUM_ON")
        if (result.get("box_hunt")!="true" or [x for x in box if x[0]=="hunt"]!=[
                ["hunt",serial,f"{nights:.2f}","true","true"]]):
            raise ValueError("unfinished multi-night hunt")
    confirmed = [match[1] for line in log.splitlines() if "RemoteCommandInput" not in line
                 and "[Wickerbot] TASK player_order step cause=native action completed" in line
                 and (match:=re.search(r" action=(TERRARIUM_FUEL|TERRARIUM_ON) .*target=terrarium ",line))]
    launches = [x for x in box if x[0] in ("order","trade","on","resume")]
    if (confirmed!=actions or launches!=expected or box[-1]!=["end",item,"true","true","true","true"]
            or any(result.get(k)!="true" for k in ("guide_box","box_done","box_solo","box_cooldown","loot_confirmed"))):
        raise ValueError("unconfirmed Guide activation or outcome")
    native = [f[2:] for f in fields if f[1]=="TERRARIUM"]
    if (not native or native[0][:2]!=[item,"twins" if twins else "summoned"]
            or len(native[0])!=(6 if twins else 5)
            or any(e[0]!=item for e in native)
            or [e[1] for e in native[1:]]!=["departed","reactivated","returned"]*(nights-1)
            or any(len(e)!=5 or e[2]!=native[0][2] for e in native if e[1] in ("departed","returned"))):
        raise ValueError("mismatched Terrarium spawn or return")
    if nights>1 and (result.get("eye_return_hit")!="true"
            or not (settings.get("resumeBox") or settings.get("returnNight"))):
        raise ValueError("missing damage on return")
    if hunt:
        bindings = [line.split()[3:] for line in excerpt(log)
                    if line.startswith("[Wickerbot] TERRARIUM engaged")]
        if bindings!=[[str(int(float(serial))),str(i),str(int(float(item))),str(int(float(native[0][2])))]
                       for i in range(1,nights+1)]:
            raise ValueError("wrong hunt, box or opponent")
    ids = native[0][3:5] if twins else native[0][2:3]
    members = ["twinofterror1","twinofterror2"] if twins else ["eyeofterror"]
    if len(set([actor,item,*ids]))!=len(ids)+2 or twins and (float(native[0][2])!=float(result["twin_manager"])
            or native[0][2] in ids or result["crimson"]!="true"):
        raise ValueError("unmatched encounter")
    full = "10000.00" if twins else "5000.00"
    if [x for x in box if x[0]=="target"]!=[["target",guid,name,full,full] for guid,name in zip(ids,members)]:
        raise ValueError("missing full health at arrival")
    if any(x[1] not in ids for x in box if x[0] in ("hit","death")):
        raise ValueError("unknown eye")
    # Require the order, switch and flyback in the same night. A receipt
    # flag alone cannot show whether any hits followed the final return.
    expected_phases = ["order","on","twins" if twins else "summoned"]
    expected_phases += ["departed","resume" if hunt else "order","on","reactivated","returned"]*(nights-1)
    phases = []
    last_hits = 0
    for event in fields:
        if event[1]=="TERRARIUM":
            phases.append(event[3])
            last_hits = 0
        elif event[1:3] in (["BOX","on"],["BOX","order"],["BOX","resume"]):
            phases.append(event[2])
        elif event[1:3]==["BOX","hit"]:
            if not phases or phases[-1] not in ("summoned","twins","returned"):
                raise ValueError("hit outside active Terrarium encounter")
            last_hits += 1
    if phases!=expected_phases or not last_hits:
        raise ValueError("incomplete Terrarium sequence")
    if settings.get("duskRecall"):
        recalls = [x for x in box if x[0]=="phase"]
        if not (twins or hunt) or len(recalls)!=nights-1 or any(
                len(x)!=4 or x[1]!=item or x[2] not in ("dusk","night") for x in recalls):
            raise ValueError("untracked Twins recall")
    for guid in ids:
        hits = [x for x in box if x[:2]==["hit",guid]]
        deaths = [x for x in box if x[:2]==["death",guid]]
        # Native death fires before the final healthdelta.
        if (not hits or hits[-1][-1]!="0.00" or any(x[2]!="wickerbottom" for x in hits)
                or deaths!=[["death",guid,"true",f"{len(hits)-1:.2f}"]]):
            raise ValueError("unattributed Terrarium kill")
    if settings.get("adds"):
        guards=[f for f in fields if f[1:3]==["GUARD","hound"]]
        if len(guards)!=1 or guards[0][4]!="true" or guards[0][-1]!="wickerbottom" or result.get("guard_own")!="true":
            raise ValueError("unconfirmed hound during summon")


def check_tribute(fields, guid, result, log):
    sand = [e[2:] for e in fields if e[1]=="SAND"]
    if (len(sand)!=6 or len(sand[0])!=7 or sand[0][0]!="trader"
            or sand[0][-2:]!=["true","true"] or sand[0][2]!=guid
            or result.get("season")!="summer" or result.get("ant_tribute")!="true"):
        raise ValueError("missing summer trader")
    home, target, first, second = sand[0][1:5]
    ids = (home, target, first, second)
    if (any(not re.fullmatch(r"[1-9]\d*(?:\.0+)?", value) for value in ids)
            or len(set(map(float,ids)))!=4 or sand[2][2:3] not in ([first],[second])):
        raise ValueError("unexpected thermal stone")
    if (len(sand[3])!=4 or sand[3][2] not in {"true","false"}
            or len(sand[4])!=4 or not 0 < float(sand[4][3]) <= float(result["time"])+1):
        raise ValueError("missing Antlion aggro")
    if sand[1:] != [["accept",guid,"true","freeze"],
                   ["give",guid,sand[2][2],"true","1.00","1.00"],
                   ["angry",guid,sand[3][2],"true"],["target",guid,"wickerbottom",sand[4][3]],
                   ["end",home,guid,"true"]]:
        raise ValueError("unverified cold tribute or Antlion death")
    # The raw game log also contains the injected script. Only count
    # runtime success messages from the real order worker.
    confirmed = []
    for line in log.splitlines():
        if "RemoteCommandInput" in line or "[Wickerbot] TASK player_order step cause=native action completed" not in line:
            continue
        match = re.search(r" action=(ANTLION_ARMOR|ANTLION_TRIBUTE) ",line)
        if match:
            confirmed.append(match.group(1))
    if confirmed != ["ANTLION_ARMOR","ANTLION_TRIBUTE"]:
        raise ValueError("missing armor or tribute action confirmation")


def check_crop(fields, guid, result):
    crop = [f[2:] for f in fields if f[1] == "CROP"]
    expected = ["timer", "elapsed"] + ["plant"] * 15 + ["killed", "fruit", "reset"]
    if (any(not e for e in crop) or [e[0] for e in crop] != expected
            or result.get("crop_spawn") != "true" or result.get("crop_fruit") != "true"):
        raise ValueError("missing crop spawn or fruit evidence")
    _, start, initial = crop[0]
    _, left, respawn = crop[-1]
    if (not 0 < float(start) <= float(initial) == 16800
            or not 9592 <= float(left) <= float(respawn) == 9600):
        raise ValueError("bad initial or respawn timer")
    def entity_id(value):
        if not re.fullmatch(r"[1-9]\d*(?:\.0+)?", value):
            raise ValueError("invalid entity id")
        return value.split(".")[0]

    seen = {entity_id(guid)}
    for i, (_, plant, count, boss) in enumerate(crop[2:17], 1):
        if (entity_id(plant) in seen or float(count) != i
                or boss != (guid if i == 15 else "-")):
            raise ValueError("unexpected mature plant or spawn")
        seen.add(entity_id(plant))
    _, parent, fruit, live = crop[-2]
    if (crop[-3] != ["killed", guid] or parent != guid or entity_id(fruit) in seen
            or live != "true"):
        raise ValueError("unmatched fruit drop")


def check_nest(fields, mother, result):
    born, living, fatal = set(), set(), set()
    egg = rod = None
    bound = reacted = False
    for event in fields:
        if event[1] != "NEST":
            continue
        tag, *data = event[2:]
        if tag == "rod":
            if rod or born:
                raise ValueError("unexpected lightning rod")
            rod = data[0]
        elif tag == "lightning":
            if data[0] != rod:
                raise ValueError("unmatched lightning rod")
        elif tag == "hatch":
            if (bound or len(data) != 3 or data[1] in born or float(data[2]) != 525
                    or egg and egg != data[0]):
                raise ValueError("unexpected hatchling")
            egg = data[0]
            born.add(data[1])
            living.add(data[1])
        elif tag == "calls":
            if data[0] != egg:
                raise ValueError("unmatched nest call")
        elif tag == "bound":
            if bound or len(born) != 5 or data[:2] != [egg, mother] or float(data[2]) != 5:
                raise ValueError("unmatched nest binding")
            bound = True
        elif tag == "guardian":
            if not bound or reacted or data[:3] != [egg, mother, "true"] or float(data[3]) != 5:
                raise ValueError("unmatched nest reaction")
            reacted = True
        elif tag == "pursuit":
            if not bound or data[0] not in living:
                raise ValueError("unexpected pursuing hatchling")
        elif tag in ("spin_pre", "spin_pst_loop"):
            if not bound or data[0] not in living or data[1] != "true":
                raise ValueError("unexpected spin")
        elif tag == "damage":
            # Health:SetVal sends death before DoDelta sends the final healthdelta.
            zero = float(data[4]) == 0
            if (not reacted or data[0] not in born or data[0] in fatal
                    or data[0] not in living and not zero or data[1:3] != ["true", "true"]):
                raise ValueError("outside or early hatchling damage")
            if zero:
                fatal.add(data[0])
        elif tag == "death":
            if not reacted or data[0] not in living or data[1] != "true":
                raise ValueError("unexpected hatchling death")
            living.remove(data[0])
        else:
            raise ValueError("unknown nest event")
    if (not rod or not reacted or living or fatal != born or result.get("nest_bound") != "true"
            or result.get("nest_kills") != "5"):
        raise ValueError("incomplete nest clear")


def audit(row, log=None, *, previous=False):
    settings, result = row["settings"], row["result"]
    if log is None:
        log = Path(row["log"]).read_text(errors="replace")
    lines = list(events(log))
    fields = [line.split() for line in lines if len(line.split(None, 2)) >= 2]
    trials = [line for line in lines if line.startswith("[Champion] TRIAL ")]
    if len(trials) != 1 or parse_receipt(trials[0]) != result:
        raise ValueError("receipt does not match the original TRIAL event")
    if settings.get("boss") != result.get("boss") or settings.get("scene") != result.get("scene"):
        raise ValueError("unexpected boss or scenario")
    if any(f[1] == "FORBIDDEN" for f in fields):
        raise ValueError("rejected weapon event")
    supplies = list(settings.get("food", {}))
    for key in ("kit", "books", "worn"):
        if key not in result:
            raise ValueError(f"missing {key} evidence")
        actual = result[key].split(",") if result[key] else []
        if key in settings and settings[key] != actual:
            raise ValueError(f"unexpected {key}")
        supplies.extend(actual)
    queen = settings["boss"] == "charlie_boss" and settings.get("members") == (
        ["charlie_boss", "shrouden"] if settings.get("shadowChain") else ["charlie_boss"])
    boom = "voidcloth_boomerang"
    if boom in supplies and (supplies.count(boom) != 1 or boom not in settings.get("kit", [])):
        raise ValueError("invalid boomerang supply")
    if forbidden(supplies, queen=queen, crystal=settings.get("boss")=="mutateddeerclops") or settings.get("bombs") or settings.get("darts"):
        raise ValueError("excluded combat supplies")
    for key in ("bomb_shots", "dart_shots", "staff_shots", "bombs", "darts"):
        if result.get(key) != "0":
            raise ValueError(f"unexpected or unmeasured {key}")
    if settings.get("guideBox") and result.get("outcome")=="win" and "box_done" in result:
        check_box(fields,settings,result,log)
    if settings.get("antTribute") and (settings["boss"]!="antlion" or not settings.get("surfaceProof")
            or not settings.get("hunt") or settings.get("kit",[]).count("heatrock")!=2):
        raise ValueError("invalid Antlion kit or hunt")
    if settings.get("cropSpawn") and (not settings.get("surfaceProof") or settings["boss"] != "lordfruitfly"):
        raise ValueError("unexpected crop scenario")
    if settings.get("spinProof"):
        spin_counts(fields, result)
    if settings.get("surfaceProof") and result.get("outcome") in {"win", "unconfirmed_guard"}:
        field = [f[2:] for f in fields if f[1] == "FIELD"]
        targets = [e for e in field if e[:1] == ["target"]]
        if (len(targets) != 1 or len(targets[0]) != 5 or targets[0][2] != settings["boss"]
                or targets[0][4] != "true" or result.get("surface_full") != "true"):
            raise ValueError("missing full-health field target")
        guid = targets[0][1]
        if settings.get("cropSpawn"):
            check_crop(fields, guid, result)
        if settings.get("mooseNest"):
            if settings.get("boss") != "moose" or result.get("season") != "spring":
                raise ValueError("unexpected nest scenario")
            check_nest(fields, guid, result)
        if settings.get("hunt"):
            marks = [f[2:5] for f in fields if f[1] == "HUNT"]
            marked = "antlion" if settings.get("antTribute") else "warg"
            if settings.get("antTribute"):
                check_tribute(fields,guid,result,log)
            if (marks != [[marked, guid, "true"]] or result.get("hunt_marked") != "true"
                    or not re.fullmatch(r"[1-9]\d*", str(result.get("hunt_kills", "")))):
                raise ValueError(f"missing matching {marked.title()} hunt order")
        damage = [e for e in field if e[:1] == ["damage"]]
        deaths = [e for e in field if e[:1] == ["death"]]
        if (len(deaths) != 1 or deaths[0][:3] != ["death", guid, "true"]
                or result.get("surface_fatal") != "true" or not damage
                or result.get("surface_hits") != str(len(damage)) or result.get("surface_other") != "0"
                or any(len(e) != 7 or e[1] != guid or e[2] != "wickerbottom" or e[5] != "true"
                       for e in damage) or float(damage[-1][4]) != 0):
            raise ValueError("unconfirmed solo field damage or death")
        if settings.get("adds") and result["outcome"] == "win":
            guards = [f[3:] for f in fields if f[1:3] == ["GUARD", "hound"]]
            if (len(guards) != 1 or len(guards[0]) != 4 or guards[0][1] != "true"
                    or guards[0][3] != "wickerbottom" or result.get("guard_own") != "true"):
                raise ValueError("missing hound kill by Wickerbottom")
    totals = [f[2:] for f in fields if f[1] == "WEAPONS"]
    weapons = {}
    if totals or not previous:
        if len(totals) != 1 or len(totals[0]) != 1:
            raise ValueError("expected one WEAPONS event")
        if totals[0] != ["-"]:
            for entry in totals[0][0].split(","):
                key, count = entry.split(":")
                if not key or key in weapons or not count.isdecimal() or int(count) < 1:
                    raise ValueError("invalid weapon counts")
                weapons[key] = int(count)
        if forbidden(weapons, queen=queen, crystal=settings.get("boss")=="mutateddeerclops"):
            raise ValueError("excluded attack weapon")

    pipe = "houndstooth_blowpipe"
    loaded = settings.get("pipeTeeth", 0)
    shots, hits = 0, 0
    targets, pending, launches = {}, Counter(), Counter()
    attacks = Counter()
    for f in fields:
        if f[1] == "QUEEN_ATTACK":
            if not queen or len(f) != 7 or f[4] not in {"opening", "reflect", "vine"}:
                raise ValueError("unexpected Queen stance")
            _, _, guid, name, stance, distance, _ = f
            ranged = name in {boom, pipe}
            if ((stance == "vine") != ranged or name not in weapons
                    or targets.setdefault("charlie_boss", guid) != guid):
                raise ValueError("wrong Queen weapon")
            if ranged and not 5.5 < float(distance) <= (10 if name == boom else 11.5):
                raise ValueError("unsafe Queen distance")
            attacks[name] += 1
            if attacks[name] > weapons[name]:
                raise ValueError("more Queen attacks than weapon uses")
            if name == boom:
                pending[boom, guid] += 1
            if name == pipe:
                launches[guid] += 1
        if f[1] == "BOOM_HIT":
            if len(f) < 5 or f[3] != "charlie_boss" or pending[boom, f[2]] <= 0 or not float(f[4]) > 0:
                raise ValueError("unmatched boomerang hit")
            pending[boom, f[2]] -= 1
        if f[1] not in {"PIPE_TARGET", "PIPE_HIT"}:
            continue
        if len(f) < 5 or f[3] not in settings["members"] or f[3] not in {"shrouden", "charlie_boss"}:
            raise ValueError("wrong pipe target")
        guid, target = f[2:4]
        if targets.setdefault(target, guid) != guid or len(set(targets.values())) != len(targets):
            raise ValueError("inconsistent target identity")
        if f[1] == "PIPE_TARGET":
            if target == "charlie_boss":
                if not queen or launches[guid] <= 0 or shots >= loaded - 10:
                    raise ValueError("unapproved Queen pipe launch")
                launches[guid] -= 1
            pending[target, guid] += 1
            shots += 1
        else:
            if pending[target, guid] <= 0 or not float(f[4]) > 0:
                raise ValueError("unmatched pipe hit")
            pending[target, guid] -= 1
            hits += 1
    throws = attacks[boom]
    if (result.get("boomerang_shots") != str(throws) or weapons.get(boom, 0) != throws
            or (throws and boom not in supplies) or any(launches.values())):
        raise ValueError("inconsistent Queen launches")
    if shots or loaded or pipe in supplies:
        abomination = settings["boss"] == "abomination" and settings["members"] == ["shrouden"]
        if (not (queen or abomination)
                or supplies.count(pipe) != 1 or pipe not in settings.get("kit", [])
                or not 1 <= loaded <= 40 or shots > loaded):
            raise ValueError("invalid pipe supply or target")
    if (result.get("pipe_shots") != str(shots) or result.get("pipe_hits") != str(hits)
            or totals and weapons.get(pipe, 0) != shots):
        raise ValueError("inconsistent pipe counts")
    return weapons if totals else None


def excerpt(raw):
    """Keep combat evidence, without console commands, machine paths or chat."""
    for line in raw.splitlines():
        if "RemoteCommandInput" in line:
            continue
        text = re.sub(r"^\[[\d:]+\]: ", "", line).rstrip()
        if text.startswith("World generated on build "):
            yield text
        elif text.startswith("[Champion] POS "):
            if "boss=shrouden/attack_pst/" in text and "act=DUEL_STRIKE" in text:
                yield text
        elif text.startswith("[Champion] "):
            yield text
        elif text.startswith(("[Wickerbot] TERRARIUM engaged", "[Wickerbot] TWIN dodge ",
                              "[Wickerbot] TWIN opening ", "[Wickerbot] TWIN exit ")):
            yield text
        elif text.startswith(("[Wickerbot] PURSUIT escape threat=eyeofterror_mini ",
                              "[Wickerbot] TASK player_order interrupted cause=pursuit ",
                              "[Wickerbot] TASK player_order resumed cause=summon_twins ",
                              "[Wickerbot] TASK player_order resumed cause=summon_eye ")):
            yield text
        elif (text.startswith("[Wickerbot] TASK player_order failed cause=#")
              and ("Summon the Twins" in text or "Summon the Eye" in text)):
            yield text
        elif text.startswith("[Wickerbot] TASK player_order waiting cause=已开盒，等待入夜 / Waiting for nightfall "):
            yield text
        elif (text.startswith("[Wickerbot] TASK survive_pursuit step cause=native action completed ")
              and " action=DUEL_STRIKE " in text and " target=eyeofterror_mini " in text):
            yield text
        elif text.startswith(("[Wickerbot] COMMIT ", "[Wickerbot] VARG refocus ",
                              "[Wickerbot] SCION saving lure", "[Wickerbot] DUEL patch ",
                              "[Wickerbot] DEER ", "[Wickerbot] WAG clear leap", "[Wickerbot] SCION fan cost",
                              "[Wickerbot] SCION short crossing", "[Wickerbot] BLINK skipped ",
                              "[Wickerbot] DUEL avoid charlie_boss from=charlie_boss_runner")):
            yield text
        elif text.startswith("[Wickerbot] TASK ") and ("action=DUEL_HAND_ESCAPE " in text
                                                    or "action=DUEL_PUNCH_BLINK " in text or "action=DUEL_BEAM_RUN " in text):
            yield text
        elif text.startswith("[Wickerbot] TASK ") and "waiting cause=sheltered by a leg " in text:
            yield text
        elif text.startswith("[Wickerbot] TASK ") and re.search(
                r"action=(?:DUEL_CALM|TERRARIUM_ON|TERRARIUM_FUEL|ANTLION_GOGGLES|DUEL_LIGHT|ANTLION_ARMOR|ANTLION_TRIBUTE|DUEL_VARG_\w+|WAG_\w+|BOSS_ARMOR|BOSS_HELM|DUEL_HEAL|DUEL_REGEN|DUEL_TEMP|DUEL_REPAIR|DUEL_SANITY|DUEL_UNEQUIP|DUEL_YAWN|DUEL_MINION|DUEL_[A-Z]+_BLINK) ", text):
            if "native action completed" in text or "failed cause=" in text or "action=DUEL_VARG_REFOCUS" in text:
                yield text


def archive(inputs, directory, *, previous=False):
    """Export every completed row, including losses. Do not modify source receipts."""
    from boss_report import summarize
    import json
    rows, blocks, seeds = [], [], set()
    for source in inputs:
        for line in source.read_text().splitlines():
            row = json.loads(line)
            seed = row.get("seed")
            if not seed or seed in seeds or row.get("changed_during_trial") is not False or not row.get("revision"):
                raise ValueError(f"untracked, reused or changing world in {source}")
            seeds.add(seed)
            raw = Path(row["log"]).read_text(errors="replace")
            block = "\n".join(excerpt(raw))
            if f"using seed: {seed}" not in block:
                raise ValueError("wrong server log")
            row["weapons"] = audit(row, block, previous=previous)
            row["audit"] = next(iter(next(summarize([row]))["outcomes"]))
            ref = f'{row["settings"]["boss"]}_{seed}'
            row["log"] = "trials.txt#" + ref
            blocks.append(f'## {ref}\n{block}\nSource {row["revision"]}\nAudit {row["audit"]}\n')
            rows.append(json.dumps(row, ensure_ascii=False))
    if not rows or any(path in text for text in rows + blocks for path in ("/Users/", "/var/folders/")):
        raise ValueError("empty or unsanitized archive")
    directory.mkdir(parents=True, exist_ok=False)
    (directory / "trials.txt").write_text("\n".join(blocks))
    (directory / "receipts.jsonl").write_text("\n".join(rows) + "\n")


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("receipts", nargs="+", type=Path)
    parser.add_argument("--archive", required=True, type=Path, help="new directory for the evidence")
    options = parser.parse_args()
    archive(options.receipts, options.archive)
