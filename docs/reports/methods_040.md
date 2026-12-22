# 同任务决策复核 / Fixed-task decision review

基线为 0.3.28 的 `2cea625`。按[源码清单](decision_ownership_040.md)核对 220 份旧版 Lua、12 份素材、47 项手册要求和 125 个操作。本轮以实际候选、搜索输出和执行路径作为归属证据。操作数量仅表示清单覆盖。

任务仲裁决定先处理哪项工作。HTN 和各领域模块展开可行方法，GOAP 比较路径，工人按原版动作和实际回执推进。直接控制、硬性权限、紧急避险和原版实体可用性保留原有约束。学习估价仅在启用时参与，默认配置仍为记录经验。

The arbiter admits the task. Domain methods build feasible alternatives, GOAP compares their costs, and the worker validates native outcomes. Learned estimates are opt-in. Direct control, immediate safety responses and permissions keep their dedicated paths.

|范围|提交给新架构的选择|执行与再观察|
|---|---|---|
|生存准备|preparation.Select 接收常规补给、天气、照明、火源和取料方案。methods.Select 比较雨具和灯具组合、热源、防护装备、制作和储冷|provisions 只提交选中方案，失效时移除并重搜。危急复温留在反射路径|
|结晶器|每个可拾物、可开采矿和合规冷藏点送入 executive 与 production|命中只计工作，按实际拾取净增冷藏|
|入库|haul.Store 按每个堆和每个同级合规容器建规则，分组、容量、路程和经验参与成本|复查槽位、预留与冷链，同次开箱的后续堆也逐笔重选和核对实收|
|换蛋|每个有普通鸟且可交易的笼子有独立 GIVE 规则。完整配方分别展开用料、换蛋、取蛋与烹饪，不混用不同方案的物料|用选中的笼子，交肉、地面新蛋和拾取各自核对|
|制书|fabrication 在配方完整可行时考虑所有可取基础书、书架和磨损|核对借书身份和订单，制作回执后记录新书|
|换肥|manure.Batch / Road / Trip / Pack / Payment 处理批量、道路、离家与返程、采收、等待、支付|最近活跃猪人、危险撤离和有效时窗是硬约束。沿用实际归属和实收|
|农田|cultivation 按完整种子序列比较，保留比例差异。空地换种可重选巨型|搜索未完成不提交换种，按季节和未播种穴位保留种子，续种和照料已种巨型|
|分锅|menu 比较整轮的可行分配。遵循玩家菜序、固定食材、保留量与浪费上限|厨房依实物回执推进，搜索按库存及锅具变化重建|
|进食和口粮|nutrition 包含直接吃、取食、烤制、换蛋和做饭。provisions 比较取现货和可制作便携餐|烤制须生料减少与熟料增加，口粮检查回程鲜度和随身承诺|
|石果|stone.Strategy 比较拾取、开果、取货、落地、储存、盐箱和拆堆|命中数量受限，不把随机产出计入现货。执行时重查同一动作和实体|
|渡海|expedition.Journey 比较陆路、可登船只、下水岸点、取桨与造桨、取船套件和部署|只提交首步，登船后原版划桨与离船继续使用实时反馈|

## 其他入口 / Additional paths

在基线清单上反查单选、距离排序、首项返回以及执行期间二次选择。补充通用取货、工具取得、地面肥料、取种、训练伙伴、鞍具、圈门与猪王返程。复核时发现临时营地的白天备粮和低饱食取食仍共用旧的单箱评分，停下旧档观察后补入 provisions.Camp。重验时从正式工人入口检查改选箱子、物品消失和两端实收。沿用原版权限、直接移动、应急避险、接触范围和实体回执。候选发现、许可约束与搜索选择分开记录。库存可用性、配方合法性和采收归属先于成本比较。

搜索保留预算。批量烹饪每层最多保留 48 个部分方案，配方查询另有每帧预算和每道菜 8000 组的枚举上限，不能承诺任意模组、任意规模下的数学全局最优。阶段结束后重读世界。保存游戏不包含搜索节点和实体闭包。

## 同任务改选 / Fixed-task changes

