# 0.4.0 迁移与实测 / Migration and test report

> 本文记录早期发布版本。当前代码和本地包的实测见[重构复验 / Current local build](acceptance_040.md)。Workshop remains on 0.3.28.

2026-12-16 · DST 765779 · macOS · 本地离线专服与原版客户端 · 基线 0.3.28（`2cea625`）

[逐项对照 / Parity matrix](requirements_matrix.md) · [知识覆盖](knowledge_coverage.md) · [手册索引](guide_index.md) · [规划边界](planning_boundary.md) · [更新说明](../../release/notes-0.4.0.txt)

## 交付内容 / Scope

0.4.0 将原有技能接入目标仲裁、世界模型、HTN 分解、局部 GOAP 和经验估计。持书人下单后，只有原有的避险、指令前提与受阻时允许的短时动作可以插入。没有来源的普通库存缺口不能触发采集。默认记录结果，选用学习后，历史时间和风险会改变可行方案的排序。原版制作许可、配方判定和真实动作回执仍生效。

Guide orders retain their authority through interruption and recovery. A proposed step reaches the existing worker through the scheduler. Only a confirmed result changes progress. World experience defaults to recording outcomes. The settlement and two boss campaigns remain future work.

| 检查 / Check | 本版结果 / Result |
| --- | --- |
| 运行文件 | 220 个旧 Lua 路径全部保留，新增 16 个。12 件动画、贴图和图集逐一对比 SHA-256，与基线相同。另带许可证及素材说明，共 250 个工坊文件。 |
| 架构 | 236 个 Lua 文件，1,016 个依赖关系，无环。任务目录与派发器对应 54 项调度。18 种订单分属 7 个执行模块。 |
| 覆盖 | 47 行手册基线，125 项指南操作，含 18 本书和 8 种可调范围。逐行证据见对照表，未实现的后续主线单列。 |
| 自动检查 | 133 个 Lua 单测文件和 1 个架构脚本通过，后者含 42 项断言。Python 33 项通过。发现问题后复跑受影响项，计数按文件去重。 |

## M01　从预测到反馈 / Planning and feedback

- `planner_040.lua` 验证独立预测副本、非负数量、预留、设施占用、昼夜、腐败、搜索分片与改道。无地面木头时选取料、制斧、工作、拾取、回家、存入。少一份必需材料时无解，有现成木头时跳过制斧。两次样本改变 A、B 的选择，重载仍选 B，关闭后回到 A。
- 本地家园 E6CE0E6D8C87CFBA，记录出现 `take/118009 → return/log → deposit/log`。放置的 10 根木头由生存准备先捡起，规划器随后收到两次回程回执。1 根添火，5 根随身，另 4 根经 STORE 在箱内复核。制斧链由离线用例覆盖。
- 同局在真实鸟笼、锅和注册配方下，用 [planner_meal.lua](../../playtest/fixtures/planner_meal.lua) 分别预测有冰、无冰、少肉和玩家已提供蛋。结果为换 1 蛋、换 2 蛋、无可行锅、直接烹饪。四次预测未实际投料。独立的真实烹饪过程经历取胡萝卜失败、重算、开锅、收菜和吃杂烩，记录到 35 个动作统计键。

The wood and Pierogi checks distinguish projected steps from observed actions. The live run verified pickup, travel, storage, cooking and eating. The planner checks covered tool crafting and the alternative egg counts. No claim is made that every ingredient combination was cooked in game.

## M02　原版客户端、分片与插单 / Client and shard checks

| 证据与复现命令 / Evidence and command | 预期与观察 / Observed |
| --- | --- |
| S · `python3 playtest/quill_ground_world.py --auto-close` | 分开制作、召唤、预览、取消无订单、确认后客户端与服务端坐标相同。移除观察者及选区脚本的强制缩放，复测原版距离 30，坐标 (242, 38)，半径 16。圈选不再改变玩家镜头。 |
| C · 同上加 `--actions` | 采矿 6 击且圈外岩石不变，挖树桩，砍树 10 击，攻击间隔 0.466–0.467 秒。定点读蜘蛛书后原书归架，行牛目标生效，照料两株作物，指定地块粪肥养分由 0 到 8。 |
| B · 加 `--combat` | 备战成功，坚守两波后归位，中立目标未受攻击。6 次讨伐均有击败回执，伤害记录为零，无无敌。 |
| R · 加 `--feedback` | 客户端与分片标记均为 Master-1797416526-1，追踪文件存在事后事件。 |
| X · `python3 playtest/bulb_shards_world.py --order` | 双分片采 42 份荧光果，40 入冰箱，2 留作照明。 |
| P · `python3 playtest/priority_world.py` | 在取园艺书期间插入开采 #1，猎犬打断后续做同一单并完成。撤销 #2 后继续观察 15 秒，岩石剩余工作量为 6，订单未复活。测试布置了岩石、镐和猎犬，用服务端测试入口下单。客户端授权另由 C 和 S 核实。 |

