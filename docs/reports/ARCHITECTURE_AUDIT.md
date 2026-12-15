# 奶奶机器人架构复测 / Architecture verification

[文档目录 / Docs](../README.md) · [当前行为 / Current behavior](../BEHAVIOR.md) · [测试手册 / Tests](../../playtest/README.md)

这次复测以 `5dd34f1`（0.3.20）为基线。下文的通过数、性能和复现步骤对应当时的重构版本，源码链接指向仓库中的实现。

This audit compares the refactor with 0.3.20. Test counts and timings describe that run. Source links follow the repository. [完整逻辑图 / Logic atlas](../ROBOT_LOGIC.md) · [职责与数据 / Ownership](../ARCHITECTURE.md)

## 召唤时该留下什么 / What survives a summon

家务每轮根据现场重新选。假设玩家指着一块地让她锄，旁边另一块地也需要锄，仅看田地无法知道玩家指定了哪一块。同样，看到锅里有食物也无法断定是谁下的单。区分两条路径后，普通技能只需要关心当前的指令和物品。

A field scan can reveal two plots ready for tilling. Only the order identifies the one the player marked. An occupied pot also needs a record of which job started it.

| 事件 / Event | 重新计算 / Rebuild | 仍然保留 / Keep |
|---|---|---|
| 遣散后再次召唤 / Dismiss and summon | 清空该角色的指令、行程、断点与锅具记录，观察当前工作。Start fresh. | 世界经验、菜单偏好、递增订单号。World knowledge, menus and order serial. |
| 原角色重新上线或读档 / Rejoin or reload | 复查目标、库存、锅和位置，丢弃失效断点，重新规划。Recheck targets and plan from current conditions. | 玩家指定的任务和地点、有效进度、已开锅记录。Intent, valid progress and pot receipts. |
| 旧格式第一次读入 / Older data | 在读取边界做一次转换。Translate legacy data once on load. | 0.3.5 中，旧工作还在收尾时已接下的新指令记在 `nextOrder`。移到候补首位并删掉旧字段。An accepted replacement survives cleanup and enters the queue once. |

[角色清理与读档 / Resident](../../autonomous_wickerbottom/scripts/components/wicker_survivor.lua) · [上线与遣散 / Lifecycle](../../autonomous_wickerbottom/scripts/components/wicker_shard_travel.lua) · [队列 / Queue](../../autonomous_wickerbottom/scripts/wicker_order_queue.lua)

## 五处故障 / Five reproduced defects

| 旧版实测 / Release observation | 当前修复和复测 / Local change and verification |
|---|---|
| **P0 移动读档**　两次在长路搜索中保存，读档执行 `loadstring` 失败，早于组件加载。对照世界移除搜索对象后能读档。Two loads failed during world parsing. | [移动状态](../../autonomous_wickerbottom/scripts/wicker_move_state.lua) 只保存坐标、持书人和下线标记。搜索中重启后到达 (178, −215)，已找到路后重启能在 (158, 344) 下线。Both native reloads reached their marks. |
| **P1 安全否决丢失**　生命从 30 降到 20，预计剩约 5.7 秒，没有具名危险。旧日志先写暂停，随即又选锄地。The next snapshot admitted a vetoed order. | [仲裁](../../autonomous_wickerbottom/scripts/robot/arbitration.lua) 的结果贯穿继续动作、候选和准入。空闲、走向目标和待机均让位，原单仍在。活人强制移动例外保留。Checked idle, moving and standby cases plus the forced-move exception. |
| **P1 换人插队**　A 正在收尾时 B 连发，新单倒序，9 条全部被接收。Handoff bypassed FIFO and capacity. | [队列](../../autonomous_wickerbottom/scripts/wicker_order_queue.lua) 优先看候补首单的持书人。换人只清一次，接收前检查容量。验证 A→B→A。One active and six pending, including during cleanup. |
| **P1 撤单仍占料**　取出 4 份水果后撤单，下一轮仍预留 4，能收纳 0。A cancelled cook held all four units. | [烹饪批次](../../autonomous_wickerbottom/scripts/wicker_cook_job.lua) 按订单释放未开锅预留。复测预留 0，可收纳 4。其他任务及开锅记录保留。Tested release, isolation and existing receipts. |
| **P2 取料与计划冲突**　剩 10 秒和 400 秒的两堆食材，计划排除了前者，执行却先取了它。Fetch ignored the pantry cutoff. | [食材规则](../../autonomous_wickerbottom/scripts/wicker_ingredients.lua) 统一挑选、取料和入锅检查。59 秒拒绝，60 和 61 秒可用，合格者优先较旧。延迟转移会重查过期、锁定、取走、预留和撤单。The same checks run before transfer. |

