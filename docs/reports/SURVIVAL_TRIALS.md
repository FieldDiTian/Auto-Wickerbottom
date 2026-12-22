# 生存试验报告 / Survival Trial Report

[文档目录 / Docs](../README.md) · [当前行为 / Current behavior](../BEHAVIOR.md) · [测试手册 / Tests](../../playtest/README.md)

2026-12-09 · 离线专用服务器，16 倍速，每个世界最多 20 天，第一次死亡即停 / offline dedicated servers, 16× speed, up to 20 days per world, stop at first death.

测试世界来自 `training/worlds`，每次都从原始存档开始（`--fresh`）。开局 30 秒后，脚本化的持书人依次下达：备战、砍树（40 格内最近的树）、开采（40 格内最近的石头）、查看状态；45 秒后再下达一次"移动到 10–12 格外"。
Worlds come from `training/worlds`, each trial starting from the original save (`--fresh`). 30 s in, a scripted Guide holder issues battle prep, chop (nearest tree within 40), mine (nearest boulder within 40) and status; 45 s later, a move to a point 10–12 units away.

```bash
python3 playtest/train.py start spring summer winter love-lxx --days 20 --speed 16 --parallel 4 --fresh --orders --until-death
python3 playtest/trial_report.py training/runs/<run>
```

## 1. 能活多久 / How long she survives

| 世界 World | 开局 Start | 试验 1（修复前）Trial 1 (before) | 最终 Final | 最终死因 Final cause |
|---|---|---:|---:|---|
| winter | 第 233 天，冬 | 16.9 天，黑暗 darkness | **20 天存活** survived 20 | — |
| love-lxx | 第 378 天，冬 | 15.1 天，冻死 cold | **20 天存活** survived 20 | — |
| spring | 第 177 天，春 | 12.4 天，饿死 hunger | 19.8 天 days | 饿死 hunger |
| summer | 第 130 天，夏 | 3.0 天，黑暗 darkness | 13.5–16.0 天 days | 饿死 hunger |

最终一轮共 5 次试验（下面的"试验 2–5"），每轮修完再测。冬季世界在试验 2–4 里曾因新出现的问题在半天内冻死，试验 5 修好后活满 20 天（见 3.6）。
Five trials in total, fixing between each. Winter briefly regressed (froze within half a day in trials 2–4) before trial 5 fixed it and it survived the full 20 days (see 3.6).

| 试验 Trial | spring | summer | winter | love-lxx |
|---|---:|---:|---:|---:|
| 1 修复前 before fixes | 12.4 † 饥饿 | 3.0 † 黑暗 | 16.9 † 黑暗 | 15.1 † 寒冷 |
| 2 | **20 ✓** | 5.1 † 饥饿 | 0.5 † 寒冷 | **20 ✓** |
| 3 | 15.8 † 饥饿 | 8.9 † 黑暗 | 0.5 † 寒冷 | 15.1 ⚠ 游戏自身报错 game bug |
| 4 | 19.8 † 饥饿 | 16.0 † 饥饿 | 0.5 † 寒冷 | **20 ✓** |
| 5 | — | 13.5 † 饥饿 | **20 ✓** | — |

† 死亡 died · ✓ 活满上限 reached the cap · ⚠ 试验 3 的 love-lxx 在第 393 天因原版 `mutatedbuzzardmanager.lua:156` 报错停服，堆栈里没有模组代码，当时她满血 / love-lxx in trial 3 stopped on a vanilla error in `mutatedbuzzardmanager.lua:156` (no mod code in the stack) while she was at full health.

## 2. 计划有没有真正执行 / Did she really execute the plan

**指令 / Guide orders**

| | 试验 1 Trial 1 | 修复后 After |
|---|---|---|
| 备战 battle | winter、love-lxx 几秒内取出并穿上装备；**spring、summer 永远卡在"等候装备或材料"**，整局没结束 / done in seconds in winter and love-lxx; **stuck forever in spring and summer** | 四个世界都在几秒内结束：穿好全套，或"已装备武器，暂无护甲"，或"装备已随身，手上需要其他工具" / ends within seconds everywhere |
| 砍树 chop | winter、love-lxx 用原版 CHOP/DIG 砍完并收集木头；summer 排在卡住的备战后面，**从未开始** / native CHOP, DIG and log pickup in winter and love-lxx; never started in summer | 都执行了；summer 斧头坏后等了 2 分钟，带着原因放弃，队列继续 / executed; in summer the axe broke and she gave up with a reason after 2 minutes |
| 开采 mine | winter：从箱子拿燧石、做镐、挖大理石灌木 / took flint from a chest, crafted a pickaxe, mined the marble shrub | 同上 same |
| 移动 move | 四个世界都到达 / reached in all four | 都到达；受冻时先取暖，暖和后再执行 / reached; when freezing she warms up first |

spring、summer 两个世界的树和石头不在 40 格内，所以没有下达砍树或开采。
Spring and summer had no tree or boulder within 40 units, so those orders weren't issued there.

**家务 / Home chores**（完成的家务任务数，不含吃饭和求生 / completed chore tasks, excluding meals and survival）

| 世界 World | 试验 1 Trial 1 | 修复后 After |
|---|---:|---:|
| spring | **0** | 117（收纳 83、收获 17、种田 8…）|
| summer | **0** | 25 |
| winter | 143 | 129 |
| love-lxx | 145 | 290（收纳 204、资源 41、种田 33…）|

## 3. 为什么没完成计划、为什么会死 / Why plans stalled and why she died

### 3.1 卡住的备战指令挡住了一切 / A stuck battle order blocked everything (spring, summer)

