# 0.4.0 本地重构复验 / Local migration checks

> 2026-12-16 重开 P15 和 M01–M03。以下通过记录只适用于上一轮局部复验，不能证明全部复杂决策已迁移。

对照稳定版 `2cea625`。本文记录 2026-12-16 重新接入各领域决策后的结果。[原发布报告](migration_040.md) 仅用于追溯。工坊保留 0.3.28。原始隔离服和用例日志在本机 `evidence/0.4.0-rework/`，与历史验收分开。

## 交付范围 / Scope

- [三份手册索引](guide_index.md)包含 1,996 个唯一编号，引用未解析 0 项。复核了源文件摘要。可用材料、动态掉落与特殊产出的边界见[知识覆盖](knowledge_coverage.md)。实际动作仍以本局注册表和组件为准。
- 保留基线 220 个 Lua 文件路径，新增 32 个。静态扫描计 252 个 Lua 文件，1,148 条依赖，未发现循环。54 项调度都有派发入口，18 类订单由 7 个执行模块处理。静态扫描验证结构，动作证据见下文。
- 复现命令见[测试手册](../../playtest/README.md)及[打包说明](../../release/README.md)。对照和旧档测试依赖带 `2cea625` 的 Git 仓库。共用家园的测试顺序见 M01 和 M02，独立重跑时地图、掉落、耗时会变化。

## 决策路径 / Decision path

- 附魔书的持有人校验、队列和指令状态进入 `Tasks.Authority`。指令、实际生存需要、用户设定的库存缺口和现场工作各有来源及退出条件。普通库存阈值不能独立发起任务。
- `Observation.Build` 读真实组件，按分片维护地图，区分未观察和空库存。`Planning.Rank` 调用各领域的候选生成及比较，`Planning.Sequence` 保留连续性。`Schedule.Next` 复查有效性。复杂任务在该轮观测或被选中的工人中调用 HTN 和 GOAP。直接控制与紧急动作走短路径。
- `Proposal.Solve` 在标量副本上计算，提交时重新绑定现场实体。装备、绕路、成功支付、掉落实收分别记录。工具、药品和烹饪沿用原版制作用料、动作、许可与结果检查。
- 远处普通追兵只增加路线成本。近身攻击、前摇、近期受击和正在进行的交战保留战斗控制。白天备用物资不抢手头工作。已获授权的配方可以在另一个申请等待期间继续，未获批的备用工具不反复取还原料。
- 0.4.0 覆盖旧版能力。恒温基地扩建及两条首领主线的长期调度按计划另列。

## M01 规划和执行 / Planning and execution

`playtest/unit/planner_040.lua` 检查数量、保留、可用槽位、有效期、昼夜和预算耗尽时续搜。两次真实回执格式的模拟慢样本改变选址，重载后保留，关闭学习回到基准。优先级与拒绝无来源工作的独立断言在 `sources_040.lua`。密林用例比较 163 个候选，保留有时间、耐久、工具或风险优势的 4 个。

运行 `python3 -B playtest/planner_world.py --case meals` 或 `--case wood`。测试服布置初始库存、树和设施，使用游戏受击事件制造缺血，奶奶不设无敌。仅对测试角色设置用料、制作许可和局部库存要求。预测和实付分别跟踪。实测期间按缺陷分阶段修复和复验。

| 波兰水饺场景 | 期望 | 实际交付、拾蛋、开锅、收锅 | 生命值 |
| --- | --- | --- | --- |
| 有冰，两份肉 | 换一蛋 | 1、1、1、1 | 70 → 110 |
| 三份肉，第一次交付后移走冰 | 重算，再换一蛋 | 2、2、1、1 | 70 → 110 |
| 无冰，两份肉 | 不浪费最后的做菜原料 | 0、0、0、0 | 70 → 70 |
| 现有一份肉，模拟玩家提供两蛋 | 直接做饭 | 0、0、1、1 | 70 → 110 |

配方预演使用真实注册表，见 `m01-budget-before.log` 的 Meal040。四个实物场景在同一世界 FC35B9443EE0AEE4 连续完成，见 `m01-meals.log` 的 MealLive。搜索分帧时保留备餐意图。尝试交付被绕路替代时不记付款。原版收获、食用及血量变化同时核验。

