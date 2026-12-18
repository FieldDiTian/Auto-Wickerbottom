"""Audit historical encounter coverage. Print Markdown without changing receipts."""
from collections import Counter
import json
from pathlib import Path
import re

from boss_cases import CASES, SCENES
from boss_report import season_matrix
from boss_suite import incompatible
from champion_world import parse_receipt

ARCHIVE = Path(__file__).resolve().parents[1] / "docs/reports/boss-20261217"
SEASONS = ("autumn", "winter", "spring", "summer")


def coverage(root):
    blocks = {b.splitlines()[0]: b for b in (root / "trials.txt").read_text().split("## ")[1:]}
    results, attempts = {}, {}
    seen = set()
    for key, n, total, text in re.findall(r"^\| `(\w+)` \| (\d+) \| (\d+) \| (.*)$",
                                         (root / "index.md").read_text(), re.M):
        refs = re.findall(r"\*\*win\*\* `(\w+)`", text)
        if len(set(refs)) != int(total):
            raise ValueError(f"win count mismatch for {key}")
        trial_ids = re.findall(r"`(\w+)`", text)
        if len(trial_ids) != int(n) or len(set(trial_ids) - seen) != int(n):
            raise ValueError(f"duplicate or missing trial for {key}")
        seen.update(trial_ids)
        attempts[key] = Counter()
        for ref in trial_ids:
            block = blocks[ref]
            lines = [s for s in block.splitlines() if s.startswith("[Champion] TRIAL")]
            result = parse_receipt(lines[0]) if len(lines) == 1 else {}
            config = re.search(r'CHAMPION_CONFIG=\{boss="(\w+)",scene="(\w+)"', block)
            scene = result.get("scene") or (config[2] if config else "unknown")
            if (config and (config[1] != key or config[2] != scene)) or result.get("boss", key) != key:
                raise ValueError(f"trial and launch disagree for {ref}")
            attempts[key][scene] += 1
        scenes = Counter()
        for ref in refs:
            line, = [s for s in blocks[ref].splitlines() if s.startswith("[Champion] TRIAL")]
            result = parse_receipt(line)
            if "boss" not in result:
                legacy = re.search(r'CHAMPION_CONFIG=\{boss="(\w+)"', blocks[ref])
                result["boss"] = legacy[1] if legacy else None
            if result["boss"] != key or result["outcome"] != "win":
                raise ValueError(f"wrong trial for {ref}")
            scenes[result.get("scene", "unknown")] += 1
        results[key] = (int(n), scenes)
    if seen != set(blocks):
        raise ValueError("unindexed trials")
    if set(results) != set(CASES):
        raise ValueError("incomplete encounter list")
    rows = [json.loads(line) for path in sorted(root.glob("*.jsonl")) for line in path.read_text().splitlines() if line.strip()]
    groups = {}
    for group in season_matrix(rows):
        if group["missing"] or not group["distinct_tracked_worlds"]:
            continue
        cells = list(group["seasons"].values())
        if all(c["outcomes"].get("win") for c in cells):
            groups.setdefault(group["boss"], []).append(group["settings_id"])
    return results, groups, attempts


def report(root=ARCHIVE):
    results, groups, attempts = coverage(root)
    attempted = sum(n for n, _ in results.values())
    wins = sum(sum(c.values()) for _, c in results.values())
    print("# 战斗覆盖 / Encounter coverage\n")
    print(f"共 {attempted} 场开发试验，{wins} 场达到各自终点。{len(groups)} 个入口有同一配置的四季通过记录。")
    support = {key: [scene for scene in SCENES if not incompatible(key, scene)] for key in CASES}
    total = sum(map(len, support.values()))
    reached = sum(bool(results[key][1][scene]) for key in support for scene in support[key])
    print(f"按当前脚本可运行的 {total} 个入口与场景组合统计，{reached} 个有至少一次历史通过，"
          f"{total-reached} 个尚无通过记录。只核对场景名，早期直接生成 Boss 的结果也计入。")
    print("按[逐场记录](index.md)的场景名列出通过次数。横线表示没有该场景的通过记录，可能未跑，也可能失败。默认场和混合场不拆进四季。旧回执缺场景的计入未标。")
    print("最后一栏只查带完整参数的 JSONL，要求游戏和源码版本、物资、速度及非季节参数一致，每季至少过一次，种子不重复，无重放或运行中源码变更。可能同时有失败。场地和前置按各次回执解释。\n")
    print("Cells count development successes per named scenario. The last column lists matching four-season configuration IDs. These counts include different stages of development and cannot establish reliability.\n")
    print("| 入口 | 总场次 | 达标 | 默认 | 秋 | 冬 | 春 | 夏 | 昏 | 夜 | 石 | 增援 | 混合 | 未标 | 同配置四季 |")
    print("|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|")
    for key, (n, counts) in results.items():
        if set(counts) - SCENES.keys() - {"unknown"}:
            raise ValueError(f"unknown scenarios for {key}: {counts}")
        cells = [counts[k] or "–" for k in ("baseline", *SEASONS, "dusk", "night", "rocks", "adds", "mixed", "unknown")]
        ids = " ".join(f"`{i}`" for i in groups.get(key, [])) or "–"
        print("| " + " | ".join(map(str, [f"`{key}`", n, sum(counts.values()), *cells, ids])) + " |")
    print("\n## 缺少通过记录的场景 / Gaps by encounter\n")
    tried = sum(bool(attempts[k][scene]) and not results[k][1][scene] for k in support for scene in support[k])
    unknown = sum(c["unknown"] for c in attempts.values())
    print(f"尚未通过的 {total-reached} 个组合中，{tried} 个有尝试记录，{total-reached-tried} 个找不到具名尝试。"
          f"场景优先读结算行，缺失时查启动配置。{unknown} 场无法确定场景，不推测为默认。括号内是尝试次数，含中断、环境不符和重放。")
    print("An attempt can end before combat. No record means no named run in this archive. A clear does not prove the natural trigger or reliability.\n")
    print("| 入口 / Encounter | 已试未过 / Attempted | 无具名记录 / Unrecorded | 不适用 / Skipped |")
    print("|---|---|---|---|")
    for key in results:
        missing = [s for s in support[key] if not results[key][1][s]]
        failed = ", ".join(f"{s} ({attempts[key][s]})" for s in missing if attempts[key][s])
        absent = ", ".join(s for s in missing if not attempts[key][s])
        skipped = ", ".join(s for s in SCENES if s not in support[key])
        if missing or skipped:
            print(f"| `{key}` | {failed or '–'} | {absent or '–'} | {skipped or '–'} |")
    print("\n[中文作战手册与前置](../../BOSS_COMBAT.md) · [战报](../boss_trials.md) · [原始记录](trials.txt)")
    print("\n复核配置编号用 `python3 playtest/boss_report.py --seasons docs/reports/boss-20261217/*.jsonl`。")


if __name__ == "__main__":
    report()
