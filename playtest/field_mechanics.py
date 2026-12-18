"""Rebuild the seasonal field report from the same verified streams as coverage."""
from collections import Counter
from melee_progress import LIVE, SCENE_LABELS, evidence
from melee_audit import events, spin_counts

NAMES = {
    "eyeofterror": "恐怖之眼 / Eye of Terror",
    "twins": "双子魔眼 / Twins of Terror",
    "antlion": "蚁狮 / Antlion",
    "lordfruitfly": "果蝇王 / Lord of the Fruit Flies",
    "warg": "普通座狼 / Warg hunt",
    "spiderqueen": "蜘蛛女王 / Spider Queen",
    "bearger": "熊獾 / Bearger",
    "moose": "麋鹿鹅 / Moose/Goose",
}
TIPS = {
    "eyeofterror": "附魔书召唤普通眼。命中只计奶奶打在本体上的扣血事件。保暖按干火荨麻叶效果生效次数统计，回场需原盒子召回原实体。",
    "twins": "首次交易和夜间启动分开核对。命中合计两只眼，余血为本场结束时各自读数。单次召唤由夹具隔天补单，跨夜讨伐只下单一次。",
    "antlion": "四季常规场直接开战。夏季专项在原版出生点标记讨伐，记录交石后剩余暖石、冻结及解冻后锁敌。破折号表示未记录。",
    "lordfruitfly": "常规场直接放置满血目标。农田专项推进初始计时和生长阶段，记录原版刷王时的成熟株数、掉果和重置秒数。破折号表示未测试。",
    "warg": "只计嚎叫后实际加入座狼队伍的猎犬，另加的野狗单独验收。饺子按吃下的份数记录。",
    "spiderqueen": "按普通、战士、护士的顺序列出实际观察到的产蛛数。亲杀只计匹配出生编号的蜘蛛，补刀只计产蛛动作期间对女王造成的伤害。",
    "bearger": "蛋糕数取自吃下后确认免疫的事件。哈欠一栏是免疫生效次数与实际波及次数。没有被哈欠波及的场次不能验证免疫。",
    "moose": "原版第 15 帧执行缴械。记录对准奶奶的鸣叫中，第 14 帧已经空手的次数和实际掉落次数。没有鸣叫的场次不能验证缴械。",
}
HEADERS = {
    "eyeofterror": "启动 | 保暖 | 回场",
    "twins": "启动 | 一号余血 / 二号余血 | 回场",
    "antlion": "余石 | 冻结 | 解冻后锁敌秒数",
    "lordfruitfly": "成熟株数 | 掉果 | 重置剩余秒数",
    "warg": "召来猎犬 | 亲杀猎犬 | 饺子",
    "spiderqueen": "产蛛 普/战/护 | 亲杀 | 补刀",
    "bearger": "蛋糕 | 免疫/哈欠 | 被催眠",
    "moose": "鸣叫 | 14 帧空手 | 掉落",
}


def night_hits(block):
    """Count personal damage events per appearance, including empty nights."""
    nights = []
    active = False
    for line in events(block):
        e = line.split()[1:]
        if e[0]=="TERRARIUM":
            active = e[2] in ("summoned","twins","returned")
            if active:
                nights.append(0)
        elif active and e[:2]==["BOX","hit"] and e[3]=="wickerbottom":
            nights[-1] += 1
    return nights


def hunt_supplies(block):
    """Count only acknowledged uses. A new activation starts a new interval."""
    counts = []
    for line in block.splitlines():
        if line.startswith("[Champion] BOX on "):
            counts.append(Counter())
        elif counts and line.startswith("[Wickerbot] TASK ") and " cause=native action completed " in line:
            fields = dict(x.split("=",1) for x in line.split() if "=" in x)
            counts[-1][fields.get("action"), fields.get("target")] += 1
    keys = [("DUEL_CALM","panflute"),("DUEL_REGEN","jellybean"),("DUEL_HEAL","dragonpie"),
            ("DUEL_REPAIR","lunarplanthat"),("BOSS_ARMOR","armorruins"),("DUEL_TEMP","firenettles_dried"),
            ("DUEL_TEMP","frozenbananadaiquiri")]
    return [tuple(interval[k] for k in keys) for interval in counts]