[对照用例](../../playtest/unit/decision_changes_040.lua)固定任务名和方法入口，每次只改一类现场输入。测试在 [goap.Resume](../../autonomous_wickerbottom/scripts/robot/goap.lua#L138) 读取真实展开的规则、各边实际价格和返回路径，交叉核对 [proposal.Solve](../../autonomous_wickerbottom/scripts/robot/proposal.lua#L42) 的记录与领域函数返回的实际目标。没有用 owner 字段代替验证。完整记录见本机 `evidence/0.4.0-methods/decision_changes_040.log`。数字为用例实体标识，领域入口对照和游戏内原版动作分别计数。

**10 组候选规则保持不变。** 对两次选中的整条路径 A、B 分别重算两次成本。表中每格均为 A / B，越低越优，单位为含惩罚的规划成本。实际值显示全部 10 组从 A 更便宜变为 B 更便宜。地形和接触风险通过 proposal 进入规则，学习估价来自 estimates。最终由 GOAP 改选。

|同一任务与领域入口|单处改动|A → B|改动前 A / B|改动后 A / B|
|---|---|---|---|---|
|[生存准备](../../autonomous_wickerbottom/scripts/robot/preparation.lua#L54)|首件装备的学习失败率升高|雨衣 → 雨伞|3 / 5|15 / 5|
|[结晶器](../../autonomous_wickerbottom/scripts/robot/production.lua#L132)|通往冰堆 2 的地形成本增加|拾取 2 → 3|3 / 5|18.2 / 5|
|[入库](../../autonomous_wickerbottom/scripts/robot/haul.lua#L32)|箱 2 附近有活跃威胁|箱 2 → 3|5 / 7|19 / 7|
|[自用换蛋](../../autonomous_wickerbottom/scripts/robot/htn.lua#L110)|通往笼 2 的地形成本增加|笼 2 → 3，后续食谱相同|10 / 12|40.4 / 12|
|[制书](../../autonomous_wickerbottom/scripts/robot/fabrication.lua#L105)|书架 2 附近有威胁|借 41 → 借 42，成书相同|7 / 10|21 / 10|
|[换肥](../../autonomous_wickerbottom/scripts/robot/manure.lua#L130)|通往采收点 2 的地形成本增加|先采 2 → 3|9 / 13|24.2 / 13|
|[进食](../../autonomous_wickerbottom/scripts/robot/nutrition.lua#L72)|通往第一处食物的地形成本增加|取食 31 → 32|4.3 / 6.5|19.5 / 6.5|
|[口粮](../../autonomous_wickerbottom/scripts/robot/provisions.lua)|取现货路线出现威胁|取 9 → 在锅 3 做饭|3 / 5|17 / 5|
|[石果](../../autonomous_wickerbottom/scripts/robot/stone.lua#L53)|通往矿点的地形成本增加|开果 → 拾取|5 / 6.8|20.2 / 6.8|
|[营地备粮](../../autonomous_wickerbottom/scripts/robot/provisions.lua#L10)|箱 110 附近出现威胁|取箱 110 的 121 → 箱 111 的 122|2.6 / 3.2|14.6 / 3.2|

**3 组由领域层先改变可行路径。** GOAP 在更新后的规则中选择。终点规则数量相等时，也必须查前置规则、实际实体和投料。

|任务与改变的输入|实际改选|决定可行性的代码|
|---|---|---|
|种植，x 种子从 5 减至 4|5∶4 → 4∶5|[cultivation.Layout](../../autonomous_wickerbottom/scripts/robot/cultivation.lua#L164) 排除种子不足的布局，2 种变 1 种|
|两锅按序做饭，x 从 4 份增至 8 份|首锅 y → x，次锅仍为 x|[menu.Round](../../autonomous_wickerbottom/scripts/robot/menu.lua#L73) 重建整轮用料，两边都有 4 条终点规则。原先的 x 不够连续两锅，增加后可以满足第二锅的指定要求|
|移动，撤掉可登的船|登船渡海 → 陆路|[expedition.Journey](../../autonomous_wickerbottom/scripts/robot/expedition.lua#L47) 去掉失效方法，2 种变 1 种|

日志中 `methods` 数值统计终点规则。不同书架共用一道成书规则，路径中的借取动作不同。每组最后五列依次为改选类型、前 A、前 B、后 A、后 B。短横线表示另一侧没有相同规则标识的完整路径，分锅分支重新编号也会改变标识。营地用例还调用 [PackCampRation](../../autonomous_wickerbottom/scripts/wicker_meals.lua#L270)，观察原动作在食物移走后失效，再检查原堆减少和背包增加。

The 13 fixed-task pairs observe the actual search and the returned target. In ten, the same alternatives reverse cost order. In the other three, stock or facilities change the available plans before search. The comparisons use controlled snapshots. Native outcomes are listed separately below.

## 验收 / Verification

### M01 开发回查 / Findings during acceptance

- 口粮取用只有 `source` 字段时曾漏记路线风险。现在候选携带真实取货点，风险提高会切换到做饭。
- 进食曾因夜长在 60 秒边界变化、受伤后风险持续衰减而反复清空搜索。现仅对有日照或照明约束的任务计入该时窗，连续衰减以 0.01 为缓存粒度。耗时与失败率新样本可立即使旧搜索失效。命中缓存后仍用当前精确事实逐步验证。
- 补木中断农活后反复取放同一堆种子。农田和仓储现在共用当季未播穴位的实际需求。危险中断保留种子，播种和换季释放需求。
- 第二天饥饿插入运木时曾连续 2269 帧停在进食。改用独占的完整配方路径，GOAP 只在单一后继的路线使用剩余行动成本作为下界。90 个可行配方的压力用例选中第 90 个，展开 5 个状态。整轮分锅另计首次等待和菜单跳过代价。
- 测试日志同时保留失败记录。孤立的编译通过、统计路径存在和选中任务均不视为动作成功。

### M01 实物回执 / Native receipts

离线世界 `61A5B7E15AECE923` 同局执行进食、补木。老奶奶使用原版生命值。记录见 `planner-native.log`。测试夹具提供初始物资和损伤事件，生产代码执行任务。

|水饺条件|实付肉 / 收蛋|开锅 / 收锅|实际进食|生命|
|---|---|---|---|---|
|有冰|1 / 1|1 / 1|水饺|70 → 110|
|交肉后撤冰|2 / 2|1 / 1|水饺|70 → 110|
|只有两块肉且无冰|0 / 0|0 / 0|胡萝卜|70 → 71|
|补入两枚蛋|0 / 0|1 / 1|水饺|71 → 111|

第三例厨房返回 unavailable，外层 meal_choice 找到可直接吃的胡萝卜，保住两块肉。第四例确认补料后无须交易。补木记录中，原版制斧成功，砍伐回执 46 次，拾木 9 次，箱内净增 9 根，同局累计原子动作耗时样本 169 条。

### M02 分项复验 / Parity

- 本轮合计 137 份独立 Lua 用例、42 个跨模块断言和 33 项 Python 测试通过。首次集中检查发现 11 份失败，修复后逐项复验。保留原有行为断言，补齐测试实体标识、配方名和世界常量。
- 受影响的实装包括进食中断后无空锅信号、同条件单一产物的价格剪枝、同箱物品堆身份、石果末批与提前冷藏、换肥收回阶段，以及收到更好装备后停止旧取货。额外复验记录在日志目录。
- 静态扫描覆盖 257 个 Lua 文件、54 个调度入口、18 类指令、7 个指令执行模块。基线清单核对 220 个 Lua 路径，47 行需求和 125 项附魔书操作均有对应检查。12 件素材及 11 份指南、界面和队列模块与 0.3.28 逐字节相同。
- K 八锅火龙果派订单对应 8 个锅具编号。8 次实际开锅回执均匹配，取料 2 次，第一锅与全部开锅分别用时 11.37 和 34.03 游戏秒，提前收锅 0 次，冷藏 1 批，制作询问 0 次。共同照料通过。见 `cook-native.log`。
- F 在两个排布中选择巨型方案，原版播种 8 株。读档后批号 1 和 8 株恢复，浇水 3 次，施肥 2 次，照料 32 次，巨型收获通过。批号 2 收获一根普通胡萝卜。用例加速了生长，不能推算自然季节产量和用时。见 `farm-native.log` 和 `farm-restored.log`。
- P 首轮只记录到远处追击，没有记录到近距离接触。测试夹具改为在限定的 4 秒内维持距离并记录位置，继续由正式感知和仲裁判定是否中断。首次复验通过。首次接触监听调整后再次复验，从喂牛开锅插入订单 1，距离 10.38 时继续订单，距离 2 时识别接触并中断。脱险后优先续单并结单。订单 2 撤回后 15 游戏秒内未复活，矿石剩余工作量仍为 6。见 `priority-first.log` 和 `priority-native.log`。
- X 双分片荧光果订单通过。实采 42 个，40 个入冰箱，2 个留作照明。见 `shards.log` 和 `shards-master.log`、`shards-caves.log`。
- C 独立客户端轮盘同局七单通过。选区开采获得 3 个岩石，圈外矿石保留。挖掘与砍树累计取得 4 根木头，蜘蛛网在选区出现且原书归架。驯牛目标改为骑行，照料两株，粪肥养分从 0 升至 8。见 `actions.log`。
- S 测试客户端分别制作召唤纸与指南，轮盘右键取消未发单，左键确认浇水点 (310, −298)，服务器收到相同坐标，半径 16。见 `guide.log`。
- R 客户端点击反馈，服务端保存记录，标记和后续事件匹配。见 `feedback.log` 和 `feedback-report.json`。
- B 第一轮订单 5 结单，但测试记录到一次生命值损失 6。日志显示首次接触发生在捡食任务中，早于订单。已在 `robot/encounter.Track` 订阅首次接触，进入范围或状态改变时唤醒正式仲裁，离开时注销。没有更改无伤断言、生命值或目标行为。见 `combat-first-native.log`。
- B 复验两轮驻守、六次目标订单均通过。第 5 单再次出现先接触后发单，游戏时间 156.900 收到状态变化，同帧触发响应。六例均为 hp=125、taken=0、lost=0、god=false。见 `combat-native.log`。

### M03 旧档与持续运行 / Upgrade and continuous operation

使用 [migration_world.py](../../playtest/migration_world.py) 从 `2cea625` 单独导出 0.3.28，在隔离的本地离线专服创建存档。首次观察在发现营地补给遗漏后主动停止，该次记录未计入结果。补齐后新建世界 `59C1C66AEE2EF1F8`，在同一世界内完成以下检查。

- 升级后保留订单 1、队列中的订单 2、待机和 3 个岩石预留。解除待机，按顺序撤单，正常采收并完成入库。第二次重载时两单均未重新出现。
- 采集 monkeytail 的耗时记录为 3 份，均值约 1.656 秒。关闭学习后使用调用方默认值，重载后仍保持关闭。重新启用后恢复相同的采样数和均值，地图恢复 78 个格子。
- 首次完整观察的第二天，照明准备与喂牛有多次候选切换。检查动作发现农田任务 69 在进食和照明中断后恢复，确认 4 步后完成。照明任务 51 等待可用燃料，随后收到 3 次火坑添料回执，复查补给后结束。候选切换不计作原版动作。
- 证据在本机 `evidence/0.4.0-methods/` 内。参见 `migration.log`、`upgrade-old.log`、`upgrade-migrate.log`、`upgrade-restore.log` 和 `upgrade-restore.jsonl`。性能以重载阶段记录到的专服进程及决策窗口为准。模拟加速 6 倍，采样周期为 60 游戏秒。

#### 夜间准入回查 / Night access

原观察跨过三次天亮，旧脚本仅检查存活、来源和上限。第 22 次采样为 125 HP，第 23 次为 24.95 HP。第三夜任务 100 提交 `PICK_GROWN` 随即被黑暗中断，两次 `REACH_LIGHT` 失败，第三次才成功。次日吃香蕉奶昔（bananajuice）和胡萝卜后末次为 36.95 HP。原日志没有伤害来源字段，不能把数值差精确归因给某个事件。参见 `before-light-restore.log` 第 1363–1410 行，`migration.log` 的通过标记只说明旧断言通过。

[催熟采收](../../autonomous_wickerbottom/scripts/wicker_book_harvest.lua) 原来只查接近点的地面和威胁。现在生成候选、提交 GOAP 前和行动途中都检查照明。夜幕过渡期还要有足够的随身光源或沿途持续照明。无路可走时保留原采收批次。[回归用例](../../playtest/unit/darkness.lua) 检查两端亮而中间暗、即将褪去的余晖、白天恢复与执行中途失光。

[旧档脚本](../../playtest/migration_world.py) 新增监听原版 `attacked` 事件的 `darkness` 标记，并在复验阶段要求命中数为零。复验从同一世界的第 6 号快照复制启动，原始档及第一次运行记录保留。相同的起始世界不保证每个游戏事件按完全相同的顺序发生。

第一次副本复查中，任务 67 走向盐箱时入夜，存放胡萝卜的目标失效，随后找光成功，采样仍为 125。看到与采收相似的风险后停止该次复查。见 `before-shared-light.log` 第 1150 行附近。

补救覆盖所有调用 [Dark.WorkAccess](../../autonomous_wickerbottom/scripts/wicker_dark.lua) 的工作。之前只采样当下亮度，黄昏的余光可能在到达前消失。现在会核对天黑前能否往返，以及过渡期装备光源或沿路固定照明能否坚持到工作结束。可用的随身灯作为装备前置保留。[入库候选](../../autonomous_wickerbottom/scripts/wicker_inventory.lua) 在容器分级前剔除不可照明的路线。重新验收了照明、仓储与书籍，以及另 89 份直接或间接依赖共用逻辑的 Lua 检查。

The initial survival-only check missed a severe HP drop. We retained that run, added a darkness-event assertion, and replayed a copy of the same save. A second interruption on a storage trip exposed the shared dusk-light check. The final replay uses the revised check for both harvesting and storage.

#### 最终复验 / Final replay

- `replay.log` 和 `upgrade-restore.log` 记录最终版对第 6 号快照副本的三次天亮观察。24 次采样均为 125 HP，原版黑暗伤害事件为 0，无无敌、无死亡。第 2 天盐箱接收胡萝卜、木箱接收石果、冰箱接收种子。第 3 天农活任务 74 完成实物采收。本次读书后的作物先被正常农活收走，未逐帧重现旧的 `PICK_GROWN` 现场。该分支的照明约束有独立回归用例。
- 拦截正式 `Machine.Consider` 检查 561 个候选的来源、正数量和退出条件。本地 225，生存 336，安全 0。未接纳无来源家务。地图格、学习模型和路线记录峰值分别为 192、144、7，设定上限为 192、384、128。
- 9 个计时窗口合计 1530 次决策，平均 9.52 毫秒。分窗口 P95 介于 13.03 到 45.94 毫秒，单次最大 196.47 毫秒。专服进程 RSS 峰值 1394.74 MiB。存在偶发耗时尖峰，窗口汇总不足以归因到某次搜索。6 倍速离线结果也不能推断正常速度下的长期多人服表现。见 `upgrade-stats.log` 和 `upgrade-restore.jsonl`。
- `python3 playtest/parity_040.py --evidence-dir evidence/0.4.0-methods` 对照本轮日志，逐行登记 47 项手册需求和 125 项附魔书操作。见 `parity.log` 的 REVIEW 记录及[逐项矩阵](requirements_matrix.md)。不同条目使用接口用例、原版动作、客户端或跨片场景中的相应证据。没有将 125 项操作全部在客户端手点一遍。6 倍速三天观察不覆盖完整四季。
- 本地交付包含 271 项的安装包及 543 项的源码包，文件与内容核对见 `local-zips.log`。G01 保持暂停，未上传工坊。

The final snapshot replay crossed three dawns with 24 samples at 125 HP and zero native darkness hits. All 561 candidates had a source and an exit condition. The worker checked individual actions against native changes. The exact earlier harvest sequence did not recur. The matrix distinguishes fixture coverage from client input and game sessions. Peak decision time reached 196.47 ms in the accelerated replay. No Workshop release was made.
