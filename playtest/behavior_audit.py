"""Review Wickerbottom behavior from a training run, shard logs, or rolling debug logs.

    python3 -B playtest/behavior_audit.py training/runs/RUN --out evidence/review
    python3 -B playtest/behavior_audit.py Master.log Caves.log --check

No game processes, network access, or changes to input files. --check exits 1
on a finding and 2 on insufficient evidence. No findings is not a gameplay pass.
"""
import argparse
from collections import Counter, defaultdict
import json
import os
from pathlib import Path
import tempfile
from urllib.parse import quote

from behavior_rules import scan
from decision_trace import capture


RULES = {
    "guide_report": ("持书人反馈 / Guide report", "查看标记前后的决策和动作 / Check the decisions and actions around the marker"),
    "recorder_error": ("黑匣子写入异常 / Recorder error", "检查存储和记录日志 / Check storage and recorder logs"),
    "fault_failed": ("恢复验收失败 / Recovery failed", "核对原指令和实际拾取目标 / Check the order and actual pickup targets"),
    "runtime_error": ("Lua 运行错误 / Lua error", "检查首个报错行 / Inspect the first error"),
    "fixture_failed": ("场景验收失败 / Scenario failed", "检查场景结束条件 / Inspect the scenario assertion"),
    "death": ("角色死亡 / Death", "检查死因和前一条生存决策 / Check cause and last survival decision"),
    "delivery_mismatch": ("交付不符 / Delivery mismatch", "核对冰箱、堆叠和订单数量 / Compare fridge, stacks and order"),
    "gear_loop": ("反复换装 / Gear loop", "检查每次换装前的冷热预测 / Compare temperature forecasts before each swap"),
    "safety_loop": ("反复避险 / Safety loop", "核对接管与解除条件 / Compare override and release conditions"),
    "order_timeout": ("指令超时 / Guide timeout", "核对缺料、工具和通路 / Check materials, tools and access"),
    "route_retry": ("重复寻路 / Route retry", "核对目标选择和备选路径 / Check target choice and alternative routes"),
    "stall": ("连续受阻 / Repeated failure", "查看受阻前的动作和目标 / Inspect the preceding action and target"),
}
CHECKS = {"bulbs": "荧光果入库 / Bulbs stored", "brightshade": "亮茄解冻前恢复施肥 / Fertilizing resumed",
          "climate": "换装后继续采集 / Gathering after gear change"}


def inputs(paths):
    """Never walk a copied save, mod directory or Workshop cache."""
    found = {}
    for path in paths:
        if path.is_file():
            files = [path]
        elif path.is_dir():
            files = [p for mask in ("*.log", "wickerbot_debug.txt", "*/Master.log", "*/Caves.log",
                                     "*/server_log.txt") for p in sorted(path.glob(mask))
                     if p.is_file() and p.name != "worker.log"]
        else:
            raise FileNotFoundError(str(path))
        if not files:
            raise ValueError("No shard logs in " + str(path))
        for p in files:
            found[p.resolve()] = None
    return list(found)


def review(files, require=()):
    sources = [scan(path) for path in files]
    faults = [s["fault"] for s in sources if "fault" in s]
    counts, rules, deliveries, checks = Counter(), Counter(), Counter(), Counter()
    for source in sources:
        counts.update(source["counts"])
        rules.update(f["rule"] for f in source["findings"])
        deliveries.update(d["verdict"] for d in source["deliveries"])
        checks.update(check["name"] for check in source["checks"])
    missing = sorted(set(require) - checks.keys())
    incomplete = bool(missing or deliveries["incomplete"] or any(f["verdict"] == "incomplete" for f in faults)
                      or not (counts["steps"] or checks or faults))
    status = "review" if rules else "incomplete" if incomplete else "no_flags"
    return dict(schema=1, sources=sources, summary=dict(status=status, files=len(sources),
                counts=counts, findings=sum(rules.values()), by_rule=rules, deliveries=deliveries,
                verified=checks, missing=missing, faults=faults))


def link(path, root, line=None):
    rel = os.path.relpath(path, root)
    label = "/".join(Path(rel).parts[-2:])
    anchor = f"#L{line}" if line else ""
    return f"[{label}{anchor}]({quote(rel)}{anchor})"


def detail(f):
    if f["rule"] == "runtime_error" and "frame" in f:
        return f"`{f['frame']}` · {f['trigger']['text']}"
    if f["rule"] == "fault_failed":
        return f"{f['mode']} · {f['reason']}"
    if f["rule"] == "death":
        return " · ".join(f"{k}={f[k]}" for k in ("cause", "stimulus", "task") if k in f)
    if f["rule"] == "gear_loop":
        return (f"Run {f['run']} · {' ↔ '.join(f['pair'])} · 换装 / changes {f['changes']} · "
                f"最长交替 / longest streak {f['longest']}")
    if f["rule"] == "route_retry":
        return f"Run {f['run']} · {f['target']} → ({f['destination']}) · 无路 / no path × {f['searches']}"
    if f["rule"] == "stall":
        return f"{f['task']} · {f['reason']} · 峰值 / peak {f['peak_failures']} · 通知 / notices {f['notices']}"
    if f["rule"] == "safety_loop":
        return f"{f['reason']} · 接管后解除 / overrides cleared × {f['cycles']}"
    if f["rule"] == "delivery_mismatch":
        return f"目标 / expected {f['expected']} · 冰箱 / fridge {f['fridge']} · 堆叠 / stacks {f['stacks']}"
    return f["trigger"]["text"]


