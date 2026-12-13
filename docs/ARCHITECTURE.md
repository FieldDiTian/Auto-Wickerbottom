# Autonomous Wickerbottom 机器人架构 / Robot Architecture

本文说明奶奶在服务器端怎样感知、决策、执行和学习。指南界面（书、圆环、纸条）没有改动。

This document describes how Wickerbottom senses, decides, acts and learns on the server. The Guide UI (book, ring, paper) is unchanged.

## 分层 / Layers

```
 Guide (book · ring · paper) ──RPC──► Command layer      wicker_player_orders.lua  (FIFO queue, pre-empt)
                                            │
 Perception ── vitals · danger · home ──►  Planner         wicker_decision.lua      (utility rank, precedence)
      ▲                                     │              robot/governor.lua       (when to re-plan)
      │        Homeostasis ◄── vitals ──────┤              robot/homeostasis.lua    (drives, safety envelope)
      │             │                       ▼
      └── outcomes ─┴──────────────►  Executive            wicker_brain.lua         (native BufferedActions)
                                            │
                                       Learning            robot/learning.lua + components/wicker_experience
```

| 层 / Layer | 文件 / Files | 作用 / Role |
|---|---|---|
| 定位 Localization | `wicker_land_navigation.lua`, `wicker_storage.lua`, `wicker_survivor` | 家的锚点、离家距离、可走地面（带缓存）。Home anchor, distance home, walkable ground (cached). |
| 感知 Perception | `robot/perception.lua`, `robot/vitals.lua`, `wicker_housework.lua` | 本体状态、装备账本、家里库存。库存和地形变化时才重算。Body state, gear ledger, home stock; recomputed only when stock or terrain changes. |
| 下层控制 Lower controller | `robot/effects.lua`, `robot/homeostasis.lua` | 把各项数值变成"驱动力"，处理组合情况，给出安全包络。Turns each variable into a drive, handles combinations, defines the safety envelope. |
| 规划 Planning | `wicker_decision.lua`, `wicker_task_state.lua`, `robot/governor.lua` | 家务清单、排序、阻塞和重试；调度器决定何时需要重新规划。To-do list, ranking, blocking and retry; the governor decides when a new plan is needed. |
| 控制 Control | `wicker_brain.lua`, `wicker_*` skill modules | 每项技能都用原版动作（BufferedAction / playercontroller）。Every skill uses native actions. |
| 指令 Commands | `wicker_player_orders.lua`, `wicker_command_*.lua` | 持书人的指令队列。Guide holder's order queue. |
| 学习 Learning | `robot/learning.lua`, `components/wicker_experience.lua` | 危险地图、指令耗时、任务成功率。Hazard map, order durations, task success rates. |

## 仲裁顺序 / Arbitration order

从高到低 / Highest first:

1. **安全反射 / Safety reflex**：`Homeostasis` 的 `override`。起火、黑暗、亮茄，冷热伤害且生命低于一半，生命低于 35% 时被追或被围，或预计 20 秒内死亡。这时直接执行生存技能，连玩家指令也会暂停，脱险后自动恢复。
   Lethal danger pauses even player orders. She resumes them when the danger passes.
2. **抢占指令 / Pre-empting commands**：移动到指定点（`force_move`，优先级 8）、上线/下线（直接由 `wicker_shard_travel` 处理）。
   Force-move (precedence 8) and online/offline (handled directly by shard travel).
3. **排队指令 / Queued commands**：持书人的指令按先后执行（优先级 7），最多排 6 条。
   The Guide holder's orders run first-in, first-out (precedence 7), up to 6 queued.
4. **生存驱动 / Survival drives**：吃饭、治疗、理智、取暖、降温（优先级 3–6）。取暖降温随时可以插进指令中间；驱动力达到 0.75 时，吃饭、采集食物和治疗也可以。
   Eating, healing, sanity, warming, cooling (precedence 3–6). Warming and cooling may always interrupt an order; at urgency 0.75 or higher, eating, foraging and healing may too.
