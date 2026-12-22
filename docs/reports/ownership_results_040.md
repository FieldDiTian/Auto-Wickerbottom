# 0.4.0 全量复核 / Full baseline review

以 `2cea625` 为准。[逐项决策及文件归属](decision_ownership_040.md)列出 220 份旧版 Lua、12 件素材、47 项手册需求和 125 个附魔书操作。[矩阵](requirements_matrix.md)标明各项验收路径。旧结果只供参考。原始日志在本机 `evidence/0.4.0-ownership/`。本轮只在本地开发和验收，不进入 G01，不上传创意工坊。

## P15 源码审查 / Source review

- 核对任务来源、订单优先级和抢占恢复，再追到具体动作。界面、权限、标记、生命及原版事件不独立生成自主目标。遇险和直接控制使用短路径，恢复前重核原订单身份。
- 厨房按菜序逐轮分配锅和可行配料，扣除前锅投影和保留量。自用餐、备餐、点菜分别保留原有条件。原版配方仍决定竞争产品。石果按实际开果预算选堆，随机结果等待工作事件，派按各锅的到达鲜度和缺口选择。
- 种植先按余季、水肥、家庭距离、照料和库存排除不可行方案，再按覆盖和实际收益比较普通及巨型布局。指定地块联合规划种子来源与点位。提交前重新检查土堆、种子、地块和占用。
- 对同一本书的不同施法点、同一批捕获物的可用鸟笼、蜂箱护具、可登船岸点、洞口往返白昼、换肥载量、疯猪目标与掉落、移植施肥、灭火器、失物与残锅分别检查。原版组件负责接触范围和执行结果。换肥地点仍取离家最近的活跃猪人。
- 搜索报告单列目标方法数、规则数和选中路径。只有实际完成或失败的动作才更新对应成本。预算用尽时等待后续决策，过期的目标不得记为成功。
- 静态依赖检查涵盖 256 个 Lua 文件、54 项调度和 18 种订单的 7 个工人模块。未发现循环。基线清单按内容摘要比较文件，源代码路径与用例覆盖各自记录。

This pass traces decisions beyond dispatch into the selected ingredients, sites, equipment, travel and inventory changes. The static inventory identifies ownership. Runtime checks are recorded separately below.

## M01 规划与实物 / Planning and receipts

`planner_040`、`sources_040`、`domains_040`、`production_040`、`ownership_040` 分别覆盖搜索、来源、跨领域分解、捕鸟采蜜和同任务改选。新增断言在任务名相同的情况下改变锅具可用性、库存预留、携带与取用、巨型种植用水、收益估计、理智、白昼、剩余开果预算和返程空间。

`planner_world.py` 在同一离线世界 `5EB08F3A36902E56` 中顺序运行。Meal040 通过游戏注册表核对产物，MealLive 跟踪交易、收蛋、锅具回执、进食和生命值。任务用游戏受击事件造成缺血，未给老奶奶开启无敌。

|水饺场景|实付肉|拾蛋|开锅 / 收锅|生命|
|---|---:|---:|---|---|
|有冰|1|1|1 / 1|70 → 110|
|第一次交肉后移走冰|2|2|1 / 1|70 → 110|
|无冰且只有两块肉|0|0|0 / 0|70 → 70|
|玩家补两枚蛋|0|0|1 / 1|70 → 110|

第二例在第一次交付和拾蛋后重新规划，第二次交付产生独立回执。第三例报告 unavailable 且保留两块肉，第四例收到补料后直接开锅。

首局补木在箱内净增 2 时主动停止。发现换树中断取料进度，木头需求还能为与木头无关的催长提供来源。改为只允许实际产物满足相应库存、在田作物或饥饿需要的方案。补料或改动目标后会在施法前重查。第二局曾存入 8 根，夜间备火取走 5 根，多次沿岸绕路失败，300 秒未达标。保留这两组记录以便回放。

后续对返程和去程分别检查通路。反复绕路失败时，原目标有重试间隔，附近地点短期增加成本。清桩待许可不再排除其他补木方案。复验世界 `60F754C4648D320F` 的 `wood-route-native.log` 记录了捡木入箱 7、原版制斧、25 次 CHOP、6 次拾木、返家后再存入 5 根，箱内净增 12 根，累计 79 个原版动作耗时样本。复验使用新地图，原失败地图上的同一条岸线未重放。另有相同坐标、通路切换与失败冷却的定向断言。

The first wood run was stopped and the next timed out. After the fixes, a fresh offline world recorded two deposits totalling 12 logs. The original shoreline was not replayed.

## M02 功能与素材 / Feature checks

136 份独立 Lua 用例通过，另有架构断言 42/42 和 Python 33/33。按失败点暂停，修正大库存搜索在非调度调用下的等待状态，换肥用例补齐时间接口。未放宽原断言。parity_040 将 12 件素材和 11 个界面、指南或队列文件与基线逐字节比较，并检查 47 + 125 行证据引用、220 个 Lua 路径和静态索引。文件与用例存在只说明覆盖关系。

