# Autonomous Wickerbottom 机器人架构 / Robot architecture

[文档目录 / Docs](README.md) · [12 张执行图与全部任务 / Logic atlas](ROBOT_LOGIC.md) · [故障复现与修复记录 / Findings and verification](reports/ARCHITECTURE_AUDIT.md)

遣散再召唤时，上一位奶奶的任务、候补指令、行程和锅具记录清空。重开同一世界或让同一角色重新上线时，保留玩家的明确指令和已确认进度。两条路径都会重新看周围的田地、库存和锅。任务列表由当前观察生成，旧的动作不会直接重放。

**Fresh summon or resume?** Dismissal clears resident-specific work. Restoring the same resident preserves explicit orders and confirmed progress. Both paths reassess the world and generate fresh candidates. A picked crop, an emptied chest or an occupied pot can change what happens next.

[仲裁 / Arbitration](#arbitration) · [存档 / Saves](#saves) · [新增任务 / Extensions](#extend) · [执行 / Controller](#controller) · [学习 / Learning](#learning) · [性能 / Performance](#performance) · [测试 / Tests](#tests)

<a id="layers"></a>
## 分层与数据所有权 / Layers and data ownership

以下路径相对于 `autonomous_wickerbottom/scripts/`。表中“拥有”指谁负责创建、更新和清除该数据。The owner controls a value’s lifetime. The worker can read shared state through the interfaces below.

| 层 / Layer | 入口与所有者 / Owner | 输入、输出和边界 / Contract |
|---|---|---|
| 世界与角色 / World | `components/wicker_survivor`, `wicker_hearth`, `wicker_shard_travel` 组件 | 角色、家、预留、订单、进度、跨分片交接。The server restores persistent records and rebinds entity references. |
| 玩家意图 / Commands | `wicker_player_orders`, `wicker_order_queue`, `wicker_move_state` | 校验请求，管理当前单、候补、待机、移动与赴点下线。Queue transitions are separate from task scheduling. |
| 感知 / Sensing | `robot/kernel`, `robot/vitals`, `robot/perception`, `wicker_stock` | 身体、近期趋势、装备、库存与变更事件。Reading cached counts never commits a transfer. |
| 仲裁 / Arbitration | `robot/homeostasis`, `robot/arbitration`, `robot/governor` | 本轮谁能下令、是否中断、是否重算。One verdict applies to continued actions, ranking and admission. |
| Boss 承诺 / Boss commitment | `robot/commitment`、`wicker_commitment_live`、`wicker_boss_commitment` | E01：开战前核对待办指令、补给、装备、时段和撤离路线。战斗中新指令进候补，强制移动和撤回立即生效，撤退线由剧本给出。胜利、撤离或死亡后交还候补。[设计说明](reports/commitment_041.md) / Once a scripted boss fight opens, new orders wait as candidates until it ends. |
| 观察 / Observation | `robot/observation`, `wicker_housework`, `robot/task_inputs` | 紧急或普通快照、候选目标和唤醒条件。The observation is valid for this pass only. |
| 知识 / Knowledge | `robot/rule`, `robot/knowledge`, `robot/causes`, `robot/guide_index` | 手册 ID 提供线索，配方与可见组件决定当前可用性。Only verified drops count toward stock. |
| 世界模型 / Scene | `robot/world`, `robot/atlas`, `robot/transition` | 区分背包、容器、在途、地面和预留。地图按存档与分片隔离。Search updates independent scalar copies. |
| 任务分解和搜索 / Search | `robot/goals`, `robot/schedule`, `robot/executive`, `robot/supply`, `robot/nutrition`, `robot/menu`, `robot/methods`, `robot/proposal`, `robot/htn`, `robot/goap` | 先查来源和权限，再用 HTN 展开可选方法，按成本从小到大搜索。Only the first step binds to a live worker. |
| 规划 / Planning | `robot/planning`, `wicker_decision`, `robot/tasks` | 估算、绑定、排序、准入与抢占。每个任务和别的任务不一样的地方都登记在 `robot/tasks`：优先级、指南期间能否开始、插队与打断、绑定对象、完成目标、未被提出时是否仍有效或该暂停、遇险时怎样处理手上的目标、唤醒签名。Produces choices without submitting game actions. |
| 任务状态 / Task state | `wicker_task_state` | 当前任务、暂停断点、等待、退避、步骤编号。Only a matching step token can report a result. |
| 调度与分派 / Execution | `wicker_brain`, `wicker_worker_dispatch` | 主循环协调各层，把入选任务交给对应技能。每个任务由谁执行、哪一步原版动作算完成，登记在 `wicker_worker_dispatch`。The worker owns its sequence, recovery and completion test. |
| 物资与动作 / Actions | `wicker_inventory`, `wicker_storage`, `wicker_native_actions`, `robot/actuator` | 区分库存操作与收纳策略。技能构造原版动作，执行层持有在途动作并复核效果。A confirmed step may still leave the job unfinished. |
| 战斗 / Combat | `wicker_combat_response`、`wicker_combat`、`wicker_combat_duel`、`wicker_combat_group`、`wicker_combat_movement`、`wicker_combat_targets`、`wicker_combat_gear` | `wicker_command_hunt` 按原版地皮选敌。讨伐登记地皮上的目标，驻守登记在地皮上锁定奶奶的敌人。`Combat.Work` 只选一次战术，等待和拒战都结束本轮。拒战后由 `wicker_retreat` 找路线。单挑、群战、协战与指令共用 20% 撤退线，承诺中的 Boss 按剧本撤退线。跟随与普通待机由 `wicker_combat_assist` 选协战目标。 / Tile orders select targets. Combat chooses one tactic per decision. Retreat handles routing. Movement reads actual run speed after equipment changes. |
| 物品归属 / Claims | `wicker_pig_claims`, `wicker_order_delivery` | 投料、产物和战利品按实际掉落和堆叠归属。库存核对转出与转入数量，交付模块复核当前订单再记账。Only the active order receives credit after a verified transfer. |
| 植物分类 / Plants | `wicker_garden` | 采收、挖掘、补肥和收纳共用植物与肥料分类。Orchard reach is 40 units. Berry fertilization retains its 48-unit reach. |
| 经验 / Feedback | `robot/estimates`, `wicker_history`, `robot/learning`, `components/wicker_experience` | 世界保存有上限的统计。Prediction may change costs, never safety or ownership. |

**每轮调用顺序 / Tick order**

1. `Brain.Step → Survival.Danger → Encounter.Observe → Kernel.Sense → Arbitration.Resolve`。先判断安全和指令，再决定是否沿用当前动作。An active veto forces a fresh decision.
2. `Observation.Build → Planning.Rank → Actuator.UpdateStep → Planning.Sequence`。上一动作的结果先核实，再决定谁能接手。The new candidates provide the context for checking the previous result.
3. `Schedule.Next → Machine.Consider → Dispatch.Run → worker.Work`。家务与指南执行器使用同一个工作上下文。The worker chooses a step, a wait or an explicit terminal result.
4. `wicker_native_actions → Actuator.Submit → DST → Machine.Result`。在已打开的箱子里即时转移、锅具开煮和已由建造菜单提交的动作另有确认路径。See diagrams 09–11 for native callbacks, direct transfers and interruptions.

### 领域如何拆分复杂任务 / Domain methods

| 目标 | 观测和分解 | 确认与重算 |
| --- | --- | --- |
| 补木、指定区作业 | `supply`、`worksite` 比较落地物、工作量、工具耐久和缺料。相同工具、相同产出的路线保留耗时、风险和磨损间的取舍 | `fabrication` 选择可用配方，`timber` 重扫树桩和实物，`haul` 确认箱内增量 |
| 备餐和交付 | `menu` 逐轮分配菜品、等价配料与炉具，`nutrition` 比较换蛋、取物、炉具和配方，`kitchen` 核对跨箱取料次序和每口锅，`provisions` 按返程时可食用份量选口粮 | `exchange` 逐次核对付款与拾取，`pot_receipt` 跟踪锅和菜，付款前改道不记交易 |
| 田地、书和动物 | `cultivation` 比较可行的普通和巨型排布，`field` 比较种子与地块并分拆工具、浇水和养分，`reading` 选择书、施法点与归架位置，`husbandry` 选择牛、饲料和出入口 | 按实际土壤、耐久、饱食和门状态收尾。中断后重查原目标及剩余步骤 |
| 出行和生产 | `expedition` 比较可达船只、洞口、采点和返程，`manure` 比较可带回的批量并保留已付物资，`production` 比较各类可执行工作 | 带回的货物按当前任务归属结算。地图标记只提供线索，目标到场后重查 |
| 维护和备料 | `maintenance` 比较残锅、失物、机组和移植目标，`stone` 约束开果量，`kitchen.Pie` 逐锅检查配料到达鲜度 | 核对操作者、锅内物品、在场果堆与实际产量，重算缺口 |
| 装备、治疗和避险 | `equipment`、`recovery`、`preparation` 选用品和接近方案，`encounter` 区分正在交战与附近活动 | 实际接战由原战斗控制器处理。白天备份火把、口粮等常规备货等当前工作完成 |

`Planning.Rank` compares sites before arbitration. A selected worker can solve more specific subproblems using the same frame's world model. `Schedule.Next` rechecks authority and task eligibility. `Proposal.Submitted` records the actual primitive, including a substituted movement or equipment step. See [decision ownership](reports/decision_ownership_040.md) and [current local checks](reports/ownership_results_040.md).

<a id="arbitration"></a>
## 仲裁顺序 / Arbitration

- `Survival.Danger` 统一判定追击、复温、袭击和猎犬短暂失去目标的情况。普通追击者连续 30 秒没有命中、也没有比最近记录靠近超过 2 个世界单位时，追击过期。敌对骑士移动超过 2 个单位也会重置计时。主循环只用上轮威胁判断是否需要换逃跑方向。The brain uses the previous threat only to reroute. It cannot revive a stale pursuit.

- 鬼魂进入原版复活流程。活人强制移动或赴点下线为 P8，保留原有的避险例外。Ghost recovery precedes movement. A living forced move takes precedence over survival.
- 普通指令、指定洞穴行程与待机可被安全否决。起火、危险黑暗、亮茄，冷热伤害且生命低于 80% 或预计不足 60 秒，追击或池边威胁且生命低于 35%，近身追击、受击或攻击前摇，以及预计不足 20 秒死亡，均触发相应接管。冷热接管有 5 度缓冲。A veto suppresses commands for the whole pass, including a rapid health drop without a named threat. It preserves the queue. At full health, a distant ordinary pursuer or a passing bird only adds route cost. A close attack can interrupt the order. [触发条件 / Triggers](ROBOT_LOGIC.md#safety)
- 无否决时，最高驱动属于饥饿、健康、冷或热且达到 0.75，可让进食、治疗和觅食参与。饥饿低于 12% 或生命低于 40% 时，匹配且可执行的补救动作升到 P7.5，超过普通指令 P7。没有可行补救时仍可做指令。Admission at 0.75 alone does not guarantee preemption. Critical matching remedies may interrupt a runnable order.
- 家务按等级、效用、承诺及可执行性排序。收装备与预备物资分别使用 `stow` 和 `provision`。Text shown to the user is independent of the preparation code.
- **只有一套优先级。** `robot/tasks` 里每个任务的 `precedence` 决定哪一类工作先做：强制移动 8、紧急补救 7.5、指令与待机 7、危险 6、袭击/猎犬/撤离变身猪人/应急口粮 5，插队 3–4，普通工作 0，延后 -1。`Decision.Rank` 只按 tier（任务可用 `rankTier` 调整）和分数排“同一类里谁先”，不再单独抬高指令。One precedence scale decides the class of work; tier and score only order candidates inside a class.
- **饥饿与健康档位只有一份。** `Homeostasis.Hunger`（EMPTY .05、REMEDY .12、CRISIS .15、CRITICAL .26、LOW .32、NEED .36、URGENT .40、TOPUP .70）和 `Homeostasis.Health`（INJURED .40、NEED .65）。仲裁、观察和各技能都引用这些常量；依赖扫描会拒绝对饥饿直接写这些档位的数字。只在单个活动里用的调参值留在该技能里。Shared bands live in homeostasis; the scan rejects a bare hunger literal at a band value.
- **安全子项不藏在资源任务里。** 普通喂猪时猪变身，离开它的攻击范围是独立任务 `werepig_withdraw`（precedence 5，可在指令期间开始，可打断走到一半的步骤）。每次完整决策都单独检查身边的猪，不受资源调查缓存和资源任务承诺影响；走在半路时要等当前步骤结束或被其他事件唤醒，猪真正追她时由追击危险接管。猪村行程和猎杀变身猪人各自保留行程内的撤离步骤。Leaving a werepig's range is its own task, checked on every full decision pass.
- **换便便找离家最近的活跃猪人。** 初选、跟随、到达和执行前都检查 120 格家园范围、地点冷却、活动状态和归属。家门口的猪也可选，出发前和接近猪人时都要求生命达到原始上限的 75%。最后一次喂食前必须离家至少 44 格并确认撤离路线。持书人的换肥指令只执行本单的行程，找不到目标就等待。金块侦察由交易任务发起，其他行程只能通过 `wicker_survey_routes` 查路。All stages use the same pig eligibility rules. A manure order can use a known route and cannot start a Pig King survey.

<a id="saves"></a>
## 指令与存档 / Commands and saves

- 一条当前单加最多六条候补。换人时旧单收尾，新持书人的首单替换原候补，后续指令按顺序追加。先检查容量，再交接物资。One active job and six waiting jobs. The pending issuer controls FIFO during handoff.
- 首次撤回要求当前单结束。收尾期间再次撤回，取消最新候补。移动撤回只清除移动意图。Withdrawal during cleanup removes the newest waiting order. A move is independent of the queue.
- `Move.Intent` 只存 `x / z / user / logout`。搜索堆、函数、路点缓存和船只操控存在 `Move.Runtime`。读档后据当前位置和所在平台重算。No live search is serialized. This cannot repair snapshots that fail before the component loader runs.
- `Survivor.OnLoad → Queue.Restore` 把 0.3.5 的替换单 `nextOrder` 迁入候补一次。任务机只对缺少优先级的旧断点检查原目标是否仍能继续。旧纸饰组件在建筑恢复时清理旧标签后自移除。New workers only see the current queue and current target bindings.

<a id="extend"></a>
## 扩展规则 / Adding a capability

1. 新家务先实现观察与可执行检查，再在 `Decision.Rank` 提出候选，并在两张登记表里各加一项：`robot/tasks` 写策略（优先级、指南期间能否开始、插队、打断、唤醒签名），`wicker_worker_dispatch` 写执行（`run` 与完成判定）。两张表只写与默认值不同的字段，字段含义写在 `robot/tasks` 文件开头；依赖扫描会拒绝只登记了一边的任务。需要绑定时在任务条目的 `bind` 里指明实体、地点或订单。规划、主循环、执行器和任务状态机里不再写 `id=="某任务"`：扫描只允许指令通道（`player_order`、`force_move`）、田地旧存档迁移和少数构造选项的地方按 ID 判断。Register every new task in both catalogs; the scan rejects a task that appears in only one, and rejects task-ID checks in the scheduling core. Add a completion predicate and a test that interrupts work and changes the target.
2. 指南子任务登记到 `wicker_player_orders`。让执行器负责准备、执行、收尾和撤回。Only `done` or `failed` from the Guide worker closes an assignment. Helpers may complete smaller steps.
3. 新的生存判断交给 `homeostasis` 和 `arbitration`，在 `wicker_survival_policy` 明示优先级与回退。Keep threshold tests on both sides of the boundary. Avoid replacing another skill’s functions at import time.
4. 新经验先定义记录事件、上限、样本要求和默认值。Test learning on and off. A learned estimate cannot bypass a reserve, override, action validity check or receipt.
5. 跨技能共享库存判断、目标归属或回执时，把它放到共同依赖的模块。需要反向协作时由调用者显式传入操作。Run the dependency scan and the regression suite before merging.

<a id="controller"></a>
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

`robot/governor.lua` 在下列情况下允许完整规划。

These conditions enable a full planning pass.

- 背包、箱子、装备有变化，挨打，下了新指令，开始冻伤或过热，昼夜/下雨/季节变化；Inventory, chest or equipment changes, damage, new orders, freezing or overheating, and phase, rain or season changes.
- 有危险、正在逃跑或战斗、有正在执行的任务；Danger, flight or combat, or a running task.
- 驱动力等级改变；A drive changes band.
- 空闲时按 1、2、4、8 秒退避，最迟到被阻塞任务的重试时间。When idle, back-off of 1, 2, 4 and 8 s, capped at the next blocked task's retry time.

<a id="learning"></a>
## 学习层 / Learning node

保存在 `wicker_experience` 组件里，随世界存档 / Stored in the `wicker_experience` component and saved with the world:

- **危险地图 / Hazard map**：16×16 格子，挨打和死亡的位置会累积权重，3 天半衰。危险格子里的家务目标会加成本。A 16-unit grid; hits and deaths add weight with a 3-day half-life. Chore targets in dangerous cells cost more.
- **指令耗时 / Order ETA**：每种指令的平均完成时间，显示在状态里。Average time per order kind, shown in status.
- **任务结果 / Task outcomes**：按任务和季节统计成功率。Success rate per task and season.
- 原有的 `wicker_experience` 继续记录耗时、失败和照明使用。The existing per-key duration, failure and light-use records are kept.

默认 `learning=false` 只记录。耗时采用默认值，危险格不扣分，状态不显示学习得到的 ETA。开启后，普通低等级家务优先使用具体目标的失败率。缺少该估计时，同季节同类任务有至少三次完成或失败才使用平滑成功率，中断不计入分母。

Record-only mode preserves observations without using learned estimates, hazard costs or ETA hints. When enabled, a specific failure estimate wins. Routine chores can fall back to a seasonal prior after three completed or failed trials. Interruptions do not count as failures.

## 决策与任务状态 / Decisions and task state

普通世界和隔离家园都通过同一个入口选择任务。每次决策读取角色属性、危险、库存、设施和目标。估计一件家务能否做完并安全返回，再用紧迫性和耗时排序。已有任务有小幅优先权。遇袭或进入饥饿等更紧急状况时可以中断。等待一锅蒸树枝时，其他可做的任务继续运行。[决策机](../autonomous_wickerbottom/scripts/wicker_decision.lua)

任务分别记录准备、前往、交互、等待确认和结算。原版动作通过后，取料要看到库存增加，喂牛要看到牛的饱食度提高。遇到目标消失或动作超时会重新观察，暂缓受影响的任务。重载同一世界后从角色、库存和锅的现状继续。[状态机](../autonomous_wickerbottom/scripts/wicker_task_state.lua) · [原版动作调度](../autonomous_wickerbottom/scripts/robot/actuator.lua)

锅在煮、书的效果尚未出现或交易回报还没掉落时，等待中的任务保留已确认步骤，老奶奶可以去做别的家务。熟锅状态、背包或目标改变会唤醒相应任务。普通交互寻路受阻时，最多换两次站位。状态查询还会显示正在等什么、最近确认的动作和当前目标。

一段家务动作结束后，她可以先检查紧急任务的条件。检查发现锅仍被占时，原任务保留已确认的步骤；真正开始进食、撤退或取料才会交出控制。家里缺饭时，她会使用点着的营火烤一份有益的食材，也会在饱食和剩余日照允许时外出觅食。隔离服的一次同局场景里，锅正煮蒸树枝，她采了距临时营地 34 单位的浆果丛，吃下刚摘的同一颗浆果，饱食增加 9.38。

An unavailable kitchen leaves the current chore's checkpoint intact. During the dedicated-server foraging scenario, Wickerbottom picked and ate the same berry in 7.5 seconds.

Both game modes use the same scheduler. The world saves the bot, task checkpoints and the latest 128 task events. The server console command `dumptable(TheWorld.components.wicker_survivor:GetStatus())` shows the current task, state, action and phase. The component’s `history` records the reasons for selections and interruptions alongside confirmed steps.

队伍可在地表服务器控制台设置预留和补货目标。例如，下面两行会为队友留四个鸟蛋，把金块的补货目标设为十个。库存包括老奶奶的背包和石头火堆旁可用的共享容器。设置随世界存档保存。

In the surface server console, these settings reserve four eggs for the team and set the gold target to ten nuggets. They persist with the world.

```lua
TheWorld.components.wicker_hearth:SetReserve("bird_egg", 4)
TheWorld.components.wicker_hearth:SetTarget("goldnugget", 10)
```

运行 `python3 -B playtest/core_world.py` 可以在新建的隔离专用服重现取料中箱子被拆、锅在煮时重启、收锅时遇袭和所有锅被占时进食。这条脚本只启动本轮的专用服。Run the same command to reproduce these scenarios with the stock game server.

游戏里的交易使用原版给予和拾取。喂鸟前检查怪物肉新鲜度、预留量和笼中鸟种类；她记住亲眼遇到的猪王，出发换金前比较队伍储备、蛋的剩余时间、天色和往返耗时。支付与收取分别结算，金块直到实际进包才计入收益。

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

<a id="performance"></a>
## 性能 / Performance

`Spread.Run` 缓存整组返回值，包括没有计划时的农田状态。`Spread.Observe` 只收集本次资源观察写出的字段，命中缓存时把整组结果放入新快照，包括复核函数和显式的 `false`。换单、撤回、剩余数量变化或换家时重新观察。Cached and fresh surveys publish the same results. A different order or home cannot reuse the previous plan.

服务器在云上运行，所以重活都做了缓存或节流 / Built for a cloud server:

| 改动 / Change | 文件 / File |
|---|---|
| 空闲退避的规划调度 Governor with idle back-off | `robot/governor.lua` |
| 地面可走性缓存（5 秒，地形变化即失效）Footing cache (5 s, invalidated on terraform) | `wicker_land_navigation.lua` |
| 家中库存和合成库存按"库存版本"缓存 Stock memo keyed on stock version | `wicker_stock.lua`, `wicker_knowledge.lua` |
| 配方索引 60 秒或配方表变化时才重建 Recipe index rebuilt every 60 s or on registry change | `wicker_knowledge.lua` |
| 动作有效性检查：路线安全检查每 0.25 秒一次 Route-safety validation at most every 0.25 s | `robot/actuator.lua` |

以下数据来自此前的性能优化，未在本次职责拆分后重新测量。These historical measurements predate the current module split.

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

- `Machine:Park` 统一决定是否让出家务。农田缺物资和石果加工暂缓时立即让出，恢复时保留原进度。换目标、换家或任务结束会清除原记录的等待、失败、重试和 40 秒计时。调度器从 `Machine:NextRetry` 读取下一次检查时间。A pause retains progress. Replacement and retirement clear the old attempt’s deadlines before admission.

- 任务机（`wicker_task_state.lua`）：同一目标的同一任务在 20 秒内失败 3 次且没有任何确认进展，就暂停 5 秒，之后每次翻倍，最长 60 秒；完成、退役或改绑其他具体目标后清零。求生反射、强制移动、撤退恢复不受限制。A task that fails 3 times in 20 s without a confirmed step is held for 5 s, doubling to 60 s; a completion clears it. Survival reflexes, forced moves and retreat recovery are exempt.
- 家务耐心（`wicker_task_state.lua`）：已经开始的家务暂缓或失败后，最多占住她 40 秒；40 秒内没有新的确认进展，就放开占用，让她先做别的家务。该家务保留已确认的步骤，缺的东西到了再接着做；有新进展会重新计时。指南指令和求生任务不受影响。A started chore that is parked or failing holds her for at most 40 s without a confirmed step; then other chores may run. It keeps its confirmed steps and resumes when its inputs return; new progress restarts the clock. Guide orders and survival tasks are unaffected.
- 开石果批量（`wicker_stone_pantry.lua`）：盐盒低于一半时开一批，一次开家里现有整果的一半，最多 40 个加上已为做饭和疯猪预留的果肉数；盐盒没空位才提前收尾。A stone-fruit batch opens half the whole fruit at home, at most 40 plus flesh already set aside for meals and werepig trades, and ends early only when the salt boxes are full.
- 备战指令（`wicker_village_gear.lua`）：没有可取、可捡、可做的装备时等 60 秒，然后以已有装备完成（或说明缺什么而失败）；如果别的需要（遮阳伞、雨伞、灯）把武器换下 3 次，就算"装备已随身"完成，不再抢手。The battle order waits 60 s when nothing more can be fetched or made, then finishes with what is worn (or fails with a reason); after 3 hand-slot swaps with another need it finishes with the gear carried.
- 浇水照明：浇水时水壶占手，手持灯不算照明（`wicker_farm_water.lua`）。A hand lamp does not count as light for pouring, since the can takes the hand.
- 追击僵持：[追击检测](../autonomous_wickerbottom/scripts/wicker_pursuit.lua)对普通追兵检查命中、接近和对她起手，对骑士还检查位移。被讨伐、已经追过她的目标在两口之间丢掉锁定也仍算追击者。The 30-second pursuit timer resets on a hit, a closer approach, a windup at her, or movement by a hostile horseman; an engaged hunted creature stays a pursuer between bites.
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

普通菜单、自用和路粮共用选料与取料逻辑。专用配方还要通过各自的数量、保鲜和归属检查。The server supplies the usable cooker types for both the catalog and the pin validator. Specialized recipes retain their own checks.

| 模块 / Module | 作用 / Role |
|---|---|
| `wicker_ingredients.lua`, `wicker_food_transfer.lua` | 剩余保鲜时间至少 60 秒。取料和入锅前复核物品、锁、归属和预留。Recheck eligibility at the chest and pot. |
| `wicker_cook_job.lua` | 未开锅计划只占用本轮用量，收尾按订单号释放。开锅后锅具回执独立保留。Release matching plans without discarding pot receipts. |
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

物品始终在服务器上。`scripts/wicker_pack.lua` 每 0.5 秒发一次快照（有变化才发），并用原版物品栏调用执行每次点击：鼠标空时拿起整组（Shift 直接进你的物品栏），鼠标有物品时放进、叠加或交换。点击带着玩家看到的物品 GUID，快照过期的点击不生效。装备位可卸下装备，或用同部位的装备交换。

Items stay on the server. `scripts/wicker_pack.lua` sends a snapshot every 0.5 s when it changes and applies each click with native inventory calls: with an empty cursor, take the stack (Shift: straight into the player's inventory); with a cursor item, place, stack or swap. Each click carries the item GUID the player saw, so a click on a stale snapshot does nothing. Equipment can be removed or swapped for another item that fits the same slot.

## 生存试验 / Survival trials

```bash
python3 playtest/train.py start spring summer winter love-lxx --days 20 --speed 16 --parallel 4 --fresh --orders --until-death
python3 playtest/trial_report.py training/runs/<run>
```

- `--fresh` 从 `training/worlds` 的原始存档开始。`--fresh` starts from the original saves in `training/worlds`.
- `--orders` 让一个脚本化的持书人在开局 30 秒后下达 备战、砍树、开采、状态，45 秒后再下一次移动；只在离线专用集群里可用（`Orders.Scripted`）。`--orders` has a scripted Guide holder issue battle, chop, mine and status orders, then a move; offline dedicated clusters only.
- `playtest/training/observe.lua` 记录死亡原因、各类伤害、每日损失和指令变化；`trial_report.py` 汇总存活天数、任务完成/失败、死亡和指令执行情况。The observer logs deaths, damage by cause and order changes; `trial_report.py` summarises them.
- 试验结果和死因分析见 [SURVIVAL_TRIALS.md](reports/SURVIVAL_TRIALS.md)。Results and death analysis: [SURVIVAL_TRIALS.md](reports/SURVIVAL_TRIALS.md).

<a id="tests"></a>
## 测试 / Tests

```bash
LUAC=luac5.1 python3 playtest/architecture_scan.py
DST_SCRIPTS=/path/to/dst/scripts sh playtest/run_unit.sh
python3 -m unittest discover -s playtest -p 'test_*.py'
```

测试分类和试验命令见 [playtest/README.md](../playtest/README.md)。See [playtest/README.md](../playtest/README.md) for the test categories and trial commands.

`playtest/unit/robot_kernel.lua` 覆盖本体感知、驱动力、调度器、学习层和缓存；`playtest/unit/player_orders.lua` 覆盖指令队列。
`playtest/unit/robot_kernel.lua` covers vitals, drives, governor, learning and caches; `playtest/unit/player_orders.lua` covers the order queue.
