"""Post-process a closed SV episode. Never use another world's score as its baseline."""
import hashlib
import json
from pathlib import Path
import traceback

SCORER = Path(__file__).read_bytes()
# Match the native creatures. Spider dens and other lunar birds share
# prefixes with eligible victims but are different prefabs.
MINOR_KILLS = frozenset("""
    hound firehound icehound moonhound clayhound mutatedhound hedgehound
    spider spider_warrior spider_hider spider_spitter spider_dropper
    spider_moon spider_healer spider_water bird_mutant frog lunarfrog mosquito
""".split())


def read(path):
    return json.loads(path.read_text())


def save(path, value):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n")
    tmp.replace(path)


def conditions(root, opts, revision):
    source = read(root / "source.json")
    result = read(root / "result.json")
    replay = getattr(opts, "replays", {}).get(root.name) or {}
    case_file = root.parent / "cases.json"
    case = read(case_file).get(root.name, {}) if case_file.exists() else {}
    return dict(revision=revision, world=source["world"], fault=source["fault"],
                start={s: [result[s][k] for k in ("session", "loaded", "digest")]
                       for s in ("Master", "Caves")},
                home=bool(getattr(opts, "existing_home", False) or replay.get("existing_home")),
                replay=bool(replay), until=replay.get("until"), portal=replay.get("portal"),
                account=case.get("account"), avoid=case.get("avoid"),
                days=None if replay or not opts.days else float(opts.days),
                minutes=None if replay or not opts.minutes else float(opts.minutes),
                speed=float(opts.speed), orders=opts.orders, approve=opts.approve, solo=opts.solo,
                keep_world=opts.keep_world, until_death=opts.until_death, trial=opts.trial)


def index_dir(root, data):
    key = json.dumps(data["conditions"], sort_keys=True).encode()
    return root.parents[1] / ".sv-scores" / hashlib.sha256(key).hexdigest()


def register(root, data):
    directory = index_dir(root, data)
    directory.mkdir(parents=True, exist_ok=True)
    label = hashlib.sha256(data["run"].encode()).hexdigest()
    save(directory / (label + ".json"), [root.parent.name, root.name])


def baseline(root, current):
    # Pin the newest earlier different build. Same-build repeats only measure noise.
    run = root.parent
    repeat = None
    paths = sorted(index_dir(root, current).glob("*.json"),
                   key=lambda p: p.stat().st_mtime_ns, reverse=True)
    for pointer in paths:
        try:
            batch, name = read(pointer)
            if batch == run.name or any(Path(n).name != n or n == ".." for n in (batch, name)):
                continue
            path = run.parent / batch / name / "score.json"
            old = read(path)
            if not old.get("eligible") or old.get("conditions") != current["conditions"]:
                continue
            status = read(path.parents[1] / "status.json")
            if status["state"] not in ("finished", "finished_with_incidents"):
                continue
            if old["started"] >= current["started"]:
                continue
            if old["build"] != current["build"]:
                return old
            if repeat is None:
                repeat = old
        except (ValueError, OSError, KeyError):
            continue
    return repeat


def compare(old, new):
    keys = sorted(set(old["points"]) | set(new["points"]))
    def delta(a, b):
        return {k: round(b.get(k, 0) - a.get(k, 0), 5) for k in keys}
    changes = delta(old["points"], new["points"])
    daily = delta(old["per_day"], new["per_day"]) if old["days"] and new["days"] else {}
    return dict(baseline=old["run"], build=old["build"],
                kind="repeat" if old["build"] == new["build"] else "code_change",
                before=old["total"], after=new["total"],
                death_before=old.get("death"), death_after=new.get("death"),
                failure_before=old["failure"], failure_after=new["failure"],
                days_before=old["days"], days_after=new["days"],
                improved={k:v for k,v in changes.items() if v > 0},
                regressed={k:v for k,v in changes.items() if v < 0},
                daily_delta=daily)


def finish(run, name, opts, complete):
    root = run / name
    if not (root / "samples.jsonl").exists():
        return dict(eligible=False, error="Missing trial samples")
    try:
        data = measure(root, opts, complete)
        if data["eligible"]:
            old = baseline(root, data)
            if old:
                data["comparison"] = compare(old, data)
        save(root / "score.json", data)
        (root / "score.md").write_text(render(data))
        if data["eligible"]:
            register(root, data)
        summary = {k:data[k] for k in ("total", "days", "failure", "death", "dark_bound", "eligible", "warnings", "comparison")}
        summary["file"] = name + "/score.json"
    except Exception as exc:
        # Preserve original trial verdicts, and expose analysis failures independently.
        traceback.print_exc()
        summary = dict(eligible=False, error=str(exc))
    print("[SV score]", name, json.dumps(summary, ensure_ascii=False), flush=True)
    return summary