- **现象 / Symptom**：spring 世界整整 12 天，队首都是"备战 / 等候可用的装备或材料"。指令优先于家务，所以她这 12 天里没种田、没做饭、没整理仓库，只靠摘浆果活着，浆果摘完就饿死了（试验 1，第 189 天）。
  For 12 days the head of the queue was "battle prep / waiting for gear or materials". Orders outrank chores, so she never farmed, cooked or restocked; she lived on berries until they ran out and starved (trial 1, day 189).
- **summer** 更糟：她最好的"武器"和遮阳伞用同一只手。备战指令换上长矛，降温任务换回伞，一秒好几次（3,000 多次）。她站在太阳下来回换，体温升到 90 °C，两天掉了 150 点血。这条指令还打断了黄昏时给火堆加燃料，那晚火灭、火把耗尽，查理一击致命（第 132 天）。
  Worse in summer: her best "weapon" and the parasol share a hand. The order equipped the spear, the heat task equipped the parasol, several times a second (3,000+ swaps). She stood in the sun at 90 °C and lost 150 HP in two days. The order also cut short her dusk refuelling; the fire went out, the torch ran dry and the darkness killed her (day 132).
- **修复 / Fix**（`wicker_village_gear.lua`）：没有可取、可捡、可做的装备时等 60 秒，然后用已有装备完成，或说明缺什么而失败；被其他需要把武器换下 3 次后，以"装备已随身"完成。
  Wait 60 s when nothing more can be fetched or made, then finish with what's worn or fail with a reason; after 3 hand swaps, finish with the gear carried.

### 3.2 任何指令都可能无限等待 / Any order could wait forever (summer)

- 砍树时斧头坏了，"等候可用的斧头、材料或通路"等了大半天，这期间不吃饭、不做家务。
  The axe broke mid-chop and the order waited most of a day for "a usable axe, materials or access", blocking meals and chores.
- **修复 / Fix**（`wicker_player_orders.lua`）：指令累计等待 120 秒迈不出一步，就带着原因结束（"等待过久，已放弃：……"）。求生插曲和重读存档不计入等待。远征类指令不受此限。
  An order that waits 120 s in total without a step ends with its reason. Survival interludes and reloads don't count; expeditions are exempt.

### 3.3 热伤害处理太晚 / Heat damage handled too late (summer)

- 原规则：执行指令时，只有生命低于 50% 才允许降温打断指令。等她去降温，已经少了一半血，晚上一次黑暗攻击（100 点）就能致命。
  Old rule: during an order, cooling could interrupt only below 50% health. By then one darkness hit (100) at night was fatal.
- **修复 / Fix**（`robot/homeostasis.lua`）：生命低于 80% 时，冻伤或过热就可以打断指令。
  Freezing or overheating below 80% health now interrupts an order.

### 3.4 格罗姆黏液吃掉了理智 / Glommer's Goop ate her sanity (spring, summer)

- 应急食物规则允许吃掉理智的食物，只要吃完理智还高于 32%；打包口粮时则完全不限。黏液只给 9 点饥饿却扣 50 理智，她一口气吃了三个（240 → 88）。spring 世界的理智在第 183→184 天从 95 掉到 0，此后一直疯着。
  The emergency-food rule allowed sanity-costing food as long as sanity stayed above 32%, and without any limit when packing. Goop gives 9 hunger for −50 sanity; she ate three in a row (240 → 88). In spring her sanity fell from 95 to 0 between days 183 and 184 and never recovered.
- **修复 / Fix**（`wicker_meals.lua`）：扣理智的食物，换回的饥饿至少要有扣掉理智的一半，否则只有饥饿低于 5% 时才吃。
  Food that costs sanity must give at least half as much hunger, unless she is below 5% hunger.

### 3.5 原地等待的死锁 / Livelocks and stand-offs (love-lxx, winter)

| 问题 Problem | 影响 Effect | 修复 Fix |
|---|---|---|
| 黄昏浇水时手持提灯照明，但浇水壶也要占手；每次浇水都把灯换掉、失败、重来，每秒 6 次 / At dusk a hand lantern lit the pour, but the can needs the same hand; swap, fail, retry, 6×/s | love-lxx 浇水失败 77 次 / 77 failed pours | 浇水时只算不占手的灯（如矿工帽）/ a hand lamp never counts as light for pouring（`wicker_farm_water.lua`）|
| 有东西一直盯着她，但从不攻击也不靠近（隔着墙或水）；她停在"找不到逃跑路线"里 1.4 天，浑身湿透、饿到 0，冻死 / A creature kept her targeted but never attacked or approached; she stood in "no clear escape corridor" for 1.4 days, soaked and starving, and froze | love-lxx 第 393 天死亡 / died day 393 | 30 秒内既没打中也没靠近 2 格的"追击者"不再算追击 / a pursuer that neither hits nor closes in for 30 s no longer counts（`wicker_survival.lua`）|
| 每次失败输入都变一点（容器内容变了），普通退避被绕过；吃饭任务每秒失败数次 / each failure changed the inputs slightly, bypassing back-off; meal tasks failed several times a second | 早前一次 love-lxx 试验：900+ 次失败 / an earlier love-lxx run: 900+ failures | 同一任务 20 秒内无进展失败 3 次就暂停 5 秒，翻倍至 60 秒 / 3 no-progress failures in 20 s hold the task 5 s, doubling to 60 s（`wicker_task_state.lua`）|

### 3.6 冬季回归：安全接管来回切换 / Winter regression: safety override flip-flop (trials 2–4)