def twin_flutes(block):
    """Pair opening decisions with the subsequent native result, if present."""
    counts = Counter()
    opening = False
    for line in block.splitlines():
        if line.startswith("[Wickerbot] TWIN opening "):
            counts["openings"] += 1
            opening = True
        elif (line.startswith("[Wickerbot] TASK ") and " action=DUEL_CALM " in line
              and "target=panflute" in line.split()):
            if " cause=native action completed " in line:
                outcome = "played"
            elif " failed cause=" in line:
                outcome = "failed"
            else:
                continue
            counts[outcome] += 1
            if opening:
                counts["opening_"+outcome] += 1
                opening = False
    return counts


def twin_exits(block):
    """Per withdrawal, include unfinished dashes and stop at the next activation."""
    exits, active = [], set()
    current = None
    for line in block.splitlines():
        if line.startswith("[Champion] BOX on "):
            current = None
            active.clear()
        elif line.startswith("[Wickerbot] COMMIT end twinofterror") and "reason=withdraw: departure" in line:
            current = Counter(dashes=len(active))
            exits.append(current)
        elif line.startswith("[Champion] EYE "):
            guid, state = line.split()[2:4]
            active.discard(guid)
            if state in ("charge_loop", "mouthcharge_loop"):
                active.add(guid)
                if current is not None:
                    current["dashes"] += 1
        elif current is not None:
            if line.startswith("[Wickerbot] TWIN exit "):
                current["steps"] += 1
            elif line.startswith("[Champion] HIT "):
                target, state = line.split()[3:5]
                if target in ("twinofterror1", "twinofterror2") and state in ("charge_loop","mouthcharge_loop"):
                    current["hits"] += 1
    return exits


def twin_charges(block):
    """Count dash entries and simultaneous dash intervals in server event order.

    State changes and impacts can share the same printed timestamp. Never
    infer a dodge from the selected action or the predicted clearance.
    """
    modes = {"charge_loop":"normal","mouthcharge_loop":"mouth"}
    members, active, counts = {}, {}, Counter()
    overlap = None
    for line in events(block):
        f = line.split()
        if f[1:3]==["BOX","target"]:
            members[f[3]]=f[4]
        elif f[1]=="EYE":
            target = members.get(f[2])
            if target not in ("twinofterror1","twinofterror2"):
                raise ValueError("unknown Twin in charge trace")
            t = float(f[4])
            if overlap is not None:
                if t>overlap or overlap_hit:
                    counts["both"] += 1
                    counts["both_impacted"] += int(overlap_hit)
                overlap=None
            active.pop(target,None)
            if f[3] in modes:
                active[target]=f[3]
                counts[modes[f[3]]] += 1
            if len(active)==2:
                overlap,overlap_hit=t,False
        elif f[1]=="HIT" and f[3] in ("twinofterror1","twinofterror2") and f[4] in modes:
            if active.get(f[3])!=f[4]:
                raise ValueError("charge hit outside recorded state")
            counts[modes[f[4]]+"_hits"] += 1
            if overlap is not None:
                counts["both_hits"] += 1
                overlap_hit=True
    # A fight can end mid-burst. Keep an observed overlap even if a later
    # state change was never recorded.
    if overlap is not None:
        counts["both"] += 1
        counts["both_impacted"] += int(overlap_hit)
    return counts