### K 八锅与共同照料 / Pot and crop receipts

[用例](../../playtest/fixtures/cooking_round.lua)在服务端发出指定四料的火龙果派订单。以同一订单的计划路径提取 GUID，去重后核对成功的 COOK 回执。可选锅数逐轮为 8、7、6、5、4、3、2、1，8/8 口锅匹配。第一锅和全部开锅分别用时 11.60 和 34.13 游戏秒。取料 2 次，8 锅同时烹饪，没有提前收锅，未弹制作审批，一次冷藏入库 8 份。队友照料 1 株后跳过该株，自己确认 7 株，失败 0。日志为 `cook-native.log`。

### F 农田跨读档 / Farm across reload

[用例](../../playtest/farm_world.py)先准备空地、一组工具、水、肥和种子，在标签为 giant 的布局获选且收到原版播种回执后停服保存。从同一世界重载并检查批号和实际株数。这个场景人为同步生长时间，用原版 `DoGrowth` 加速生长，不能用来估计自然季节的产量或等待时间。

有三次测试未走完全程。首次在最后一次照料完成前推进了生长，两次动作未能确认，摘取一个巨型作物后缺工具。第二次补了锤子并等待动作结束，作物各自安排生长，脚本却要求同时生长所需的全部养分。第三次统一时间后收获八株巨型作物，锤开后的种子又进入下一批，实际种出八株土豆和一株胡萝卜，脚本仅接受单株。相应记录为 `farm-before-native.log`、`farm-staggered-native.log` 和 `farm-mixed-native.log`。

单株场景通过家园预留保护前一批掉落的种子。没有清除地上的实物，没有降低养分、照料、收获或巨型产量要求。增加断言检查第二批的实际播种数。

复验通过。第一批在两个布局方法中选中巨型组合，`PLANTSOIL` 与规划对应 8/8，读档后批号 1 和 8 株全部恢复。浇水 3 次、施肥 2 次、照料 32 次，收获 4 个巨型土豆和 4 个巨型番茄。日志可见取锤、锤击 8 次和拾取 40 次。第 2 批普通种植 1 株，收获 1 根胡萝卜。两批 `missing=0`。见 `farm-native.log` 和 `farm-reload.log`。

The farm check passed after fixing stage timing and reserving the recovered seeds. Growth was accelerated. The game produced the planting, tending, harvest, tool and pickup receipts.

### P 插单、避险和撤回 / Order preemption

第一次在喂牛任务中连续 1,712 次决策没有取出树枝，之后才提交取料。矿区订单先接收，远处追击未打断，靠近后没有记录到中断，订单已经完成，主动停止该局。缺少近身观察记录，单凭首局不能判定是仇恨丢失、位置未生效还是仲裁未触发。见 `priority-before-native.log`。

回到 P15，把单份饲料的每个候选锅编为一条独立路线，取料只取缺额，避免生成重复取料和多锅同开。增加八锅、背包堆叠、预留、已在煮、已收锅的断言。复验 `ownership_040`、`domains_040`、`beefalo_care`、`robot_kernel`、`task_handoff` 和架构断言。场景改为把追击者放到可走地面并核对 `Encounter.Observe` 的近身判定，保留同一条真实仲裁和安全控制路径。

复验世界中，已有树枝的喂牛方案第一次搜索比较 4 口锅、展开 9 个节点。发出 COOK 时插入开采单 1。追击者在 10.59 格时仍执行订单，1.85 格时 `close_pursuit` 中断，脱险后先续同一单，开采并收取掉落。再发单 2，动作未完成时撤回。15 游戏秒中矿石剩余工作量保持 6，订单未复活，喂牛任务恢复开锅。日志为 `priority-native.log`。场景使用服务端脚本发单，并在放置近身猎犬后安排 4 游戏秒移除。取料分支另用八锅断言检查。

The first run was stopped. The revised same-world check observed the real close-contact veto, resumed the original order and verified cancellation of the second. The first feed plan in this run used carried twigs.

### S、C、R、B 客户端 / Isolated clients

使用独立档案启动本机离线客户端和专服。脚本驱动游戏内菜单、瞄准和点击，检查客户端结果、正式 RPC 与服务器回执。测试威尔逊由启动器登记，未给老奶奶无敌。下列检查没有手动遍历全部控件。

- S 分别制作纸和书。核对火坑、龙鳞炉、装饰占用时保留纸和同一实体。轮盘右键取消未发单，左键确认水壶选区的客户端和服务器坐标均为 (-138, -130)，半径 16。
- C 同局七单。开采敲击 6 次得 3 石，保留圈外矿石。挖掘取 1 木，砍树敲击 10 次后累计 4 木，树和树桩均移除。两种连续工作间隔 0.466–0.467 秒。蜘蛛网在所选位置出现，原书归架。驯牛目标改为骑行，两株照料成功，圈内粪肥养分从 0 增至 8。见 `guide.log`、`actions.log` 及其对应的客户端、服务端日志。