`quill_ground.lua` 单测使用原版输入及轮盘脚本，逐项核验命令参数和工人入口。换人、背包、控制器和异常存档另有专门测试。实体效果抽查，未逐项手动点遍 125 个操作，也未穷举第三方模组组合。与旧说明不一致的地面背包与指定食材缺失处理，已按实际执行修订[指南](../GUIDE.md)。

Live sessions covered the client wheel, selected native actions, danger, cancellation, feedback and cave delivery. The other rows use the named code and regression checks. The tests did not manually exercise every control on every input device.

## M03　存档和资源开销 / Save migration and cost

`python3 playtest/migration_world.py` 从仓库中的基线提交导出隔离服。升级前后世界 F5097579ADBA4B5E 一致，当前锄地 #1、排队开采 #2、待机和石头预留 3 均恢复。解除待机并撤单，再次保存后队列为空，序号为 2。87 个地图记录与 3 次采摘猴尾草的样本在重载后保留。关闭学习返回基准值，重新启用返回原均值 1.667 秒。

首次持续运行在第 3 夜因黑暗死亡，鬼魂回家。火把许可等待压住避险重试，火坑也过早耗用燃料。原脚本在死亡后检查活人无敌，误报原版鬼魂保护。修复后避险保留唤醒信号，普通生存准备最多等 4 秒，临夜每秒复查。火坑在入夜前备料，临近天黑再添火，仍尊重预留。测试分别检查死亡和活人保护。变更后复核了相关的 11 份 Lua 脚本。

从同一世界的第 1 天快照 0000000006 复制到新隔离目录，复核学习开关后以 6 倍模拟速度连续观察至第 4 天。没有给奶奶调整生命值或启用无敌。无制作回复，火坑添火成功 9 次。每 60 模拟秒采样，共 23 次，生命均为 125。地图、经验模型、工作路线最多 146 / 91 / 6 条，上限分别为 192 / 384 / 128。没有新订单或死亡记录。

| 指标 / Metric | 实测 / Value |
| --- | --- |
| 决策耗时，8 个窗口，1,515 次 / Brain tick elapsed | 按样本数加权平均 4.449 ms，各窗口 P95 的最大值 17.853 ms，单次最高 56.931 ms |
| 整个隔离专服进程的峰值常驻内存 / Peak server RSS | 1,449.23 MiB，含原版游戏、世界及模组 |
| 无来源目标 / Unrequested work | `sources_040.lua` 由正式排序器拒绝无来源伐木，设置目标后按差额准入，玩家补足后停止。即使自主工作更快，也不得抢占玩家订单。 |

A first run exposed a darkness death while waiting for crafting approval. After the fix, the same upgraded save crossed three dawns with no deaths. This is one accelerated autumn observation. It does not establish multi-season survival, isolate mod memory from game memory or measure normal-speed frame rate.

## 复核 / Reproduction

从仓库根目录运行。Lua 检查依赖指向本机原版解包目录的 `DST_SCRIPTS`。迁移测试需要包含 `2cea625` 的 Git 历史。旧版引用的开发手册和本机工作指引保存在开发机，发行包不含第三方游戏脚本、个人存档、测试原始日志或 Steam 登录信息。

```sh
python3 playtest/architecture_scan.py
sh playtest/run_unit.sh lua5.1
python3 -B -m unittest discover -s playtest -p 'test_*.py'
python3 playtest/migration_world.py
```

本次本地证据目录为 `evidence/0.4.0/`，保留 `unit/`、`python.log`、`m01.log`、`wheel.log`、`combat.log`、`feedback.log`、`shard.log`、`priority.log`、`camera-check.log`、`upgrade-*.log`、`replay-restore.log` 和 `replay-performance.jsonl`。发行文件见[打包说明](../../release/README.md)。
