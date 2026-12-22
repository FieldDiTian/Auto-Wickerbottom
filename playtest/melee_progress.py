"""Render the restricted-weapon record across all encounter and scene keys."""
from collections import Counter, defaultdict
import json
from pathlib import Path

from boss_cases import CASES, SCENES
from boss_packing import encounters
from boss_report import season_matrix, summarize
from boss_suite import incompatible
from melee_audit import audit

DOCS = Path(__file__).resolve().parents[1] / "docs"
ARCHIVE = DOCS / "reports/boss-melee-20261217"
MODES = DOCS / "reports/boss-queen-modes-20261217"
LIVE = DOCS / "reports/boss-live-20261217"
# Two early trials had sleeping projectiles. The winter trial deliberately
# removed the boomerang and stopped after testing ten shots.
MODE_CONTROLS = {"1865967507", "1954809125", "54712915"}
PRACTICE = {"toadstool", "toadstool_dark"}
SCENE_LABELS = dict(baseline="默认", winter="冬", spring="春", summer="夏", autumn="秋",
                    dusk="黄昏", night="夜", rocks="障碍", adds="增援", mixed="混合")


def records(root):
    for _, row, _ in evidence(root):
        yield row


def evidence(root):
    """Yield the archived directory, receipt and matching verified event stream."""
    seeds = set()
    for path in sorted(root.rglob("receipts.jsonl")):
        blocks = (path.parent / "trials.txt").read_text().split("## ")[1:]
        indexed = {block.splitlines()[0]: block for block in blocks}
        if len(blocks) != len(indexed):
            raise ValueError(f"duplicate blocks in {path}")
        for line in path.read_text().splitlines():
            row = json.loads(line)
            label = row["log"].split("#")[1]
            block = indexed.pop(label)
            if row.get("audit") == "error":
                continue
            seed = row["seed"]
            if (not seed or seed in seeds or f"using seed: {seed}" not in block
                    or row.get("changed_during_trial") is not False or not row.get("revision")
                    or "Source "+row["revision"] not in block):
                raise ValueError(f"invalid world provenance in {label}")
            seeds.add(seed)
            previous = root == ARCHIVE and path.parent in (root, root/"turns")
            if audit(row, block, previous=previous) != row.get("weapons"):
                raise ValueError(f"weapon tally mismatch in {label}")
            if next(summarize([row]))["outcomes"] != {row["audit"]:1}:
                raise ValueError(f"outcome mismatch in {label}")
            yield path.parent, row, block
        if indexed:
            raise ValueError(f"unmatched server events in {path}")


def current_records():
    """Reconcile the old and new captures without counting practice as a kill attempt."""
    seeds = set()
    for root in (ARCHIVE, MODES, LIVE):
        for row in records(root):
            seed = str(row["seed"])
            if seed in seeds:
                raise ValueError(f"duplicate trial seed {seed}")
            seeds.add(seed)
            if row["settings"].get("dawnCharge"):
                continue
            if root == ARCHIVE and row["settings"]["boss"] == "charlie_boss":
                continue
            if root == MODES and seed in MODE_CONTROLS:
                continue
            yield row