5. **家务 / Home agenda**：其余家务按效用排序（优先级 0）。
   Everything else, ranked by utility (precedence 0).

## 指令队列 / Command queue

- 同一个持书人再下指令：排到队尾，回复"已排队 (n)"。A new order from the same holder joins the end of the queue.
- 换了持书人：旧持书人的排队指令作废，新指令插到最前。A different holder's order clears the old holder's queue and goes first.
- 第一次"取消"结束当前指令；当前指令正在收尾时再按"取消"，撤回最新排队的那条。The first cancel ends the current order; a second cancel during wrap-up withdraws the newest queued one.
- "状态"会显示当前指令、排队数量、预计耗时（来自学习层）和生命、饥饿、理智、体温、潮湿。Status shows the current order, queue size, learned ETAs and vitals.
- 队列随存档保存。旧存档里的 `nextOrder` 会自动迁移到队首。The queue is saved; a legacy `nextOrder` migrates to the front.

## 下层控制 / Lower controller

`robot/vitals.lua` 每秒读取 / reads every second:

- 生命、饥饿、理智、潮湿、体温：数值、上限、百分比和变化率（指数平均，忽略突变）。Health, hunger, sanity, wetness and temperature: value, max, percent and rate (EMA, ignoring jumps).
- 环境温度、保暖/隔热、移动速度、伤害、淘气值（每 30 秒读一次）、光照、时段、季节、下雨、骑乘。Ambient temperature, insulation, speed, damage, naughtiness (every 30 s), light, phase, season, rain, mount.
- 装备账本：身上和背包里每件物品的耐久、伤害、护甲、冬夏保暖、防水、速度、理智加成、发热。只在装备或物品变动时刷新，最长 20 秒。Gear ledger for worn and carried items, refreshed on equip/item events or every 20 s.

`robot/homeostasis.lua` 把每个数值变成 0–1 的驱动力，再结合"到临界点的剩余时间"（120 秒视野）。组合规则 / Combination rules:

| 组合 / Combination | 处理 / Effect |
|---|---|
| 冷 + 湿 Cold + wet | 冷驱动乘以 (1+潮湿) |
| 热 + 湿 Hot + wet | 热驱动降低（湿身帮助降温）|
| 饥饿见底 Starving | 生命驱动至少 0.8 |
| 夜晚 + 理智低 Night + low sanity | 理智驱动 +0.2 |
| 生命 < 35% + 有威胁 | 生命驱动 = 1 |
| 离家远 + 饿 Far from home + hungry | 饥饿驱动 +0.25 |
| 半血以下 + 冷热掉血 | 生命驱动至少 0.85 |
| 淘气值接近坎普斯 Near Krampus | 停止非必要的捕杀（鸟）|

`robot/effects.lua` 是知识表：每个数值往上或往下，可以用哪些已有技能。
`robot/effects.lua` is the knowledge table that maps each variable and direction to the existing skills that change it.

## 规划调度 / Governor

旧版每秒都完整扫描家里一次。现在 `robot/governor.lua` 只在以下情况重新规划：

The old brain rescanned the whole home every second. The governor now re-plans only when:

- 背包、箱子、装备有变化，挨打，下了新指令，开始冻伤或过热，昼夜/下雨/季节变化；Inventory, chest or equipment changes, damage, new orders, freezing or overheating, and phase, rain or season changes.
- 有危险、正在逃跑或战斗、有正在执行的任务；Danger, flight or combat, or a running task.
- 驱动力等级改变；A drive changes band.
- 空闲时按 1、2、4、8 秒退避，最迟到被阻塞任务的重试时间。When idle, back-off of 1, 2, 4 and 8 s, capped at the next blocked task's retry time.

## 学习层 / Learning node

保存在 `wicker_experience` 组件里，随世界存档 / Stored in the `wicker_experience` component and saved with the world:

- **危险地图 / Hazard map**：16×16 格子，挨打和死亡的位置会累积权重，3 天半衰。危险格子里的家务目标会加成本。A 16-unit grid; hits and deaths add weight with a 3-day half-life. Chore targets in dangerous cells cost more.
- **指令耗时 / Order ETA**：每种指令的平均完成时间，显示在状态里。Average time per order kind, shown in status.
- **任务结果 / Task outcomes**：按任务和季节统计成功率。Success rate per task and season.
- 原有的 `wicker_experience` 继续记录耗时、失败和照明使用。The existing per-key duration, failure and light-use records are kept.

学习层只调整成本和提示，不会绕过安全规则。Learning only adjusts costs and hints; it never overrides the safety rules.

## 决策与任务状态 / Decisions and task state

普通世界和隔离家园都通过同一个入口选择任务。每次决策读取角色属性、危险、库存、设施和目标。估计一件家务能否做完并安全返回，再用紧迫性和耗时排序。已有任务有小幅优先权。遇袭或进入饥饿等更紧急状况时可以中断。等待一锅蒸树枝时，其他可做的任务继续运行。[决策机](../autonomous_wickerbottom/scripts/wicker_decision.lua)

任务分别记录准备、前往、交互、等待确认和结算。原版动作通过后，取料要看到库存增加，喂牛要看到牛的饱食度提高。遇到目标消失或动作超时会重新观察，暂缓受影响的任务。重载同一世界后从角色、库存和锅的现状继续。[状态机](../autonomous_wickerbottom/scripts/wicker_task_state.lua) · [原版动作调度](../autonomous_wickerbottom/scripts/wicker_brain.lua)

锅在煮、书的效果尚未出现或交易回报还没掉落时，等待中的任务保留已确认步骤，老奶奶可以去做别的家务。熟锅状态、背包或目标改变会唤醒相应任务。普通交互寻路受阻时，最多换两次站位。状态查询还会显示正在等什么、最近确认的动作和当前目标。

一段家务动作结束后，她可以先检查紧急任务的条件。检查发现锅仍被占时，原任务保留已确认的步骤；真正开始进食、撤退或取料才会交出控制。家里缺饭时，她会使用点着的营火烤一份有益的食材，也会在饱食和剩余日照允许时外出觅食。隔离服的一次同局场景里，锅正煮蒸树枝，她采了距临时营地 34 单位的浆果丛，吃下刚摘的同一颗浆果，饱食增加 9.38。

An unavailable kitchen leaves the current chore's checkpoint intact. During the dedicated-server foraging scenario, Wickerbottom picked and ate the same berry in 7.5 seconds. 同局记录 / Session log

Both game modes use the same scheduler. The world saves the bot, task checkpoints and the latest 128 task events. The server console command `dumptable(TheWorld.components.wicker_survivor:GetStatus())` shows the current task, state, action and phase. The component’s `history` records the reasons for selections and interruptions alongside confirmed steps.

队伍可在地表服务器控制台设置预留和补货目标。例如，下面两行会为队友留四个鸟蛋，把金块的补货目标设为十个。库存包括老奶奶的背包和石头火堆旁可用的共享容器。设置随世界存档保存。

In the surface server console, these settings reserve four eggs for the team and set the gold target to ten nuggets. They persist with the world.

```lua
TheWorld.components.wicker_hearth:SetReserve("bird_egg", 4)
TheWorld.components.wicker_hearth:SetTarget("goldnugget", 10)
```

运行 `python3 -B playtest/core_world.py` 可以在新建的隔离专用服重现取料中箱子被拆、锅在煮时重启、收锅时遇袭和所有锅被占时进食。这条脚本只启动本轮的专用服。Run the same command to reproduce these scenarios with the stock game server. 隔离服记录 / Server evidence

游戏里的交易使用原版给予和拾取。喂鸟前检查怪物肉新鲜度、预留量和笼中鸟种类；她记住亲眼遇到的猪王，出发换金前比较队伍储备、蛋的剩余时间、天色和往返耗时。支付与收取分别结算，金块直到实际进包才计入收益。交易记录

