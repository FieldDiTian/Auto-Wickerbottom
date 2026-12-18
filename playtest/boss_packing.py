"""Render the combat manual's trigger and the suite's actual stock side by side."""
from collections import Counter
from pathlib import Path
import re

from boss_cases import CASES
from boss_suite import plan

DOCS = Path(__file__).resolve().parents[1] / "docs"


def encounters(manual):
    table = manual.split("## 3. ", 1)[1].split("## 4. ", 1)[0]
    result = {}
    for line in table.splitlines():
        if not line.startswith("| "):
            continue
        label, trigger, *_ = [part.strip() for part in line.split("|")[1:]]
        label = re.sub(r"\[([^]]+)\]\([^)]+\)", r"\1", label)
        for entry in re.split(r"[、→]", label):
            match = re.fullmatch(r"(.*?)\s*`(\w+)`", entry.strip())
            if match:
                name, key = match.groups()
                if key in result:
                    raise ValueError(f"Duplicate manual row for {key}")
                result[key] = (name, trigger.replace("](#", "](../BOSS_COMBAT.md#"))
    if set(result) != set(CASES):
        raise ValueError(f"Manual and fixture differ for {set(result) ^ set(CASES)}")
    return result


def packed(settings):
    items = Counter(settings["kit"] + settings["books"])
    if settings.get("pipeTeeth"):
        items["houndstooth"] += settings["pipeTeeth"]
    for attachment in ("bobber", "spinner"):
        if attachment in settings:
            items[settings[attachment]] += items["oceanfishingrod"]
    return items


def show(counts):
    return " · ".join(f"`{key}`" + (f" × {n}" if n != 1 else "") for key,n in counts.items() if n) or "—"


def render(rows):
    manual = encounters((DOCS / "BOSS_COMBAT.md").read_text())
    configs = {r["boss"]: r for r in rows if r["scene"] == "baseline"}
    if set(configs) != set(CASES):
        raise ValueError("Expected a baseline for every boss")
    yield "# 逐场备战清单 / Encounter packing lists"
    yield ""
    yield "左列来自[作战手册](../BOSS_COMBAT.md#3-全遭遇表--encounter-playbooks)。右侧逐项展开[批测脚本](../../playtest/boss_suite.py)的默认场配装，数字为件数，鱼漂和鱼饵已装在鱼竿上。A、B 等标记见[配装说明](../BOSS_COMBAT.md#2-打包与场地--packing-and-terrain)。"
    yield ""
    yield "**判断能否出发时先看触发条件。** `--bear-cakes` 与 `--field-light` 调整物资。标有“直接战斗”的入口由夹具布置目标。专项入口仍可能预置材料、场地和已完成的前置事件。背包是试验起点，不能据此认定最低数量、天然可达或已通过。织影者从空门开始，使用生绿蘑菇降理智，全程禁用护符。女王防近战时优先用阴郁回旋镖，嚎弹炮备用。连战预装 20 颗犬牙，至少留 10 颗给憎恶本体。憎恶单战预装 10 颗。两种蟾蜍仅练走位、砍树和近战。天体英雄的四季替代包见[专项说明](../BOSS_COMBAT.md#天体英雄--celestial-champion)。"
    yield ""
    yield "The first column gives the encounter trigger. Remaining columns show the baseline fixture, worn items, packed gear and food. A combat start supplies the opponent. A route can still supply the site or earlier progression. Against the Queen’s vine counter use the Gloomerang first, with the Howlitzer as backup. Switch to melee on reflection. The chain starts with 20 teeth and reserves at least 10 for the Abomination itself. The standalone Abomination trial starts with 10. [Current trials](boss-live-20261217/coverage.md) are separate from the older archive."
    yield ""
    yield "蚁狮表内为直接战斗。[夏季交石](../BOSS_COMBAT.md#蚁狮暖石专项--antlion-tribute)另戴 `deserthat`，带两块 `heatrock`，黄昏和夜间加 4 颗 `wormlight`。The summer tribute trial adds goggles, two cold stones and four Glow Berries for dusk or night."
    yield ""
    yield "[盒中泰拉跨夜讨伐](../BOSS_COMBAT.md#盒中泰拉指令--terrarium-orders)一单可多次启动原盒。冬季加 6 份干火荨麻叶，夏季加 6 份冰香蕉冻唇蜜。Single-order hunts add six dried fire nettles in winter or six frozen banana daiquiris in summer."
    yield ""
    yield "| 目标与前置 / Encounter | 测试起点 / Start | 穿戴 / Worn | 装备、材料与书 / Gear | 食物 / Food |"
    yield "|---|---|---|---|---|"
    for key, (name, trigger) in manual.items():
        row = configs[key]
        cfg = row["settings"]
        flags = " ".join(row["flags"])
        start = "直接战斗 / Combat" if row["scope"] == "combat" else "专项路线 / Route"
        if flags:
            start += f"<br>`{flags}`"
        start += f"<br>{cfg['season']} · {cfg['phase']}"
        worn = show(Counter(cfg.get("worn", [])))
        yield f"| **{name}** `{key}`<br>{trigger} | {start} | {worn} | {show(packed(cfg))} | {show(cfg['food'])} |"


if __name__ == "__main__":
    print("\n".join(render(plan(CASES, ["baseline"], 1))))