def render(rows, *, current=False):
    names = encounters((DOCS / "BOSS_COMBAT.md").read_text())
    nests = [r for r in rows if r["settings"].get("mooseNest")]
    crops = [r for r in rows if r["settings"].get("cropSpawn")]
    tributes = [r for r in rows if r["settings"].get("antTribute")]
    rows = [r for r in rows if not any(r["settings"].get(k) for k in ("mooseNest","cropSpawn","antTribute"))]
    counts = defaultdict(Counter)
    results = Counter()
    for row in rows:
        cfg = row["settings"]
        key, scene = cfg["boss"], cfg["scene"]
        if key not in CASES or scene not in SCENES or incompatible(key, scene) or key in PRACTICE:
            raise ValueError(f"unexpected encounter {key}/{scene}")
        counts[key,scene][row["audit"]] += 1
        results[row["audit"]] += 1
    wins = sum(c["win"]>0 for c in counts.values())
    same = {g["boss"] for g in season_matrix(rows) if not g["missing"] and g["distinct_tracked_worlds"]
            and all(c["outcomes"].get("win") for c in g["seasons"].values())}
    supported = sum(not incompatible(k,s) for k in CASES if k not in PRACTICE for s in SCENES)
    if current:
        yield "# 近战与指定远程武器的实战覆盖 / Solo trials under current weapon rules"
        yield ""
        yield ("合并[前期实战](../boss-melee-20261217/index.md)、[女王换形](../boss-queen-modes-20261217/index.md)和"
               "[后续场次](index.md)。旧版纯近战女王、两场回旋镖休眠故障和冬季限弹短测另列。"
               "同一场只统计一次。胜负按完整遭遇计算，单独打倒女王不算连胜。")
    else:
        yield "# 限制远程武器后的实战覆盖 / Restricted weapon trials"
    yield ""
    other = sorted((name, n) for name, n in results.items()
                   if name not in {"win", "dead", "withdrawn", "fled"})
    failures = "".join(f"、{n} 次未通过（`{name}`）" for name, n in other)
    yield (f"核对 {len(rows)} 个独立世界，其中 {results['win']} 胜、{results['dead']} 死、"
           f"{results['withdrawn']+results['fled']} 次退出{failures}。排除不适用场景和暂停的两种蟾蜍，"
           f"{supported} 种组合中有 {len(counts)} 种实际尝试，{wins} 种至少通过一次。")
    yield ""
    if results["unconfirmed_guard"]:
        yield ("增援场要求奶奶亲自击杀猎犬。巨鹿打死猎犬时，即使奶奶独立击杀巨鹿，也会记作 "
               "`unconfirmed_guard`。A boss kill without the required hound kill does not clear the scenario.")
        yield ""
    if tributes:
        cleared = sum(r["audit"] == "win" for r in tributes)
        yield (f"另有 {len(tributes)} 场[夏季交暖石专项](field.md)，其中 {cleared} 场通过。"
               "Generated Antlion trials are separate from direct combat starts.")
        yield ""
    if crops:
        cleared = sum(r["audit"] == "win" for r in crops)
        yield (f"另有 {len(crops)} 场[农田刷王专项](field.md)，其中 {cleared} 场通过。"
               "Farm spawns and fruit drops are tracked separately.")
        yield ""
    if nests:
        cleared = sum(r["audit"] == "win" for r in nests)
        yield (f"另有 {len(nests)} 场[麋鹿鹅带巢专项](field.md)，整巢通过 {cleared} 场。"
               "Nest trials are separate from the mother-only matrix.")
        yield ""
    combined = sum(bool(r["settings"].get("fieldSeason")) for r in rows)
    if combined:
        yield (f"含 {combined} 场指定季节的附加测试。它们只计入对应场景列，实际季节见[地表战斗记录](field.md)。"
               "Additional seasonal trials count once under their scenario, without inflating the four-season check.")
        yield ""
    yield ("格内为通过次数 / 尝试次数。· 未测，— 不适用，练为暂停击杀。★ 表示同一版本和配置在四季各通过过，"
           "仍需多次复验。连战必须完成全部阶段。不同版本的场次合并展示，不能推算胜率。")
    yield ""
    yield ("Cells show wins / attempts. A dot means untested, a dash means unsupported, and 练 marks practice only. "
           "A star marks at least one clear in each season on one build and kit. All stages are required. "
           "Setup errors are excluded. These development runs do not establish reliability.")
    yield ""
    chains = [r["result"] for r in rows if r["settings"].get("shadowChain")]
    handoffs = sum(x.get("queen_down")=="true" and x.get("successor")=="true" for x in chains)
    robots = sum(r["result"].get("war_kill")=="true" and r["result"].get("war_successor")=="true"
                 for r in rows if r["settings"]["boss"]=="wagboss_robot")
    yield (f"已打倒女王并进入憎恶阶段 {handoffs} 次，打倒机体并进入后裔阶段 {robots} 次。"
           f"这些转场单独统计。Phase transitions include {handoffs} Queen and {robots} robot kills.")
    yield ""
    yield "| 遭遇 | "+" | ".join(SCENE_LABELS[s] for s in SCENES)+" |"
    yield "|---|"+"---:|"*len(SCENES)
    for k,(name,_) in names.items():
        cells = []
        for s in SCENES:
            c = counts.get((k,s))
            cells.append("—" if incompatible(k,s) else "练" if k in PRACTICE else
                         f"{c['win']}/{sum(c.values())}" if c else "·")
        yield "| "+name+(" ★" if k in same else "")+" | "+" | ".join(cells)+" |"
    yield ""
    yield "[打法 / Tactics](../boss_progress_20261217.md) · [前置与物资 / Preparation](../boss_packing.md) · [战报 / Evidence](index.md)"


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--current", action="store_true", help="include stance changes and later field runs")
    args = parser.parse_args()
    rows = current_records() if args.current else records(ARCHIVE)
    print("\n".join(render(list(rows), current=args.current)))