补木世界 072500DC714FC64E，见 `m01-wood.log`。家园目标计入背包，设为箱内 9 加随身燃料 5。测试摆放 7 根散木，提供树、树枝和燧石，允许制斧。服务器先完成采收、蒸树枝、喂牛、出圈、关门和照料作物，随后捡木入箱 7 根。火把申请待批时仍能取料、制斧和砍树。选树改变时有一次燧石入库后重新取出。原版回执共 13 次 CHOP，包含下一棵树的部分工作，3 次拾木，第二次返家后再入箱 2 根。箱内净增 9 根，动作统计累计 65 个耗时样本。验收针对入库当时数量，后续允许取用。

The four Pierogi cases recorded one, two, zero and zero actual bird payments. In the wood run, two confirmed deposits added nine logs to the chests. Changing targets caused an extra flint transfer. Durations in the trace cover all observed actions, including other home chores.

## M02 旧功能逐项核验 / Parity

[逐行索引](requirements_matrix.md) 给出 0.3.28 入口、验收预期、0.4.0 执行位置和具体验证路径。结果按测试方法区分。Lua 断言覆盖原版脚本和测试替身。离线世界的动作以原版完成信号及实物为准。

- `playtest/unit/` 下 135 个 Lua 文件和 `architecture_checks.lua` 通过，后者含 42 项跨模块断言。Python 33 项通过。`parity_040.py` 逐字节比较 12 个图集、动画与图标文件、11 个客户端或指南相关模块，并检查 Q001–Q125 连号及映射。手柄输入使用原版脚本的模拟事件。
- 旧版回归发现并修复了合堆替换口粮、玩家赠送手杖时旧取箱动作失效、多锅取料跳过旧食材或同鲜度盐盒的问题。重新绑定时保留原容器和物品类型，按最新份数与有效期检查。厨房跨箱按每种原料的次序约束提取，不同食材仍可合取。过期、上锁、被取走、被预留、撤单时均测试过延迟回调。
- P 与补木共用世界 072500DC714FC64E。照料田地中通过服务端测试入口插入开采单 #1。猎犬追踪、距离约 9.68 时仍执行玩家单。近身后暂停，威胁解除后首先恢复 #1 并实际开采完成。撤销 #2 后再观察 15 游戏秒，第二块岩石剩余工作量保持 6，未重启订单。
- S 客户端独立制作、召唤、地面圈选、取消及确认通过。相机记录为 30。客户端与服务端坐标同为 (−338, 106)，浇水半径 16。原始输出见 `targeting.log`。
- C 在同一隔离客户端连续点击七项二级菜单。矿区取得石头 3，区外岩石保留。挖树桩收木 1，随后砍树并清桩累计收木 4。开采 6 下、砍树 10 下，两次动作间隔 0.466–0.467 秒。定点蛛网出现，原书归架。牛的培养目标改为骑行。两株目标作物完成照料，标记地块对应养分从 0 到 8。见 `actions.log`。
- R 点击问题反馈后核对客户端回执、服务端标记和后续事件，读取原版存档目录中的完整报告。见 `reporting.log`。
- 厨房原料次序修正后另起隔离家园，重新运行 `planner_world.py --case meals`。预演和四轮实物计数均通过，见 `m01-meals-final.log`。
- K 在原版烹饪场景同时开八口锅，做完八份火龙果派。取料两次，集中送冰箱一次，没有制作询问。整轮约 78.67 游戏秒，随后完成共同照料作物的检查。见 `kitchen-round-console.log`。
- B 在客户端使用备战、坚守和讨伐。两波驻守中先核对中立生物未受伤，再令对方主动攻击。每次结束后测试脚本把奶奶移出地块，核对自行归位。猪人、鱼人、鱼人守卫各测有无手杖两种情况。六次均取得目标死亡和对应订单结单回执，生命值保持 125，受击为零，无敌关闭。见 `battle.log`。
- 对蜂箱和捕鸟增加 `production_040.lua`。在模拟的世界和物品上走实际资源选择、作业及回执判断。取帽途中已补足蜂蜜则取消，蜂箱清空但未实际收到蜂蜜不能成功。捕获的鸟必须与进笼个体一致。晾晒、钓鱼和制冰的补充覆盖见 `drying_rack.lua` 和 `sources_040.lua`。
- X 通过 `bulb_shards_world.py --order` 在实际 Master 和 Caves 之间接力。21 株不同荧光花共采得 42 个。去程、回程原分片角色数分别降到零，接手分片各有一名奶奶。返家时带回 42 个，订单 40/40，冰箱实有 40 个，随身保留 2 个。见 `shards.log` 和 `shards-Master.log`、`shards-Caves.log`。