- 把热/冷接管阈值提到 80% 后，冬季世界出现新问题：她在火边体温在 0 °C 上下浮动，"冻伤"一会儿有、一会儿没有；每次没有，强制移动就把她拉走，每次有，取暖又把她拉回来。她在火堆和目标点之间来回走了半天，冻死。另外，备战指令把战斗头盔戴上，在冬天黄昏也照戴。
  After raising the threshold to 80%, a new problem appeared in winter: by the fire her body temperature hovered around 0 °C, so "freezing" flickered on and off. Each time it was off, the forced move pulled her away; each time it was on, warming pulled her back. She paced between the fire and the mark for half a day and froze. The battle order also put a war helmet on at winter dusk.
- **修复 / Fix**:
  - `Homeostasis.Hold`：一旦为某种危险接管，就保持到危险解除；冷热要离阈值 5 °C 才算解除，期间求生任务保持不变（`robot/homeostasis.lua`、`wicker_brain.lua`）。Once safety takes over it holds until the danger clears, and for temperature until she is 5 °C clear; the survival task stays on it meanwhile.
  - 备战装备在冬夏不会替换正在保暖或隔热的衣帽（`wicker_village_gear.lua`）。Battle gear never replaces seasonal insulation.
- 结果 / Result：试验 5 冬季活满 20 天，完成全部指令和 129 项家务。Trial 5: winter survived 20 days, finished every order and 129 chores.

### 3.7 夜里火把来回收放 / Torch flip-flop at night (summer, trial 3)

- 火把只剩 8% 时，附近有一堆快灭的火。"保存火把燃料"规则认为火堆够亮（只要 5 秒），就把火把收起；随即进入黑暗，又拿出火把……直到烧完，黑暗致死（第 138 天）。
  With 8% left on her torch near a dying fire, the "save torch fuel" rule judged the fire bright enough (it only required 5 s of fuel) and stowed the torch; darkness, re-equip, stow… until it burned out and the darkness killed her (day 138).
- **修复 / Fix**（`wicker_survival.lua`）：夜里火堆至少要还能烧 30 秒才算数；为黑暗刚拿出的灯至少保留 30 秒。At night a fire must have 30 s of fuel to count, and a lamp just equipped against darkness stays on for 30 s.

## 4. 仍然存在的问题 / Remaining issues

1. **summer 家没有农田 / The summer home has no farmland**：这个家里一块农田都没有，存粮也只有 1 个格罗姆黏液，她只能靠附近采集过活。按设计她只经营家里已有的田，不自己开垦，所以这个家的口粮取决于玩家有没有给她留田。详见第 6 节。
   This home has no farmland and its only stored food is one Glommer's Goop, so she lives on nearby foraging. By design she works only existing beds and never ploughs, so food at this home depends on the player leaving her a field. See section 6.
2. **仍有反复失败但已被限速的动作 / Repeated but now rate-limited failures**：love-lxx 某块田的浇水接近路线、收起白天火把、做火龙果派；`retreat_recover` 在冬季世界回家失败。失速保护把它们限制在每 20–30 秒几次，不再刷屏，但根因还没查。
   A watering approach on one love-lxx tile, stowing the day torch, dragon pie, and `retreat_recover` failing to return home in winter. The stall guard limits them to a few attempts every 20–30 s, but the root causes are still open.
3. **理智恢复很少被选中 / Sanity recovery rarely chosen**：只要饥饿偏低，"需要"就一直是饥饿，理智一路下滑。
   While hunger is lowish, the "need" slot stays on hunger and sanity keeps sliding.

## 5. 本轮改动和测试 / Changes and tests in this pass

| 文件 File | 改动 Change | 测试 Test |
|---|---|---|
| `wicker_village_gear.lua`, `wicker_command_chores.lua` | 备战指令按现有装备结束，不抢手，不脱保暖衣 / battle order settles, yields hands, keeps insulation | `playtest/unit/battle_order.lua` |
| `wicker_player_orders.lua` | 指令 120 秒耐心 / 120 s order patience | `playtest/unit/player_orders.lua` |
| `robot/homeostasis.lua`, `wicker_brain.lua` | 冷热 80% 接管；接管滞回；温度 5 °C 余量 / 80% temperature override, hysteresis, 5 °C margin | `playtest/unit/robot_kernel.lua` |
| `wicker_meals.lua` | 应急食物的理智换饥饿底线 / sanity-for-hunger floor | `playtest/unit/emergency_food.lua` |
| `wicker_farm_water.lua` | 浇水不用手持灯 / no hand lamp for pouring | `playtest/unit/farm_water.lua` |
| `wicker_survival.lua` | 追击僵持 30 秒；夜间火把保留 / 30 s pursuit stalemate; night torch hold | `playtest/unit/fire_escape.lua`, `playtest/unit/darkness.lua` |
| `wicker_task_state.lua` | 无进展失败暂停 / no-progress stall guard | `playtest/unit/task_stall.lua` |
| `playtest/train.py`, `playtest/training/observe.lua`, `playtest/trial_report.py` | `--fresh`、`--orders`、死亡与伤害账本、指令时间线、报告 / fresh starts, scripted orders, death and damage ledger, order timeline, report | — |

`playtest/run_unit.sh`：当时 81 个测试文件全部通过（单元测试现已移到 `playtest/unit/`）/ all 81 suites passed at the time (unit tests now live in `playtest/unit/`).

试验日志 / Trial logs：`training/runs/20261209-213146-mp8eu2jg`（试验 1）、`…-214323-d_5x7mwx`（2）、`…-215512-ft3bqr6g`（3）、`…-220752-_axv9_s2`（4）、`…-221858-8gujzhn2`（5）。