- R 在客户端选择问题反馈，核对同一标记、服务器写入和事后决策轨迹。见 `feedback.log` 和 `feedback-report.json`。
- B 备战、驻守、讨伐的中文菜单与操作回执一致。驻守两波均未攻击中立目标。测试脚本移开角色后，两次自行回到岗位。猪人、鱼人和鱼人守卫各试带手杖与不带手杖两种情况，六个目标身份、死亡事件和订单结单回执相符，均为 `hp=125 taken=0 lost=0 god=false`。见 `combat.log`。测试布置了装备和目标，不能据此推断任意遭遇都不受伤。

Client automation exercised selection, cancellation, seven work orders, feedback, two defense waves and six hunts. Other controls are covered by the specific unit or interface checks in the matrix.

### X 荧光果 / Shard transfer

[双分片场景](../../playtest/bulb_shards_world.py)布置洞穴花丛和家园。测试角色先腾出背包并取得现成的工具，经过地表入口到达洞穴。从 21 株不同的荧光花采到 42 个果实。去程和回程都核对交出分片角色归零、接收分片有唯一角色。回到地表续原单，冰箱净增 40 个，保留 2 个照明，回执 40/40。见 `bulbs-Master.log` 和 `bulbs-Caves.log`。

The surface and cave shard logs agree on the 42 collected, 40 delivered and 2 retained. This run used a prepared cave patch.

## M03 旧档与运行开销 / Upgrade and operation

[旧档用例](../../playtest/migration_world.py)从 Git 导出 `2cea625`，在隔离目录用 0.3.28 新建世界 `6EE9AAFBD10ADF02`。0.4.0 读入同一世界并恢复耕地单 1、候补开采单 2、待机和石头预留 3。退出待机、分别撤单后恢复自主采收和入库。

第二次重载时队列为空，流水号为 2，预留为 3，地图记录 90 个。关闭学习后预测采用传入的默认值，读档后仍为关闭。重新启用后，同一地点采浆果的 3 个样本得到 2.688889 游戏秒，和存档前一致。

重载后的投喂是补查取料分支的现场记录。任务 36 在服务端日志 00:00:33 选中并完成取树枝，开锅后等待、收锅、接近、开门、入栏、投喂，00:00:37 完成。任务 45 随后走到出口并确认关门。这一轮没有因重复取料方案而持续搜索。

重载后 6 倍速运行，跨三次天亮进入第 4 天。每 60 个游戏秒采样，共 23 次，生命值均为 125，无敌关闭。开头两次农田阻塞分别报告无可做动作和物资或目标暂不可用。后续恢复浇水和照料。撤销的订单未复活。直接观察 `Machine.Consider` 的入参，计入重新选择及重试。657 次中现场需求 589 次、生存 65 次、紧急避险 3 次。所有候选都有来源、正数量和退出条件。

|重载阶段|本机记录|
|---|---|
|地图格、经验模型、工作路线的采样峰值|131、92、12，代码上限分别为 192、384、128|
|8 个统计窗口内的 1,516 次决策|按次数加权平均 5.886 ms，各窗口 P95 最高 21.253 ms，单次最高 61.296 ms|
|隔离专服进程采样峰值|1,385.10 MiB，含游戏、世界、测试和模组|

日志见 `migration.log`、`migration-old.log`、`migration-migrate.log`、`migration-restore.log` 和 `migration-restore.jsonl`。

The upgraded save retained both orders and the reserve. After cancellation and reload, all 657 decisions observed at the admission point had an allowed source and an exit. The run crossed three dawns in one accelerated autumn world.

## 交付与限制 / Delivery and limits

- [逐项矩阵](requirements_matrix.md)中 47 个手册条目和 125 个附魔书操作都有本轮证据。各项通过范围以末列用例为准。目录、界面、订单与工作执行的覆盖深度不一。未逐个在游戏客户端完整走完 125 个操作，也未穷举第三方模组组合。
- 新规划器负责可行方案、成本和执行顺序。原版组件仍决定可否行动和实际产物。直接操控、迫在眉睫的危险和接战时机保留短路径。菜单每个锅型最多保留 8 个同价候选，搜索有预算，未验证穷举最优。原失败岸线未回放，单个秋季的加速观察不能证明跨季稳定性。
- [复现命令](../../playtest/README.md)和[本地打包](../../release/README.md)。基线核对和升级要在含 `2cea625` 的 Git 仓库运行。在 `dist/local-0.4.0-ownership/` 生成安装和源码 ZIP。安装包含 256 个 Lua、12 件素材和 2 份许可说明。保持 0.4.0 本机开发版，暂停 G01，未生成上传清单。

The matrix records scoped checks, including simulated client inputs and worker tests. It does not represent 125 separate end-to-end playthroughs. The local build leaves Workshop publishing and G01 on hold.