旧版 24 个跨模块用例中，16 项通过，5 项失败，3 项存在策略歧义。换人问题占两项失败，原生读档问题另计。现在 [42 项跨模块测试](../../playtest/architecture_checks.lua) 全通过。决策测试覆盖选中哪个任务，动作效果另用专服核对。

The original five failed assertions covered four defects. The dedicated server exposed the fifth. The expanded checks exercise production modules with fixture actors, items and world state.

## 三项行为选择 / Three policy decisions

1. 普通指令可因饥饿低于 12% 或生命低于 40% 被打断。匹配且可行的进食、觅食或治疗优先。仅允许生存任务参与排序不保证它会胜出。Critical remedies can outrank a runnable order. No ready remedy leaves the order available unless safety vetoes it.
2. 关闭学习时只记录。危险格、失败率、耗时估计都不能改排序。启用后，普通家务没有目标级数据时，至少三次完成或失败才采用同季节结果。Record-only mode no longer changes ranking. Learned predictions cannot bypass arbitration.
3. 卡住三次会暂缓同一目标。换目标就清掉旧冻结。无绑定的任务仍按任务种类处理。A replacement target does not inherit the retired target’s stall.

## 结构与重复实现 / Structure and duplication

下表和本机验证记录是当次重构的历史结果。当前依赖和任务数由 `python3 playtest/architecture_scan.py` 重新统计，检查范围包括 `package.loaded` 隐式引用。The table and test counts below describe the earlier audit. Run the scanner for current totals.

| 静态检查 / Static check | 0.3.20 | 本地 / Local |
|---|---:|---:|
| Lua 文件和行数 / Files and lines | 161 · 41,505 | 194 · 41,978 |
| 顶层直接引用 / Main-chunk edges | 292 | 403 |
| 含延迟加载和注册 / All detected edges | 633 | 751 |
| 循环依赖组 / Cyclic groups | 3 (58, 2, 2) | 0 |
| 主循环行数和直接依赖 / Brain lines and dependencies | 1,330 · 52 | 400 · 25 |
| 家务模块直接依赖 / Housework dependencies | 28 | 21 |
| 调度 ID · 指南工作 · 指南执行器 / Options · orders · workers | 50 · 17 · 6 | 50 · 17 · 6 |

文件和显式引用有所增加。原先相互引用的烹饪、库存、家务、生存、寻路和驯牛代码改成单向调用。31 个模块曾引用收纳模块，现在只有一个直接引用，28 个模块共用库存接口。静态扫描能检查已知加载方式和分层规则，无法证明所有回调的运行顺序或所有技能都没有行为变化。

There are more files and explicit imports. Shared state now has named owners. The [scanner](../../playtest/architecture_scan.py) checks literal imports, delayed loads, registered workers, components, prefabs and test fixtures. The task IDs and job-to-worker mapping match the baseline. These counts establish registration coverage only.

- 正式取料测试取代只测旧辅助函数的断言。删除重复食材排序、重复赋值、无效估时透传和无调用的摘要。菜单和指定配料使用相同的可用锅型，包含第三方四格锅。The withdrawal test inspects actual inventory. The menu and pins agree on supported cookers.
- 以显式[生存策略](../../autonomous_wickerbottom/scripts/wicker_survival_policy.lua) 取代加载时覆盖函数。收装备和预备物资各有独立代码，修改说明文字不影响控制。Weather fallback has one dispatcher. Stowing and provisioning have stable identifiers.
- 旧纸饰组件、旧手持槽和旧断点只供恢复使用。离线场景入口由测试器调用。保留驯牛偏好组件与执行训练的技能，各管自己的状态。Migration, offline fixtures and stateful worker code have separate entry points.
- 在一次性副本倒置同新鲜度的盐盒和冰箱取料顺序，原 105 文件测试漏报，新套件失败。另给厨房注入延迟加载上层指令的依赖，扫描器拒绝。Both deliberate regressions were detected in disposable copies.

