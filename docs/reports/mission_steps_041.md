# E11 主线节点的通用交互原语 / Mission step primitives（0.4.1）

2026-12-18 · 对应 [计划单 E11](../../DEVELOPMENT_PLAN.md#endgame)，承接 [E02 任务层](mission_041.md) 和 E08 判据。未提交、未上传创意工坊、未改战斗文件。

**第二批（同日，见各节标注“第二批”处）**：新增 `travel`、`craft`、`work` 三类原语，步骤节点从 8 个增到 21 个。隔离离线的地面加洞穴双分片专服上，`celestial_C004` 的旅行步骤让她自己打开洞口、用原版 MIGRATE 下洞、活着回家，并按带回的事实重新判定（这个世界里洞口附近没有荧光果平原，判定为未完成并进入 240 秒退避，到时重新请求）。`craft` 用一条测试步骤在专服上走通了“找到科技站、走到身旁、原版制作、判据确认”。月线自主推进现在停在 C005（远古遗迹在洞穴深处，洞里还不执行步骤），见[第 5 节](#gaps)。`deploy`、`build`、`wait` 没有做。

**结论（第一批）**：任务层的节点现在可以用数据声明“怎么做”。新增三类原语 `find`、`use`、`interact`，由通用技能 `mission_step` 逐步变成原版 `BufferedAction` 并用原版状态核对。本轮给 8 个节点填了步骤数据（月线 5 个、暗影线 3 个同名节点）。隔离离线专服上，`celestial_C010` 修复月亮石由她自己走到记忆中的位置、用原版 REPAIR 完成，并由节点判据确认、主线推进到 `celestial_C011`。其余 189 个节点仍是 `unassigned`，缺口见[第 5 节](#gaps)。

## 1. 节点按所需交互的分类

200 个节点（月线 107、暗影线 93）在本轮之前是 3 个 `boss_fight` 加 197 个 `unassigned`。按“完成这个节点最后一步需要的原版交互”给每个节点定一个主类别；到达目标之前还需要的其他能力记在“还需要”一栏（逐节点见[附录](#appendix)）。分类依据是攻略数据 `celestial.json`、`shadow.json` 的节点标题、步骤和材料，是人工判断，没有逐个对照原版 prefab。

| 类别 | 需要的原版交互 | 月线 | 暗影线 | 现状 |
| --- | --- | ---: | ---: | --- |
| F 找到并走近 / find | 看见实体或踏入群系：走到记忆中的位置，没有记忆就请求探索 | 16 | 23 | `find`（已接通） |
| U 对实体使用携带物 / use item | GIVE、REPAIR 等“物品对实体”的原版动作，核对实体状态或物品减少 | 22 | 8 | `use`（已接通 GIVE、REPAIR） |
| I 场景交互 / interact | ACTIVATE、PICK、PICKUP 等不拿物品的场景动作 | 5 | 6 | `interact`（已接通 ACTIVATE、PICK、PICKUP） |
| C 制作入包 / craft | 在指定科技站或 NPC 旁制作、烹饪，结果是物品进背包 | 10 | 4 | `craft`（第二批接通：先走到站旁，再用原版制作；NPC 旁制作和烹饪没接） |
| B 放置、部署、施工 / build | DEPLOY、建造建筑、CONSTRUCT 施工界面、把部件装到指定位置 | 16 | 5 | 缺：`deploy`、`build`、`construct`（要选点或开容器界面） |
| W 对实体做工 / work | MINE、HAMMER、NET 等工具动作，直到目标被打开 | 4 | 3 | `work`（第二批接通 MINE、HAMMER、CHOP、DIG，走 `house:work`；NET 没接） |
| N 物品栏内动作 / inventory | 阅读瓶中信、学习蓝图、装备指定物品 | 2 | 1 | 缺：`inventory`（可复用 `house:inventoryAction`） |
| E 装备后对目标施法 / cast | CASTSPELL：拆解魔杖对唤月者魔杖 | 1 | 1 | 缺：`cast`，且节点判据是待核实的 `deconstruct` |
| T 等待世界事件 / wait | 满月、新月、下雨下雪、季节、机关计时 | 1 | 1 | 缺：`wait`（读 `TheWorld.state`，期间要让出工人） |
| V 到达另一分片或海上地点 / travel | 下洞、出海、穿过触手洞或漩涡后才谈得上交互 | 3 | 4 | `travel`（第二批接通“去洞穴一趟”，搭现有采荧光果行程；出海、虫洞没接） |
| M 搬运重物与打捞 / haul | 背负祭坛部件、棋子，用绞盘从海底吊起 | 2 | 0 | 缺：重物搬运和绞盘 |
| P 专属机关 / puzzle | 合奏机踩点、瓦格斯塔夫递工具、远古宝箱摆放、圣殿试炼、引导织影者 | 4 | 8 | 缺：每个都要专门的做法，不适合通用原语 |
| K 战斗 / fight | 击杀非终点的敌人或 Boss | 10 | 11 | 战斗模块归 Codex；任务层只需把节点交给现有战斗入口 |
| G 容器节点 / group | 自身没有动作，由子节点完成 | 9 | 17 | 不需要技能；有材料的组节点由 `Mission.Focus` 下钻到第一个未完成的子任务 |
| A 终点 Boss 战 / boss_fight | E01 承诺窗口加 Boss 剧本 | 2 | 1 | 已有 `boss_fight` |
| 合计 | | 107 | 93 | |

“还需要”一栏出现最多的是 V（先到另一分片或海上，28 个节点），其次是 T（等世界事件，10 个）和 K（先打一仗，3 个）。

第一批接通的三类（F、U、I）共 80 个节点，占 40%。其中 44 个没有“还需要”：第一批填了 8 个；第二批逐个核对了另外 36 个，能填的填了 6 个，其余 30 个各有不能填的原因，见[第 5 节](#gaps)。

## 2. 步骤格式

纯模块 [`robot/steps.lua`](../../autonomous_wickerbottom/scripts/robot/steps.lua)，数据在 [`robot/mission_steps.lua`](../../autonomous_wickerbottom/scripts/robot/mission_steps.lua)（节点 ID → 有序步骤表）。

| 字段 | 说明 |
| --- | --- |
| `op` | `find`（找到并走近）、`use`（对实体使用携带物）、`interact`（不拿物品的场景动作）；第二批新增 `work`（用工具对实体做工）、`craft`（制作）、`travel`（去另一分片） |
| `action` | 原版动作名。`use`：`GIVE`、`REPAIR`；`interact`：`ACTIVATE`、`PICK`、`PICKUP`；`work`：`MINE`、`HAMMER`、`CHOP`、`DIG`。其他动作校验不通过 |
| `product` | `craft` 要做出的物品（配方名）。配方的原材料缺口并入当前阶段的任务层目标 |
| `shard` | `travel` 要去的分片（目前只有 `cave` 会被执行）。`travel` 不带 `target` |
| `item`、`count` | `use` 需要携带的物品和数量。缺的部分并入当前阶段的任务层目标，由现有的获取链去凑 |
| `target` | `{prefab={…}, shard="surface"|"cave"}`，目标实体的 prefab 备选和所在分片。`craft` 的 `target` 是科技站，可省略（省略时只用家里已有的站） |
| `done` | 完成判据，用 E08 的规则写法（`inventory`、`discover`、`state`、`any`、`all` 等），只读原版状态。不可读的规则（`observation`、`unsupported`、`deconstruct`）校验不通过 |

例子（修复月亮石）：

```lua
celestial_C010={
    {op="use",action="REPAIR",item="moonrocknugget",count=1,
        target={prefab={"moonbase"},shard="surface"},
        done={"any",{{"state",{"moonbase"},{animation="full"}},
            {"state",{"moonbase"},{animation="recharging_full"}},
            {"state",{"moonbase"},{animation="fix_full"}}}}},
}
```

约定：

- **不存游标**。`Steps.Current` 每次从各步的 `done` 重新算出当前步，最后一个已满足的步骤之前都算完成。读档后从世界当前状态接着做，不依赖存档里的进度。
- **失败有原因和退避**。`Steps.Fail` 记下原因，10 秒起、每次翻倍、封顶 480 秒；退避期间技能不出选项，原因写进 `owner.missionStep` 和大模型简报（关注点 `mission_step_held`）。退避只记在本次会话里，读档后清零。一次洞穴往返没带回判据用更长的退避（`Steps.TRIP_BACKOFF`：240 秒起、翻倍、封顶 1920 秒，即半天到四天）。
- **旅行步骤永远可执行**。别的步骤遇到读不到的判据会停下（`unreadable`）；`travel` 的判据本来就只能在另一分片读，去一趟正是读它的办法，所以 `Steps.Current` 不把它算作读不到。
- **延迟生效的交互**。`interact` 提交后判据没变，先等（`Steps.Await`，5 秒，最多 2 次），第三次仍没变才算失败。
- **校验**。`Steps.Validate` 拒绝未知 `op`、未接通的动作、缺 `item`、缺 `target.prefab`、不可读或空的判据。单测对全部已发布数据跑一遍校验。

`Steps.Plan(step, view)` 是纯函数，根据“身上有没有、家里有没有、眼前有没有、记不记得在哪”给出下一步意图：

| 意图 | 条件 | 技能的做法 |
| --- | --- | --- |
| `blocked` | 目标在另一分片 | 不出选项，写明原因（等 `travel` 原语） |
| `fetch` | 物品在家里的容器里 | 用现有 `house:fetch` 取出 |
| `need` | 物品没有 | 不出选项；缺口已在任务层目标里 |
| `act` | 目标在视野内（30 格） | 提交 `step.action` |
| `watch` | `find` 的目标在视野内 | 不动，等事实记录让判据成立 |
| `walk` | 记得目标位置 | 走到离该位置 4 格处 |
| `forget` | 已在记忆位置 6 格内却看不到 | 删掉这条记忆 |
| `explore` | 没有任何线索 | 向 `wicker_explore` 请求探索 |
| `trip` | `travel`：不在目标分片 | 不出选项；挂出一条旅行请求，由洞穴行程接走（见第 3 节） |
| `seek` | `travel`：已在目标分片 | 不动；她在那里看到的东西由事实记录 |
| `craft` | `craft`：现有制作规划说“现在能做” | 调 `wicker_knowledge.Craft`（原版 `builder:MakeRecipeFromMenu`） |
| `need` | `craft`：原材料不够 | 不出选项；缺的原材料已并入任务层目标 |
| `approach` | `craft`：材料够、科技站在视野内但不在身旁 | 走到离站 1.5 格内，让原版制作组件把它认作当前科技站 |
| `blocked` | `craft`：站在科技站旁仍不能做，或玩家没有允许制作这件东西 | 不出选项，写明原因 |

## 3. 通用技能 `mission_step`

[`wicker_mission_steps.lua`](../../autonomous_wickerbottom/scripts/wicker_mission_steps.lua)，走既有路径，没有旁路：

| 环节 | 改动 |
| --- | --- |
| 观察 | `robot/observation.lua` 调 `Skill.Observe`，结果放在 `s.missionStep`（1 秒缓存）。危险、玩家指令、移动指令期间返回“busy” |
| 决策 | `wicker_decision.lua` 一行 `add("mission_step", …)` |
| 任务 | `robot/tasks.lua` 一行 `task("mission_step", …)`；`robot/goals.lua` 把它归到 `mission` 来源，沿用任务层的 2.5 档（高于日常杂务，低于生存需求、危险和玩家指令） |
| 执行 | `wicker_worker_dispatch.lua` 一行 `def("mission_step", …)`，只有带 `STEP_` 标签、非走路且确认生效的动作才算任务完成 |

动作全部经 `house:action`（内部用玩家自己的 `playeractionpicker` 取动作）和 `BufferedAction(WALKTO)` 提交，不改属性、不刷物品。动作结束后重新读原版状态：判据成立或物品被消耗才算这一步有效，并立刻让任务层重算阶段。

配套改动：

- **组节点下钻**。原先带材料的组节点（如 C001）本身就是当前阶段，子任务永远轮不到。新增 `Mission.Focus`、`Mission.Carry`：阶段不变，另给出 `focus`（组内第一个未完成的任务）及其技能和步骤，并把该节点的材料和步骤物品并入阶段目标。`Mission.Stage` 没改，原有单测不变。
- **离家也能看见**。原先任务层事实只看家附近的实体。`wicker_mission_facts.lua` 新增每 2 秒一次、半径 30 的环视，记录看到的步骤目标（`seen`）和位置（`places`，存在地图存档里）；`robot/atlas.lua` 新增 `Atlas.Named` 供查询已命名地点。
- **找不到就探索**。`explore` 意图用理由 `mission-step <节点>: find …` 向 `wicker_explore` 提请求；已有非任务层的探索请求（如开局找建家点）时不覆盖它，因为她同样在走向新地方。不再需要时只撤回自己的请求。
- **简报**。`robot/brief.lua` 的 `mission` 增加 `focus` 和 `step`，新增关注点 `mission_step_held`。第二批：`step` 带 `product`、`shard`，阶段带 `travel`。

### 旅行怎么走 / How a journey runs

洞穴往返只有一条现成的完整链路：采荧光果行程 `wicker_bulb_expedition`（出发前检查食物、光源和身体状态，白天走地表路段，必要时用原版 MINE 打开堵住的洞口，用原版 MIGRATE 下洞，洞里在楼梯周围一定半径内找荧光花，按光照、饥饿、血量决定何时折返，沿原路回家）。跨分片的交接和存档接力在 `components/wicker_shard_travel`，它只放行 `kind="bulbs"` 的行程。`travel` 没有另写一套，也没有改这个组件：

1. 技能看到当前步骤是 `travel` 且她不在那个分片，就在 `owner.missionTrip` 挂一条请求（主线、节点、第几步、分片）。请求每次观察重算，不存档；危险、玩家指令期间或步骤在退避时撤回。
2. 采荧光果行程在起草新行程时读这条请求（`Skill.TripWanted`）。有请求时，出发条件里“家里缺荧光果”和“有冰箱空位”两条不再要求，其余安全条件照旧；计划采集量不低于 40；行程带上 `mission={line,node,index}`，随行程数据一起过分片。目标层把这趟行程记到 `mission` 来源（2.5 档）。
3. 她在洞里站过的房间、看到的目标由 `wicker_mission_facts` 记在洞穴分片的地图存档里，回地面时随地图一起带回。
4. 行程在家里结束时调 `Skill.TripEnded`：判据成立就清掉退避并让任务层重算；不成立就按旅行退避记一次失败，原因里带行程自己的结束理由。

配套：`Mission.Carry` 把“判据读不到、但当前步骤是旅行”的阶段从 `unreadable` 改成 `active`，并标上 `travel`；否则这种阶段永远轮不到执行。

**能走多远**：只到采荧光果行程的搜索范围（楼梯周围 60 + 计划采集量，即 100 格左右，沿着荧光花走）。洞里的通用大脑还不运行（洞里没有“家”），所以 `travel` 现在只能让“在洞里看见或踏入某处”这类判据成立，不能在洞里执行别的步骤（制作、使用物品、交互）。

### 制作怎么走 / How a craft runs

`craft` 没有另写收集或制作逻辑：

- 能不能做、怎么做，问的是议程制作同一个规划器 `wicker_knowledge.Plan`；做的是 `wicker_knowledge.Craft`，它已经会从家里的容器取料、走到家里的科技站、先做中间产物，并经过玩家的制作许可（`wicker_craft_permission`）。她的许可提问还没被回答时，这一步不算失败，由大脑按既有做法挂起任务等回答；玩家禁止制作这件东西时，步骤状态是 `blocked`。
- 原材料缺口用 `robot/craft_goal.Needs` 展开到原材料，经 `Mission.Carry` 并入当前阶段的任务层目标，由现有的获取链去凑。
- 新增的只有一件事：科技站不在家的范围内时，先按 `find` 的办法找到它（视野、记忆位置、请求探索），走到身旁，再交给上面的制作。

## 4. 已填步骤的节点

| 节点 | 步骤 | 判据（原版状态） | 验证 |
| --- | --- | --- | --- |
| `celestial_C003`、`shadow_S003` 寻找洞穴入口 | `find` `cave_entrance` / `cave_entrance_open` | 在地面见过其一 | 专服：步骤状态为 `explore` 且探索请求在位；未等到真的找到 |
| `celestial_C009`、`shadow_S052` 寻找月亮石 | `find` `moonbase` | 在地面见过 | 专服：看到夹具放置的月亮石后判据成立（不是世界自带的那块） |
| `celestial_C010`、`shadow_S053` 修复月亮石 | `use` REPAIR `moonrocknugget` → `moonbase` | 月亮石动画为 `full` / `recharging_full` / `fix_full` | **专服：完整执行并由判据确认**（月线；暗影线同一份数据，只做了单测） |
| `celestial_C017` 激活远古档案馆 | `use` GIVE `opalpreciousgem` → `archive_switch` | 3 个开关动画为 `idle_full` | 仅单测；洞穴节点，测试世界没有洞穴 |
| `celestial_C018` 激活知识饮水机 | `interact` ACTIVATE `archive_lockbox_dispencer`，再 PICKUP `archive_lockbox` | 背包里有 `archive_lockbox` | 仅单测 |
| `celestial_C004`、`shadow_S004` 探索地下寻找荧光果平原（第二批） | `travel` 去 `cave` | 在洞穴里站进过 `LightPlantField` 房间 | 见下方“第二批证据” |
| `celestial_C007`、`shadow_S050` 制作唤星者魔杖（第二批） | `craft` `yellowstaff`，站 `ancient_altar` / `ancient_altar_broken`（洞穴） | 背包里有 `yellowstaff` | 仅单测；洞里不执行步骤。`craft` 原语本身用测试步骤在专服上验证过 |
| `celestial_C008`、`shadow_S051` 制作拆解魔杖（第二批） | `craft` `greenstaff`，同一个站 | 背包里有 `greenstaff` | 同上 |
| `celestial_C025` 找到并开采吸引人的结构（第二批） | `work` MINE `moon_altar_rock_glass`、`_seed`、`_idol` 各一步 | 依次见过 `moon_altar_glass`、`_seed`、`_idol`（每步判据包含前面各步） | 仅单测；月岛要渡海 |
| `shadow_S015` 找到三种破损大理石雕像（第二批） | `find` `sculpture_knightbody`、`sculpture_bishopbody`、`sculpture_rookbody` 各一步 | 三种都在地面见过 | 仅单测 |
| `shadow_S095`、`S096`、`S097` 找到可疑大理石（第二批） | `find` `sculpture_knighthead` / `sculpture_bishophead` / `sculpture_rooknose` | 见过该部件，或对应雕像已修好（节点原判据） | 仅单测 |
| `shadow_S034` 找到远古大门（第二批） | `find` `atrium_gate`（洞穴） | 在洞穴见过 | 仅单测；洞里不执行步骤 |
| `shadow_S035` 将远古钥匙插入大门（第二批） | `use` GIVE `atrium_key` → `atrium_gate`（洞穴） | 大门动画为 `idle_active` 等四种激活状态（节点原判据） | 仅单测；洞里不执行步骤 |

原版依据：`prefabs/moonbase.lua`（`repairable` 材料 MOONROCK，损坏时工作量 4、完整 6，一块月岩补 2，修好后移除 `repairable` 并播 `fix_full` → `full`）、`prefabs/archive_props.lua`、`prefabs/archive_lockbox.lua`。第二批：`recipes.lua`（`yellowstaff`、`greenstaff` 都是 `TECH.ANCIENT_TWO`、不可永久解锁）、`prefabs/altar_prototyper.lua`（`ancient_altar` 和 `ancient_altar_broken` 两个科技站）、`prefabs/moon_altar_pieces.lua`（三种 `moon_altar_rock_*` 可 MINE，开出对应的 `moon_altar_*`）、`prefabs/sculptures.lua` 和 `prefabs/sculpture_pieces.lua`、`prefabs/atrium_gate.lua`（`trader` 只收 `atrium_key`）、`map/rooms/cave/mud.lua`（房间 `LightPlantField`）。

### 证据

**离线检查**

- `playtest/unit/mission_steps.lua`：格式校验的各种错误、已发布数据全部通过校验（8 个 `mission_step`、3 个 `boss_fight`、189 个 `unassigned`）、游标（含“读档后从当前状态重算”）、退避和 `Await`、`Steps.Plan` 的 8 种意图、`Mission.Focus` / `Carry`、目标层归属（来源 `mission`、2.5 档）、带桩的实机技能（探索请求、走向记忆位置、动作结果核对、失败退避）、简报关注点。
- `sh playtest/run_unit.sh`：`pass=183 fail=0`（本轮之前 182）。
- `python3 playtest/architecture_scan.py`：仍是原有 5 条，全部在战斗文件（三组循环导入、`wicker_combat_toad` 的饥饿阈值、未归类的 `wicker_combat_wag_supply`），本轮没有新增。

**隔离离线专服**（`python3 playtest/steps_world.py --limit 240 --timescale 2`，夹具 [`playtest/fixtures/steps.lua`](../../playtest/fixtures/steps.lua)）

冒烟模式的全新地面世界，真实大脑，夹具不驱动她。夹具只布置场景：设家、给 6 份肉丸、在 22 格外放一块损坏的月亮石、把她放到离月亮石 45 格处（视野 30 格之外）、给 1 块月岩；其余只读原版状态。共跑了四次，第三、第四次通过，都是 10 项检查加 4 条日志全过（记录：[第三次](mission-steps-20261218/steps_world_run3.txt)、[第四次](mission-steps-20261218/steps_world_run4.txt)）。第三次运行的关键日志（游戏时间 2 倍速）：

```
00:00:20 MISSION celestial celestial_C001 active focus=celestial_C003 skill=mission_step
00:00:20 STEP celestial_C003#1 find explore: find cave_entrance/cave_entrance_open
00:00:35 [Steps] STONE placed d=22 work=4 of 6 repairable=true
00:00:54 MISSION fact seen moonbase shard=surface
00:00:54 MISSION celestial celestial_C010 active skill=mission_step
00:00:55 STEP celestial_C010#1 REPAIR need: needs moonrocknugget to REPAIR moonbase
00:00:55 [Steps] AWAY set down d=45 sight=30
00:00:55 [Steps] ROCK given rocks=1
00:01:01 STEP celestial_C010#1 REPAIR walk: go to the moonbase seen earlier
00:01:02 TASK mission_step selected cause=go to the moonbase seen earlier
00:01:04 TASK mission_step step cause=native action completed action=STEP_WALK
00:01:05 STEP celestial_C010#1 REPAIR moonbase done=true
00:01:05 MISSION celestial celestial_C011 unreadable
00:01:05 RELAY celestial celestial_C010 day=0 version=0.4.0
00:01:05 HOUSEWORK REPAIR moonbase succeeded
00:01:05 TASK mission_step completed cause=goal observed
```

夹具读到的原版状态：月亮石工作量 4 → 6，月岩 1 → 0，动画为修好状态，`repairable` 组件已被原版移除，阶段从 `celestial_C010` 变为 `celestial_C011`，执行的任务是 `mission_step`。没有月岩时这一步不动作，阶段目标里出现 `moonrocknugget=1`。

需要如实说明的几点：

- **第一次运行暴露了一个真缺陷，已修**。走向记忆位置的那一步原先在“目标进入视野”时让走路动作失效，执行层把它记成动作失败，任务被搁置，开局探索接手把她带走；两分钟里在“走过去”和“可以修”之间来回十多次，一次也没修成。现在走路走到底，终点设在离记忆位置 4 格处，到了再由下一次观察决定动作或删除记忆。
- **第二次运行**月亮石一直在视野内（22 格），她直接走过去修好，夹具第一项检查写得过严而判失败（见下一条）。之后夹具增加了“放到视野之外”这一步，第三次运行才覆盖到“走向记忆位置”。
- **夹具第一项检查改过一次**。原先要求探索请求是技能自己提的（理由以 `mission-step` 开头）。实际上全新世界里开局的“找建家点”请求一直在位，技能按设计不覆盖它。现在检查的是“步骤状态为 `explore` 且有探索请求在位”，并另记一行 `NOTE explore_frontier_ran=… own_request=…`（第三次运行两项都是 `false`：检查时她在采集，探索任务稍后才开始；第四次 `explore_frontier_ran=true`）。
- **“走向记忆位置”的起点不是 45 格**。她被放下时开局探索的走路还在进行，步骤状态要到下一次观察才更新；`mission_step` 的走路开始时，第三次运行她离月亮石约 32 格，第四次 41 格，都在视野之外。
- C009 的成立靠的是夹具放置的月亮石，不是她探索到世界自带的那块。

### 第二批证据 / Second batch

**离线检查**

- 新增 `playtest/unit/mission_steps_more.lua`：三类新原语的格式校验；旅行步骤的游标（判据读不到也可执行，别的步骤仍停下）；`Steps.Needs` 把配方原材料并入目标；旅行退避（240 秒起，封顶 1920 秒）；`Steps.Plan` 的新意图；`Mission.Carry` 把“读不到但当前步骤是旅行”的阶段改成可执行；目标层把带节点的洞穴行程记到 `mission` 来源；带桩的技能：挂出和撤回旅行请求、把行程的等待原因带进步骤状态、行程回来后的两种结局、制作的各个阶段（缺料、找站、走近、制作、制作失败、等制作许可）、做工。原有 `playtest/unit/mission_steps.lua` 的节点计数改为 21 个 `mission_step`、3 个 `boss_fight`、176 个 `unassigned`。
- `sh playtest/run_unit.sh`：`pass=186 fail=0`（含原有的 `bulb_expedition.lua`、`shard_handoff.lua`，以及同期别的会话新增的两项）。
- `python3 playtest/architecture_scan.py`：仍是原有 5 条，全部在战斗文件，没有新增。

**双分片专服：C004 的旅行步骤**（`python3 playtest/mission_trip_world.py --again`）

全新的地面加洞穴联机集群，真实大脑，夹具不驱动她。夹具只布置场景：在一个真实洞口 14 格外设家（火坑），不放冰箱（这样普通的采荧光果行程没有理由出发：夹具读到它自己的出发量是 0），给矿工帽、鹤嘴锄、4 块肉干和少量草枝木头，时钟设为全天白昼；其余只读两个分片的原版状态。洞口是按“对应的洞穴楼梯离荧光果平原里的天然荧光花最近”挑的，这个世界里最近的也有 277 格，超出行程的搜索范围，所以这次看到的是“没带回判据”的结局。11 项检查全过（[记录](mission-steps-20261218/trip_world_run1.txt)）。关键日志（地面分片，除标注外）：

```
00:00:18 STEP celestial_C003#1 find watch: cave_entrance/cave_entrance_open in sight
00:00:18 MISSION fact seen cave_entrance shard=surface
00:00:21 MISSION celestial celestial_C004 active skill=mission_step
00:00:23 STEP celestial_C004#1 travel trip: go to the cave shard
00:00:29 DECIDE take bulb_expedition from=explore_frontier reason=seek lightbulbs in the connected caves
00:00:30 [TripQA] state stage=celestial_C004 status=active travel=cave step=1:trip want=celestial_C004 trip=outbound mission=celestial_C004 task=bulb_expedition
00:00:33 [TripQA] MINE target=cave_entrance range=1.5            （6 次，堵住的洞口被凿开）
00:00:37 [TripQA] MIGRATE target=cave_entrance_open range=1.5
00:00:39 洞穴 [TripQA] cave arrival epoch=1 from_exit=2
00:01:31 洞穴 [TripQA] cave room=CaveExitTask3:BG_90:BGSinkhole from_exit=24
00:02:10 洞穴 [TripQA] cave MIGRATE target=cave_exit picks=13 bulbs=19 field=false rooms=cave:CaveExitTask3:0:CaveExitRoom,cave:CaveExitTask3:BG_90:BGSinkhole
00:02:15 [TripQA] back epoch=2 bulbs=19 alive=true
00:02:18 STEP celestial_C004#1 travel failed: the cave trip came back without it (no safe unexplored passage) (retry in 240s, failures=1)
00:02:18 TASK bulb_expedition completed cause=no safe unexplored passage
00:02:24 [TripQA] settled stage=celestial_C004 status=active focus=celestial_C004 step=1:backoff want=nil trip=false wait=240 field=false alive=true
00:06:20 STEP celestial_C004#1 travel trip: go to the cave shard          （退避到时，重新请求）
```

这次运行确认了：看到洞口使 C003 成立；C004 的判据只能在洞里读，阶段靠旅行步骤变成可执行；请求被采荧光果行程接成一趟带节点标记的行程；她用原版 MINE 打开洞口、用原版 MIGRATE 下洞和回来；洞里站过的房间被记下并带回地面（地面读到“去过洞穴，没有荧光果平原”）；行程结束后步骤按事实判为未完成，进入 240 秒退避并撤回请求；到时重新请求。

**没有确认的**是“判据成立”的结局：这个世界的洞口附近没有荧光果平原，“站进平原、回家后 C004 成立、主线推进”只有单测。

**第二次运行（另一个随机世界）没有跑完，原因在别处**（[记录](mission-steps-20261218/trip_world_run2.txt)）。前 5 项检查同样通过（C004 变成可执行、行程带节点标记、原版 MIGRATE 下洞、到达洞穴）；这个世界里最近的平原离楼梯 290 格。她在洞里搜到“没有安全的未探索通道”后开始原路返回，走进有环境光的房间（`GreenMushMeadow`，离楼梯 41 格）时卡住：生存模块的 `prepare_survival` 认为矿工帽闲置，把它收起来（`save minerhat fuel for nightfall`，动作 `STOW_UNUSED_GEAR`），采荧光果行程下一步又把它戴上（`EQUIP minerhat`），两个任务每秒交替一次，15 分钟里交替了一千多次，她没有再移动，测试超时。这个循环不涉及主线步骤的代码（收帽子的判断在 `wicker_survival.lua` 的 `gearToPack`，戴帽子在行程自己的照明准备里），普通的采荧光果行程走进同样的房间也会遇到；第一次运行里它只出现了 3 次，没有卡住。没有在本项里修，记为交给生存和行程负责方的问题。

**两个世界给出的另一个事实**：两次挑的都是离荧光果平原最近的洞口，距离分别是 277 格和 290 格，而行程只搜楼梯周围 100 格左右。也就是说，**靠现在这趟行程，C004 在多数世界里不会成立**；旅行步骤解决的是“主线能自己下洞并把所见带回来”，要真正找到平原，还得让她在洞里走得更远（见第 5 节）。

**单分片专服：`craft` 原语**（`python3 playtest/steps_world.py --case craft --limit 240 --timescale 2`，夹具 [`playtest/fixtures/steps_craft.lua`](../../playtest/fixtures/steps_craft.lua)）

已发布的制作节点都要洞里的远古伪科学站，地面世界做不到。所以这里用一条**只在测试服务器内存里的测试步骤**（不是发布数据）顶替 C003 的步骤：在家的范围之外的科学机器旁做一把黄金斧头（`goldenaxe`，她需要站在科学机器旁才能做）。夹具给出玩家对这件产品的制作许可（和别的制作夹具一样）、2 块金子和 4 根树枝，并在离家 60 格处放一台科学机器。跑了两次：

- [第一次](mission-steps-20261218/craft_world_run1.txt)：夹具把她放到离机器 24 格处时她手上的采集动作没清掉，她直接走开了；约 65 秒后她在探索途中自己看到了这台机器，走到身旁做出了斧头。10 项检查里 9 项通过，没过的一项是夹具写错了（用树枝数量差判断消耗，而她一路在捡树枝）。
- [第二次](mission-steps-20261218/craft_world_run2.txt)：夹具放下她时清掉手上的动作，消耗改为读原版制作组件的 `builditem` 事件。10 项检查加 3 条日志全过：

```
STEP celestial_C003#1 craft need: needs goldnugget x2, twigs x4 to make goldenaxe
[Steps] PASS the recipe's raw materials are published as mission targets | goldnugget=2 twigs=4
STEP celestial_C003#1 craft explore: find researchlab
[Steps] LAB placed from_home=60 home_scene=28 her_d=24 sight=30
STEP celestial_C003#1 craft approach: stand beside the researchlab to make goldenaxe
MISSION fact seen researchlab shard=surface
DECIDE take mission_step from=harvest reason=stand beside the researchlab to make goldenaxe
TASK mission_step step cause=native action completed confirmed=1 action=STEP_WALK
STEP celestial_C003#1 craft craft: make goldenaxe
TASK mission_step step cause=native action completed confirmed=2 action=craft_goldenaxe target=goldenaxe
[Steps] PASS the vanilla builder reported the axe and its ingredients were consumed | builditem=goldenaxe, gold 2 -> 0, twigs 4 -> 0 (given 4)
[Steps] PASS the vanilla builder took the station as its prototyper
[Steps] PASS the step's own rule ended the step | step=complete
```

<a id="gaps"></a>

## 5. 缺口 / Gaps

**主线实际会卡在哪（第二批之后）**：C003 找到洞穴入口之后，C004（荧光果平原）现在由 `travel` 步骤接手，她会自己下洞一趟；但行程只搜楼梯周围 100 格左右，两个测试世界里平原都在 277 格以外，所以 C004 多半仍不会成立，她会按退避每隔半天到四天再下去一趟。之后的 C005（找到远古遗迹）、C006（凑宝石）、C007 / C008（在远古伪科学站旁做两把魔杖）都在洞穴深处：C005 没有步骤，C007 / C008 有步骤数据但洞里不执行步骤。月线自主推进现在停在 **C005**。要越过它，需要洞里也运行通用大脑（洞里临时设家或把洞穴当作一次带目标的远征），这是比原语更大的一块。C010 之后的 C011（月亮石袭击）判据含待核实的 `deconstruct`，仍读不到。

按类别还缺的原语：

| 类别 | 节点数（月 / 暗） | 现状和还缺什么 | 可复用的现有能力 |
| --- | ---: | --- | --- |
| V 分片或海上到达 | 3 / 4 主类，另有 28 个节点前置需要 | `travel` 已接通“去洞穴一趟并带回所见”。还缺：在洞里执行步骤、走到洞里指定地点（遗迹、档案馆、中庭）、出海、虫洞 | `wicker_shard_travel`、采荧光果行程；航海是 E07 |
| C 制作 | 10 / 4 | `craft` 已接通“走到站旁再做”。还缺：在 NPC 旁制作（瓦格斯塔夫、寄居蟹奶奶）、烹饪、需要蓝图的配方（`TECH.LOST`：天体探测仪、铥矿捕虫网、精炼粉尘等，先要有“学蓝图”的物品栏动作） | `wicker_knowledge.Craft`、`robot/craft_goal` |
| B 放置、部署、施工 | 16 / 5 | 没做。`deploy`、`build`、`construct`：要选落点或打开施工容器 | 建家的选点和建造 |
| W 做工 | 4 / 3 | `work` 已接通 MINE、HAMMER、CHOP、DIG。还缺 NET（捕虫网类）和要先渡海、下洞才够得着的目标 | `house:work` |
| N 物品栏内动作 | 2 / 1 | 没做。`inventory`：读瓶中信、学蓝图 | `house:inventoryAction` |
| E 施法 | 1 / 1 | 没做。`cast`：拆解魔杖对唤月者魔杖；节点判据 `deconstruct` 还是待核实 | 无 |
| T 等待 | 1 / 1 主类，另有 10 个节点前置需要 | 没做。`wait`：读 `TheWorld.state` 的月相、天气、季节，等待期间让出工人 | 无 |
| M 重物与打捞 | 2 / 0 | 没做。背负搬运、绞盘 | 无 |
| P 专属机关 | 4 / 8 | 没做。合奏机、瓦格斯塔夫递工具、远古宝箱、圣殿试炼、织影者引导，每个都要专门写 | 无 |
| K 战斗 | 10 / 11 | 没做。把节点交给现有战斗入口 | 战斗模块归 Codex，两批都未碰 |

**第一批列出的 36 个“可直接填”的节点，逐个核对的结果**。核对办法：读攻略数据里该节点的做法和完成判据，再到原版脚本里确认 prefab 存在、动作由哪个组件给出。填了 6 个，另 30 个没有填：

| 节点 | 结果 | 原因 |
| --- | --- | --- |
| S015、S095、S096、S097 | **已填**（`find`） | 判据是“见过”，prefab 在 `sculptures.lua`、`sculpture_pieces.lua` |
| S034 | **已填**（`find`，洞穴） | prefab `atrium_gate` |
| S035 | **已填**（`use` GIVE） | `atrium_gate` 的 `trader` 只收 `atrium_key`；判据是大门动画 |
| C060 | 不填 | 判据里的 `moon_altar_link` 是三座祭坛装好后才出现的，这一步其实是“组装”，属于 B 类 |
| C062 | 不填 | `moonstormmarker_big` 是地图标记实体，没有核对她的环视能不能看到它；而且要先有月亮风暴 |
| C063 | 不填 | 瓦格斯塔夫只在月亮风暴里出现，探索找不到，属于“等事件” |
| C082、S078、S083、S089 | 不填 | 要找的是座狼和三个暗影首领，找到就是开打，归战斗；后三个还要先引导织影者（P 类） |
| S040 | 不填 | `charlie_hand` 只在剧情触发后出现，不是能靠探索找到的东西 |
| C038、C039、C087、S037、S041 | 不填 | 节点判据是 `observation`（原版状态里读不到），步骤也找不到可读的完成判据 |
| C095、C096、C097、C100 | 不填 | 用幻灵捕获机抓虚影不是 GIVE / REPAIR，动作没有核对，也没接 |
| C098、C101 | 不填 | 把捕获机交给瓦格斯塔夫，没有核对他在这个阶段是否走 `trader`；交完直接开打 |
| S046 | 不填 | 对洞口用绳子的动作没有核对 |
| S069、S093 | 不填 | 交给召唤之手、把祭品丢进法阵，动作没有核对；S093 是定点丢弃，没接 |
| C012、S055 | 不填 | 从月亮石取回唤月者魔杖的原版动作是 PICK（已接通），但格式里没有“前提条件”：若阶段提前到了这里，她会把还没转化完的唤星者魔杖拔出来，毁掉仪式。等格式有 `when` 前提再填 |
| C080、C081、S065、S068 | 不填 | 判据是 `observation` |
| C102 | 不填 | 拉杠杆即开战，要先有战斗承诺窗口，归战斗入口 |
| S071 | 不填 | `shadowheart_infused` 掉落时 `canbepickedup=false`，要抢时间或设陷阱，不是一次 PICKUP |

由此看出格式还缺两样：**前提条件**（`when`：只有某个原版状态成立才允许执行这一步）和**更多动作**（定点丢弃、对实体用物品的其他动作）。

另外，E08 有 12 个“待核实”判据的节点；步骤的 `done` 可以为其中一部分提供可读判据，两批都没有做。

## 6. 未验证项

第一批：

- 只有 `celestial_C010` 在专服上走完了“执行 + 判据确认”。C017、C018 和暗影线三个同名节点只有单测。
- GIVE、ACTIVATE、PICK、PICKUP 四个动作、从家里容器取物（`fetch`）、`Await`、`forget` 只在单测里用桩验证过，没有在真实游戏里触发。
- 她自己的探索请求（理由以 `mission-step` 开头）只有单测；专服上开局的“找建家点”请求一直在位，技能按设计没有覆盖它。
- 没有在专服上做真实的存档读档来验证续做（单测覆盖了“从当前状态重算步骤”）。
- 专服验证里月亮石和月岩是夹具放置的，她被夹具放到月亮石视野之外；世界自带的月亮石、她自己凑月岩的全过程没有验证。
- 没有跑长局，不知道 `mission_step` 与开局探索、建家并存时的长期表现。排序用的 2.5 档只有单测确认；专服的 `DECIDE` 日志打印的是原始档位（`t2`），而且正在进行的任务有续做优先，所以它每次都是等别的任务的一步走完才被选中（几秒）。
- 分类表是按攻略文字人工判断的。

第二批：

- **C004 “判据成立”的结局没有在专服上出现**。两个测试世界里离平原最近的洞口也有 277 格和 290 格，行程只搜楼梯周围 100 格左右；“站进平原、回家后节点成立、主线推进到下一个节点”只有单测。按这两个世界看，多数世界里这趟行程到不了平原。
- **第二次双分片运行没有跑完**：她在洞里返程时卡在“生存模块收矿工帽、行程戴矿工帽”的交替里（不是主线步骤的代码），测试超时。所以“下洞并活着回来”在专服上是 1 次成功、1 次被这个循环卡住。
- **第二批填的 13 个节点里，只有 C004 在专服上执行过**。C007、C008、S050、S051（做魔杖）、S034、S035（远古大门）在洞穴深处，洞里不执行步骤，现在不会被执行；C025（月岛）、S015、S095–S097（大理石雕像）只有单测，没有在真实世界里找过、挖过。
- **`craft` 的专服验证用的是测试步骤**（黄金斧头加科学机器），不是发布数据；金子、树枝和科学机器是夹具给的，制作许可是夹具代玩家给的。她自己凑齐原材料的全过程、许可提问超时或被拒的分支只有单测。
- **`work` 原语没有实机验证**，只有带桩的单测（`house:work` 本身是家务一直在用的入口）。
- 旅行请求改了采荧光果行程的出发条件（不是我的文件，就地小改）：有主线请求时不要求缺荧光果和冰箱空位。普通行程（没有请求时）的行为靠原有单测 `bulb_expedition.lua`、`shard_handoff.lua` 通过来确认；专服回归见本节末尾。
- 带节点的洞穴行程在目标层按 `mission` 来源排在 2.5 档，只有单测；专服的 `DECIDE` 日志仍打印原始档位。
- 行程在洞里被打断（死亡、存档读档、玩家召回）后，退避和请求的表现没有验证。退避只记在本次会话里，读档后清零，会立刻再请求一趟。
- `deploy`、`build`、`wait` 没有做。

<a id="appendix"></a>

## 附录：逐节点分类

类别字母见第 1 节。“技能”一栏是本轮之后的值。

| 节点 | 标题 | 主类别 | 还需要 | 技能 |
| --- | --- | --- | --- | --- |
| C001 | 找到月亮祭坛：天体圣殿 | G |  | — |
| C002 | 获取彩虹宝石 | G |  | — |
| C003 | 寻找地下洞穴入口 | F |  | mission_step |
| C004 | 探索地下寻找荧光果平原 | F | V | unassigned |
| C005 | 寻找远古遗迹区 | F | V | unassigned |
| C006 | 寻找任意远古科技塔 | F | V | unassigned |
| C007 | 制作唤星者魔杖 | C | V | unassigned |
| C008 | 制作拆解魔杖 | C | V | unassigned |
| C009 | 寻找月亮石 | F |  | mission_step |
| C010 | 修复月亮石 | U |  | mission_step |
| C011 | 完成月亮石袭击 | U | T K | unassigned |
| C012 | 获取唤月者魔杖 | I |  | unassigned |
| C013 | 拆解唤月者魔杖 | E |  | unassigned |
| C014 | 制作星象探测仪 | C |  | unassigned |
| C015 | 寻找月亮蘑菇林 | F | V | unassigned |
| C016 | 寻找远古档案馆 | F | V W | unassigned |
| C017 | 激活远古档案馆 | U |  | mission_step |
| C018 | 激活知识饮水机 | I |  | mission_step |
| C019 | 完成远古小合奏机解谜 | P |  | unassigned |
| C020 | 部署星象探测仪 | B |  | unassigned |
| C021 | 寻找天体圣殿象征 | B |  | unassigned |
| C022 | 寻找天体圣殿卫戍 | B |  | unassigned |
| C023 | 找到月亮祭坛：天体祭坛 | G |  | — |
| C024 | 寻找并前往月岛 | V |  | unassigned |
| C105 | 用星象探测仪指引航向 | B |  | unassigned |
| C025 | 找到并开采吸引人的结构 | W |  | unassigned |
| C026 | 找到月亮祭坛：天体贡品 | G |  | — |
| C027 | 找到隐士小岛 | V |  | unassigned |
| C028 | 寻找瓶中信并阅读 | N |  | unassigned |
| C029 | 探索指示位置 | V |  | unassigned |
| C030 | 修理寄居蟹奶奶的房子 | G |  | — |
| C031 | 一级修理 | B |  | unassigned |
| C032 | 二级修理 | B |  | unassigned |
| C033 | 三级修理 | B |  | unassigned |
| C106 | 用空瓶换取夹夹绞盘蓝图 | C |  | unassigned |
| C107 | 在出战船上安装夹夹绞盘 | B |  | unassigned |
| C034 | 和奶奶好感度达到10级 | G |  | — |
| C035 | 在岛上种植 10 朵花 | B |  | unassigned |
| C036 | 打捞小岛附近海底所有的垃圾 | M |  | unassigned |
| C037 | 种植并施肥 8 个浆果丛 | B | U | unassigned |
| C038 | 在岛上的晾肉架上晾晒 6 个肉类食物 | U |  | unassigned |
| C039 | 给奶奶 5 条足够重的海鱼 | U |  | unassigned |
| C040 | 清理岛上春季自然长出的食人花 | K | T | unassigned |
| C041 | 下雨时，给奶奶一把伞 | U | T | unassigned |
| C042 | 下雪时，给奶奶一件保暖衣服 | U | T | unassigned |
| C043 | 给奶奶 1 个花沙拉 | U | C | unassigned |
| C044 | 给奶奶 1 条足够重的冰鲷鱼 | U | T | unassigned |
| C045 | 给奶奶 1 条足够重的炽热太阳鱼 | U | T | unassigned |
| C046 | 给奶奶 1 条足够重的花朵金枪鱼 | U | T | unassigned |
| C047 | 给奶奶 1 条足够重的落叶比目鱼 | U | T | unassigned |
| C048 | 给奶奶放一把椅子 | T |  | unassigned |
| C049 | 在岛上建造仿制遗物椅子 | B |  | unassigned |
| C050 | 获取仿制遗物椅子蓝图：方式一 | G |  | — |
| C051 | 找到远古宝箱 | F | V | unassigned |
| C052 | 在宝箱中放置指定物品 | P |  | unassigned |
| C053 | 获取仿制遗物椅子蓝图：方式二 | G |  | — |
| C054 | 找到远古生活区的遗迹椅子 | F | V | unassigned |
| C055 | 将san值降到15%以下 | P |  | unassigned |
| C056 | 击杀椅子上坐着的休憩恐惧 | K |  | unassigned |
| C057 | 寻找帝王蟹 | F | V | unassigned |
| C058 | 激活并击杀帝王蟹 | U | K | unassigned |
| C059 | 打捞天体贡品 | M |  | unassigned |
| C060 | 在月岛选择可用的天体裂缝 | F |  | unassigned |
| C061 | 将三组祭坛插入裂缝 | B | M | unassigned |
| C062 | 找到地图上的月亮风暴区域 | F |  | unassigned |
| C063 | 在月亮风暴里找到瓦格斯塔夫 | F |  | unassigned |
| C064 | 学习未完成的实验蓝图 | N |  | unassigned |
| C066 | 捕捉 15 个月熠 | W |  | unassigned |
| C067 | 开采充能玻璃石，获得 30 个注能月亮碎片 | W |  | unassigned |
| C065 | 跟随瓦格斯塔夫，完成瓦格斯塔夫的约束静电任务 | P |  | unassigned |
| C068 | 在三祭坛中心的神秘能量处建造未完成的实验 | B |  | unassigned |
| C069 | 升级未完成的实验 | G |  | — |
| C070 | 一次升级 | B |  | unassigned |
| C071 | 二次升级 | B |  | unassigned |
| C072 | 寻找天体宝球 | W | F | unassigned |
| C073 | 击败天体英雄 | A |  | boss_fight |
| C074 | 拾取启迪碎片并交给瓦格斯塔夫 | U | P | unassigned |
| C075 | 裂隙存在时，击杀独眼巨鹿 | K |  | unassigned |
| C076 | 击杀被月灵虚影寄生的晶体独眼巨鹿 | K |  | unassigned |
| C077 | 裂隙存在时，击杀熊獾 | K |  | unassigned |
| C078 | 击杀被月灵虚影寄生的装甲熊獾 | K |  | unassigned |
| C079 | 裂隙存在时，击杀座狼 | K |  | unassigned |
| C080 | 找到并调查可疑的土堆 | I |  | unassigned |
| C081 | 跟随指向并调查后续土堆 | I |  | unassigned |
| C082 | 找到最终指向的生物 | F |  | unassigned |
| C083 | 击杀被月灵虚影寄生的附身座狼 | K |  | unassigned |
| C084 | 寻找猴岛 | F | V | unassigned |
| C085 | 来到隐士小岛找到瓦格斯塔夫 | F | V | unassigned |
| C086 | 制作一张地图卷轴交给瓦格斯塔夫 | C |  | unassigned |
| C087 | 将改造后的地图交给寄居蟹奶奶 | U |  | unassigned |
| C088 | 在概念制造器制造 76 个基底扩展器 | C |  | unassigned |
| C089 | 将基底扩展器铺设在标记地块上 | B |  | unassigned |
| C090 | 在概念制造器制造 6 个幻灵捕获机 | C |  | unassigned |
| C091 | 制作铥矿捕虫网 | C |  | unassigned |
| C092 | 制作或寻找尘土块 | C |  | unassigned |
| C093 | 烹饪琥珀美食 | C |  | unassigned |
| C094 | 将琥珀美食喂给远古档案馆中的尘蛾 | U | V | unassigned |
| C095 | 获取幻灵捕获机（一级） | U |  | unassigned |
| C096 | 获取幻灵捕获机（二级） | U |  | unassigned |
| C097 | 再获取 4 个一级或二级的幻灵捕获机 | U |  | unassigned |
| C098 | 将 6 个幻灵捕获机交给瓦格斯塔夫 | U |  | unassigned |
| C099 | 击败天体仇灵 | K |  | unassigned |
| C100 | 捕捉天体仇灵的核心 | U |  | unassigned |
| C101 | 将幻灵捕获机（三级）交给瓦格斯塔夫 | U |  | unassigned |
| C102 | 跟随瓦格斯塔夫，拉动杠杆选择器 | I |  | unassigned |
| C103 | 击败战争瓦器人 | K |  | unassigned |
| C104 | 击败天体后裔 | A |  | boss_fight |
| S001 | 打开大号华丽箱子获得远古钥匙 | G |  | — |
| S002 | 击败远古守护者 | K |  | unassigned |
| S003 | 寻找地下洞穴入口 | F |  | mission_step |
| S004 | 探索地下寻找荧光果平原 | F | V | unassigned |
| S005 | 找到远古守护者：方式一 | G |  | — |
| S006 | 探索苔藓平原与遗迹边缘 | F | V | unassigned |
| S007 | 找到迷宫群系 | F | V | unassigned |
| S008 | 穿过迷宫找到围墙花园 | V |  | unassigned |
| S009 | 找到远古守护者：方式二 | G |  | — |
| S010 | 找到远古遗迹区 | F | V | unassigned |
| S011 | 找到任意远古科技塔 | F | V | unassigned |
| S012 | 获取铥矿徽章 | C | V | unassigned |
| S013 | 获得暗影心房 | G |  | — |
| S014 | 准备棋子：修复天然雕像（方式一） | G |  | — |
| S015 | 找到三种破损大理石雕像 | F |  | unassigned |
| S016 | 找到三种可疑大理石 | G |  | — |
| S095 | 找到可疑大理石：骑士头 | F |  | unassigned |
| S096 | 找到可疑大理石：主教头 | F |  | unassigned |
| S097 | 找到可疑大理石：战车鼻 | F |  | unassigned |
| S017 | 准备棋子：陶轮制作雕塑（方式二） | G |  | — |
| S018 | 取得骑士、主教、战车草图 | P |  | unassigned |
| S019 | 制作并集中摆放三种棋子 | B | M | unassigned |
| S020 | 在新月夜激活三种暗影棋子 | W | T | unassigned |
| S021 | 完成升级链并击败三级棋子 | K |  | unassigned |
| S022 | 获得绝望石 | G |  | — |
| S023 | 制作或取得多用斧镐 | C |  | unassigned |
| S024 | 找到或修复出完整远古科技塔 | F | U | unassigned |
| S025 | 找到荧光果平原的梦魇疯猪 | F | V | unassigned |
| S026 | 开采柱子使疯猪挣脱 | W |  | unassigned |
| S027 | 清除疯猪身上的寄生暗影 | K |  | unassigned |
| S028 | 将疯猪生命值打到低于5000 | K |  | unassigned |
| S029 | 引导梦魇疯猪攻击破坏柱芯 | K |  | unassigned |
| S030 | 收集八块化石碎片 | W |  | unassigned |
| S031 | 唤醒远古织影者 | G |  | — |
| S032 | 寻找中庭入口的大触手 | F | V | unassigned |
| S033 | 穿过触手洞抵达中庭 | V |  | unassigned |
| S034 | 找到远古大门区域 | F |  | unassigned |
| S035 | 将远古钥匙插入大门 | U |  | unassigned |
| S036 | 在远古大门旁组装正确化石骨架 | B |  | unassigned |
| S037 | 把暗影心房放入骨架 | U |  | unassigned |
| S038 | 击败远古织影者 | K |  | unassigned |
| S039 | 回应召唤之手，开启暗影裂隙 | G |  | — |
| S040 | 在远古大门旁找到召唤之手 | F |  | unassigned |
| S041 | 交付绝望石 | U |  | unassigned |
| S042 | 获取圣殿钥石 | G |  | — |
| S043 | 到达地下圣殿 | V |  | unassigned |
| S044 | 在海上找到大漩涡并进入 | V |  | unassigned |
| S045 | 激活远古档案馆 | G |  | — |
| S046 | 在圣殿地上的洞口放一个绳子 | U |  | unassigned |
| S047 | 跳入洞口到达远古档案馆 | I | V | unassigned |
| S048 | 获取彩虹宝石 | G |  | — |
| S049 | 寻找任意远古科技塔 | F | V | unassigned |
| S050 | 制作唤星者魔杖 | C | V | unassigned |
| S051 | 制作拆解魔杖 | C | V | unassigned |
| S052 | 寻找月亮石 | F |  | mission_step |
| S053 | 修复月亮石 | U |  | mission_step |
| S054 | 完成月亮石袭击 | U | T K | unassigned |
| S055 | 获取唤月者魔杖 | I |  | unassigned |
| S056 | 拆解唤月者魔杖 | E |  | unassigned |
| S057 | 在跳下的绳子处回到地下圣殿 | I | V | unassigned |
| S058 | 找到并触摸圣殿路标 | F | I | unassigned |
| S059 | 找到路标导航仪并装备 | N |  | unassigned |
| S060 | 手持路标导航仪接引 4 个蓝色光球 | P |  | unassigned |
| S061 | 根据导航仪指引通过跳跳乐 | P |  | unassigned |
| S062 | 根据导航仪指引到达并触摸下一个圣殿路标 | P |  | unassigned |
| S063 | 到大殿中间等待能量球归位 | T |  | unassigned |
| S064 | 击败所有远古戍卫塔 | K |  | unassigned |
| S065 | 拉动拉杆 | I |  | unassigned |
| S066 | 击败掉落的辉光象鼻虫 | K |  | unassigned |
| S067 | 重复共四次，将四只卷缩的象鼻虫推入辉光插槽 | P |  | unassigned |
| S068 | 从中央圣匣取走钥石 | I |  | unassigned |
| S069 | 回到远古大门，交付钥石 | U |  | unassigned |
| S070 | 获取三个暗影祭品 | G |  | — |
| S071 | 拾取查理留下的附身暗影心房 | I |  | unassigned |
| S076 | 获取暗影祭品：枯萎喉头 | G |  | — |
| S077 | 找到地下蝙蝠区 | F | V | unassigned |
| S078 | 找到猎犬蝙蝠 | F |  | unassigned |
| S079 | 在附近拼装骨架（无织影者时） | B |  | unassigned |
| S080 | 引导织影者腐化猎犬蝙蝠 | P |  | unassigned |
| S081 | 击败枯萎猎犬蝙蝠 | K |  | unassigned |
| S082 | 获取暗影祭品：枯萎内脏 | G |  | — |
| S083 | 找到巨大洞穴蠕虫 | F |  | unassigned |
| S084 | 在附近拼装骨架（无织影者时） | B |  | unassigned |
| S085 | 引导织影者腐化巨大洞穴蠕虫 | P |  | unassigned |
| S086 | 击败枯萎洞穴巨虫 | K |  | unassigned |
| S087 | 获取暗影祭品：枯萎钳爪 | G |  | — |
| S088 | 找到地下石虾聚集区 | F | V | unassigned |
| S089 | 找到岩石大师 | F |  | unassigned |
| S090 | 在附近拼装骨架（无织影者时） | B |  | unassigned |
| S091 | 引导织影者腐化岩石大师 | P |  | unassigned |
| S092 | 击败枯萎岩石大师 | K |  | unassigned |
| S093 | 回到远古大门，供奉暗影祭品 | U |  | unassigned |
| S094 | 完成暗影终战 | A |  | boss_fight |