## 6. 会种田为什么还缺粮 / Why she ran short of food despite farming

每天的农田普查（`[Training] FARM`）显示，问题不在于她不会种，而在于三处让种田循环断掉的地方：

The daily farm census (`[Training] FARM`) showed that she could farm; three things broke the farming loop:

1. **饿的时候不收自家庄稼 / Hungry, she left ripe crops in the bed**：饥饿低于 70% 时，出门觅食是第 3 级，种田只有第 2 级。spring 第 181–185 天 5 株熟作物一直没人收，最后烂掉，种子也跟着没了。现在饿的时候收自家熟作物和觅食同级。
   Below 70% hunger, foraging ranked tier 3 and farm work tier 2. In spring, five ripe crops sat from day 181 to 185 and rotted, taking their seed with them. A hungry harvest of her own crops now ranks with foraging.
2. **土壤没养分，作物不掉种子 / Starved soil, no seed**：原版里压力过高的作物收获时不掉种子。她的田养分长期为零，而施肥排在所有家务之后，所以每收一轮种子就少一些。现在家里已有的肥料和浇水、照料同级施用；要去远处取肥料的仍排最后。
   In vanilla a highly stressed crop drops no seed. Her soil sat at zero nutrients while fertilizing ranked after every other chore, so each harvest left fewer seeds. Fertilizer already at home now goes on with the same priority as watering and tending; fetching it from farther away stays last.
3. **把种子当零食吃 / She ate her seed**：spring 第 181 天她把芦笋、玉米、洋葱、土豆、西瓜种子当零食吃了，之后无种可补。现在家里有农田时，作物种子不算零食，也不带作口粮，只有饥饿低于 5% 才会吃；家里没有农田时种子照常算食物。
   On day 181 in spring she ate asparagus, corn, onion, potato and watermelon seeds as snacks and had nothing left to plant. While her home has farmland, crop seed is no longer a snack or a ration, and she eats it only below 5% hunger; at a home without farmland, seed is ordinary food.

**结果 / Result**（`training/runs/20261209-234636-0gl0fnhk`）：spring 活满 20 天（之前 12.4–19.8 天，都是饿死）。田里的作物从 4 株增加到 33 株，共收获 55 次、播种 82 次，最后一天还有 31 株成熟。
Spring reached the 20-day cap (before: 12.4–19.8 days, starving every time). Her beds grew from 4 to 33 plants, with 55 harvests and 82 sowings, and 31 crops ripe on the last day.

**summer**：这个家没有农田（见第 4 节第 1 条）。试验里另有一处 400 多格外的旧基地，冰箱里有肉和羊奶，那不是她的家，她也不去用。按设计她只管自己的家。
This home has no farmland (section 4, item 1). The save also holds an older base more than 400 units away with meat and goat milk in its icebox. That is not her home, and she does not use it: by design she manages only her own home.

本轮 summer 复测（`training/runs/20261209-235730-ei16rbw7`）活了 12.7 天后饿死，和之前 7–16 天的范围一致；因为这个家没有农田，她把种子当作普通食物吃了 10 次，没有 LUA 报错。
The summer rerun lasted 12.7 days before starving, in line with the earlier 7–16 days. With no farmland at this home she ate seed as ordinary food 10 times. No LUA errors.

试过让她自己用原版犁地机开新田，用户决定不采用：开垦新田不属于她的职责。
Having her plough new beds with the vanilla Garden Digamajig was tried and dropped at the user's request: making new farmland is not her job.

2026-12-17 起计划表 E05 改为由她自己开田，见第 7 节。Since 2026-12-17, plan item E05 has her open fields herself; see section 7.

| 文件 File | 改动 Change | 测试 Test |
|---|---|---|
| `wicker_decision.lua` | 饿时收自家熟作物与觅食同级；家里已有的肥料与照料同级 / hungry harvest ranks with foraging; fertilizer at home ranks with field care | `playtest/unit/core.lua` |
| `wicker_meals.lua`, `wicker_farm.lua` | 有农田时保留作物种子 / keep crop seed while the home has farmland | `playtest/unit/emergency_food.lua` |
| `playtest/training/observe.lua` | 每日农田与存粮普查，记录箱子离她多远、算不算家里、能不能吃 / daily farm and pantry census with container distance, home flag and edibility | — |

## 7. E05 复查：0.4 代码上的死因 / E05 review: causes of death on 0.4

2026-12-17 · 16 倍速，每个世界最多 20 天，第一次死亡即停。训练服务器上没有玩家，奶奶每次制作前在聊天栏问的许可永远没人回答，60 秒后当天就不再做这样东西。所以从第二轮起加了 `--approve`：脚本持书人对每个制作请求回复 `1`（永久允许），走的是玩家回复的同一条代码路径。

16× speed, up to 20 days per world, stop at first death. Training servers have no player, so every crafting question timed out and the item was skipped for the day. From the second run on, `--approve` has a scripted Guide holder answer every question with `1` (always allow) through the same reply path as a player.

```bash
python3 playtest/train.py start @development --days 20 --speed 16 --parallel 5 --fresh --until-death --approve
python3 playtest/trial_report.py training/runs/<run>
```

### 7.1 世界划分 / World sets

`playtest/training/world_sets.json`。开发集可以研究和调参；验收集只能从原始存档、首死即停地跑，服务器加载的模组副本记录哈希，失败原因必须先在开发集复现才能修。

