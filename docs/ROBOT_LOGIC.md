# 奶奶怎么决定下一步 / How Wickerbottom acts

[文档目录 / Docs](README.md) · [分层与所有权 / Architecture](ARCHITECTURE.md) · [测试与问题 / Audit](reports/ARCHITECTURE_AUDIT.md)

从 01 看完整闭环。02 和 12 区分遣散、上线和重开世界。03–06 解释她为什么会打断指令。07–08 列出全部技能和做饭路径。09–11 解释她为什么走过去又停下。虚线表示反馈或条件路径。时间为游戏秒，距离为世界单位。

Start with the loop in 01. See 02 and 12 for dismissal and reload, 03–06 for arbitration, 07–08 for skills and cooking, and 09–11 for checkpoints, travel and native controls. Dashed edges show feedback or conditional paths.

[闭环 / Loop](#loop) · [指令中断 / Interrupts](#safety) · [任务分派 / Dispatch](#dispatch) · [动作回执 / Results](#actions) · [跨局恢复 / Persistence](#feedback)

<a id="loop"></a>
## 01　完整闭环 / End-to-end loop

```mermaid
flowchart TD
  H["持书人 · Guide holder<br/>标记、菜单、撤回"] --> R["服务端校验 · RPC<br/>Orders.Issue"]
  R --> O["订单与驻点 · Intent<br/>move / queue / standby"]
  W["原版世界 · DST<br/>地形、天气、实体、库存"] --> V["每秒或事件唤醒 · Brain.Tick<br/>Danger + Encounter + Kernel.Sense"]
  O --> V
  V --> U["整轮仲裁 · Arbitration.Resolve<br/>移动、否决、紧急补救"]
  U --> G{"沿用当前动作？<br/>Continue step?"}
  G -->|继续 Yes| P["轮询与确认 · Poll"]
  G -->|重新判断 No| D["Observation.Build<br/>紧急快照或常规家务"]
  D --> F["世界快照和来源 · World + Goals<br/>去重、锁定、预留和时效"]
  F --> N["领域候选 · Planning.Rank<br/>HTN + GOAP 比较真实地点和前提"]
  N --> S["提出候选 · Decision.Rank<br/>需求、家务、路程、风险"]
  S --> C["结算上一步 · UpdateStep<br/>核对目标 · Reconcile"]
  C --> Q["排序与准入 · Sequence<br/>MayStart / Available / Preempt"]
  Q --> T["复核与选择 · Schedule.Next<br/>Machine.Consider + Dispatch.Run"]
  T --> J["指令执行器 · Guide worker"]
  T --> A["自主技能 · Survival / home"]
  J --> K["具体方法 · Proposal.Solve<br/>只提交当前可执行的一步"]
  A --> K
  T -->|即时控制或紧急反射 Direct| B
  K --> B["动作与路线 · Actuator.Submit<br/>寻路、校验、登记 token"]
  B --> X["原版执行 · Controller<br/>Locomotor + SGwilson"]
  J -.-> I["即时转移、已排队建造、开锅<br/>Transfer / BUILD / COOK"]
  A -.-> I
  I --> W
  X --> W
  X --> P
  P -.-> C
  C -.-> L["历史、经验、检查点<br/>History / model / save"]
  L -.-> S
  L -.-> N
```

主循环每轮只协调一个角色和一个在途步骤。观察层产生本轮快照，规划层负责排序与准入，任务机记录进度。技能选择具体步骤，执行层持有动作编号并验证效果。每轮确认的结果会改变下一轮的可选任务。

One resident has one pending step. The brain orchestrates observation, policy, task state and game actions. A worker can retain a larger goal across many confirmed steps. The next world observation determines what remains.

[Brain](../autonomous_wickerbottom/scripts/wicker_brain.lua) · [Decision](../autonomous_wickerbottom/scripts/wicker_decision.lua) · [Machine](../autonomous_wickerbottom/scripts/wicker_task_state.lua) · [House](../autonomous_wickerbottom/scripts/wicker_housework.lua) · [Observation](../autonomous_wickerbottom/scripts/robot/observation.lua) · [Planning](../autonomous_wickerbottom/scripts/robot/planning.lua)

<a id="lifecycle"></a>
### 谁改变方案 / Decision ownership

调度器保留任务、权限、优先级与恢复点。执行器重新采集实际可用的物品、设施和地点。领域模块以库存、权限和时窗筛出可行方法，`robot/htn` 展开前置与消耗，`robot/proposal` 计入路线、威胁与经验，`robot/goap` 搜索可验证的动作序列。互斥且只有一个后继的路线可以提前算出剩余成本。每个动作仍接受库存、容量、过期和时窗检查。

核对时固定任务名，比较 `search` 事件的 `method`、`path`、`first`、`selected` 和 `cost`，再按搜索编号和动作编号关联回执。终点数量不能代表前置选项数量。不同实体需要沿完整路径核对。详见[同任务改选](reports/methods_040.md)。

Keep the task fixed and compare the eligible methods, the selected path and the actual action receipt. A changed set of feasible methods points to the domain model. A different winner among unchanged alternatives points to cost estimation and search.

## 02　出生、身份和分片 / Resident lifecycle

```mermaid
flowchart TD
  M["modmain · 角色和世界钩子<br/>RPC / Prefab / Components"] --> U["召唤纸、指南、唯一性<br/>Ritual + Guide registry"]
  U --> S{"本分片有权生成？<br/>Shard owns resident?"}
  S -->|否 No| H["等待、拒绝或跨分片协调<br/>Hello / Hear / vacancy"]
  H -.-> S
  S -->|是 Yes| A["spawn 原版角色<br/>保存的身体或 wickerbottom"]
  A --> F["禁止实体休眠 · SetCanSleep false<br/>ActionPicker + Controller"]
  F --> L{"保存记录？<br/>Saved actor?"}
  L -->|有 Yes| R["Survivor.Attach<br/>恢复实体引用与状态"]
  L -->|无 No| N["原版新玩家初始化<br/>SpawnNewPlayerOnServerFromSim"]
  N --> B["2 秒后启动 · Driver.StartForaging<br/>Brain + House + Machine + Kernel"]
  R --> B
  B --> T["执行闭环 · Tick"]
  T --> Y{"身份或位置变更？<br/>Lifecycle request?"}
  Y -->|交换 Swap| Z["记录双方身体与控制权<br/>ControlSwap / Leave / Join"]
  Y -->|离线 Offline| O["保存玩家记录 · SetOnline<br/>保留世界唯一名额"]
  Y -->|过洞 Migrate| P["UsePortal → outbox<br/>checkpoint → Receive → Land"]
  Y -->|遣散 Dismiss| V["ForgetResident<br/>清除任务、队列和行程"]
  V -.->|重新召唤 New summon| U
  M -->|重开同一世界 Reload| K["OnLoad / LoadPostPass<br/>恢复指令、回执与有效引用"]
  K --> S
  P --> S
  O -.-> S
  Z -.-> T
```

- **遣散后重召**会重新观察周围环境。**读档或重新上线**会先恢复同一位奶奶的明确指令与进度，再决定下一步。两个入口都不沿用上次的寻路搜索。A fresh summon has no old assignments. The same resident can resume confirmed work. Both paths rebuild candidates and paths.
- 正常路径由专服驱动。角色不绑定操作客户端，保留原版生命、饥饿、理智、死亡和鬼魂动作过滤。控制交换生效时，机器人可能驱动另一角色的身体。活动标签约每 0.2 秒更新，复制对象约每 0.5 秒复核。测试无敌只允许隔离启动器登记的威尔逊。
- The home anchor, added maintenance areas and excluded ground live on the world side. The Guide registry coordinates book ownership. Shard travel separately coordinates the resident through epoch, owner and save acknowledgements. Cross-shard logic here comes from code review.

[modmain](../autonomous_wickerbottom/modmain.lua) · [Travel](../autonomous_wickerbottom/scripts/components/wicker_shard_travel.lua) · [Swap](../autonomous_wickerbottom/scripts/wicker_control_swap.lua) · [Hearth](../autonomous_wickerbottom/scripts/components/wicker_hearth.lua) · [Observer](../autonomous_wickerbottom/scripts/wicker_test_observer.lua)

<a id="sensing"></a>
## 03　感知和计算频率 / Sensing and scheduling

```mermaid
flowchart TD
  E["受击、入暗、指令、装备、钓鱼、状态变化<br/>Events → next frame"] --> K["Brain.Tick / Step"]
  T["每 1 秒 · Driver"] --> K
  K --> D["近身危险、袭击、家、距离和光源<br/>Threat / raid / travel / light"]
  D --> V["Vitals.Read<br/>当前值、变化率、装备与淘气值"]
  V --> A["Homeostasis → Arbitration.Resolve<br/>驱动、临界时间与安全请求"]
  A --> P{"无否决、无紧急补救且能继续？<br/>Fast action path?"}
  P -->|是 Yes| C["复核动作 · Poll<br/>等待下一次唤醒"]
  P -->|否 No| G{"Governor.ShouldDeliberate<br/>需要完整决策？"}
  G -->|否 No| C
  G -->|是 Yes| F{"仍有危险或袭击？<br/>Active danger or raid?"}
  F -->|是 Yes| R["紧急快照 · Minimal state<br/>威胁、撤离、应急口粮"]
  F -->|否 No| H["House.observe + Spread<br/>农田、仓库、锅具、作物、资源"]
  H --> B["补齐行程、气候、交易、图书、订单<br/>Trips / books / orders / needs"]
  R --> S["Decision.Rank"]
  B --> S
  C -.-> K
```

| 输入 / Input | 当前规则 / Current rule |
|---|---|
| 体征 / Vitals | 健康、饥饿、理智、体温、潮湿、装备耐久等，变化率用 0.35 平滑系数。Current readings plus smoothed trends and an event-driven gear cache. |
| 生存驱动 / Drives | 饥饿、生命、理智、冷、热、湿、耐久。部分临界时间按 120 秒窗口放大紧迫度。湿冷加剧，潮湿减热，饥饿归零增加健康压力。Seven drives combine set points with selected time-to-critical estimates. |
| 计算时机 / Governor | 事件脏标记、库存版本、当前任务、危险、在途动作、驱动区间变化、鬼魂或到期触发。空闲退避从 1 开始，依次到 2、4、8 秒，并被最近重试时间截短。An active job or salient change bypasses idle backoff. |
| 感知缓存 / Caches | 容器事件使对应计数失效，至少每 10 秒复查。重观察器每轮通常刷新 1 个过期项，普通有效期 10 秒、上限 20 秒。活跃项在版本不变时可复用不足 3 秒。Active observers refresh sooner. Critical checks still run before this budget gate. |

[Driver](../autonomous_wickerbottom/scripts/wicker_driver.lua) · [Wake](../autonomous_wickerbottom/scripts/wicker_brain.lua) · [Vitals](../autonomous_wickerbottom/scripts/robot/vitals.lua) · [Governor](../autonomous_wickerbottom/scripts/robot/governor.lua) · [Spread](../autonomous_wickerbottom/scripts/wicker_observe_spread.lua)

<a id="safety"></a>
## 04　什么能打断玩家 / What interrupts a command

```mermaid
flowchart TD
  S["Danger + Raid + Drives"] --> D{"鬼魂或死亡流程？<br/>Ghost recovery?"}
  D -->|是 Yes| G["survive_ghost<br/>等待死亡结束 → 作祟 → 恢复控制"]
  D -->|否 No| M{"活人移动或走到标记下线？<br/>Move or marked logout?"}
  M -->|是 Yes| F["force_move · P8<br/>清除本轮安全抢占"]
  M -->|否 No| O{"普通订单或指定洞穴行程？<br/>Directed work?"}
  O -->|否 No| H{"危险或袭击仍在？<br/>Danger / raid?"}
  O -->|是 Yes| V{"安全请求或保持锁？<br/>Override or hold?"}
  V -->|否 No| E{"存在可执行的紧急补救？<br/>Critical remedy ready?"}
  E -->|是 Yes| J["进食、治疗或觅食 · P7.5<br/>Keep the order queued"]
  E -->|否 No| P["普通指令优先 · P7<br/>Regular order"]
  J -.-> S
  V -->|是 Yes| W{"有具名危险或袭击？<br/>Named threat?"}
  W -->|是 Yes| X["紧急快照隐去订单<br/>Survive P6 / raid P5"]
  W -->|否 No| Y["commandVeto 整轮有效<br/>不让指令重新入选"]
  Y --> A["按当前需求进食、治疗或等待<br/>Remedy or wait"]
  A -.->|下一轮 Recheck| S
  H -->|是 Yes| X
  H -->|否 No| N["常规观察 · Normal pass<br/>待机、需求、家务"]
  N -.->|待机且有否决 Standby veto| Y
  X -.->|脱险 Recheck| S
  G -.->|复活 Revived| S
```

`Survival.Danger` 首个命中顺序为 `ghost → fire → brightshade → pursuit → dark → cold → hot → pond_animals → mutant_bird`。同一入口还检查巨兽、猎犬短暂丢失目标和复温状态。普通追击 30 秒内没有命中或进一步逼近会过期，敌对骑士移动超过 2 个单位也会重置计时。袭击可覆盖池边动物和变异鸟判定。待机单独处理，不进入 `directedAlive`。表中是候选与抢占窗口，仍需动作有效、角色可控。

The first named danger wins. Raids, lingering pursuit and rewarming add context. Standby follows the normal safety path. A selected task still needs a valid action and an available controller.

| 情况 / Condition | 对普通可执行订单的影响 / Effect on an ordinary runnable order |
|---|---|
| 起火、全黑危险、亮茄 / Fire, unsafe darkness, brightshade | 无条件请求暂停。Always requests a safety interruption. |
| 冻或热 / Freezing or overheating | 生命低于 80% 或预计 60 秒内归零。已接管时有 5 度缓冲。79% 被打断，稳定的 80% 继续。Thermal hold prevents rapid switching. |
| 追击或池边动物 / Pursuit or pond threat | 普通远处追兵计入路线成本。按敌方当前攻击范围、角色半径和接近余量判断接触，近期受击、攻击前摇、池边动物逼近或交战时重查。生命低于 35% 的实际追击请求接管。讨伐由战斗控制器承接。Contact uses observed reach, recent hits and windup signals. |
| 变异鸟 / Mutant bird | 执行指令时，路过的鸟只影响路线成本。实际攻击仍按接触判定。A passing bird alone cannot pause the order. |
| 预计不足 20 秒死亡 / Death estimate below 20 s | 队列保留，本轮指令和待机均不可执行。Even without a named danger, the veto applies through admission and interrupts an active walk. |
| 最高驱动为饥饿、健康、冷或热且至少 0.75 / Drive at least 0.75 | 允许对应生存工作参与。饥饿低于 12% 或生命低于 40% 时，匹配的可行补救动作升至 P7.5。Admission alone keeps P7 ahead. Critical remedies can take precedence. |
| 移动中起火 / Fire during forced movement | 活人继续 `force_move`。变鬼则转 `survive_ghost`。The arbitration layer applies this exception. |

[Danger](../autonomous_wickerbottom/scripts/wicker_survival.lua) · [Homeostasis](../autonomous_wickerbottom/scripts/robot/homeostasis.lua) · [Arbitration](../autonomous_wickerbottom/scripts/robot/arbitration.lua) · [Weather dispatch](../autonomous_wickerbottom/scripts/wicker_survival_policy.lua) · [Ghost](../autonomous_wickerbottom/scripts/wicker_ghost.lua)

<a id="ranking"></a>
## 05　两次排序与抢占 / Ranking and preemption

```mermaid
flowchart TD
  S["世界快照 · Snapshot"] --> R["Rank 枚举候选<br/>目标、等级、紧迫度、预计时长"]
  R --> C{"常规远行能安全往返？<br/>Climate / light / food"}
  C -->|不足 Short| A["改提准备任务或暂缓<br/>Prepare or defer"]
  C -->|满足或不适用 OK| U["按等级与效用初排<br/>Tier → utility → id"]
  A --> U
  U --> B["按实体、地点、轮次或订单绑定<br/>GUID / site / round / quill"]
  B --> F["先确认旧步骤，核对仍相关的目标<br/>UpdateStep → Reconcile → ReleaseStale"]
  F --> Q["Sequence 按情境重排<br/>Precedence / commitment / momentum"]
  Q --> M{"MayStart + holding + Available<br/>允许且未阻塞？"}
  M -->|否 No| N["下一候选或等待<br/>Next option or wait"]
  M -->|是 Yes| P{"已有动作在途？<br/>Pending step?"}
  P -->|否 No| X["控制器空闲 → Consider → runTask<br/>Try a worker"]
  P -->|是 Yes| I{"危险强制中断或更高优先级可抢占？<br/>Interrupt permitted?"}
  I -->|是 Yes| Z["保存原任务断点，停止旧动作<br/>Pause and stop"]
  Z --> X
  I -->|否 No| W["继续确认当前动作<br/>Keep current step"]
  X -.->|暂不可行 Unavailable| N
```

1. `Rank` 先看等级。指定移动、普通指令和指定洞穴行程的初排等级为 7，延续中的农田为 2.5。其余看候选自身等级。同级比较 `urgency − min(ETA/15, 12) − 10 × risk − travelPenalty`。只有原始等级不高于 2 时扣行程代价。当前任务比较时加 5，仍同分按 ID。Potential low-tier trips can first be replaced by climate, light or food prerequisites.
2. `Sequence` 在上一步结算后重排。下表同级时沿用初排顺序。`MayStart`、已承诺任务、信号与冷却共同过滤。The second pass applies situational precedence, followed by admission and availability.
3. 已执行的家务在起始 60 秒内可推迟部分 P3 插队。没有任务占用时，5 秒内、16 单位内的合适工作有连续性加成。新任务要高于当前优先级才可能中途抢占。P4 以上可抢占，P3 限指定生存需求，部分整理和预备动作等步骤结束。危险和指令变化另有直接中断路径。Commitment, momentum and in-flight interruption are separate rules.

| P | 实际含义 / Meaning |
|---|---|
| 8 | 强制移动、赴点下线 / Forced movement and marked logout |
| 7.5 | 危急需求对应的可行补救 / Ready critical remedy |
| 7 | 普通订单、指定洞穴行程、待机 / Guide work, ordered cave trip, standby |
| 6 | `survive_*` 具名即时危险 / Named immediate danger |
| 5 | 巨兽、猎犬、应急口粮、保温或照明期限等 / Raid, shelter, ration, urgent deadlines |
| 3–5 | 依饥饿、健康、物资、天气和田地截止时间变化 / Context-dependent needs and urgent chores |
| 2 | 排序时给延续工作的有效值 / Effective sort value for continuing work |
| 0 或 −1 | 普通家务。−1 在有任务占用时被挡，空闲时与 0 同档。Routine work and fallback fertilizing. |

[Rank, precedence and sequence](../autonomous_wickerbottom/scripts/wicker_decision.lua) · [Planning](../autonomous_wickerbottom/scripts/robot/planning.lua)

<a id="guide"></a>
## 06　指南的 18 类工作 / Guide commands

```mermaid
flowchart TD
  I["指南界面、地图、菜谱<br/>Quill UI / map / cookbook"] --> R["服务端验证持书人、位置、数量和物品<br/>HeldBy → Orders.Issue"]
  R --> A["查看、撤回、上下线管理等<br/>Status / cancel / immediate controls"]
  R --> D["独立槽 · Separate intent<br/>移动、赴点下线、设置或解除待机"]
  R -->|通过容量检查 Accepted| Q{"本次由谁持书？<br/>Compare pending issuer or head"}
  Q -->|首单 First| H["playerOrder 当前单"]
  Q -->|同一人 Same| T["orderQueue 尾部<br/>最多 6 条待办"]
  Q -->|换人 Change| C["旧单收尾，只清一次前任候补<br/>Retire head and replace waiting list"]
  C --> T
  H --> B["仲裁选中 player_order<br/>Orders.Work"]
  B --> U["按 kind 找七个执行器之一<br/>worker.Work"]
  U -->|动作已发 Action| P["等待原版步骤与效果<br/>Confirm then rescan"]
  P --> B
  U -->|子步骤结束 Continue| B
  U -->|缺输入 Blocked| W["等待信号，通常 3 秒再看<br/>Park / retry"]
  W -.-> B
  W -->|超时 Timeout| F["finish 释放预留再推进<br/>EndOrder → Advance"]
  U -->|完成或失败 Done / failed| F
  A -.->|首次撤回 Cancel head| B
  A -.->|收尾时再撤回 Drop latest| T
  F -->|推进 Advance| T
  T -->|有下一单 Next| H
```

| 执行器 / Worker | 指令 ID | 职责与完成证据 / Ownership and result |
|---|---|---|
| [landwork](../autonomous_wickerbottom/scripts/wicker_command_landwork.lua) | `till` `chop` `mine` `dig` | 检查地块、目标与工具，重扫未完成点位、剩余树桩或掉落。Rescan marked work and remaining cleanup. |
| [field](../autonomous_wickerbottom/scripts/wicker_command_field.lua) | `tend` `plant` `water` `harvest` `read` | 作物阶段、种子、湿度、收获和定点读书。Check crop stage, seed, water, yield or reading. |
| [manure](../autonomous_wickerbottom/scripts/wicker_command_manure.lua) | `fertilize` `pasture_manure` | 指定田地或移植株施肥，草原收集与回程。Targeted feeding and pasture trips. |
| [chores](../autonomous_wickerbottom/scripts/wicker_command_chores.lua) | `manure` `bulbs` `battle` `beefalo` | 活跃猪人换肥、荧光果、备战物资、牛的照料与倾向。Manure from active pigs, bulbs, supplies and beefalo care. |
| [cook](../autonomous_wickerbottom/scripts/wicker_command_cook.lua) | `cook` | 按菜单开锅、记批次、收菜和入冰箱。Plan batches and track collection and delivery. |
| [collect](../autonomous_wickerbottom/scripts/wicker_command_collect.lua) | `collect` | 选择可收物与去处，搬运并复查。Pick up, store and recheck. |
| [hunt](../autonomous_wickerbottom/scripts/wicker_command_hunt.lua) | `hunt` | 按选定地皮检查讨伐或坚守目标，核对敌人状态。Check targets within the selected tiles. |

- `done` 成功出队，`failed` 记录失败并推进。助手的 `completed` 或 `continue` 留在原订单。取消时猪村、草原和洞穴行程有自己的收尾。普通等待每次最多累计 5 秒，累计达到 120 秒放弃，成功迈出一步会清零。`pasture_manure/manure/bulbs` 使用自己的时限。
- A worker owns its entire assignment. A helper can complete a subtask without releasing the order. Immediate controls include `status/cancel/online/swap/home_area/avoid_area`. The independent movement and standby paths use `move/offline/standby/end_standby`. The head remains resumable through movement.

[Queue](../autonomous_wickerbottom/scripts/wicker_order_queue.lua) · [Guide ownership](../autonomous_wickerbottom/scripts/wicker_guide_inventory.lua) · [Admission and worker contract](../autonomous_wickerbottom/scripts/wicker_player_orders.lua)

<a id="dispatch"></a>
## 07　全部任务分派 / Task dispatch

```mermaid
flowchart TD
  B["Worker dispatch · 单个候选<br/>One admitted option"] --> O["指令 · Orders<br/>移动、待机、七个执行器"]
  B --> E["紧急 · Survival<br/>复活、避险、保温、照明"]
  B --> A["自主 · Household<br/>家务与个人需求"]
  O --> H["共享工作接口 · House<br/>工具、库存、容器、动作"]
  E --> R["Ghost / Retreat / Emergency<br/>环境复查、回家与恢复"]
  R --> H
  A --> N["自我照顾 · Personal<br/>食物、药品、理智、衣具"]
  A --> F["生产 · Production<br/>田地、树木、图书、采集"]
  A --> X["家务与外出 · Logistics<br/>牛、交易、仓储、洞穴"]
  N --> H
  F --> H
  X --> H
  H --> S["原版步骤或显式等待与终态<br/>Step / wait / completion"]
```

以下按正式分派列出全部 **54 个任务 ID**。指令内部的 18 个 `kind` 共用 `player_order`，无需在主脑重复一套执行逻辑。The table covers all 54 scheduling options. The 18 Guide jobs are subtypes of one option.

| 范围 / Domain | 调度 ID / Scheduler IDs | 下游 / Worker or result |
|---|---|---|
| 指挥 / Commands | `force_move` `standby` `player_order` `follow` | Orders.Move / Standby / Work / Follow |
| 死亡、火与环境 / Ghost and exposure | `survive_ghost` `survive_fire` `survive_brightshade` `survive_dark` `survive_cold` `survive_hot` | Ghost.Work、Survival.Emergency、Books.Emergency。等待复活结束、脱离伤害或补足防护。 |
| 追击和袭击 / Threats | `survive_pursuit` `survive_pond_animals` `survive_mutant_bird` `giant_raid` `hound_shelter` `werepig_withdraw` `retreat_recover` | Pond、Combat、Retreat、Raid、Resources。判断威胁与应急进食、撤离、复查安全并回营。 |
| 个人需求 / Personal | `emergency_ration` `self_meal` `forage_supplies` `treat_injury` `recover_sanity` | Meals、Rations、Survival、Medicine。优先实际可用的补给，复查对应体征。 |
| 准备 / Preparation | `prepare_survival` `repair_gear` `season_gear` `prepare_walking_cane` `pack_rations` `equip_backpack` `flingomatic` | WetCold → Summer → Survival，Repair、Cane、Rations、Backpack、Flingomatic。 |
| 农林 / Fields and trees | `farm` `fertilize_field` `fertilize_transplant` `timber_cleanup` `tend` `harvest` | Farm、Water、Nutrients、Resources、Timber。按地块轮次、植物状态、成熟度复查。 |
| 读书与资源 / Books and resources | `read_book` `harvest_book` `resources` `gather` `bulb_expedition` | Books、BookHarvest、Resources、House.pickup、BulbExpedition。处理读书后产物和跨区补给。 |
| 食物与仓储 / Kitchen and storage | `dragonpie` `recover_pot` `collect_dishes` `store` `food_storage` `tidy_ground` `recover_stolen` | Dragonpie、PartialPot、Cooking、Storage、FoodStorage。区分锅内、背包、容器和地面归属。 |
| 牛、交易与回家 / Animals and travel | `feed_beefalo` `care_beefalo` `close_pen` `bird_trade` `gold_trade` `scout_pig_king` `return_home` | Feed、Care、Trade、House.homeward。观察喂养、栏门、交换产物和归家位置。 |

[全部分派 / runTask](../autonomous_wickerbottom/scripts/wicker_worker_dispatch.lua) · [自主观察 / House](../autonomous_wickerbottom/scripts/wicker_housework.lua) · [远行 / Resources](../autonomous_wickerbottom/scripts/wicker_resources.lua) · [书籍 / Books](../autonomous_wickerbottom/scripts/wicker_books.lua)

<a id="cooking"></a>
## 08　烹饪、共享库存和回执 / Cooking and reservations

```mermaid
flowchart TD
  A["个人吃饭、路粮、专用菜、菜单指令<br/>Meals / rations / dish / order"] --> B["库存与保留量 · Pantry<br/>锁定、留种、家庭与个人预留"]
  B --> S["四份配料按成本搜索<br/>Solver → RecipeOracle"]
  S -->|预算耗尽 Pending| W["下一帧继续 · Resume"]
  W --> S
  S -->|可做 Feasible| J["分配空锅与用量 · cookJob<br/>intent / orderId / total"]
  J --> F["取料前再次检查剩余时间 ≥ 60 秒<br/>Ingredients.Eligible → WithdrawMany"]
  J -.->|撤回或失败 Cancel / fail| X["只释放该订单未开锅的预留<br/>Job.EndOrder"]
  X -.-> B
  F --> K["复核背包四份 → COOK<br/>Kitchen → native stewer"]
  K -->|不完整 Partial| R["recover_pot<br/>核对残留和所有权"]
  K -->|成功 Started| P["锅具回执 · Pot receipt<br/>orderId / batch / product"]
  P -->|本轮还有空锅 More batches| F
  P -->|本轮已开锅 Round started| H["原版收锅 · HARVEST<br/>比较产品、数量和归属"]
  H --> D["自吃、交付、冷藏或标记被取走<br/>Eat / deliver / chill / taken"]
  D -.->|余量变化 Stock changed| B
  R -.-> B
```

- 菜单先为奶奶预留个人所需，再给可用锅分配一轮。求解器每帧共用 300 次新配方求值预算，搜索有 8,000 次组合访问上限。Oracle 用已注册配方与原版候选判定，缓存上限 60,000。可能返回等待或找不到合格配方。
- The order worker reserves personal meals, plans free pots in rounds and uses ingredients already in the pack first. For withdrawals, older eligible units come first. Freshness ties favor the salt box, then the ice box, then other boxes. A finished pot updates the matching receipt even when somebody else has taken the dish.
- 做饭和烤食物无需聊天审批。菜单指令按箱取料，先开齐本轮的锅，再按距离收菜。同一箱可接收的成品一起存放，每份都核对收锅前的持有量。Cooking and roasting need no chat approval. The worker groups ingredients by source, starts the planned pots, then collects nearby dishes together. Each delivery protects the quantity already held before harvest.
- 取料、装锅和规划共用可用性规则。指南同步可用锅型，菜谱和指定配料按同一组锅验证。回执经 `wicker_cook_job` 更新，无需反向调用指南执行器。The shared job tracks each batch, including receipts after cancellation. The server rechecks pinned recipes against the available cookers.

[Cook job](../autonomous_wickerbottom/scripts/wicker_cook_job.lua) · [Eligibility](../autonomous_wickerbottom/scripts/wicker_ingredients.lua) · [Order cook](../autonomous_wickerbottom/scripts/wicker_command_cook.lua) · [Solver](../autonomous_wickerbottom/scripts/wicker_cook_solver.lua) · [Fetch](../autonomous_wickerbottom/scripts/wicker_cooking.lua) · [Kitchen](../autonomous_wickerbottom/scripts/wicker_kitchen.lua) · [Inventory](../autonomous_wickerbottom/scripts/wicker_inventory.lua) · [Storage policy](../autonomous_wickerbottom/scripts/wicker_storage.lua)

<a id="steps"></a>
## 09　任务、步骤与断点 / Task and step state

```mermaid
flowchart TD
  A["候选 · Consider<br/>新建或恢复同一目标"] --> P["准备 · prepare"]
  P --> B["BeginStep<br/>token / target / distance / deadline"]
  B -->|距离大于 2| T["移动 · travel"]
  B -->|近距离 Near| I["交互 · interact"]
  T --> I
  I --> R["Result 仅接收匹配 token 的首个回调<br/>Poll → confirm"]
  R --> V{"效果符合？<br/>Observed effect?"}
  V -->|是 Yes| S["Confirm → settle<br/>增加已确认步骤"]
  S --> G{"任务目标已达到？<br/>Goal or worker receipt?"}
  G -->|否 No| P
  G -->|是 Yes| Z["Finish completed<br/>写历史并释放"]
  V -->|否 No| E["原单重查或失败退避<br/>RetryStep / failed / Defer"]
  P -->|缺物资或等事件| W["Park · paused<br/>信号、签名、重试时间"]
  T -->|危险或新指令| H["interrupted<br/>保留绑定与进展"]
  E --> C["下轮重新观察 · Reconcile"]
  W --> C
  H --> C
  C -->|目标仍有效且可用| A
  C -->|更换或失效| X["retired · 旧目标退役"]
```

- **绑定 / Binding**　`quill/订单号`、实体 GUID、地块 site/round、书籍批次、资源组。`Consider` 可试探候选，真正发出步骤时确认切换。不同步骤的迟到回调受 token 隔离。A completed step does not by itself finish a multi-step goal.
- **等待 / Waiting**　`Park` 保存等待原因，条件签名变化或到期后再看。普通失败按相同原因与签名倍增，常规上限 40 秒。阻塞的家务长达 40 秒无进展时释放独占。信号等待与失败退避分别处理。A matching Guide step failure normally rechecks after one second.
- **防空转 / Stall guard**　同一目标相邻失败间隔不超过 20 秒且确认数没有增加，累计 3 次后从 5 秒开始倍增，上限 60 秒。新实体或新批次不继承旧目标的冻结。无具体绑定的任务按类别退避。强制移动、具名紧急任务与指定撤离任务豁免。A new target clears the old stall before availability is checked.
- **复活 / Revival**　等待原版死亡流程，搜索可用试金石并作祟。没有可用石头时尝试洞穴返程、回家或等队友。只有原版恢复控制才完成。Revival depends on available in-world resources.

[Binding](../autonomous_wickerbottom/scripts/robot/planning.lua) · [Machine, stalls and polling](../autonomous_wickerbottom/scripts/wicker_task_state.lua)

<a id="navigation"></a>
## 10　陆路、水路与待机 / Navigation

```mermaid
flowchart TD
  O["移动或赴点下线 · Orders.Move"] --> A{"距离 ≤ 1？<br/>Arrived?"}
  A -->|是 Yes| Z["清除移动单<br/>扩展家园或下一轮下线"]
  A -->|否 No| G{"离目标超过 16 且未在船上？<br/>Distant land start?"}
  G -->|是 Yes| L["Route.Status<br/>Move.Runtime 持有临时搜索"]
  L --> R["4 单位网格 A* 与原版并行<br/>Roads / walls / creep / keepout"]
  R -->|搜索中 Searching| W["原地等 0.5 秒再查<br/>Save only the destination intent"]
  W -.-> L
  R -->|找到 Found| N["Route.Next · 下一路点<br/>偏航则重算"]
  R -->|无陆路 None| B["Boat.Step<br/>船、下水、上船、划行、靠岸"]
  G -->|否 No| B
  N --> B
  B -->|普通步行 Walk| C["WALKTO → Actuator.Submit"]
  B -->|船上步骤 Boat action| S["原版动作 · Native step"]
  H["普通家务与待机<br/>House / Standby"] --> C
  C --> X["Nav.Plan<br/>直达、短绕行、长路、靠岸点"]
  X --> Y["Approach 复核落脚点<br/>另选接近角度或退避"]
  Y --> S
  S -.->|移动单复核 Move only| A
  S -.->|家务或待机 Other| U["各自检查到达或目标<br/>Worker-specific result"]
```

长路默认优先自有 A*，失败时才读并行的原版结果。最多 15,000 节点，每帧约 1.5 毫秒预算，缺少时钟时用节点预算。道路代价 0.75。一般家务用 `Brain.landRoute`，显式移动用 `Move.Runtime(move)`。读档从当前位置找路，已经在船上则重算登陆点。存档仅保留 `x / z / user / logout`。

A marked move can use the boat worker. Standby uses a walk action and counts arrival within 1.5 units. Ordinary work uses its own completion test. Manual maintenance marks and avoid marks update world policy independently of locomotion.

[Move state](../autonomous_wickerbottom/scripts/wicker_move_state.lua) · [Move and standby](../autonomous_wickerbottom/scripts/wicker_player_orders.lua) · [Nav](../autonomous_wickerbottom/scripts/wicker_land_navigation.lua) · [Long route](../autonomous_wickerbottom/scripts/wicker_long_route.lua) · [Boat](../autonomous_wickerbottom/scripts/wicker_boat_trip.lua) · [Approach](../autonomous_wickerbottom/scripts/wicker_approach.lua)

<a id="actions"></a>
## 11　原版动作如何落实 / Native control and confirmation

```mermaid
flowchart TD
  H["House.action / inventoryAction / point / work<br/>原版动作选择或构造"] --> B["Actuator.Submit<br/>手杖换装、寻路、接近点"]
  B --> T["BeginStep + flight<br/>绑定 token、目标、validfn、回调"]
  M["造物菜单 · MakeRecipeFromMenu<br/>原版已排队 BUILD"] -->|alreadyQueued| T
  T --> V{"目标、订单、家、光线与路径有效？<br/>Valid for this action?"}
  V -->|否 No| F["Result false<br/>停止旧动作、重查或退避"]
  V -->|新动作 New| A["playercontroller.DoAction<br/>locomotor → SGwilson"]
  V -->|已排队 Queued| P["跟踪原版执行<br/>Observe queued action"]
  A --> C{"回调或轮询 · Callback / Poll"}
  P --> C
  C -->|失败或超时| F
  C -->|开箱 RUMMAGE| W["做饭、收纳、还书和荧光果入库等一帧，其余等 3–5 秒<br/>Recheck range ≤ 4, opener and contents"]
  W --> I["原版容器转移 · Transfer"]
  O["已打开容器 · Open already"] --> I
  I -->|开锅 Cook| K["BufferedAction COOK.Do<br/>读取 stewer 与回执"]
  C -->|成功 Success| R["Result token → UpdateStep<br/>验证预期效果"]
  I -->|开箱后 Deferred| R
  K -->|开箱后 Deferred| R
  I -.->|已开箱 Immediate| Y["同轮 TRANSFER 确认<br/>Same-tick transfer"]
  K -.->|同步 Immediate| Y
  Y --> Z
  R -->|已确认 Confirm| Z["更新库存版本与检查点<br/>继续下一步或完成"]
  R -->|缺少效果 Missing| F
```

每次验证动作归属。昂贵的空间检查通常间隔 0.25 秒。`Poll` 在距离改善超过 0.4 或进入交互时更新进度。12 秒没有进展或超过 `max(25, 2 × 初始距离 + 15)` 秒会判超时。连续砍伐和开采在目标、位置与原版状态合适时按第 14 帧衔接。复核可能针对物品增量、目标状态、骑乘、制作产物或位置。缺少专用检查时可能依赖原版回调及 `wickerEffect ~= false`。

The controller, locomotor and stock state graph execute ordinary actions. A builder may have queued BUILD already. Open containers can transfer in the same tick, and the kitchen can execute COOK directly. Those synchronous paths can go straight to an immediate TRANSFER confirmation. The diagram groups their results at the confirmation boundary. They do not all issue a second controller action or have an independent world-effect assertion.

[Submit](../autonomous_wickerbottom/scripts/robot/actuator.lua) · [Native actions](../autonomous_wickerbottom/scripts/wicker_native_actions.lua) · [Step results](../autonomous_wickerbottom/scripts/wicker_task_state.lua) · [Immediate transfer](../autonomous_wickerbottom/scripts/wicker_brain.lua) · [Builder](../autonomous_wickerbottom/scripts/wicker_knowledge.lua)

<a id="feedback"></a>
## 12　学习、跨局恢复和故障边界 / Feedback and persistence

```mermaid
flowchart TD
  E["步骤、任务、受伤、死亡、订单<br/>Observed events"] --> H["Survivor.Record<br/>历史 128 / 事件 32"]
  E --> L["Learning<br/>危险格、指令时长、按季节记录结果"]
  H --> X["Experience<br/>模型 384 / 工作路线 128"]
  X -->|启用预测 Enabled| R["Rank<br/>耗时、失败率、用光、路程"]
  L -->|启用后 Hazard / prior| R
  L -->|启用预测 Enabled| U["指南状态与预计用时<br/>Status / order ETA"]
  Q["玩家指令、已确认进度、锅和预留<br/>Orders / checkpoints / receipts"] --> S["Survivor.OnSave<br/>保存角色和进度 · Resident state"]
  H --> S
  S --> W["原版世界序列化<br/>World save"]
  X --> W
  L --> W
  A["移动指令 · Marked move"] --> I["Move.Intent<br/>x / z / user / logout"]
  I --> S
  W --> O["OnLoad → LoadPostPass<br/>恢复引用，旧字段一次转换"]
  O --> M["恢复当前位置与平台<br/>重新寻路 · Replan"]
  O --> B["把旧任务放回 paused<br/>清除在途动作、复核绑定"]
  O --> Q
  M --> N["按现场重建候选<br/>Rebuild work from observations"]
  B -->|有效 Valid| N
  B -->|失效 Lost| T["丢弃无效断点<br/>Retire stale checkpoint"]
  T --> N
  D["遣散 · ForgetResident<br/>清空当事角色的任务与指令"] -->|再次召唤 Fresh summon| N
  N --> R
  R -.-> E
```

- `learning=false` 只记录。启用学习后，16 单位危险格最多 256 格，半衰期 3 个游戏日，行程扣分最多 15。普通低等级家务没有具体失败率时，至少三次成功或失败后才采用同季节统计。Record-only mode leaves ranking and ETA hints unchanged. Learned costs and the seasonal fallback require learning to be enabled.
- 中途存档不会保存寻路函数。此前已在世界解析阶段失败的快照不能由组件修复。A restored task must pass a new target check. Transient actions, callbacks and navigation state are rebuilt.
- `wicker_debug_log`、`wicker_activity` 和离线 `wicker_performance` 分别提供日志、可见状态与性能记录。测试模块和兼容组件不参与普通任务排序。Logging, visible labels, test fixtures and legacy migrations are separate from policy.

[Experience](../autonomous_wickerbottom/scripts/components/wicker_experience.lua) · [Learning](../autonomous_wickerbottom/scripts/robot/learning.lua) · [Save](../autonomous_wickerbottom/scripts/components/wicker_survivor.lua) · [Restore](../autonomous_wickerbottom/scripts/wicker_task_state.lua) · [Structural scanner](../playtest/architecture_scan.py)
