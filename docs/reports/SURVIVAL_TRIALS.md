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

| 文件 File | 改动 Change | 测试 Test |
|---|---|---|
| `wicker_decision.lua` | 饿时收自家熟作物与觅食同级；家里已有的肥料与照料同级 / hungry harvest ranks with foraging; fertilizer at home ranks with field care | `playtest/unit/core.lua` |
| `wicker_meals.lua`, `wicker_farm.lua` | 有农田时保留作物种子 / keep crop seed while the home has farmland | `playtest/unit/emergency_food.lua` |
| `playtest/training/observe.lua` | 每日农田与存粮普查，记录箱子离她多远、算不算家里、能不能吃 / daily farm and pantry census with container distance, home flag and edibility | — |