| 集 Set | 世界 Worlds | 说明 Notes |
|---|---|---|
| 开发 development | spring、summer、winter、love-lxx、love-lxx-day257、plant-demon、fresh-dev | plant-demon 来自 `20261210植物人恶魔人.tar.zst`（第 158 天，秋），与 love-lxx-day257 同一张地图，所以放开发集 |
| 验收 acceptance | fresh-a、fresh-b | 第 1 天新世界，从未用于调参 |

三个新世界由 `tools/generate_world.py NAME --base` 生成：默认生存与洞穴预设，存档时在绚丽之门旁放同一套玩家入门基地（火坑、科学机器、炼金引擎、2 口锅、冰箱、4 个空箱子、2 个晾肉架；不放食物、材料和农田），`train.py` 把她召唤到这套基地。fresh-dev 与两个验收世界条件相同，开局问题可以在 fresh-dev 上调。

The three day-1 worlds come from `tools/generate_world.py NAME --base`: default presets plus the same player starter base beside the Florid Postern (structures only, empty chests, no food, materials or farmland). fresh-dev shares their conditions, so the new-game start is tuned there.

### 7.2 开发集结果 / Development runs

| 运行 Run | spring | summer | winter | plant-demon | fresh-dev |
|---|---|---|---|---|---|
| `20261217-012112-npk8w7un`（无持书人 no holder） | 3.8 † Lua 报错停服 | 2.8 † 黑暗 | — | — | — |
| `20261217-012848-untc3gmv` | **20 ✓** | 3.0 † 黑暗 | **20 ✓** | 11.2 † 饥饿 | — |
| `20261217-014206-xvxm3szz` | — | 3.8 † 黑暗 | — | **20 ✓** | 8.7 † 饥饿 |
| `20261217-020236-t6gtnzs2` | — | 4.8 † 黑暗 | — | — | 6.1 † 饥饿 |
| `20261217-021004-pvhd4m22` | 6.6 † 寒冷 | 3.7 ⚠ Lua 断言停服 | **20 ✓** | **20 ✓**（农田动作失败 343 次，已限速，根因未查） | 8.0 † 饥饿 |
| `20261217-023006-nynq5o9t` | 15.6 ⚠ 洞穴分片在高负载下停止推进，看门狗停服，无 Lua 错误，她仍存活 | 8.1 † 饥饿（夜晚已撑过） | — | — | 7.3 † 饥饿 |

### 7.3 找到的原因和修复 / Causes found and fixed

| 现象 Symptom | 原因 Cause | 修复 Fix | 测试 Test |
|---|---|---|---|
| spring 第 180 天停服 | `Knowledge.Craft` 新增的第 5 个参数是书架计划表，十几处 0.3 老调用多传了一个 `true`，`true.rows` 报错 | 只有表才算书架 `wicker_knowledge.lua` | `unit/craft_plan.lua` |
| summer 夜里死于黑暗（第 1 轮） | 没人批准火把；`return_home` 把她从发光的吸热火坑带进黑暗 | 训练加 `--approve`；见下两行 | — |
| 夜里站在火边却不守住 | 守光只认"安全避难点"，8 格内有 `hostile` 生物就不算 | 夜里站在仍有燃料的固定光源里就守住；真遇袭是 5 级求生任务，不受影响 `wicker_survival.lua` | `unit/darkness.lua` |
| 黄昏从火边走回没有灯的家 | 黄昏不在守光判断里；吸热火坑离营地 45 格 | 黄昏或夜里、身上没灯、站在有燃料的固定光源里、而家里没有时，不选 `return_home`（`KeepDuskLight`） | `unit/darkness.lua` |
| 守在火边，火半夜烧完 | 夜前准备只算回家的光，不算火堆整夜的燃料 | 夜里唯一的光是火堆时，库存目标保持够烧一夜的木头（原版夜长×燃烧速率÷木头燃料值，+1，最多 6）`wicker_night_fuel.lua` | `unit/night_fuel.lua` |
| plant-demon 第 170 天饿死 | 巨鹿睡在家附近 9 天（没有玩家时原版会让它休眠，既不拆家也不离开），撤离时只吃随身食物，吃完不再找 | 撤离期间饥饿偏低且身上没吃的：在撤离点 30 格内采浆果、胡萝卜、蘑菇或捡地上的食物，路线不靠近巨兽、不走夜路 `wicker_raid_food.lua` | `unit/raid_food.lua` |
| fresh-dev 第 1 天就出远门 | 月线 C001 要找月岛碎片，探索不看口粮 | 胃里加随身食物不够撑 3/4 天就不探索 `wicker_explore.lua` | — |
| fresh-dev 原地卡 1.5 天饿死 | 长路线搜索每步"到达"自己脚下，`FIND_ROUTE` 与 `FOLLOW_COAST` 交替完成，卡住检测看不到 | 连续 20 步没挪动半格就以"陆路没有进展"失败并清掉路线 `robot/actuator.lua`（最后一轮触发 53 次） | 实机 |
| summer 断言停服 | worker 报告已执行但没有原生步骤时直接返回，任务切换一直挂起 | 状态机 `Commit()` 确认切换 `wicker_task_state.lua`、`wicker_brain.lua` | `unit/task_commit.lua` |
| 新开局种子被当零食 | 家里没农田时种子算普通食物 | 正准备开田时也保留种子 `wicker_ingredients.lua` | `unit/emergency_food.lua` |

另加两行诊断：`[Wickerbot] NIGHT_HOLD`（夜里在光里却没守住时，附近每个火堆的燃烧、燃料和半径），`[Wickerbot] FIELD_EXPAND`（开田判断变化）。

### 7.4 仍未解决 / Still open