def render(data):
    lines = [f"# {data['run']} · {data['build'][:12]}", "",
             f"得分 {data['total']} · 首命 {data['days']:.4f} 天 · 失败事件 {data['failure'] or '无记录'}",
             f"首命死亡 {data.get('death')} · 连续黑暗上界 {data.get('dark_bound')} 秒",
             *data["warnings"], ""]
    if data.get("meteors"):
        lines += [f"陨石直接家损 {len(data['meteors'])} 次，保留记录，免扣分。", ""]
    change = data["comparison"]
    if change:
        title = "同版复测" if change["kind"] == "repeat" else "版本对照"
        lines += [f"{title} · {change['baseline']} · {change['build'][:12]}",
                  f"得分 {change['before']} → {change['after']} · 首命 {change['days_before']:.4f} → {data['days']:.4f} 天",
                  f"原失败事件 {change['failure_before'] or '无记录'}", ""]
    else:
        lines += ["没有可配对的完整基线，保留本次记录。", ""]
    lines += ["| 分项 | 得分 | 增减 | 每日得分 | 每日增减 |", "|---|---:|---:|---:|---:|"]
    changes = {**change["improved"], **change["regressed"]} if change else {}
    for key in sorted(set(data["points"]) | set(changes)):
        diff = f"{changes.get(key,0):+.5f}" if change else "—"
        rate = data["per_day"].get(key, "—")
        daily = f"{change['daily_delta'][key]:+.5f}" if change and key in change["daily_delta"] else "—"
        lines.append(f"| {key} | {data['points'].get(key,0):.3f} | {diff} | {rate} | {daily} |")
    if data["failure"]:
        lines += ["", "首个失败事件终止计分，原始记录保留在该档日志。"]
    elif change and change["regressed"]:
        lines += ["", "复查扣分增加或收益减少的分项，结合每日变化区分时长影响。"]
    return "\n".join(lines) + "\n"


def measure(root, opts, complete):
    code = read(root.parent / "code.json")
    report = evaluate(root)
    days = report["days"]
    points = report["points"]
    warnings = report["warnings"]
    if not complete:
        warnings.append("中止或测试异常，不能作为基线")
    return dict(run=root.parent.name + "/" + root.name, build=code["mod_tree_sha256"],
                started=code["started"], conditions=conditions(root, opts, revision(root.parent)),
                eligible=complete and not warnings and days > 0, comparison=None,
                per_day={k:round(v/days,5) for k,v in points.items()} if days else {},
                **report)


def revision(directory):
    digest = hashlib.sha256(SCORER)
    for name in ("observe.lua", "sv_home.lua"):
        digest.update((directory / name).read_bytes())
    return digest.hexdigest()