def mechanics(row, block):
    kind = row["settings"]["boss"]
    result = row["result"]
    stream = [line.split()[1:] for line in events(block)]
    if kind in ("eyeofterror","twins"):
        on = sum(e[:2]==["BOX","on"] for e in stream)
        returned = sum(len(e)>2 and e[0]=="TERRARIUM" and e[2]=="returned" for e in stream)
        warm = sum(e[0]=="WARMING" and e[2]=="true" for e in stream)
        remaining = f'{result["twin1_hp"]} / {result["twin2_hp"]}'
        return on, warm if kind=="eyeofterror" else remaining, returned
    if kind == "antlion":
        sand = {e[1]:e[-1] for e in stream if e[0]=="SAND"}
        return tuple(sand.get(k,"—") for k in ("give","angry","target"))
    if kind == "lordfruitfly":
        if not row["settings"].get("cropSpawn"):
            return "—", "—", "—"
        crop = [e for e in stream if e[0] == "CROP"]
        timer = next((e[2] for e in crop if e[1] == "reset"), "—")
        return sum(e[1] == "plant" for e in crop), result.get("crop_fruit", "—"), timer
    if kind == "bearger":
        cakes = sum(e[:2] == ["BEAR", "protected"] for e in stream)
        yawns = [e for e in stream if e[:2] == ["BEAR", "yawn"]]
        protected = sum(e[-1] == "true" for e in yawns)
        asleep = any(e[:2] == ["BEAR", "asleep"] for e in stream)
        if (result.get("bear_cakes") != str(cakes) or result.get("bear_yawns") != str(len(yawns))
                or result.get("bear_sleep") != str(asleep).lower()
                or result.get("bear_missed") != str(protected != len(yawns)).lower()
                or cakes > row["settings"]["food"].get("shroomcake", 0)):
            raise ValueError("inconsistent Bearger event counts")
        return cakes, f"{protected}/{len(yawns)}", int(asleep)
    if kind == "moose":
        calls = empty = drops = 0
        pending = False
        for event in stream:
            if event[0] != "HONK":
                continue
            if event[1] == "drop":
                drops += 1
            elif float(event[1]) == 0:
                pending = event[3] == "true"
                calls += int(pending)
            elif float(event[1]) == 14 and pending:
                empty += int(event[2:4] == ["empty", "true"])
                pending = False
        return calls, empty, drops
    if kind in ("spiderqueen", "warg"):
        children, dead = {}, set()
        hits = killed = 0
        for event in stream:
            if event[0] != "BROOD":
                continue
            tag, key = event[1:3]
            if tag == "strike" and key in {"poop_pre","poop_loop","poop_pst"}:
                hits += 1
            elif tag == "spawn" and key not in children:
                children[key] = event[3]
            elif tag == "death" and key in children and key not in dead:
                dead.add(key)
                killed += int(event[3] == "true")
            else:
                raise ValueError("unmatched offspring event")
        counts = Counter(children.values())
        if kind == "warg":
            if hits or set(counts).difference(("hound", "firehound", "icehound")):
                raise ValueError("unexpected Warg follower")
            return len(children), killed, int(result["food_used"])
        types = ("spider", "spider_warrior", "spider_healer")
        if set(counts).difference(types) or hits > int(result["surface_hits"]):
            raise ValueError("unexpected brood or strike count")
        return "/".join(str(counts[t]) for t in types), killed, hits
    raise ValueError(kind)