1. **新开局缺粮（fresh-dev 6–9 天饿死，summer 修好夜晚后第 8.1 天饿死）**：她靠门口的多汁浆果和胡萝卜一天天过，没有存粮、种子和田。`FIELD_EXPAND` 显示开田在“攒园艺锄材料”和“饿了先找吃的”之间来回切换，一直开不成，种子也没有来源。新开局需要成体系的食物来源：捕鸟拿种子、陷阱、钓鱼、晾肉、做饭。
2. **summer 夜火燃料**：家里箱子有 295 根木头，但夜里的光是 45 格外的吸热火坑，库存目标只看家里的数量，不会把木头带到火边。最后一轮她挨过一次黑暗伤害但撑过了夜晚，死因变成饥饿。
3. **spring 淋雨冻死**：黄昏前"浑身湿透、正在变冷"的准备任务被吃饭、收纳、种田反复打断，最后 `survive_cold` 无可执行动作（身上有 8 个松果、5 支火把）。
4. **验收集未运行**：开发集的 fresh-dev 还活不过 10 天，现在跑验收只会测出已知的失败，所以没有跑。验收工具已就绪：`python3 playtest/train.py start @acceptance --days 100 --speed 16 --parallel 2 --fresh --until-death --approve`，然后 `python3 playtest/acceptance.py training/runs/<run>`。

## 8. E05 开局：探图、选址、建家 / E05 opening: scout, choose a site, build

2026-12-17。第 7 节的新世界是我在绚丽之门旁放好入门基地再召唤奶奶，用户指出这不像真人开局：真人会先探图，再选地方建家。这一做法撤回，三个带基地的世界保留在开发集，验收集换成无基地的 wild-a、wild-b。

The day-1 worlds of section 7 came with a starter base I placed beside the Florid Postern. A real player scouts first and then chooses where to build, so that shortcut is withdrawn. The worlds with a base stay in the development set; the acceptance set is now wild-a and wild-b, which have no base.

### 8.1 攻略里的开局 / The opening in the guides

参考 wiki.gg《Surviving the first month》《Surviving in a New Server》《Beginner's Guide for staying alive》和 BisectHosting 的建家指南：

- 第 1 天：捡草、树枝、燧石，先做斧头，有 3 块燧石就再做镐子；天黑前就地生营火。
- 第 2–3 天：沿海岸和陆地边缘探图，带火把，夜里在哪里就在哪里扎营。探图要找牛群、沼泽、石头区、有青蛙的池塘，最好找到猪王。
- 第 5–7 天定家：选在道路交叉口、多种生物群落交界，附近要有浆果、兔子洞、池塘、石头；牛群或猪村在一屏外（满月时猪人会变疯猪）；避开海象营地、洞口。
- 先建火坑，再建烹饪锅和科学机器，然后是木箱、晾肉架、鸟笼，最后才是农田。

### 8.2 实现 / Implementation

| 部分 Part | 做法 How |
|---|---|
| 进入开局 | 召唤点 20 格内少于两件基地建筑（火坑、科学机器、锅、箱子、冰箱、晾肉架等）。在玩家家里召唤时行为不变。 |
| 侦察 | 走前沿探索（E06）。每 2 秒按 32 格的地图格子记下所见：食物、材料、石头、金矿、牛群、猪屋、猪王和危险。站在格子中央附近时，用眼前所见更新该格（挖完的石头区会归零）。黄昏离家 30 格以外就把家挪到脚下，当晚就地扎营。 |
| 选址 | `robot/site_survey`：40 格内的食物和材料加分，90 格内的牛群、猪屋、猪王和石头加分，危险按半径扣分，猪屋 12 格内扣分，离出生点每 40 格扣 1 分。附近食物至少 4 才算候选；第 5 天之前还要求 90 格内至少 4 块石头或金矿。第 2 天起见过 30 格就可以定，最晚第 5 天。 |
| 建家 | 家搬到选定地点后按顺序建：火坑、科学机器、木箱、烹饪锅、晾肉架。下一件建筑缺的原料作为库存目标交给普通资源家务。建家期间资源搜索半径从 72 扩到 128；矿物 240 秒没增加，就去侦察时记下的石头区，每个区每天去一次，走不到的区 3 天内不再去。 |
| 开局工具包 | 没有斧头或镐子时，先在 16 格内捡燧石、采树枝和草，凑够就做。 |
| 放置许可 | 她自己只放营火的规则不变；只有开局的这 5 件建筑在开局时可以放，每件照常请求持书人许可。 |

### 8.3 跑出来的问题 / Problems the runs found

| 现象 Symptom | 原因 Cause | 修复 Fix |
|---|---|---|
| 无基地世界上开局根本没启动 | 训练召唤脚本把世界生成的"废弃营地"（一口锅加食谱卡）当玩家营地 | 召唤脚本和开局判断都要求两件以上基地建筑 |
| 定址后 5 天没放下火坑，"新家需要木头"905 次 | 收木头的计划以存进箱子收尾，新家没有箱子，于是永远"不可用" | 家里没有任何储物时以背包为库存（`unit/supply_pack.lua`） |
| 反复做了 7 把斧头 | 背包满时"把收获带回家"把斧头丢在新家地上 | 新家还没有箱子时工具都留在身上（`unit/item_use.lua`） |
| 同 4 块石头试了 113 次 | 石头在水对面，"找不到陆路"每次只冷却 16 秒 | 同一目标每失败一次冷却加倍，最长一个游戏日 |
| 石头停在 6/12 好几天 | 近处石头挖完，资源家务只搜家周围 72 格 | 建家期间搜索 128 格，并主动去侦察时记下的石头区 |
| 饥饿时花大量时间随机乱走 | 找吃的每次随机走 16 格 | 先走去侦察时见过、两天内没去过的浆果和胡萝卜地 |
| 第一次选址附近只有两块石头 | 侦察 2 天只在出生点附近，每天要赶回出生点 | 石头权重提高，要求附近有石头；侦察时就地扎营 |