The Guide comparison covers all 125 indexed operations. Simulated inputs exercise the real order handlers and workers in `quill_ground.lua`. Live client runs cover the specific actions listed above. Eight pots ran concurrently, and all six hunts finished at full health. The tests do not claim manual operation of every control or compatibility with every third-party mod.

## M03 存档、在线学习和连续运行 / Save compatibility and learning

- U 使用 `migration_world.py` 从 Git 导出 0.3.28，创建离线世界 B55F8266A8030C01。保留当前耕地单 #1、候补开采单 #2、待机标记与石头预留 3。0.4.0 在原世界读取并逐项核对。结束待机、依次撤销两单后，原版采收及储物完成。
- 关闭学习，确认预测回到调用方基准。保存并第二次打开同一世界时，学习仍关闭，队列为空、流水号为 2、预留为 3、地图点为 122。开启后读取到同一地点采浆果的 3 个有效样本，保存前后平均用时均为 2.855556 游戏秒。
- 默认设置为 `Record outcomes`，常规任务保留结果记录。设置 `Use learned estimates` 后，细分动作的回执参与耗时和风险更新，成本只影响可行方案的次序。测试切换仅对隔离世界生效。
- 恢复后对正式 `Machine.Consider` 的入参计数，原方法继续执行。620 次候选复核中，现场局部目标 304 次，生存需要 315 次，紧急接管 1 次。每条都有退出条件和正数数量，撤销的指令没有再出现。计数包含同一任务的续做和重试。
- 6 倍模拟速度跨过三次天亮，进入第 4 天。每 60 游戏秒采样，共 23 次，生命值均为 125，奶奶无敌关闭，无死亡记录。火坑添火成功 9 次，第三夜有一次返回光源并解除黑暗。日志中两次觅食因目标改变而失败，分别是 `SEARCH_HOME_FOOD` 和 `WALKTO`。这两次未计收获，之后恢复农务，第二次之后观察到实际浇水。
- 记录见 `upgrade.log`、`upgrade-old.log`、`upgrade-migrate.log`、`upgrade-restore.log` 和 `upgrade-restore.jsonl`。本轮是单个秋季世界的加速观察，未验证多季节生存。

| 采样项 | 本次结果 |
| --- | --- |
| 地图、经验模型、工作路线的采样峰值 | 192 / 92 / 5，代码上限为 192 / 384 / 128 |
| 9 个统计窗口，3,569 次决策 | 按次数加权平均 6.128 ms，窗口 P95 最高 34.836 ms，单次最高 64.482 ms |
| 离线专服进程峰值常驻内存 | 1,525.30 MiB，含原版游戏、世界、测试和模组 |

The same 0.3.28 world retained both orders, standby and its reserve. After cancellation and a second reload, the map and learned times persisted. Across three dawns, all 620 observed task considerations had a source, an exit condition and a positive quantity. Two foraging attempts lost their targets and received no credit. Peak RSS includes the whole server. The highest window P95 is not a global percentile or an estimate of normal-speed frame rate.

## 本地交付 / Local build

`tools/prepare_release.py` 生成 0.4.0 安装包和源码包。安装包 266 项，含 252 个 Lua 文件、12 件素材和 2 份许可及素材声明。安装包 SHA-256 为 `67cef92d325b4f2adc5bda761fb2cc010aac04b3904b3ccc374d24fcceccd3cc`。本机校验记录见 `package.log`。源码包包含计划、逐项索引、测试和报告，不含原版游戏脚本、个人存档及原始日志。

Local ZIPs only. Workshop uploads for 0.4.x are paused. The three long-term campaigns and multi-season trials remain outside this release.