def render(root=LIVE):
    groups = {k: [] for k in NAMES}
    nests, spin_runs, hunts, charges = [], [], [], []
    for folder, row, block in evidence(root):
        if row["settings"].get("huntBox"):
            hunts.append((folder,row,hunt_supplies(block),night_hits(block)))
            if row["settings"]["boss"]=="twins" and row["settings"].get("trace"):
                charges.append((folder,row,twin_charges(block),twin_flutes(block),twin_exits(block)))
        if row["settings"].get("mooseNest"):
            stream = [line.split()[2:] for line in events(block) if line.startswith("[Champion] NEST ")]
            spins = sum(e[0]=="spin_pre" for e in stream)
            hits = [e for e in stream if e[0]=="damage" and e[2]=="true"]
            dizzy = sum(e[4].startswith("spin_pst") for e in hits)
            rods = sum(e[0]=="lightning" for e in stream) if row["settings"].get("nestRod") else "—"
            nests.append((folder,row,spins,len(hits),dizzy,rods))
            if row["settings"].get("spinProof"):
                totals=spin_counts([line.split() for line in events(block)],row["result"])
                spin_runs.append((folder,row,totals))
        key = row["settings"]["boss"]
        if key in groups and not row["settings"].get("mooseNest"):
            hits=row["result"].get("surface_hits","—")
            if row["settings"].get("guideBox") and "box_solo" in row["result"]:
                nights = night_hits(block)
                hits = sum(nights)
                if len(nights)>1:
                    hits = f'{hits} ({" + ".join(map(str,nights))})'
            groups[key].append((folder, row, mechanics(row, block), hits))
    yield "# 地表战斗动作核对 / Surface combat evidence"
    yield ""
    yield "[打法和复盘](index.md) · [总覆盖](coverage.md) · [出发物资](../boss_packing.md)"
    yield ""
    yield ("按独立世界列出八个遭遇的归档记录。麋鹿鹅带巢专项另列。命中只算奶奶对目标本体的伤害，失血为累计值。"
           "盒中泰拉跨夜场括号内按夜列命中。每个种子链接到同批原始事件。击杀、增援和专项动作分别核对。")
    yield ""
    yield ("Each seed links to its batch log. Hits count Wickerbottom’s damage events against the boss. "
           "The last columns track Terrarium summons and returns, Antlion tribute, farm spawns and loot, hounds and food, spider offspring and counterattacks, Shroomcake protection, "
           "or empty hands before disarm and actual drops. One clear does not establish reliability.")
    for key, group in groups.items():
        yield ""
        yield "## " + NAMES[key]
        yield ""
        yield TIPS[key]
        yield ""
        yield "| 场景 | 实测季节 | 种子 | 结果 | 秒 | 命中 | 失血 | " + HEADERS[key] + " |"
        yield "|---|---|---|---|---:|---:|---:|---:|---:|---:|"
        for folder, row, detail, hits in group:
            x = row["result"]
            link = f'[{row["seed"]}]({folder.relative_to(root)}/trials.txt)'
            fields = [SCENE_LABELS[x["scene"]], SCENE_LABELS[x["season"]], link,
                      row["audit"], x["time"], hits, x["hp_lost"], *detail]
            yield "| " + " | ".join(map(str, fields)) + " |"


    if hunts:
        yield ""
        yield "## 跨夜讨伐 / Single-order hunts"
        yield ""
        yield "一条附魔书指令。每次开盒至下次开盒或结束为一段，含等待期。只列日志中确认完成的动作。换甲列是装备动作次数。未召回和回场零命中分开记录。"
        yield ""
        yield "One order per encounter. Each row includes confirmed actions from one activation until the next or the end of the trial."
        yield ""
        yield "| 目标 | 种子 | 开盒序号 | 命中 | 排箫 | 糖豆 | 战斗吃派 | 修头盔 | 换铥甲 | 干火荨麻叶 | 冰香蕉冻唇蜜 |"
        yield "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|"
        for folder,row,uses,hits in hunts:
            link = f'[{row["seed"]}]({folder.relative_to(root)}/trials.txt)'
            for i,values in enumerate(uses):
                cols = [NAMES[row["settings"]["boss"]].split(" / ")[0],link,i+1,
                        hits[i] if i<len(hits) else "未到场",*values]
                yield "| " + " | ".join(map(str,cols)) + " |"
    if charges:
        yield ""
        yield "## 双子冲锋 / Twin charges"
        yield ""
        yield "普通和变形列为奶奶受击事件数 / 冲锋段数。重叠列为有受击的时间段 / 两只眼同时冲锋的时间段。两只眼同时撞中只占一个重叠段。距离很远的冲锋也会计入，不能据此计算闪避成功率。"
        yield ""
        yield "Overlaps count only concurrent dash states. Impacts come from server hit events, including hits on the same frame as a state change."
        yield ""
        yield "排箫列为原版动作完成和失败次数。撤开后补吹只计带有走位标记的子集，破折号表示未记录该标记。未确认的动作不算完成。"
        yield ""
        yield "| 种子 | 普通 | 变形 | 重叠 | 重叠期间受击次数 | 排箫完成 / 失败 | 撤开后补吹完成 / 尝试 |"
        yield "|---|---:|---:|---:|---:|---:|---:|"
        for folder,row,c,f,_ in charges:
            link = f'[{row["seed"]}]({folder.relative_to(root)}/trials.txt)'
            retry = f'{f["opening_played"]}/{f["openings"]}' if f["openings"] else "—"
            yield (f'| {link} | {c["normal_hits"]}/{c["normal"]} | {c["mouth_hits"]}/{c["mouth"]} '
                   f'| {c["both_impacted"]}/{c["both"]} | {c["both_hits"]} '
                   f'| {f["played"]} / {f["failed"]} | {retry} |')
        yield ""
        yield "### 天亮撤离 / Withdrawal at dawn"
        yield ""
        yield "从停止接战到下一次开盒或试验结束，计入停止时尚未冲完的段。撤离侧移是提交的动作次数，同一段可能多次调整。只列至少有一段冲锋的撤离。"
        yield ""
        yield "| 种子 | 第几次离场 | 冲锋段 | 撤离侧移 | 冲锋受击 |"
        yield "|---|---:|---:|---:|---:|"
        for folder,row,_,_,exits in charges:
            link = f'[{row["seed"]}]({folder.relative_to(root)}/trials.txt)'
            for i,e in enumerate(exits,1):
                if e["dashes"]:
                    yield f'| {link} | {i} | {e["dashes"]} | {e["steps"]} | {e["hits"]} |'
    if nests:
        yield ""
        yield "## 麋鹿鹅带巢专项 / Moose/Goose and five Mosslings"
        yield ""
        yield ("母鹅击杀后继续观察。呼叫是预置次数，旋风按起手计，眩晕补刀只计停转期间的命中。"
               "Only a verified guardian death followed by five solo kills clears the nest.")
        yield ""
        yield "| 场景 | 种子 | 结果 | 预置呼叫 | 确认守护 | 旋风 | 对雏鹅命中 | 其中停转 | 亲杀雏鹅 | 接雷 | 累计失血 |"
        yield "|---|---|---|---:|---|---:|---:|---:|---:|---:|---:|"
        for folder, row, spins, hits, dizzy, rods in nests:
            x = row["result"]
            link = f'[{row["seed"]}]({folder.relative_to(root)}/trials.txt)'
            fields = [SCENE_LABELS[x["scene"]],link,row["audit"],row["settings"].get("nestCalls",0),
                      x["nest_bound"],spins,hits,dizzy,x["nest_kills"],rods,x["hp_lost"]]
            yield "| " + " | ".join(map(str, fields)) + " |"


    if spin_runs:
        yield ""
        yield "### 旋风判定 / Spin contacts"
        yield ""
        yield ("只计原版旋风循环中对奶奶的命中与落空事件。一次旋风可判定多次，落空可能只是距离太远。"
               "按判定时雏鹅距避雷针 37 单位以内计数，给落雷偏移预留 3 单位。该列不代表实际接雷次数。")
        yield ""
        yield ("Each spin can make several attack attempts. A miss alone cannot establish a successful sidestep. "
               "The last column counts checks within 37 units of the rod.")
        yield ""
        yield "| 场景 | 种子 | 落空 | 命中奶奶 | 近避雷针 / 总判定 |"
        yield "|---|---|---:|---:|---:|"
        for folder,row,totals in spin_runs:
            link = f'[{row["seed"]}]({folder.relative_to(root)}/trials.txt)'
            total = totals["miss"] + totals["hit"]
            yield f'| {SCENE_LABELS[row["result"]["scene"]]} | {link} | {totals["miss"]} | {totals["hit"]} | {totals["near"]}/{total} |'


if __name__ == "__main__":
    print("\n".join(render()))