def evaluate(root):
    from collections import Counter
    import re
    import light_trial
    import survival_daily

    rows = []
    for row in light_trial.read_rows(root / "samples.jsonl"):
        rows.append(row)
        if row.get("deaths") or row.get("ghost") or row.get("hp",1) <= 0:
            break
    master = [r for r in rows if r["shard"] == "Master"]
    start = next(i for i,r in enumerate(master) if r["resident"])
    master = master[start:]
    day = master[0]["daySeconds"]
    warnings = set()
    home_damage = survival_daily.home_harm(master)
    harm = home_damage["incidents"]
    meteors = {(e["sim"], e["guid"], e["cause"]): e for e in home_damage["meteors"]}
    if home_damage["incomplete"]:
        warnings.add("旧监测器在首次陨石伤害后停止记录家损")
    failure = harm[0] if harm else None
    points = Counter()
    events = Counter()
    audit = light_trial.audit(root)
    if audit.get("unmatched_transfers") or audit["dark_damage"] is None:
        warnings.add("分片交接或黑暗伤害证据不完整")
    # Score only the first life. A hard failure is a verdict in its own
    # right, never a subtotal with rewards earned after the incident.
    receipts = {"Master": [], "Caves": []}
    incidents = []
    for shard, entries in receipts.items():
        first = next((r for r in rows if r["shard"] == shard), None)
        if not first:
            warnings.add("缺少分片采样")
            continue
        death = None
        with (root / (shard+".log")).open(errors="replace") as stream:
            for line in stream:
                if death is not None:
                    # A lethal hit emits DEATH inside DoDelta, before its
                    # DARK_HARM receipt. Never read into a later life.
                    if not line.startswith(death[0]):
                        break
                    if not line.startswith(death[0] + "[Training] "):
                        continue
                    if not line.startswith(death[0] + "[Training] DARK_HARM "):
                        break
                elif light_trial.DEATH.match(line):
                    if not audit["dark_damage"]:
                        break
                    prefix, detail = line.split("[Training] DEATH day=", 1)
                    day_number, raw = detail.split(" ", 1)
                    death = prefix, int(day_number), json.loads(raw)
                    continue
                match = re.match(r"^\[[\d:]+\]: \[Training\] (SCORE|HOME_HARM|DARK_HARM) (\{.*\})",line)
                if not match:
                    continue
                e = json.loads(match[2])
                if death and (e.get("day") != death[1] or e.get("cause") != "darkness"
                              or any(k not in e or e[k] != death[2].get(k) for k in ("x", "z"))):
                    break
                if match[1] == "HOME_HARM" and survival_daily.meteor_damage(e):
                    meteors[e["sim"], e.get("guid"), e["cause"]] = e
                    if (master[-1].get("home") or {}).get("guardVersion", 0) < 3:
                        warnings.add("旧监测器在首次陨石伤害后停止记录家损")
                    continue
                if match[1] == "SCORE":
                    entries.append(e)
                else:
                    elapsed = e["sim"] - (master[0]["sim"] if shard=="Master" else first["sim"])
                    incidents.append((elapsed,dict(e,shard=shard)))
                    break
    if failure:
        incidents.append((failure["sim"]-master[0]["sim"],dict(failure,shard="Master")))
    if audit["dark_damage"] and not any(e["cause"]=="darkness" for _,e in incidents):
        warnings.add("缺少首次暗伤的精确时刻")
        incidents.append((master[-1]["sim"]-master[0]["sim"],dict(cause="darkness")))
    if incidents:
        elapsed,failure = min(incidents,key=lambda pair:pair[0])
        return dict(total=-999,days=max(0,elapsed)/day,points={},warnings=sorted(warnings), meteors=list(meteors.values()),
                    failure=failure,events={},death=audit["terminal"],dark_bound=audit["dark_bound_seconds"])
    seconds = master[-1]["sim"] - master[0]["sim"]
    days = seconds / day
    points["survival"] = days * 100
    points["darkness"] = -5 * sum(audit["counted_darkness"].values())
    for a,b in zip(master,master[1:]):
        home = a.get("home") or {}
        if not home.get("guardVersion") or "storedHunger" not in home or "stores" not in home:
            warnings.add("家损或库存数据不完整")
            continue
        dt = (b["sim"]-a["sim"]) / day
        points["food"] += home["storedHunger"] * dt / 25
        for key in ("log","cutgrass","twigs","flint","silk","rocks","goldnugget"):
            points[key] += (home.get("stores") or {}).get(key,0) * dt / 10
    for shard in ("Master","Caves"):
        series = [r for r in rows if r["shard"] == shard]
        last = series[-1]
        for band,weight,t in zip(("wet","wet30","wet50"),(.1,1,3),last["wetBands"]):
            points[band] -= weight*t
        for a,b in zip(series,series[1:]):
            if not a["resident"] or not b["resident"] or a.get("guid") != b.get("guid"):
                continue
            dt = b["sim"] - a["sim"]
            for key in ("hp","hunger","sanity"):
                points[key] += 20 * dt/day * max(0,min(1,a[key]/a["maximum"][key]))
            loss = a["sanity"]-b.get("sanity",a["sanity"])
            if loss > 0 and loss >= .4*dt-1e-5:
                points["sanity_drop"] -= 2*loss
        seen = set()
        for e in receipts[shard]:
            kind,name = e["kind"],e.get("name","")
            key = (kind,name,e.get("guid"),e["tick"])
            if kind == "kill":
                key = (kind,name,e.get("guid"))
            if key in seen or e["sim"] > last["sim"]:
                continue
            seen.add(key)
            if kind == "kill":
                if e.get("extra") or name in ("leif","leif_sparse","warg","mutatedwarg","spiderqueen",
                                              "deerclops","mutateddeerclops","bearger","mutatedbearger"):
                    kind = "boss"
                elif name in MINOR_KILLS:
                    kind = "minor"
                else:
                    continue
                events[name] += 1
            else:
                events[kind] += 1
            points[kind] += dict(boss=200,minor=1,plant=2,harvest=3,cook=4,eat=1,giant_crop=10,fill=1)[kind]
    return dict(total=round(sum(points.values()),5), days=days,
                points=dict(points), warnings=sorted(warnings), meteors=list(meteors.values()), failure=failure,
                events=events, death=audit["terminal"], dark_bound=audit["dark_bound_seconds"])
