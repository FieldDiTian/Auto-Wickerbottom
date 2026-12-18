# 测试 / Tests

[文档目录 / Docs](../docs/README.md) · [黑匣子 / Recorder](#decision-trace) · [故障注入 / Faults](#faults) · [复盘 / Review](#review) · [单测 / Unit](#unit) · [架构 / Architecture](#architecture) · [场景 / Scenarios](#scenarios) · [生存 / Trials](#trials)

所有命令都在仓库根目录运行。Run every command from the repository root.

## 单人 Boss 战 / Solo boss trials

[手册与各场地参数](../docs/BOSS_COMBAT.md) · [实战与复盘](../docs/reports/boss_trials.md) · [当前覆盖](../docs/reports/boss-live-20261217/coverage.md) · [历史场次](../docs/reports/boss-20261217/index.md)

远程只给两个目标。藏影女王藤蔓反击时优先阴郁回旋镖，嚎弹炮备用，反射时用亮茄剑，切换中停手。暗影憎恶本体只用嚎弹炮作远程。禁用吹箭、火药、火腺和亮茄炸弹。两种蟾蜍只练砍树、躲避和近战。见[女王换形实测](../docs/reports/boss-queen-modes-20261217/index.md)。

Use the Gloomerang or the Howlitzer during the Queen’s vine counter. Switch to melee for reflection. Save at least ten teeth for the Abomination in the chain trial.

先用 `python3 playtest/champion_world.py --verify` 检查本机图鉴与场景表。加 `--dry-run` 只打印开场配置。真实试验要选对应场地，明确验收终点。大霜鲨用 `--boss sharkboi --ice-hole` 从原生冰洞钓鱼到认输，加 `--ice-trade` 验证换靴和拾取。四塔取钥石用 `--boss towers --vault-trial --vault-key`。实验场用 `--boss wagboss_robot --wag-arena`，加 `--wag-build` 从交付捕获机开始，加 `--wag-chain` 才会继续验后裔和首次结局。

Use the [encounter guide](../docs/BOSS_COMBAT.md) to choose a native arena. The catalog includes combat proxies. For Frostjaw, use `--ice-hole` for fishing and surrender, with `--ice-trade` for Bootleg recovery. A dry run lists configurations. The robot checkpoint ends at the native Scion transition. Only the chain mode requires both fights and the unlock.

[按入口批测](../docs/BOSS_COMBAT.md#分场景批测--encounter-suite)用 `python3 playtest/boss_suite.py --dry-run --scene autumn winter spring summer`。改成 `--results` 加新文件路径才会实跑，默认原速。脚本为每个入口选择已有配装、触发方式和场地，显示跳过原因，遇到失败或版本变化就停。只测部分入口可加 `--boss crabking malbatross`。

Use `boss_suite.py` to inspect or run per-encounter trials with their saved loadouts and dedicated arenas. It prints exclusions explicitly. The general catalog also includes diagnostic combat proxies.

[逐场备战清单](../docs/reports/boss_packing.md)由手册的前置和默认批测配置生成。运行 `python3 playtest/boss_packing.py` 可预览最新清单，不启动游戏。要更新清单，将其标准输出保存到 `docs/reports/boss_packing.md`。第 70 场起 `MOON slots` 记录三阶死亡后每次物品栏占用变化，字段为经过秒数、占用格数、总格数和光标是否持物。

Run `python3 playtest/boss_packing.py` to render all baseline loadouts without launching the game. From trial 70, `MOON slots` records used slots, capacity and cursor occupancy after the third death.

变异巨兽从 `mutantProof` 起核对满血、每次减血和死亡实体。用 `python3 playtest/boss_suite.py --dry-run --boss mutatedbearger mutateddeerclops mutatedwarg --scene winter summer night` 核对直接战斗的设置。晶体独眼巨鹿的点火、熄灭与干火荨麻叶保温分开查看。回放检查见 `test_boss_suite.py`，旧场次不补写来源。The mutant fixtures start with the boss present and verify damage ownership. They do not test possession or travel.

附身座狼用 `python3 playtest/boss_suite.py --boss mutatedwarg --scene adds mixed --timescale 1 --results /tmp/varg-fresh.jsonl`。每场独立开局，首个未通过场次后停止。套件用 `--varg-blink --varg-warmth`，带橙色法杖和 4 份干火荨麻叶。`PACK` 记录猎犬实体、换目标、睡醒和伤害，`MUTANT` 记录座狼伤害，`GUARD` 核对额外猎犬。用 `python3 -m unittest discover -s playtest -p test_varg_trace.py` 复查已归档的命中、反咬与催眠。The Varg suite starts with a full-health mutant. A bite from a summoned hound invalidates solo credit. Scenes with an extra guard also require Wickerbottom to kill that specific hound.


实验场用 `python3 playtest/boss_suite.py --dry-run --boss wagboss_robot --scene winter dusk night adds mixed` 核对物资。混合场在后裔阶段放犬。前期实验场旧武器参数只用于阅读历史记录，当前入口见[手册](../docs/BOSS_COMBAT.md)。Use the suite to inspect the current arena loadout before running a chain.

[地表专项](../docs/reports/boss-live-20261217/field.md)分别核对原版孵化后的整巢和原版农场管理器触发的果蝇王。两种场次单列。These trials accelerate hatching or crop maturity and keep separate records.

```sh
python3 playtest/champion_world.py --boss moose --moose-nest --field-light --recorded-kit --scene mixed --limit 480 --trace --timescale 10 --results /tmp/brood.jsonl
python3 playtest/champion_world.py --boss lordfruitfly --crop-spawn --field-light --recorded-kit --scene mixed --limit 350 --trace --timescale 10 --results /tmp/crops.jsonl
python3 playtest/champion_world.py --boss antlion --antlion-tribute --scene summer dusk night rocks adds --limit 850 --trace --timescale 10 --results /tmp/antlion.jsonl
```

[夏季蚁狮](../docs/BOSS_COMBAT.md#蚁狮暖石专项--antlion-tribute)的 `--antlion-tribute` 自动启用地表配装，限定夏季干燥场景。查看 `SAND` 的出生点、交石、冻结、锁敌与击杀事件，`SIGHT` 核对夜间照明和移速，`COOLING` 核对冷饮。The standard suite starts combat directly. The tribute fixture marks a generated summer trader and checks the actual gift and kill.

[盒中泰拉](../docs/BOSS_COMBAT.md#盒中泰拉指令--terrarium-orders)批测用 `--hunt-box`，夹具只下单一次，后续只观察。每次回场检查同一订单、盒子、目标和实际伤害。双子另用 `--shore --night-segs 12`。指定 `--return-night` 时首夜击杀不算通过。`--guide-box` 保留旧对照，由夹具隔天再下召唤指令。只传 `--terrarium` 是由夹具直接启动。Use `--hunt-box` to test one Guide order across nights. The fixture supplies equipment and the box, then observes activation, real combat and returns.

地表直接战斗可用 `python3 playtest/boss_suite.py --dry-run --boss bearger moose deerclops spiderqueen --scene winter spring night adds mixed`。熊獾加蘑菇蛋糕，巨鹿加 4 份干火荨麻叶（`--deer-warmth`），四个入口用矿工帽。增援与组合场要求普通猎犬也由奶奶亲自收尾。麋鹿鹅非春季会离场。批测跳过三种反季开局，但保留原始启动器做反例。见[地表记录](../docs/reports/boss_trials.md#地表六场与突发增援--six-surface-encounters)。

织影者用 `--boss fuelweaver --atrium-ritual --scene winter --limit 1600 --insert 60 --trace`。要求原版门、原版骨架、无护符单杀、三件掉落逐件归属。夹具给材料和到场位置。旧 `--atrium --recorded-kit` 只保留作对照。详见[中庭实测](../docs/reports/boss_trials.md#织影者自主召唤与回收--fuelweaver-ritual-and-recovery)。

天体英雄用 `--boss champion --moon-device --recorded-kit` 从第二轮工地开始。夹具只提供未完成的工地、材料和指定物资。奶奶自行施工、三阶段作战、等待原版剧情、挖残骸并拾取。即便三阶死亡，只要没拿齐四件或世界计数没增加，都记为 `incomplete_moon`。本项不包含 C074 交出碎片。详见[战斗手册](../docs/BOSS_COMBAT.md#天体英雄--celestial-champion)。

Use `--moon-device` to start at the second construction site. A phase-three kill alone is insufficient. The trial checks the native handoff, mining and item ownership. It keeps the shard for C074.

`--moon-pack beefalo` 和 `--moon-pack nettle` 都用牛帽和干火荨麻叶，`--moon-pack eyebrella` 用眼球伞和冷饮。三套都带蘑菇蛋糕。选一套即可，不能与 `--recorded-kit` 混用。另加 `--moon-hound` 会在第三阶段开始 12 秒后放出一只普通猎犬，让它以奶奶为目标。额外要求奶奶击杀这只猎犬。若猎犬被 Boss 杀死，即使 Boss 单杀与回收均已完成，专项测试仍为 `incomplete_moon`。

For a cold-weather comparison choose `--moon-pack beefalo` or `--moon-pack nettle`. For rain and summer use `--moon-pack eyebrella`. The optional `--moon-hound` check requires the killing blow on the introduced hound. Read `moon_solo` separately for outside damage to the boss. No fixture changes the boss's target.

第 63 场起，`MOON heat` 每 30 秒左右依次记录经过秒数、体温、环境温度、火腺数、火腺剩余新鲜度比例、食物类别是否允许、干火荨麻叶数、火腺和火毒效果是否生效。第 72 场后另附原版 `PrefersToEat`，旧版只记录 `CanEat`，无法据此判断实际拒食。没有火腺时新鲜度记为 −1。读数保留两位小数，拒食以原版组件读数为准。`MOON meal` 中的补热标记对应当次食物的原版效果。

From trial 63, `champion_trace.py` reports the latest thermal sample and the first sample where a remaining gland fails `PrefersToEat`. Trials 63–72 contain only the food type check, so the preference field is unknown. Sampling cannot identify an exact transition time.

装置场开启 `--trace` 后，`MOON wear` 在受击事件时依次记录经过秒数、头部与身体装备及耐久、体温和理智。第 1–38 场早于这个字段，不能据此反推破甲时刻。

With device tracing enabled, `MOON wear` samples elapsed seconds, equipped head and body items with durability, temperature and sanity on each attacked event. Trials 1–38 predate this sample.

以下为历史场次的读法。第 42 场起，`MOON motion` 在同一次受击时记录跑速、是否困倦、短时睡眠免疫、火腺热效和环境温度。`MOON meal` 在吃下蘑菇蛋糕或火腺一帧后采样，此处的温度为奶奶体温。用以下命令读取归档，或单独传入一场的 `server.log`。同一秒有多次受击时按事件顺序匹配。没有对应采样的旧记录不用于计算困倦比例。攻击事件包括没有扣血的陷阱脉冲，失血量另查 `lost_by`。

```sh
python3 playtest/champion_trace.py docs/reports/boss-20261217/trials.txt 39 42 43 44
```

From trial 42 onward, motion samples record actual speed, grogginess, short immunity, the gland effect and ambient temperature. Food samples check effects one frame after consumption and use body temperature. The reader also accepts one live server log. Attack events can include harmless pulses. Use health deltas for actual losses.

邪天翁用下列命令从深海斑鱼群外开始。`--leak` 需要奶奶用一块补丁封住开场漏点。只在这个无客户端场景中让原生鱼群和斑鱼保持活动，刷鸟、咬钩和战斗仍由原版处理。加速复盘可另加 `--timescale 10`。

```sh
python3 playtest/champion_world.py --boss malbatross --shoal --leak --recorded-kit --scene mixed --limit 420 --trace --insert 8
```

This offline fixture keeps the native shoal and its fish awake without a connected client. The optional leak requires a consumed patch and a sealed hull. Success requires rowing in, killing the bird unaided and recovering its own bill on the same boat.

帝王蟹用 `--reef` 从空槽的原生帝王蟹外 23 单位出发。夹具只提供船、船具和随身补给。验收要求亲自划船、镶嵌并单杀，绞盘吊起的贡品放上原船，开裂珍珠入包，船体无漏。省略 `--reef` 的直接生成场只供诊断。详见[配色和战备](../docs/BOSS_COMBAT.md#帝王蟹--crab-king)。

```sh
python3 playtest/champion_world.py --boss crabking --reef --recorded-kit --scene mixed --limit 580 --insert 8 --trace --timescale 10
```

The reef trial starts outside a world-generated Crab King with empty sockets. Follow the nine trades, lethal hit, native death state, winch, tribute on deck and cracked pearl in inventory. Use `--timescale 1` for normal speed.

## 0.4.0 同任务改选 / Fixed-task checks

P01–P15 全部接入后，运行 `lua5.1 playtest/unit/decision_changes_040.lua`。同一任务只改变库存、路线、设施、风险或学习成本，并核对返回对象和搜索路径。再用 `python3 playtest/planner_world.py` 检查离线原版动作和实收。详见[本轮报告](../docs/reports/methods_040.md)。

Run these checks after P01–P15 are implemented. The first command compares choices at the domain boundary. The second verifies native results on an isolated offline shard.

对照用例直接记录 `goap.Resume` 展开的规则和实际价格。末五列为改选类型、改动前两条路径的成本、改动后两条路径的成本。短横线表示无法按同一组规则编号重算。用例返回的目标也要随搜索路径改变。学习对照显式开启估价，正常配置默认只记录经验。

The last five fields show the cause and both paths’ costs before and after the change. A dash means the exact rule identifiers are unavailable for that comparison. The learning case explicitly enables learned estimates.

完成本地集中验收后，可用 `python3 playtest/parity_040.py --evidence-dir evidence/0.4.0-methods` 核对本轮日志、按退出状态登记的 Lua 用例清单 `passed`、Python 详细日志和各行引用。省略该参数只检查基线文件和用例映射。每个附魔书操作的检查范围见矩阵末列。

With the local acceptance records available, the optional evidence check matches each row to logs and successful Lua exits. Without it the script checks file parity and test mappings only.

旧档复验可用 `python3 playtest/migration_world.py --replay <wicker-upgrade-目录>`。输入为首次隔离运行输出的临时目录，需保留升级阶段的日志和对应快照。命令将集群复制到新目录，只在副本中排除更新的快照。运行三次天亮，监听原版黑暗伤害事件。复验日志单独存为 `replay.log`，保留最初的 `migration.log`。

The replay option copies an isolated upgrade cluster and reloads its migration checkpoint. It leaves the original save intact. The evidence checker verifies the session ID and requires the replay to record three dawns and zero darkness hits.

<a id="decision-trace"></a>
## 决策黑匣子和一键反馈 / Decision recorder and in-game feedback

打开指南 → 查看或撤回指令 → 报告异常。持书校验通过后，奶奶所在的分片立即保存此前约 60 秒的记录。30 秒游戏时间后补齐后续事件。5 秒内重复点返回同一编号，不撤回也不插队。死亡和同一任务 3 秒内连续交替换装 6 次会自动标记。文件只存在本地服务器。默认开启，跟随模组的 `debug_log` 配置。

Choose **Guide → View or cancel order → Report issue**. The owning shard saves up to about 60 seconds immediately and adds the next 30 simulated seconds. Repeated clicks within five seconds return the same ID. Orders stay in place. Death and six consecutive alternating gear changes within three seconds of one task also trigger a capture. Server-side recording follows `debug_log`, enabled by default. Nothing is uploaded.

- `Master/save/` 或 `Caves/save/` 下的 `wicker_report_01.json` 至 `08.json` 循环覆盖。每次启动从第一个槽位写起。按 `meta.id` 核对现场，`complete=false` 表示后半段还没写完。 / Each shard rotates eight slots, starting at 01 on boot. Match `meta.id` to the chat receipt. A partial capture has `complete=false`.
- `wicker_decisions.json` 随调试日志定期刷新。按游戏秒最多保留 12 条，突发时保留前 11 条和最后一条，`dropped` 标出缺口。黑匣子只读取现有判定，记录候选优先级、淘汰原因、原版动作、结果、背包变化和生存状态。没有对世界做逐帧录像。 / The rolling file refreshes with the debug log. Each simulated second holds up to 12 events, keeping the first 11 and last under load. Check `dropped` for gaps. Events describe observed candidates, vetoes, native actions, outcomes, inventory changes and vitals.
- 游戏文件带 KLEI 文件头。下面的工具直接读取原件，`--json` 输出原始事件。 / The reader handles the KLEI header and emits full events with `--json`.

```sh
python3 -B playtest/decision_trace.py /path/to/Master/save/wicker_report_01.json --last 80
python3 -B playtest/behavior_audit.py /path/to/Master/server_log.txt --out evidence/guide-review
python3 -B playtest/quill_ground_world.py --feedback --auto-close
```

最后一条会另开本机离线测试客户端，点实际轮盘，核对聊天回执和完整文件，再关闭这次测试的客户端和服务端。 / The last command opens a disposable offline client, clicks the real wheel, checks the chat ID against the completed file and closes its own processes.

<a id="faults"></a>
## 并行故障注入 / Parallel fault injection

从同一份春季初始存档开四个独立副本。先准备好 `spring` 基线，再从项目根目录运行。 / With the spring baseline installed, run four copies from the same initial save.

```sh
python3 -B playtest/train.py start spring --copies 4 --parallel 4 --speed 2 --days .42 \
  --fault control --fault remove-target --fault relocate-target --fault move-interrupt
RUN="training/runs/$(tr -d '\"' < training/runs/latest.json)"
python3 -B playtest/train.py status --replica spring-04
python3 -B playtest/decision_trace.py "$RUN" --replica spring-04 --shard Master --order 1 --last 60
# 本轮结束后 / After the batch ends
python3 -B playtest/behavior_audit.py "$RUN" --check
python3 -B playtest/train.py start --repeat "$RUN" --replica spring-04 --days .42 --speed 2
```

场景脚本只由训练器发给没有客户端的本地离线专服。它放置两件测试物品，提交正常采集指令，等奶奶正在走向第一件物品才触发。每个副本只执行一个条件，按命令行顺序循环分配。 / The training-only script requires an offline dedicated server with no clients. It places two test objects, issues a collection order through the normal queue, and waits for a native pickup in transit. Conditions cycle across replicas in command-line order.

| 条件 / Condition | 独立验收 / Required outcome |
| --- | --- |
| `control` | 不干预，实际捡到两件 / Both pickups without interference |
| `remove-target` | 移除第一件，只捡到剩下的一件 / Only the surviving item is picked up |
| `relocate-target` | 第一件在选区内移位后，两件都捡到 / Both picked up after relocation |
| `move-interrupt` | 先到临时指定点，再恢复采集并捡到两件 / Reach the detour, then resume and collect both |

四组均要求原指令完成。每组核对批次、副本、分片、指令和物品实体编号。未触发或证据不全标为 `incomplete`。独立验收通过之后仍可能出现运行错误，要同时看 `status.json`、`behavior.md` 与 `stability.json`。 / All four must finish the original order. Checks bind the batch, replica, shard, order and item IDs. An unfinished case stays incomplete. Check overall status, behavior review and stability as well, since a later crash can follow a verified recovery.

每批只有一个调度器。启动时逐个载入双分片，运行时并行。每个副本有独立端口、目录、存档、学习记录和两条 `*.trace.jsonl` 事件流。训练流保留每条输出，长跑会占磁盘。用 `--run 7` 筛某次任务，用 `--order 1` 筛某条指令。只停一个副本用 `python3 -B playtest/train.py stop --replica spring-04`。其余副本继续。多副本和故障场景都不会推进训练检查点。 / One scheduler loads shard pairs sequentially, then runs them concurrently. Ports, saves, learning state and per-shard traces are separate. Full training streams grow with runtime. Filter by task run or order ID. A replica-specific stop leaves the others running. Multiple copies and fault tests never promote checkpoints.

`--repeat` 用旧批次的模组、故障脚本和起始存档来源重跑，需保留原始基线。测试新代码时重新执行第一条启动命令。游戏时序会有差异，比较动作证据和结果。 / A repeat uses the previous mod, fault script and starting save source. Keep the baseline. Rerun the first command for a new code revision. Engine timing varies, so compare the observed actions and outcomes. Learning stays local to each replica.

<a id="review"></a>
## 奶奶行为复盘 / Wickerbottom behavior review

每轮 `train.py` 的专服进程结束后，训练器读取本轮各个世界的地表和洞穴日志，生成 `behavior.md` 和 `behavior.json`。先看 Markdown 里的首个触发行和排查方向，再看 JSON 中的上下文、最近一次角色采样和同类事件。训练状态和行为判定分别保留在 `status.json` 的 `state` 和 `behavior` 字段。训练结束只表示这轮跑完。

After the dedicated processes close, the trainer writes `behavior.md` and `behavior.json` in the run directory. Markdown links to the first trigger in each group. JSON retains the individual findings, surrounding evidence and most recent available resident sample. In `status.json`, `state` tracks the worker and `behavior` tracks the review.

### 只看已有日志 / Replay existing logs

以下命令都不会启动游戏或修改存档。第一条只需 Python 标准库。后两条需要本地已有日志。把文件名换成相应的测试目录或日志路径。

These commands do not start DST or change saves. The first uses only Python's standard library. Substitute your own existing run or log paths in the remaining examples.

```sh
python3 -B -m unittest discover -s playtest -p 'test_*.py'
python3 -B playtest/behavior_audit.py training/runs/RUN --out evidence/review
python3 -B playtest/behavior_audit.py Master.log Caves.log --out evidence/review
python3 -B playtest/behavior_audit.py wickerbot_debug.txt
```

输入可以是训练轮次目录、单个世界目录、专服日志、摘录或模组滚动日志。每个文件独立判断，同一文件重复传入只读一次。同一局的完整专服日志和滚动副本请选一份。目录扫描只读本层日志和下一层的标准分片日志。默认只输出到终端，`--out` 会更新指定目录的两份报告，报告包含本机路径，保留在本地。

Inputs can be a training run, a world directory, server logs, excerpts or the rolling mod log. Files are evaluated separately and duplicate paths are read once. Choose one copy of a given session to avoid counting the same events twice. Directory input reads top-level logs and standard shard logs one level below. By default output goes to the terminal. `--out` replaces the two local reports in the supplied directory. They include local paths.

### 怎么判定 / How the checks work

- **循环 / Loops**　同轮任务 3 个日志秒内连续 6 次在两件气候装备间交替，或同一危险在 10 秒内反复接管并解除 3 次且指令没有进展，标为待查。训练有 5 秒一次的游戏时间采样时，换装还要求采样跨度不超过 5 秒，避险改用采样时间。滚动日志只在同一时钟格内连续交替 12 次时报告换装循环，不做秒级避险判断。Gear checks require six consecutive alternations in three log seconds. With five-second simulation samples they must span at most one sample interval. Three override releases for the same danger in ten seconds without Guide progress trigger review, using simulation samples when available. Coarse debug logs require twelve swaps in one clock bucket and omit timed safety checks.
- **受阻 / Blockers**　同任务向同目标坐标重复寻路失败、中途没有其他动作进展，或引擎报告连续失败至少 5 次，列为线索。另列指令超时、原版死亡、Lua 报错和已识别的场景失败。等待制作许可、一般采摘和添火不按重复次数报警。Repeated failed paths to the same target and destination, engine backoff after at least five failures, Guide timeouts, deaths, Lua errors and recognized fixture failures are review items. Ordinary waiting, repeated picking and refueling alone do not trigger them.
- **上下文 / Context**　每条线索保留触发前 60 个日志秒内最多 24 条、触发后 30 个日志秒内最多 12 条相关记录。粗略时钟只有条数限制。日志缺失时无法还原整局。Each finding retains up to 24 relevant entries in the preceding 60 log seconds and 12 in the following 30. Only the count limits apply to coarse clocks. Partial logs cannot reconstruct a whole session.
- **交付 / Outcomes**　持书人撤销单列。普通任务结束只算报告完成。验收荧光果时核对指定数量、完成消息、冰箱和堆叠总数。亮茄场景要求同一个任务先等候再施肥，并有场景脚本的成功记录。气候场景要求先换装、后采集，且脚本确认采集成功。Cancellations are separate. Ordinary completions are claims. Bulb checks compare the request, completion receipt, fridge and stack totals. Brightshade requires waiting and fertilizing on the same run plus fixture confirmation. Climate requires a gear change followed by collection and fixture confirmation.

### 回归验收 / Regression checks

每次修复保留能暴露原故障的旧记录，再加一个应当放行的正常例子。把最小事件序列加入 `test_behavior_audit.py`。在隔离的真实游戏场景中，用原版动作和世界结果验证修复。下面这条命令只复核本机已保存的三个场景，换成新一轮的日志即可检查新版本。

Keep an old failure and a normal counterexample for each fix. Add a minimal sequence to `test_behavior_audit.py`. Verify the actual fix separately in an isolated game with native actions and world outcomes. This example rechecks three archived scenarios. Supply the new run's logs to assess a new version.

```sh
python3 -B playtest/behavior_audit.py \
  evidence/climate-20261213/offline-tests.log \
  evidence/bulbs-brightshade-20261213/offline*.log \
  --require climate --require brightshade --require bulbs \
  --out evidence/behavior-regression
```

`--check` 或 `--require` 的退出码为 0（未触发规则且满足指定验收）、1（有待查项）或 2（证据不足、缺少指定场景或输入错误）。每个 `--require` 在整批输入中至少要有一条对应的验收证据。不同版本分开跑。无异常不代表整局正确。Use separate runs for different builds. Under `--check` or `--require`, exit 0 means no flags and all requested checks present, 1 means review findings, and 2 indicates missing evidence or an input error. Each requested check must occur at least once across the input set. No flags alone cannot certify a playthrough.

<a id="unit"></a>
## 单元测试 / Unit tests — `playtest/unit/`

不启动游戏，直接用 Lua 5.1 检查决策、家务、指令和界面的服务器逻辑。部分测试会读原版脚本，需要把 `DST_SCRIPTS` 指向解压后的游戏 `scripts` 目录。

Offline Lua 5.1 tests of the decisions, chores, orders and server-side UI logic. Some tests load vanilla files, so point `DST_SCRIPTS` at an unpacked copy of the game's `scripts` folder.

```sh
DST_SCRIPTS=/path/to/dst/scripts playtest/run_unit.sh
DST_SCRIPTS=/path/to/dst/scripts lua5.1 playtest/unit/core.lua
```

<a id="architecture"></a>
## 架构回归 / Architecture checks

`run_unit.sh` 也执行 `playtest/architecture_checks.lua`，覆盖订单、仲裁、库存、烹饪、重载和学习开关。需要逐条结果时单独运行。依赖扫描会检查分层、正式任务和执行器注册、延迟引用形成的循环。

The unit runner includes the cross-module checks. Run them directly for detailed results. The dependency scan checks registration, layer boundaries and cycles, including delayed loads.

```sh
LUAC=luac5.1 python3 playtest/architecture_scan.py --json /tmp/wicker-module-graph.json
DST_SCRIPTS=/path/to/dst/scripts lua5.1 playtest/architecture_checks.lua
python3 -m unittest discover -s playtest -p 'test_*.py'
```

用 `python3 playtest/architecture_world.py` 在同一局离线专服连续检查湿冷返程、追击、复活、上线和遣散重召。服务端直接调用召唤入口，不经过客户端。针对移动和开锅重载的测试见[复测记录](../docs/reports/ARCHITECTURE_AUDIT.md)。

Run `python3 playtest/architecture_world.py` for one offline session covering exposure, pursuit, revival, rejoining, dismissal and a fresh summon. This exercises server entry points. See the [verification report](../docs/reports/ARCHITECTURE_AUDIT.md) for targeted reload tests.

<a id="scenarios"></a>
## 场景测试 / Scenario tests — `playtest/*_world.py`

在本机离线专用服务器上搭一个小场景，看她用原版动作完成某类家务。场景脚本在 `playtest/fixtures/`，`launch.py` 负责找游戏、开服务器和客户端。

Each script builds a small scene on a local offline dedicated server and checks that she completes one kind of chore with vanilla actions. Scene scripts live in `playtest/fixtures/`; `launch.py` finds the game and starts the server and client.

```sh
python3 playtest/farm_world.py
```

### 0.4.0 集中验收 / Migration checks

先按[开发计划](../DEVELOPMENT_PLAN.md)完成 P01–P15。出现缺陷时先修复对应开发项，再针对改动复验。场景只使用独立离线目录。日志路径在每次启动时输出。

After P01–P15, run the checks in plan order. Each game command creates a separate offline profile. To isolate the meal or wood scenario after a change, pass `--case meals` or `--case wood` to `planner_world.py`.

```sh
python3 -B playtest/decision_ownership.py
lua5.1 playtest/unit/ownership_040.lua
python3 -B playtest/planner_world.py
python3 -B playtest/parity_040.py
python3 -B playtest/priority_world.py
python3 -B playtest/cooking_round_world.py
python3 -B playtest/farm_world.py
python3 -B playtest/quill_ground_world.py --auto-close
python3 -B playtest/quill_ground_world.py --auto-close --actions
python3 -B playtest/quill_ground_world.py --auto-close --feedback
python3 -B playtest/quill_ground_world.py --auto-close --combat
python3 -B playtest/bulb_shards_world.py --order
python3 -B playtest/migration_world.py
```

静态索引生成后须人工复核条目归属，不能将摘要相同计作行为通过。MenuTrace 将订单分配的锅与实际开锅回执按 GUID 配对。FarmPlan 比较布局方法并核对种植动作。农田场景重载后提供锤子，同步并推进原版生长阶段，第二批通过家园预留保护上一批掉落的种子。

The source index tracks file changes. MenuTrace links each assigned pot to its native cooking receipt. The farm fixture supplies a hammer after reload, advances synchronized crop stages and reserves recovered seeds for the next round. FarmPlan records the selected layout and actual planting.

Meal040 检查真实配方预演。MealLive 逐单核对交付、拾蛋、开锅、收锅与食用。WoodLive 使用现有库存目标和制作许可，实际核对箱内净增加的木头。Priority040 用同一只猎犬分别观察远处追踪和近身交战。客户端用例记录相机距离，沿用游戏原有镜头。

Meal040 tests predictions. MealLive and WoodLive check actual receipts and inventory changes. Priority040 distinguishes pursuit at a distance from close contact in the same order. Client tests read the camera distance without adjusting it.

### 追击与脱险 / Pursuit and escape

[池边和夜间场景](pond_night_world.py)的两个追击用例各自启动本地离线专服，无需客户端。按要排查的情况选一条运行。Both scenarios use an isolated offline server. Pick the case you need.

```sh
python3 playtest/pond_night_world.py --case group
python3 playtest/pond_night_world.py --case knights
```

- `group` 检查她能否从六只青蛙中脱身，日志显示 `[PondNight] escaped six frogs`。The six-frog test checks a live escape and a gap of over 10 world units to the nearest frog.
- `knights` 检查四名骑士都停止追击后能否持续安全超过 5 秒，日志显示 `[KnightQA] escaped`。The four-knight test requires over five seconds clear of pursuit.

### 一键进测试家园 / One-click playtest

在 Finder 双击 [启动测试.command](../启动测试.command)。启动器会选择空闲的本地端口，建立新地表存档，在天然海岸布置种植区、农田、厨房、仓库、蜂场和牛圈，再打开这台 Mac 上的 Steam 版 DST。首次进图自动在原版选角界面选威尔逊。进图后，观察角色会到家园旁，薇克巴顿由服务器控制。启动窗口会显示本轮目录、端口和客户端收到的机器人网络 ID。

Double-click **启动测试.command** in Finder. It creates a fresh offline LAN world, sets up the test home, launches the installed Steam client, and selects Wilson through the stock lobby. The observer starts beside the home. The terminal shows the run directory, port, and Wickerbottom’s client-side network ID.

用 `./启动测试.command --manual-summon` 可以打开手动体验世界。威尔逊会带着一张维克巴顿奇点和一本维克巴顿指南出现在农田旁，奶奶等玩家召唤。关闭游戏窗口时，本次隔离世界会保存退出。

Use `--manual-summon` to start Wilson beside a prepared field with a Wickerbottom Singularity and a Wickerbottom Guide. The game stays open for you to summon Wickerbottom and try her commands.

附魔书选点脚本 `python3 playtest/quill_ground_world.py` 检查完会把鼠标交还给玩家，游戏窗口会保持打开。需要测试结束后自动关窗时，加上 `--auto-close`。常规启动器在后台运行时也会等玩家自行关闭游戏。

The command book targeting check returns mouse control and leaves the game open. Use `--auto-close` for unattended checks. The regular launcher also keeps the game open when run without terminal input.

| 在启动窗口操作 / Control | 结果 / Result |
|---|---|
| `s` 或 `s wet_return` | 在同一局切到白天。已有鬼魂附近会放一块试金石，自主复活后才布置湿冷起点、初始生命与随身补给。她实际向家靠近后，蜘蛛战士开始追击。The terminal reports the retreat, low-health damage and the next confirmed household action. |
| `s ghost` | 在机器人旁放一块试金石并触发原版死亡，记录她的闹鬼动作、复活、控制恢复和下一项家务。Runs the death-and-revival scenario in the current world. |
| `s dusk_torch` | 临时寄存已有随身灯和多余制火把材料，留下原版所需数量，从黄昏观察她能否自主制火把、点亮并活到黎明。To pass, the test must observe the crafted torch burning at night and the complete night through dawn. |
| `s werepig` | 在避开蜂巢的空地放猪屋，等它生成原版房客。机器人带着怪物肉、蕨叶、花瓣和远行补给，从屋外开始工作。记录实际进食、变身、产粪和安全拾取。Unsafe manure stays on the ground and is reported as `WAIT`. |
| `s rain_gear` / `s rain_eyebrella` | 在同一局的雨天提供可用装备，观察角色白天选伞、入夜后点亮矿工帽或提灯。Both rainy-night loadouts run in the current world. |
| `s home_forage` | 白天在临时营地用蒸树枝占锅，观察她能否走到 34 单位外采浆果并吃下。The test tracks the picked berry through the native eating event, then restores the original campsite and supplies. |
| `m 名称` / `m NAME` | 给本局性能记录添加场景标记。Marks the current performance log. |
| 输入 `r` 并回车 / Enter `r` | 客户端退出，等服务器保存角色，再重连同一世界并核对机器人 ID。Reconnects after the server saves the observer and checks the bot ID. |
| 输入 `q` 并回车 / Enter `q` | 关闭本轮客户端并保存、停止测试服。Closes the observer and saves and stops the test server. |

已有隔离服可用 `./启动测试.command --scenario-command dusk_torch` 打印本场景的控制台命令，名称也可换为上表中的其他场景。每个场景有独立的编号和性能记录。湿冷与复活场景以恢复家务为终点，火把场景会观察到次日黎明。The command prints Lua for an existing dedicated server. Each scenario has its own number, performance window and completion condition.

默认粪肥库存目标是 80 份，降到 40 份时可以安排专程。田里实际缺肥时也会评估这趟是否值得。基地附近能安全捡到的粪肥可以直接捡。Use `TheWorld.components.wicker_hearth:SetTarget("poop", n)` to adjust the household manure target.

隔离专服实测中，她用普通长矛命中 17 次，其中 16 次是在疯猪进食时，两击之间均拉开了距离。疯猪吃完 40 份饵后，她在嚎叫时补上最后一击，把 40 份粪肥、2 块大肉和 1 张猪皮送进家里的容器。同一世界的石果补货中，她自行补做镐子，开了 73 颗整果，得到 41 份果肉和 32 块岩石，一次向空盐盒存入 40 份果肉。Run both chores in one private world with `python3 playtest/pig_village_world.py --servings 40 --stone-pantry`. The 80-serving village route has separate offline coverage. 战斗、回收与整组入库记录 / Server evidence

雨天优先用普通雨伞。家里闲置、未预留的眼球伞和背包里的眼球伞也可使用，火把只作照明。两轮零客户端隔离服实测中，她分别选了普通雨伞配矿工帽、眼球伞配提灯，原版防水值均达到 1.00。手上正在砍树或挖矿时，她也可以戴眼球伞继续用斧头或镐。夜里已经提着亮灯时，有眼球伞就戴上继续走。两套都能边走边照明时，仍优先普通雨伞配矿工帽。随身装备无法兼顾时，才去持续发光的固定光源旁换伞。固定光源熄灭时取消换装的分支已通过离线测试。Both pairs reached full native waterproofness on the dedicated server. The fixed-light fallback was tested offline. 实服记录 / Log · [光源回归 / Fixed-light regression](../playtest/unit/rain_refuge.lua)

终端运行 `./启动测试.command --character willow` 可改选薇洛。`./启动测试.command --check-reconnect` 会自动执行首次进图和重连，检查完成后关闭本轮测试。每次重新双击都会创建新世界。启动器独立启动和关闭本轮的观察客户端。服务器使用独立的测试副本，客户端的测试存档和日志也在本轮目录中。

Use `--character willow` to select Willow, or `--check-reconnect` for an unattended join and reconnect check. A second launch while the test is running reports the existing session. The launcher opens and closes its own observer process. Each new run keeps its own world, observer profile, and logs under the printed temporary directory.

本机 DST 765779 用威尔逊、薇洛各跑了一次首次进图和重连。两轮都恢复了原来的角色，同一世界中薇克巴顿的网络 ID 一致。每次进图，客户端记录了她的位移和交互动画，服务端随后确认原版采莓动作成功。该轮联机观察使用了当时的无敌测试设置。本轮日志

On build 765779, Wilson and Willow each joined and reconnected to a separate fresh world. Each observer resumed the same character and saw the same bot network ID across the reconnect. Both clients recorded displacement and the interaction animation, and each server confirmed a successful berry harvest. Those client observations used the earlier invincible test fixture. Verification log

### 只开测试服 / Server only

在 macOS 项目目录运行 `./run-isolated.sh`。脚本使用 Steam 已安装的专用服务器，创建一个新的离线 LAN 地表世界，默认端口为 UDP 11013。它在游戏的 `mods` 目录临时挂载模组链接，仅在新世界启用。服务器退出时移除链接。现有世界无需参与。

On macOS, run `./run-isolated.sh` from this directory. It uses the Steam-installed dedicated server and creates a fresh offline LAN surface world on UDP port 11013. A temporary mod link is installed for the run, and only the new cluster enables the mod. The link is removed when the server exits.

- 等服务器日志出现 `[Wickerbot] SMOKE PASS`，再在 DST 客户端控制台运行 `c_connect("127.0.0.1", 11013)`。同一台电脑使用该地址。通过正常选角进入测试世界，机器人始终由服务器驱动。
- Wait for `[Wickerbot] SMOKE PASS` in the server log, then run `c_connect("127.0.0.1", 11013)` in the DST client console on the same Mac. Select your own character normally. The bot runs on the server throughout.
- 服务器终端用 `c_shutdown(false)` 结束。日志在脚本打印的测试目录下的 `state/DoNotStarveTogether/WickerTest/Master/server_log.txt`。模组默认模式为 `forage`，启动脚本选用 `smoke`，测试通过后自动进入觅食模式。
- Use `c_shutdown(false)` in the server terminal. Find the log at `state/DoNotStarveTogether/WickerTest/Master/server_log.txt` under the displayed test root. The mod defaults to `forage`. The launcher selects `smoke`, which hands control to the foraging policy after the test passes.

### 家园测试 / Test home

一键启动器默认使用这个模板。只开专用服可运行 `DST_TEST_MODE=home ./run-isolated.sh`。建家脚本从出生点向外寻找能容纳整座基地的天然海岸，按岸线旋转布局。石头火堆在中间，石板路连接厨房、田边和仓库。下图是威尔逊首次进图时看到的家园中央。

The launcher places the home on a natural shoreline and rotates it to fit the terrain. For a server-only test, run `DST_TEST_MODE=home ./run-isolated.sh`. The picture shows the center of the home from Wilson’s stock client.

| 分区 / Area | 开局布置 / Starting fixtures |
|---|---|
| 种植园 / Resource garden | 草丛、树苗、猴尾草、香蕉丛、石果灌木、浆果丛各 3 株。Three each of grass, saplings, monkeytails, banana bushes, stone fruit bushes and berry bushes. |
| 农田 / Farm | 2 × 2 块耕地共 16 个种植穴，8 穴已播胡萝卜，8 穴留空。旁边的鸟笼里有一只乌鸦。Four farm tiles with eight carrot starts and eight open holes, beside an occupied birdcage. |
| 储藏 / Storage | 8 只木箱围着科学机器和炼金引擎。Eight chests around a science machine and an alchemy engine. |
| 厨房与海岸 / Kitchen and shore | 4 口锅围着冰箱与盐盒，旁边有 3 个晾肉架。海边用海带根种下 4 株海带。Four crock pots share an ice box and a salt box, with three drying racks nearby and four kelp plants offshore. |
| 蜂场 / Apiary | 2 个蜂箱，旁边种 5 朵花。Two bee boxes with five flowers. |
| 牛圈 / Beefalo pen | 围栏与双门圈住 1 头牛和 1 个舔盐器。牛以 20% 驯服度和 10% 饱食度开局，仓库里有 8 根树枝。A fenced paddock with a double gate, one salt lick and a beefalo at 20% domestication and 10% hunger. A chest starts with eight twigs. |

重载同一存档会恢复原有设施、作物和牛。布局定义在 [wicker_home_layout.lua](../autonomous_wickerbottom/scripts/wicker_home_layout.lua)。实景和日志来自加入自动喂牛前的海岸模板。家园布置与存档记录

### 用真实存档 / On a real save

`--from-save` 载入一份存档副本（原存档不改）。加 `--real-home` 时不搭测试场景，而是用 `training/resident.lua` 把她召唤到存档里建筑最多的营地。`--headless` 只开服务器、不开客户端，适合 Steam 没运行或只看服务器日志的时候。控制台里输入 `c LUA` 可以向主世界服务器发送一行 Lua，`q` 保存退出。

`--from-save` loads a copy of a save and leaves the original untouched. With `--real-home` the launcher skips the test scene and `training/resident.lua` summons her at the save's busiest camp. `--headless` starts only the servers, with no client: use it when Steam is not running or when the server log is all you need. At the console, `c LUA` sends one line of Lua to the master shard and `q` saves and quits.

```sh
python3 playtest/launch.py --from-save /path/to/Cluster_1 --real-home --headless
```

无客户端时，她附近的建筑会被引擎休眠，休眠的灯不照亮地面，这和玩家走远时一样。Without a client the engine puts the structures around her to sleep, and a sleeping lamp does not light the ground, just as when the player walks far away.

<a id="trials"></a>
## 生存试验 / Survival trials — `playtest/train.py`

用 `training/worlds` 里的真实存档连续运行，记录她活了多久、做了哪些家务、为什么停下或死亡。观测脚本是 `playtest/training/observe.lua`，每天会打印 `[Training] FARM` 一行农田和存粮情况。报告用 `trial_report.py` 生成，结果整理在 [docs/SURVIVAL_TRIALS.md](../docs/reports/SURVIVAL_TRIALS.md)。

Runs real saves from `training/worlds` and records how long she survives, which chores she finishes, and why she stalls or dies. The observer is `playtest/training/observe.lua`; once a day it prints a `[Training] FARM` line with the state of her beds and pantry. Summarize a run with `trial_report.py`; results are collected in [docs/SURVIVAL_TRIALS.md](../docs/reports/SURVIVAL_TRIALS.md).

```sh
python3 playtest/train.py start spring summer --days 20 --speed 16 --parallel 2 --fresh --until-death
python3 playtest/train.py status
python3 playtest/trial_report.py training/runs/<run-id>
```

**E05 世界集与验收 / World sets and acceptance**：`playtest/training/world_sets.json` 把世界分成开发集和验收集，`@development`、`@acceptance` 可直接当世界名用。训练服务器没有玩家，`--approve` 让脚本持书人对每个制作请求回复 `1`（`playtest/training/holder.lua`），否则她每次制作都等 60 秒后放弃。验收世界只能单独、`--fresh --until-death` 运行；服务器加载的模组副本哈希写在运行目录的 `code.json`，`acceptance.py` 据此判定。`tools/generate_world.py NAME --base` 生成带入门基地的第 1 天新世界，`tools/import_world.py` 导入本机存档压缩包。

`world_sets.json` splits worlds into development and acceptance sets; `@development` and `@acceptance` work as world names. Training servers have no player, so `--approve` has a scripted Guide holder answer every crafting question with `1`. Acceptance worlds run alone with `--fresh --until-death`; `code.json` records the hash of the mod copy the servers loaded, and `acceptance.py` checks it.

```sh
python3 playtest/train.py start @development --days 20 --speed 16 --parallel 5 --fresh --until-death --approve
python3 playtest/train.py start @acceptance --days 100 --speed 16 --parallel 2 --fresh --until-death --approve
python3 playtest/acceptance.py training/runs/<run-id>
```

### 后台训练场 / Headless training worlds

在项目根目录运行。macOS 需要安装 Steam 版《饥荒联机版》。首次下载存档需要联网，训练使用本机的离线专用服务器。地面和洞穴各运行一个无画面的进程，可用多个隔离集群并行训练。

Run these commands from the project root on a Mac with the Steam edition of DST installed. Fetching the saves requires internet access. Training runs locally with one offline, headless dedicated process per shard and supports concurrent worlds in separate clusters.

```sh
python3 playtest/train.py fetch
python3 playtest/train.py start
python3 playtest/train.py status
python3 playtest/train.py stop
```

默认依次训练春、夏、冬，每个世界 10 分钟。启动命令会立即返回，可以关闭终端。再次启动会从各世界上次成功保存的进度继续。要只训练冬季 30 分钟，请运行 `python3 playtest/train.py start winter --minutes 30`。停止时会先保存当前世界的两个分片。

By default the trainer runs spring, summer and winter for 10 minutes each. The start command returns immediately, and the terminal can be closed. The next run resumes each world’s last successful checkpoint. Use `python3 playtest/train.py start winter --minutes 30` to run winter alone. Stopping saves both shards of the current world.

#### 长时和并行测试 / Accelerated parallel trials

以下命令让三个存档同时连续运行 10 个完整游戏日。地面和洞穴各自使用游戏的模拟倍速，角色经过每一帧的原版动作和伤害判定。一次使用六个专用服进程。

This command runs the three worlds simultaneously for ten game days each with six dedicated processes. Both shards use DST’s simulation time scale. The resident goes through the native actions, hunger, weather and damage on that timeline.

```sh
python3 playtest/train.py start --parallel 3 --speed 8 --days 10 --trial
python3 playtest/train.py status
python3 playtest/train.py report
```

`--days` 从角色出现后开始累计模拟秒数，`--minutes` 按现实时间计时，两者择一。`--trial` 将测试结果保存在本轮目录，下一轮仍可从原起点出发。每个世界各自保存经验。普通训练只在结束时观察到存活角色才更新续训起点。每轮冻结一份模组，供所有副本共用。

Choose `--days` for simulated time after the resident appears or `--minutes` for wall time. Trial mode saves the full run separately. The workers use the same frozen mod and keep their experience in each world. An ordinary run promotes the checkpoint when the final sample includes a living resident.

`report` 统计实际倍速、三个世界共同运行的时间段、原版死亡事件、复活后是否再次观察到存活角色，以及原存档是否触发重置。行动记录中的一次装备成功只说明该动作执行成功。世界模拟达到目标天数后，请同时查看角色生存记录。可以在命令末尾加 `--run 运行目录` 查看以前的报告。

The report measures speed against the host clock, finds the interval when all shards overlapped, and records native deaths, subsequent living samples and world resets. A successful equip receipt counts the individual action. Check survival alongside elapsed simulation time. Append `--run RUN_DIRECTORY` to inspect an earlier run.

按游戏日测试时，报告中的 `continuous_survival` 给每个世界单独判定。奶奶第一条命连续达到目标、结束时存活、两个分片都保存成功，才记为 `passed`。死亡或世界重置记为 `failed`。仍在运行或证据不足记为 `incomplete`。随身暖石的 `stone_guid` 和 `stone_durability` 可用于核对维修前后是否为同一块石头，耐久取值为 0 到 1。

For day-based trials, each world gets a `continuous_survival` verdict. A pass requires the first life to reach the target, a living resident at the end and verified saves on both shards. Death or a world reset fails the trial. A shorter observation or missing evidence is incomplete. Samples identify the carried thermal stone by `stone_guid` and record its remaining durability from 0 to 1 in `stone_durability`.

默认保留存档的团灭重置规则。要在团灭后继续观察鬼魂和服务器，可加 `--keep-world`，它只在训练副本中关闭团灭重建倒计时。生命、饥饿、理智、伤害与复活仍按游戏处理。`--repeat 运行目录` 使用指定轮次的起始快照与模组版本，自动进入独立试验模式，适合换倍速做对照。若只需对照首次死亡，可加 `--until-death`，每个副本观察到鬼魂后单独存档退出，其余副本继续。

The original wipe settings apply by default. For a server soak that continues after a party wipe, add `--keep-world` to disable the all-dead reset timer in the working copy. The game still handles health, hunger, sanity, damage and resurrection. Use `--repeat RUN_DIRECTORY` to replay the same starting save and mod in trial mode at a different speed. Add `--until-death` to save each trial at its first observed ghost while the other trials continue.

| 存档 / World | 起点 / Starting day | 作者 / Source |
| --- | --- | --- |
| `spring` | 春季第 177 天 / Spring, day 177 | [zhufree · Cluster_7](https://github.com/zhufree/DST-save-game/tree/0e7c4c932627ab05e81894f66f9dbbe16705c459/Cluster_7) |
| `summer` | 夏季第 130 天 / Summer, day 130 | [QiaoKes · Cluster_1](https://github.com/QiaoKes/dont-starve/tree/880d0bfd4e99bca43ca53c9bb9a86a00a5e5c706/DoNotStarveTogether/DoNotStarveTogether/Cluster_1) |
| `winter` | 冬季第 233 天 / Winter, day 233 | [shulingWarm](https://github.com/shulingWarm/dont_starve_save/tree/65351a7c4ce4525d9c606873021ef0ba3fb08661) |

每个世界保留对应版本的地面和洞穴、同一代世界快照、原有地形和世界设置。只导入世界数据，专用服只启用奶奶模组。原作者使用的第三方模组物件可能缺失，具体名称可在分片日志中搜索 `Can't find prefab`。初次进入时，奶奶在已有建筑集中的位置出生。之后按模组的正式决策行动。每个世界分别保存奶奶的状态、行动历史，以及当前学习组件对任务和路线的估计。

The import retains both shards, their matching snapshots, terrain and world settings. It imports world data and enables only the Wickerbottom mod. Objects supplied by the authors’ other mods can be missing. Search the shard logs for `Can't find prefab` to identify them. On first entry, Wickerbottom starts near a cluster of existing structures. Her normal controller takes over there. Each world saves her state, action history and learned task and route estimates independently.

- `training/worlds/` 存放校验过的起始存档。 / Verified starting saves.
- `training/runs/` 存放每轮的工作副本、分片日志和采样。 / Per-run working copies, shard logs and samples.
- `samples.jsonl` 每 5 个模拟秒记录分片、连接数和经验更新次数。奶奶所在分片另记任务、生命、体温、昼夜、光照、手部与头部装备，以及随身暖石温度。 / Each shard reports client and experience update counts every five simulation seconds. Her shard also records her task, health, body temperature, clock phase, light exposure, equipped hand and head items, and the temperature of a carried thermal stone.
- `result.json` 记录两个分片读入与保存的快照编号。 / Snapshot generations loaded and saved for both shards.

## 其他 / Other files

| 文件 / File | 用途 / Purpose |
|---|---|
| `observe.lua` | 客户端控制台观测脚本，由 `launch.py` 载入。Client console observer loaded by `launch.py`. |
| `performance.py`、`profile_world.py` | 性能采样。Performance sampling. |
| `training_stats.py`、`test_training_stats.py`、`test_save_clone.py` | 训练统计和它们的 Python 测试。Training statistics and their Python tests. |