### 8.4 结果 / Result

```bash
python3 tools/generate_world.py wild-dev
python3 playtest/train.py start wild-dev --days 20 --speed 16 --parallel 1 --fresh --until-death --approve
```

`20261217-152013-lz55_ux3`，wild-dev（第 1 天，秋，无基地），开发集试验，持书人自动批准制作：

| 天 Day | 事件 Event |
|---|---|
| 1–2 | 捡燧石、采树枝，做出镐子和斧头 |
| 3 | 黄昏在 (24,-64) 就地扎营 |
| 4 | 见过 63 格后在 (48,-16) 选址：食物 9、石头 7，有浆果、树、金矿、树苗、石头和猪屋；旁边有触手，扣 40 分 |
| 5 | 火坑 |
| 14 | 科学机器（最后一块石头花了 9 天） |
| 15 | 木箱 |
| 20 | 仍在为烹饪锅攒石头（4/9）和木炭（0/6）；活满 20 天，饥饿掉血 38 |

此前带入门基地的 fresh-dev 在第 6–9 天饿死。

### 8.5 仍未解决 / Still open

1. 食物仍然只靠采集，期间饥饿掉血。陷阱、钓鱼、烹饪锅料理还没纳入开局。
2. 只有满足食物和石头的硬条件时才挑分数最高的地点，所以这次选到了触手旁边。危险需要一条硬门槛。
3. 石头稀少的地图上，科学机器拖到第 14 天。
4. 验收集 wild-a、wild-b 还没跑。

## 9. E05 第三轮：卡死、黄昏和理智 / E05 third pass: stalls, dusk and sanity

2026-12-18 至 12-19。开发集 fresh-dev、wild-dev 各三份，16 倍速，活到死为止，世界保持唤醒。验收集没有跑。

### 9.1 结果 / Results

存活天数（三份）：

| 运行 | 代码 | fresh-dev | wild-dev |
| --- | --- | --- | --- |
| `20261218-024255-js9vnlb0` | 改动前 | 8.3 / 8.4 / 4.8 | 20.2 / 21.7 / 22.2 |
| `20261218-193649-1yo35s1b` | 修 1–3 | 9.5 / 9.3 / 8.0 | 18.4 / 19.0 / 17.0 |
| `20261218-195724-4n325i5r` | 修 1–6 | 9.2 / 9.3 / 8.0 | 7.3 / 21.9 / 20.7 |
| `20261219-175950-nrwjl3st` | 加黄昏觅食 | 8.1 / 8.8 / 9.2 | 服务器崩溃（见 9.3） |
| `20261219-180644-s1swn87d` | 全部改动 | 10.1 / 10.1 / 8.7 | 20.2 / 13.1 / 20.4 |

- fresh-dev 三局平均从 7.2 天到 9.6 天，其中一半来自第 4.8 天那种卡死的局没有了。三局仍然全部饿死。
- wild-dev 没有变化。死因是暗影怪（理智归零后）和饥饿。
- 每天吃进的饥饿值没有变：fresh-dev 52–58，wild-dev 62–70，需要 75。
- 每个配置只有三份，同一张图前后两轮能差十几天（wild-dev-01：20.2、18.4、7.3、20.2），所以 1–2 天的差别不能算结论。

### 9.2 找到的原因和修复 / Causes found and fixed

| # | 现象（试跑记录） | 原因 | 修复 |
| --- | --- | --- | --- |
| 1 | fresh-dev-03 第 4 天饿死，回家任务占白天 27%，其中 91% 没在动；同一条 40 步长路线反复算出 200 次 | 长路线第一步走不通时只丢弃路线重算，重算结果一样 | `wicker_long_route`：起点只取她脚下能直接走到的格点；走不通的那一步记入避让表再搜；连续 5 次失败按不可达处理（`wicker_land_navigation`） |
| 2 | fresh-dev-01 第 6 天有 0.7 天在离家 85 格处来回走了 263 步 | 脱险后回家只走经过威胁检查的短腿，绕不过去就一直试 | `wicker_retreat`：连续 20 秒离家距离没有缩短 4 格就结束这次回家，交给普通回家任务走长路线 |
| 3 | 生怪物肉一次吃掉 20 生命；wild-dev-01 有一局因此掉了 100 生命 | 烤制只挑"安全食物"，烤熟的怪物肉不算安全，所以从不烤 | `wicker_roasting.Lessen`：有火就先烤熟再留着吃（3 生命）。第一版只在快饿死时才烤，那时是白天没有火，一次也没触发；改成只要该吃饭且身边有火就烤（夜里守火时）。最后一轮触发 3 次 |
| 4 | 背着 9–11 个生绿蘑菇过了九个夜晚的火堆，理智掉到 0 | 只要饥饿低于 70% 就不提理智恢复；吃不饱的她几乎总是低于 70% | `wicker_decision`、`robot/tasks`：饥饿不紧急（40% 以上）时照常恢复理智。同一轮次对比，第 12 天理智从 31–45 升到 104–117（两局） |
| 5 | 理智低、附近没有花和蘑菇时，白天三成时间站着 | 保留中的家务目标换了，不再算"继续"，其余家务又不是它的前置 | `robot/planning`：保留中的家务自己始终可以继续 |
| 6 | 黄昏 1440 秒里有约 700 秒饿着不动 | 黄昏只有快饿死（26% 以下）才出门找吃的，搜索步还限定白天 | `wicker_foraging`、`robot/observation`：黄昏照常采集、搜索和存粮，回程预算保证天黑前到家，另留 45 秒。fresh-dev 黄昏空闲从 70–80% 降到 33–43% |
| 7 | 饥饿 50–70% 时既不存粮也不搜索 | 存粮只在"不饿"时做，搜索只在确认断粮后做 | 这一档也做存粮 |
| 8 | 存粮时视野里没有食物就干等 | 只看眼前 | 预测将断粮时走去见过的浆果或胡萝卜点；被预算拒绝的点 60 秒后重新评估（原来当作去过，屏蔽两天） |