## 本机验证 / Verification

本机 macOS 离线专服，临时独立世界，奶奶使用原版生命、死亡和复活规则。游戏内指令使用离线模拟持书人。未改创意工坊、在线服务器或玩家存档。

- Lua 5.1.5 编译与依赖检查通过。107 个 Lua 测试文件全部通过，含上述 42 项。11 个 Python 测试通过。All 107 Lua files passed, including the cross-module suite, plus 11 Python tests.
- [指南](../../playtest/farm_world.py) 的锄地被移动打断，恢复后经历原生动作失败并重试，完成 18 个耕点，绕过固定建筑，照料和采收 3 株。The original order resumed and completed its marked work.
- [同局恢复](../../playtest/architecture_world.py) 中，湿冷返程时遭追击，22.4 游戏秒时确认采摘。随后死亡，2.7 秒作祟试金石，4.8 秒复活，8 秒恢复控制，42.1 秒确认收锅，剩余生命 41.5。One run confirmed a pick after pursuit and a pot harvest after revival.
- 另一局连续通过湿冷与复活后，经服务端接口下达锄地、照料和待机。下线再上线，当前指令 1、候补 2 和待机都在。随后遣散并重新召唤，旧任务和待机清空。新角色自主选择 `farm`，确认对 `farm_plant_carrot` 的 `INTERACT_WITH`。The server lifecycle test preserved both orders on rejoin and cleared them on dismissal. The new resident tended a carrot on her own. This calls the server entry points directly and skips the ritual UI.
- [锅具重载](../../playtest/core_world.py) 中途移除箱子后重新取到缺少的 3 根树枝。锅在煮时重启，追击打断收锅，恢复后仅喂牛一次，未重复开锅。所有锅被占时仍能进食。The cooking receipt survived restart, interruption and recovery.
- [陆路重载](../../playtest/architecture_route_world.py) 两个阶段各用独立世界，均检查目标、下令人和结果。[船上恢复](../../playtest/unit/boat_restore.lua) 通过模拟平台验证重新划船和下船。The boat test uses a fixture. The two land tests ran on the dedicated server.

初次并发启动遇到端口占用，随后固定重启前后使用的独立端口。另一轮生成的家园里有大量成熟作物，先采摘再收纳，45 秒的等待在走到锅边时超时。延长到 120 秒后重跑，保留原来的开锅、喂牛次数和进食断言。上述中止均未计为通过。

Two earlier attempts stopped at a port conflict and a timeout before cooking. The rerun held a port lock across restart and allowed a full harvest before cooking. The original behavior checks remain in place.

当前改动保护新写出的存档。已经在世界解析阶段失败的旧快照无法由组件修复。尚未验证图形客户端、真人联机交接、真实海上重启、跨分片长程或多季节耐久。Existing unreadable snapshots, live clients, real multiplayer handoff, native boat reload, prolonged shard travel and multi-season endurance remain outside the verified scope.

## 复跑 / Replay

在仓库根目录运行。专服测试使用本机已安装的游戏及独立临时目录。Run from the project root with Lua 5.1 and a matching unpacked copy of the game scripts.

```sh
export LUA=/path/to/lua5.1 LUAC=/path/to/luac5.1 DST_SCRIPTS=/path/to/unpacked/scripts
python3 playtest/architecture_scan.py --json /tmp/wicker-module-graph.json
sh playtest/run_unit.sh
python3 -m unittest discover -s playtest -p 'test_*.py'
"$LUA" playtest/architecture_checks.lua
python3 playtest/farm_world.py --guide
python3 playtest/architecture_world.py
python3 playtest/architecture_route_world.py
python3 playtest/architecture_route_world.py --found --logout
python3 playtest/core_world.py
```

本机证据位于 `evidence/architecture-refactor/`，旧版记录在 `evidence/architecture-0.3.20/`，均按项目约定不入库。Local evidence and the module explorer are in the ignored evidence folder.