def marker_link(path, marker, root):
    # A rotating slot might already belong to another incident.
    locations = [path.parent, path.parent / "save",
                 path.parent / "state/DoNotStarveTogether/WickerTraining" / path.stem / "save"]
    for folder in locations:
        file = folder / marker["file"]
        if file.is_file():
            try:
                meta = capture(file)["meta"]
            except (ValueError, KeyError, TypeError, OSError):
                continue
            if meta.get("id") == marker["id"]:
                return link(file, root) + ("" if meta.get("complete") else " (部分 / partial)")
    return link(path, root, marker["line"])


def markdown(report, root, saved=True):
    s = report["summary"]
    c = s["counts"]
    rows = ["# 老奶奶行为复盘 / Wickerbottom behavior review", "",
            f"**{s['status']}** · 日志 / logs {s['files']} · 动作 / steps {c.get('steps', 0):,} · "
            f"待查 / findings {s['findings']}", "",
            f"持书人指令 / Guide · 报告完成 / reported complete {c.get('reported_complete', 0)} · "
            f"已取消 / cancelled {c.get('cancelled', 0)} · 失败尝试 / failed attempts {c.get('failed_attempts', 0)}", "",
            "未标记异常不代表任务通过。独立验收结果见下方。  ",
            "A quiet log does not prove success. Only explicit checks verify outcomes.", ""]
    for name in s["missing"]:
        rows.append(f"- 缺少验收记录 / Missing check · {CHECKS[name]}")
    for source in report["sources"]:
        path = Path(source["path"])
        case = source.get("fault")
        if case:
            elapsed = f" · {case['seconds']:.2f} s" if "seconds" in case else ""
            rows.append(f"- {case['batch']} / {case['replica']} · {case['mode']} · **{case['verdict']}**"
                        f"{elapsed} · {link(path, root, case.get('line'))}")
        for marker in source["markers"]:
            rows.append(f"  - {marker['reason']} · {marker['id']} · {marker_link(path, marker, root)}")
        for check in source["checks"]:
            if check["name"] != "bulbs":
                rows.append(f"- {CHECKS[check['name']]} · **verified** · {link(source['path'], root, check['line'])}")
        for d in source["deliveries"]:
            rows.append(f"- 荧光果 / Bulbs · **{d['verdict']}** · 冰箱 / fridge {d.get('fridge', '?')}/{d['expected']} "
                        f"· 随身 / carried {d.get('carried', '?')} · {link(source['path'], root, d.get('end_line', d['line']))}")
    for rule, (title, hint) in RULES.items():
        if not s["by_rule"].get(rule):
            continue
        rows.extend(["", f"## {title} · {s['by_rule'][rule]}", "", hint, ""])
        groups = defaultdict(list)
        for source in report["sources"]:
            for f in source["findings"]:
                if f["rule"] != rule:
                    continue
                event = f["trigger"]
                version = " · v" + ", ".join(source["versions"]) if source["versions"] else ""
                description = detail(f).replace("<", "&lt;").replace(">", "&gt;")
                groups[description].append(f"{link(source['path'], root, event['line'])} · {event['clock']}{version}")
        for description, examples in sorted(groups.items(), key=lambda row: -len(row[1])):
            count = f"× {len(examples)} · " if len(examples) > 1 else ""
            rows.append(f"- {count}{description} · {examples[0]}")
    rows.extend(["", "## 证据 / Evidence", ""])
    if saved:
        rows.extend(["[事件前后记录和状态采样 / Context and samples](behavior.json)", ""])
    if len(report["sources"]) > 20 and saved:
        rows.append("完整来源和每次触发位置保存在 JSON。上面每组列出首例。  ")
        rows.append("The JSON lists every source and trigger. Each group above links to its first example.")
        return "\n".join(rows) + "\n"
    for source in report["sources"]:
        path = Path(source["path"])
        line = f"- {link(path, root)} · 动作 / steps {source['counts'].get('steps', 0):,}"
        if source.get("coarse_clock"):
            line += " · 粗略时钟 / coarse clock"
        for filename in ("source.json", "result.json", path.stem + ".trace.jsonl"):
            if (path.parent / filename).is_file():
                line += " · " + link(path.parent / filename, root)
        rows.append(line)
    return "\n".join(rows) + "\n"


def save(report, root):
    root.mkdir(parents=True, exist_ok=True)
    for name, text in (("behavior.json", json.dumps(report, ensure_ascii=False, indent=2) + "\n"),
                       ("behavior.md", markdown(report, root))):
        with tempfile.NamedTemporaryFile("w", dir=root, encoding="utf-8", delete=False) as temp:
            temp.write(text)
        Path(temp.name).replace(root / name)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("paths", nargs="+", type=Path)
    parser.add_argument("--out", type=Path, help="write behavior.md and behavior.json")
    parser.add_argument("--check", action="store_true", help="exit nonzero on findings or insufficient data")
    parser.add_argument("--require", choices=CHECKS, default=[], action="append",
                        help="require this scenario's positive evidence in the input set (repeatable, implies --check)")
    args = parser.parse_args()
    try:
        files = inputs(args.paths)
        report = review(files, args.require)
        if args.out:
            if any((args.out / name).resolve() in files for name in ("behavior.md", "behavior.json")):
                parser.error("Output would overwrite an input")
            save(report, args.out)
            print(args.out / "behavior.md")
            print(json.dumps(report["summary"], ensure_ascii=False))
        else:
            print(markdown(report, Path.cwd(), saved=False), end="")
    except (ValueError, OSError) as exc:
        parser.error(str(exc))
    if args.check or args.require:
        return {"review": 1, "incomplete": 2, "no_flags": 0}[report["summary"]["status"]]
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