新增观测：饿着却没有觅食计划时，决策追踪的 `perception.forageBlocked` 写明原因（超出搜索范围、白天不够、路上有威胁等）。原因 6 就是靠它找到的。

撤回的一项：曾加过"生绿蘑菇会把她吃疯时先不吃"。它和已有的断粮规则冲突，而且只是拿 60 生命换 50 秒，已删除。

### 9.3 试跑发现的崩溃 / Crash found by the runs

`20261219-175950-nrwjl3st` 的三局 wild-dev 在第 2–4 天服务器停止：`robot/task_inputs.lua:48`，`table.concat` 遇到 nil。E11 的旅行步骤让采荧光果行程等口粮，行程目标没有口粮种类字段。已加兜底和单测 `unit/task_inputs_rations.lua`，下一轮无报错。

### 9.4 仍未解决 / Still open

1. **家附近的食物不够吃。** 最后一轮 fresh-dev-03 的觅食步骤里，搜索 281 步，采到 22 次、捡到 19 次。时间已经用上了，地里没有东西。需要陷阱、农田、锅料理或搬家，光靠多采补不上。
2. **理智每天净掉约 20。** 花环和花只能推迟几天。野外三局在第 11–15 天归零，随后被暗影怪打死。饿到紧急时仍然会生吃绿蘑菇（一次 −50）。
3. **蹲蜘蛛巢。** 白天巢外没有蜘蛛时她会饿着在巢边等（改动前的记录里也有）。
4. **第 2 天就准备下洞。** E11 的月线旅行步骤在没有基地、没有存粮时就开始打包口粮，目前因为没有口粮而搁置，没有造成死亡，但时机不对。
5. 第 7 节和第 8 节列出的问题都还在。验收集 wild-a、wild-b 没有跑。

<a id="solo-100"></a>
## 10. 从周期 0 独立生存 / Solo survival from cycle zero

本轮以离线玩家实体在传送门开局，无基地、无额外补给、无客户端、无持书人指令或代批。用原版状态图、伤害和死亡，独立角色只在隔离服且没有玩家和订单时自行决定制作。游戏显示第 1 天对应周期 0。原始地图已经过了约 0.28 天，按第一条存活采样之后的完整时长计数。试验命令和验收命令见 [playtest README](../../playtest/README.md)。本节数字来源为各局 Master.log、Master.trace.jsonl、samples.jsonl 和批次 code.json。

Each wild-dev pair starts from the same original save. These are development observations. Certification requires both untouched acceptance worlds on a single frozen build, with at least 48,000 simulated seconds and 100 elapsed calendar days alive from the first player sample.

| 开发批次及副本 | 首次拾金 | 火坑 | 科学机器 | 箱子 | 存活天数与死因 |
| --- | --- | --- | --- | --- | --- |
| 20261219-224321-vemzfh04 / 01 | 无 | 8 | 无 | 无 | 18.78，恐怖尖喙 |
| 20261219-224321-vemzfh04 / 02 | 5 | 5 | 6 | 6 | 19.27，恐怖尖喙 |
| 20261219-225718-4cb4u67j / 01 | 6 | 6 | 7 | 7 | 21.32，冻死 |
| 20261219-225718-4cb4u67j / 02 | 7 | 7 | 8 | 8 | 21.19，冻死 |

第一批冻结哈希 `c04a2f07dbc3f79260bd36a2375336f811ecc4a0ac150fb47811b506624ba1f6`。01 有镐，只有普通石矿的做工回执，反复选到无法步行抵达的石头。02 先拾金再付火坑用料。两局死亡时理智均为零，02 另因生吃两块怪物肉损失 40 点生命。

第二批冻结哈希 `2e353a523898a89db53949e91ace922b86398f19270a3affa762d60d60171abc`。加入当前矿物需求停滞后的有限探索、已观察前沿退场、按配方预测蛛丝需求、黄昏狩猎时间预算和存粮路线范围复核。两局同一住址，样本量不足以归因。01 的整理任务 833 至少连续完成 162 次斧头入箱，建家任务反复取回。另有一次点火被白天收火把打断。02 在第 7 天白天每分钟持续掉约 6 点理智，黄昏掉约 11 点。原版湿装备惩罚与额外损失吻合，尚缺单件装备实测。

两局均在游戏显示第 22 天黄昏冻死，理智均为 0，饥饿分别为 12.71 和 3.73。01 的最后动作是 WET_COLD_RETURN，02 死亡时没有执行动作。两局均已结束，未跑验收集。

Both replicas died of cold at dusk on day 22 after 21.32 and 21.19 elapsed days. Neither acceptance world was run.

后续工作树已将工具保留接到工作能力需求，点火期间保留使用中的火把。固定住址和永久火坑已能启动农田规划，未定居时暂停自主洞穴备货。追加穿戴效果采样、安全收纳和远处摘花往返检查。另补入黄昏理智损耗预测、紧急取燃料和工具耐久预算。上述改动不在第二批冻结副本中，需新局核对。