开发时查日常玩法可用 titkitty 的《主线引导手册》。本地创意工坊包里可直接读 `data/side.json` 的任务步骤、材料和完成条件。[主线引导手册（客户端版）](https://steamcommunity.com/sharedfiles/filedetails/?id=3825818675)

## 原版路径 / Stock game path

| 本机 `scripts.zip` 内的源码 / File inside the installed archive | 实现依据 / What it establishes |
|---|---|
| `scripts/prefabs/wickerbottom.lua`, `scripts/tuning.lua` | `MakePlayerCharacter("wickerbottom", …)`，原版属性、读书和生存模式初始物资。Stock character, stats, reader, and Survival supplies. |
| `scripts/prefabs/player_common.lua` | 原版实体加入 `AllPlayers`、具有 Network 和 `SGwilson`，并在 `setowner` 事件安装玩家控制组件。The stock entity joins `AllPlayers`, has a Network component and `SGwilson`, and adds player input components on `setowner`. |
| `scripts/networking.lua` | `SpawnNewPlayerOnServerFromSim` 接收引擎已创建的 GUID，运行初始物资和出生点逻辑。只有非空 `userid` 进入用户会话存档。The function receives an existing entity GUID, initializes stock supplies and placement, and serializes a user session only for a nonempty `userid`. |
| `scripts/components/playeractionpicker.lua`, `playercontroller.lua`, `locomotor.lua`, `scripts/stategraphs/SGwilson.lua`, `scripts/actions.lua` | 原版候选动作 → `PlayerController:DoAction` → locomotor → 动作及适用的状态图处理。Stock eligibility checks, controller, locomotion, actions, and state-graph handling. |

模组生成原版 prefab，挂上原版动作选择器与控制器，调用原版出生流程。它在出生前禁用该实体的休眠，因为零客户端时引擎会休眠实体并停止移动。它也在客户端完成自己的角色生成前暂缓同步机器人实体，避免客户端在 `TheWorld.net` 就绪前构造玩家角色。测试只把原版浆果、斧头和书放在地上。属性、装备、背包和动作结算由游戏处理。

The mod spawns the stock prefab, attaches the stock action picker and controller, and calls the stock Lua spawn callback. It disables engine sleep for this entity before spawn because the engine otherwise puts it to sleep on an empty server. It holds back the bot’s network replica while clients are loading and selecting their own characters, to keep the client from constructing a player before `TheWorld.net` exists. The test places stock berries, an axe, and a book on the ground. The game handles stats, inventory, equipment, and actions.

## 性能 / Performance

服务器在云上运行，所以重活都做了缓存或节流 / Built for a cloud server:

| 改动 / Change | 文件 / File |
|---|---|
| 空闲退避的规划调度 Governor with idle back-off | `robot/governor.lua` |
| 地面可走性缓存（5 秒，地形变化即失效）Footing cache (5 s, invalidated on terraform) | `wicker_land_navigation.lua` |
| 家中库存和合成库存按"库存版本"缓存 Stock memo keyed on stock version | `wicker_housework.lua`, `wicker_knowledge.lua` |
| 配方索引 60 秒或配方表变化时才重建 Recipe index rebuilt every 60 s or on registry change | `wicker_knowledge.lua` |
| 动作有效性检查：路线安全检查每 0.25 秒一次 Route-safety validation at most every 0.25 s | `wicker_brain.lua` |

测量方法见 `playtest/profile_world.py`（离线专用服务器，按指令数采样）。Measured with `playtest/profile_world.py` (offline dedicated server, instruction-count sampling).

同一测试家园、离线专用服务器、2 倍速运行 180 秒，单位是千条 Lua 指令。"第一轮"是架构重构，"第二轮"加上浇水和读书优化。
Same test home, offline dedicated server, 180 s at 2× speed; units are thousands of Lua instructions. "Pass 1" is the architecture refactor; "pass 2" adds the watering and book-planning work.

| 指标 / Metric | 重构前 / Before | 第一轮 / Pass 1 | 第二轮 / Pass 2 | 总变化 / Total |
|---|---:|---:|---:|---:|
| 奶奶大脑总量 Brain total | 722,880 | 313,774 | 248,572 | −66% |
| 每次思考平均 Mean per brain tick | 2,554 | 934 | 706 | −72% |
| 每次思考 p95 / 最大 p95 / max per tick | 3,857 / 10,682 | 3,395 / 7,360 | 2,902 / 5,478 | −25% / −49% |
| `TheSim:FindEntities` 调用 calls | 385,282 | 170,817 | 135,000 | −65% |
| `Map:IsPassableAtPoint` 调用 calls | 312,589 | 95,229 | 59,000 | −81% |

第二轮的做法 / Pass 2:

- 地洞检查：每帧每片区域只查一次 `groundhole`，判定方式与原版 `Map:IsPointNearHole` 相同；间距从原版函数的私有 upvalue 读取（`wicker_land_navigation.lua`，`Nav.NearHole`）。One `groundhole` query per frame and area, with the stock containment test; spacing is read from the stock function's private upvalue.
- 浇水：同一帧、同一库存版本的水源规划只算一次；"能否续水"的提示缓存 2 秒（`Water.Source`、`Water.RefillHint`）。Water-source plans are memoized per frame and stock version; refill hints are cached for 2 s.
- 读书：日常选书结果保留 3 秒，书不能读或遇到危险立即作废（`wicker_books.lua`）。Routine book choice is kept for 3 s and dropped at once when the book can't be read or danger appears.

剩下的约 6.2 万次 `map.lua:216` 调用来自游戏自身代码。The remaining ~62k `map.lua:216` calls come from the game's own code.

## 防卡死 / Livelock guards

- 任务机（`wicker_task_state.lua`）：同一任务 20 秒内失败 3 次且没有任何确认进展，就暂停 5 秒，之后每次翻倍，最长 60 秒；完成一次即清零。求生反射、强制移动、撤退恢复不受限制。A task that fails 3 times in 20 s without a confirmed step is held for 5 s, doubling to 60 s; a completion clears it. Survival reflexes, forced moves and retreat recovery are exempt.
- 家务耐心（`wicker_task_state.lua`）：已经开始的家务暂缓或失败后，最多占住她 40 秒；40 秒内没有新的确认进展，就放开占用，让她先做别的家务。该家务保留已确认的步骤，缺的东西到了再接着做；有新进展会重新计时。指南指令和求生任务不受影响。A started chore that is parked or failing holds her for at most 40 s without a confirmed step; then other chores may run. It keeps its confirmed steps and resumes when its inputs return; new progress restarts the clock. Guide orders and survival tasks are unaffected.
- 开石果批量（`wicker_stone_pantry.lua`）：盐盒低于一半时开一批，一次开家里现有整果的一半，最多 40 个加上已为做饭和疯猪预留的果肉数；盐盒没空位才提前收尾。A stone-fruit batch opens half the whole fruit at home, at most 40 plus flesh already set aside for meals and werepig trades, and ends early only when the salt boxes are full.
- 备战指令（`wicker_village_gear.lua`）：没有可取、可捡、可做的装备时等 60 秒，然后以已有装备完成（或说明缺什么而失败）；如果别的需要（遮阳伞、雨伞、灯）把武器换下 3 次，就算"装备已随身"完成，不再抢手。The battle order waits 60 s when nothing more can be fetched or made, then finishes with what is worn (or fails with a reason); after 3 hand-slot swaps with another need it finishes with the gear carried.
- 浇水照明：浇水时水壶占手，手持灯不算照明（`wicker_farm_water.lua`）。A hand lamp does not count as light for pouring, since the can takes the hand.
- 追击僵持：敌人 30 秒内既没打中她、也没靠近 2 格以上，就不再算"被追"（`wicker_survival.lua`）。A pursuer that neither hits nor closes in for 30 s no longer counts as a chase.
- 冷热伤害：生命低于 80% 时，取暖或降温可以打断指令，留够一次黑暗攻击（100）的余量。Freezing or overheating below 80% health interrupts an order, keeping a buffer for one darkness hit.
- 安全接管不来回切换：一旦为某种危险接管，就保持到该危险消失（`Homeostasis.Hold`）。Once safety takes over for a danger it holds until that danger is gone, so trend noise can't hand her back to an order mid-escape.
- 指令耐心：一条指令累计等待 120 秒仍迈不出一步（斧头坏了、没材料、没路），就带着原因结束，队列、吃饭和家务继续（`wicker_player_orders.lua`）。远征类指令有自己的计时。An order that waits 120 s in total without a step ends with its reason; expeditions keep their own clocks.
- 应急食物：掉理智的食物至少要换回一半数值的饥饿，除非饥饿低于 5%（例如格罗姆黏液 9 饥饿换 −50 理智，平时不吃）（`wicker_meals.lua`）。Emergency food that costs sanity must return at least half as much hunger unless she is below 5% hunger.

## 农田与口粮 / Farm and food

她只经营自己家已有的农田，不自己开垦新田。She works only the farmland her home already has; she never ploughs new beds herself.

- 饿的时候（饥饿低于 70%），收自家熟作物和出门觅食同级（第 3 级；低于 40% 时同为第 4 级），熟作物和它的种子不会烂在地里。When hungry, picking her own ripe crops ranks with foraging (tier 3, or tier 4 below 40%), so produce and its seed do not rot in the bed.
- 家里已有的肥料和浇水、照料同级（第 2 级）；需要到别处取肥料时仍排在最后（第 0 级）。原版里压力过高的作物不掉种子，土壤缺养分会让整块田断种。Fertilizer already at home ranks with field care (tier 2); fetching it from elsewhere stays last (tier 0). In vanilla a highly stressed crop drops no seed, so starved soil ends a bed's replanting.
- 作物种子（`seeds`、`*_seeds`）不算零食，也不带作口粮；饥饿低于 5% 时才会吃。烤种子照常是食物。Crop seed is neither a snack nor a ration; she eats it only below 5% hunger. Roasted seeds are ordinary food.

## 做饭 / Cooking

做饭的每个场景都用同一套模块。Every cooking case goes through the same modules:

| 模块 / Module | 作用 / Role |
|---|---|
| `wicker_recipe_oracle.lua` | 用原版 `GetCandidateRecipes` 算四样食材能出什么，结果按「锅 + 排序后的四个名字」记住。The game's own recipe tests, remembered per cooker and sorted four names. |
| `wicker_ingredient_price.lua` | 食材价格 = 生吃价值（饱食 + 生命 + 一半理智，最低 3，树枝和冰按 10）× 新鲜度 × 稀缺度；成品价值按同一尺度算，一锅总价不能超过成品价值的 2 倍。Unit price and dish worth on one scale; a pot may cost at most twice what it makes. |
| `wicker_cook_solver.lua` | 把食材按价格排序，用小根堆按四样总价从低到高枚举，第一组合格的就是最便宜的做法。每帧最多算 300 组新组合，查表命中不计；单道菜最多走 8000 组。多锅时按优先级轮流分配。Cheapest-first search over four-ingredient multisets, a shared 300-new-evaluations-per-frame budget, round-robin pots. |
| `wicker_cooking.lua` | 决定为谁做：她自己（她的菜单，空菜单时挑最便宜的有用菜）、玩家的菜单（先留出她两顿）、出门干粮、石果缺口；统一执行「取料 → 装锅 → 开煮」。Who the pot is for, and the shared gather → fill → start job. |
| `wicker_kitchen.lua` | 装锅时复核实际四格，记录每锅的收据，打断和重新进图后据此恢复。Fills the pot, rechecks the real four slots, keeps receipts for recovery. |
| `wicker_command_cook.lua` | 玩家下令做饭：收熟锅、入冰箱、排下一轮。The player's cook order. |

喂牛的蒸树枝和火龙果派是固定配方，仍由 `wicker_beefalo_feed.lua` 和 `wicker_dragonpie.lua` 直接装锅，共用 `wicker_kitchen.lua` 的装锅和收据。Steamed twigs and dragonpie are fixed recipes and still fill pots through the shared kitchen.

## 物品面板 / Inventory panel

右键奶奶打开 `scripts/widgets/wicker_pack_panel.lua`。它挂在 HUD 的箱子层（`controls.containerroot`），不是全屏窗口，所以游戏照常进行。中间是原版超级钓具箱的 3×5 底图，对应她的 15 格物品栏；左边是 3×1 箱子底图，放手、身、头三个装备位；右边用她所背背包自己的原版底图。物品格沿用原版的格子、悬停放大、堆叠数字、耐久百分比和新鲜度条。

Right-clicking her opens `scripts/widgets/wicker_pack_panel.lua` on the HUD's chest layer (`controls.containerroot`), not a full-screen window, so the game keeps running. The middle panel uses the vanilla Super Tackle Box 3×5 art for her 15 slots; the left uses the 3×1 chest art for hands, body and head; the right uses her backpack's own vanilla art. Slots reuse the vanilla frame, hover scale, stack count, durability percentage and freshness meter.

物品始终在服务器上。`scripts/wicker_pack.lua` 每 0.5 秒发一次快照（有变化才发），并用原版物品栏调用执行每次点击：鼠标空时拿起整组（Shift 直接进你的物品栏），鼠标有物品时放进、叠加或交换。点击带着玩家看到的物品 GUID，快照过期的点击不生效。装备位只读。

Items stay on the server. `scripts/wicker_pack.lua` sends a snapshot every 0.5 s when it changes and applies each click with native inventory calls: with an empty cursor, take the stack (Shift: straight into the player's inventory); with a cursor item, place, stack or swap. Each click carries the item GUID the player saw, so a click on a stale snapshot does nothing. Equipment slots are read-only.

## 生存试验 / Survival trials

```bash
python3 playtest/train.py start spring summer winter love-lxx --days 20 --speed 16 --parallel 4 --fresh --orders --until-death
python3 playtest/trial_report.py training/runs/<run>
```

- `--fresh` 从 `training/worlds` 的原始存档开始。`--fresh` starts from the original saves in `training/worlds`.
- `--orders` 让一个脚本化的持书人在开局 30 秒后下达 备战、砍树、开采、状态，45 秒后再下一次移动；只在离线专用集群里可用（`Orders.Scripted`）。`--orders` has a scripted Guide holder issue battle, chop, mine and status orders, then a move; offline dedicated clusters only.
- `playtest/training/observe.lua` 记录死亡原因、各类伤害、每日损失和指令变化；`trial_report.py` 汇总存活天数、任务完成/失败、死亡和指令执行情况。The observer logs deaths, damage by cause and order changes; `trial_report.py` summarises them.
- 试验结果和死因分析见 [SURVIVAL_TRIALS.md](SURVIVAL_TRIALS.md)。Results and death analysis: [SURVIVAL_TRIALS.md](SURVIVAL_TRIALS.md).

## 测试 / Tests

```bash
DST_SCRIPTS=/path/to/dst/scripts playtest/run_unit.sh
```

测试分类和试验命令见 [playtest/README.md](../playtest/README.md)。See [playtest/README.md](../playtest/README.md) for the test categories and trial commands.

`playtest/unit/robot_kernel.lua` 覆盖本体感知、驱动力、调度器、学习层和缓存；`playtest/unit/player_orders.lua` 覆盖指令队列。
`playtest/unit/robot_kernel.lua` covers vitals, drives, governor, learning and caches; `playtest/unit/player_orders.lua` covers the order queue.
