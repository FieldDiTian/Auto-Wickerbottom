# 自主维克巴顿 0.4.1 开发任务单 / Autonomous Wickerbottom 0.4.1 development plan

2026-12-16 制定 · 0.4.0 起点 `2cea625`（0.3.28）· 0.4.1 起点为 0.4.0 本轮本地交付（[methods_040.md](docs/reports/methods_040.md)）· 本机开发手册 `docs/《饥荒联机版》自主 Wickerbottom 模组开发手册.md` · [架构](docs/ARCHITECTURE.md) · [决策流程](docs/ROBOT_LOGIC.md) · [测试手册](playtest/README.md)

**创意工坊已回退至 0.3.28。用户明确恢复发布前，暂停上传所有 0.4.x 版本。**

**0.4.0 当前进度 · P11–P13、P15 和 M01–M03 已重新完成本地验收。旧验收只作历史证据。** [本轮验收](docs/reports/methods_040.md) · [决策归属](docs/reports/decision_ownership_040.md)。不发布。

**2026-12-22 用户确认，百日从接手已有基地起算。** 五份现有存档各自连续新增 100 个完整游戏日，期间独立做家务、补充资源、维持基地并抵御上门威胁。存档已有天数不计入。**2026-12-28 用户更新，陨石直接造成的家损不判负、不扣分，其余家损或家中起火，立即失败，最终 −999。** 见[生存评分表](docs/design/SV_SCORING.md)。核查 `playtest/home_trial.py` 的 `survival_daily.home_harm` 和回放，缺少覆盖时不得推定通过。六本账执行下文用户确认的门槛。[正式试验口径](#existing-homes)取代旧的从零开局方案。

**2026-12-21 范围（用户确认）：家务、玩家触发的战斗和战斗辅助、低服务器占用。独立生存 100 天仍是目标，用来证明她能长期守住家：自己一直活下去，打赢上门的季节 Boss 和猎犬袭击，不让夏季野火、冬季巨鹿这类事件把家拆掉（做法见[守家做法](#home-defense)）。不再追求自主推进主线和主动出门打通全部 Boss。** 两条线并行：[生存收敛线](#convergence) SV0–SV3 和[陪伴线](#companion) C1–C3。**当前项：SV1 五份既有基地的接管基线与逐账验证（[第 43 轮](docs/reports/sv1_r43.md)冬档失光、植物魔档失温，[第 44 轮](docs/reports/sv1_r44.md)冬档D242被拆，[第 45 轮](docs/reports/sv1_r45.md)植物魔档过热死亡，[第 46 轮](docs/reports/sv1_r46.md)植物魔档追击失温，[第 47 轮](docs/reports/sv1_r47.md)春档关机失光，[第 48 轮](docs/reports/sv1_r48.md)春档火狗引燃花台，[第 49 轮](docs/reports/sv1_r49.md)春档满百日、冬档饥饿后阵亡，[第 50 轮](docs/reports/sv1_r50.md)257 档火狗在家界内起火，[第 51 轮](docs/reports/sv1_r51.md)月雹变异鸟损伤遗骸，[第 52 轮](docs/reports/sv1_r52.md)冬档猎犬伤栏，[第 53 轮](docs/reports/sv1_r53.md)春档暗伤、Love LXX 蜜蜂起火和 257 档陨石伤树，[第 54 轮](docs/reports/sv1_r54.md)257 档陨石伤树、春档冻死，[第 55 轮](docs/reports/sv1_r55.md)春档背包起火、257 档陨石伤树，[第 56 轮](docs/reports/sv1_r56.md)冬档黑暗超时、Love LXX 杀人蜂起火与 257 档陨石伤树，[第 57 轮](docs/reports/sv1_r57.md)冬档存活守家 100 天但储粮与精神未过，[第 58 轮](docs/reports/sv1_r58.md)冬档与植物魔守家满百日，[第 59 轮](docs/reports/sv1_r59.md)五档家损或起火，[第 60 轮](docs/reports/sv1_r60.md)Love LXX、冬档、植物魔守家百日，春档过热、257 档陨石伤树，[第 61 轮](docs/reports/sv1_r61.md)植物魔、冬档守家百日，春档死于尖喙，Love LXX 熊獾伤冰箱，257 档三次陨石免罚后火狗起火，[第 62 轮](docs/reports/sv1_r62.md)植物魔守家百日，春档过热，冬档围栏、Love LXX 野火、257 档火狗，[第 63 轮](docs/reports/sv1_r63.md)Love LXX 和植物魔守家百日，春档暗伤、冬档伤栏、257 档野火，[第 64 轮](docs/reports/sv1_r64.md)三档守家百日，[第 68 轮](docs/reports/sv1_r68.md)冬档和植物魔守家百日，2026-12-29 按用户要求暂停开发和测试，单次连续无光上限 5 秒，百日未过），陪伴线 C1–C3 已完成，认领情况见各项。** [终局路线](#endgame)的自主部分不再执行，代码留在总开关后面。下面两段是调整前的状态，留作记录。

**2026-12-21 起，E05 按[生存收敛线](#convergence)执行：五本账、冻结范围、SV0–SV4 的退出标准和修改规则。SV3 通过前，自主主线推进冻结。当前项见上一段。** 推进顺序看 SV0–SV3 和 C1–C3，其余编号的关系见[该节说明](#other-numbering)。

**0.4.1 起按[终局路线](#endgame)推进，SV3 通过前其中的自主主线推进冻结。[E05 通用资源规划](#e05-resources) 的 R01–R09 已接入，R10 的未完成检查并入生存收敛线；R10 集中验收和[周期 0 独立生存开发局](docs/reports/SURVIVAL_TRIALS.md#solo-100)已暂停，尚未活满百日。E01、E02、E06、E08、E09、E10 已开发交付；E11 已交付通用交互原语六类（找、用、交互、做工、制作、去洞穴一趟），21 个主线节点有了执行步骤，其余 176 个仍无技能，月线自主推进停在 C005；E05、E07 已交付开田和渡海，并有夹具证据；E05 已复查 0.4 死因并划分开发集和验收集，验收未跑，余项未完；E03 已通过完整夹具，E04 已在真实中庭通过战斗夹具，Boss 战由 Codex 负责（[交接](docs/reports/boss_handoff.md)）。** 2026-12-16 用户确认：以击败天体后裔和暗影憎恶为唯一推进目标，恒温基地暂缓，G01 收窄为 E02。

## 版本安排 / Versioning

- **0.4.0 只交付新架构与 0.3.28 已有功能的完整迁移。** 执行 P01–P15，全部接入后集中完成 M01–M03。旧版已实现但手册未列出的功能也必须纳入。手册内尚未实现的新增需求另列后续任务，不能混入旧版验收基线。
- **总体规划由用户于 2026-12-16 恢复，按[终局路线](#endgame)推进。** 保留 G01、P16–P32、V01–V06 的编号和原文，0.4.1 起的顺序、取舍和拆版以终局路线为准。不得提前开发三条主线的全局调度或用新增功能替代旧版迁移。
- **0.4.1 起每个版本只收一个可测的里程碑。** 版内仍先完成全部功能再测试，版本切小，让最大的风险尽早暴露。
- 后续每个新版本按 **0.4.1 → 0.4.2 → 0.4.3 → …** 顺延，直到另行规划下一大版本。每次开启新版本先核对上一个版本，更新计划标题、范围及交接记录。任务勾选、提交、测试和复测均不单独升版。
- 准备发布时统一核对 `modinfo.lua`、更新日志和发行包版本。保留历史记录，区分开发中与已发布。

## 行为主线与技能的区别

**附魔书有效指令优先于任何自主计划。** 紧急生存与避险是执行约束，脱险后先续玩家单。没有玩家指令时，最终架构围绕三个长期目标自主决策，三者之间没有固定先后顺序。

| 长期目标 | 可派生的工作 | 停止或重算条件 |
| --- | --- | --- |
| A 建造并尽可能扩大恒温基地（**暂缓**，见[终局路线](#endgame)） | 规划布局、补建缺失设施、修复温度覆盖 | 可用面积无增益时等待新条件 |
| B 击败天体后裔 | 推进月线、筹备当阶段材料、运输 | 以原版胜利进度归档 |
| C 击败暗影憎恶 | 推进暗影线、寻找缺失祭品、补给 | 以终战事件与世界进度归档 |

家务、库存维护、探索和运输是可复用技能。每个自主子任务须记录目标来源、实际缺口和退出条件。没有来源时不能仅因常规库存低于旧阈值就抢占主线。例如月线缺六块石砖，只补真实缺口；玩家补齐后取消这项采集。两条 Boss 线归档后继续评估 A，无可行收益时安全待命。

迁移时用玩家请求、实际生存需求和指定的局部目标复现旧技能。保留已有自动化能力和玩家配置，明确记录旧版触发策略与新版仲裁的差异。总体规划尚未接入时，不伪造主线目标，也不以旧版家务循环充当长期调度。

## 现有进度与可复用资产 / 0.3.28 baseline

**0.3.28 为迁移基线，0.4.0 的发布测试见文首报告，复核结果见文末。** 下表记录起点 `2cea625` 已有的实现与素材。历史实测见本机开发手册第 7 章及[历史报告](docs/reports/)。旧功能逐项对应见[迁移对照表](docs/reports/requirements_matrix.md)。模块路径相对 `autonomous_wickerbottom/scripts/`。

| 已有成果 | 复用入口 | 0.4.0 衔接工作 |
| --- | --- | --- |
| 原版玩家、召唤、家园与跨分片 | `components/wicker_survivor.lua`、`wicker_hearth.lua` 与 `wicker_shard_travel.lua`（均在 components） | 沿用角色、家园和存档身份，补齐跨区域进度与恢复 |
| 附魔书、持书人和指令 | `wicker_quill_ui.lua`、`wicker_quill_target.lua`、`wicker_player_orders.lua`、`wicker_order_queue.lua`、`components/wicker_guide_registry.lua` | 保留客户端操作和服务器权限。允许重构内部代码，按下节逐项对照 |
| 任务决策、仲裁和回执 | `wicker_brain.lua`、`robot/arbitration.lua`、`wicker_task_state.lua`、`wicker_worker_dispatch.lua`、`robot/actuator.lua` | HTN 和 GOAP 通过同一套仲裁与执行器提交下一步 |
| 配方、产物、库存与家务 | `wicker_knowledge.lua`、`wicker_yields.lua`、`wicker_recipe_oracle.lua`、`wicker_stock.lua`、`wicker_housework.lua`、`wicker_command_*.lua` | 保留做饭、种田、采集、读书、交易和收纳技能，增加统一预测和验证接口 |
| 避险、战斗、经验与复盘 | `wicker_combat*.lua`、`robot/learning.lua`、`wicker_recorder.lua`、[测试工具与记录](playtest/README.md) | 复用现有控制器、离线用例和日志。新增主线阶段控制与规划诊断 |

### 美术和界面 / Reusable assets

素材路径相对 `autonomous_wickerbottom/`。沿用已登记的图集、动画、资源名和加载方式，来源与分发范围遵循 [ASSET-NOTICES.md](ASSET-NOTICES.md)。

| 用途 | 现有文件 |
| --- | --- |
| 附魔书封面、展开页、翻页和召唤纸图标 | `images/inventoryimages/` 内的 `wicker_command_book`、`wicker_guide_turn`、`wicker_summoning_papyrus` 三组 .tex / .xml |
| 地面书与召唤纸 | `anim/wicker_command_book.zip`、`anim/wicker_summoning_papyrus.zip` |
| 轮盘圆框、采收树枝和指令图标 | `images/wickerbottom_folio_rim` 与 `images/wicker_order_lens` 的 .tex / .xml |
| 交互和外观基准 | `wicker_guide_animation.lua`、`wicker_guide_inventory.lua`（scripts 下），[现有轮盘与菜单截图](docs/GUIDE.md#controls) |

<a id="guide-orders"></a>
## 附魔书优先级与兼容要求 / Guide orders and parity

**附魔书即 0.3.x 的维克巴顿指南。持书人通过服务器校验的有效指令优先于所有自主目标。** 自主家务、基地扩建、两条主线、探索与学习都不能抢占有效玩家单。指令所需的备料、移动和收尾归属该指令。优先级由统一仲裁保证，不能只给 GOAP 加分。

1. 收到有效订单后，暂停自主计划，保存已确认进度。在下一个可安全中断点交接，已提交的原版动作先核对回执，防止重复消耗。保留原有移动、待机、跟随和战斗指令各自的语义。
2. 原版紧急生存和避险规则仍生效。临时避险保留订单，脱险后优先复核并恢复玩家请求。受阻时沿用 0.3.x 的等待、重试、提示和超时规则，期间只允许原有仲裁准入的短时工作，不能开启新的长期自主计划。
3. 订单完成、撤回或失效后先处理有效候补。仅当没有有效玩家指令、待机或跟随约束时，才从最新世界状态重算自主计划。不得恢复被撤回的指令。
4. 允许拆分、合并或重写 0.3.x 附魔书内部模块。除明确要求的玩家优先规则外，玩家可见功能、触发条件、反馈及存档行为保持一致。以 `2cea625` 和[指南逐项操作](docs/GUIDE.md#actions)为对照，文档与代码有出入时记录差异，不能静默删减。

| 对照范围 | 必须保持的行为 |
| --- | --- |
| 交互与显示 | 开合与翻页、轮盘层级、鼠标和手柄、地图和地面选区、范围设置、确认取消、进度、状态、耗时估计及失败提示 |
| 玩家控制与家园 | 待机、跟随、地图移动、交换控制权、维护和避开区域、收纳、指定地点下线、遣散和重新召唤 |
| 工作指令 | 农务、施肥、采收、砍伐、开采、挖掘、补荧光果、两种粪肥任务、定点读书、驯牛、做饭、双菜单与制作许可、备战、坚守、讨伐、撤退和治疗 |
| 订单与联机 | 一项执行、最多六项候补，按接收顺序执行。首次撤当前，收尾时再次撤最新候补。新持书人首次下单后旧单收尾、清旧候补、执行新单。保留服务端校验、跨分片唯一性、旧档迁移和进度恢复 |

**验收例**　奶奶扩建时收到做饭单，随后遇险。应在安全点暂停扩建，优先做饭，避险后接着完成做饭和有效候补，再重新计算扩建缺口。如果避险中玩家已撤单，脱险后不得继续做这份菜。

<a id="working-agreement"></a>
## 执行与交接 / Working agreement

1. 开始前读 本机 `AGENTS.md`、本单、开发手册相关章节和最近一条交接。自上而下做第一个未勾选项；2026-12-21 起，当前项以文首为准，多个 agent 同时工作时按[分工与认领](#分工与认领--ownership-and-claiming)的会话流程认领。每轮可连续完成多项。开发顺序固定，游戏中的行动顺序由真实世界状态决定。
2. 每项完成时勾选并追加证据，更新“下一项”。P 类勾选表示开发交付，注明尚未实测部分。M 类为迁移验收，V 类为后续主线验收，均须实测证据。以本单排列顺序推进，不按编号字母重新排序。
3. 阻塞时记录原因、已尝试方案和解除条件，先处理本项依赖。遇到缺陷回到最早受影响项，撤销失效勾选并标明需复验的下游项。用户调整范围时先在变更记录写明影响，再更新任务顺序，保留既有编号与历史证据。
4. **完整开发后集中测试。** 0.4.0 在 P01–P15 全部接入前只做源码审阅、静态检查和用例准备，不运行单测、模拟、实机或生存试验。全部接入后集中执行 M01–M03。后续版本同样先完成当版全部功能再测试，每版范围只到一个可测里程碑。夹具起跑只证明局部能力，不能算作自然进度或端到端通关。保持已开的游戏运行。发现缺口立即返回开发，修复后针对性复验，禁止无变化的重复测试。[生存收敛线](#convergence)内的测量节奏按该节修改规则第 6 条。
5. 运行时保持本地离线可用。依赖服务器观测、原版动作、原版状态和回执。禁止直接修改属性、生成资源或伪造剧情完成。只有隔离启动器登记的测试威尔逊可无敌，奶奶始终遵守原版生命、消耗与死亡规则。

**Start with the first unchecked item. Record evidence and the next step after each session. Finish integration before the offline test pass.**

### 分工与认领 / Ownership and claiming

**不按 agent 固定分工（2026-12-21 用户确定）。** 任何 agent 都可以做任何未认领的计划项，约束来自下面的会话流程。2026-12-17 交接里“Boss 战归 Codex、E05–E09 归 Claude”不再是限制，[交接文档](docs/reports/boss_handoff.md)仍是战斗工作线的必读材料。

| 工作线 | 主要路径 | 开工前必读 | 过关依据 |
| --- | --- | --- | --- |
| 生存收敛线 SV0–SV3 | `robot/ledger.lua`、`robot/investment.lua`、`robot/resource_*.lua`、`wicker_strategy.lua`，以及生存、建家、取暖、觅食各技能 | [生存收敛线](#convergence)、[战略规划器设计](docs/design/STRATEGY_PLANNER.md)、[生存试验](docs/reports/SURVIVAL_TRIALS.md) | 各 SV 阶段的退出标准 |
| Boss 战与战斗夹具 | `wicker_combat*.lua`、`playtest/fixtures/champion.lua` | [Boss 交接](docs/reports/boss_handoff.md)、[单人 Boss 手册](docs/BOSS_COMBAT.md) | 夹具证据，不计自然进度；只由玩家指令、协战或 Boss 上门触发 |
| 陪伴线 C1–C3 | `modinfo.lua`、`modmain.lua`、`wicker_boss_commitment.lua`、`wicker_combat_assist.lua` | [陪伴线](#companion)、[指令手册](docs/GUIDE.md) | 各 C 项的退出标准 |
| 原版引擎仿真和 DST Gym（开发工具，继续使用） | `playtest/dst_*`、[playtest/DST_SIM.md](playtest/DST_SIM.md)；DST Gym 在 `/Users/ditian/Documents/ChatGPT/DST Gym`，是另一个仓库 | DST Gym 的 `v13/README.md` | 文档里的一致性检查；DST Gym 用于每次改动后的并行独立测试、短试验和场景库 |
| 共用热点 | `wicker_decision.lua`、`wicker_brain.lua`、`robot/tasks.lua`、`robot/arbitration.lua` | [架构说明](docs/ARCHITECTURE.md) | 同一时间只能出现在一条认领行里 |

#### 会话流程 / Session procedure

**2026-12-22 用户确认，只有 `DEVELOPMENT_PLAN.md` 允许并行编辑。** 各 agent 只改自己负责的计划项（含认领行和文首本线当前项），交接表只追加自己的记录。落笔前重读相关位置，保留其他工作线及既有交接。其他文件继续按认领行互斥。

Only `DEVELOPMENT_PLAN.md` allows concurrent edits. Edit only your own items, including your claim and your line’s current item at the top. Append your own handoffs. Recheck the affected lines before writing and preserve everyone else’s entries. All other files remain exclusive to their claimant.

每个 agent 的每次开发会话都按这六步走。

1. **开工。** 读文首的当前项、本节和交接表最后三行。运行 `git status`，记下工作区里已有的未提交改动，那些不是你的。
2. **认领。** 在要做的计划项下加一行 `- **进行中**：作者，日期，要改的文件`。一个会话同一时间只认领一项。
   - 这一项已有别人的认领行：做它下面没被认领的独立子项（例如 SV0 有五个子项），或者换一条不依赖它的工作线。
   - 除上述计划单并行编辑外，要改的文件已出现在别人的认领行里（共用热点尤其如此）：不改它，换项，或在交接表留言。
   - 隔天继续做时更新日期。日期超过两天的认领行视为失效，接手前在交接表记一行。
3. **开发。** 只改认领行列出的文件，要扩大范围先改认领行。遵守所在工作线的规则：生存线是[修改规则](#convergence) 1–6，其他线是上面的执行规则 1–5。别人的未提交改动不回退、不覆盖、不整理；确实要改同一处时在它的基础上改，并在交接行写明。
4. **自检。** 交付前对改过的 Lua 文件做语法检查（`luac5.1 -p`）。**改过模组 Lua 后，用 DST Gym 开并行世界跑一轮独立测试（用户 2026-12-21 规定，2026-12-22 起一律用 V13）**：在 `/Users/ditian/Documents/ChatGPT/DST Gym` 里运行 `for s in 11 22 33; do python3 v13/run.py --fast --workers 1 --ticks 3600 --seed $s & done; wait`；同一种子的世界完全相同，独立测试要换种子。`--mode forage` 换成野外开局。V13 没有 `--strict`，任务失败要看 `summary.json`。结果在该目录的 `build/v13/` 下。需要核对常速与加速一致时运行 `python3 v13/check.py --ticks 3600`。这一轮属于自检，和语法检查同级，所有工作线都做；执行规则第 4 条说的集中测试指的是验收，不受影响。DST Gym 不支持的情形用 `playtest/train.py`，它给测试端口加锁；用别的方式启动测试服之前，先确认 11000–11018 里要用的端口空闲。没跑的检查写明原因。
5. **交付。** 退出标准满足并且有证据时才勾选。没满足就不勾，写清做到哪一步、还差什么。删掉认领行。在交接表追加一行，以作者开头，写明改了哪些文件、跑了哪些检查和结果、哪些没验证、下一项是什么。当前项变了就同时改文首那一句。用户没有要求时不提交、不推送。
6. **停下来问用户。** 下面这些只有用户能改：六本账的门槛（包括 SV0 基线后的那一次调整）、运行范围和冻结清单、各阶段退出标准、修改规则、本流程。agent 认为需要改时，在交接表写明理由和数据，然后问用户，不自行放宽，也不绕过。

**Any agent may take any unclaimed item. Claim it with the files you will touch, stay inside that claim, run the checks your work line requires, and sign the handoff row with what changed, what was checked and what was not. Only the user changes thresholds, scope, exit gates, change rules or this procedure.**

<a id="beyond-040"></a>
## 后续总体规划验收目标 / Beyond 0.4.0

| 目标 | 完成证据 | 达成后 |
| --- | --- | --- |
| A 恒温基地 / Settlement（暂缓） | 在持书人指定家园内，关键工位与通路连通，记录多季节、干湿条件下实测安全面积、资源成本、温度极值和未覆盖点 | 持续修复和扩建，记录每轮可行增量及限制，不设永久完成标记 |
| B 天体后裔 / Celestial Scion | 跟踪 `alterguardian_phase4_lunarrift`，用 `wagboss_defeated` 和原版持久进度核验结果 | 收尾、更新解锁、返家。首通后不自动重复召唤 |
| C 暗影憎恶 / Umbral Abomination | 跟踪 `shrouden`，完成眼球终结，核验 `ms_defeated_shrouden` 与跨分片胜利进度 | 离场、收取奖励、更新圣殿地图，复核其余主线 |
| 共同验收条件（非第四条主线） | 三条主线中均能响应玩家、脱险续做、按缺口调度技能 | 无可行工作时等待事件唤醒 |

**世界已通关、队友刚完成、奶奶参与完成要分别记录。** 已通关存档可以跳过前置任务，不能充当机器人自主首通证据。模型预测、提交动作、目标消失和中间阶段结束均不能单独作为胜利证据。

## 第一阶段　需求与知识库 / Scope and knowledge

- [x] **P01 建立需求对照表。** 新建 `docs/reports/requirements_matrix.md`。按开发手册第 1–9 章及用户补充逐条列出需求、现有模块、正式调用入口、原版回执、中断恢复、缺口、对应任务编号和验收场景。覆盖家园、指令、生存、全套家务、联机、战斗与持续学习。逐条标明已接入、部分接入、缺失或待核实。为附魔书每个菜单项及子操作单列基线行，登记旧入口、权限、参数、回执、素材、新入口和 M02 证据栏。
- [x] **P02 确认规划器边界。** 对照 `wicker_brain.lua`、`robot/planning.lua`、`robot/tasks.lua`、`wicker_task_state.lua`、`wicker_worker_dispatch.lua` 和 `robot/actuator.lua`，记录数据归属、抢占顺序、计时与搜索预算、旧行为回退路径。一次只能有一个执行者提交动作。
- [x] **P03 定义知识格式。** 统一实体、动作、前提、数量、消耗、可复用设施、产物位置、空间关系、持续时间、概率、触发事件、失效条件、结果验证、来源及版本。提供鸟笼换蛋、温度场、祭品集合三条完整样例和格式校验器。
- [x] **P04 导入手册和原版知识。** 先读指定指南同一目录下的 `side.json`、`celestial.json`、`shadow.json`。以稳定 ID 关联条目，检查遗漏和重复。复用 `wicker_knowledge.lua`、`wicker_yields.lua`、`wicker_recipe_oracle.lua`，从当前配方和实际可见组件读取可供性、材料、配方竞争及潜在产出。
- [x] **P05 补齐特殊因果知识。** Wiki 与源码分析提供候选关系，实际版本的原版条件与回执负责核验。覆盖烧焦树、树桩、动态作物、特殊鸟等现有技能。主线知识仅建索引，专属回调随对应主线实现。标记确定、可能、未知及冲突，更新后只失效相关知识。禁止为推演执行有副作用的回调、抽随机数、生成样品或分发原版源码。输出按需求统计的覆盖与缺口报告。

## 第二阶段　世界模型 / World model

- [x] **P06 建立观测快照。** 区分角色、背包、家庭容器、地面、队友保留、在途和不可访问物资。区分未知、过期与确认不存在。记录地点、世界分片、观测时间与来源。避免合计库存重复计数。
- [x] **P07 实现状态转移。** 在独立副本上预测原料、耐久、槽位、掉落位置、设施占用、耗时和角色状态。区分任务预测与实际库存。囊括昼夜、腐烂、等待和条件产出；保证数量不为负、失败不记收益。
- [x] **P08 建立语义地图和进度记忆。** 记录家园、地形、通行成本、资源点、海岸、航路、洞穴入口、危险和主线地点。实现分片标识、置信度衰减、世界重置失效、跨分片同步及旧档迁移。加载时重查实体，不沿用失效引用。
- [x] **P09 实现在线学习 Online Learning。** 复用现有经验数据，用真实回执在线更新耗时、失败率和地点风险。区分玩家干预、中断和失败。限制记录规模，处理冷启动、失效和持久化。提供预测查询、关闭与回退接口。P12 接入成本估计，P13 回写结果，M01、M03 检查闭环。

## 第三阶段　目标、HTN 与 GOAP / Planning

- [x] **P10 接入目标来源与统一仲裁。** 处理持书人订单、生存约束和局部目标。快速路径和完整规划都必须先检查有效玩家指令，记录任务来源、抢占原因和恢复点。禁止独立家务优先级压过玩家请求或后续主线。此处只提供目标接口。
- [x] **P11 实现 HTN 通用分解。** 用已有的做饭、换蛋、取物、采集和入库任务建立方法、替代路径、共享前置、数量与中断条件。子目标继承订单与资源预留，已满足步骤跳过，缺信息时先观察。主线任务树留到后续版本。
- [x] **P12 实现局部 GOAP。** 从目标反查相关技能，保留准备后才可用的候选。以非负成本的 Dijkstra 为基线，加入状态去重、支配剪枝、确定性平局处理和跨帧预算。区分已达成、找到计划、暂时无解、知识不足和预算耗尽。
- [x] **P13 接入正式动作闭环。** 规划只提议下一步，沿用现有排序、任务绑定、准入、执行和回执。修正资源扫描过早只保留单个目标的问题。处理执行中撤回、目标消失、工具损坏、库存变化、等待信号和脱险重规划。将 P09 的预测用于可行方案的成本比较，按真实执行结果在线更新，保留可关闭和回退路径。若重构附魔书，同步填入 P01 的新旧映射，保留旧存档及指令协议兼容路径。
- [x] **P14 接入两个基础场景。** 木头补库支持捡取、制工具、工作、运回、存放。恢复生命支持换蛋、拾蛋、料理竞争、收获和食用。用同一搜索逻辑处理冰被拿走、再换一蛋、材料不足和玩家提前完成，不编写按场景切换的固定序列。

## 第四阶段　0.3.28 功能迁移 / Feature migration

- [x] **P15 完成全部现有功能迁移。** 按 P01 对照表逐行迁移附魔书、联机、角色、生存、家园、生产、读书、交易、装备、战斗、撤退、存档、学习和反馈等功能。记录每项的新入口、素材、执行、回执、中断与恢复。复杂任务走 HTN 与 GOAP，直接指令和紧急反射可走短路径，但共用仲裁与回执。旧代码兜底独自完成的功能不得算作迁移成功。静态审查无缺项才进入 M01。

本轮按生存准备、结晶器、入库、自用换蛋、制书、换肥、种田、批量烹饪、进食与口粮、石果、渡海逐项复核，同时排查其余旧版路径。在任务名不变时分别改变库存、路线、设施、风险或经验，记录候选、搜索结果与实际动作，标明决定方案的代码层。全部接完后集中测试。

## 0.4.0 集中验收 / Migration acceptance

- [x] **M01 新架构闭环。** 离线验证知识查询、预测副本隔离、资源守恒、HTN 分解、GOAP 改道、搜索预算和回执更新。覆盖补木头与水饺缺冰、玩家代补、材料不足。用决策记录证明新架构实际参与规划，历史样本能改变后续估计且不改变指令优先级。
- [x] **M02 旧版功能一致性。** 逐行核验 P01 的旧功能与素材，覆盖附魔书所有菜单、选区、取消、队列、换人、跨分片、存档和界面反馈。同局复现自主技能执行中插单、遇险、优先续单和撤单不复活。记录预期、实测、调用路径与证据，遗漏和退化回对应开发项修复。
- [x] **M03 迁移验收与交付。** 核验旧档兼容、经验保存、学习关闭与回退、长期运行资源开销及无来源家务不抢占。按实际存档改动安排针对性恢复测试。关闭 P01 中全部旧功能行，输出迁移报告、差异和后续缺口，核对 0.4.0 本地包，不自动发布。通过后才能开始总体规划。

<a id="convergence"></a>
## 生存收敛线 / Survival convergence（2026-12-21 起）

新试验由 `playtest/train.py` 在各档结束后自动生成 `score.md` 和 `score.json`，仅对照有评分的新批次，不回填旧试验。每轮改动按[生存评分表](docs/design/SV_SCORING.md)逐档对照。黑暗每秒扣 5 分，受到黑暗伤害立即失败（−999）。潮湿逐秒分档扣分，精神快速下降另扣分。巨兽、小头目（含树精、座狼）和 Boss 每次击败固定 +200 分。巨鹿与冰晶独眼巨鹿、熊獾与装甲熊獾分别按形态独立计分，每组两种都击败共 +400 分。其余正分、潮湿扣分和精神骤降参数暂作建议。

**2026-12-21 用户指示：把“机器人出问题、修、测、又出问题”换成有边界、可度量的收敛过程。** 本节是 E05 百日目标的执行方式。SV3 通过前，本节优先于[终局路线](#endgame)里自主主线的推进。新增编号 SV0–SV4，既有编号和历史证据不变。

**依据。** [生存报告](docs/reports/SURVIVAL_TRIALS.md)第 3–10 节，以及第二批独立生存 `training/runs/20261219-225718-4cb4u67j` 两局的 Master.log、Master.trace.jsonl 和 samples.jsonl。以下是日志分析，没有重跑；两局同图同址。

- **几本账同时亏空。** 觅食每天 52–76，消耗 75；理智在第 12–15 天归零。历次死因依次是黑暗、饥饿、暗影怪、寒冷。修掉一个死因，下一局换另一个。
- **预测没有接到调度上。** 两局第 1 天的 `STRATEGY` 行已写 `cold=21`，第 15 天起暖石在议程上，石头到死亡一直是 0/10。第 15 天之后，采石任务在 02 局被拒 517 次、选中 8 次，01 局被拒 847 次、选中 18 次，理由是 `prepare_food` 和 `climate:cold`（`wicker_decision.lua` 的出门检查）。天冷否决了解决天冷的任务。
- **手写名单与游戏不一致。** 02 局她站在家里熄灭的火坑旁 70 秒，`survive_cold` 报“无可执行动作”，身上的木甲在原版里是 180 秒的燃料，不在 `wicker_fire_fuel.lua` 的燃料名单里。同一现象 12 月 17 日已记在生存报告 7.4 第 3 条。
- **存活天数量不出进展。** 批次 `20261218-195724-4n325i5r` 里，同一份代码、同一张图的三份副本分别活了 7.3、21.9 和 20.7 天。每个配置只有三局，1–2 天的差别分不清是修改还是运气。
- **修复会带来新问题。** 冷热接管阈值提到 80% 后，出现在火堆和目标点之间来回走（生存报告 3.6）。

### 不变量 / Invariants

**“活满 100 天并守住家”等价于下面六本账在整个试验期内都不见底。** 前五本管她自己，第六本管家（2026-12-21 用户确认后新增）。 进展按每本账的速率衡量，不按单局存活天数衡量。

账户定义和安全线以[战略规划器设计](docs/design/STRATEGY_PLANNER.md)第 2.1 和 4.1 节为准：食物 3 天、燃料 2 晚、理智按下表短时例外执行。下表把其中会直接致死的账户归成五本，每本加一个速率指标；工具与护甲、项目材料是投入，不单列。速率门槛是初值，SV0 量出基线后可以调整一次，之后冻结。

| 账 | 不变量 | 速率指标 | 门槛初值 | 现有数据 |
| --- | --- | --- | --- | --- |
| 食物 | 全程不挨饿 | 首十日（实际吃进的饥饿值＋安全存粮净增量）÷实际消耗 | 不低于 1.3，第 10 天起每天结束时安全存粮不少于 3 天（2026-12-22 用户批准，SV0 后调整已用） | samples 的 hungerdelta 累计、stock、starving 和 hunger |
| 理智 | 不归零 | 5 日滑动净变化，最低值 | 净变化不为负。用户 2026-12-23 允许短时疯狂十几秒，单次连续不足 20 秒后须恢复，接战的来袭暗影怪须击杀 | `STRATEGY` 行的 sanity，samples 的 sanity |
| 光照与燃料 | 不受黑暗伤害 | 黑暗失血、最长连续无光秒数、原始无光秒数、符合条件的跨分片登记延迟、其余无光秒数、黄昏燃料 | 黑暗伤害为 0，单次连续无光 ≤ 5 秒，恢复光照即重新计时。累计无光仅作分析，黄昏够烧两夜（2026-12-25 用户确认）。仅跨分片时已装备正常发光的灯具，允许最多 3 秒原版光照登记延迟（2026-12-23 用户确认） | 原版伤害事件、分片交接回执、逐帧灯具与照度记录、黄昏库存 |
| 体温 | 不低于 0 度，不过热 | 每天低于 0 度或过热的秒数 | 0 秒 | samples 的 temperature、ambient |
| 生命 | 不到 0 | 每天非战斗失血，每天战斗失血 | 非战斗失血为 0 | samples 的 hp，trace 的 outcome |
| 家 | 关键设施（火坑、锅、冰箱、箱子、科技站、农田和移栽作物）不因猎犬、季节 Boss 或火永久损失 | 每次事件被毁或烧毁的设施数，恢复功能所用的天数 | 季节 Boss、野火和火狗造成的损失为 0（用户 2026-12-21 确定，做法见[守家做法](#home-defense)）；其他事件后 2 天内恢复功能 | 现有 samples 里没有看到建筑字段，SV0 补采集 |

### 运行范围 / Operating envelope

<a id="existing-homes"></a>
**已有基地接管试验（2026-12-22 用户确认）。** SV1–SV3 和 E05 百日验收统一使用 `spring`、`winter`、`love-lxx`、`love-lxx-day257`、`plant-demon` 五份存档的隔离副本。以 `@homes` 选择这五份。用户看过截图后停用 `summer`，该档仅保留历史证据，不参加回放。其他档仍按原版季节经历夏天。逐档报告，同图快照不算独立地图。原先从零选址建家的 wild-dev、wild-a、wild-b 方案停用。历史基线和死亡场景保留，短回放不计入百日。

- 每档从原快照接手已有设施和物资，以第一条存活接管记录为零点。按实际经过的游戏时间计日，每日 480 秒，百日要求连续 48,000 秒。首死即失败，复活、回档和不同副本的时长不能相加。
- 以接手时的库存和设施为期初值。记录收获、补种、烹饪、归仓、照明、供暖、灭火器维护的实际回执，分开列仓库与随身物资的净变化、设施损失与恢复时间。玩家原有库存不算她采集的产出。原版属性、天气、配方和资源消耗照常，不额外补给。试验条件及已有灭火器覆盖情况逐档注明。
- **春档唯一的库存替代条件（2026-12-23 用户确认）**。原档 112622 号仓库因没有加载 Storeroom 丢失。仅首次接管该原始春档的隔离副本时，测试工具在仓库原址放一台原版冰箱，按原快照逐堆转入肉类和肉料理，保留剩余保鲜时间。超出九格的肉料理用原有空冰箱。两台均计期初设施，肉类计期初库存。未加载的其他物资不补。重载、死亡回放及其他档不补发。
- 夜间优先利用确实在发光、能安全到达的蘑菇灯、龙鳞火炉等固定光源。离开光圈作业时优先用提灯、矿工帽，避免把火把作为日常照明。**2026-12-22 用户确认，允许为照明补给自主下洞采荧光果，回地表给灯具补燃料。** 2026-12-23 用户补充，补灯独立于主线开关，在提灯或矿工帽耗尽前按预计消耗和存量提前出发。家里无其他可用照明手段时，才最后考虑火把。跨分片时按同一角色的连续经历计时，核对下洞、采集、返程和加燃料的回执。家务与库存仍单列首次地表驻留，`playtest/home_trial.py` 的 `linked_light` 调用 `playtest/light_trial.py`，用两边的分片交接、灯具逐帧记录、伤害与原版动作回执核对往返。
- 旧 SV0 基线仅作历史比较。原验收脚本仍有周期 0 和旧世界集检查，适配前不得据其宣告新验收通过。正式百日试验冻结同一份模组，验收中不调参。各账门槛和修改规则继续有效。

**先在一个小到能证明安全的范围里做稳，再一次放开一个维度。** 范围外的自主行为关掉，代码保留，不删除。持书人的有效指令不受本节限制，照[附魔书优先级](#guide-orders)执行。

| | 内容 |
| --- | --- |
| 范围内 | 接管五份老档的既有基地，在地表做家务、维护原有设施、按缺口采集和补库。利用家周围和侦察过的食物、石头、树点；仅缺粮时可在这些食物来源中考虑高脚鸟、大象、落单野牛、兔子、蜘蛛等（2026-12-22 用户确认）；原版会自然发生的袭击和天气。上门的猎犬、季节 Boss 按下文守家做法应对。使用已放好的灭火器防野火和火狗，她负责按时开启和补充燃料 |
| 范围内的洞穴活动（2026-12-22 用户确认） | 仅限上述照明补给往返 |
| 不再执行的自主行为（2026-12-21 起不设恢复时间） | 任务层 `mission` 来源的自主推进（含 E11 的旅行、下洞和备货）；主动出门找 Boss 开战；照明补给以外的自主洞穴活动；航海和月岛 |
| 冻结的开发 | 生存线上不接受范围外的新功能。各 Boss 的打法只在玩家下令、协战或 Boss 上门时使用，见[陪伴线](#companion) |

这些自主行为由一个默认关闭的总开关在目标来源处统一关闭，不在各模块里逐处加判断。开关由[陪伴线](#companion) C1 交付。

<a id="home-defense"></a>
### 守家做法 / Home defense（用户 2026-12-21 确定）

**来袭选择（2026-12-23 用户确定）。** 巨鹿、熊獾或猎犬来袭时，在对话框询问玩家。① 主动应战，自己出家门准备战场并接敌。② 跟随玩家应战，找在线玩家一起打。③ 继续处理家务，忽略本次来袭。每次来袭单独选择。隔离开发测试默认主动应战并批准全部制作，包括预警结束后制作普通火堆。正式游戏由玩家决定，保留原有询问和回复接口。两种环境都遵守原版材料、配方、位置与执行结果。

巨鹿造成的损失可以完全避免，所以门槛是 0，不是“事后修复”。备战场是带到期日的准备工作，进战略议程，和暖石、囤柴同样处理。

**灭火器由玩家或测试模板放好，她只负责开和添燃料（用户 2026-12-21 确定）。** 摆放建筑一般不是玩家希望机器人自己去做的事，所以她不自己造灭火器，也不为它找齿轮。**开启时机：入夏前和火狗来袭前开启即可**，其余时间留在待机，省燃料。老档接管基线使用原有灭火器，记录缺口。若另用既定的全家覆盖灭火器模板，须在记录中标清测试条件并单列结果。重心放在打磨家务和战斗系统上。

**试验世界的野火保持原版默认，不关闭（用户 2026-12-21 确认）。** 夏天的野火由已放好的灭火器来防，同时检验她按时开启和添燃料这项家务。

| 威胁 | 做法 | 原版数据（取自游戏源码） | 现有代码（2026-12-21 静态阅读） |
| --- | --- | --- | --- |
| 夏季野火和火狗 | 核对既有灭火器覆盖范围。她在入夏前开启，夏季保持开启并添燃料；夏季以外，在可能出火狗的猎犬波次来袭前开启，波次结束、火灭之后关回待机（关回待机是我补的，用户只说了开启） | 火狗只在夏季和秋季的猎犬波次里出现，第 15 天之前概率为 0，之后按天数升到 0.1、0.2、0.333、0.5，夏季再乘 1.5。灭火器探测半径 15，满燃料工作 5 天，待机时仍保留原版的紧急响应。野火概率在世界加载时被缓存，改世界设置必须在加载前生效 | `wicker_flingomatic.lua` 只在已经入夏后才开启和添燃料，入夏前和秋季火狗来袭前都不会开。猎犬预警已有（`hounded:GetWarning()`、`GetTimeToAttack()`）。家园模板 `wicker_home_layout.lua` 里没有灭火器；从零开局的试验没有模板，需要测试工具在她定家后补放 |
| 冬季巨鹿 | SV1 主动应战时预警离家，准备照明和取暖，在家外击败巨鹿并保护设施 | 来袭时间由原版计时器 `deerclops_timetoattack` 给出 | `wicker_raid.lua` 已读取这个计时器，没有看到提前准备战场的代码；巨鹿打法已在战斗系统里 |
| 春季麋鹿鹅 | 巢区和基地重叠时防缴械与雷击，家外迎敌 | 入春抽选巢点，延迟 240–720 秒 | 仅核对原版，未实测 |
| 夏季蚁狮 | 地陷预警后离开设施范围 | 沙尘暴激活，初始愤怒 4.2 天 | 零客户端能否被选中未证实 |
| 第二秋熊獾 | 在家外接战，防止冲撞仓库 | bearger_timetospawn，预警 60 秒 | 未实测 |

[SV0 守家事件清单](docs/reports/sv0_home.md)列出依据及其余天气与地形风险。火狗概率以上述清单核对的原版分支为准，特殊概率循环在未越过最后一档时提前返回。

### 阶段与退出标准 / Stages and exit gates

每个阶段有唯一的退出标准。标准没过不进入下一阶段，也不在后一阶段里补前一阶段的缺口。

- [x] **SV0 量具。** [六账与基线](docs/reports/sv0_baseline.md)、[规则](docs/reports/sv0_rules.md)、[事件](docs/reports/sv0_home.md)、[V14](docs/reports/sv0_gym.md)。 不改行为。交付下面几样：
  1. 范围开关：由陪伴线 C1 交付，这里不重复做。C1 交付前，基线在现有代码上直接量。
  2. **账本日报**：每局每天六本账的速率，从现有 `STRATEGY` 行、samples.jsonl 和 trace 汇总，接到 `playtest/trial_report.py` 或 `playtest/training_stats.py`。
  3. **死亡场景库**：每次死亡留下死前若干分钟的起始快照和通过判据，可单独重放。先收现有四类死亡各一个：黑暗、饥饿、暗影怪、寒冷。
  4. **基线**：当前检查点 `c022a4c` 在 wild-dev 上 5 份、前 10 个游戏日的各账速率。
  5. **规则清单**：现有的硬门槛、白名单和手写常数，记下总数。起点是 `wicker_decision.lua` 的出门检查、`wicker_fire_fuel.lua` 的燃料名单、`robot/investment.lua` 的常数。
  6. **守家事件清单**：从游戏源码列出 100 天内会找上门的事件（猎犬波次、各季 Boss、夏季野火等），各自的触发时间、破坏对象和原版应对手段。清单以源码为准，不凭经验写。同时给 samples 补上关键设施的数量和状态，供“家”这本账使用。
  7. **仿真环境加载机器人模组**：已由 DST Gym v11 提供（Codex 2026-12-21 交付，位置 `/Users/ditian/Documents/ChatGPT/DST Gym`）。它每次运行先复制当前模组源码，再开多个互相隔离的地表世界，由模组自己的决策驱动她，输出每个世界的 `summary.json`、`server.log` 和 `trace.jsonl`。Claude 当天复跑 2 个世界各 1800 帧通过，用时 14 秒，端口在 11000–11018 内。本项剩下的工作：
     - 2026-12-22 用户指定本线用 V14，核对常速与去等待模式的逐帧决策和各账数据。两侧均为 1 倍时钟，替代旧 128 倍要求；
     - 默认的 home 模式用模组自带的基地模板；`--mode forage` 是野外开局，说明里写着可能停在等待建家，从零开局的独立生存能不能在里面跑还要确认；
     - 各世界从同一份 wild-dev 存档启动，暂不支持不同地图种子和洞穴，百日长度也没有跑过。
  8. **试验里的灭火器**：家园模板加入覆盖全家范围的灭火器；从零开局的试验由测试工具在她定家后补放，相当于玩家替她放好。这是测试条件，不是她的行为，在试验记录里注明。

  **退出**：不看原始日志，从日报能回答哪本账在亏、每天亏多少；基线、规则总数和守家事件清单已记录。
- [ ] **SV1 每本账单独转正。** 范围内，一次只动一本账。2026-12-23 用户指定先解决光照与燃料，再回到食物、理智、体温。
  - 2026-12-28 用户已同意恢复全部本地测试。[Claude 交接](docs/reports/sv1_handoff_20261228.md)与 [Codex 接手复核](docs/reports/sv1_r42_review.md)。已查 spring 第 265 代 D251。[第 63 轮成绩、季节库存和任务抢占复核](docs/reports/sv1_r63.md)已记录。[第 64 轮](docs/reports/sv1_r64.md)四档活够百日，三档守住家。[第 65 轮](docs/reports/sv1_r65.md)平均 89.08 天，三档活满，Love、植物魔两档守家百日，已列首命与季节库存。另记录锁分后存活时间。陨石直接家损豁免，保留后续事件。[第 66 轮](docs/reports/sv1_r66.md) 平均 71.65 日，三档满百，冬和植物魔两档无锁分。冬十日食物比 0.689。[第 67 轮](docs/reports/sv1_r67.md) 平均 68.39 日，Love 满百但锁分，植物魔锁分后 71.30 日饿死，0/5 守家百日。[第 68 轮](docs/reports/sv1_r68.md) 五档冻结 bd1aa3385，08:45:20 启动。 2026-12-29 按用户要求收尾暂停，测试均已退出。冬档、植物魔守家百日，另三档起火，Love LXX 存活中止。381e1230c 仅短回放，SV1 未通过。
  - （历史，认领已解除）Claude，2026-12-25，12-26、12-27 续。用户在复核后指示以存活 100 天为目标，细节自定，SV1 恢复开发。先做巨鹿激光的侧移躲避，再查受冻与其余死因。文件：`wicker_combat_duel.lua`、`wicker_combat_profiles.lua`、`wicker_combat_gear.lua`、`wicker_village_gear.lua`、`wicker_recorder.lua`、`wicker_raid_response.lua`、`playtest/unit/raid_response.lua`、`playtest/unit/recorder.lua`、`playtest/unit/combat_duel.lua`、`playtest/unit/combat_assist.lua`、`playtest/unit/battle_order.lua`、`playtest/unit/combat_brightshade.lua`、`wicker_bulb_expedition.lua`、`wicker_sanity.lua`、`wicker_combat_lureplant.lua`、`wicker_walking_cane.lua`、`wicker_raid_food.lua`、`wicker_route_hazards.lua`、`wicker_land_navigation.lua`、`wicker_long_route.lua`、`wicker_survival.lua`、`wicker_retreat.lua`、`wicker_brain.lua`、`wicker_activity.lua`、`wicker_pig_presence.lua`、`robot/actuator.lua`（只加施法失败日志）、`robot/observation.lua`（只改避雨等待条件）、`wicker_combat.lua`（巨鹿决斗中不因低理智怪停手）、`wicker_wetcold.lua`（受冻时走远路回家）、`playtest/unit/{retreat_routes,combat_choice,wet_cold}.lua`、`wicker_dark.lua`（黑暗中回到光里的路线）、`wicker_knowledge.lua`（只补配方失败原因）、`playtest/unit/{bulb_expedition,no_amulet,combat_lureplant,pig_presence,climate_trip,darkness}.lua`、`playtest/training/deaths.json`、`docs/reports/sv_existing_home.md`。 追加：`wicker_raid.lua`、`wicker_cooking.lua`、`wicker_combat_response.lua`、`wicker_summer.lua`、`wicker_stock.lua`、`wicker_unpin.lua`、`playtest/unit/unpin.lua`、`playtest/unit/wet_cold.lua`、`playtest/unit/giant_raid.lua`、`wicker_flingomatic.lua`（待机条件、火情即开、不浇灭照明火坑）、`wicker_provisions.lua`、`wicker_climate.lua`（点火前暂停灭火器）、`wicker_route_hazards.lua`、`playtest/unit/farm_hazards.lua`、`wicker_combat_group.lua`（不走进同伙的攻击前摇）、`wicker_brightshade.lua`（冻住的本体仍留出距离）、`wicker_season_gear.lua`（冬天补做暖石）、`wicker_spare_gear.lua`（季节装备可绕路去拿）。 12-26 追加：`wicker_decision.lua`、`robot/{maintenance,nutrition,tasks,observation}.lua`、`wicker_{rain,food_policy,meals,roasting,lightning,settle,resource_plan,storage,inventory,native_actions,stolen,worker_dispatch,ingredients,field_safety,foraging,combat_brightshade,stone_fruit}.lua`、`playtest/unit/{summer_fires,sanity_state,sanity_under_hunger,pack_haul,storage_state,stone_fruit,rain_loadout,tool_wear,combat_brightshade}.lua`。 再追加（12-26）：`wicker_strategy.lua、wicker_field_trip.lua、wicker_field_safety.lua、wicker_farm_nutrients.lua`、`wicker_drying.lua`、`wicker_worn_out.lua`、`wicker_housework.lua`、`wicker_survival_policy.lua`、`wicker_rations.lua`、`wicker_meals.lua`、`wicker_combat_brightshade.lua`、`wicker_brightshade_access.lua`、`wicker_spider_hunt.lua`、`wicker_stone_fruit.lua`、`wicker_inventory.lua`、`wicker_fire_fuel.lua`、`wicker_native_actions.lua`、`wicker_worker_dispatch.lua`、`robot/investment.lua、playtest/unit/shadow_hand.lua`、`robot/tasks.lua`、`robot/goals.lua`、`robot/executive.lua`、`playtest/unit/home_first.lua`、`playtest/unit/campfire_meals.lua`、`playtest/unit/chase_heat.lua`、`playtest/unit/saved_berries.lua`、`playtest/unit/investment.lua`、`playtest/unit/drying_rack.lua`、`playtest/unit/cook_ahead.lua`。 三追加（12-26）：`wicker_corpse_fire.lua`、`wicker_stolen.lua`、`wicker_medicine.lua`、`wicker_combat_movement.lua`、`wicker_combat_brightshade.lua`、`wicker_ground_storage.lua`、`wicker_craft_goal.lua`、`wicker_inventory.lua`、`wicker_strategy.lua`、`wicker_worker_dispatch.lua`、`playtest/unit/{corpse_fire,combat_snap,raid_medicine}.lua`。 四次追加（12-26）：`wicker_crop_group.lua`（挖掉互相护着的多刺旋花、砍开刺圈）、`wicker_wetcold.lua`、`components/wicker_shard_travel.lua`（未应答的传送重发）、`wicker_corpse_fire.lua`、`playtest/unit/{crop_group,fire_escape,night_torch,corpse_fire}.lua`。 五次追加（12-26）：`robot/planning.lua`（占住的家务自己不能执行）、`wicker_rain.lua`（风暴里护目镜和雨帽轮流换）、`playtest/unit/{held_chore_need,cursor,darkness,pig_presence}.lua`。六次追加（12-26）：`wicker_explore.lua`（为暖石远途找石头时优先）、`playtest/unit/{coat_wear,chase_heat,investment}.lua`。 12-26 晚追加：`wicker_den_fire.lua`、`wicker_storage.lua`、`robot/{explored,goals,recovery}.lua`、`wicker_pig_presence.lua`（甩远的巨兽睡下）、`playtest/unit/{explored,combat_group,den_fire,cursor,cold_break,chase_heat,dusk_torch}.lua`。 12-26 夜追加：新增 `wicker_woodlot.lua`（家附近无树时种松果备柴）及 `playtest/unit/{woodlot,rain_cool}.lua`，`wicker_resources.lua`（幼树不砍）、`wicker_survival.lua`（读书降雨降温、回家改走能到的点）、`wicker_climate.lua`、`wicker_flingomatic.lua`（浇水灭火；非夏季先保火坑）、`wicker_fire_fuel.lua`、`wicker_retreat.lua`（火圈脱身）、`wicker_inventory.lua`（冰箱换出腐烂物）、`playtest/unit/{hand_fire,fire_escape,storage_state,summer_fires}.lua`。 12-26 晚追加：`wicker_camp_stock.lua`、`robot/ledger.lua`、`playtest/unit/{coast_navigation,combat_wag,combat_gear}.lua`。 12-26 深夜追加：`wicker_material_index.lua`、`robot/{worksite,supply,encounter}.lua`、`wicker_ingredient_price.lua`、`playtest/unit/{calming_pot,warm_through,frogs_under_hound}.lua`、`playtest/train.py`（休眠感知的看门狗）。 雨具与尸体火追加：`wicker_rain_kit.lua`、`wicker_explore.lua`、`playtest/unit/rain_kit.lua`、`playtest/unit/meals_state.lua`、`playtest/unit/corpse_fire.lua`、`playtest/unit/summer_fires.lua`。 追加（12-26 晚）：`playtest/unit/{corpse_fire,fire_fuel_stock}.lua`，`robot/actuator.lua`（记录开箱等待）、`robot/observation.lua`（降温提前量）。 12-26 晚追加：`wicker_shard_travel.lua`、`robot/atlas.lua`、`playtest/unit/cursor.lua`、`playtest/unit/atlas_keep.lua`、`playtest/unit/shard_handoff.lua`、`playtest/unit/storage_state.lua`、`playtest/unit/climate_trip.lua`、`playtest/unit/combat_lureplant.lua`、`playtest/champion_world.py`。、`playtest/unit/storm_gear.lua`、`playtest/unit/failure_reasons.lua`、`playtest/unit/combat_gear.lua`。、`modmain.lua`。 守家追加（含新文件 `wicker_corpse_guard.lua`、`playtest/unit/corpse_guard.lua`，以及 `playtest/unit/rain_cool.lua`、`playtest/unit/woodlot.lua`、`playtest/unit/hand_fire.lua`、`wicker_dark.lua`、`wicker_flingomatic.lua`）（12-26 夜）：`playtest/{home_trial,survival_daily,death_scenarios,test_death_scenarios,test_home_trial}.py`、`playtest/training/sv_home.lua`。 12-27 追加：`wicker_combat_tinder.lua`、`wicker_treeguard.lua`、`playtest/unit/treeguard.lua`、`playtest/unit/wildfire_watch.lua`、`playtest/unit/smoke_before_heat.lua`、`playtest/unit/stray_hounds.lua`、`playtest/unit/combat_group.lua`。 12-27 再追加：`wicker_lightning.lua`、`robot/goals.lua`、`wicker_activity.lua`、`playtest/unit/{storm_cover,den_fire,darkness}.lua`。 12-27 三追加：`robot/investment.lua`、`wicker_woodlot.lua`、`wicker_decision.lua`、`wicker_combat_duel.lua`、`playtest/unit/{woodlot,investment,combat_duel}.lua`。 12-27 再追加：`wicker_pest.lua`、`playtest/unit/pest.lua`、`wicker_history.lua`、`wicker_foraging.lua`。 12-27 再追加：`wicker_settle.lua`。 追加：`playtest/unit/night_hands.lua`、`playtest/unit/raid_goggles.lua`、`playtest/unit/pond_evasion.lua`、`wicker_pond_threat.lua`、`playtest/unit/battle_order.lua`、`playtest/unit/village_gear.lua`。 12-27 再追加：`playtest/unit/pantry_run.lua`。 12-27 第 40、41 轮追加：新文件 `wicker_frost_harvest.lua`、`wicker_thorns.lua`、`playtest/home_stock.{lua,py}`、`playtest/unit/home_field_edge.lua`；`robot/{actuator,field,production}.lua`；`wicker_cold_season.lua`、`wicker_gear_repair.lua`、`wicker_garden.lua`、`wicker_home_range.lua`、`wicker_farm.lua`、`wicker_thorns.lua`；`playtest/unit/{fire_fuel_stock,combat_brightshade}.lua`、`playtest/training/deaths.json`、`robot/goap.lua`、`robot/supply.lua`、`wicker_carried.lua`、`playtest/unit/carried.lua`、`playtest/unit/field_first.lua`、`playtest/unit/cold_first.lua`、`playtest/unit/combat_response.lua`、`playtest/unit/resource_cache.lua`、`playtest/unit/darkness.lua`。
  - （历史）**已冻结**（2026-12-25，用户要求暂停供另一位 agent 复核）。SV1 未过，解除本会话认领。保留现有工作区与试验日志，未获用户恢复指令不继续。
  - 2026-12-25 [第三十一轮五档](docs/reports/sv_existing_home.md#sv1-第三十一轮五档)。24ba2c58a27f 接手满十日照明 5/5，五档均零暗伤，最长单次 4.47 秒。转入十日回归。固定回放、补灯储备、巨鹿守家与其他账另验，SV1 未过。
  - 2026-12-24 [驻守与作业照明三轮停止点](docs/reports/sv_existing_home.md#sv1-驻守与作业照明三轮停止点)。五档第四轮降至 0.016 秒/日，固定 18、27 键连续三轮升至 3.143、2.568 秒/日。全库 23/78，规则未增。本项及以下历次停手记录均为历史，已恢复开发。
  - 2026-12-24 [生存线四角色协作](docs/design/SV_TEAM.md)。主会话负责开发，战斗、生活和测试独立复核。沿用六步流程，普通玩法由团队查证。
  - 2026-12-24 [预警照明三轮停止点](docs/reports/sv_existing_home.md#sv1-预警照明三轮停止点)。原 18 键计入无光 0.414 → 0.923 → 1.429 → 1.702 秒/日，规则未增。雨夜新键过，巨鹿驻点空灯导致死亡。按三轮规则停手，等用户确认是否继续在原门槛下统一离家与驻点续航检查。
  - 2026-12-24 用户批准按复核顺序继续。依次处理寻光、补给、战前照明、巨鹿激光与火堆。保留原门槛，先定位原因再交接。
  - 2026-12-24 [失守原因和四份备战档对照](docs/reports/sv_existing_home.md#sv1-巨鹿和战后黑暗失守复核)。同装备读档诊断已完成，武器护甲都保留，矿工帽燃料原本为零。连续和重载共八次均击杀巨鹿，全部出现地表无光。旧 290 号首击有四例是激光。当时未改行为。
  - 2026-12-24 [巨鹿备战三轮对照](docs/reports/sv_existing_home.md#巨鹿备战三轮对照)与[停止点](docs/reports/sv_existing_home.md#巨鹿备战三轮停止点)。290 号固定六例三轮均零家外击杀、六死，战斗失血 173.10、239.66、51.36/日，改前 41.30/日。按三轮规则停手，待用户决定是否继续在保留原场景的前提下做同装备的连续运行和接手对照。
  - 2026-12-24 用户批准提前备战。巨鹿到家先拉仇恨再固定方向引离，途中仅顺路安全取一次装备，不回仓或制甲，保留原门槛。
  - 2026-12-24 [巨鹿引离三轮对照](docs/reports/sv_existing_home.md#巨鹿引离三轮对照)及[停止点](docs/reports/sv_existing_home.md#巨鹿引离三轮停止点)。290 号同源六例破坏前转向 0、6、6，三轮家外击杀均为 0，第三轮战斗失血 41.30/日，高于改前 11.57/日。按三轮规则停手。待用户决定是否改为提前备齐武器护甲、引离途中不制甲不折返。
  - 2026-12-24 用户批准继续。巨鹿已到家时先吸引仇恨，再引到家外火堆附近接战，避免来回跑。保留玩家选择和家外击杀零损失要求。
  - 2026-12-23 [开发授权三轮同源对照](docs/reports/sv_existing_home.md#开发授权三轮同源对照)及[停止点](docs/reports/sv_existing_home.md#开发授权三轮停止点)。隔离测试默认授权已生效。290 号每轮六次均在首次有效攻击前发生设施损失，原均值 5.50 处/次，三轮 6.67、6.00、8.33，按三轮规则停手。下一步待用户决定是否继续验证引开已在攻击设施的巨鹿，保留家外击杀和零损失门槛。
  - 2026-12-23 用户确认开发测试默认授权，玩家游戏保留权限选择。按上文新口径重验巨鹿已到场和短时疯狂的回放，以下停手记录为历史。
  - 2026-12-23 巨鹿理智与走位第三轮未过，按三轮规则停手。[同源对照](docs/reports/sv_existing_home.md#固定快照与同源对照)和[停止点](docs/reports/sv_existing_home.md#理智与走位三轮停止点)。预警前 289 号十次均击杀且设施无损，三次仍进入疯狂，仅 167/590 击在建火位置 8 以内。巨鹿到场后 290 号同源六例均无攻击，固定例三轮低温均 164.8 秒/日。待用户决定是否继续及本次主动应战能否在预警结束后自主制作普通火堆。
  - 2026-12-23 用户补充，围绕家外篝火或矮星接战，提前准备回理智食品或迅速击杀，战中减少耗时决策，保留即时闪避。按本次指示继续这一项，不扩大预警制作权限。
  - 2026-12-23 火堆防守第三轮未过，按三轮规则暂停行为修改。[固定快照和战斗位置](docs/reports/sv_existing_home.md#三轮固定快照与战斗位置)及[停止点](docs/reports/sv_existing_home.md#三轮停止点)。预警前同一晨档六次完整回放均先建火堆再击杀，五次设施无损，只有 65/352 次攻击在火堆附近，六局最低理智均为零。巨鹿已到场的 290 号六例均未击杀。固定清单 2840 → 2836，加上已单列的应答模块 2863 → 2873。未验收矮星实战。
  - 2026-12-23 用户批准继续。主动应战时提前备战，以家外火堆或矮星为中心，兼顾食物、装备、闪避后反击和返回补给。前三轮家外击杀均为 0/2。[固定快照、账本速率与未过原因](docs/reports/sv_existing_home.md#固定快照对照)。
  - 2026-12-23 用户将家外迎战巨鹿前移到 SV1。按[来袭选择](#home-defense)接入三种响应，验收主动应战时家外击败巨鹿、家里设施无损，SV2 继续回归。
  - 2026-12-25 用户更新光照判据。按原版逐帧读数，连续无光恰好 5 秒通过，超过 5 秒失败。每次恢复光照即清零，不按每天或整局累计判失败。切换分片本身不清零，跨片前后都无光且不符合下条登记延迟条件时，按同一段计时。无黑暗伤害、黄昏燃料和跨片证据要求保留。旧记录缺连续帧时仅在可证明的范围内判定。
  - 2026-12-23 用户确认每次真实跨分片到达时，须逐帧确认装备中的灯具持续正常发光，无黑暗伤害，且原版光照登记在 3 秒内完成。超过 3 秒整段计入无光。普通换装、燃尽、读档、缺少交接或灯光证据均不适用。原始无光与核准延迟分开记录，不改游戏规则。
  - 2026-12-23 用户指定自主补灯每趟目标 40 或 80 个荧光果，优先采荧光果平原的三联花。按实耗和腐败核对是否够用 7–10 天，保留安全返程和玩家指令优先。
  - 按[已有基地接管试验](#existing-homes)逐档检查。[接管记录](docs/reports/sv_existing_home.md)。
  - **退出**：五份老档接手后的前 10 个完整游戏日，该账逐档达到上表门槛。
  - 转正的账进入回归。此后任何修改让它跌回门槛以下，这次修改退回。
  - **夏季冰眼结晶器**（2026-12-22 用户确认，体温账，待开发）。入夏或夏季接管时检查家里已有的冰眼结晶器。空置时取用未预留的独眼巨鹿眼球，用原版 `GIVE` 装入，核对装填、降温启用和实际过热秒数。已开启不重复装，避开脚下冰圈。缺眼球时记录缺口，沿用其他降温手段，不主动出门打巨鹿。以 [plant-demon](docs/reports/sv_existing_home.md) 已有的结晶器、眼球验证。
  - **灭火器开启时机**（家的账，家务）：把 `wicker_flingomatic.lua` 的“入夏后才开”改成“入夏前和火狗来袭前开启”，见[守家做法](#home-defense)。
- [ ] **SV2 生存层与截止期。** 把账本从日志变成约束，四项：
  1. **不可返回点**，由游戏数值推出，对所有层级的任务生效，觅食也不例外。原版规律：无保暖时体温每秒降 1 度，离火时间上限为体温 ×（30 + 保暖值）÷ 30 秒；低于 0 度每秒掉 1.25 生命。回家所需的口粮和光照同理。
  2. **截止期松弛度**：带到期日的议程项按“剩余时间内能分到的工时减去还需的工时”计算，变负时取得保底时间，不被长期需求无限抢占。一项任务正是某个风险的解药时，这个风险不直接否决它，而是生成让这趟出门变安全的子目标。
  3. **进度监视**：预测的最早见底日连续 3 天没有后移，且对应议程项没有进展，记为事件并升级。
  4. **可供性取自游戏**：能不能烧、能不能吃、能不能用，读原版组件判断，不维护手写名单。

  **退出**：场景库全部通过；五份老档各自接手后连续活满 36 个游戏日并通过接手后的第一个冬天（36 天内未过冬的继续观察到过冬），六本账无一跌破门槛，期间上门的猎犬和冬季 Boss 不造成死亡，巨鹿在家外的战场被击败、家里设施无损失；规则清单总数不高于 SV0。
- [ ] **SV3 全年与百日。** 春、夏两季按同样的账和门槛转正，淋湿和过热计入体温账，各季 Boss 上门、野火和火狗计入家的账，入夏前灭火器已开启。然后冻结代码，五份老档均从原快照接手已有基地，逐档验证连续新增 100 个完整游戏日。
  - **退出**：五份存档均连续活满接手后的 100 天，六本账均达标，家务、资源补充和守家有实际记录。逐档核对存活连续性、模组摘要与各账证据后才勾选 E05。验收期间主线保持冻结，不要求主线有推进（2026-12-21 用户确认）。
  - 失败时回到 SV1 或 SV2 对应的账，不在本阶段打补丁。
**SV4 不再执行（2026-12-21 方向调整）。** 原内容是逐维放开洞穴、任务层自主推进和自主 Boss 战。除[照明补给往返](#existing-homes)外，这些行为留在总开关后面，默认关闭。SV3 通过即生存线完成。

<a id="other-numbering"></a>
### 与其他编号和规则的关系 / Other numbering and rules

**推进顺序看 SV0–SV3 和陪伴线 C1–C3。** R01–R10 和 S1–S5 是构件编号，说明做什么；什么时候算过关，由 SV 的退出标准决定。

| 构件 | 归入 |
| --- | --- |
| 战略规划器 S1 推演（已实现，只观察） | SV0 的账本日报以它为数据来源 |
| S2 投资（第一版已接入） | SV1、SV2 |
| S3 时间分配、S4 Boss 准备度、S4b 圣所远征 | 不再执行（2026-12-21 方向调整），已有代码留在总开关后面 |
| S5 百日验收 | SV3。验收期间主线冻结，不再要求“期间主线有推进” |
| R01–R09（已接入）、R10 | R10 未完成的检查并入 SV0 的基线和 SV1、SV2 的门槛 |

- **和“家务不得成为独立主线”不冲突。** 生存账的缺口属于[行为主线与技能的区别](#行为主线与技能的区别)一节说的实际生存需求，是有来源的目标。没有账本缺口作来源的囤货仍然不允许。
- **不新增第二套优先级。** SV2 的四项在现有唯一的优先级表（`robot/tasks` 的 precedence）和 `Decision.Rank` 的准入里实现，遵守[架构说明](docs/ARCHITECTURE.md)的“只有一套优先级”。SV2 开工前先写设计说明，写清每一项落在哪一层。
- **持书人指令照旧优先。** 生存层只约束自主任务。

### 修改规则 / Change rules

**2026-12-25 用户更新。** 生存线取消连续三轮速率未改善或规则数增加就停手询问的要求。记录数据和反例，查清原因后在授权范围内自行修改、验证并继续。原因未明时继续从现有证据和可区分解释的试验排查。下列六条、六本账门槛、各阶段退出标准和需用户授权的事项不变。

本节之内，下列规则取代“死一次修一次”。

1. **先归类，后动手。** 每次死亡或跌破门槛先写一行：哪本账，哪一层（知识、目标、仲裁、技能、执行），机制名。已有记录的机制不当新问题处理。
2. **修机制，不修实例。** 修改要让这一类问题消失，并至少替换一条现有规则。只加不减的补丁不合入。每次修改后更新规则清单总数。
3. **先加场景，再修。** 死亡先进场景库。修改合格的条件是：新场景通过，旧场景全部通过，已转正的账不跌破。
4. **用速率判断效果。** 单局存活天数不作为一次修改有效的证据。
5. **范围外的问题只记录，不修。**
6. **测量节奏。** 在本节内，每次机制修改后跑对应账的短试验（不超过 10 个游戏日）和场景库，默认用 DST Gym 开并行世界跑（见[分工与认领](#分工与认领--ownership-and-claiming)第 4 步）；它还不支持的情形（导入老档、百日、验收集）用 `playtest/train.py`。这一条替代[执行与交接](#working-agreement)第 4 条在生存线上的“完整开发后集中测试”；无变化不重复测试的要求不变，其他开发线仍按第 4 条。

**Survival work now follows fixed stages with rate-based exit gates inside a frozen operating envelope. Autonomous mission progress and self-initiated boss hunts stay off by default; defending the home against hounds and seasonal bosses is in scope; she switches player-placed Flingomatics on before summer and before fire-hound waves. A change is accepted only if it removes a mechanism class, replaces an existing rule, and passes the death-scenario regression.**

<a id="companion"></a>
## 陪伴线 / Companion line（2026-12-21 起）

和生存收敛线并行，可以由另一个 agent 认领。范围是用户 2026-12-21 确认的：家务照常维护，战斗只由玩家触发或协助玩家，服务器占用要低。测试节奏按[执行与交接](#working-agreement)第 4 条。

- [x] **C1 总开关和低占用。** [配对基线与验证](docs/reports/companion_c1.md)
  - [x] 1. 一个默认关闭的选项。关闭时任务线、Boss 承诺的自主候选和手册索引不加载、不运行。战略账本保留，生存线要用。
  - [x] 2. **打法按需加载（用户 2026-12-21 确定）**：各 Boss 的打法和战斗手册不在开服时加载，到需要战斗时（玩家下令、协战、Boss 上门）才去查、去加载。
  - [x] 3. 用现有的 `perf_sampling` 选项量出开关前后每次决策的耗时和 Lua 内存，记下基线。上限由用户看过基线后定。
  - 清点（2026-12-21，静态统计）：模组 325 个 Lua 文件、约 8.1 万行；`robot/guide_index.lua` 单文件 375 KB，`wicker_boss_commitment.lua` 40 KB；`modinfo` 现在没有这样的选项。这些模块目前是否在每个服务器上都被加载，还没有核实，是本项的第一步。
  - **退出**：关闭状态下上述模块不在已加载模块里，没有发生战斗时各 Boss 打法也不在已加载模块里（单测可查）；基线已记录；独立生存和持书人指令的行为不变。
- [x] **C2 玩家触发的战斗。** 保留备战、坚守阵地、讨伐三个指令和各 Boss 的打法。打法只在玩家下令、协战或 Boss 上门时使用。她自己决定离家找 Boss 开战的入口放到总开关后面。 [前后对照](docs/reports/companion_c2.md)
  - **退出**：开关关闭时没有任何路径让她主动离家找 Boss；指令触发的 Boss 战夹具结果和改动前一致。
- [x] **C3 战斗辅助。** 在现有的跟随、待机协战（`wicker_combat_assist.lua`）上补全：玩家在场打 Boss 时，她按这个 Boss 的打法协战。现有打法是按单挑夹具验证的，先列出 42 个入口里哪些在玩家在场时仍然成立（仇恨在玩家身上时的走位和技能目标），再逐个验证。 [42 项清单与协战回执](docs/reports/companion_c3.md)
  - **退出**：清单完成；每个标为支持的 Boss 有一次玩家在场的夹具通过记录；不支持的写明原因，协战时退回通用跟打。

**Runs in parallel with the survival line: one default-off switch that keeps the autonomous layers unloaded, boss tactics used only on a player's order, in assist, or when a boss comes to the home, and assist tactics verified with a player present.**

<a id="endgame"></a>
## 终局路线 / Endgame route（0.4.1 起）

**0.4.1 起只推进两条 Boss 线：击败天体后裔和暗影憎恶。** 2026-12-16 用户确认。恒温基地暂缓，家园只保留做饭和仓储所需的设施。本节的顺序表优先于全文的排列顺序：先做完 E01–E09，再按下表推进 P 项和 V 项。

1. **从终点往回做。** 先用夹具验证 Boss 能否单人击败，再接前置阶段。战斗是最可能让整条路线白做的环节，必须最先排除。
2. **主线顺序交给任务层。** HTN 只挑出某一阶段可用的做法，GOAP 只排这些做法的顺序、凑本阶段的材料缺口。不要把 GOAP 扩到主线层面。
3. **已有实现先复用，不重复造。** 航海参考 Auto Walking 模组的实现（见 E07）。陆地长途寻路已有按同一模组重写的 `wicker_long_route.lua`。
4. **证据分三类记录。** 夹具结果、自然进度、端到端通关分开写，规则同[验收目标](#beyond-040)：已通关的存档和夹具都不能当作自主首通的证据。

| 版本 | 范围 | 收尾里程碑 |
| --- | --- | --- |
| 0.4.1 | E01、E02、E03 | 夹具中单人击败天体英雄；战斗中持书人插单只进候补 |
| 0.4.2 | E04、E05 | 得出远古织影者夹具结论；验收集世界不调参活满 100 天 |
| 0.4.3 | E06、E07 | 从家出发，自主航行到月岛再返航 |
| 0.4.4 | E08、E09、P21 | 在自然存档里从天体英雄的前置推进到胜利 |
| 0.4.5 起 | P20 → P22 → P23 → P24，然后 P25 → P26 → P27 → P28 | 每版一段，开版时确认范围 |
| 收尾 | V01、V02、V04、V05、V06 | 端到端通关，不用任何夹具 |

**暂缓**：P17–P19、V03（恒温基地），P29 的跨线部分，P30、P31。两条 Boss 线归档后，再由用户决定是否恢复。**改写**：G01 收窄为 E02，P16 拆进 E06 和 E07，V02 和 V06 去掉扩建相关的检查。

**不再执行（2026-12-21 方向调整）**：任务层自主推进和主动出门打 Boss 不再是目标，上面的版本表不再推进，已有代码留在[陪伴线](#companion) C1 的总开关后面。各 Boss 打法通过玩家指令和协战使用。

### 设计 / Design

- [x] **E01 承诺窗口。** 在 `robot/arbitration`、`robot/encounter`、`wicker_survival_policy` 和 `robot/tasks` 里加入 Boss 战承诺，分三段：
  - **开战前**：核对待办指令、补给、装备、时段和撤离路线，任何一项不满足就不开战。
  - **战斗中**：持书人的新指令只进候补，不抢占。强制移动和撤回主线仍然立即生效。撤退线和危险接管由这只 Boss 的剧本给出；剧本没写的，沿用 20% 撤退线和现有否决。
  - **结束后**：胜利事件、剧本判定撤离或奶奶死亡之后，恢复常规仲裁，先处理候补。

  战斗中如果读档，从当前阶段重新观察，不重放旧动作。先写设计说明再改代码，附插单、遇险、撤单三个用例。本项改变了“指令优先”在 Boss 战里的执行方式，[附魔书优先级](#guide-orders)其余规则不变。
  - **证据（开发交付，未实测）**：[设计说明](docs/reports/commitment_041.md)。新增 `robot/commitment`（窗口状态、开战前五项核对、候补、阶段链、存读）、`wicker_commitment_live`（绑定实体）、`wicker_boss_commitment`（`Engage` 开战入口、每帧 `Update`）。接入附魔书入口（工作单进候补，待机、坚守、跟随延后，交换控制权暂拒，强制移动和首次撤回立即生效）、仲裁、遭遇分类、目标规划范围、单挑和群战撤退线、主循环和存档。`Orders.ReleaseCommitment` 按接收顺序交还候补。`robot/tasks` 与 `wicker_survival_policy` 无需修改，原因见设计说明。用例 `playtest/unit/boss_commitment.lua` 覆盖插单、遇险、撤单、开战前拒绝、阶段链和读档。260 个 Lua 文件语法与架构扫描通过，无环。按版本规则，单测与夹具在 E01–E03 全部完成后集中运行。Boss 剧本的 `commit` 字段由 E03 填写。
- [x] **E02 任务层的节点格式与接入（G01 收窄）。** 每个节点包含：
  - 稳定 ID，沿用 `robot/guide_index.lua`；
  - 父节点与前置条件；
  - 材料，取自索引里的需求字段；
  - 完成判据，只读原版持久状态和世界事件，例如 `wagboss_defeated`；
  - 负责的技能、失败后的重试方式、是否需要 E01 的承诺窗口。

  任务层作为新的目标来源 `mission` 接入 `robot/goals`，优先级低于指令和生存，高于家务。它向 HTN 和 GOAP 只交当前阶段的材料缺口。本项只做单条主线的顺序推进，不做 A、B、C 之间的调度。
  - **证据（开发交付，未实测）**：[设计说明](docs/reports/mission_041.md)。`robot/mission` 从索引生成月线 107、暗影线 93 个节点（树的先序，子项随父节点），字段含前置、材料、判据、技能、重试和承诺。判据只读原版组件或世界事件，本版填写天体英雄、天体后裔、暗影憎恶三个终点，其余标为 `unverified` 并阻塞本线（E08 补齐）。`wicker_mission` 每帧发布当前阶段，`Goals.Stock` 以 `mission` 来源交出本阶段缺口，`Tasks.RankTier` 把它排在 2.5 层，`wicker_stock` 和资源层级判断把阶段数量当作目标。规划范围随阶段变化，并修正了 E01 承诺键只在观测一侧缺失的问题。用例 `playtest/unit/mission_layer.lua`。262 个 Lua 文件语法与架构扫描通过，无环。

### 先排除风险 / De-risk

- [x] **E03 天体英雄的战斗档案与夹具。** 按 `SGalterguardian_phase1`、`phase2`、`phase3` 三份状态图，写出三个阶段的招式帧、伤害半径和阶段转换，沿用 `wicker_combat_profiles` 和 `wicker_combat_duel` 的档案驱动方式。夹具在天体祭坛旁布置奶奶、装备、食物和书，然后直接召唤，记录胜负、受伤、补给消耗和失败的阶段。这个夹具同时检验 E01。如果单人无法取胜，记录原因和可行的替代办法（装备、书、场地布置），交用户决定月线是否继续。
  - **进展（夹具，未达里程碑，2026-12-16）**：三个阶段的档案和承诺剧本已写入 `wicker_combat_profiles`。夹具为 `playtest/champion_world.py` 加 `playtest/fixtures/champion.lua`（`--boss champion|scion|abomination|fuelweaver`），记录胜负、各阶段受伤与出伤、按招式统计的伤害来源、补给消耗、承诺结束原因和插单结果。修正四处：承诺绑定后不再走袭击撤退，出生无敌期改为在保持圈外等待；铥矿棒的攻击特效只召唤攻击目标的暗影触手，已加入白名单（此前误用步行手杖出手，132 击每击 17）；单挑治疗可以吃回血料理，治疗线高于剧本撤退线；无客户端时 Boss 新阶段出生即休眠、卡在 `spawn`，夹具改为出生时保持唤醒。结果：一阶段 10000 血连续两轮零受伤击败（约 240 秒，铥矿棒和亮茄剑）；二阶段被旋转（200）和小虚影弹幕（108）打死，Boss 剩 11368/13000。插单验证通过：战斗中持书人下砍树单只进候补，队首不变（`head_kept=true/candidates=1`）。单测 140 份、架构扫描和 33 项 Python 测试全部通过。待做：二阶段旋转和召唤弹幕的躲避；撤退线释放后的脱离（本轮撤退后仍被追杀）。
  - **超前验证（夹具，不计自然进度）**：天体后裔和暗影憎恶的档案与承诺剧本已写入，暗影憎恶包含眼球终结（穿过水洼中心 12 次）。原版单独生成这两只 Boss 不会触发 `wagboss_defeated` 和 `ms_defeated_shrouden`，所以夹具只证明战斗本身。暗影憎恶首轮单人胜利 1 次（398 秒、受伤 49、踩踏 12 次、承诺以 `victory` 结束），复测 0/3，主要死因是召唤的暗影手和翅膀（各约 100）与光束；已加入召唤物轨迹回避，待复测。天体后裔的闪避有效（前 600 秒零受伤），但超新星灼烧（379）仍会致死，离场时机需要改。
  - **夹具第 11-20 轮（2026-12-17，均为夹具，不计自然进度）**：天体英雄一阶段每轮零到 18 点受伤击败（约 240 秒）；二阶段最好打到 2962/13000，仍会死。天体后裔最长坚持 1560 秒、打到 10599/16000，未胜。暗影憎恶未胜，暗影手是主要伤害来源。按每击记录的命中日志（Boss 状态、距离、她的动作）修正：
    - 承诺期内不再按袭击撤退，Boss 两个阶段之间也不跑开；承诺追踪距离 60。剧本 Boss 只在承诺内交战，撤出后不再以普通单挑重新上前；重新接战需要撤退线加 40% 血。
    - 二阶段旋转会以她的速度减 0.25 追踪，改为拿手杖直线跑开；跑开的单段路线上限 14（此前要求 49 长的直线，找不到就原地“被困”挨了七下）。
    - 小虚影在她身前 4 处排成约 14 宽的一排，冲向身后约 14：躲避改为看冲刺线，并走到这排身后（靠近 Boss 一侧）。
    - 天体后裔冲刺在 f54-f62 期间转向追她：远时站定、在第 57 帧左右才横向闪开；近于 13 时先后退。冲刺命中从每 900 秒约 9 次降到每 170 秒 2 次左右。超新星在最后一轮蓄力时离开。她跑不过后裔，撤退线降到 10%。
    - 暗影憎恶的召唤物按朝向而非物理速度判断方向；躲避时同时看所有召唤物的路线。拳击是前方 7.5、左右各 3.5 的矩形，暗影手从前方 5.7 的传送门呈 35 度扇形跑出 24：她站在 9.5 外正好在扇形里，改为绕到侧面 60 度外、5.5 以外。翅膀的落弹可达 Boss 18 外，翅膀在场时保持 20。
    - 血量低于 30% 时即使 Boss 在攻击范围内也会吃回血料理（此前一直等空档，背包里有菜却死了）。
    - 远古织影者：攻击判定接受档案中 Boss 的溅射伤害（此前一刀未出）；只在竞技场方框内拉开（跟到边缘它自己走出去并衰亡）；仆从按原版 `stalkerminion` 标签清理（此前名字写错，被吃回 16000）；只有疯狂时才能攻击的暗影引导者不再强行攻击；心控时站到方框外一步，结束后立刻回去。夹具中 Boss 衰亡记为 `decayed`，不算胜利。
    - 夹具：命中日志、承诺期不判“逃离”、每套装备 4 件铥矿甲、只让 Boss 和它的仆从保持唤醒（此前把地刺特效也设为常醒，织影者战斗中服务器四次原生崩溃，收窄后第 20 轮跑满 1117 秒未崩溃）。
    - 远古织影者第 20 轮：受伤 64，Boss 打到 8869/16000，最终因跟出竞技场衰亡。
  - **2026-12-17 开发实测**。见[单人战斗手册](docs/BOSS_COMBAT.md)与[分场战报](docs/reports/boss_trials.md)。第二阶段已经多次击败。独立第三阶段第 28 轮 754 秒通过，完整战第 28 轮第三阶段剩 2350 血撤退。天体后裔第 29 轮基准、第 32 轮春雨击杀，均验证候补。后裔为预置机械腿的分段场。暗影憎恶第 31 轮光束致死。全程原版生命值，所有夹具均不计自然进度。
  - **E03 夹具里程碑通过，2026-12-17**。第 34 轮种子 343634873，真脑连续三阶段，247 + 1209 + 950 = 2406 游戏秒，最低 76/125，进食 18 次。第 60 秒砍树插单保留队首、候补 1 条，最终原版三阶段死亡，承诺 victory。已改用这套默认携行。详见[战报与重现命令](docs/reports/boss_trials.md)。单次隔离场验收，不计自主主线或跨环境稳定。
- [x] **E04 远古织影者的战斗档案与夹具。** 按 `SGstalker` 写 `stalker_atrium` 的档案，做法同 E03。夹具的结论决定暗影线是做还是推迟，由用户确认。
  - **2026-12-17 开发实测**。已接手杖清仆从、天气风向标原版施法和梦魇护符识别引导者。第 26 轮 2000 秒超时，剩 3940 血。25、27 轮衰亡，不计胜。继续排查心控、竞技场边界与后半场回血。见[分场战报](docs/reports/boss_trials.md)。
  - **第 39 轮**。修正衰亡误记击杀及梦魇护符诱导疯狂时的理智读取。织影者 2100 秒超时，剩 5769 血。157 次清理动作均指向引导者，尚无手杖拦截回血仆从的实战证据。暗影憎恶第 852 秒致死。见[逐场结果](docs/reports/boss-20261217/index.md)。
  - **第 40 轮**。离线服补登记原版仆从生成名。120 只中被吞 85 只，实回 33022 血，手杖命中仆从 15 次，1350 秒超时。后续按[逐事件战报](docs/reports/boss_trials.md)处理吞食前群体拦截。
  - **2026-12-17 E04 夹具结论**。亮茄杖与亮茄头盔路线可单人击杀，依赖月线科技。新增双分片 `--atrium`，实际中庭原生门、钥匙、骨架和心房。真实中庭四季均有单次击杀、候补、任务击杀与香炉、骨甲、骨头盔原版掉落记录。第 53、54 轮在同一张地图退路受阻，40 秒死亡。第 55 轮在同图修改转弯判定后 822 秒击杀，失血 2。冬季两场胜利中寒冷分别占失血 200/212、573/625，热食仍会冷却。详见[分场战报](docs/reports/boss_trials.md)。本项只确认夹具，暗影线推进取舍仍留给用户。未完成自然进度或 0.4.2 验收。

### 补齐子系统 / Subsystems

- [ ] **E05 生存稳健性。** 让奶奶自己开辟并经营食物来源，包括开田、播种和存粮，不再依赖玩家留田。这一条改变了[生存试验](docs/reports/SURVIVAL_TRIALS.md)记录的“只经营家里已有的田，不自己开垦”的旧设计。开田必须在家园范围内，避开保护区，不拆玩家建筑。复查试验里的饥饿死因。按[已有基地接管试验](#existing-homes)冻结代码，六份老档各自再活满 100 天并守住家。
  - **执行方式（2026-12-21）**：按[生存收敛线](#convergence) SV0–SV3 推进，SV3 通过即本项验收，下一项是 SV0。R10 的未完成项保留原文，其中和五本账有关的检查在 SV1、SV2 的门槛里一并验证。
  - <a id="e05-resources"></a>**下一优先项 / General resource planning**（2026-12-19）。先按 R01–R10 解决跨任务资源分配，再继续 E05 食物产能、理智、狩猎与旅行时机。保持当前版本与终局范围。建家是首个使用者，禁止按某座建筑、某张图或某个测试种子写专用策略。
    - **依据**：开发集 `20261219-180644-s1swn87d` 的 wild-dev 三局第 5–6 天均开采过金矿。01 到第 14 天木石齐备仍缺金，02 同一金块入选搜索 17 次、5 次任务不可执行、零拾取，03 第 9 天两块燧石用于铲子后无镐，直到死亡没有再开采。详见[生存报告](docs/reports/SURVIVAL_TRIALS.md)及该批各局 Master.log、Master.trace.jsonl。不能据此断言第二局具体在哪条校验失败。
    - **边界**：战略层给出阶段、期限和生存预测，HTN 展开确定依赖。资源层只返回带来源、时限、缺口、分配、可行性与退出条件的事实。GOAP 比较获取方案，统一仲裁选任务，原 worker 提交原版动作，执行器核对结果。不得新增独立囤货目标、旁路动作或跳过制作许可。有效玩家单优先，紧急生存可临时借用自主预留，安全后先续单。按分片、角色、订单和任务区分，不跨世界沿用动态引用。
    - [x] **R01 统一资源账。** 复用 World、Transition 的位置和批次事实，按实体去重。区分背包、装备、可访问仓库、地面、在途、锁定和未知，记录保鲜期限、容量及玩家保留。地上、预计产物和在途不能提前记为可花库存。观察过期要求复核。无箱开局可背包交付。实物占格与净可用量分开，搜索和执行只扣一次预留。
    - [x] **R02 滚动需求。** 对确立的近期任务按依赖、有无替代、截止时间及确定度展开。按实际配方处理批量产出、库存中间件、共享余量、缺配方和环。独立消耗相加，库存下限取高，互斥分支不叠加。当前任务开缺口，后续需求只影响顺路机会，禁止远期终局材料引发早期远征。已建、已有、取消或玩家补齐时撤销需求。按库存、工具、订单、世界和阶段变化失效缓存。
    - **R01–R02 开发证据（静态，未集中验收）**：[库存](autonomous_wickerbottom/scripts/robot/resource_account.lua) 由 World.Spendable 和 wicker_knowledge 共用，结合 world 的批次、时效、分片、地面和在途分类及 transition 的槽位事实。制作前按实时可访问库存与预留复核，取物、制作和放置沿用原版回执。中断后重读现场。[需求展开](autonomous_wickerbottom/scripts/robot/resource_plan.lua) 和[观测适配](autonomous_wickerbottom/scripts/wicker_resource_plan.lua) 在 robot/observation 的资源扫描前处理建家、开田和议程。每条序列默认看当前加后两项，活跃账单才进 Goals.Stock。替代配方按当前材料缺口估价，实际配方和科技仍由制作器复查。观察签名变更刷新选点。用例 [resource_plan](playtest/unit/resource_plan.lua)、[resource_plan_runtime](playtest/unit/resource_plan_runtime.lua) 已写，未运行。R09 仍须逐路径核对各消费者。
    - [x] **R03 分配与释放。** 同一资源按来源和任务实例分配，区分已承诺硬预留、可抢占软预留和不占库存的预测。分配不能超过净库存。规划、提交和扣料前共用同一校验，任务可花自己的份额。玩家单、紧急、失败、长期阻塞、取消、读档和跨分片时先核对在途回执，再释放或重算，禁止重复扣料或永久锁定。
    - [x] **R04 工具能力。** 从动作、可用工具、实际耐久、预计工作量、替代来源和阻塞依赖估计断供风险。比较继续用、取备用、制作、顺路找原料和换来源。保护必要替换成本，恢复能力或需求消失后释放。覆盖采矿、砍树、采挖、农具、战斗、照明和航行，不能固定某件工具永远优先。
    - [x] **R05 联合产出。** 比较节省的未来路程、能力收益、拾取绕路、重量或占格、腐败、威胁和时间。只拾取实见且允许的物品，保留玩家物资、混种、保护区等限制。机会需求只在附近生效，满包、饥饿、已有足量或高风险时可以放弃。矿物、木材副产物、战利品、作物和种子共用选择机制。
    - [x] **R06 获取与交付。** 按需求记录来源、工作点和已确认交付。选源→准备→移动→原版做工→重看实际掉落→逐批拾取→核对净增→入库或随身交付。挥一下工具、杀敌、执行成功均不等于获得材料。遇险或接单时保留点位与进度，恢复时复查剩余物、他人拾取、变质和库存变化，消失则换源。
    - [x] **R07 出行可行性。** 出发和到场都查来源可信度、路径、工具和剩余次数、槽位、饥饿、照明、气温、危险、工作与返程预算。允许先取地面材料再造工具的有证据路径，禁止依赖同一缺失能力的循环。无路径时回报缺口，不能无工具空跑。共享给资源、洞穴和海上旅行，保持玩家指令语义。
    - [x] **R08 失败与学习。** 分开记录缺工具、耐久不足、缺材料、已预留、满包、目标消失、资源耗尽、危险、夜间、路径、动作选择器、回执未增量。携带任务、阶段、地点、对象、前后库存和拒绝依据。按原因决定补给、等待、换源、退避或刷新，不将工具问题写成矿区耗尽。只用可归因的实际结果更新时间、成功率和风险估计。
    - [x] **R09 消费者审计。** 列出建家、制作、燃料、开田、烹饪、装备、狩猎与战斗、远征、航海、任务节点及持书人指令的读取、扣料、确认、恢复入口。逐个接入并记录例外理由。复核自动制作、中间品、交易、施肥、容器转移和直接消耗原版动作，防止消费者绕开分配。检查搜索开销、失效和存档重建。
    - [ ] **R10 集中验收。** R01–R09 正式路径开发完成前只做静态检查和用例准备。之后先跑 Lua、Python、架构与隔离专项，检查火坑期拾金、工具争料、冬季燃料、砍树中断续捡、无工具有无可行路径、最后一格、插单及撤单、航行损坏、种烹争料。加入双计、失效、重复回执、预测撤销和无权消耗反例。再以相同配置比较六份老档，记录接管前后设施和库存变化、采矿到入包、无工具空跑、预留冲突、食物与理智、死因和帧耗时。发现功能缺口回对应项，禁止用建筑单例或短局替代整体验收。稳定后按 SV3 冻结代码做六档接管百日验收。
    - **R03 开发证据（静态，未集中验收）**。[任务分配](autonomous_wickerbottom/scripts/robot/resource_plan.lua)按任务来源、实例和产品分配，退避期释放软预留。[调度](autonomous_wickerbottom/scripts/wicker_brain.lua)传入实际执行者，[制作](autonomous_wickerbottom/scripts/wicker_knowledge.lua)核对订单、配方和可花库存。有效玩家单、紧急生存和当前主线步骤可抢占家务软预留，仍扣除玩家保留。[执行器](autonomous_wickerbottom/scripts/robot/actuator.lua)只为未预付的实际配方锁料，确认、失败和中断按同一回执对象释放，换分片或读档从实物重建，旧序号无效。已缓冲建筑不重复计费。[容器](autonomous_wickerbottom/scripts/wicker_native_actions.lua)开箱复查所有权、槽锁和余缺，按实收确认，取消不惩罚箱子。新增同产品争用、抢占和旧令牌用例，跨分片与中断仍待 R10 实测。
    - **R04 开发证据（静态，未集中验收）**。[观察适配](autonomous_wickerbottom/scripts/wicker_resource_plan.lua)调用 Knowledge.ToolStats、[掉落表](autonomous_wickerbottom/scripts/wicker_yields.lua)和 Plan.Workload。每种动作最多读 12 个当地目标，保底联合产出只算一次工作，未知部分暂按缺口估算。地面材料只减少工作量。按断供、期限、缺料和耐久覆盖率分配工具成本。[农田](autonomous_wickerbottom/scripts/wicker_farm.lua)按有种子且还需锄地的点位报量，[照明](autonomous_wickerbottom/scripts/wicker_survival.lua)复用夜间秒数和备用灯，[狩猎](autonomous_wickerbottom/scripts/wicker_spider_hunt.lua)与制作目标共用武器和防具判定，[航行](autonomous_wickerbottom/scripts/wicker_boat_trip.lua)按船桨耐久比较取桨、造桨及陆路。当前划桨预算按直线距离估算，绕行和失败磨损待 R07 复核。
    - **R05 开发证据（静态，未集中验收）**。[选点](autonomous_wickerbottom/scripts/wicker_resources.lua)和[远处矿场](autonomous_wickerbottom/scripts/wicker_settle.lua)按保底产物选矿。Plan.Floor 合并当季待播种子和近期策略存量目标，Plan.Pickup 比较折返、绕路、工具替换、占格、过期和天黑时间。矿物、木材副产物、农作物和战利品走同一地面物品入口，机会拾取限 8 单位内，复查需求、危险、混种和玩家标记。见[纯逻辑](playtest/unit/resource_plan.lua)、[适配用例](playtest/unit/resource_plan_runtime.lua)及[船桨恢复](playtest/unit/boat_restore.lua)。
    - **R06 开发证据（静态，未集中验收）**。[执行器](autonomous_wickerbottom/scripts/robot/actuator.lua)将原版动作和任务令牌交给[交付记录](autonomous_wickerbottom/scripts/robot/resource_delivery.lua)。做工核对 worker，击杀保留 6 秒延迟掉落窗口，按原生掉落实体 GUID、品种、数量关联分批拾取，直接采收核对库存净增。自动合堆丢失 GUID 时仍能普通拾取，不猜来源。[资源任务](autonomous_wickerbottom/scripts/wicker_resources.lua)只为当前缺口重访有剩余掉落的现场，到场重扫，过期、消失或需求撤销后停止追踪。现场最多 8 处，480 秒过期。随身及[入库](autonomous_wickerbottom/scripts/wicker_inventory.lua)记录各 8 条，按包内余额核减，入库核对箱增包减。会话记录不写存档，不增加可用库存。见[交付用例](playtest/unit/resource_delivery.lua)。
    - **R07 开发证据（静态，未集中验收）**。[工具准备](autonomous_wickerbottom/scripts/robot/resource_kit.lua)按随身剩余工作量判断，备用须先取回，凑料只认有证据的独立来源，地面取料和后续出库共用空格，先扣兼容堆叠余量，再按每格原版过滤条件匹配，复查先捡哪件才不会占掉其他材料唯一能用的格子。[行程预算](autonomous_wickerbottom/scripts/robot/resource_trip.lua)接入重访掉落、[矿区](autonomous_wickerbottom/scripts/wicker_settle.lua)、[洞口](autonomous_wickerbottom/scripts/wicker_bulb_expedition.lua)、[洞内采集](autonomous_wickerbottom/scripts/robot/expedition.lua)与[渡海](autonomous_wickerbottom/scripts/wicker_boat_trip.lua)。矿区按原版产出区分有无燧石，每次最多查三个候选，失败后轮换。途中复查该矿区能提供的材料是否仍缺、能否装下及随身耐久。到场先查地面，再查具体矿石。海上按渡口暂存 12 秒的[航路测算](autonomous_wickerbottom/scripts/wicker_sea_route.lua)，下船套装或登船前复查船位、耐久、饥饿和照明，持书人标点只按单程算。用例见[工具](playtest/unit/resource_kit.lua)、[行程](playtest/unit/resource_trip.lua)、[洞口](playtest/unit/bulb_expedition.lua)、[航行恢复](playtest/unit/boat_restore.lua)。
    - **R08 开发证据（静态）**。[失败归因](autonomous_wickerbottom/scripts/robot/resource_outcome.lua)按任务、阶段、对象和前后库存记录，区分缺料、竞争预留、工具、路径和环境。派发前拒绝不学习，挥击耗时与交付净增分开。建家、开田和最终制作按对应回执核对。见[用例](playtest/unit/resource_outcome.lua)。
    - **R09 开发证据（静态）**。[逐消费者审计](docs/reports/resource_consumers.md)列出读账、直接扣料、搬运、预付、失败恢复和例外。[动作授权](autonomous_wickerbottom/scripts/robot/resource_spend.lua)接执行器与锅料理，覆盖整组交易、掉落和施工、撤单、锁定和临时提高保留量。见[用例](playtest/unit/resource_spend.lua)。R10 按上述门槛推进。
    - **R10 未完成**。Lua 194/194、Python 216/216，架构扫描仍有五项旧报错。[专项记录](docs/reports/resource_consumers.md#r10)包括 R06 到场后空跑回修和隔离夹具调整。第三轮通过草丛入库、拾木炭、采无花果、制作与使用树木营养剂。[火坑期顺拾金块](playtest/resource_opening_world.py)专项通过，石头 0/12 时金块入包，补石后依次建成火坑与科学机器。后续独立开局见[报告第 10 节](docs/reports/SURVIVAL_TRIALS.md#solo-100)。原周期 0 验收方案已于 2026-12-22 被六份老档接管试验取代。
    - **交付证据**：逐项列变更文件、真实调用链、用例、证据等级、剩余缺口及下一项。R10 完成也不自动勾选 E05，仍须核对原有生存目标。
  - **进度（开发交付 + 夹具，未完成）**：[设计说明](docs/reports/infra_041.md)。
    - 开田：`robot/field_site` 在家周围 5 格内选地皮（家所在地皮、保护区、玩家建筑及其周围 1 格除外，优先紧挨已有农田）。`wicker_field_expand` 按身上、箱子、地上、现做的顺序找园艺锄。都没有时，以 `field` 来源请求 12 木头、6 草、2 燧石。最后对地皮执行原版 `DEPLOY_TILEARRIVE`。
    - 实机运行发现并修正两处：(1) 园艺锄是 `tile_deploy` 物品，原版动作不是 `DEPLOY`。(2) 她是没有客户端的玩家，附近实体会休眠，园艺锄卡在起钻动画里。现在从生成那一刻起保持它清醒，直到它折叠完成可以拾取。
    - 用例 `playtest/unit/field_expand.lua`。
  - **夹具证据**（`playtest/field_world.py`，空草地上的家）：
    - 给锄子：70 秒开出 2 块田，拾回园艺锄，播下 8 株（第 6 次运行）。
    - 只给原料：研究台旁按许可做出 3 木板、2 绳子和园艺锄，150 秒开出 2 块田、播下 7 株。夹具代替持有者批准了木板、绳子和锄的制作许可。
  - **复查与世界集（2026-12-17，开发集试验，不是验收）**：见[生存试验第 7 节](docs/reports/SURVIVAL_TRIALS.md)。
    - 世界集：`playtest/training/world_sets.json`。开发集 spring、summer、winter、love-lxx、love-lxx-day257、plant-demon、fresh-dev；验收集 fresh-a、fresh-b。三个新世界由 `tools/generate_world.py --base` 生成，带同一套只有建筑的入门基地。`tools/import_world.py` 导入了 `20261210植物人恶魔人.tar.zst`（plant-demon，与 love-lxx-day257 同图，所以放开发集）。
    - `train.py` 新增 `@development`/`@acceptance`、`--approve`（脚本持书人对制作请求回复 1）和 `code.json`（服务器加载的冻结模组副本哈希）。验收世界只能单独、`--fresh --until-death` 运行。`playtest/acceptance.py` 判定存活天数、死亡和哈希。
    - 0.4 代码上找到并修复 9 个死因：书架参数报错停服、夜里守光被附近敌对生物取消、黄昏离火回无灯的家、火堆没有整夜燃料、巨鹿睡在家旁时撤离没有食物、新开局第 1 天就为月线出远门、长路线原地空转 1.5 天、任务切换挂起导致断言停服、准备开田时吃掉种子。每项有单测或实机证据。
    - 开发集结果：winter 两次、spring 一次、plant-demon 两次活满 20 天；summer 前几轮 2.8–4.8 天死于黑暗或停服，全部修复后撑过夜晚，第 8.1 天饿死；fresh-dev 6–9 天饿死；spring 另有一次第 6.6 天淋雨冻死，最后一轮第 15.6 天因洞穴分片在高负载下停止推进被看门狗停服（无 Lua 错误，仍存活）。
  - **开局：探图、选址、建家（2026-12-17，开发集试验）**：用户指出新开局要像真人一样先探图、再选建家地点。此前的训练新世界是我在出生门旁放好的入门基地，这一做法撤回。见[生存试验第 8 节](docs/reports/SURVIVAL_TRIALS.md)。
    - `wicker_settle`：召唤点两件以上基地建筑都没有时进入开局。侦察阶段走前沿探索，按格子记下浆果、胡萝卜、兔子洞、池塘、草、树苗、树、石头、金矿、牛群、猪屋，以及蜘蛛巢、高脚鸟巢、猎犬丘、杀人蜂巢、鱼人屋、触手、海象营地、洞口等危险；黄昏在哪里就在哪里扎营，不回出生点。第 2 天起，见过 30 格、附近有食物和石头的地点就定下；最晚第 5 天按已见最好的地点定下。家搬到选定地点后，按攻略顺序建火坑、科学机器、木箱、烹饪锅、晾肉架，材料走普通的资源家务，每次放置照常请求许可。
    - `robot/site_survey`：纯函数评分（附近食物和材料加分，危险按距离扣分，猪屋太近扣分，离出生点越远略扣分），单测 `unit/site_survey.lua`。
    - 开局工具包：路上捡燧石、采树枝和草，先做斧头和镐子。
    - 跑出来并修掉的问题：训练召唤脚本把世界生成的孤零零一口锅当成玩家营地；没有箱子时收木头的计划永远"不可用"（现在没有储物时以背包为库存，`unit/supply_pack.lua`）；没有箱子时"带回家"把斧头丢在地上，于是反复做斧头（`unit/item_use.lua`）；同一块隔水的石头试了 113 次（找不到陆路的目标退避时间逐次加倍，最长一天）；附近石头挖完后整天停工（建家期间资源搜索半径 128，石头停涨 240 秒就去侦察时记下的石头区，路过时以近处所见更新记录）；饿了乱走找吃的（先走去侦察时见过的浆果、胡萝卜地）。
    - 开发集结果 `wild-dev`（第 1 天无基地新世界，`20261217-152013-lz55_ux3`，16 倍速，持书人自动批准）：第 4 天选址，第 5 天火坑，第 14 天科学机器，第 15 天木箱，第 20 天仍在为烹饪锅攒石头和木炭；活满 20 天，期间饥饿掉血 38。选中的地点旁有触手（扣 40 分），因为侦察范围内只有它同时有食物和石头。
  - **战略规划器 S1：按天推演账本（2026-12-17，开发集试验，只观察）**：用户确定新架构方向，见[战略规划器设计](docs/design/STRATEGY_PLANNER.md)。此前的捕兔尝试已回退，选址保留危险硬门槛（单测 `unit/site_survey.lua`）。
    - `robot/ledger`（纯函数，单测 `unit/ledger.lua`）：食物按腐烂快慢分档、先吃快坏的，饱食度、燃料、理智、季节日历，逐日推演 40 天，给出只靠库存的缓冲天数和加上家里产出后的首个出问题日。
    - `wicker_strategy`：每天黎明读背包和箱子的食物、可燃物、保暖和降温装备、家里移栽的浆果丛和农田作物；用前一天的实际变化校准"每天从野外带回的食物"和"理智净变化"，存在地图记忆 `map.ledger`；输出一行 `STRATEGY` 日志。不影响行为。
    - 核对：`playtest/strategy_check.py`（测试 `test_strategy_check.py`）把预测和样本里的实际事件对比。
    - 结果 `20261217-202954-xwozd78o`：fresh-dev 断粮预测误差均值 2.9 天（7 次中 3 次在 ±2 内，偏早 1.4 天）；理智预测偏晚 6.7 天（第 7 天饥饿时理智从 127 掉到 57，账户之间的连锁没有建模）。wild-dev 入冬受冻预测 18 次全部在 ±2 内（偏晚 1 天：秋末已有低温）；理智误差均值 4.4 天；前几天的断粮预测是误报（采集校准样本太少）。燃料没有实际采样，无法核对。
    - S1 第二版：账户连锁（没柴的夜晚按黑暗速率扣理智，饥饿日的夜晚一半算黑暗）；采集和燃料先用典型值（70 饱食度/天、300 秒/天），每天按实际修正 30%；只算她移栽的浆果丛（家附近的野生植物不算）；理智分两种状态校准（低于 55% 时她会主动回理智）；另给一个悲观日期（采集比平均少一个标准差）。燃料的实际事件定为"夜里连续两次采样在黑暗中"。
    - 结果 `20261217-212435-glvinoc5`（每个世界两份）：入冬受冻 36 次预测全部在 ±2 天内（平均晚 1 天，秋末已有低温）；理智 fresh-dev 两份 13 次全部在 ±2 天内（误差不到 1 天），wild-dev 一份误差 3.1 天、另一份理智没降下来，18 次误报；断粮误差 3.6–6 天，偏晚（典型值 70 对 fresh-dev 太高），悲观日期 14 次里 11 次提前 2–3 天预警；黑暗夜误差 5 天，悲观日期 17 次里 14 次提前约 5 天预警。
    - S2 第一版（2026-12-17）：`robot/investment.lua`（纯函数）按悲观预测排出每日议程，`wicker_strategy` 每天黎明打印 `AGENDA` 行。三个项目：存粮（平时 1.5 天饱食度，临近断粮或入冬时 3 天；不饿时白天也去采集，层级低于其他家务，临近断粮时采集半径从 48 扩到 96）、冬季燃料（临近断柴或入冬时把木头目标提到够 3 个冬夜）、暖石（入冬前 6 天内，家里有炼金引擎时提高石头和燧石目标，材料齐了就做）。木头、石头、燧石走 `wicker_stock` 的目标抬升，暖石制作走 `wicker_season_gear`，存粮走 `wicker_foraging` 和 `robot/observation`。单元测试 `playtest/unit/investment.lua`。
    - 同时修了开局建家卡住的问题（`wicker_settle`）：去石头区的路上只走不挖，现在到了会先捡地上的石头、再挖巨石；"停滞"只按还缺的矿物计算，捡燧石不再重置计时。wild-dev 一份第一次在开局造出了火坑。
    - 结果（`20261217-215607-g6wt8z_g`、`20261217-221245-m8ei371r`、`20261217-222823-a871qq9s`）：存粮逻辑确实启动（每局 70–230 次"stock the pantry"），但存量始终是 0：她每天从野外只采到 51–78 饱食度，而每天消耗 75，采到的当天就吃掉了。fresh-dev 仍在第 7–9 天饿死，wild-dev 在第 14–22 天死于饥饿、黑暗或寒冷。
    - 结论：瓶颈不是预测或议程，而是食物产能。家附近的野外食物不够一个人吃，只靠"多采"填不上。下一步的投资项目必须是能增加产能的：开农田（`wicker_field_expand` 已有，但被"先吃饱"挡住，材料也收得慢）、用烹饪锅把肉和填充物做成肉丸（同样原料饱食度更高）、移栽浆果丛（现在只会挖、不会种）。
    - 用户给出第一年投资清单（打蜘蛛、做锅、月岛石果、移植、种树、开田、金工具、矿工帽和提灯、第一个秋天去远古做分解法杖和两根唤星者法杖、月台、彩虹宝石），已写进 `docs/design/STRATEGY_PLANNER.md` 3.1 节，并逐项标了现有代码的能力和缺口。
    - 第一项"打蜘蛛"已接入：`wicker_spider_hunt.lua`（新选项 `spider_hunt`，经 decision、dispatch、tasks、goals 接入），野外产量低于消耗时议程打开 `hunt`；附近有落单蜘蛛就打（战斗交给 `wicker_combat.Work`，用 `Targets.Assist` 标记），没有就在傍晚前走到调查过的蜘蛛巢等它们出来；没武器先做长矛，去巢穴前先做木甲（护甲减伤 ≥60%）；捡怪物肉。调查（`wicker_settle.Look`）在建家后也持续记录看到的蜘蛛巢。每次放弃的原因打 `HUNT` 日志。
    - 结果（`20261217-233338-ws6lv_0j`）：一次也没打成。原因都是"做不出木甲/长矛"：野外开局两局一直没造出科学机器（长矛、木甲都要一本科技）；fresh-dev 有科学机器但木头一直被当柴烧，凑不齐 8 根。
    - 为做东西收集材料（2026-12-18）：新增纯函数 `robot/craft_goal.lua`（配方展开成原料、选第一个还没有的目标、缺口）和 `wicker_craft_goal.lua`（选项 `craft_goal`，经 observation、decision、tasks、goals、dispatch 接入）。议程新增 `goals` 列表（打猎时长矛、木甲；入冬前有科技时暖石）。当前目标的原料加在其他库存目标之上（`wicker_stock`），并通过 `robot/planning` 的 `s.strategyTargets`、`s.craftGoal` 进入 `robot/goals` 的采集准入（以前议程的木头目标根本进不了准入）。目标和建家下一件建筑的原料对烧火"锁定"：只有夜里火快灭（<25%）或她在受冻时才烧（`wicker_fire_fuel`）。材料齐了就做。
    - 同时修了：家附近没有建筑需要时不烧树；建家或目标需要木炭时，先烧孤立的树再砍树（以前只要还缺木头就永远轮不到烧炭，锅一直卡在木炭 0/6）；`wicker_spider_hunt` 的 `crowdMax` 在声明前被引用；在巢边等待改成保持任务（以前一等就被别的家务带走）；每个放弃原因都写进 `HUNT` 行，等待时还写出巢的状态。
    - 结果（`20261218-005731-n_ek1t5p`、`20261218-011708-964xvbfb`、`20261218-012712-to1q014o`、`20261218-014345-fm16bk26`）：野外开局每一局都自己凑齐材料做出了长矛和木甲，傍晚走到蜘蛛巢等待。fresh-dev 仍在第 8 天饿死（每天只采到约 55 饱食度，草被采光，长矛都没凑齐）；wild-dev 在第 21–23 天入冬时死于寒冷和饥饿（暖石要炼金引擎，两局都没建到）。
    - 打蜘蛛仍然一次没打成，原因找到了：巢的诊断显示 `inside=3 out=0 asleep=true`。她是没有客户端的玩家角色，引擎只在真实玩家附近唤醒实体，所以她身边的巢、怪物都处于休眠：巢不放蜘蛛，怪物也不动、不攻击。这影响的不只是打蜘蛛（她身边的世界整体比真实玩家安全），需要用户决定是否让她像真实玩家一样唤醒周围。
    - **对之前结果的更正（2026-12-18）**：在 `20261218-022040-j2jmtgou` 之前，所有无人值守的试跑（S1 预测校准、S2 存粮与打蜘蛛、历次存活天数）都是在"她身边大部分实体处于引擎休眠"的世界里测的：没有真实玩家在附近时，已经睡着的怪物、蜘蛛巢等不会醒来。只有猪人（0.3.0 起）、耕地机和测试里生成的实体是单独保持唤醒的。这些结果偏乐观，不能当作真实难度下的证据，需要在唤醒后的世界里重新测。
    - 用户决定（2026-12-18）：她一个人完整过主线，就是一个真实玩家，真实玩家能做到的她都能做到。`wicker_pig_presence` 从只唤醒猪人改成像客户端一样：她身边 `PLAYER_CAMERA_SEE_DISTANCE`（40）以内的实体每秒保持唤醒，离开后释放。已经睡着的静止实体（巢、建筑、植物）用"瞬间挂到她身上再放回原处"的方法唤醒（同 `wicker_equipped_light`）；移动中的生物不这样做，以免物理体脱节；巢放出的蜘蛛生来就是醒的。耕地机、测试道具等由各自代码保持唤醒的实体用 `_wickerAwake`/`_wickerHold` 标记，不归这里释放。另修了 `wicker_spider_hunt` 把布尔值传给 `Combat.Work` 守卫参数的错误（第三个参数是守卫函数）。
    - 结果（`20261218-022040-j2jmtgou`）：巢醒了（`asleep=false`），她真的打起来了（`DUEL_STRIKE` 攻击），多次捡到怪物肉。世界变真实后更难：wild-dev 第 15、18 天死于饥饿，理智归零后有暗影怪（爬行恐惧）攻击，生吃怪物肉掉了 40–120 血；fresh-dev 仍第 8 天饿死。模拟速度不受影响（16 倍）。
    - 卡死、黄昏和理智（2026-12-18 至 12-19）：[报告第 9 节](docs/reports/SURVIVAL_TRIALS.md#9-e05-第三轮卡死黄昏和理智--e05-third-pass-stalls-dusk-and-sanity)。修了长路线反复重算同一条走不通的路、脱险回家原地打转、怪物肉不烤就吃、有点饿就不恢复理智、保留的家务挡住其他家务、黄昏饿着不觅食、饥饿 50–70% 时既不存粮也不搜索、存粮只看眼前。决策追踪新增 `forageBlocked`。修了 E11 旅行步骤等口粮时的服务器崩溃（`robot/task_inputs`）。
    - 结果（`20261219-180644-s1swn87d`，改动前为 `20261218-024255-js9vnlb0`）：fresh-dev 10.1 / 10.1 / 8.7 天（原 8.3 / 8.4 / 4.8），wild-dev 20.2 / 13.1 / 20.4 天（原 20.2 / 21.7 / 22.2）。fresh-dev 黄昏空闲从七成多降到四成，每天吃进的饥饿值没变（52–58，需要 75）。野外仍在第 11–15 天理智归零后被暗影怪打死。
    - 结论：卡死类故障已清，瓶颈仍是家附近食物产能和理智净流失（每天约 −20）。下一步按投资清单做陷阱、锅料理和稳定的理智来源，不再调采集。
  - **未完成**：怪物肉做肉丸（现在只会烤）；理智管理（花和花环只能推迟几天，暗影怪仍会打死她）；白天饿着蹲蜘蛛巢；月线旅行步骤在没有基地时就准备下洞；炼金引擎（暖石）和入冬取暖；食物产能投资（见上）；断粮和燃料的预期日期仍超出 ±2 天（取决于她每天的采集，波动大），开局典型值因地图而异；新开局的食物来源；石头稀少时的建家进度；summer 远处夜火的燃料搬运；淋雨降温时准备任务被反复打断。当时的 wild-a、wild-b 无基地方案已停用。无自然进度证据。
- [x] **E06 探索与地图（并入 P16 的陆地和洞穴部分）。** 在现有 `robot/atlas` 的 `RouteMap`、`Query` 上扩大容量（现为 192 个点）和结构，记录已探索的范围。加入前沿探索策略，往还没去过的地方走。用 `wicker_long_route` 为 GOAP 提供路程时间估计。补上洞穴和遗迹里的照明与返程预算。目标不可达时标注原因，保留已交付的进度。
  - **证据（开发交付 + 夹具）**：[设计说明](docs/reports/infra_041.md)。
    - 地图记忆点从 192 扩到 512。另记录 32 格见方的已见网格，随地图一起存档、跨分片。
    - 前沿探索：只去往返时间在可用时间之内的格子。地面世界按白天剩余时间算，洞穴按身上光源算，并留 30 秒余量。
    - 不可达的格子记下原因，按倍增冷却重试，失败 4 次后放弃。
    - GOAP 的代价里加上未见地面的额外路程时间。
    - 任务阶段要找某个东西时会自动请求探索；持有者可关闭（`noExploration`）。
    - 用例：`unit/explored.lua`；`planner_040` 改为验证 512 的容量。
  - **夹具**（`playtest/explore_world.py`，600 秒）：
    - 第 1 次：新见 25 格，最远 92。
    - 修正与回家任务来回切换后，第 2 次：新见 35 格，最远 140，失败 16 格（水面或走不通）。
  - **未实测**：洞穴照明预算；远海搜寻（陆地前沿会把水面格记为失败，找岛还要靠 E07 补）。
- [ ] **E07 远海航行（并入 P16 的海上部分）。** 参考 Auto Walking 模组的海上寻路（创意工坊 2849308125，本机 3.8.2 位于 `~/Library/Application Support/Steam/steamapps/workshop/content/322330/2849308125/`）：
  - **寻路能力切换**：上船后寻路改为只走海面（`components/ngl_pathfollower.lua` 的 `UpdatePathCaps`，即 `allowocean` 加 `ignoreLand`）。
  - **离岸余量**：A* 按船体半径加 2 给岸边留出距离（`components/ngl_astarpathfinder.lua` 的 `SubmitSearch` 和 `utils/astar_util.lua`）。
  - **动态避障**：每到一步，就对后面一小段重新寻路，处理刚进入加载范围的障碍。
  - **划船**：在船外一点执行 `ROW`，冷却 14 帧，按船速修正方向。
  - **掌舵**：用 `steeringwheeluser:SteerInDir` 转向，同样补偿船速（`ngl_movemodes.lua` 的 `ROWBOAT`、`STEERBOAT`）。

  落地方式：在现有的 `wicker_long_route.lua` 上加海面模式，把 `wicker_boat_trip.lua` 的直线划船改成沿海上路径航行。Auto Walking 是客户端模组，走 RPC 和 replica；服务器这边改用原版组件和 `BufferedAction`，参照它的做法重写，不复制源码。它没覆盖的部分另做，每一项先查原版机制再实现：目标不在地图上时的远海搜寻（交给 E06）、修船、返航的补给预算、海上危险的避让。
  - **进度（开发交付 + 夹具，未完成）**：[设计说明](docs/reports/infra_041.md)。
    - `robot/sea_route` 是海面 A*：离岸不足 3 格不走，3 到 10 格加代价；海蚀柱和船所在的格子封闭；不贴陆地切角；按视线平滑路线；分帧执行。
    - `wicker_sea_route` 做实机探测。`wicker_boat_trip` 改为对准航点划船；偏航 12 格或 8 秒没有前进就重新寻路，找不到海路时退回直线。
    - 实现是参照 Auto Walking 的做法独立重写的，没有复制源码。
    - 用例 `unit/sea_route.lua`。
  - **夹具**（`playtest/sail_world.py`）：
    - 起点是离月岛最近的大陆海岸，陆路不通。她放下船，海路找到（127 格，搜索 335 节点），划过去，120 秒登上月岛。
    - 这条航线是开阔海面，只有 2 个航点；绕开障碍还没有实机验证。
  - **未完成**：舵轮转向、修船、返航补给预算、海上危险避让、目标不在地图上时的远海搜寻。

- [x] **E10 外部顾问接口（大模型 agent 接口）。** 给游戏外的大模型、脚本或人留一个慢速、可选的顾问通道：读一份处境简报，提有限的几类建议。建议只进入已有入口（战略议程、探索请求、指南指令、说话），由内核照常排序、执行和核对，不新增优先级档位和执行器。没有顾问、顾问很慢或说错时，行为与现在一致。[设计与用法](docs/design/AGENT_INTERFACE.md)。
  - **交付（2026-12-18，开发 + 单测 + 一次隔离专服往返）**：
    - `robot/brief`（纯函数）把体征、当前任务、指令队列、主线阶段、账本预测、议程、库存、地图记忆和最近事件整理成有界的 JSON，并派生“需要关注”清单（玩家说话、账户 3 天内见底、主线节点没有技能或无法判定、任务在等、指令结束、死亡）。带元表的游戏对象进不了简报。
    - `robot/advice`（纯函数）定义 10 个工具及其 JSON Schema，校验每次调用，存储最多 12 条建议（默认 1 天、最长 3 天自动过期），并把生效的建议叠到议程上。叠加只增不减，不改内核自己的议程。
    - `wicker_agent` 是唯一接触实机的地方。内核议程存在 `h.strategyBase`，`wicker_strategy.Compose` 叠加后写入 `h.strategyAgenda` 和 `strategyTargets`。转达指令要求玩家在场、持有指南并在 120 秒内说过话，再经 `Orders.Issue` 复核；召唤 Boss、下线和区域设置不开放。内核已有探索请求时顾问让路。每次调用写 `ADVICE` 日志和黑匣子记录。
    - 传输用分片存档目录里的三个文件（`wicker_agent_out.json`、`wicker_agent_in.json`、`wicker_agent_tools.json`），控制台另有 `WickerAgentBrief()` 和 `WickerAgentSubmit()`。模组配置项 `agent` 分关（默认）、只读、可建议三档，隔离测试服用 `DST_TEST_AGENT`。建议存储随地图记忆存档。
    - 参考客户端 `tools/wicker_adviser.py`：`brief`、`tools`、`send` 只用标准库，`advise` 调用 Claude 模型。
    - 顺带修正 `robot/atlas`：512 个点原先所有种类共用一个先进先出队列，长途行走会把猪王、洞口和任务点挤掉。现在先淘汰走过的地面和路过的资源，再淘汰危险标记，最后才是有名字的地点。
  - **证据**：`playtest/unit/{brief,advice,agent_bridge,atlas_keep}.lua`、`playtest/test_adviser_mailbox.py`。Lua 单测 182 项全过。`python3 playtest/agent_world.py` 在隔离离线专服上 12 项检查全过：议程从 `targets=monstermeat=6` 变为 `ADVISED … targets=log=25,monstermeat=6`，撤回后复原。`atlas_keep.lua` 在旧实现上失败。
  - **未验证**：`advise` 的模型调用没有实际运行（本机未装 SDK）。聊天监听和持书玩家经顾问下指令只有单测，实机没有客户端发过聊天。“已有探索请求时让路”是冒烟之后加的，只有单测。架构扫描仍报 5 条，全部在战斗文件里（三组循环导入、`wicker_combat_toad` 的饥饿阈值、未归类的 `wicker_combat_wag_supply`），本项没有新增。
  - **后续**：主线里仍是 `unassigned` 的节点需要一组数据驱动的通用交互原语（已由 E11 起步，接通 6 类、21 个节点），之后才能让顾问为节点提议步骤。顾问提的材料目标在目标层的来源仍记为 `local`。洞穴分片没有议程，建议在洞里不起作用。

- [x] **E11 主线节点的通用交互原语。** 任务层里仍是 `unassigned` 的节点用数据声明“怎么做”：一份纯数据的步骤表，由通用技能逐步变成原版 `BufferedAction` 并用原版状态核对。[分类、格式、证据和缺口](docs/reports/mission_steps_041.md)。
  - **交付（2026-12-18，开发 + 单测 + 隔离专服执行一个节点）**：
    - 200 个节点按所需的原版交互分了 15 类。已接通的三类原语 `find`（找到并走近）、`use`（GIVE、REPAIR）、`interact`（ACTIVATE、PICK、PICKUP）对应 80 个节点的主类别，其中 44 个没有别的前置能力。
    - `robot/steps`（纯函数）定义步骤格式和校验。每步的完成判据用 E08 的规则写法，只读原版状态；不存游标，每次从判据重算当前步，读档后从世界现状接着做；失败记原因并退避（10 秒起翻倍，封顶 480 秒）。
    - `wicker_mission_steps` 是通用技能 `mission_step`，在 `robot/tasks` 和 `wicker_worker_dispatch` 双登记，优先级沿用任务层的 2.5 档，危险、玩家指令和移动指令期间让路。目标位置来自视野内的实体和地图记忆；没有线索时向 `wicker_explore` 请求探索。
    - `robot/mission` 新增 `Focus`、`Carry`：带材料的组节点下钻到组内第一个未完成的任务，原先这类子任务轮不到执行。`wicker_mission_facts` 新增离家环视（半径 30）和目标位置记忆。
    - 8 个节点填了步骤并改用 `mission_step`：月线 C003、C009、C010、C017、C018，暗影线同名的 S003、S052、S053。其余 189 个仍是 `unassigned`。
  - **证据**：`playtest/unit/mission_steps.lua`，Lua 单测 183 项全过。`python3 playtest/steps_world.py` 在隔离离线专服上 10 项检查全过：她走到记忆中的月亮石旁，用原版 REPAIR 把工作量从 4 修到 6，消耗 1 块月岩，节点判据成立，阶段从 `celestial_C010` 推进到 `celestial_C011`。第一次专服运行暴露并修掉一个缺陷（走路被提前判失效，导致在探索和任务之间来回）。架构扫描仍是战斗文件里的 5 条旧报错，没有新增。
  - **未验证**：只有 C010 在专服上执行并确认。C017、C018 和暗影线三个节点只有单测。GIVE、ACTIVATE、PICK、PICKUP、从容器取物、退避只在单测里用桩验证。专服里的月亮石和月岩是夹具放的。没有做真实读档续做，没有洞穴世界，没有长局。
  - **后续（第一批当时）**：月线在 C003 之后会停在 C004（洞穴里，地面读不到判据），需要 `travel` 原语才能自主越过。还缺 `craft`、`deploy` / `build` / `construct`、`work`、`inventory`、`cast`、`wait`、重物搬运和各个专属机关；战斗节点交给 Codex 的战斗入口。已接通类别里还有 36 个节点待逐个核对原版数据后填写。
  - **第二批交付（2026-12-18，开发 + 单测 + 隔离专服）**：
    - `travel`：步骤写成“去某个分片，直到判据成立”。没有另写下洞逻辑，也没有改 `wicker_shard_travel`：技能挂出一条不存档的旅行请求，现有的采荧光果行程把它接成一趟带节点标记的普通往返（有请求时不要求缺荧光果和冰箱空位，其余安全条件照旧）；洞里所见由任务层事实记录并随地图带回；行程在家里结束时按事实重判，不成立就按 240 秒起、封顶 1920 秒退避。`Mission.Carry` 把“判据读不到但当前步骤是旅行”的阶段改成可执行。
    - `craft`：能否制作和怎么做都交给 `wicker_knowledge`（原版制作、家里取料、制作许可），原材料缺口经 `robot/craft_goal` 并入任务层目标；新增的只是“科技站不在家的范围内时先找到它、走到身旁”。
    - `work`：MINE、HAMMER、CHOP、DIG 走 `house:work`。
    - 步骤节点从 8 个增到 21 个：C004 / S004（旅行）、C007 / S050 和 C008 / S051（两把魔杖）、C025（开采三块吸引人的结构）、S015、S095–S097（大理石雕像和部件）、S034、S035（远古大门）。第一批列出的 36 个待核对节点逐个对了原版：填了 6 个，其余 30 个各有不能填的原因，列在[报告第 5 节](docs/reports/mission_steps_041.md#gaps)。
  - **第二批证据**：新增 `playtest/unit/mission_steps_more.lua`，Lua 单测 186 项全过；架构扫描仍是战斗文件里的 5 条旧报错。`python3 playtest/mission_trip_world.py --again` 在隔离离线的双分片专服上 11 项检查全过：看到洞口后 C004 靠旅行步骤变成可执行，她用原版 MINE 打开洞口、原版 MIGRATE 下洞，带着洞里的事实活着回家，步骤按事实判为未完成并退避 240 秒，到时重新请求。`python3 playtest/steps_world.py --case craft` 用一条测试步骤在专服上 10 项检查全过：缺料时不动并挂出原材料目标，找到 60 格外的科学机器，走到身旁，原版制作做出成品，步骤判据成立。
  - **第二批未验证**：C004 “判据成立”的结局没有在专服上出现，只有单测：两个测试世界里离荧光果平原最近的洞口也有 277 格和 290 格，行程只搜楼梯周围 100 格左右，所以多数世界里这趟行程到不了平原。第二次双分片运行没有跑完：她在洞里返程时卡在“生存模块收矿工帽（`wicker_survival` 的 `gearToPack`，`STOW_UNUSED_GEAR`）、行程又戴上”的每秒交替里，15 分钟一千多次，不涉及主线步骤的代码，普通采荧光果行程也会遇到，本项没有修，交给生存和行程负责方。第二批的 13 个节点里只有 C004 实机执行过；洞穴深处的 6 个节点有数据但洞里不执行步骤。`craft` 的实机验证用的是测试步骤，不是发布数据。`work` 只有单测。行程在洞里被打断后的表现没有验证。
  - **后续**：月线自主推进现在停在 C005（远古遗迹）。下一块不是原语，而是**让通用大脑在洞里运行**（洞里没有“家”，观察、决策都不出选项），之后洞里的制作、使用物品、交互步骤才会被执行。还没做的原语：`deploy` / `build` / `construct`、`inventory`、`cast`、`wait`、重物搬运、NPC 旁制作和各个专属机关；步骤格式还缺“前提条件”（C012 取回唤月者魔杖因此没填）。战斗节点交给 Codex 的战斗入口。

### 月线接通 / Celestial line

- [x] **E08 月线任务节点。** 用 E02 的格式，从 `robot/guide_index.lua` 里月线的 107 项（含子项）生成节点，逐项补上完成判据、负责的技能和缺口。无法从原版状态判定的节点标为“待核实”，不能用“动作已提交”代替判据。材料账本只覆盖本线，跨线部分随 P29 暂缓。
  - **证据（开发交付，单测）**：[设计说明](docs/reports/infra_041.md)。
    - `tools/index_criteria.py` 只从手册数据提取判据引用，生成 `robot/mission_criteria`：两条线共 200 条，月线 107 条全部覆盖。
    - `robot/mission` 新增 any/all 求值。读不到的部分返回“未知”，不猜测。
    - 寄居蟹奶奶的任务按原版 `friendlevels` 判定（C034–C047），蓝图按是否学会配方判定（C050、C053、C106）。
    - 结果：95 个节点能从原版状态判定。12 个是手册自己的观察项或拆解项，标为待核实，会阻塞本线：C013、C019、C105、C028、C029、C052、C074、C080、C081、C087、C089、C094。它们后面的节点一旦达成，就算已越过。
    - `wicker_mission_facts` 记录见过的东西、去过的地形节点、死亡和制造事件、最低理智、实体状态和寄居蟹奶奶的友好度，存在地图里跨分片。任务层每 3 秒判定一次。
    - 用例 `unit/mission_layer.lua`。
  - **未实测**：自然存档里的阶段推进。负责的技能多数仍为 `unassigned`。
- [x] **E09 自然存档接力。** 每一段在自然进度里达成后，保存世界快照，登记版本、天数、判据和日志位置，作为下一段的起点。后面的阶段逐步用接力存档替换夹具。
  - **证据（开发交付，单测）**：
    - 推进到下一节点时，模组打印 `RELAY <线> <节点> day= version=`。
    - `playtest/relay.py` 把运行目录一致地复制到 `evidence/relay/<id>/`，复制结果可以直接给 `launch.py --from-save` 使用。登记表 `docs/reports/relay_registry.json` 记录版本、线、节点、天数、判据、日志副本、会话和存档代数。`capture()` 在运行中存档并登记。
    - `playtest/test_relay.py` 共 4 项：快照有效且可再克隆、与之后的存档相互独立、损坏的存档被拒绝、覆盖判据。
  - **未实测**：还没有自然进度产出的接力存档。

## 后续 0.4.x　总体规划与共用能力 / Mission planning

> 0.4.1 起本节和第五至第八阶段按[终局路线](#endgame)的顺序表推进。G01 已收窄为 E02，P16 已拆进 E06 和 E07，P17–P19 暂缓。原文保留以便追溯。

- [ ] **G01 启动总体规划。**（已收窄为 E02）M03 通过且用户恢复开发后确定当版范围，建立 A、B、C 三个根目标的调度、依赖和资源预算，再按后续条目接入各线。P29 负责跨线整合。保留原编号以便追溯。

- [ ] **P16 接入长途探索与运输。**（已拆进 E06、E07） 支持地图未知区域、海上交通、洞穴往返、跨分片任务交接、分批运输、照明、补给与返程预算。航路或目标不可达时标注原因，保留当前已交付进度。
- [ ] **P17 建立恒温评价器。**（暂缓） 从当前版本读取冰眼结晶器的激活与范围、龙鳞火炉和湿度对体温的影响。按可行走网格计算连通安全面积，分别记录环境温度、预测体温和实测体温。暂以 5–60°C 为体温设计区间，作为可调实验参数。未经验证的区域不得算作实测合格。
- [ ] **P18 生成候选布局。**（暂缓） 尊重持书人锚点、已有建筑和保护区。先满足厨房、仓储、工坊及通路，再比较安全面积增量、稀缺材料和运输成本。12×12 地皮只作首轮候选，允许非正方形和多模块扩张。输出坐标、材料清单、不可放置原因和替代方案。
- [ ] **P19 接入建设与维护。**（暂缓） 建临时基地，预留扩展空间，按蓝图和实际配方筹集资源。缺月亮科技时向 P21–P22 请求前置并继续可行工作。原版放置、激活、测温、修补、扩建均需回执。眼球取走、工位变更或热源失效时先修复，不拆玩家建筑。

## 第五阶段　天体后裔 / Celestial Scion

- [ ] **P20 月岛与风暴。** 取得天体祭坛、圣殿、贡品各自所需部件，选择有效裂缝并逐一核验。追踪月亮风暴、瓦格斯塔夫、实验蓝图、月熠、注能碎片、约束静电和天体宝球，按实际施工缺口交付。
- [ ] **P21 天体英雄与裂隙。** 完成实验及天体英雄各阶段，交付启迪碎片，确认月亮裂隙已启用。区分启用与当前活动裂隙。解锁辉煌铁匠铺后唤醒基地建设，已有进度可跳过。
- [ ] **P22 变异与隐士岛。** 分别核验晶体独眼巨鹿、装甲熊獾、附身座狼的结算，顺序不限。完成瓦格斯塔夫交接，探索猴岛，处理地图卷轴和隐士搬迁。按标记地块计算剩余扩建量，首轮共 76 格，每批 4 个，扣除已铺与可用库存。
- [ ] **P23 天体仇灵。** 制作、捕获并核实六个有效捕获机的交付，跟踪额外空机、倒地捕获窗口、三级捕获机和交接结果。区分首次与重复流程，捕获失败从当前阶段恢复。
- [ ] **P24 月线终战与收尾。** 依据持书人任务范围、场地和团队状态检查最终触发条件。衔接杠杆选择器、战争瓦器人、天体后裔各阶段的实时控制。处理阵亡、重置与撤销。以最终事件和持久标记确认，收取奖励、更新解锁并返家。

## 第六阶段　暗影憎恶 / Umbral Abomination

- [ ] **P25 中庭与暗影裂隙。** 取得远古钥匙、暗影心房、化石碎片和绝望石，核验中庭位置、骨架完整度与大门状态。完成远古织影者，向召唤之手交付 5 块绝望石并核验裂隙。
- [ ] **P26 圣殿钥石。** 从海上入口、通道与供电推进至路标、脉冲、基座、插槽和圣匣。区分远古钥匙与圣殿钥石，核验交付、仪式法阵和附身暗影心房。
- [ ] **P27 三种祭品。** 管理可复用织影者及有效替代途径。按位置和现有库存安排枯萎喉头、内脏、钳爪各一件。核实途中遗失、队友取得和已供奉物品，重新确认大门激活，重复祭品不抵缺项。
- [ ] **P28 暗影终战与收尾。** 在最后一件供奉前复核团队准备和任务范围。确认法阵吸附与转场，连续处理藏影女王、暗影憎恶和眼球终结阶段。当前版本要求 12 次有效踩踏，以原版终结事件为准。确认出口、离场、战利品、圣殿重置和地图失效。

## 第七阶段　长期运行 / Lifelong autonomy

- [ ] **P29 跨目标协调。**（跨线部分暂缓，单线账本见 E08） 统一材料账本、运输和探索计划。处理共享科技、稀缺材料、季节窗口和多人贡献。对影响全服的搬迁、最终提交与封闭事件明确触发范围，记录为何继续或等待。
- [ ] **P30 通关后运行。**（暂缓） 归档胜利目标，释放资源预留，更新奖励、地图和解锁状态。继续未完成的主线及恒温基地优化。无可行工作时按事件唤醒，不循环挑战或为刷库存自行制造任务。
- [ ] **P31 扩展已有在线学习。**（暂缓） 将 0.4.0 已验收的预测与回执更新扩展到跨分片运输、基地温度和主线阶段，记录预测误差及长期决策成本。学习只能调整成本与风险估计，不得创建独立目标或改变指令权限。
- [ ] **P32 完成接入审查。** 对照 P01 和三份指南，逐条核对正式入口、原版结果、拒绝、等待、抢占、恢复及追踪。补齐离线用例和记录模板。任何必需行为仍是占位或仅能在测试夹具内运行时，先回对应项补齐。逐项审阅附魔书映射，检查所有旧功能、资源引用和订单恢复路径都有实现。

## 第八阶段　集中验证 / Offline verification

按 [测试手册](playtest/README.md) 本地离线执行。测试夹具可用于复现局部状态，单独记录夹具、自然进度与端到端结果。保留同一局，不为每项反复重启。每次记录版本、存档、输入、预期、实际、日志位置和失败复现方法。

- [ ] **V01 知识和规划单测。** 验证资源守恒、状态副本隔离、结果不确定性、重复状态、预算耗尽、知识失效。覆盖木头与水饺变体、隐士岛已铺 28 且库存 8 时还需制作 10 批、三个重复祭品无法过关。
- [ ] **V02 三条主线插单回归。**（0.4.1 起只查两条 Boss 线） 复用 M02 基线，在扩建、月线、暗影线中分别插单，覆盖玩家代交、危险中断、取消和跨分片恢复。验证主线材料已足时停止补给，不因无关库存偏低中断主线。
- [ ] **V03 基地实测。**（暂缓） 同一局追踪关键工位和边界点在冬夏、干湿下的体温曲线、最低最高值、连通面积、预测误差、扩建成本。确认至少一次有效扩建和一次失效修复。未经历的工况标明待测。
- [ ] **V04 月线验收。** 从未完成状态连续推进至天体后裔最终胜利并返家。另查部分进度、玩家代交、捕获窗口错过和已通关跳过。留存最终事件及参与证据。
- [ ] **V05 暗影验收。** 从未完成状态推进至暗影憎恶最终胜利并离场。另查钥匙弹出、祭品缺失、阶段切换、终结未完成与重置。留存跨分片进度及参与证据。
- [ ] **V06 长期运行与交付。**（0.4.1 起不查扩建） 在两条主线完成后验证维护、扩建、响应指令、安全待命及不重复触发。与基线对比任务成功率、人工干预、重复动作、帧耗时和内存。逐行关闭 P01，生成验收报告与已知限制，更新文档并按[打包说明](release/README.md)校验本地包，不自动发布。

## 交接与变更记录 / Handoff log

每次开发结束追加一行，2026-12-21 起以作者开头（见[分工与认领](#分工与认领--ownership-and-claiming)）。证据写实际文件、函数、提交或运行目录。未完成项保持空框，并写具体续做位置。

| 日期 | 编号与状态 | 交付或证据 | 未验证项、阻塞与下一步 |
| --- | --- | --- | --- |
| 2026-12-16 | 制定计划 | 本单、项目指引和文档索引 | 尚未开发或实测新增功能。下一项 P01，先对照手册建立需求表。 |
| 2026-12-16 | 0.4.0 开发中 | 明确 0.4.x 递增规则和集中测试条件，同步 AGENTS.md | 任务范围与进度未变，下一项 P01。 |
| 2026-12-16 | 补充 0.3.28 基线 | 记录可复用模块和素材、附魔书优先与功能一致性要求，落实到 P01、P10、P13、P32、V02 | 仅更新计划。下一项 P01，逐项登记旧功能。 |
| 2026-12-16 | 调整 0.4.0 范围 | 当前按 P01–P15、M01–M03 迁移和验收。三条长期目标及其总体规划移至后续 0.4.x，家务只作为技能。 | 取代此前全部 38 项同版交付的安排。下一项 P01。 |
| 2026-12-16 | 用户新增上线目标 | 0.4.0 按原范围完成 P01–P15 和 M01–M03，验收后另执行原条目发布和回下载核验 | 本次明确要求上线，替代 M03 的默认仅本地交付。未要求更新独立游戏服务器。不启动 G01。 |
| 2026-12-16 | P01 开发交付 | docs/reports/requirements_matrix.md，手册九章与 Q001–Q125，按实际菜单及配置列出差异 | 尚未实测。下一项 P02。 |
| 2026-12-16 | P02 开发交付 | docs/reports/planning_boundary.md，记录唯一执行入口、时钟、抢占、预算与回退约束 | 尚未实测。下一项 P03。 |
| 2026-12-16 | P03 开发交付 | robot/rule.lua Rule.New/Validate/Examples，位置数量、消耗、设施、可信度与回执。温度和祭品仅为示例，不开放主线动作 | 尚未实测。下一项 P04。 |
| 2026-12-16 | P04 开发交付 | tools/index_handbook.py、robot/guide_index.lua、robot/knowledge.lua、docs/reports/guide_index.md。813 项任务及 1183 条百科，引用缺失和重复均为零 | 尚未实测。下一项 P05。 |
| 2026-12-16 | P05 开发交付 | robot/causes.lua、wicker_yields、wicker_trade、recipe_oracle.Invalidate、docs/reports/knowledge_coverage.md。比对五份本机脚本 | 尚未实测。下一项 P06。 |
| 2026-12-16 | P06 开发交付 | robot/world.lua World.Capture/Add/Count 接入 Observation.Build，按实体去重，保留与在途单列，局部视野外未知 | 尚未实测。下一项 P07。 |
| 2026-12-16 | P07 开发交付 | robot/transition.lua FromWorld/Meets/Apply，独立数量映射与时间、槽位、设施占用、过期和条件产出。P12 消费接口 | 尚未实测。下一项 P08。 |
| 2026-12-16 | P08 开发交付 | robot/atlas.lua，单片192点、分批观测与置信衰减，survivor 存读、shard_travel 迁移信封和会话失效。M02/M03 需跨片及重启 | 尚未实测。下一项 P09。 |
| 2026-12-16 | P09 开发交付 | robot/estimates.lua Key/Predict/Cost/Record，沿用 experience 的384条滚动模型、learning 的256格衰减风险与学习开关。P12 读取、P13 回写 | 尚未实测。下一项 P10。 |
| 2026-12-16 | P10 开发交付 | robot/goals.lua、brain.Step、Decision.Rank、Machine.Begin、Survivor.Record。快速路径检查订单号，排序前检查来源，记录退出条件和已确认进度 | 尚未实测。下一项 P11。 |
| 2026-12-16 | P11 开发交付 | robot/htn.lua New/Add/Acquire/Exchange/Cook/Deliver/Expand，保留订单、预留、备选方法与共享数量前提 | 尚未实测。下一项 P12。 |
| 2026-12-16 | P12 开发交付 | robot/goap.lua New/Resume/Plan，反向相关集、稳定最小堆、时间成本支配、32扩展/192检查每片及2048状态上限，五类结果 | 尚未实测。下一项 P13。 |
| 2026-12-16 | P13 开发交付 | robot/executive.Solve/Resources/Result、resources.resourceOptions、Planning.Rank、Brain.Step、Actuator.UpdateStep 和 Recorder.Note。原版执行、撤单安全点、目标重查、时间与失败回写 | 尚未实测。下一项 P14。 |
| 2026-12-16 | P14 开发交付 | robot/supply.Wood、nutrition.Plan、wicker_cooking.SelfMeal、wicker_trade.Work。由实际工具及材料、原版四料竞争、预留及已确认锅据重算，复用原版取用/制作/交易/入库工人 | 尚未实测。下一项 P15。 |
| 2026-12-16 | P15 开发交付 | 矩阵 Q001–125 连续。54 项调度、18 种订单、7 个工人模块经 Schedule.Next 或紧急/直接短路径到原版执行和回执。工人阻塞后重新准入。luac 5.1 扫描 236 个文件、53161 行、1014 条依赖，无环。素材无改动。 | 尚未实测。下一项 M01。 |
| 2026-12-16 | M01 集中验收 | planner_040.lua 验证木材工具链、改道、玩家代补、预算续搜、预留、地图、学习改道和关闭。隔离服 E6CE0E6D8C87CFBA 原版注册表 planner_meal.lua 四组通过。拾木头 10、回程回执 2 次、取菜失败后实际 COOK/EAT ratatouille，35 个动作统计键。储物仍按 M02 复查。 | 下一项 M02。 |
| 2026-12-16 | 返回 P10 | field_continuity 第132行，同一块家园内明确成熟的草没有 garden 标记时误被拦截。 | 暂停验收，先修复再复验。 |
| 2026-12-16 | 修复 P10 | 成熟采收缺少预计算分类时，按有效实体、园艺种类和实际家庭范围确认，野外采集仍需材料来源。 | 返回 M02。 |
| 2026-12-16 | 返回 P10 | 逐项核实时发现海钓只认大鱼肉库存，未识别小鱼、厨用需求和收线；家中制冰器与肥料的现场需求被普通库存条件遮挡。保留已有测试数据，修复后复核准入与接管。 | 暂停验收，先修复再复验。 |
| 2026-12-16 | 修复 P10 | 海钓保留鱼种的实际产物，按请求、预留和厨用缺口准入，允许在途收线与收鱼。制冰按实际装置或待冷藏冰，粪肥按养分缺量。未出发的猪王调查仍要确切需求。 | 返回 M02。 |
| 2026-12-16 | 返回 P15 | 连续运行第3夜，火把制作等待审批挡住寻找现有光源的后续动作。死亡后原版鬼魂到家等复活，测试脚本错误地对鬼魂检查活人无敌标记。需改黑暗避险、补回归并复验。 | 暂停验收，先修复再复验。 |
| 2026-12-16 | 修复 P15 | 避险工人保留原有唤醒信号，准备工作短等后复查；入夜前备燃料、靠近火坑，保留玩家预留，临夜可消耗未预留枝草。制作依旧须同意。持续运行独立检查死亡和活人无敌。Lua 语法与 236 文件依赖图通过。 | 返回 M02。 |
| 2026-12-16 | 用户调整测试视角 | 移除观察者和指南夹具强制的 44 / 57 远景，保持玩家原版缩放，复核实际客户端画面、选区和撤回。 | M02 客户端复验，线上模组不改镜头。 |
| 2026-12-16 | M02 集中验收 | requirements_matrix.md 共 47 条手册基线和 125 条指南，12 件原素材 SHA-256 全同。134 份 Lua 检查（含 42 个架构断言）和 33 个 Python 测试通过。原生客户端下单 7 项、战斗、反馈、选区、双分片 42/40/2；同局读书中插入 #1 开采、追击脱险后续单，撤回 #2 后观察 15 秒。修复后 11 份针对性检查通过。复验镜头 30，坐标 (242,38)，半径 16。 | 下一项 M03。 |
| 2026-12-16 | M03 集中验收 | 同一旧世界 F5097579ADBA4B5E 升级、读档、关闭及重新启用学习均通过。从第 1 天快照 6 复验至第 4 天。23 次采样均 125 HP，地图/模型/路线最多 146/91/6。决策 1515 次平均 4.449 ms，专服 RSS 峰值 1449.23 MiB。无来源工作被拒，迁移报告和逐项验证已归档。250 个运行文件、509 个源码文件，发行包核对通过。 | 本版停止开发，按用户要求另行上线。G01 属下一版本。 |
| 2026-12-16 | 发布后复核 bee827f | 本机工坊安装的 236 个 Lua 文件与发布提交相符。以下结论取代前次完整迁移验收，保留原功能测试、旧档兼容和发行核验记录。空框包含已实现但尚需接入或补证的部分。 | 从 P04 继续。按原顺序补齐，再集中复验 M01–M03。本次仅查源码和已有记录。 |
| 2026-12-16 | P04–P08 接入待核 | 手册索引、快照、地图存取与跨分片传递均存在。正式决策中未找到 knowledge.Guide、world.Count、atlas.Query 的调用，recipe_oracle.Invalidate 也无更新触发点。supply.lua 第 125–126 行移除体征和昼夜窗口，nutrition.lua 第 78 行只传保鲜时间。 | 追踪知识、未知与过期状态、时限和地点置信度怎样改变实际方案。保留已验证的存档行为，区分地图记录与使用。 |
| 2026-12-16 | P09–P11、P13 待修 | schedule.lua 第 56–60 行用首个候选的来源建树。evidence/0.4.0/m01.log 第 840–842 行将喂牛目标与读书路径并列。第 2357–2364 行显示无解后改烤和进食。全日志 18 条 meal 结果中 15 条此前搜索无解且首步为空，estimates.lua 第 26 行跳过无键样本。 | 分开记录候选、实际选中目标、后备动作和回执。按真实动作与目标归因，检验重新决策能否读取对应样本。P12 搜索器保留已有局部验证，复验接入。 |
| 2026-12-16 | P14–P15 迁移不完整 | schedule.lua 第 22–44 行仅将候选表示为接近和执行。玩家点餐由 command_cook 第 89–174 行分锅收菜，农务由 farm.Observe/Work 选步骤，洞穴往返由 bulb_expedition 分阶段。补木和自餐有专门搜索，缺冰换蛋四例为预测。 | 对复杂技能逐项区分规划、原版执行与回执。保留直接控制及紧急反射的短路径，补木、换蛋回血需核对端到端改道。 |
| 2026-12-16 | M01–M03 恢复待验 | 旧版回归和 125 项指南对照不能独立证明新架构覆盖。保留测试通过的具体结论，不认定全部迁移。 | 功能齐备后按受影响路径复验。补齐每个复杂任务的目标、备选步骤、实际执行、失败改道和中断恢复证据。 |
| 2026-12-16 | P04 接入复核 | tools/index_handbook.py 重新提取三份手册的 1996 个唯一 ID、交叉引用和备选材料，未解析 0。trade.offer 只在可接受、许可、预留和新鲜度筛选后读取换蛋顺序。supply 通过 knowledge.WoodTool 读取当前配方、工具和工作量。nutrition 查询实际竞争，多个可接受产物不再承诺第一种。静态依赖扫描见 evidence/0.4.0-rework/p04.json。 | 源码与静态检查，待集中验收。下一项 P05。 |
| 2026-12-16 | P05 接入复核 | causes.Apply 处理旧声明与当前树桩、烧焦、作物状态覆盖。recipe_oracle 在 Known 和 Outcomes 首次使用时检测原料标签及单锅竞争变化并局部失效。范围与限制见 knowledge_coverage.md，新增 sources_040.lua 待验用例。 | 源码与静态检查，待集中验收。下一项 P06。 |
| 2026-12-16 | P06 接入复核 | world.Capture 按 GUID 去重，锁定、只读、他人占用、光标、锅中物与装备分区。Count 和 Spendable 区分不完整、过期和确实没有。transition.FromWorld 与 nutrition 取可消费余量，并与可用食材逐项相交。新增过期和跨库预留用例。 | 源码与静态检查，待集中验收。下一项 P07。 |
| 2026-12-16 | P07 接入复核 | transition.Project 将真实体征、饥饿消耗、昼夜与照明传入补木、自餐。Stacks 区分物理占位和可用数量。supply 预测实际逐树工作次数，htn.Cook 分开下锅、等待与收获。goap 跨帧复用后按当前精确状态重放，时限变化会撤销不可行解。新增用例未运行。 | 源码与静态检查，待集中验收。下一项 P08。 |
| 2026-12-16 | P08 接入复核 | atlas.RouteMap 调用 Query，限定存档和分片。地形和危险按距离、时效计入路线成本，proposal、trade_routes 和 bulb_expedition 读取。入口按置信度和路程排序，抵达未见即删除线索，进入仍须重新核实原版实体。跨分片传输沿用现有检查点。 | 源码与静态检查，待集中验收。下一项 P09。 |
| 2026-12-16 | P09 接入复核 | proposal.Submitted 在装备调整及改道后绑定真实动作、目标、估计键与令牌。无解的自餐不绑定回执，实际后备动作单独计量。同步容器操作用原版回调或背包变化核实。关闭学习停止写入 primitive 统计。已准备错配、关停与中断用例。 | 源码与静态检查，待集中验收。下一项 P10。 |
| 2026-12-16 | P10 接入复核 | 快路径和完整排序共用 Tasks.Authority。订单、撤销、移动与跟随对象变化清除旧搜索。局部工作要求对应观测。删除 schedule 虚构的接近和执行步骤，保留统一准入。候选绑定独立来源，任务事件记录来源与确认进度。保留旧版受阻期间准入的短时工作。 | 源码与静态检查，待集中验收。下一项 P11。 |
| 2026-12-16 | P11 接入复核 | HTN.Tool 共用工具取得、科技站、制作、装备和耐久条件。Acquire 按差额取料，换蛋可重复取料。Cook、Deliver 分开投料、等待、收获与返家交付。robot/kitchen 以真实箱子、可用批量和锅回执分解，wicker_cooking 与 command_cook 按选中步骤执行。未知事实请求重观测并限频。P13–P15 仍需核对完整执行链与其他复杂技能。 | 源码与静态检查，待集中验收。下一项 P13。 |
| 2026-12-16 | P13 接入复核 | worksite.Area 对整组选区目标计算取工具、制作、装备与原版工作；按最终目标绑定，保留已开始的一击和收拾掉落。失败撤销旧搜索并刷新观察；目标被接管与动作失败分开统计。GOAP 按已知可行解上界剪枝，受限结果显式标记。Q039–Q041、Q047 更新新入口，旧证据仅供对照。 | 源码与静态检查，待集中验收。下一项 P14。 |
| 2026-12-16 | P14 接入复核 | 补木区分在包和送达，按实际空位、储物目的地与工具工作量规划。worksite.Timber 在真实掉落后重选。nutrition 同时枚举可交易的不同肉类、已有蛋与真实配方，物资变动撤销喂鸟。exchange.Payout 核对地面净增，再取回。Servings 选择收获、取餐和进食，健康回执检查实际增量。已准备交付、混合肉与耐久不足用例。四种水饺场景仍需真实端到端 M01。 | 源码与静态检查，待集中验收。下一项 P15。 |
| 2026-12-16 | P15 部分接入 | field.Select / Plant / Refill 接收多块田、取水岸线及种植位。reading.Select / Return 按实体、耐久、施法点和归还位置选书。expedition.Lamps / Leg 比较灯具、洞穴采集与勘察路线，库存和分片回执仍按实物重算。巨型作物、配方依赖、交易等仍在迁移。 | 静态扫描 p15-expedition.json。尚未测试。继续 P15。 |
| 2026-12-16 | 用户调整安全优先级 | 优先完成架构，降低非紧急威胁的抢占。encounter 按实际攻击距离、目标、受击和攻击前摇分类，远处普通追兵、非接触池塘动物和顺路变异鸟改计路线代价。保留交战中、讨伐、重伤及实际紧急状态。 | 仅准备 robot_kernel 用例。继续 P15。 |
| 2026-12-16 | 工坊回退，暂停发布 0.4.x | [原条目更新记录](https://steamcommunity.com/sharedfiles/filedetails/changelog/3850506692#1797420477) 已恢复公开版 0.3.28（`2cea625`）。Steam 回下载 234 个文件，SHA-256 全部匹配。核验记录在本机 `~/Library/Application Support/WickerbottomRelease/rollback-0.3.28-verification.json`。 | 取代此前的上线授权。用户明确恢复前，0.4.x 仅在本地打包。继续 P15。 |
| 2026-12-16 | P15 制作与交易 | fabrication.Choose 读取实际配方、替代中间件、原料和科技站，Knowledge.Craft / Place 重新校验选中的第一步，审批沿用。exchange.Survey 比较肉、蛋、鸟笼、猪王路线和探路前沿，Payout 只收取实测增量。provisions.Pack 读取各堆返程食用价值。 | 静态扫描 p15-fabrication、p15-trade。继续 P15。 |
| 2026-12-16 | P15 畜牧与生产 | husbandry.Survey / Feed 选择在训牛、工具、圈门与饲料锅。manure.Pack / Payment / Pasture 接入出行货物、投喂、记忆地与实收，已付出的物资跟随原任务。production.Select 分解工具、晾晒、蜂箱、鱼竿及钓点等准备。 | 见 p15-husbandry、p15-manure、p15-production。待集中验收。 |
| 2026-12-16 | P15 仓储、装备与耕种 | haul.Store / Preserve 选择入库与盐盒、冷藏转运，龙果派调用 kitchen.Start。equipment.Choose 处理衣物、手杖与缝补。field.Till 选择空位，field.Select 分解巨型作物放下、工具、开果与实物收集。 | 250 个 Lua、54 项调度的静态扫描 p15-giants.json。继续 P15 补备战、理智、野外取食和生存准备，随后逐条复核。 |
| 2026-12-16 | P15 complete | requirements_matrix.md 已逐行复核 47 条旧需求及 Q001–125。新增 recovery、preparation、equipment 与各领域方法，战斗承接直接交战，普通附近威胁计路线成本。54 项调度、18 类订单、7 个工人、252 个 Lua 文件共 1143 条依赖无环。详见 evidence/0.4.0-rework/p15.json。仅开发交付，实际行为待 M01–03，工坊仍暂停。 | 下一项 M01。 |
| 2026-12-16 | P15 reopen | M01 domains_040.lua 发现代补后重用观察表虽清除了目标，但留下前一份规划记录。M01 暂停。 | 下一项 P15。 |
| 2026-12-16 | P15 complete | 无合法候选时同步移除现场目标和关联报告。静态检查通过。 | 下一项 M01。 |
| 2026-12-16 | P14 reopen | 首轮隔离服真实单蛋收锅并进食 70→110。第二例原料多，餐单搜索遇帧预算时进入普通等锅，收纳抢先把刚取的肉放回盐盒。暂停 M01，见 m01-budget-before.log。 | 下一项 P14。 |
| 2026-12-16 | P14 complete | GOAP 分帧预算耗尽时返回 continue，保留当前备餐，下一帧先仲裁。等锅仍等原版信号。回执事件增加实际对象。静态扫描 p14-budget-fixed。 | 下一项 M01。 |
| 2026-12-16 | P09 reopen | meals_state 使用独立观测，查询 TheWorld.components 时失败。暂停 M01，修复无世界时的模型回退。 | 下一项 P09。 |
| 2026-12-16 | P09 complete | 无可用经验组件时使用动作原始耗时，仍走相同求解器。 | 下一项 M01。 |
| 2026-12-16 | P14 reopen | 同局第二次受伤后 GIVE 未提交成功，接近改道却留下 offering，worker 将未交付误作拒收，随后消耗了配方原料。见 m01-detour-before.log。 | 下一项 P14。 |
| 2026-12-16 | P14 complete | 原版 GIVE 真正获得执行令牌才挂交易，装备和路点替换不记付款。收蛋后允许按缺口续换，拒收或暂时不可达时短暂保留配方意图，按原料、菜单和指令失效。 | 下一项 M01。 |
| 2026-12-16 | P15 reopen | 同一离线局 MealLive 四例通过，随后夜间 close_pen 没有绑定门的位置，短时反复离开火光触发 survive_dark。暂停验收，补充畜牧收尾路径与夜间路程模型。 | 下一项 P15。 |
| 2026-12-16 | P15 complete | close_pen 重新测量出圈路线，黑暗路径无照明时保留未关门义务，观察到门已关或已移除才清除。静态 p15-close。 | 下一项 M01。 |
| 2026-12-16 | P12 reopen | M01 随机密林现场 158 个采集候选产生 299–301 条规则，移动时持续触发跨帧失效，预算用尽。见 m01-dense-before.log。暂停 M01。 | 下一项 P12。 |
| 2026-12-16 | P12 complete | 同工具、相同开销类型的等产出木材比较实耗、工具次数和含学习及地图风险的成本，仅裁去被支配的地点。保留不同工具、耗时、风险及耐久的取舍。静态 p12-forest。 | 下一项 M01。 |
| 2026-12-16 | P10 reopen | 隔离服白天每采收一次均再次尝试备用火把。原观察把尚无截止时间的备货当作正在暴露。按用户最新要求降低此类抢占。 | 下一项 P10。 |
| 2026-12-16 | P10 complete | 保留紧急需求、季节截止期和出行前置。将六种储备从正在暴露改为普通备货，白天不抢现有订单或手上家务。静态 p10-provision。 | 下一项 M01。 |
| 2026-12-16 | P10 reopen | 首轮搜索已找到拾木，捡到 7 根并存入，喂牛、出圈和关门回执各自可追溯。黄昏已在等待 torch 许可仍反复抢占取燧石和浇水。暂停验收，处理等待期间的任务准入。 | 下一项 P10。 |
| 2026-12-16 | P10 complete | 制作许可等待仅停用尚未授权的备用方案，已批准的斧子仍可用。显式目标缺口与在地照料竞争，保留附魔书优先级。收紧木材测试到实际箱内净增 ≥9。 | 下一项 M01。 |
| 2026-12-16 | P11 reopen | 实际捡 7 根木头、返家、入库、取燧石、制斧、砍 5 下、捡起实际掉落物，再次入箱后共 8 根。铲子待批期间清桩反复取存燧石，暂停 M01。 | 下一项 P11。 |
| 2026-12-16 | P11 complete | 将并发审批状态作为自主制工具的前提。现成工具和已授权工具照常，待批工具不再预取原料。保留清场地标和指令挂起语义。 | 下一项 M01。 |
| 2026-12-16 | P11 reopen | 观察到伐木路径已解决重复预取，农具配方仍在未答复时重复取燧石。将准入统一到通用制作。家园目标含随身物资，验收按箱内 9 加上实际携带目标 5 配置。 | 下一项 P11。 |
| 2026-12-16 | P11 complete | fabrication.Choose 在展开前排除被并发审批阻塞的物料单，允许合法替代路线。全部等待才订阅已有审批。 | 下一项 M01。 |
| 2026-12-16 | M01 complete | Meal040 真实配方，MealLive 四例连续实付 1/2/0/0，三份水饺各回血 40。WoodLive 072500DC714FC64E 完成拾木、制斧、13 次 CHOP 回执、3 次捡木、返家、7+2 入箱，65 个动作样本。planner_040 等覆盖预测隔离、守恒、预算、学习反排序和关闭、指令优先及知识。见 docs/reports/acceptance_040.md。 | 下一项 M02。 |
| 2026-12-16 | P15 reopen | M02 trip_rations.lua 发现自动合堆替换实体后，只匹配旧 GUID，无法从原箱取足同种口粮。其余 M02 暂停。 | 下一项 P15。 |
| 2026-12-16 | P15 complete | 口粮原箱同品种重绑，优先已选择的堆，按当前预留、腐败及实际热量缺口重算。补齐测试替身原版潮湿度、腐败倍率、生命和攻击范围接口。 | 下一项 M02。 |
| 2026-12-16 | P15 reopen | walking_cane 发现玩家新放地面手杖时，先前的取箱动作仍被认为可继续。暂停 M02。 | 下一项 P15。 |
| 2026-12-16 | P15 complete | 提交前比较新增或移动来源，保留规划时选中的合法地面候选；其他玩家放下新手杖立即重新选取。 | 下一项 M02。 |
| 2026-12-16 | P15 reopen | 非世界快照在初次选择只看到单个候选，有地面物和箱内物同时存在时误判新增。 | 下一项 P15。 |
| 2026-12-16 | P15 complete | 让提交复核与提议使用同一观察方式，增加同屏两种来源的断言。 | 下一项 M02。 |
| 2026-12-16 | P11 reopen | M02 架构检查 40/42。取料按箱聚合后距离可抢过同鲜度盐盒，按 GUID 排序也会跳过刚好 60 秒的可用原料。暂停验收。 | 下一项 P11。 |
| 2026-12-16 | P11 complete | 保留每个品种的原始鲜度和箱型排序，用前一批在包数量约束下一批，同箱跨次访问单独计量。允许不同原料在同一箱合取。 | 下一项 M02。 |
| 2026-12-16 | M02 complete | 135 份 Lua 单测、42 项架构断言和 33 项 Python 测试通过。核对 12 件素材与 11 个模块，附魔书 Q001–125 有入口及用例。S/C/R/B 客户端、P 插单和中断、K 八锅、X 双片任务通过。六次讨伐、两次回防，地表订单入库 40 个荧光果。旧档及持续观察行待 M03。 | 下一项 M03。 |
| 2026-12-16 | M03 complete | B55F8266A8030C01 旧档迁移、二次重载和学习开关通过。跨三次天亮，23 次生命采样均为 125，无死亡。620 次候选复核均有来源，变更目标中止两次觅食后恢复农务。3,569 次决策平均 6.128 ms。已核对 47 条手册基线和 125 条指南操作的证据路径，本地 266 项安装包逐字节校验。详见 docs/reports/acceptance_040.md。工坊仍保留 0.3.28。 | 下一项 G01。 |
| 2026-12-16 | 用户扩大复核范围，重开 P15、M01–M03 | 以 2cea625 全部模块、任务、附魔书操作和手册基线复查。选料分锅与种植布局仍由旧策略预选。需查同类路径，按实际决策权、原版回执和中断恢复验收。M01 涉及新规划与回执，M02 涉及全功能，M03 涉及最终版本交付及连续运行。旧证据不代替本轮结果。 | P15 全部开发完成前只做静态检查及用例准备。G01 暂停，工坊 0.3.28 不动。 |
| 2026-12-16 | P15 全量开发与静态复核 | [逐文件和逐项索引](docs/reports/decision_ownership_040.md)覆盖 220 份旧 Lua、12 件素材、47 条手册与 125 个操作。补齐分锅、种植、读书、加工、换肥、航行和维护目标等决策，更新回执复核及变更条件用例。256 份 Lua 静态通过，54 项调度、18 种订单，无环。 | 进入 M01 集中验收。发现缺口立即重开对应项。G01 与工坊暂停。 |
| 2026-12-16 | P15 重开，暂停 M01 | 同局四次水饺通过。补木阶段取燧石后换树丢失连续性，木头缺口可为无关催长提供来源。停服时箱内木头净增 2，未达 9。 | 修正产物与来源的对应关系、备料期间的连续性，再复验补木与相关用例。 |
| 2026-12-16 | P15 修复完成，M01 复验 | 按催长实际产物与库存缺口或当前田地核对，提交前复算，树木切换考虑已投入的准备，缺料优先在资源候选之间生效。静态检查通过。 | 只复验相关来源、补木与生产用例。 |
| 2026-12-16 | P15 沿岸选址重开，M01 暂停 | 复验真实制斧、砍树、拾取和返仓，箱内净增一度 8，备火取走 5。重复绕岸失败，300 秒未达净增 9。 | 补齐去程与回程路径成本、失败避让，检查清桩任务对补木的阻塞。 |
| 2026-12-16 | P15 路线调整完成，M01 定向复验 | 选材时同时估计角色和家园两侧通路，原版绕路失败记录有限个附近地点、过期后释放。待清树桩不屏蔽可用补木方案。饥饿时允许可食用果蔬催长。静态检查通过。 | 复验通路、缺口、选材与补木。 |
| 2026-12-16 | M01 已复验，进入 M02 | 五组规划用例及 Meal040、MealLive 四个场景通过。改动后单独复验补木，实际制斧、砍树、拾取并返仓达到目标。 | M02 逐项回归，G01 与工坊暂停。 |
| 2026-12-16 | P15 备餐等待状态重开，M02 暂停 | meals_state 大库存跨帧搜索时，非调度调用者把 continue 当作已执行。 | 保留新规划，区分调度续搜与调用者的等待状态。 |
| 2026-12-16 | P15 修复完成，M02 续验 | 有完整快照时续搜，其他调用方返回 Checking recipes 等待信号。 | 从失败的用例继续，未受影响的已通过项不重复执行。 |
| 2026-12-16 | P15 遇险中断与喂牛规划重开，M02 暂停 | 插单时第一次喂牛在原地搜索超过 1700 帧。11 格追击未打断订单，靠近后未观察到避险便完成订单，停止测试并保留日志。 | 复核追击者、接触判定和喂牛搜索，再验同局插单。 |
| 2026-12-16 | P15 修复完成，M02 续验 | 投喂一只牛只允许一次取缺额、开一锅、收取并投喂。在煮时按剩余时间等待，已煮好直接收。增加八锅、预留和先后顺序断言，插单场景核验真实近身观察。 | 从失败的用例继续，未受影响的已通过项不重复执行。 |
| 2026-12-16 | P15 喂牛路径复核，M02 暂停 | 新八锅断言第一次规划得到 unavailable。 | 检查转移约束、状态来源和方法展开。 |
| 2026-12-16 | P15 修复完成，M02 续验 | 堆叠容量缺失时按单件计算，两格容不下三根树枝。保留容量不足的拒绝断言，补上实际可堆叠快照再验八锅。 | 从失败的用例继续，未受影响的已通过项不重复执行。 |
| 2026-12-16 | M02 已复验，进入 M03 | 136 份 Lua、42 项架构、33 项 Python、12 件素材和 11 个客户端模块通过。P/K/F、S/C/R/B、X 离线实测通过。125 个操作有分项证据，手册剩 4 项等旧档和连续运行。 | 隔离升级旧档、重载、观察三次天亮，核对矩阵与本地 ZIP。 |
| 2026-12-16 | P15、M01–M03 本轮本地验收通过 | 0.3.28 旧档 6EE9AAFBD10ADF02 保留两单、待机、预留及后续经验。跨三次天亮，23 次采样均为 125。657 次候选核对均有来源。矩阵 47 项和 125 个操作已按对应路径核验。安装包 270 文件，详见[验收报告与限制](docs/reports/ownership_results_040.md)。 | 按用户要求停在 M03。G01 暂停，0.4.0 仅保留本地安装包和源码包，创意工坊继续暂停。 |
| 2026-12-16 | 重开 P11–P13、P15 和 M01–M03 | 独立审查发现 11 类预选、旧策略回退和重新规划缺口。 | 先补全正式路径和其他遗漏，开发完成后集中做同任务变条件验收，G01 和发布暂停。 |
| 2026-12-16 | P11–P13、P15 本轮开发接入 | [11 类决策及其他入口](docs/reports/methods_040.md)。补方法展开、整轮分配、学习成本失效、同实体复查与搜索记录。257 个 Lua 文件、54 项调度、18 种指令静态复核无环，基线清单已更新。 | 实测尚待完成，进入 M01。同任务改变库存、路线、设施、风险或学习成本，复核选择与回执。 |
| 2026-12-16 | P13 P15 重开 | 口粮风险对照中只给出 source，未携带重复的 entity 字段，搜索漏计取货路线。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 以实际取货源提供坐标，统一计入地形、危险和学习成本。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P12 P15 重开 | M01 真实 self_meal 连续 712 帧未到首动作，已停止该次隔离运行，检查搜索及候选生成。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P12 P15 开发完成或复验通过 | 餐食选择按互斥用餐方法展开，厨房完整成本参与外层比较，消除无用的多份食物组合。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P12 P15 重开 | 隔离诊断定位到昼夜时长在 60 秒边界抖动，室内进食的搜索缓存被无关时窗反复清空。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P12 P15 开发完成或复验通过 | 只有受照明或日照约束的搜索采用昼夜窗口，进食预览与执行分开缓存，复用前仍按当前快照逐步回放。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P12 P13 P15 重开 | 第二次受伤后危险值每帧衰减约 0.000026，反复重启搜索。同时复核多锅记录发现方案编号不能直接关联每口锅。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P12 P13 P15 开发完成或复验通过 | 连续衰减的危险成本按 0.01 分桶，新增失败率和耗时仍精确失效。整轮按首锅与用料保留差异，每条分锅边关联真实锅 GUID。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P11 P13 P15 重开 | M01 水饺四例已通过。补木时生存准备中断了农活，入库又把当前批次刚取出的种子放回冰箱，形成循环。补查打开容器时的多堆入库与同船多岸点。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P11 P13 P15 开发完成或复验通过 | 农田与入库共用当季未播种穴位需求。一次开箱的每笔额外入库重看槽位与候选。补齐同船不同登船点及生存准备的局部快照。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P11 P12 P15 重开 | 补木已有制斧、砍树、拾木和恢复播种，但第二天饥饿插入后 2269 帧没有用餐动作。排查可选配方与取料在大库存下的展开。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P11 P12 P15 开发完成或复验通过 | 用互斥完整食谱绑定投料、换蛋、锅和回执。仅在独占路线用其固定后缀成本排序，逐步验证库存、时窗、容量。增加 90 个配方的同任务压力对照。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P12 P15 重开 | 整轮成本相等时，后缀排序先看了编号，可能在有现成食材和近锅时先绕路。暂停，修正同价的首步排序。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P12 P15 开发完成或复验通过 | 整轮同时计入首锅等待和首笔取料的成本，确保优先利用近锅和随身现货。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P11 P12 P15 重开 | 稀缺食材对照发现，先用便宜食材再重复首菜与按菜单顺序完成两菜同价。补充菜单跳过成本。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P11 P12 P15 开发完成或复验通过 | 把每一步跳过的菜单位置计入整轮代价，先保住后续菜品，等价时考虑首锅。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | M01 开发完成或复验通过 | 6 份规划用例、12 组改选及跨帧成本和 90 配方检查通过。同一离线世界 Meal040、MealLive 四例通过，WoodLive 46 次砍伐、9 次拾木，箱内净增 9，累计 169 个原子耗时样本。进入 M02。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P11 P13 P15 重开 | M02 首轮 11 份用例未通过，涉及进食恢复、取肥、取书、石果与气候准备。保留现有断言并查明原因。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P11 P13 P15 开发完成或复验通过 | 修复空锅等待信号、无果实时容量探测、标量位置和已接管的野外任务。只有单一注册产物、随身同条件无过期风险时才按最低价剪枝。补游戏常量、配方名和实体标识。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 重开 | 剩余三处为换肥领回、石果末批及气候模拟数据，继续回查。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 换肥的收回阶段解除过期的等待条件。石果已备齐当前冷藏缺口时计入延后冷藏的代价，气候夹具补齐世界组件表。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 重开 | 补齐冷热源测试实体的冷热查询。现有可用果肉转运时继续开果会占用背包与保鲜时窗，纳入开果代价。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 已加现货优先成本并完善测试实体与断言诊断。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 重开 | 多来源石果提前冷藏及随身防护装备被错误计入行程，继续复核。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 随身装备移除地面位置，仍可补足同批次时计入额外冷藏往返。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 重开 | 同箱同类不同堆的取料守卫误用第一堆。防护装备收到赠品后应重新判断是否继续当前取货。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 取料绑定源箱与堆身份，守卫重新比较赠品、地面和存储装备，考虑开箱耗时。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 重开 | M02 客户端订单 5 完成但触发一次受伤，生命值 125 降至 119，无伤断言失败。停止该场景，核查动作时序与恢复。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 普通工作期间也订阅附近实体首次接触事件，触发正式仲裁。已有应急执行器接管时交还监听，离开范围时注销。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | M02 开发完成或复验通过 | 137 份 Lua、42 项跨模块、33 项 Python，通过 47+125 行证据与基线逐文件核对。P/K/F、X、S/C/R/B 隔离验收通过。首次接触修复后复验 P、B。进入旧档与持续运行 M03。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 M01 M02 重开 | 追查临时营地分支，白天补口粮和夜间取食共用旧的按饱食度取单箱逻辑。停止当前隔离观察，保留该次记录。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 临时营地按箱与食物堆展开取食方案，计入路线、风险、损益、容量和预留，开箱时重验原堆并核对两端数量。增加正常工人入口的同名任务对照。静态检查 257 个 Lua 文件、1204 条依赖，无环。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | M01 M02 开发完成或复验通过 | 新增营地改选及失效回执通过，重验 meals_state、campfire_meals、ration_cooking、trip_rations。13 组同任务对照从 GOAP 实际展开的规则和价格交叉核对路径，10 组成本反转、3 组可行方法变化。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 M01 M02 重开 | M03 第三夜 harvest_book 提交 PICK_GROWN 后进入黑暗，REACH_LIGHT 两次失败，采样 125 降至 24.95。存活断言通过不能排除夜间准入缺口。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 催熟采收在生成候选、正式选点及动作有效性检查时复核路线照明，过渡期检查往返光源时长。补齐日夜切换、临时失光取消和原批次恢复用例，M03 增加原版黑暗伤害监听和旧快照副本复验模式。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | M01 M02 开发完成或复验通过 | darkness 和 silviculture_coverage 复验通过。覆盖缺光等待、批次不丢、白天重选、途中转暗拒绝旧动作。下一步从 59C1C66AEE2EF1F8 的第 6 号快照隔离副本复查三次天亮。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 M01 M02 重开 | 复验中第二夜入库任务 67 的盐箱目标中途失效，短暂进入黑暗，随后找光恢复，采样 125。扩大到共用 WorkAccess 的过渡期光照检查。 | 暂停受影响的验收，先修复，G01 及工坊暂停。 |
| 2026-12-16 | P13 P15 开发完成或复验通过 | 共用 WorkAccess 现在预判黄昏往返时间和入夜渐暗。已有固定照明或可装备的灯时保留可行方案。入库在容器分级前剔除无照明路线，催熟采收沿用同一检查。静态扫描无环。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | M01 M02 开发完成或复验通过 | 入库、催熟、照明三项定向复验通过，按依赖追溯另外 89 份 Lua 检查，均通过。诊断临时余光、手持光源前置和充裕日照的分支。 | 按序继续集中验收，G01 及工坊暂停。 |
| 2026-12-16 | M03 修复后复验通过，本地交付 | 59C1C66AEE2EF1F8 从 0.3.28 升级，订单、待机、预留、学习开关和重载通过。共用照明修复后第 6 号快照副本跨三次天亮，24 次生命采样均为 125，黑暗伤害 0。561 个候选有来源。13 组同任务改选、47 + 125 行日志复核及本地 ZIP 见[本轮报告](docs/reports/methods_040.md)。记录了加速运行的耗时尖峰和实测边界。 | 停在 M03。未经用户恢复，不做 G01，不上传工坊。 |
| 2026-12-16 | 用户调整范围，开启 0.4.1 | 写入[终局路线](#endgame)，新增 E01–E09 和拆版表。影响：(1) 恒温基地 P17–P19、V03 与 P29 跨线部分、P30、P31 暂缓；(2) G01 收窄为 E02，P16 拆进 E06、E07；(3) E01 改变“指令优先”在 Boss 战中的执行方式：新指令进候补，强制移动和撤回主线仍立即生效；(4) E05 取消“只经营已有田地”的旧设计；(5) 航海参考 Auto Walking（2849308125）的海上寻路重写，不复制源码。既有编号和证据保留，0.4.0 本轮复核记录不变。 | 下一项 E01。 |
| 2026-12-16 | E01 开发交付 | 承诺窗口三段接入正式入口：开战前五项核对，战斗中候补（与队列合计 6 条）、延后待机与跟随，强制移动与首次撤回立即生效，剧本撤退线（默认 20%），胜利、撤离、死亡、丢失后交还候补，读档按阶段重新观察。静态检查通过，单测未运行。[设计说明](docs/reports/commitment_041.md) | 下一项 E02。E01 用例待 0.4.1 集中测试。 |
| 2026-12-16 | E02 开发交付 | 任务层节点格式、当前阶段选择和 `mission` 目标来源接入；三个终点判据只读原版状态与世界事件，其余节点待 E08 补判据，真实世界中月线停在 C001 `unverified`，不改变现有行为。静态检查通过，单测未运行。[设计说明](docs/reports/mission_041.md) | 下一项 E03。 |
| 2026-12-16 | E03 夹具首轮 | 天体英雄一阶段稳定零受伤击败，二阶段被旋转和召唤弹幕打死，未达 0.4.1 里程碑；战斗中插单只进候补已验证。修正承诺期撤退、武器白名单、单挑吃料理和夹具休眠。超前做了天体后裔和暗影憎恶的档案（暗影憎恶夹具胜 1/4）。全部单测通过，证据见 E03 条目。 | 继续 E03 二阶段；按用户要求同时开始 E04。 |
| 2026-12-17 | E03/E04 夹具第 11-20 轮 | 按命中日志修正旋转、冲刺、召唤物躲避、织影者竞技场边界和仆从清理；修正承诺期撤退和夹具常醒导致的崩溃。仍无天体后裔、暗影憎恶或完整天体英雄的胜利。单测 140 份通过。 | 继续：暗影憎恶侧面站位与天体英雄二阶段。 |
| 2026-12-17 | Boss 战交给 Codex | 用户安排：Claude 转做 E05–E09 基础设施，Boss 战（E03、E04、天体后裔、暗影憎恶）由 Codex 研究。交接文档 [boss_handoff.md](docs/reports/boss_handoff.md) 含夹具用法、代码位置、第 21 轮现状和社区攻略结论（后裔超新星要躲在 W.A.R.B.O.T. 腿后、英雄旋转开始后才装手杖、织影者离大门 9 外作战并用梦魇护符打引导者等）。Claude 不再改 `wicker_combat_*` 和 `playtest/fixtures/champion.lua`。 | Codex：按交接文档继续 E03、E04。Claude：E05。 |
| 2026-12-17 | E05–E09 基础设施 | E05 开田（夹具：给锄 70 秒开 2 块田播 8 株；只给原料见 E05 证据），E06 前沿探索与 512 点地图（夹具：35 格），E07 海面 A* 接入划船（夹具：120 秒渡海登上月岛），E08 107 个月线节点全部有判据（95 个可判定，12 个待核实），E09 接力存档工具与登记表。勾选 E06、E08、E09（开发交付）；E05、E07 未完成。Lua 单测 143 项、Python 37 项通过，架构扫描无环。[设计说明](docs/reports/infra_041.md) | 下一项：E05 的饥饿死因复查和 100 天验收集；E07 的舵轮、修船和返航补给。Boss 战仍由 Codex 负责。 |
| 2026-12-17 | E03 / E04 和全 Boss 研究 | 本机构建 765779，41 项图鉴巨型生物，42 个战斗入口，10 种场景。见[手册](docs/BOSS_COMBAT.md)、[实测](docs/reports/boss_trials.md)。四季代表 Boss 分别零伤通过一次，天体后裔秋季和春雨有胜场。 | E03 第 34 轮完整三阶段胜利，后续补跨环境稳定性；E04 继续仆从与心控；其他入口按分场记录补实测。保持 E05–E09 分工。 |
| 2026-12-17 | 全 Boss 夹具第 40 轮 | [手册](docs/BOSS_COMBAT.md)和[逐场结果](docs/reports/boss-20261217/index.md)。42 个入口共 88 场，23 场达成终点，涉及 14 个击杀入口和 1 个捕获入口。可用 `--recorded-kit` 重放物资。Lua 145 项、Python 47 项通过。10 种场景共 420 个组合仅核对生成。 | E04 先改吞食前群体拦截，复核暗影憎恶连拳走位。仍需撤离续战、自然前置、真实分片和固定版本跨环境验收。 |
| 2026-12-17 | 全 Boss 夹具第 56 轮，E04 真实中庭 | [分场战报](docs/reports/boss_trials.md)、[逐场记录](docs/reports/boss-20261217/index.md)。42 个入口累计 103 场开发尝试，32 场达成战斗终点，覆盖 15 个击杀入口与 1 个捕获入口。织影者四季均有原版击杀、掉落与任务记录。第 53–55 轮同图重放定位退路问题，第 56 轮新世界 860.3 秒击杀。Lua 146、Python 49 项通过，271 文件无依赖环。 | Boss 下一项复查暗影憎恶连拳、光束和踩眼。另补冬季保温、撤离续单、其余 26 个入口、天然前置和固定版本跨环境复验。E05–E09 分工不变。暗影线推进取舍仍待用户确认，工坊暂停。 |
| 2026-12-17 | E05 饥饿死因复查与世界集 | 开发集 5 轮试验（16 倍速，20 天，首死即停）。修复书架参数停服、夜里守光、黄昏离火、夜火燃料、巨鹿撤离觅食、探索口粮门槛、寻路空转、任务切换断言、开田留种。winter ×2、spring、plant-demon ×2 活满 20 天；summer（最后一轮第 8.1 天饿死，不再死于黑暗）、fresh-dev（6–9 天饿死）未过。新增世界集、`--approve` 脚本持书人、入门基地生成、存档导入和 `acceptance.py`。Lua 单测 148 项通过。[生存试验第 7 节](docs/reports/SURVIVAL_TRIALS.md) | 下一项：E05 新开局食物来源（fresh-dev 先活过 100 天）、summer 夜火燃料搬运、淋雨准备被打断；之后再跑验收集。E07 余项不变。Boss 战仍由 Codex 负责。 |
| 2026-12-17 | Boss 第 57–84 轮，暗影憎恶原版房间 | [战斗手册](docs/BOSS_COMBAT.md)、[分场战报](docs/reports/boss_trials.md)、[逐场记录](docs/reports/boss-20261217/index.md)。复用现有决策和执行器，补充双分片原版房间、亮茄炸弹归属、躲招、传送落点、撤退治疗和踩眼结算。42 个入口共 131 次开发尝试，34 次达到终点，覆盖 16 个击杀入口和 1 个捕获入口。第 76 轮秋季、78 轮冬季单战胜，均有 12 次本人踩眼和房间、任务结算。78、79、80、82 同版各一季，仅冬季胜。83、84 夏季撤退后能回血，仍死亡。Lua 148、Python 51 通过，273 文件无依赖环。 | 继续用 `--boss abomination --shadow-arena --recorded-kit`，增加 `--insert -1` 对照。修复撤退后危险检测、砍树候补反复切换、连拳和暗影手。再验女王连战、天然前置、余下 25 个入口及固定版本独立种子。第 77 轮脚本错误根因未定。E05–E09 分工不变，工坊暂停。 |
| 2026-12-17 | Boss 第 85–98 轮，封闭房间低血自保和女王连战 | [战斗手册](docs/BOSS_COMBAT.md)、[战报](docs/reports/boss_trials.md)、[逐场记录](docs/reports/boss-20261217/index.md)。累计 145 次开发尝试、40 次战斗终点，16 个击杀入口、1 个捕获入口。憎恶第 86 轮最低 7 血，原单胜后转正。88–91 固定版四季各一场，春秋夏胜、冬败。修改后 92 冬胜、93 秋耗尽 40 次传送后死亡。94–98 原版女王连战均未过第一战，98 轮 74 刀加 4 次有效爆炸共 6022。148 项 Lua、55 项 Python 通过，273 文件无依赖环。 | 用 `--boss charlie_boss --shadow-chain` 继续。先处理 98 轮出刀时被移动藤蔓缠住再被仆从追击，验证第二段剩余物资、最终踩眼及实际续单。另补 93 轮后传送预算、新版独立种子、其他入口和自然开局。保持 E05–E09 分工，工坊暂停。 |
| 2026-12-17 | Boss 第 99–104 轮，藏影女王首杀和原版转场 | [战斗手册](docs/BOSS_COMBAT.md)、[战报](docs/reports/boss_trials.md)、[回执](docs/reports/boss-20261217/index.md)。累计 151 次开发尝试、40 次完整终点，16 个击杀入口、1 个捕获入口。第 98 轮遭藤蔓攻击时在投弹。补移动藤蔓预测、防黑换装、原版修补和转场等待。100、101、102、104 秋季女王胜，憎恶均败。104 转场前后均余 37 次传送、122 枚炸弹，第二战 5 次修补，第 8 道光束前被连咬，867.27 秒死，敌余 6918 血。148 项 Lua、57 项 Python 通过，274 文件 1269 依赖无环，420 个配置通过静态检查。 | 继续 `--boss charlie_boss --shadow-chain`，手册第四套把鸡尾酒换成 `leafymeatsouffle=20`。先处理嘴部连咬后光束打断传送，核实实际落地再验最终踩眼和胜后续单。不原样重跑。补余下 25 入口、自然开局和固定版各季独立种子。E05–E09 分工不变，工坊暂停。 |
| 2026-12-17 | Boss 第 105 轮，藏影女王与暗影憎恶首次连战通关 | [手册](docs/BOSS_COMBAT.md)、[实战](docs/reports/boss_trials.md)、[回执](docs/reports/boss-20261217/shadow_chain.jsonl)。改为预判连咬重新瞄准。秋夜种子 583296185，隔离原版房间 10 倍速，预置装备，无中途补给。女王 491.73 秒死亡，憎恶 915.7 秒空血，亲踩 12 次，934 秒胜利，最低 57 血。两把杖用尽。累计 152 次尝试、41 次终点，17 个击杀入口、1 个捕获入口。日志确认胜后选中砍树单，选区无作业，旧队首采样漏记。已加候补对象启动记录、伤害来源汇总和胜场配装。149 项 Lua、59 项 Python 通过。 | 下一组使用 `--boss charlie_boss --shadow-chain --recorded-kit --limit 1600 --timescale 10 --trace`，新版固定代码四季独立种子。验证胜后交单，注意钻地出土损伤、传送余量及跑者。另验实际有目标的订单、自然开局、前置和返程，补余下 24 个入口。继续本地，保留 E05–E09 分工与工坊暂停。 |
| 2026-12-17 | Boss 第 106–111 轮和普通座狼 1–18 | [手册](docs/BOSS_COMBAT.md)、[战报](docs/reports/boss_trials.md)、[座狼](docs/reports/boss-20261217/warg.jsonl)、[连战](docs/reports/boss-20261217/shadow_chain.jsonl)。累计 176 次尝试、56 次终点，18 个击杀入口、1 个捕获入口。附魔书指定普通座狼后使用火腿棒，区分召唤物和主动攻击的无主猎犬。同版十场景各一胜，暗处换矿工帽，另一次长矛对照死亡。女王六胜，第二战五死一次运行时报错。已区分固定出土、检查投弹时机、提前躲嘴。149 项 Lua、62 项 Python 通过，42×10 个唯一夹具组合生成通过。 | 余 23 个入口未达终点。下一组优先补恐怖之眼夜战，核对入场、变身、光源、子眼和天亮撤离。暗影连战仍需联合预判地刺、嘴和出土，排查冬季 update.lua:256，复核候补交单。继续自然材料、召唤、返程与独立种子复验。保留 E05–E09 分工，限本地，工坊暂停。 |
| 2026-12-17 | 恐怖之眼 1–26，原版盒子四季与跨夜 | [手册](docs/BOSS_COMBAT.md)、[战报](docs/reports/boss_trials.md)、[逐场回执](docs/reports/boss-20261217/eye.jsonl)。夜间装备与照明检查，保持追击，处理蛋、雏眼和近身野狗，分辨连冲，绕障，天亮退出，原个体回场时重新计时。第 15、16、18、19 局同版同物资秋冬春夏均击杀，冬季仍因冷损 34 血。第 10、25、26 局跨夜同个体再命中并击杀，确认眼面具和冷却。24 局插单转正。10 场景曾赢，尚未定版独立验收。累计 202 次尝试、73 次终点，19 个击杀入口、1 个捕获入口。149 项 Lua、66 项 Python 通过，420 个唯一夹具组合。 | 余 22 个入口。接下来优先双子魔眼，按原版猩红盒子、两只眼的归属和单独状态机验证同一组两次死亡、盾牌与日出返场。恐怖之眼仍需自行取盒、操作开关、拾取、返程、冬季保温与独立种子验证。保留 E05–E09 分工和工坊暂停。 |
| 2026-12-17 | 双子魔眼 1–27，原版猩红盒子、三夜续战及四季对照 | [手册](docs/BOSS_COMBAT.md#双子魔眼--twins-of-terror)、[战报](docs/reports/boss_trials.md#双子魔眼--twins-of-terror)、[回执](docs/reports/boss-20261217/twins.jsonl)。同管理器双目标、双线避让、睡眠控场、近身雏眼反击、岸边换位、低血拉开及亮茄头盔修补，核对两次死亡、攻击归属、盾牌、专属草图及冷却。第 13 局海岸加岩石、第 15 局秋季三夜均无护符。前两组延长夜晚四季均为 3/4，新版 40892059 携修补套件第 24–27 局四季各一胜，冬季失温 2 点。各版本证据分列，未达稳定验收。累计 229 次尝试、86 次终点，20 个击杀入口、1 个捕获入口。150 项 Lua、76 项 Python 通过，420 个唯一配置。 | 余 21 个入口。接下来优先暗影棋子，核对原版新月激活、三者同组、击杀顺序和升级、普通暗影心房掉落。双子还需低成本备战、自取盒与燃料、开关、拾取返程、保温及同版短夜/海岸/独立世界验收。保留 Claude 基建分工与工坊暂停。 |
| 2026-12-17 | 暗影棋子 1–11，新月挥锤、逐级击杀与心房拾取 | [手册](docs/BOSS_COMBAT.md#暗影棋子--shadow-pieces)、[战报](docs/reports/boss_trials.md#暗影棋子--shadow-pieces)、[回执](docs/reports/boss-20261217/chess.jsonl)。预置三尊普通雕塑，奶奶经 OpenChess 挥锤，原版生成、追击、升级、掉落，奶奶本人拾取。第 2 局秋季死亡，保留失败证据。第 6–11 局同版 1e1f08c1 同物资，首夜两格的四季各一场、混合一场、固定夜岩石一场均胜且候补转正。夏季耗尽 7 根冰棍，未达稳定验收。累计 240 次尝试、96 次终点，21 个击杀入口、1 个捕获入口。151 项 Lua、78 项 Python 通过，420 个唯一配置。 | 余 20 个入口，优先远古守护者 minotaur，核对真实洞穴围墙花园、撞柱、跳砸、犀牛角与开箱取钥匙。三棋仍缺自主备料制作、搬运、选址、天然雕像路线、低成本打法、读档及独立世界复验。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 远古守护者 1–15，双分片原生花园、撞柱、取角及开箱取钥匙 | [手册](docs/BOSS_COMBAT.md#远古守护者--ancient-guardian)、[战报](docs/reports/boss_trials.md#远古守护者--ancient-guardian)、[回执](docs/reports/boss-20261217/guardian.jsonl)。隔离洞穴分片在生成时保持原版守护者运行，核对索敌、反击、死亡生成器、箱内钥匙和本人收取。第 4–7 场同版铥矿甲组四季各胜，冬季收尾冻伤 14，第 8 场收尾续餐后无冻伤。第 9、10 场撞柱专项失败保留。第 12–15 场同版 eca7ce64 火腿棒大理石甲组四季各胜，四场均核实同帧柱震与冲锋眩晕、任务击杀事实和候补转正。仍有跳砸和落石损伤。累计 255 次尝试、106 次终点，22 个击杀入口、1 个捕获入口。152 项 Lua、82 项 Python 通过，420 个唯一配置。 | 余 19 个入口。下一项优先克劳斯，复核鹿角开袋、保护两只宝石鹿、元素地面温度、两条血、取钥匙与开赃物袋。守护者尚缺自主穿越迷宫、备料、携角和钥匙返程、读档及独立种子稳定性验收。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 克劳斯 1–16，鹿角试开、双命、保护双鹿和原袋结算 | [手册](docs/BOSS_COMBAT.md#克劳斯--klaus)、[战报](docs/reports/boss_trials.md#克劳斯--klaus)、[回执](docs/reports/boss-20261217/klaus.jsonl)。14 场开原袋，1 场撤退，1 场开战前拒绝。第 2–7 场与当前版本 `68ed0054` 第 9、12–16 场分别用相同铥矿配装打通四季、冬夜和混合场。当前六场最低 73–84 血，食物 8–14，均确认两鹿存活、本人用真钥匙、出 4 包及胜后候补转正。另有绝望石冬季胜场。6 大理石甲与 4 猪皮帽在一阶段耗尽，新增耐久与餐食准入。累计 271 次尝试、120 次终点，23 个击杀入口、1 个捕获入口。153 项 Lua、84 项 Python 通过，420 个唯一配置。 | 余 18 个入口。下一项优先地表复活骨架 `stalker_forest`，核对真实召唤、夜间及光源限制、可攻击窗口和掉落。克劳斯仍需自然找袋、取角、备料、读档与独立保留样本，红蓝圈仍造成冷热伤害。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 中庭外骨架 1–28，夜间拼装、本人击杀、心房和八片化石回收 | [手册](docs/BOSS_COMBAT.md#中庭外的复活骨架--stalkers-outside-the-atrium)、[战报](docs/reports/boss_trials.md#中庭外的复活骨架--stalkers-outside-the-atrium)、[回执](docs/reports/boss-20261217/fossils.jsonl)。24 次胜利含 1 次重放，2 次夹具错误、1 次缺件、1 次短夜拒绝。地表追击和真实洞穴躲挥击、骨牢分别通过四季与混合场。第 7 场卡拾取后改用普通寻路并暂缓失败目标。木甲组第 22 场冻伤 6，第 24 场加餐正常速度无冻伤，吃 5 份。洞穴光源门槛上调至 145 秒，第 25–28 场同版 0638ca89 木甲组四季失血 0–2，均回收且候补转正。累计 299 次尝试、144 次终点，24 个击杀入口、1 个捕获入口。154 项 Lua、86 项 Python 通过，420 个唯一配置。 | 余 17 个入口。下一项优先龙蝇，按手册和原版核查岩浆池、幼虫隔离、暴怒排箫和脱战重置。骨架仍需自然采集、派单、跨存档恢复、错堆拆除和独立样本。主线优先保留心房给中庭。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 龙蝇 1–22，原生刷新点、无墙绕幼虫、排箫消怒和拾取 | [手册](docs/BOSS_COMBAT.md#龙蝇--dragonfly)、[战报](docs/reports/boss_trials.md#龙蝇--dragonfly)、[回执](docs/reports/boss-20261217/dragonfly.jsonl)。原生场 17 次胜利、1 次夹具错误、2 次撤退、1 次缺件、1 次满包拒绝。65f6cb1e 标准与精简配装分别四季各一胜，另过混合、夜间开战与障碍。这 11 场均三波共 18 只幼虫、本人击杀、鳞片和龙鳞火炉蓝图入包、插单转正。累计 321 次尝试、161 次终点，25 个击杀入口、1 个捕获入口。155 项 Lua、88 项 Python 通过，420 个唯一配置。 | 余 16 个入口尚无胜场。下一项蜂王，从原版巨大蜂巢敲击开始，分辨兵蜂激怒、尖叫和蜂蜜减速，核对王冠、蜂王浆和捆绑包装蓝图。龙蝇还要查冬季 61 点火伤、黑夜照明、冰杖不足、自然备料寻巢、恢复和独立世界常速复验。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 蜂王 1–40，原生巨大蜂巢、兵蜂集火、照明、清场与拾取 | [手册](docs/BOSS_COMBAT.md#蜂王--bee-queen)、[战报](docs/reports/boss_trials.md#蜂王--bee-queen)、[回执](docs/reports/boss-20261217/beequeen.jsonl)。22 胜，9 撤退，3 死亡，3 拒绝，超时、夹具错误、丢失各 1。第 7 场收完战利品仍死于兵蜂，现要求本人清兵和拾取后继续存活。9d591dc1 同配装秋、春、夏和混合 12 倍速胜，冬季 12 倍速无退路拒绝，换世界 6 倍速胜。第 40 场只带一颗发光浆果，敲巢前拒绝。累计 361 次尝试、183 次终点，26 个击杀入口、1 个捕获入口。156 项 Lua、90 项 Python 通过，420 个唯一配置。 | 余 15 个入口尚无胜场。下一项梦魇疯猪，核对洞穴柱阵、破锁与寄生暗影、冲撞、绝望石和认输终点，再接拾荒疯猪。蜂王仍需低成本配装、受阻换起点、撤退安全、自然备料派单和常速独立世界复验。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 梦魇疯猪 1–38，原生洞穴三柱、暗影寄生虫、破柱、认输与拾取 | [手册](docs/BOSS_COMBAT.md#梦魇疯猪--nightmare-werepig)、[战报](docs/reports/boss_trials.md#梦魇疯猪--nightmare-werepig)、[回执](docs/reports/boss-20261217/daywalker.jsonl)。10 次无护符完成、20 次退出、3 死、2 拒绝、1 夹具错误，另 2 场护符对照不计胜。ad1b30ae 同配装 10 倍速四季各胜一场，混合场 5 血撤出。bad26c2e 先反击猎犬再继续凿柱，混合与增援各胜一次。普通镐和缺绿蘑菇均在第 0 秒拒绝。累计 399 次尝试、193 次终点，26 个击杀入口、1 个捕获、1 个认输。157 项 Lua、96 项 Python 通过，420 个唯一配置。 | 余 14 个入口尚无胜场。下一项拾荒疯猪，核对跨分片刷新、地表大垃圾堆分次翻找、换装、认输与拾取。梦魇疯猪仍需降成本、避火和黑暗、退路、自动备料、常速独立世界复验。旧天体英雄和织影者换装另需无护符迁移。Claude 负责基础设施，工坊暂停。 |
| 2026-12-17 | 拾荒疯猪 1–22，双分片解锁 1–2，原生大垃圾堆、炮击与废料、认输与拾取 | [手册](docs/BOSS_COMBAT.md#拾荒疯猪--scrappy-werepig)、[战报](docs/reports/boss_trials.md#拾荒疯猪--scrappy-werepig)、[回执](docs/reports/boss-20261217/scrappy.jsonl)。地表 15 胜、4 拒绝、1 退出、2 夹具错误。双分片解锁 1 胜、1 夹具错误。8a37c49d 同配装四季与混合各胜一次。常速夜战 121 秒认输，126 秒拾齐，最低 82 血。100 箭转火腿棒获胜，80 箭拒绝。累计 423 次尝试、209 次终点，26 个击杀入口、1 个捕获、2 个认输。158 项 Lua、100 项 Python 通过，420 个唯一配置。 | 余 13 个入口尚无胜场。下一项[毒菌蟾蜍与悲惨变体](docs/BOSS_COMBAT.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)，从原版洞口、病鸟、砍帽、清树和毒云开始。拾荒疯猪仍需常速实测投掷、夏季炮击减伤、自动派单寻堆、同一角色从洞穴返回并生存补给。旧天体英雄和织影者另需无护符迁移。保留 Claude 基建分工和工坊暂停。 |
| 2026-12-17 | 毒菌蟾蜍与悲惨变体 1–38，原生菇帽、病鸟毒爆、强化树、催眠爆破、拾取与重生 | [手册](docs/BOSS_COMBAT.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)、[战报](docs/reports/boss_trials.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)、[回执](docs/reports/boss-20261217/toadstool.jsonl)。2 胜、20 退出、8 拒绝、4 夹具错误、3 死、1 击杀未拾取。fcdd97db 同装备 10 倍速四季各一场，秋 286.70 秒击杀、291.27 秒拾齐，夏 241.33 秒击杀、245.93 秒拾齐，最低 115、113 血。春清树停滞，冬受冻损失 189 血后撤出。悲惨版第 10 场验证毒爆、变色、三次砍帽、满血 99,999 出土并交战，无击杀。累计 461 次尝试、211 次终点，27 个击杀入口、1 个捕获、2 个认输。159 项 Lua、102 项 Python 通过，420 个唯一配置。 | 余 12 个入口尚无胜场。下一项继续悲惨版，在同一原生洞口验证有限补给、缩短睡眠下的输出及两皮四蓝图回收。普通版仍需冬季保温、清树恢复、降成本、自动派单寻洞备料、常速独立世界复验。旧天体英雄和织影者换装另需无护符迁移。Claude 负责基础设施，工坊暂停。 |
| 2026-12-17 | 悲惨的毒菌蟾蜍第 39–58 场，限量补给、重复催眠与坎普斯背包 | [手册](docs/BOSS_COMBAT.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)、[战报](docs/reports/boss_trials.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)、[逐场回执](docs/reports/boss-20261217/toadstool.jsonl)。新增 1 胜、14 撤退、4 死、1 错误。43、44 断线仅作诊断。55–58 同版 aa0177ee 同装备 10 倍速四季各一场。55 春季原生洞口本人毒爆、砍帽、13 堆火药命中、411.03 秒击杀、417.13 秒拾齐两皮四蓝图，原版重生计时和插单检查通过，最低 113 血。秋季炸菇叠伤，冬季冻伤 177，夏季耗尽 40 枚亮茄炸弹，均撤退。累计 481 次尝试、212 次达成终点，含 28 个击杀入口、1 个捕获、2 个认输。159 项 Lua、102 项 Python 通过，420 个唯一配置。 | 余 11 个入口尚无胜场。战斗线下一项处理洞穴巨虫及枯萎变体，核对原版地下波次、节段出土、可攻击部位、本体死亡和掉落。蟾蜍两版继续保留冬季保温、炸菇避险、清树、降成本、寻洞和自动备料、独立常速复验。天体英雄和织影者旧装备仍待无护符迁移。Claude 负责基础设施，创意工坊暂停。 |
| 2026-12-17 | 巨大洞穴蠕虫与枯萎洞穴巨虫第 1–23 场，原版地下袭击、织影者腐化、土堆重定向、控温与拾取 | [手册](docs/BOSS_COMBAT.md#巨大洞穴蠕虫与枯萎洞穴巨虫--great-depths-worm-and-blighted-great-depths-worm)、[战报](docs/reports/boss_trials.md#巨大洞穴蠕虫与枯萎洞穴巨虫--great-depths-worm-and-blighted-great-depths-worm)、[逐场回执](docs/reports/boss-20261217/worm.jsonl)。普通 9 胜，枯萎 6 胜，4 撤退、3 夹具错误、1 场猎犬助攻扣除。15 胜均确认候补单战后转正。bc98dc48 两种各跑四季各胜一场，6575d54f 两种春雨岩石猎犬混合场通过。0cf89277 常速冬季枯萎 155.5 秒击杀、164 秒拾齐内脏和专属草图，无冻伤。常速普通混合 58.7 秒击杀、64 秒拿到草图。160 Lua、104 Python 通过，41 巨型生物、42 入口、420 唯一配置。累计 504 场 227 次达标，33 个入口至少一次达标，含 30 个击杀、1 捕获、2 认输。 | 尚有 9 个入口没有胜场。战斗线接着做[岩石大师和枯萎岩石大师](docs/BOSS_COMBAT.md#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)，核对休眠满体型石虾原版升级、转化、MINE 破壳、眩晕和原物拾取。巨虫仍需自然波次、自动备料、拼装复活与长距离引导、祭品交付、低成本方案和最终版跨条件常速独立复验。保留蟾蜍冬季、清树等未决项和天体英雄、织影者无护符迁移。Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 岩石大师与枯萎岩石大师第 1–25 场，石虾群升级、破壳、拼装复活、引导转化和拾取 | [手册](docs/BOSS_COMBAT.md#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)、[战报](docs/reports/boss_trials.md#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)、[回执](docs/reports/boss-20261217/rock.jsonl)。普通 7 胜、已有织影者 4 胜、拼装复活带路 5 胜。4 撤退、1 拒战、1 夹具错误、1 缺掉落、2 复活过近。16 胜都确认候补单战后转正。两条路线跨版本四季各有胜场。0bed9e20 常速混合第 22 场完整仪式 181.07 秒击杀、182 秒拿到钳爪和草图，第 24 场普通 66.37 秒击杀、67 秒拿到甲壳。第 25 场减配冬季普通胜。161 Lua、107 Python 通过，41 巨型生物、42 入口、420 唯一配置。累计 529 场 243 次达成，35/42（32 击杀、1 捕获、2 认输）。 | 七个入口未过。接着做[猎犬蝙蝠和枯萎猎犬蝙蝠](docs/BOSS_COMBAT.md#猎犬蝙蝠与枯萎猎犬蝙蝠--hound-batilisk-and-blighted-hound-batilisk)。核对原巢、扑空前五帧仍可附着、摘除和重戴头盔、腐化、分裂和最终喉头。石虾仍需自然等候、自动备料寻群、长程带路、酸蚀、祭品交付和同版独立复验。保留巨虫、蟾蜍和无护符迁移未决项。Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 猎犬蝙蝠和枯萎猎犬蝙蝠第 1–22 场，洞口、附着卸除、腐化、分裂和终局拾取 | [手册](docs/BOSS_COMBAT.md#猎犬蝙蝠与枯萎猎犬蝙蝠--hound-batilisk-and-blighted-hound-batilisk)、[战报](docs/reports/boss_trials.md#猎犬蝙蝠与枯萎猎犬蝙蝠--hound-batilisk-and-blighted-hound-batilisk)、[回执](docs/reports/boss-20261217/bat.jsonl)。普通 7 胜、已有织影者 1 胜、拼装复活带路 6 胜。4 撤退、2 缺掉落、1 环境不符、1 拒战。14 胜均确认候补单战后转正。397b3263 枯萎完整仪式四季各胜，常速混合第 19 场普通 27.53 秒击杀、32 秒拾取，第 20 场枯萎分裂三次后四杀，127.73 秒最后一只死亡、130 秒拾齐喉头与草图。第 21、22 场减配均通过。162 Lua、110 Python 通过，41 巨型生物、42 入口、420 唯一配置。累计 551 场 257 次达成，37/42（34 击杀、1 捕获、2 认输）。 | 未过五个入口。接着做[四座远古戍卫塔](docs/BOSS_COMBAT.md#四座远古戍卫塔--four-ancient-guard-towers)，从原版 key1 房间和四个脉冲基座开始，查同一试炼编号、四次死亡、零件和最后草图。分别记录四杀、推虫入槽、圣匣取钥石。另余战争瓦器人、帝王蟹、邪天翁和大霜鲨。保留蝙蝠酸蚀、长程寻巢、自动备料、祭品交付、无护符迁移和独立稳定性复验。Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 四座远古戍卫塔第 1–18 场。接入同一 key1 试炼的四次充能、逐塔击杀、四个零件与专属草图、推虫入槽和取钥石 | [手册](docs/BOSS_COMBAT.md#四座远古戍卫塔--four-ancient-guard-towers)、[战报](docs/reports/boss_trials.md#四座远古戍卫塔--four-ancient-guard-towers)、[回执](docs/reports/boss-20261217/tower.jsonl)。17 场，7 次取钥石，1 次减配只验四杀与拾取，7 撤退，2 误拒。第 3 次启动时 Steam 更新至 768513，未进世界，隔离启动器现签名私有依赖副本。4ea887d6 同版四季和两个混合场完整通过。常速混合第 17 场 51 秒四杀、159 秒取钥石，最低 91 血。第 18 场减配到 150 游戏火药，60 秒拾齐，未掉血。8 个成功场次均确认插单转正。163 Lua、113 Python 通过，768513 核对 41 巨型生物、42 入口、420 唯一配置。累计 568 场 265 次达成，38/42（35 击杀、1 捕获、2 认输）。 | 下一项[战争瓦器人](docs/BOSS_COMBAT.md#战争瓦器人--wagboss-robot)，核对真实施工、六外围与中央三级机、杠杆和管理器，机体死亡与三腿和后裔原版接续分验。另余帝王蟹、邪天翁、大霜鲨。四塔保留捕捉与运送、寻路、减配全程、已引仇恨和独立稳定性复验。Steam 更新后的实测以当前游戏包 data/databundles/scripts.zip 为准，本轮解包 /tmp/wi_dec17_scripts/scripts。Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 战争瓦器人第 1–50 场，C101 交付七台、开战、转场三腿及天体后裔首杀 | [手册](docs/BOSS_COMBAT.md#战争瓦器人--wagboss-robot)、[战报](docs/reports/boss_trials.md#战争瓦器人--wagboss-robot)、[回执](docs/reports/boss-20261217/wag.jsonl)。机体及转场 5 胜，完整连战 1 胜，36 死、5 撤、2 错、1 拒。第 27–30 场三滚三飞四季均打过机体。第 49 场春雨一滚五飞，480.83 秒机体死亡，765.13 秒后裔死亡，787 秒解锁并转正候补，最低 41 血。第 50 场秋季同版同装备死于冲刺，外援命中过后裔。已分阶段检查归属和首杀奖励。165 Lua、117 Python，41 巨型生物、42 入口、420 唯一配置。累计 618 场 271 次达成，39/42（36 击杀、1 捕获、2 认输）。 | 下一项[大霜鲨](docs/BOSS_COMBAT.md#海上触发条件--ocean-encounter-triggers)，从冬季原生海冰场、冰洞三次实际收鱼到首击、缩冰、认输和交易。另余邪天翁和帝王蟹。实验场待验自动捕获与航行、第四次超新星的实际掩体、完好地格不足时的冲刺避让、转场残留光束、奖励入包、常速独立复验。保留 E05 和既有未决项，Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 大霜鲨第 1–28 场，原生冰洞三次收鱼、缩冰、单人认输、换靴和拾取 | [手册](docs/BOSS_COMBAT.md#大霜鲨--frostjaw)、[战报](docs/reports/boss_trials.md#大霜鲨--frostjaw)、[回执](docs/reports/boss-20261217/ice.jsonl)。21 次取靴、1 次只验认输通过，5 撤退、1 拾取后未结束。22 次均在战后转正候补单。第 18 场常速春雨混合减配，83/90 箭，144.83 秒认输，151.53 秒持有靴子，最低 91 血。295cb42a 标准装备 10 倍速四季与其余六场景各过一次。166 Lua、120 Python 通过，41 巨型生物、42 入口、420 唯一配置。累计 646 场 293 次达成，40/42（36 击杀、1 捕获、3 认输）。 | 下一项[邪天翁](docs/BOSS_COMBAT.md#邪天翁--malbatross)，从深海斑鱼群、原生刷出、甲板走位、划船与修补到确认单杀和捞喙。另余帝王蟹。冰洞待验自主备料与靠船、不同鱼种、商人外侧绕行、冰缘脱险与独立种子稳定性。保留 E05 与历次未决项，Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 邪天翁第 1–28 场，深海鱼群、海钓、甲板走位、补漏、单杀与取喙 | [手册](docs/BOSS_COMBAT.md#邪天翁--malbatross)、[战报](docs/reports/boss_trials.md#邪天翁--malbatross)、[回执](docs/reports/boss-20261217/bird.jsonl)。17 次通过、6 撤、1 错、1 证据不全、1 沉船、1 未取喙、1 缺箭拒战。6d43faeb 版十场景各过一次，另有常速春雨混合场三次上钩、95.50 秒单杀、109.93 秒取喙，51 箭，船体余 174.5，最低 88 血。后续两场减配验证死亡到掉喙的 1.4 秒间隔内仍守船。167 Lua、123 Python 通过，41 巨型生物、42 入口、420 唯一配置。累计 674 场 310 次达成，41/42（37 击杀、1 捕获、3 认输）。 | 下一项[帝王蟹](docs/BOSS_COMBAT.md#海上触发条件--ocean-encounter-triggers)，从寄居蟹隐士的珍珠、原生九个宝石槽、船与冰面切换、单杀和开裂珍珠到绞盘打捞天体贡品。邪天翁待验远航搜寻、超时收线后换鱼群、无补丁撤回、回家和独立种子稳定性。保留 E05 与历次未决项，Claude 负责基础设施，不上传创意工坊。 |
| 2026-12-17 | 帝王蟹第 1–49 场，原生礁石圈开路、九槽激活、破冰、打断修复、保船和打捞。42 个入口首轮覆盖 | [手册](docs/BOSS_COMBAT.md#帝王蟹--crab-king)、[战报](docs/reports/boss_trials.md#帝王蟹--crab-king)、[回执](docs/reports/boss-20261217/crab.jsonl)、[覆盖表](docs/reports/boss-20261217/coverage.md)。23 次单杀且贡品上船、珍珠入包，候补单转正。15 撤、4 离船、3 未取齐、2 死、1 错、1 拒战。第 14–16、22、27 场源码指纹变化，剔除出定版统计。累计 723 次尝试，333 次达标。42 个入口各过一次（38 击杀、1 捕获、3 认输），16 个有同一组参数四季各过至少一次，未验稳定。Lua 170、Python 129 通过。图鉴 41 项，通用 420 组参数。专项批测 399 组可运行，21 组明示不兼容。 | [批测](playtest/boss_suite.py)先看 --dry-run，按终局优先复查天体英雄、织影者、战争瓦器人接后裔、藏影女王接暗影憎恶的现版同装备跨条件缺口。补帝王蟹护甲预算、低温、船沿落水与安全撤离。需核实每场前置、追踪正常速度、失败和补给，另留未调参世界。实跑装备由夹具供给，不能据此勾选自然路线。保留 Claude 正在推进的 E05 等基础设施工作，不上传创意工坊。 |
| 2026-12-17 | E03 天体英雄第二轮工地至收尾，新增 37 场开发试验，四季同版对照 | [手册](docs/BOSS_COMBAT.md#天体英雄--celestial-champion)、[战报](docs/reports/boss_trials.md#天体英雄末段施工与回收--celestial-champion-device-and-recovery)、[装置回执](docs/reports/boss-20261217/device.jsonl)、[覆盖表](docs/reports/boss-20261217/coverage.md)。秋季第 31、38 场完成交料、三阶单杀、过场、六次采矿、四件入包、六件祭坛部件、世界计数加一及候补单转正。第 35–38 场固定配置、四季各一新世界、24 倍速，冬夏撤退、春死、秋胜。累计 760 场、335 次达到各自终点，16/42 个入口同配置四季各至少过一次。Lua 171、Python 132 通过，专项批测预览 399 可运行、21 明示不兼容。 | 优先核查冬夏跨日热效、修甲失败后先拉开、扫射连续命中和法杖余量，复验新增 MOON wear 受击记录。常速、独立保留集、开工前物资与路线、C074 交付及返程未验，不能勾选自然通关或稳定性。继续核对织影者、机体接后裔与女王接憎恶等同版条件。保留 Claude 的 E05 等基础设施工作和历次未决项，不上传创意工坊。 |
| 2026-12-17 | E05 开局：探图、选址、建家 | 新增 `wicker_settle` 和 `robot/site_survey`：无基地时先侦察（黄昏就地扎营），按食物、材料、石头和危险给格子打分选址，搬家后按攻略顺序自建火坑、科学机器、木箱、烹饪锅、晾肉架。修复无箱子时收木头不可用、丢斧头、隔水目标死循环、挖完石头停工、饿了乱走。`wild-dev` 无基地新世界活满 20 天，第 5 天火坑、第 14 天科学机器、第 15 天木箱。撤回入门基地做法，验收集换成无基地的 wild-a、wild-b（未运行）。[生存试验第 8 节](docs/reports/SURVIVAL_TRIALS.md) | 下一项：E05 新开局食物来源（陷阱、钓鱼、烹饪），选址的危险硬门槛，石头稀少时的进度；之后跑验收集。Boss 战仍由 Codex 负责。 |
| 2026-12-17 | E03 天体英雄四季补给、移动、猎犬与战后回收，42 个入口的前置和物资对照 | [清单](docs/reports/boss_packing.md)、[手册](docs/BOSS_COMBAT.md#天体英雄--celestial-champion)、[新增战报](docs/reports/boss_trials.md#天体英雄四季补给与移动--champion-supplies-and-movement)、[回执](docs/reports/boss-20261217/device.jsonl)、[分析](playtest/champion_trace.py)。第 39–72 场为 34 个独立的预置世界，24 倍速，18 次三阶段独立击杀、17 次另有四件入包、14 次通过各场全部要求。冬季 70 干叶和 72 火腺均通过，混合 67 通过、71 超时。累计 794 场、349 次达标，16/42 有同配置四季各通过至少一次。Lua 172、Python 140 通过，420 组合预览，专项 399 可运行、21 不兼容。 | 下一步复验火腺偏好读数、三阶地形丢失、混合场输出超时、拾取绕行与满包边界。仍需常速同版独立留出世界、工地前自然准备、C074 与返程。继续推进织影者无护符、机体接后裔及女王接憎恶。保留 Claude 的 E05 开局食物与选址等并行工作。未勾选稳定或自然通关，不上传创意工坊。 |
| 2026-12-17 | E04 织影者从空门到三件回收，六场地表战斗 | [手册](docs/BOSS_COMBAT.md)、[物资](docs/reports/boss_packing.md)、[战报](docs/reports/boss_trials.md#织影者自主召唤与回收--fuelweaver-ritual-and-recovery)、[中庭](docs/reports/boss-20261217/atrium.jsonl)、[地表](docs/reports/boss-20261217/seasonal.jsonl)、[缺口](docs/reports/boss-20261217/coverage.md)。新增 88 场离线试验，18 倍速。原生中庭预置到场、请求与物资，正式决策插钥匙、搭骨架、交普通心房、无护符单杀、收香炉、骨甲和骨头盔。16 场 10 次通过，含两次重放，fwr_14–17 四季同配置四张新图均通过。地表 72 场 52 次通过。熊獾抗冬眠哈欠，蜘蛛女王追击与产仔，巨鹿节日激光与火腺，麋鹿鹅按季节离场。四者增援、组合各有奶奶亲自收尾记录。巨鹿新配装夜间与黄昏实测各用一份火腺，最低体温 10、8。Lua 173、Python 146 全过，41 条巨兽图鉴、42 个入口，420 个场景参数中 24 个明确跳过。88 条回执均与日志对上。 | 累计 882 场 411 次达到各自终点，22 个入口同配置四季各过至少一次。继续补 170 个未通过组合，优先天体后裔、暗影憎恶跨阶段、中庭增援与补给余量。串联自然取材、抵达与掉落后续，分开留种验证。织影者曾吃完 40 份果冻沙拉，重放仅余 1 发。未验从第 1 天连续通关、自然开裂隙或全环境稳定性。E05 由 Claude 继续。 |
| 2026-12-17 | E03 后续，实验场 C101 连战与三只变异巨兽 / Arena and lunar mutants | [手册](docs/BOSS_COMBAT.md)、[备战](docs/reports/boss_packing.md)、[实验场](docs/reports/boss_trials.md#实验场连战的走位与物资--arena-movement-and-supplies)、[变异巨兽](docs/reports/boss_trials.md#变异巨兽与伤害归属--lunar-mutants-and-damage-sources)、[覆盖](docs/reports/boss-20261217/coverage.md)。44 张新图，28 场实验场含 1 胜、23 死、3 次脚本错误和 1 次未接战。预置到场及物资，第 60 场秋季完成七次交付、拉杆、两战单杀、奖励生成、世界解锁和战时插单转正。第 73–78 场未记录光束命中，均败给后裔。16 场变异巨兽直接战斗 12 次过关，新增伤害核验后 5 场归属通过。Lua 173、Python 153 通过。累计 926 场、424 次达到各自终点，23/42 个入口有同一配置四季通过记录。 | E05 由 Claude 继续。战斗下一步先处理后裔后程的魔杖余量、投弹距离、跨夜续光和附身座狼的猎犬反咬。核对变异前置和战后回收。当前批测支持 396 组，238 组有历史通过，35 组已试未过，123 组无具名记录。未证从第一天推进或跨环境稳定，未发布。 |
| 2026-12-17 | E03 后续，实验场自备物资、装配自卫与地表伤害核验 / Arena logistics and surface combat | [连战手册](docs/BOSS_COMBAT.md#战争瓦器人--wagboss-robot)、[出发清单](docs/reports/boss_packing.md)、[战报](docs/reports/boss_trials.md#自行打包与实验场连战--packing-for-both-arena-fights)、[回执](docs/reports/boss-20261217/supply.jsonl)、[覆盖](docs/reports/boss-20261217/coverage.md)。51 个新种子，44 场通过，5 场死亡，2 场猎犬咬蚁狮被剔除。实验场第 89–96 场同版各过四季、黄昏、夜、障碍和默认场一次。冬季最低 2 血。第 99、100 场各在第一次交付后由奶奶杀猎犬，续交第二至七台，自行捆绑、换甲、拉杆、拆包拾回四件、两战单杀、解锁和候补单转正。两种树精、果蝇王和蚁狮直接战斗 27 场通过，蚁狮混合场改带两支普通吹箭后无外伤来源。Lua 173、Python 156 通过。累计 977 场、468 次达到各自终点，同配置四季 26/42，场景历史通过 267/396。 | E05 由 Claude 继续。战斗先补附身座狼的猎犬反咬、夏秋及夜战，继续处理实验场冬季保温、暗影双战和毒菌蟾蜍。待核验自然召唤、运输、战利品入包和同版多种子原速复现。不能视作稳定通关或从第 1 天自主达成。未发布。 |
| 2026-12-17 | E03 后续，附身座狼、犬群与冷焰 / Possessed Varg, hounds and cold flames | [打法与自然前置](docs/BOSS_COMBAT.md#附身座狼单人打法--possessed-varg)、[物资](docs/reports/boss_packing.md)、[战报](docs/reports/boss_trials.md#附身座狼与猎犬反咬--possessed-varg-and-hounds)、[回执](docs/reports/boss-20261217/varg.jsonl)、[覆盖](docs/reports/boss-20261217/coverage.md)。83 个新种子，47 次单杀。33–35 从服务器回执恢复，源码未确认，不计同版。接入绕侧、短距离引犬、瞬移、吹箭、催眠、硬直期进食和火腺。a256700 和 5654c00 各在 16 倍速下通过四季。最新 1e714b9 原速混合场 58 秒，最低 105 血，本体命中 53 次，无外伤来源，亲手击杀额外猎犬。冬夏秋过，春季第 11.10 秒猎犬反咬，第 11.13 秒箭到，未计单杀。Lua 173、Python 161 通过。累计 1060 场，515 次达到各自终点，同配置四季 27/42，历史覆盖 274/396。 | E05 由 Claude 继续。战斗下一步核对首轮喷吐前两只犬的拦截和近身出箭，验证普通座狼到自然附身与掉落回收。继续补实验场冬季保温、暗影双战、毒菌蟾蜍等未过场景。预置战斗和不同版本单次胜场均不证明多环境稳定通关。未发布。 |
| 2026-12-17 | E03 后续，实验场冬夏和战斗中途增援 / Arena temperature and reinforcements | [手册](docs/BOSS_COMBAT.md#战争瓦器人--wagboss-robot)、[配装](docs/reports/boss_packing.md)、[战报](docs/reports/boss_trials.md#实验场温控与交战增援--arena-temperature-and-reinforcements)、[17 张新图](docs/reports/boss-20261217/climate.jsonl)、[覆盖](docs/reports/boss-20261217/coverage.md)。16 倍速，9 场达标，4 场死亡，4 场双战结束但猎犬被后裔击杀。4 杖加温控食物，冬季 3/5，夏季 3/3。5 杖交战增援，机体 2/3，后裔 1/6。第 109 场亲手清犬后完成后裔战，最低 13 血。第 111 场冬季耗尽瞬移。拾回魔杖不再计为施法，第 99 场由 81 次修正为 79 次。Lua 174、Python 164 通过。累计 1077 场，524 次达到各自终点。同配置四季 27/42，历史覆盖 274/396。 | E05 由 Claude 继续。后裔混合增援 0/4，下一步检查猎犬尚在接近时的攻击目标、路径与冲刺方向，区分外来伤害和清犬归属。低耐久时原地引重砸尚无实际触发证据。继续验证附身座狼自然触发、暗影双战和毒菌蟾蜍。实验场预置成品和物资，未证明从零到场或多环境稳定。未发布。 |
| 2026-12-17 | E03 后续，实验场吹箭、受击恢复与全 Boss 阶段汇报 / Arena darts, interruption recovery and boss report | [42 项打法与进度](docs/reports/boss_progress_20261217.md)、[战报](docs/reports/boss_trials.md#实验场吹箭与五杖--arena-darts-and-five-staves)、[现场回执](docs/reports/boss-20261217/guard.jsonl)、[覆盖](docs/reports/boss-20261217/coverage.md)。12 张新图，16 倍速，7 场通过，2 次死亡，3 场完成连战但猎犬被 Boss 击杀。118 首次通过后裔混合增援。124–129 同版五杖 160 弹，5 场通过，125 冬季三次受击中断后重新判断，实际施法 82 次。122 和 129 首伤后 24 秒放犬，均未亲自清犬。当前 173 项 Lua、166 项 Python 检查通过。累计 1089 场，531 次达到各自终点，27/42 有同配置四季通过记录，历史覆盖 274/396。 | E05 由 Claude 继续。下一步把天体仇灵的扑捕动作、新生成的三级机、拾取及实验场交付串起来。目前只完成原版源码和旧夹具核查，地面成品仍能过旧测试。继续补蟾蜍、暗影双战、不同增援时机和独立新世界验证。未发布。 |
| 2026-12-17 | E03 后续，天体仇灵捕获与原机交付 / Revenant capture and installation | [42 项进展](docs/reports/boss_progress_20261217.md)、[手册](docs/BOSS_COMBAT.md#天体仇灵--celestial-revenant)、[试验](docs/reports/boss_trials.md#天体仇灵捕获和交付--revenant-capture-and-delivery)、[13 份回执](docs/reports/boss-20261217/cores.jsonl)、[覆盖表](docs/reports/boss-20261217/coverage.md)。16 倍速新世界，11 次专场完成和 1 次直接拾取，1 次漏导装配字段未通过。C098 自动交外围、等原版生成、同一核心扑捕与新机拾回、交付和拉杆解锁，候选指令随后恢复。3–6 同配置四季，9–10 装配时亲手清犬，13 去掉夜间起点提灯。累计 1102 场，543 次达标，28/42 具备同配置四季记录，283/396 有历史通过。174 项 Lua 与 168 项 Python 通过，420 个组合可枚举，24 个不适用。 | E05 仍由 Claude 负责。仇灵试验从地板和前六台成品就绪开始，不含外海运输、装机后补给和连续后裔战。下一步优先排查两种蟾蜍的保温、砍树、携行补给与暗影双战，分开验证自然前置与独立世界重复性。未发布。 |
| 2026-12-17 | E03 后续，洞穴蟾蜍携行战 / Packed Toadstool routes | [阶段汇报与逐项打法](docs/reports/boss_progress_20261217.md)、[携行手册](docs/BOSS_COMBAT.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)、[31 场明细](docs/reports/boss_trials.md#蟾蜍洞穴随身补给--toadstool-cave-loadouts)、[回执](docs/reports/boss-20261217/caps.jsonl)。普通版 11 场均过，1、4、5、6 同配置四季，29、30 确认猎犬归属。悲惨版 18 春、19 夏、21 秋过，14 次撤退及 13–15 诊断错误均保留。新增背包、保暖、控睡、避圈与清树动作检查，批测两版采用 --cap-pack。累计 1133 场 557 次达标，29/42 同配置过四季，292/396 组合有通过。174 Lua 和 171 Python 通过，420 组合中 24 不适用。 | E05 继续由 Claude 负责。下一步处理悲惨版落石打断、冬季多轮强化树与斧耗，普通版缩减预算，补暗影连战。开局给定物资和洞口，未验证新档全自主或跨环境稳定性。仅本地，未发布。 |
| 2026-12-17 | E03/E04 资源限制与技能练习 / Melee practice and the Abomination exception | [42 个入口的打法](docs/reports/boss_progress_20261217.md)、[物资](docs/reports/boss_packing.md)、[本轮原版事件与四场实战](docs/reports/boss-melee-20261217/index.md)。只对暗影憎恶本体 shrouden 放行装有犬牙的嚎弹炮。禁用所有吹箭、回旋镖、远程攻击法杖、火药、火腺、亮茄炸弹。常规近战，保留瞬移、排箫和书。预览 420 组合，396 适用，只有憎恶单战 8 个组合预装 10 颗犬牙。冬季附身座狼和秋季洞穴巨虫分别击杀一次，春季女王和秋季憎恶阵亡，后者 10 发全中并切回剑。两次脚本异常已修复并复测，一次端口占用另列。175 Lua 和 175 Python 通过。旧配装胜场另列。 | 本条取代上条关于继续单杀蟾蜍的安排。普通和悲惨版都暂停击杀调试，批量实跑跳过，只保留砍树、躲招和近战回击。其他高难战优先学会动作，后续先看女王弹道与憎恶追踪。不得用远程库存补缺。预装犬牙未验证自主制造、装填或从第 1 天全程通关，暂无跨环境稳定结论。E05 由 Claude 负责，本地开发，不上传。Both Toadstool kill trials are on hold. Record skill execution and full clears separately. |
| 2026-12-17 | E05 战略规划器 S1 | 回退捕兔模块和兔子洞选址权重（用户指出不像真人玩法）。按用户确定的方向写出[战略规划器设计](docs/design/STRATEGY_PLANNER.md)：按天记账推演、投资决策、在家与出门的时间分配、boss 和主线准备度、圣所远征。实现 S1：`robot/ledger`、`wicker_strategy`、`playtest/strategy_check.py`，只记录预测。开发集试验：入冬受冻预测全部在 ±2 天内，断粮误差 2.9 天，理智偏晚（饥饿和黑夜的连锁未建模）。 | 下一项：S1 补理智连锁、采集冷启动和燃料采样，误差进 ±2 天后做 S2 投资决策。Boss 战仍由 Codex 负责。 |
| 2026-12-17 | E03/E04 近战四季复核与暗影竞技场 / Seasonal melee trials and shadow arena | [实战](docs/reports/boss-melee-20261217/index.md)、[19 场实战与 3 次异常回执](docs/reports/boss-melee-20261217/receipts.jsonl)、[42 项打法](docs/reports/boss_progress_20261217.md)、[物资](docs/reports/boss_packing.md)。累计 19 个不同种子，9 胜、2 撤、8 死。附身座狼和巨大洞穴蠕虫跨版本四季各至少一胜，巨虫混合场核对本人击杀和拾取。座狼混合场被猎犬介入，剩 131 血撤离。女王新增三路预判和藤蔓围困瞬移，憎恶新增避开减速区、追击绕行与光束预留。4 场各 10 颗犬牙全中憎恶本体并换剑，女王与憎恶均未通过。两种蟾蜍暂停击杀测试。Lua 175、Python 175 通过，归档补齐后另复核 3 项近战测试。预览 420 组合，24 不适用。 | Codex 战斗下一项查座狼混合场喷吐引发反咬、瞬移后回走的实战触发、女王连续定身和憎恶咬击接光束。新世界按相同版本、物资和插单条件独立复核，再验自然备战。E05 S1 仍按上一条交接推进。保留工坊 0.3.28。 |
| 2026-12-17 | E03/E04 近战武器核验与后续 18 次试验 / Melee weapon checks and 18 more trials | [逐场结果](docs/reports/boss-melee-20261217/field.md)及[打法](docs/BOSS_COMBAT.md)。新增 9 胜、5 死、4 退（含拉杆前物资超量）。两批共 37 个独立世界，18 胜、13 死、6 退，另 3 次启动异常。拾荒疯猪同版四季及裂隙后炮击场各过一次，后者敌方开炮 19 次，奶奶只用火腿棒。附身座狼补犬群避让、回圈重试和瞬移后吃派，4 胜均无外来伤害。战争瓦器人加换甲容量检查和步行引招，4 次打倒机体均死于后裔，最近剩 6558 血。嚎弹炮只许打暗影憎恶本体，禁止吹箭和爆炸物。批测核对服务器武器事件，旧回执单列。两种蟾蜍均未开战。Lua 175、Python 178 通过，42 × 10 预览，24 项不适用。 | Codex 继续 E03/E04，优先后裔、女王、憎恶的走位和近战窗口，控制瞬移消耗，保留蟾蜍三项动作练习，暂停其击杀测试。尚未验证从第 1 天自行备战或稳定性。Claude 的 E05 按原交接继续，不发布创意工坊。 |
| 2026-12-17 | E03/E04 首次近战击杀女王、后裔绕背与步行进掩体 / Queen killed and Scion footwork | [八次连战](docs/reports/boss-melee-20261217/arena/index.md)、[45 个独立世界的限武器覆盖](docs/reports/boss-melee-20261217/coverage.md)。第 98 场夏夜夹具只用亮茄剑，女王于 1313.03 秒死亡，1326.20 秒满血进入憎恶阶段。9 颗糖豆的回血均生效，38 个派吃完，憎恶剩 13582 时阵亡。新增扑击落点、反击范围、提前修甲及备用长袍。4 场机体均倒，后裔最好剩 3656 血。第 97 场 31 次双砸中背击，步行进掩体通过三次超新星。新增 7 死、1 退、1 次无空闲端口。Lua 175、Python 180 通过，预览 420 项，24 不适用，另 18 个蟾蜍组合暂停。 | Codex 继续 E03/E04，优先解决女王连战后半程无急救食物、扑击接定身、后裔后期裂隙与瞬移耗尽，复核双砸出剑跨状态取消。旧战果与限武器样本分开，未达稳定或自然路线验收。Claude 继续 E05，工坊停留 0.3.28。 |
| 2026-12-17 | E03/E04 藏影女王按形态换武器 / Queen stance changes | [打法](docs/BOSS_COMBAT.md#藏影女王的切换条件--shrouded-queen)与[四场战斗记录](docs/reports/boss-queen-modes-20261217/index.md)。开战查近战和远程，藤蔓形态拉开用阴郁回旋镖，安全时修镖，嚎弹炮备用并给憎恶留 10 颗犬牙。反射换剑，切换停射。夏夜女王 1673.73 秒倒地，投镖 431 次均有伤害，修镖 6 次。转场留派 20 份，憎恶剩 12328 血时阵亡。冬季备用短测 10 发全中。另两场超时、一次装弹断言失败。 | Lua 176、Python 182 通过，420 个组合预览，24 个不适用。后续连战上限 3200 秒，跟进被击退后避手和安全治疗，跨季稳定性待验。蟾蜍仅练习，E05 交接不变，未上传。 |
| 2026-12-17 | E03/E04 树精四季与憎恶近身反击 / Treeguards and Abomination | [后续 17 场](docs/reports/boss-live-20261217/index.md)、[现行武器规则](docs/reports/boss-live-20261217/coverage.md)。两种树精各通过四季及混合场。憎恶单战第 105 至 111 场均阵亡，最低剩 888 血。用实际减速时机躲钻地，避开冲刺手再治疗，锁拳后优先瞬移到背后约 6 单位。第 111 场冬季收拳时尝试反击，80 次瞬移中 39 次用于光束，阵亡时憎恶剩 1560 血。四杖仅供单战，女王连战装备不变。 | Lua 176、Python 183 通过。420 个组合预览，24 不适用，18 个蟾蜍场景暂停击杀。55 个世界覆盖 36/378 个组合，27 个至少通过一次。下一步减少同轮光束的重复瞬移，复验其他场景。自然备料、踩眼返程及跨季稳定性待验。E05 交接不变，未上传。 |
| 2026-12-17 | E03/E04 巨鹿保温和猎犬增援 / Deerclops warmth and hounds | [巨鹿 22 场与憎恶两场](docs/reports/boss-live-20261217/index.md)、[现行规则覆盖](docs/reports/boss-live-20261217/coverage.md)。普通巨鹿战用当前决斗校验干火荨麻叶。修复后同版十场均从满血独立击杀巨鹿，八场通过全部条件，两场猎犬死于巨鹿。提前迎击并在猎犬咬后短暂失去目标时维持原决斗，最新春雨混合和冬季增援场分别 98、115 秒全过。单列未核实的外来伤害。憎恶按光束阶段估算距离、钻地减速后缩短瞬移，第 112、113 场仍耗尽 80 次，未通过。 | Lua 176、Python 184 通过。420 组合预览，24 不适用，蟾蜍 18 组合仅练习。79 个独立世界试过 46/378 种组合，37 种至少通过一次。下一步沿用满血、伤害来源与最后一击记录复核蜘蛛女王、熊獾和麋鹿鹅，憎恶继续减少拳击与钻地耗杖。自然备战、同版多种子与连战待验。E05 交接不变，未上传。 |
| 2026-12-17 | E05 战略规划器 S2 第一版 | 新增 robot/investment.lua、wicker_strategy 议程、存粮/冬季燃料/暖石三个项目，wicker_settle 去石头区会挖会捡 | 单元 176/176；4 局+2 局试跑：存粮启动但存量为 0，产能不足，仍在 7–22 天死亡 | 食物产能投资：农田优先、肉丸、移栽浆果丛 |
| 2026-12-17 | E03/E04 产蛛、哈欠、缴械和低温 / Surface boss mechanics | [逐场动作](docs/reports/boss-live-20261217/field.md)、[复盘](docs/reports/boss-live-20261217/index.md)、[覆盖](docs/reports/boss-live-20261217/coverage.md)。蜘蛛女王十场，产蛛时命中 45 次并清掉 15 只新生蜘蛛。麋鹿鹅七场，40 次鸣叫前均空手。熊獾十场，冬春及混合场共 44 次哈欠时均免疫。另测冬夜曾累计冻伤 121 点，加入先防催眠后补温，冬夜与冬季黄昏各实吃三片干叶，均无冻伤。Lua 176、Python 187 通过。 | 预置战斗跨版本共 109 个独立世界，73/378 种组合实测，64 种至少通过一次。未验自然备料、雏鹅群和同版多种子稳定性。后续核对麋鹿鹅巢、雏鹅旋风和普通座狼追踪，保留终局连战工作及 E05 独立交接。两种蟾蜍暂停击杀，未上传。 |
| 2026-12-17 | E03/E04 普通座狼与带巢麋鹿鹅 / Marked Warg hunts and Mosslings | [逐场动作](docs/reports/boss-live-20261217/field.md)、[复盘](docs/reports/boss-live-20261217/index.md)、[覆盖](docs/reports/boss-live-20261217/coverage.md)。满血座狼十场全过，逐场本人命中 31 次，召唤猎犬亲杀 56/68。另有 12 场带巢专项，修复同级换甲循环、同巢识别、火腿棒与追击距离，最高亲杀 3 只，最新 2 只，整巢未过。Lua 176、Python 190 通过，清单及归档另复核 24 项，42×10 配置、24 不适用。 | 下一步验证雏鹅旋风闪避和固定避雷针附近的走位，普通座狼自然循迹与余犬另验。女王防近战可用阴郁回旋镖或嚎弹炮，憎恶本体仅嚎弹炮。蟾蜍暂停击杀，E05 交接不变，未上传。 |
| 2026-12-17 | E03/E04 带巢全清与农田刷王 / Mossling brood and farm spawns | [实战复盘](docs/reports/boss-live-20261217/index.md)、[逐场动作](docs/reports/boss-live-20261217/field.md)、[覆盖](docs/reports/boss-live-20261217/coverage.md)。母鹅战朝避雷针选路，雏鹅冲过后短步跟进，低血保留催眠撤退。整巢跨版 15/32，最新同版七个春季场景各过一次，35 只雏鹅亲杀，停转窗口命中 264/308。果蝇王标准十场和农田两场通过，核对第 15 株刷王、掉果和重置。Lua 176、Python 194 通过，41 个原版图鉴目标、42×10 配置、24 个不适用。 | 标准场景 93/378 实测、84 种至少过一次。仍预置装备、巢、避雷针和作物生长。后续验证自然前置、同场景多种子、手杖误击及憎恶躲拳省瞬移。女王防近战允许阴郁回旋镖或嚎弹炮，防远程切剑，换形停手。两种蟾蜍暂停击杀，E05 独立交接不变，未上传。 |
| 2026-12-17 | E05 S2 打蜘蛛 + 第一年投资清单 | 投资清单写进设计文档 3.1；新增 wicker_spider_hunt（选项 spider_hunt）、议程 hunt；调查在建家后持续 | 单元 176/176；4 局试跑未打成，卡在做不出木甲/长矛 | 通用的“为制作而收集”能力，再做木甲/长矛 |
| 2026-12-18 | E05 S2 为做东西收集材料 | 新增 robot/craft_goal、wicker_craft_goal（选项 craft_goal），议程 goals；目标和建家原料对烧火锁定；议程目标进入采集准入；需要木炭时先烧孤立树；打蜘蛛等待保持任务并写出巢状态 | 单元 178/178；4 次试跑野外每局都做出长矛和木甲并走到巢边；巢处于引擎休眠（asleep=true），未打成；wild 第 21–23 天入冬死亡，fresh-dev 第 8 天饿死 | 用户决定是否唤醒她周围的实体；炼金引擎与暖石；食物产能 |
| 2026-12-18 | E05 她是真实玩家：周围世界保持唤醒 | wicker_pig_presence 推广到 40 格内全部实体，静止实体就地唤醒；spider_hunt 改传守卫函数 | 单元 178/178；20261218-022040-j2jmtgou：巢醒、真正开打、捡到怪物肉；wild 第 15/18 天饿死（生吃怪物肉、暗影怪），fresh-dev 第 8 天饿死 | 烹饪怪物肉、理智、食物产能 |
| 2026-12-17 | E03/E04 蚁狮交石、夜间风沙与解冻增援 / Antlion tribute and interruptions | [战报](docs/reports/boss-live-20261217/index.md#蚁狮--antlion)、[逐场记录](docs/reports/boss-live-20261217/field.md)、[总覆盖](docs/reports/boss-live-20261217/coverage.md)。标记地皮后装备身甲，交一块极冷暖石，自留一块。发光浆果配护目镜、冷饮、冻结时先应对猎犬。直接战 11/13，夏季交石 5/10。Lua 176、Python 198 全过。41 个原版巨兽、42 个入口、420 个场景组合，排除 24 个不适用和 18 个蟾蜍练习。 | 夏季专项五种开局跨版本各过一次。待同版多种子复验，尤其咬完丢目标、沙墙内火灾、极热石及自主备料到场。现行规则下女王到憎恶未连胜。两种蟾蜍只练砍树、躲招和近战。E05 接续上行制作收集，未上传。 |
| 2026-12-18 | E03/E04 盒中泰拉 / Terrarium orders | [逐场动作](docs/reports/boss-live-20261217/field.md)、[召唤与回场](docs/reports/boss-live-20261217/index.md#盒中泰拉--terrarium)、[总覆盖](docs/reports/boss-live-20261217/coverage.md)。附魔书指向单个盒子，原版交易、启动、核对回场和归属。恐怖之眼 11/13，十种场景各通过，混合场两夜命中 72 和 14 次。双子标准场 0/8，黄昏处理近身雏眼，开盒后等待入夜。[两夜短测](docs/reports/boss-terrarium-recall-20261218/trials.txt)等 188.53 秒未丢单，次夜命中 13 次，880 秒超时。Lua 177 和 Python 202 通过，41 个巨兽、42 个入口，420 个组合。 | 现行规则下 115/378 种实测，104 种至少过一次。预置盒子与物资、夹具次日重发指令。后续补双子回程寻路、短夜安全输出和自然备料。女王防近战用阴郁回旋镖，备用嚎弹炮，反射时切剑。憎恶未连胜。两种蟾蜍暂停击杀，E05 工作独立，未上传。 |
| 2026-12-18 | E03/E04 单次下单跨夜讨伐 / Single-order Terrarium hunts | [专项](docs/reports/boss-terrarium-recall-20261218/index.md)、[逐次补给](docs/reports/boss-live-20261217/field.md#跨夜讨伐--single-order-hunts)、[标准场复盘](docs/reports/boss-live-20261217/index.md#单次下单跨夜讨伐--single-order-hunts)。保留一次召唤，新增一次下单后自主回盒、清雏眼、照顾体温、再启动和确认原目标。恐怖之眼冬季首测冻死，第二场胜但受冻 48 点。增加季节食物后，首夜 4 段专项同版四季各次夜击杀一次，无温度伤害。标准场 12/14。Lua 177、Python 205 通过，清单及覆盖表复核一致。 | 双子 0/9，最近一单四夜命中 83、20、22、13 次，变形连冲后被雏眼围攻死亡。下一步处理双线冲锋与治疗时机。夏季普通眼 6 份冷饮已用完，需多种子复测。仍预置物资、盒子和位置，未测自然准备和读档续战。标准覆盖 115/378，104 种过一次。蟾蜍仍仅练动作，E05 另行推进，未上传。 |
| 2026-12-18 | E10 外部顾问接口 / Adviser interface | [设计与用法](docs/design/AGENT_INTERFACE.md)。`robot/brief`、`robot/advice`、`wicker_agent`，`wicker_strategy.Compose` 叠加议程，配置项 `agent` 默认关。参考客户端 `tools/wicker_adviser.py`。修正 `robot/atlas` 的淘汰顺序。Lua 182 全过，`playtest/agent_world.py` 隔离专服 12 项全过。战斗模块未改动。 | 模型调用循环未实际运行。聊天转指令只有单测。架构扫描的 5 条旧报错都在战斗文件，未处理。Python 全量 213 项里 `test_field_mechanics`、`test_melee_rules` 两项失败，是 Boss 战报与试验数据不同步，与本项无关。下一步见 E10 的后续，或回到 E05、E07。 |
| 2026-12-18 | E11 主线节点的通用交互原语 / Mission step primitives | [报告](docs/reports/mission_steps_041.md)。`robot/steps`、`robot/mission_steps`、`wicker_mission_steps`，技能 `mission_step` 双登记；`Mission.Focus` / `Carry` 让组节点下钻；任务层事实新增离家环视和位置记忆。8 个节点填了步骤。Lua 183 全过，`playtest/steps_world.py` 隔离专服 10 项全过（C010 修复月亮石由原版 REPAIR 完成并经判据确认）。战斗文件未改动，未提交，未上传。 | 只有 C010 实机执行过，其余 7 个节点和 GIVE、ACTIVATE、PICK、PICKUP、取物、退避只有单测；月亮石和月岩由夹具放置；未测读档续做、洞穴和长局。189 个节点仍是 `unassigned`，月线自主推进会停在 C004，下一步是 `travel` 和 `craft` 原语。架构扫描的 5 条旧报错未处理。 |
| 2026-12-18 | E11 第二批：旅行、制作、做工 / Mission steps, second batch | [报告](docs/reports/mission_steps_041.md)。新增 `travel`（搭采荧光果行程去洞穴一趟，`wicker_bulb_expedition` 和 `robot/goals` 各有就地小改）、`craft`（走到科技站旁再交给 `wicker_knowledge`）、`work`。步骤节点 8 → 21。新增 `playtest/unit/mission_steps_more.lua`、`playtest/mission_trip_world.py`、`playtest/fixtures/steps_craft.lua`，`playtest/steps_world.py` 增加 `--case craft`。Lua 186 全过；双分片专服 11 项全过（C004 旅行：下洞、带回事实、未完成则退避并重试）；单分片专服 10 项全过（制作原语，测试步骤）。战斗文件未改动，未提交，未上传。 | C004 判据成立的结局只有单测（测试世界的洞口离平原太远）。洞穴深处的 6 个节点有数据但洞里不执行步骤，月线停在 C005，下一步是让通用大脑在洞里运行。`craft` 实机用的是测试步骤；`work` 只有单测。`deploy`、`build`、`wait` 没做。架构扫描的 5 条旧报错未处理。**发现一个不属于本项的问题**：洞里有环境光的房间里，生存模块收矿工帽和行程戴矿工帽会无限交替，第二次双分片运行因此卡死（[报告“第二批证据”](docs/reports/mission_steps_041.md)）。 |
| 2026-12-19 | E05 卡死、黄昏和理智 / Stalls, dusk and sanity | [报告第 9 节](docs/reports/SURVIVAL_TRIALS.md#9-e05-第三轮卡死黄昏和理智--e05-third-pass-stalls-dusk-and-sanity)。改动：`wicker_long_route`、`wicker_land_navigation`（走不通的路线步记入避让）、`wicker_retreat`（回家无进展 20 秒放手）、`wicker_roasting`、`wicker_meals`（有火先烤怪物肉）、`wicker_decision`、`robot/tasks`（不紧急的饥饿不压理智恢复）、`robot/planning`（保留的家务可继续）、`wicker_foraging`、`wicker_field_trip`、`robot/observation`、`wicker_recorder`（黄昏觅食与存粮、去见过的食物点、`forageBlocked` 原因）、`robot/task_inputs`（E11 旅行步骤等口粮时的崩溃）。新增单测 `sanity_under_hunger`、`held_chore_need`、`task_inputs_rations`，扩充 `long_route`、`retreat_routes`、`campfire_meals`、`home_foraging`。Lua 187 全过。开发集 `20261219-180644-s1swn87d`：fresh-dev 10.1 / 10.1 / 8.7 天，wild-dev 20.2 / 13.1 / 20.4 天。战斗文件未改动，未提交，未上传。 | 没有一局接近 100 天。wild-dev 没有改善，每个配置只有三份，1–2 天的差别不算结论。`Nav.Plan` 里的避让与失败计数只有路线层单测，靠试跑日志确认（同一路线不再反复出现）。架构扫描仍是战斗文件里的 5 条旧报错。验收集没有跑。下一步：陷阱或锅料理补食物产能，稳定的理智来源，白天不蹲蜘蛛巢，月线旅行步骤等有基地和存粮后再出发。 |
| 2026-12-19 | E05 优先开发通用资源规划 / Shared resource planning | 用户调整顺序，新增 [R01–R10](#e05-resources)，优先于下一轮食物、理智和旅行调参。R01、R02 已接正式观察、制作和资源决策路径。新增两份用例。采矿保留所需产物，完工刷新现场，近处预期需求参与拾取，出行查工具，拾取拒绝原因送任务退避。Lua 5.1 语法与差异空白检查通过。架构扫描仍有原战斗相关五项，新增循环依赖已解除。 | R03 已接普通制作动作令牌与确认、取消释放，下一项继续 R03 的接单抢占、同产品归属与中断恢复审计。R04–R09 未完成。尚未运行单测、模拟、游戏或验收集，未证明捡金、建家或存活天数改善。E05 未完成，未提交、未上传。 |
| 2026-12-19 | E05 通用资源规划 R03–R06 / Resource planning | R03–R05 已接入，R06 已接工作点复查和拾取净增。见[分项证据](#e05-resources)。24 份 Lua 文件语法与差异空白检查通过，架构扫描仍报原战斗五项。 | 从 R06 继续，随后补齐 R07–R09 再集中验收。未跑单测、模拟、游戏、生存试验或验收集，未证明建家速度或生存改善。E05 未完成，未提交、未上传。 |
| 2026-12-19 | E05 资源交付与出行 / Delivery and trip planning | R06、R07 已接入，R08 部分接入，见[分项证据](#e05-resources)。514 份 Lua 文件语法及差异空白检查通过，架构扫描仍报战斗五项。 | 继续 R08，再做 R09。未跑单测、模拟、游戏或生存验收，尚无建家速度或存活改善证据。未提交、未上传。 |
| 2026-12-19 | E05 失败归因及消费审计 / Outcomes and consumers | R08、R09 已接入，见[审计](docs/reports/resource_consumers.md)。516 份 Lua 语法、差异空白通过，架构仍报五项。 | 下一项 R10，先集中回归。尚无新生存结论，未提交、未上传。 |
| 2026-12-19 | E05 R10 首轮回归 / First regression pass | Lua 194/194、Python 214/214，架构仍有五项旧报错。修复重访与砍树交替空跑，[隔离资源专项](docs/reports/resource_consumers.md#r10)第三轮通过。火坑期顺拾金块、补石后两次原版建造专项通过。 | 继续 R10，优先验证自然矿源、工具争料、插单和部分交付等场景，再做开发集对照。尚未验证自然开局科学机器首次建成时间或百日生存。未提交、未上传。 |
| 2026-12-19 | E05 R10 独立生存 / Solo survival | [首批](docs/reports/SURVIVAL_TRIALS.md#solo-100) 18.78 / 19.27 天，均死于恐怖尖喙。第二批第 7 / 8 天建成科学机器，存活 21.32 / 21.19 天，均冻死。Lua 194/194、Python 216/216，架构仍报战斗五项。 | 试验已暂停。冬季燃料、食物、理智及后续改动尚需实测。未跑验收集，E05 未完成，未上传。 |
| 2026-12-19 | 独立仿真环境 / Native simulation | [原版单步接口和实测](playtest/DST_SIM.md)。仅在开发集 wild-dev 地表测量。128× 单世界 7,200 步均值 444 µs，双世界同步约 3,687 步/秒。未改机器人逻辑。 | 仿真侧继续核验长程状态、动作覆盖和效率。与 E05 R10 独立，不改变上行的模组开发顺序。 |
| 2026-12-19 | 独立仿真加速 / Native stepping | [异步单步环境](playtest/DST_SIM.md)。800 对观测一致，地表自然死亡、冷重置和异步加载已实测。单世界 7,200 步均值 376 µs。17 世界 102,000 次表格 Q 更新，热态 19,231/s，含启动退出 2,710/s。 | 尚缺多场景与双分片一致性、长程吞吐及另一台设备实测。未修改模组或调整 E05。 |
| 2026-12-19 | 仿真双分片 / Linked native shards | [接口与验证](playtest/DST_SIM.md)。双分片逐步检查连接、各自 tick 增量和序号，支持选择出生分片、制作及场景动作。四季开发存档及洞穴死亡重置通过，原版交互 1,524 步。地表与双分片 7,200 步均值分别 314.5 和 390.8 µs。9 组双分片在线 Q 更新 54,000 次。 | 待验证在途跨洞口迁移、更多真实交互、持续吞吐和其他设备。独立于模组开发，不调整 E05。 |
| 2026-12-19 | 跨分片训练 / Portal training | [单步接口与实测](playtest/DST_SIM.md)。1×、128×、256× 各往返两次，采集后背包一致，耗时分别为 859、844、844 tick。4 世界 8 局自然死亡，含冷启动重置退出 74,342 次表格更新，2,516/s。 | 仍需验证更多场景和跨设备性能，离线角色存档转发有别于真人联网迁移。独立于 E05。 |
| 2026-12-19 | 仿真传输 / Observation transport | [单步解码对照](playtest/DST_SIM.md)。两轮各 800 帧同一观测双解码一致。17 世界交错 108,800 步，20,205 至 20,331 步/秒，差距小于组间波动。独立表格 Q 更新 102,000 次，热态 19,451/s。 | 解码占比小，后续优先量化原版更新及观测构造开销。尚缺跨设备验证。独立于 E05。 |
| 2026-12-19 | 单步调度 / Native tick profiling | [分项及交替对照](playtest/DST_SIM.md)。复用原版周期任务、实体观测行，直接写引擎日志。各 7,200 步，均值 312.48 → 302.55 µs，P95 不变。1,523 步实体逐项对照、双分片交互、迁移、死亡和重置通过。 | 原版世界更新和移动约 215 µs，尚需更广场景、持续训练及其他设备验证。独立于 E05。 |
| 2026-12-19 | 昼夜控速与重置 / Phase timing and resets | [修正后实测](playtest/DST_SIM.md)。固定倍率下黄昏通知推迟，改为边界降速。常速与修正 128、512 倍均在 tick 3234 收到通知。地表 7,200 步 357.26 µs，六局单活跃世界加三份预加载，端到端 724 → 1,699 更新/秒。 | 尚需洞穴端时钟与其他网络事件、多场景及其他设备验证。独立于 E05。 |
| 2026-12-20 | 双分片时钟 / Linked clock observations | [时钟字段及吞吐](playtest/DST_SIM.md)。地表与洞穴分别保留本地阶段、时钟阶段和当天进度。17 地表与 9 组双分片共 228,800 步，所有地表在 3234/8634 帧收到黄昏和入夜通知，洞穴落后 0–4 帧。春季往返两次与 800 帧编码验证通过。 | 洞穴通知存在原版网络延迟，其他事件及跨设备仍待核验。与 E05 独立。 |
| 2026-12-20 | 神经网络训练基准 / Neural training benchmark | [张量输入和实测](playtest/DST_SIM.md)。每原生 tick 推理一次，Adam 每 256 样本及末批更新。17 地表 102,000 条样本、399 次更新、14,636 步/秒，9 组双分片 79,200 条样本、310 次更新、5,513 步/秒。6,000 帧同一网络 CPU 推理选项对照通过。 | 只衡量小型网络的移动采集吞吐，尚需其他设备及更多游戏状态验证。与 E05 独立。 |
| 2026-12-20 | 跨设备仿真 / Portable benchmark | [测试包](playtest/DST_PORTABLE.md)。Mac 解压版完成时钟、过夜、推理一致性、单步、CPU 与 MPS 六项，7,200 步均值 359.48 µs。Linux 私有目录与 FIFO 用测试文件核对。 | 尚无实际 Linux 专服和 RTX 4090 数据。与 E05 独立。 |
| 2026-12-20 | 训练接口 / Gymnasium | [单环境和向量环境](playtest/DST_SIM.md)。修正死亡掉落后空背包编码，检查器通过。300 步截断、双世界 18,551 个真实动作与局部重置、9,296 步神经训练到死亡通过。解压版每步均值 395 µs。 | 仍须扩展游戏交互覆盖并对照其他设备。独立于 E05。 |
| 2026-12-20 | 仿真停顿保护 / Simulation pacing | [v10 实测](playtest/DST_SIM.md)。解压包地表单步 385.95 µs，180 ms 停顿下 18 次地表事件均对齐，关联洞穴过夜及春季往返两次通过。 | 其他事件、洞穴同步及 4090 主机未全面验证。独立于 E05。 |
| 2026-12-21 | 用户调整执行方式，新增生存收敛线 SV0–SV4 | 写入[生存收敛线](#convergence)：五本账和门槛初值、运行范围和冻结清单、SV0–SV4 的退出标准、六条修改规则。依据是第二批独立生存 `20261219-225718-4cb4u67j` 两局的日志分析，没有重跑。影响：(1) SV3 通过前冻结任务层自主推进和自主开启 Boss 战，Boss 夹具研究不受限；(2) E05 的下一项由 R10 改为 SV0，R10 原文保留；(3) 生存线上的测量节奏替代执行与交接第 4 条，其他开发线不变。只更新计划，没有改代码。 | 门槛都是初值，SV0 量出基线后调整一次再冻结。本机 AGENTS.md 的“当前开发顺序”已按用户确认同步到本节。下一项 SV0。 |
| 2026-12-21 | Claude · 文档一致性核对和修正 | 用户确认百日验收期间主线冻结。计划单：文首只留一个当前项（SV0）；收敛线的账户和安全线改为引用[战略规划器设计](docs/design/STRATEGY_PLANNER.md)，新增[编号对应和规则关系](#other-numbering)；执行与交接新增分工与认领。设计文档：更新实现状态，S5 改为主线冻结，第一年清单里的远古和月岛标为 SV4 之后。本机 AGENTS.md 改为通用指引并去掉过期的 0.4.0 测试限制；新增本机 CLAUDE.md 引用它。docs/README.md 更新生存报告的描述。只改文档。 | 待用户确定：R01–R10、独立仿真和 SV0–SV4 的负责人；是否改成各自小步提交；测试端口 11000–11018 和 training/runs 在 agent 之间怎么分。计划单标题 0.4.1、版本表把 E05 放在 0.4.2、modinfo 为 0.4.0，三处未动。下一项 SV0。 |
| 2026-12-21 | Claude · 分工改为不绑定 agent | 用户确定不按 agent 固定分工，约束写进流程。[分工与认领](#分工与认领--ownership-and-claiming)改为工作线表（无负责人）加六步会话流程：开工、认领、开发、自检、交付、停下来问用户。执行规则第 1 条和本机 AGENTS.md 同步。只改文档，未运行测试。 | 上一行的待定项就此关闭：负责人不再指定；提交方式不变（用户要求时才提交）；测试端口由 `playtest/train.py` 加锁分配，流程第 4 步覆盖其余启动方式。两天失效的认领期限是初值。版本号三处不一致仍未处理。下一项 SV0，未认领。 |
| 2026-12-21 | Claude · 用户调整方向，自主主线暂停 | 用户决定不再追求自主推进主线和自主打通全部 Boss，理由是逐节点写代码没有延展性和迁移性、资产重。新方向：家务做好，接入已有战斗系统和战斗辅助，平时维护家务，控制服务器算力和内存。文首已注明，生存收敛线和终局路线的自主部分暂停。只改了文首和本行，各节正文未动。本机 AGENTS.md 同步了一句。 | 当前项为空。新范围细项待用户确认后重排本单；独立生存百日是否仍是目标未确认。清点（未运行游戏）：模组 325 个 Lua 文件、约 8.1 万行，其中战斗 41 个文件 1.7 万行，`robot/guide_index.lua` 单文件 375 KB；`modinfo` 里没有关闭任务线、战略层和 Boss 承诺的选项。 |
| 2026-12-21 | Claude · 用户确认范围，重排计划 | 用户确认：家务、玩家触发的战斗和战斗辅助、低占用；独立生存 100 天仍是目标，用来证明她能长期守住家。计划单：文首重写；[生存收敛线](#convergence)恢复为 SV0–SV3，新增“家”这本账、SV0 的守家事件清单，上门的猎犬、季节 Boss 和野火列入范围，SV4 不再执行；新增[陪伴线](#companion) C1–C3；终局路线的自主部分标为不再执行；工作线表同步。本机 AGENTS.md 和战略规划器设计同步。只改文档，未运行测试。 | 当前项 SV0 和 C1，均未认领。“家”的门槛（2 天内恢复、百日时设施齐全）是我定的初值，SV0 之后由用户确认。C1 的占用上限待基线出来后由用户定。用户的范围清单里有一项没说完，可能不完整。版本号三处不一致仍未处理。 |
| 2026-12-21 | Claude · 守家门槛、按需加载和仿真工具 | 用户更正三点。一，野火和巨鹿的损失可以完全避免：“家”的门槛改为 0，新增[守家做法](#home-defense)（灭火器保持工作；巨鹿来袭前在家外备好战场），配方和计时器取自游戏源码。二，C1 默认关闭，各 Boss 打法和战斗手册到需要战斗时才加载。三，本机的原版引擎仿真是开发工具，撤销“暂停”，SV0 新增第 7 项让它加载机器人模组。只改文档，未运行测试。 | 静态阅读发现的缺口：没有制作灭火器和获取齿轮的代码；没有提前准备战场的代码；仿真环境不加载机器人模组。当前项仍是 SV0 和 C1，均未认领。 |
| 2026-12-21 | Claude · 试验世界关闭野火 | 用户确定关闭野火，理由是摆放建筑一般不是玩家希望机器人自己做的事，重心放在家务和战斗系统。计划单：[守家做法](#home-defense)的野火一行改为关闭，“家”的门槛和 SV3 出口去掉野火和灭火器条件，SV0 新增第 8 项。查了游戏源码：野火概率在世界加载时被缓存，必须在加载前通过世界设置生效。只改文档，未改代码，未运行测试。 | 关闭野火的设置还没有实现。家园模板加灭火器是可选项。从零开局时她仍然自己建火坑、箱子、锅等基础设施，这一点没有改。当前项仍是 SV0 和 C1，均未认领。 |
| 2026-12-21 | Claude · 灭火器开启时机 | 用户确定：灭火器在入夏前和火狗来袭前开启即可。计划单[守家做法](#home-defense)改为：灭火器由玩家或测试模板放好，她负责按时开启和添燃料；“家”的门槛恢复为野火和火狗零损失；SV0 第 8 项改为在试验里提供灭火器；SV1 下加一条修改开启时机的家务。查了源码：火狗只出现在夏、秋的猎犬波次里，第 15 天起才有概率；现有代码只在入夏后才开灭火器。只改文档。 | 上一行的“试验世界关闭野火”已作废：野火保持原版默认、靠灭火器防，用户已确认。“波次结束后关回待机”是我补的。当前项仍是 SV0 和 C1，均未认领。 |
| 2026-12-21 | Claude · 开发时用 DST Gym 做并行独立测试 | 用户规定：以后开发模组时用 DST Gym 开并行世界跑独立测试。Codex 当天交付 v11（并行加载模组）。写入会话流程第 4 步、修改规则第 6 条、SV0 第 7 项和工作线表，本机 AGENTS.md 同步。Claude 复跑一批：2 个世界各 1800 帧，home 模式，128 倍速，两个世界均通过，用时 14.2 秒，端口 11016 和 11013，结果在 DST Gym 的 `build/v11-tests/20261221-222728-4ppdraqp`。 | 未验证：野外从零开局能否在 DST Gym 里跑完整流程、加速后决策与常速是否一致、百日长度。Codex 报告的 4 世界 3600 帧结果我没有复跑。当前项仍是 SV0 和 C1，均未认领。 |
| 2026-12-22 | Codex · C1.1 总开关 | 基于已有未提交计划追加。modinfo/modmain、wicker_autonomy、brain、boss_commitment/candidates、stock/resources、bulb_expedition、worker_dispatch、robot/knowledge、observation；默认不注册主线来源，保留战略账、喂鸟顺序和持书下洞。unit/companion、planner_040、bulb_expedition 覆盖开关。Lua 5.1 语法通过，单测 196 过，余下旧下洞用例区分默认与开启后单独通过。V13 build/v13/20261222-162143-{g83zkxp1,e_ownmbs,6e5289w6} 三局各 3600 步 OK，完成 19/20/18，22 和 33 各一次农务失败与 120412 原记录相同。 | architecture_scan 与 f2b786b 同报三组循环、toad 饥饿常量和 wag_supply 未分类，范围外未改。未验跨分片返回、实机指令与性能。下一项 C1.2。 |
| 2026-12-22 | Codex · C1.2 按需加载 | survival、brightshade、combat_duel/gear/response/twins/worm、boss_candidates、retreat、commitment_live、robot/observation；空闲不查单挑开场，双子撤离只读已有遭遇，专用打法延后导入。unit/companion 在首次进食决策、无敌人的火情和巨鹿资料查询前后查加载表。luac5.1、197/197、diff --check 通过。V13 20261222-162938-{1b2gh_42,0r59lw14,g8b85ztx} 各 3600 步，种子 44/55/66 完成 21/20/19，后两局各一次取水壶失败。 | 架构扫描同上。未跑 Boss 全套，下一项 C1.3 测性能、核对生存与指令。 |
| 2026-12-22 | Codex SV · SV0.2 日报 | 用户授权共享已有改动的计划单，仅登记 SV 和交接。范围开关沿用 C1.1，未碰 C1–C3。trial_report.py --daily [--json]、survival_daily.py、training/observe.lua、test_survival_daily.py。原生事件、逐帧暴露和黄昏库存；修复累计伤害重复。luac5.1、23 项 Python、diff --check 通过。20261222-163656-rz9gobfp wild-dev 单人 1 日吃进/消耗 37.50/74.22，理智 −22.40，无光 1 帧，黄昏 1.4 晚。旧批次 225718 两局回读标 sampled。 | 家账待 SV0.6，未验十日；只改测试工具。下一项 SV0.3。 |
| 2026-12-22 | Codex · 用户授权并行编辑计划单 | DEVELOPMENT_PLAN.md 和 AGENTS.md 同步。仅编辑本线计划项、追加本人交接，其他文件互斥。保留 SV 项和交接。 | 解除 C1.3 交接冲突，未改范围和门槛。 |
| 2026-12-22 | Codex · C1.3 性能与回归 | wicker_performance.lua、unit/companion_perf.lua、companion_baseline.py、docs/reports/companion_c1.md。luac5.1、198/198、V13 20261222-163051-{c6g0gi_o,ytwkmbig,fd8h7z6h} 三局各 3600 步完成 24/25/20 项、0 失败。改前、关、开三组配对各 3601 点一致，指令回执一致，默认关时不加载主线和 Boss 打法，家园/野外/指令 p95 为 30.37/2.59/25.41 ms。 | 用户未设上限。未验联机、跨分片、长期生存。下一项 C2。 |
| 2026-12-22 | Codex SV · SV0.3 死亡场景库 | train.py、death_scenarios.py、test_death_scenarios.py、training/deaths.json。四份开发集死前黎明双分片存档按摘要固定，按场景名独立启动；通过须活过原死亡日且对应暴露为零。修复第一次 qbc939ox 观察变量未声明，sv0-replay-_g9pxxy6 四份均加载、无服务错误，黑暗过，饥饿与寒冷均先饿死（食物/目标/存粮不足），暗影重入疯狂（理智/仲裁/恢复过晚）。36 测试、--check、diff --check 通过。 | SV2 场景未过。SV0.4 先补基线所需的家账采样和定家后灭火器试验条件，后续分别在 .6 和 .8 交付。 |
| 2026-12-22 | Codex · C2 入口和恢复 | wicker_boss_commitment.lua、unit/companion_orders.lua、champion_world.py、fixtures/champion.lua、docs/reports/companion_c2.md。来源标记、关开关释放旧远征、接回备战，坚守与讨伐保留。luac、py_compile、199/199、V13 111/122/133 各 3600 tick 0 失败，隔离存档重启已确认释放。 | 座狼与眼球两版都赢。双子、蚁狮对照待完成，C2 不勾。范围外观察到旧版座狼日志 RECORDER stack overflow，仅记录。 |
| 2026-12-22 | Codex SV · SV0.4 五份十日基线 | sv_baseline.py、train.py、training/observe.lua 与 sv_home.lua、survival_daily.py 及 test_survival_daily.py、docs/reports/sv0_baseline.md。sv0-20261222-164247-xk46i5_3 固定 c022a4c，五份各 10 完整日，哈希、单人连续性、50 日收支、luac5.1 和 39 测试通过。定家后各放待机灭火器 1 台，默认野火。第 10 日存粮 0.125–1.75 天，摄入比 0.941–0.951，上限约 1.001，原门槛 1.3 不可持续。 | 未改门槛，进 SV1 前须用户裁定。03 定居前野外 terrariumchest 烧毁只记录。V13 pair-jlodkgvv 常速/去等待 3601 点一致，未验 128 倍与完整六账。下一项 SV0.5。 |
| 2026-12-22 | Codex SV · SV0.5 规则清单 | playtest/sv_rules.py、docs/reports/sv0_rules.md。52 个文件按位置计数，工作区 2892，c022a4c 为 2891。差额为开工前 C1.2 的 spiderqueen 条件，SV 修改 0。py_compile、逐项核对 7 个可燃物、两树差异定位通过。 | 词法清单不证明语义穷尽。下一项 SV0.6。 |
| 2026-12-22 | Codex SV · SV0.6 守家事件与采样 | docs/reports/sv0_home.md、守家做法表，依据隔离版 scripts.zip ac1addac。补春鹅、蚁狮、熊獾，核对特殊狗概率的提前返回。sv_home.lua 语法通过，五局 2509 个定居后样本均有待机灭火器、未覆盖点 0。 | 尚无冬夏事件实测。地陷按联网客户端选取，零客户端缺席不能计成功。下一项 SV0.7。 |
| 2026-12-22 | Codex · C2 交付 | 同上 C2 文件。隔离版 build 768736，四组改前改后结果一致。座狼、恐怖之眼、交石蚁狮均胜，双子均原单四夜击杀一只后 1900 秒超时，未证明双杀。基线双子首次端口占用，换端口重跑。 | 详细种子、配置、原版属性和夹具条件见 companion_c2.md。认领 C3，先核对全部 42 入口。 |
| 2026-12-22 | Codex · C3 清单 | docs/reports/companion_c3.md。按玩家承受仇恨时的范围、落点、技能对象和战斗绑定条件逐项初筛。Python 与 boss_suite.CASES 做集合、长度比对，42/42，含 scion。 | 12 个地表打法候选待实测，30 个列明退回通用跟打的原因。未把候选记为通过。 |
| 2026-12-22 | Codex SV · SV0.7 首夜复现 | playtest/sv_gym.py、training/sv_gym.lua、docs/reports/sv0_gym.md。V13 普通 forage 未批火把首夜死于黑暗。按用户许可隔离回放批准一把，原版制作、装备、收起，HP 125，仍有 3 帧无光。Lua 语法、Python 编译和独立试验拒绝代批检查通过。 | 常速独立角色对照后台运行。AGENTS 指定 V13 只支持原速时钟，128 倍未验。等待时做 SV0.8。 |
| 2026-12-22 | Codex SV · SV0.8 试验灭火器 | wicker_home_layout.lua、wicker_test_home.lua、playtest/unit/sv_home.lua、docs/reports/sv0_home.md。新模板 4 台待机，85 点及四块田最远 14.5。独立试验定家后各 1 台。Lua 语法通过，单测 201/201，规则 2892 不变。V13 11/22/33 各 3600 步 OK，批次 165934，均证实 4 台。 | 种子 11 取浇水壶目标变化失败一次，范围外仅记录。未测防火、读档。回 SV0.7 核对常速对照。 |
| 2026-12-22 | Codex · C3 协战分派及首次实战 | wicker_combat{,_assist,_targets,_duel,_response}.lua、wicker_player_orders.lua、playtest/companion_assist.py、fixtures 与 unit 的 companion_assist.lua、companion_c3.md。12 个专用打法和通用龙蝇均有威尔逊参战、原版命中和撤单回执。蚁狮首测超时，修复沙刺识别后通过。 | luac、py_compile、201/201。V13 种子 144/155/166 各 3600 tick，0/0/1 失败。166 取水回程被池塘阻挡、部分场次 RECORDER 栈溢出仅记录。继续验证另一种指令下持续协战。 |
| 2026-12-22 | Codex SV · SV0 待裁定 | V13 两侧固定 scale=1，去等待对照 sv-pair-4yp3n8nd 同种子 73433 的 10801 观测、72 消息、67 事件一致，实测 18.42 倍。旧 SV0.7 的 128 倍与当前指定 V13 不兼容。另见 SV0.4，五份初始 149.375/150，十日消耗至少 738.906，实际摄入比最高约 1.00085。含安全存粮变化的净供给比实测 0.964–1.120。 | 请用户决定是否以 V13 常速和去等待逐帧对照替代旧 128 倍要求，是否将 1.3 用于首十日含安全库存变化的净供给比，随后维持三天库存且全程不挨饿。门槛未改，不进入 SV1。独立召唤对照和定居验证在后台。 |
| 2026-12-22 | Codex SV · 用户裁定 | 用户回复以 V14 为准（更正 V15），本线按 V14 常速与去等待逐帧核对，取代 SV0.7 旧 128 倍。V14 保持原版 1 倍时钟。AGENTS 与通用自检所列 V13 已执行，后续本线按用户最新指示，其他线不变。 | 用户批准 SV0 后的食物口径调整。首十日（实际摄入＋安全存粮净增量）÷实际消耗 ≥ 1.3，第 10 天起每日末安全存粮 ≥ 3 天，全程不挨饿。五份历史供给比均未过，不追认。 |
| 2026-12-22 | Codex SV · SV0.7 版本切换 | playtest/sv_gym.py、training/sv_gym.lua、docs/reports/sv0_gym.md。按用户指定改用 V14，复用训练工具传送门独立召唤。修复入口导入与种子参数后 74434 加速首夜 10800 步完成，常速对照与 74435 长样本在后台。编译及 Lua 语法通过。 | 较早 V13 73435 虽采满 72200 步但 RECORDER JSON 编码失败，不计通过，范围外只记录。等待期间落实批准的日报口径。 |
| 2026-12-22 | Codex · 按用户追加指示使用 V14 | AGENTS 与流程仍记 V13，已完成规定批次。用户先提 V15，随后明确改用 V14，本轮加跑 V14，未改共享流程。build/v14/20261222-170458-z5a9y2mh，home 三独立世界。731011 第 9237 步夜间死亡，连续两次 REACH_LIGHT 失败 light_went_out，见 world-1/server.log 与 save/wicker_report_01.json。731012、731013 各 14400 步，失败任务 1、0。 | 黑暗死亡属生存线，仅记录。V14 常速和加速严格对照仍在后台。 |
| 2026-12-22 | Codex SV · SV0.2 食物口径落地 | 已按用户裁定更新本线门槛、survival_daily.py、test_survival_daily.py、sv_baseline.py、docs/reports/sv0_baseline.md。40 项测试通过，重算原五份十日报表，累计净供给比 0.964–1.120，差 133.266–248.281 点，第 10 天存粮 0.125–1.75 天，挨饿 0 秒。五份食物账未过。 | 未改行为。缺日不判通过，第 10 天后逐日复核库存。回 SV0.7 验 V14。 |
| 2026-12-22 | Codex SV · SV0.7 与 SV0 交付 | playtest/sv_gym.py、training/sv_gym.lua、docs/reports/sv0_gym.md。V14 74434 独立首夜 10801 点、74436 模板 2701 点全字段和决策严格一致，摘要与原始日志在 build/v14-check/sv-pair-5f4oco9q、sv-pair-tvcwk9pc。11/22/33 各 3600 步 OK，11 取浇水壶失败一次。基线 50 日六账、2892 个规则位置、事件表和死亡场景均可查。 | V14 74435 第 6 天定居并放一台灭火器，87000 步有 RECORDER 编码错误，拒收。十日用 train.py。补记 C3 的 731011 黑暗死亡。未证明冬夏与百日。下一项 SV1 食物。 |
| 2026-12-22 | Codex · C3 交付，陪伴线结束 | wicker_combat_assist.lua、wicker_combat_response.lua、wicker_player_orders.lua、unit/companion_assist.lua、fixtures/companion_assist.lua、companion_assist.py、docs/reports/companion_c3.md。防御回调由调用方传入，201/201、Lua 语法、Python 编译通过，扫描仍为原 5 项。跟随与待机各 12 专用加 1 通用龙蝇，26 场隔离原版通过。树精延长观察首次等待超时，保留游戏时限补验通过。 | 30 个不支持专用打法的入口均有原因，另 29 个通用分派未逐个实战，未验证真人联机。V14 pair-swcls9s9 两种子各 14400 步、14401 个观测逐帧匹配，独立 731011 黑暗死亡仍记失败。记录器与家务问题留原线，C1–C3 无下一项。 |
| 2026-12-22 | Codex SV · SV1 食物第 1 轮，未过 | investment、strategy、foraging 及单测和 sv1_food.md。库存目标改为三日加胃里缺口，扩展已有搜索。201/201，规则 2890。五份 d9a39357 均首夜死于黑暗，十日供给比未知。V14 171440 三局跑完，取壶和浇水各失败一次。原四例 2/4，另两组 V14 首夜未过。 | 02、05 端口冲突已同版补跑。五份同类归为侦察期补仓挤占路粮和照明准备，加入 scout_dark。下一轮分开路粮和定居库存。 |
| 2026-12-22 | Codex SV · SV1 食物第 2 轮，未过 | strategy、foraging、home_foraging、train、death_scenarios 及测试与清单。临时营地只补路粮。Lua 201/201，V14 171920 3 局跑完，取壶失败 1 次。规则 2889。171931-hsiz2b4j 三份十日比 0.813–0.946，末库存全零。02/05 第 10 天饿死，已固定第 9 天快照。 | 原库 1/5，额外两组未批首夜均未过。01/03 的 RECORDER 序列化失败只记录。下一轮处理可收获食物被一律降为 40 分的仲裁问题，历史完整数据见 sv1_food.md。 |
| 2026-12-22 | Codex SV · SV1 食物第 3 轮，未过 | foraging 与 home_foraging，规则 2889。Lua 201/201、Python 41/41，V14 172719 三局完成，取壶失败两次。172738-ewsmi3gb 五份十日比 0.849–1.216，均值 1.038，平均存粮 1.1 天，挨饿零秒，0/5 达标。原库 3/7，两组未批首夜失败，四份 RECORDER 报错。 | 比第 2 轮改善，最低值仍低于 SV0。肉源和数据见 sv1_food.md。仅 05 拾取怪物肉 1 块，无锅和鸟笼。下一轮验证满格可叠加时的觅食。 |
| 2026-12-22 | Codex SV · 用户确认缺粮狩猎范围 | 仅当食物账有缺口，允许在家附近和已侦察地点考虑高脚鸟、大象、落单野牛、兔子、蜘蛛等。保护驯养动物，检查装备、群体风险、往返和玩家指令。不恢复主动 Boss 战。 | 在 SV1 食物内验证。此项是陪伴线玩家触发战斗限制的生存例外，禁止无缺口时自主猎杀。 |
| 2026-12-22 | Codex SV · SV1 食物第 4 轮，未过 | foraging 和 home_foraging 用原版堆叠检查。201/201，规则 2888。V14 173617 三份跑完，一次危险处采摘失败，原库 2/7，另两组未批首夜失败。173631-x3joja7l 四份十日 0.817–1.036，三份零库存。 | 01 和同版 sv1-retry-wyu8i152 都在树精战斗停滞。01/04 记录器报错。原 darkness 无光 880 帧未过。下一轮按用户确认范围改食物来源。 |
| 2026-12-22 | Codex SV · SV1 食物第 5 轮，未过 | investment、strategy、spider_hunt、decision、tasks 与单测。保留原任务名，按实际缺粮取肉。201/201，规则 2878，V14 175133 三局两次浇水壶失败。场景 4/7，两份未批首夜未过。175130-hu45vefr 五份十日比 0.837–1.196，未挨饿，安全存粮 0–2.5 天。 | 02/04/05 各取高脚鸟肉 2 块，未烤。02–05 记录器报错。未证明野牛、大象、兔子实战。下一步处理有火可用却没及时烤肉。 |
| 2026-12-22 | Codex SV · SV1 食物第 6 轮未过，按用户三轮规则停 | wicker_roasting、wicker_spider_hunt、campfire_meals、sv0_rules、sv1_food。Lua 201/201，规则 2865。V14 183322 三局零任务失败，回放 2/7，另两首夜均死。183315-641jgsof 末库存 0/0/0/2.75/2.125 天。三份首帧库存未知，净供给均值上界 1.0144。04 去蜘蛛巢连续受阻，05 记录器报错。 | 对照第 3 轮均值 1.0382，第 4 轮满格堆叠 0.8969（仅四份），第 5 轮缺粮取肉 0.9888，第 6 轮烤制未超对照。打到肉与及时加工没有接上。详见 docs/reports/sv1_food.md。等用户决定是否按原门槛继续，先补开局库存观测并按实际可得安全食物和往返时间规划。未勾 SV1，未跑冬夏百日。 |
| 2026-12-22 | Codex SV · 用户要求继续推进到独立百日，恢复 SV1 | R4–6 停止点后续做，保留全部门槛、冻结范围和三轮停止规则，继续用 V14。 | 先解决召唤期库存未知，再做食物来源规划。 |
| 2026-12-22 | Codex SV · SV1 期初观测交付 | observe.lua、unit/sv_home.lua、sv1_food.md。首帧用同一库存读数，语法、单测、Python 日报 6 项通过，规则不变。193005-advpfpoc 三份均 idle 首帧可读，动画仅单测覆盖。 | 下批检查动画样本，继续食物，未勾选。 |
| 2026-12-22 | Codex SV · SV1 食物 R7 未过 | strategy、foraging、home_foraging、sv0_rules、sv1_food。侦察备好光再顺路收粮。Lua 201/201，规则 2859，V14 193256 三局零任务失败，回放 3/7，未批首夜两份不合格。193252-mb9zxvsl 五份十日净供给均值 0.9032，库存均值 0.125 天。01、03–05 记录器报错。 | 定居后在已耗尽区域盲走，下一轮复用侦察网格。 |
| 2026-12-22 | Codex SV · SV1 食物 R8 未过 | foraging、home_foraging、sv0_rules、sv1_food。规则 2856，Lua 201/201。V14 194020 三份共两次浇水壶相关任务失败。场景库 3/7，未批首夜仍未过。194016-drap9yxx 五份十日比均值 1.0347，高于 R6 上界，库存平均 0.944 天。五份 RECORDER 报错。 | 五份共拾取 10 块肉，仅两块烤熟。两锅各净损失 25 点已复核，下一步按加工净值选餐。 |
| 2026-12-22 | Codex SV · 用户改为现有基地长线试验，取消从零开局 | SV1 食物 R9 仅认领，未改行为。R8 另有 02 蜘蛛巢行程受阻峰值 5。 | 暂停 wild-dev 及 wild-a/b 从零流程。按用户新范围用现有存档观察家务、维护、资源与存活，原 SV1–SV3 门槛不作已过处理。 |
| 2026-12-22 | Codex SV · 现有基地试验条件待确认 | 194801-0s8gz_v2 春 179、夏 133 均死于黑暗。夏季有材料但火把请求 60 秒未答超时，冬季斧头同样超时。原 SV1–SV3 要求从零和独立制作，和用户新指定的老档无人陪伴条件不同。 | 先跑完无人代批基线。请用户决定老档是否沿用独立制作身份，以及是否另定老档验收。 |
| 2026-12-22 | Codex SV · 老档观测工具交付，基线继续运行 | train.py、observe.lua、sv_home.lua、home_trial.py、test_home_trial.py，按仓库、背包、原生动作分记。Lua 201/201，语法和 Python 19/19 通过。只改测试，未重跑模组 Gym。 | 两份黑暗死亡先固定场景。长线尚未跑完，未验证对照组。 |
| 2026-12-22 | Codex SV · 用户确认正式改为老档接管百日 | DEVELOPMENT_PLAN.md 文首、运行范围、SV1–SV3、E05/R10 同步。取代旧周期 0 与 wild 集要求，六档从接手起逐档新增 10、36（含过冬）、100 天，保留六账门槛。旧证据留存。春夏死亡已入 deaths.json，9 份场景来源校验通过，未回放。 | 旧 acceptance.py 尚未适配，不判通过。固定光优先，采荧光果下洞受冻结范围限制，用户未批准全自动代批。 |
| 2026-12-22 | Codex SV · 照明燃料的运行范围冲突 | 六份原档均只有 Caves 分片有 flower_cave 系列实体表，地表 0/6。手册给提灯和矿工帽的荧光果是 lightbulb。love-lxx 地表有装天体英雄冠碎片的蘑菇灯和龙鳞火炉。 | 定期采荧光果与禁下洞冲突。询问是否仅开放补灯燃料往返，其余洞穴目标冻结，未改开关。 |
| 2026-12-22 | Codex SV · 接管观测补全与第三例死亡 | observe、sv_home、unit/sv_home、home_trial 及测试、deaths、sv_existing_home。love-lxx 召唤期库存缺失已先复现，补按实际箱子读取和固定灯开关记录。Lua 201/201，Python 20/20，场景 10 份来源核对通过。 | 仅测试层变更，未改行为，未重跑 Gym。新观测未在老批次生效。winter 17.79 天死于黑暗，三个本地档继续运行。 |
| 2026-12-22 | Codex SV · SV1 十日检查点与长记录故障 | home_trial、test_home_trial，Python 21/21。plant-demon 十日 1.513、10.26 天，冬档 −0.406、2.29 天。love-lxx 在第 392 日遇 4096 字节决策行截断而中止，并非死亡。 | 观测机制先补长行回归用例。老批次不可续接或冒充完整证据。 |
| 2026-12-22 | Codex SV · 六档首批交付，SV1 未过 | 194801-0s8gz_v2，春夏冬及 love-lxx-day257 死于黑暗，plant-demon 新增 26.71 天死于眼球草，love-lxx 新增 13.67 天日志截断。仅 plant-demon 证实十日食物过线。deaths.json 固定 5 个新晨档，全部 12 个来源通过校验，未回放。 | 201402-bvpaiioo 单独复验 love-lxx，继续验证长行。库存首帧未确认时不计比值。未改模组决策，未授权自主下洞。 |
| 2026-12-22 | Codex SV · love-lxx 复验中止 | 201402-bvpaiioo 连续新增 37.25 天，第 415 天任务选择时 wicker_task_state.lua:209 断言中止，非死亡。6 锅、1 蘑菇灯、32 草、29 树苗烧毁，4 灭火器只开 2 台且晚于入夏。长行实时读取成功，结算仍误读原短行。 | 先补同一记录流的离线汇总。任务切换故障单列，不放宽验收。 |
| 2026-12-22 | Codex SV · 既有基地接管基线交付，SV1 未过 | train、trial_lines、training_stats、behavior_rules、training/{observe,sv_home,long_records}.lua、training/deaths.json、unit/sv_home、home_trial 及测试、sv_existing_home。Lua 语法和 201/201、Python 45/45、场景来源 12/12、diff 检查通过。love-lxx 复验 37.25 天中止，68 项烧毁。更正上行，2 台主动开启，另外 2 台短暂显示开启但油量全程为零。离线复核 3580 个样本一致，205054-9qzo0u5_ 验证动画首帧。 | 老档阶段只改测试和计划，未重跑 Gym、未做全库回放、未适配旧百日脚本。下一步 SV1 食物与接管复验，任务切换断言和夏季损失待处理。自主下洞补灯须用户确认，未启用。 |
| 2026-12-22 | Codex SV · SV1 历史场景冲突 | 12 份来源均可查，scout_dark 是唯一由旧 wild-dev 第 1 日传送门重建的场景，其余 11 份可以恢复既存快照。用户要求不从零开局，规则 3 和 6 要求完整回放。 | 请用户裁定该例的回放范围，暂不启动这例，不算全库通过。 |
| 2026-12-22 | Codex SV · SV1 食物 · 切换复现与复验 | 在现有 wicker_brain.lua 的陪伴线改动基础上只替换 continue 的跨帧退出，新增 brain_meal_recovery 先复现第 209 行断言再通过。sv1-switch-_vscixwp 双分片 640 从 415 到 416 日有进食回执，无断言，仍无光 6.43 秒。规则 2856 不变。Lua 201/201、Python 234/234、V14 75911/22/33 各 3600 帧 OK，后两档浇水动作各失败一次。 | 205559-07suaz0f 与 sv0-replay-74kr6lw5 仍在测量，暂不验收。plant-demon 选餐 55896 条规则，主世界超时，夏档第 134 夜死亡。 |
| 2026-12-22 | Codex SV · SV1 场景回放分批支持 | train、death_scenarios、test_death_scenarios、deaths.json、sv_existing_home。恢复既有基地的观察条件，长记录适用于所有回放，按可用端口并行，可排除首日传送门。Python 全套 234 通过。夏档新死亡 home_pursuit_dark 固定 139 代，单跑 8mvvwen6。 | 其余批次继续，不将来源校验当作行为通过。下一项修复个人选餐阻塞。 |
| 2026-12-22 | Codex SV · SV1 食物 · 个人选餐专项 | nutrition.lua 与 meals_state.lua，按锅和支付方案选最低原料价的可行个人配方，再比较路线。2856 不变。Lua 201、V14 三世界通过，76011 采浆果失败 1 次。sv1-meal-xiulcqb8 第 161→162 日搜索 40–48 条规则、14.4 倍，未挨饿，存粮 6.96→6.79 天。春档眼球草死亡固定 home_dusk_eyeplant 第 202 代，回放 s0dpwqqa 未过。 | 原批次冬档首十日 −0.375、2.78 天。新批次排队；旧场景尚未全过。详见 sv_existing_home.md。 |
| 2026-12-22 | Codex SV · SV1 食物 · 个人选餐回放 | 210937-9xyc9lqm 六档并行，夏档饿死和 love-lxx 冻死已固定，分别回放 cxnzje2s 过、qjbfh0go 未过。先前 13 例通过 3 例。截止时间前次优配方单测通过。 | 该版仍在测量，未通过。love-lxx-day257 第 258 天已有 38 次向危险区送肉失败，下一项打通选餐与执行的目的地检查。 |
| 2026-12-22 | Codex SV · SV1 食物 · 选餐路径专项 | wicker_trade、wicker_cooking、trade_route、sv0_rules、sv_existing_home。在提交和重试前按现实危险区重验换蛋点，保留支付后的收货。Lua 201、V14 76111/22/33 各 3600 步 OK，各有一次浇水失败。2856 不变。回放 wn7l4ufk 第 258→259 日无同类送肉失败，仍有 16.13 秒无光。 | 选餐版 day257 两日重复失败 61 次后停档。第三轮 211747-o_4bgati 六档及 1_7opn24 回放进行中，未验收。 |
| 2026-12-22 | Codex SV · SV1 食物 · 三轮后按用户要求停手，未通过 | 记录见 docs/reports/sv_existing_home.md、sv0_rules.md、deaths.json。205559 切换、210937 选餐、211747 目的地检查，规则 2856→2856。每轮仅 1/6 证实十日食物达标。夏档前 3 日净供给 0.394/0.394/0.480，期末安全存粮均 0，挨饿 0/3.56/6.67 秒每天。第三轮冬档 −0.242、3.52 天，love-lxx 1.758、15.72 天。四档早死均已固定晨档；夏档用 140 代替代误取的死后 142 代。来源 20/20，第三轮回放 7/19，scout_dark 待裁定。 | 夏档出门时已缺粮，冬档易腐库存掩盖缺口。待用户决定是否继续原序修供给或先修阻断十日的照明与取暖。不改变六档、门槛、一次一本账和验收标准。三轮修改均待验，无认领，无运行中试验。 |
| 2026-12-22 | Codex SV · SV1 食物 · 死因复核，仍未过 | DEVELOPMENT_PLAN.md、docs/reports/sv_existing_home.md。用户本次授权覆盖 AGENTS.md 和原计划的洞穴冻结，仅限照明补给往返。三轮六档记录复核通过，仅夏档两次明确饿死。冬档三轮均零挨饿，农田识别为 0，吃掉大蒜种子且未补种，第三轮石果 12 增至 72 未敲开 | 三轮停手仍有效，等用户决定是否恢复食物账。未改 Lua、未跑新试验，跨分片照明与百日未验证。 |
| 2026-12-22 | Codex SV · SV1 食物 · 用户确认停用 summer | 公开档有模组冰箱 hclr_superice1，加载失败，原有存粮未进入试验。依最新指示从生存线正式试验与回放移除该档，保留历史 | 其余五份独立接手新增 100 日，门槛不变。用户已批准从田地、留种、加工和保鲜继续。 |
| 2026-12-22 | Codex SV · SV1 食物 · 五档口径与夏档证据 | 更新计划、sv_existing_home、evidence/sv1-summer/day130.png、world_sets、train、death_scenarios 和 test_death_scenarios。保留原有未提交改动。13 项单测、场景摘要、停用校验、diff 检查通过。隔离测试端首次 Steam 未就绪，重开后取得截图，测试召唤脚本缺全局声明，截图仅用观察者 | 五档还未按新口径实测。旧 summer 作为历史记录。 |
| 2026-12-22 | Codex SV · SV1 证据 · 五档基地截图 | evidence/sv1-homes/、sv_existing_home。已对每档原始双分片校验，逐档加载隔离副本，核对日期与家点后截图。五个客户端及专服均已退出 | 只作定位，不作生存证据。冬档边界场景用原规则复现失败，下一步统一农田范围。 |
| 2026-12-22 | Codex SV · SV1 体温 · 用户指定夏季启用家中冰眼结晶器 | 计划与 sv_existing_home。已查手册、隔离原版 GIVE 与 plant-demon 快照，确认空结晶器和一颗库存眼球。五档均获用户确认 | 仅登记要求，未改体温逻辑、未实测夏季装眼，按 SV1 顺序先完成食物。 |
| 2026-12-22 | Codex SV · SV1 食物 · 农田边界候选未通过 | wicker_home_range、wicker_farm、home_field_edge、food_scenarios、deaths、sv_existing_home、sv0_rules；trip_rations 先加入下一场景并复现失败。冬档播种 11 次，吃蒜种 0 次。9 日供给比 −0.356，死于低温。Lua 202、V14 三世界跑完，旧快照 3/14，春档新例失败 | 221636 其余档和新增冬档回放待收尾。继续修易腐口粮，未改其他账。 |
| 2026-12-22 | Codex SV · SV1 食物 · 两轮短试验收尾 | 221636 五档中 love-lxx、plant-demon 食物过线，day257 比值 0.902，冬档新例失败。robot/provisions、trip_rations、deaths、sv0_rules、sv_existing_home。34duiv33 冬档 5 日 −1.078 → −1.056，储备 5.11 → 5.08 天。春档手持空灯死于黑暗，固定晨档 194。Lua 202、V14 三世界运行完，快照 5/17 | 两轮候选均未通过。继续检查家中食材加工和库存。 |
| 2026-12-22 | Codex SV · SV1 食物 · 三轮停手，未通过 | wicker_roasting、robot/nutrition、campfire_meals、deaths、sv_existing_home、sv0_rules。8419hhju 五日冬档 −0.983，第 257 天档十日 1.158；春档三轮首日均 0，860 秒从 1.294 回落到改前 1.266。春冬死于黑暗。规则 2854；Lua 202、Python 19 通过，V14 三局运行完成，两次水壶动作失败，回放 3/19。老档未验证新取料烤制成交 | 春档原仓库 112622 未加载，含食物及 9 荧光果。记录器偶发序列化错误，另有 plant-demon 布局物件缺失，均未修。待用户确认是否允许隔离加载 Storeroom 623749604、是否先修光照。夏季装眼待体温账。 |
| 2026-12-23 | Codex SV · SV1 食物 · 春档仓库替代条件与照明原因 | 按用户新指示仅春档接管前转存原仓库肉类。计划、train、resident、spring_fridge、test_spring_fridge、sv_existing_home。初测发现家点偏移并停止，gf5n35e8 已确认原家点 −402,−434，新增冰箱九格加原冰箱一格共 125 份，保留各堆保鲜时间。Python 21 项、Lua 语法和 V14 观察脚本拼接语法通过 | 模组未改。自主荧光果仍受主线开关阻断。继续收尾该春档，未改变 SV1 顺序。 |
| 2026-12-23 | Codex SV · SV1 食物 · 补偿春档十日完成，未通过 | sv_existing_home 已追加结果。gf5n35e8 原档校验和模组摘要一致，第一条采样 1237.5 点，十日末 9.43 天，饥饿最低 95.47，净供给比 0.259。累计无光 44.43 秒，无失血，洞穴 964 条采样均未出现奶奶。灯具未添燃料，火坑添燃料 88 次。一株草移除待查 | 不再恢复仓库模组。未改照明逻辑，照明采果授权保留，主线冻结。仍待用户决定 SV1 先后顺序。 |
| 2026-12-23 | Codex SV · SV1 光照第 1 轮 · 主线关闭可发起补灯，未过 | sv1-lamp-cindaoix，Love LXX 第一天无光 17.40 秒，冬档首三日 11.13 秒，均开始搜洞未入洞。春档 D179 黄昏死于青蛙，另入库 home_spring_frogs，单回放通过。规则 2854→2843，Lua 202/202，V14 76511/22/33 OK。 | 等待全部快照回放，补齐往返回执和暗路出发前复核。 |
| 2026-12-23 | Codex SV · SV1 光照第 2 轮 · 暗路取灯与跨分片测量，未过 | sv1-litroute-y68lckt9 三日累计无光秒数，春 0.10、冬 1.37、Love LXX 0、257 档 32.47、plant-demon 0。V14 76611/22/33 OK，Lua 202/202，往返核账 3/3。第 1 轮旧库 3/19，新增 1/1。 | 第 2 轮回放进行中。仍无真实洞穴回执，257 档启迪之冠低理智未点亮。 |
| 2026-12-23 | Codex SV · SV1 光照第 3 轮 · 已实测独立补灯，未过 | sv1-range-3jiy5jjj 首三日春 17.60、冬 0.03、Love LXX 洞内 3、257 档 0.07、plant-demon 0 秒。Love LXX D379 采三联花，带回 3、存 1、湿果补灯 2 次。V14 76711/22/33 OK，Lua 202/202。规则 2843。 | 冬档 D237 冻死、Love LXX D381 黑暗死亡各自入库。第 2 轮旧库 6/20，第 3 轮十日余档和回放后台继续，修正灯具反复收放。 |
| 2026-12-23 | Codex SV · SV1 光照第 4 轮 · 洞内反复装备已消除，未过 | sv1-lock-1136qhcg，Love LXX 五日地表无光 0、洞穴 3 秒，最低黄昏 264.26 晚。三趟均返回，前两趟采摘、共 4 个果实补灯，第三趟空返。规则保持 2843。Lua 202/202。 | 回放、V14 端口让出后的三种子补跑待核。第 3 轮 257 档 D263 饿死已登记。春档两次黄昏申请火把，先检查火坑可用性。 |
| 2026-12-23 | Codex SV · SV1 光照第 5 轮 · 家里黄昏不预制火把，未过 | sv1-pit-ai4t9pki 春档前三日累计无光 0.1 秒（第 3 轮 17.60），无火把申请。Love LXX 首次落地亮度 0，3 秒后才亮。规则 2840，Lua 202/202，Python 22/22，V14 77011/22/33 OK，各一次农务失败。第 4 轮 V14 76911/22/33 OK，回放共 7/23。 | 本轮两档及 23 个场景仍在后台，模组已冻结。先补迁移时原版判亮状态落后一帧的对照。 |
| 2026-12-23 | Codex SV · SV1 光照第 6 轮 · 首趟落地 90 → 2 帧无光，未过 | sv1-landing-bt702537，Love LXX 约 3.09 日地表 0.1 秒、洞穴 0.067 秒，合计 0.054 秒/日，第三日黄昏缺测。D381 返程无进度后死于洞穴落石，登记 home_lantern_cavein。V14 77111/22/33 OK，Lua 202/202，Python 23/23，规则 2840。 | 第 5 轮回放 6/23，第 6 轮回放 qmsflslx 进行中。查原版拒绝的地下返程路线。 |
| 2026-12-23 | Codex SV · SV1 光照第 7 轮 · 地下返程检查与短步，未过 | sv1-stride-q9xseqzv，Love LXX 五日总无光 0.167 秒，0.033 秒/日，最低 264.26 晚。首趟入洞前 221 秒，三株带回 8 个，存 6 个，五日荧光果补灯 8 次。三趟均回，后两趟空返。无火把申请或装备。Lua 202、Python 24 项通过，规则 2840。 | 第 6 轮回放收尾，第 7 轮 V14 及回放已排队。D381 采完石果后收灯去施肥，途中判暗。 |
| 2026-12-23 | Codex SV · SV1 光照第 8 轮 · 照料前查路线，未过 | sv1-tend-vib8ex1l Love LXX 2350 秒，无光地表 1 帧、洞内 2 帧，0.020 秒/日。两次均回，带回 3 个，补灯 3 次，无火把。D383 黄昏有光冻死，home_winter_cold_after_bulbs 入库。Lua 202、Python 25，规则 2840。 | 第 7 轮 V14 77211/22/33 OK，回放 u8gu29lj 待结。第 8 轮 V14、25 场景已排队。核对首趟原灯脱离两帧。 |
| 2026-12-23 | Codex SV · SV1 光照三轮停点 · 未通过，未勾选 | 同一 D381 清晨 609 复测，无光秒/日第 6 轮对照 0.06737，第 7 轮返程短步 0.06737，第 8 轮照料前保灯 0.06737，第 9 轮同帧重挂 3.00。第 9 轮回放 6/25，已撤本人试验，保留 07geoz4x 版 10/25，规则 2840。Lua 202、Python 25、V14 77311/22/33 和 77411/22/33 各 3600 步 OK。详见 docs/reports/sv_existing_home.md 停止点。 | 等用户决定是否按原门槛继续。提灯启用但原版光场未及时登记。D380 尚有 239 秒燃料却因黄昏折返。第 7 轮洞口附近采 3+3+2，首株可能刚超 21 的可见半径。先留回程油，近处采果补灯后按实测余量找花群。SV2、SV3 未开始。 |
| 2026-12-23 | Codex SV · SV1 用户指定补灯采集批量与三联花优先 | 接续补给技能，原落地判暗三轮停点保留，不改门槛 | 先复现少量即折返，再测实际采收和冷藏。 |
| 2026-12-23 | Codex SV · SV1 补灯批量实现与离线场景 | 已复现旧策略不足整组仍出发和黄昏强制折返。40/80 两档、三联花、近处补灯、可见泥地与已见花群均接入，Lua 202/202，规则 2840。 | sv1-field-1v07lzyx 正跑，补采收、冷藏与腐败量测。未验收。 |
| 2026-12-23 | Codex SV · SV1 采收与入库量测，补给第 1 轮未通过 | light_trial、test_light_trial、training/observe、deaths、两份 SV 报告。Python 26/26，V14 77511/22/33、V13 77611/22/33 各 3600 步 OK，每局均有一次 WATER_TO_BANK 失败，范围外。Love LXX 三趟实采 3/1/0，全用于灯，冰箱净入 0，2.7481 秒无光/日，D382 死于黑暗。 | 已固化双分片 619。仍在跑其他档及回放，下一步复现重复探路，原判暗停点保留。 |
| 2026-12-23 | Codex SV · SV1 补给第 1 轮五档及第 2 轮选路自检 | 五档首轮仅 plant-demon 十日该账通过，257 旧库存 23→11，补灯 12 次。回放 9/27，新增冬档 D241 失光死亡。第二轮替换记忆追踪绕过去重的路径，sv_home 增测冷藏和腐败。Lua 202/202，Python 244/244 后补原版死亡采样间隔检查，专项 27/27。规则 2840。V14 77711/22/33、V13 77811/22/33 六局 OK。 | sv1-field-kx36ztbi、sv0-replay-eltx2el6 在跑。未确认整组入库。 |
| 2026-12-23 | Codex SV · SV1 补给第 2 轮未过，第 3 轮地表探路 | Love LXX 十日 0.01000 秒无光/日，黄昏最低 258.79 晚，未下洞。回放 9/27，同一清晨 609 洞内从 32 步重复 4 点变为 7 步到 7 点，采 2 用 2。第 3 轮改用已见网格选地表探路方向。Lua 202/202、Python 245/245，V14 77911/22/33、V13 78011/22/33 各 3600 步 OK，四局各一次 WATER_TO_BANK 失败，规则 2840。 | sv1-field-h34ur3c2、sv0-replay-g3wbj3ur 核对采量、返程与无光秒/日。 |
| 2026-12-23 | Codex SV · SV1 批量补给三轮停点，未过，已释放认领 | 同一 D381 清晨 609，整组补给、花群排重、地表覆盖三轮各 475 秒，均 0.06737 秒无光/日，采 0/2/2，入冰箱 0/0/0。规则均 2840。末轮回放 9/27 加新死亡 1/1，共 10/28。接手点末轮 Love LXX 3.61980 秒无光/日，D382 死于黑暗。详见 docs/reports/sv_existing_home.md 三轮停点。 | 原版光场登记延迟与补给量分属两处。探路累计 627，实际返家 68.5；等用户决定是否按原门槛继续。SV2、SV3 未开始，未提交或上传。 |
| 2026-12-23 | Codex SV · 用户调整光照门槛，恢复 SV1 | 不允许黑暗伤害。仅跨分片时已装备正常发光的灯具，允许最多 3 秒原版光照登记延迟。其余无光和黄昏两晚燃料标准保留。 | 先调整观测与回放判定，历史记录保留原值，不追认缺证据的帧。 |
| 2026-12-23 | Codex SV · SV1 跨分片观测与判定 | 先登记两条知识层场景。observe.lua 保留原始无光，记录灯具、连续帧、光场和黑暗实伤，light_trial 核对两端交接，接入死亡回放、家园报告与地表日报。专项 29/29，Lua 203/203，规则 2840。sv0-replay-pgaaat3r 的 D381 双分片 609，提灯第 3 帧登记，中间无光 2 帧，原始 0.06737 秒/日，核准 0.06667 秒，计入 0 秒/日，黑暗伤害 0，实采 0。 | 局部通过。全库 sv0-replay-2y349x5x 与接管 sv1-field-jxwp8dye 运行中。SV1 未过。 |
| 2026-12-23 | Codex SV · SV1 登记延迟与伤害量测自检，未过 | 全库 sv0-replay-2y349x5x 9/28，D381 清晨 609 和 D382 清晨 619 原始均 0.06737 秒/日，核准后 0，实采 2/0。Love LXX 接手 sv1-field-jxwp8dye 5 日 0 无光、0 扣血、未下洞。补测发现原版结算值含溢出，修正 observe.lua 后用 sv0-replay-4b9thfbg 冬档核对 84.95 实际扣血，仍失败。Python 247/247，Lua 203/203，28 份快照校验、语法与 diff 检查通过，规则 2840。 | 仅测试和计划单改动，无模组 Lua，未跑 Gym。未将旧日志改判。接管 D381 搜索 407、回家 108.6，下一步先核对返家路线。 |
| 2026-12-23 | Codex SV · SV1 补灯返程单测与第 1 轮接管，未过 | 原有改动基础上修改 wicker_bulb_expedition、同名单测及场景，先验陆路再用同一条路径估算返程。Lua 203/203、规则 2840。sv1-field-l9ajkcgt，Love LXX 815 秒，原始无光 1.2564 秒/日，核准跨分片 0.06667 秒，剩余 1.2172 秒/日，黑暗伤害 0。第一趟采 1 用 1，第二趟有光时死于 gelblob，已固定双分片 609（D380）。 | SV1 仍未过，独立自检与回放未全结束。首日黄昏角色在洞内，地表缺测不判过。发现田间手持灯和锄头 382 次来回切换，先复现。 |
| 2026-12-23 | Codex SV · SV1 返程第 1 轮回放与第 2 轮田间照明 | sv0-replay-_cte0wg_ 9/28，新增 home_gelblob_light_trip 独立 sv0-replay-qd8ddug_ 1/1，该次未下洞，合计 10/29。冬档 home_winter_raid_dark 无光 12.65 秒/日，扣 84.95。V14 78111/22/33，V13 78222/44/55 各 3600 步 OK，均有一次 WATER_TO_BANK 失败，范围外。78211/33 无空闲端口未启动，后两颗新种子补测。 | 先加夜间锄头抢灯回归，用 wicker_dark 和 wicker_farm 核对翻地后仍可用的光源，保留既有改动，Lua 203/203、语法通过，规则 2840。sv1-field-n6e4b2eo、sv0-replay-3rq6ik8z 在跑。 |
| 2026-12-23 | Codex SV · SV1 第 2 轮接管与田间换装 | 原设施 Love LXX sv1-field-n6e4b2eo 420 秒，原始 0.0762 秒/日，扣除一次核准登记后 0，黑暗扣血 0，未返程就死于洞内落石。固定 D379 清晨 604，新增 home_bulb_cavein_early 独立 sv0-replay-bdkv7t9e 1/1，未下洞，暴露黄昏补灯与播种各切 138 次。V14 78311/22/33、V13 78411/22/33 各 3600 步 OK，前四局 WATER_TO_BANK 各失败一次。 | 继续核对全库。登记照明行程与自主播种抢占，先复现，同一 SV1 认领追加既有改动文件 wicker_decision.lua。 |
| 2026-12-23 | Codex SV · SV1 第 2 轮回放，第三轮播种与补灯仲裁自检 | sv0-replay-3rq6ik8z 8/29，独立补测新场景 1/1，共 9/30。冬档 D242 无光 17.4769 秒/日，黑暗失血 84.95。第三轮在原工作区改动上由 wicker_bulb_expedition 提供补灯状态，wicker_decision 暂缓在途自主播种，field_continuity、bulb_expedition 单测保留采收、避险与返程恢复。Lua 203/203、Python 247/247、校验 30 场、规则 2840，V14 78511/22/33 和 V13 78611/22/33 各 3600 步 OK，各 1 次 WATER_TO_BANK 失败。 | sv0-replay-f_c6do9q 与 sv1-field-mjur3vax 在跑，SV1 未过。 |
| 2026-12-23 | Codex SV · SV1 光照第三轮停点，未通过，已释放认领 | sv0-replay-f_c6do9q 13/30，新增 Love LXX 黑暗死亡双分片 606（sv0-replay-rdvhgajy）0/1，合计 13/31。第三轮接管 sv1-field-mjur3vax 未下洞，2080 秒，无光 2.9692 秒/日、黑暗伤害 125。D242 固定快照 290 三轮分别改返程、翻地换装和补灯播种仲裁，基线 12.25，三轮 12.65、17.4769、17.4769 秒无光/日，每轮黑暗扣血 84.95，规则 2840。详见 docs/reports/sv_existing_home.md 三轮停点。 | 按三轮规则停，待用户决定是否继续。建议保留零黑暗伤害及 3 秒条件，先查巨鹿预警离家后能否照明到天亮。家中燃料多但避袭点无可用灯油，火堆许可待答。31 份快照校验通过。未验证整组采收、五档十日或百日，未开始 SV2、SV3。未提交、推送或上传。 |
| 2026-12-23 | Codex SV · SV1 范围调整（用户批准） | 巨鹿家外迎战前移到 SV1，预警期间自主制作普通火堆。巨鹿、熊獾、猎犬来袭时由玩家在对话框选择主动应战、跟随玩家应战或继续家务，隔离生存测试默认主动应战。 | SV2 继续回归，六账门槛和主线冻结不变。先复现 D242 避袭点无光与制作等待。 |
| 2026-12-23 | Codex SV · SV1 来袭选择与家外迎战第 1 轮，未过 | 在原改动上接入 modmain、wicker_raid_response、raid、activity、craft_permission、housework、retreat、survival、worker_dispatch、combat_assist、player_orders、observe、场景与 raid_response 单测。Lua 204/204，Python 247/247，语法通过，规则 2840。V14 78711/22/33、V13 78811/22/33 各 3600 步 OK，后两局各 1 次 WATER_TO_BANK 失败。4d8pmomn 冬档 289 号从预警前起，家外暗夜剑命中一次，闪避一次，无光 5.0565 秒/日，黑暗扣血 0，低温 83.151 秒/日，设施损失 0，冻死。290 号预警已过，光照 0/0 但低温 164.8 秒/日，冻死。 | 首次有效答复决定本次选择，玩家离开改跟同分片其他存活玩家。仅隔离测试默选主动。未实测联机界面。旧库仍在跑。先登记本轮冻死，处理火堆差一根草、走到光照边界才等和预警后无套件停等。 |
| 2026-12-23 | Codex SV · SV1 来袭第 2 轮，未过 | 固定 4d8pmomn 两份低温死亡。wicker_survival、raid_response、raid、retreat、worker_dispatch、raid_response 单测，替换只用身上材料和无套件等待。7nbo4y0w 预警前 289 号，取草、预制、拿暗夜剑、家外 BUILD 与 ADDFUEL 均有回执。955 秒，无光 0.2346 秒/日，黑暗失血 0，低温 0，设施损失 0，但巨鹿仍有 4000 生命。31cuv65d 的 290 号无光 16.3097 秒/日、黑暗失血 83.95，预警已过未越权。Lua 204、语法通过，规则 2840。 | 第二轮回放与自检未全结束。289 的另一次冻伤后黑暗死亡，守火时没有继续接战，取暖路线反复被 raid_area 拒绝。先登记场景，检查有武器时的接敌和点火位置，补猎犬最后一只到场及继续家务。 |
| 2026-12-23 | Codex SV · SV1 来袭前两轮补录 | 第 1 轮 4d8pmomn 为 12/32，存档巨鹿余 3932 血。第 2 轮 7nbo4y0w 为 0/1，31cuv65d 为 10/33，合计 10/34，均无执行错误。第二轮 V14 78911/22/33 和 V13 79011/22/33 各 3600 步 OK，其中 5 局各 1 次 WATER_TO_BANK 失败。 | 第二轮同源 289 号低温场景无光 10.0025 秒/日、黑暗失血 41.5、低温 47.96 秒/日。已在第 3 轮修改前登记为 home_winter_staged_dark。不同场景可共用一个快照，不能算成独立世界。 |
| 2026-12-23 | Codex SV · SV1 来袭第 3 轮停止修改 | 已在原修改上更新 raid_response、survival、farm、单测和场景。zg5kytrr 的 289 号搭火后 REACH_LIGHT 两次被 raid_area 拦下，无光 6.2275 秒/日、黑暗失血 100.05、低温 4.752 秒/日，一击、17 次闪避后饿死。290 号 29 次接近重排，无光 3.5672 秒/日、黑暗失血 0、低温 100.984 秒/日，冻死。设施均无损。三轮两份固定对照每轮 0/2 击杀。规则固定 2840，另扫新模块 17→17→23。 | [三轮记录](docs/reports/sv_existing_home.md)。新登记 2 个死亡场景，37 份快照校验通过。只等已启动的 35 项回放收尾，按用户要求停止改行为。待决定是否将火堆返回点、接战和补给合并规划。不降门槛。 |
| 2026-12-23 | Codex SV · SV1 来袭交接，未过，释放认领 | 第三轮 zg5kytrr 10/35，无执行错误，旧档日志 13 条巨鹿、8 条猎犬主动选择，未见熊獾。另一个 289 号回放理智为零死于恐怖尖喙，归到已有理智仲裁问题。三例新登记后 38 份快照校验通过，新增三例未另跑。Lua 204/204、Python 247/247、luac5.1、差异检查通过。V14 79111/22/33、V13 79211/22/33 各 3600 步 OK，其中三局各一次 WATER_TO_BANK 失败。 | 未在联机客户端点击或验证跟随实战、继续家务、熊獾和整波猎犬胜利。测试进程均已退出。无十日或百日验收，SV2–SV3 未开始。三轮未击杀，等待用户决定，下一步建议见报告。 |
| 2026-12-23 | Codex SV · SV1 火堆防守第 1 轮，未过 | 基于原改动修改 raid、raid_response、survival、combat_assist、village_gear、worker_dispatch 和 raid_response 单测。ccte5v7n 五份同源 289 回放均有巨鹿眼球掉落，固定 289 号暗夜剑 59 击，眼球 (-241.277,85.165)，设施损失 0，无光 0.15 秒/日，黑暗扣血 0，低温 10.067 秒/日。另三次损失 4、8、11，另两次死于黑暗，不能判守家通过。290 号巨鹿已休眠，未击杀，D243 饿死。Lua 204、Python 247、语法通过，固定规则 2837。 | 全库与独立 Gym 在后台。新证据指向预警时无移动照明、战场离家不够远、击杀后光照断档，以及读档时附近实体在角色恢复前已休眠。按对应账登记后继续。 |
| 2026-12-23 | Codex SV · SV1 火堆防守第 1 轮补录、第 2 轮固定对照未过 | ccte5v7n 10/38，V14 79311/22/33、V13 79411/22/33 全部 3600 步，5 次 WATER_TO_BANK 失败。第 2 轮修改 raid、raid_response、retreat、survival、worker_dispatch 和单测。pikrhhrw 中预警前 289 从冰箱取出发光浆果和肉干，吃下后照明不足，D241 黑暗死亡。290 恢复时巨鹿正常攻击，奶奶接近后反复撤离，冻死且设施损失 4。 | Lua 204、Python 247，固定清单 2836。5u4razex 其余回放和 Gym 进行中。restored_meal 的历史 287 号缺 meta，改用同批同死因且两分片 290 摘要均一致的 live_freeze 副本单独重跑，保留原校验。下一轮先锁定浆果照明和空手接敌的失败。 |
| 2026-12-23 | Codex SV · SV1 火堆防守第 2 轮交接，未过 | pikrhhrw、5u4razex、h3xcsdml 同摘要，去重 12/40。V14 79511/22/33、V13 79611/22/33 各 3600 步，5 次 WATER_TO_BANK 失败。defense_return 的 64 次攻击中 59 次针对巨鹿，5 次针对爬行恐惧，火堆晚于最后一击。 | 登记 3 例，第三轮替换受光、农具接敌和补给判断，补原版光源唤醒和家外接触时布置战场。Lua 204/204，Python 247/247，固定清单 2836，另计应答模块 37。1j3_25_w 正在跑 43 例，未验收。 |
| 2026-12-23 | Codex SV · SV1 火堆防守第 3 轮固定快照未过，停改行为 | 1j3_25_w 固定 289 先建火堆再打巨鹿 59 次，52 次闪避，0 战斗失血、0 设施损失，眼球 (-327.458,62.877)。16 次攻击距火堆不超过 8。战后低温 1.033 秒/日、无光 6.1 秒/日、黑暗失血 0，理智最低 0。固定 290 返程有效性检查中断，预警后未获火堆许可，冻死，低温 157.635 秒/日，损失 3。 | 同源 289 六局共 65/352 次攻击在火堆附近。一次接敌前被拆 8 处。固定清单加应答模块三轮 2863 → 2868 → 2871 → 2873。停止加规则，剩余场景和 Gym 运行中。 |
| 2026-12-23 | Codex SV · SV1 火堆防守三轮停手，未过，释放认领 | 第三轮修改 equipped_light、raid、raid_response、survival、village_gear、两份单测、deaths.json，补报告和计划。1j3_25_w 来源 43/43、回放 13/43、无执行错误，共同 38 例三轮通过 10、12、12。新例仅 glow_departure 通过。luac5.1、Lua 204、Python 247、差异检查通过。V14 79711/22/33、V13 79811/22/33 均跑满 3600 步，3 次 WATER_TO_BANK 失败。 | 本轮进程已退出，未验矮星实战，未跑五档十日、36 日和百日。详见报告三轮停止点。待用户决定是否继续重做交战选位与预警后补给。保留现有门槛和制作权限，SV2–SV3 未开始。 |
| 2026-12-23 | Codex SV · SV1 用户补充后理智与走位第 1 轮，未过 | 新增 home_winter_raid_sanity，修改 raid_response、combat_duel、survival、worker_dispatch 和两份单测。qk3aj1na 固定 289 号 59 击，18 次在篝火 8 以内，理智 150.6 → 71.8，第 605 秒收剑，第 653 秒猎犬预警重新装备，最终为零。疯狂 125.93 → 107.91 秒/日。固定清单 2835，另计应答 41。Lua 204、Python 247。 | 44 例和独立 Gym 在后台。巨鹿后的休整和猎犬预警共用同一把耗理智的武器，原先只在巨鹿尸体还在时才尝试收剑。先登记回放，下一轮改为接敌再装备，脱战后按实际威胁和手持装备收起。 |
| 2026-12-23 | Codex SV · SV1 理智与走位第 1 轮交接，未过 | qk3aj1na 10/44，无运行错误，V14 80111/22/33、V13 80211/22/33 各 3600 步 OK，三次浇水动作失败。七例预警前完整回放六次击杀且设施无损，六次击杀后理智均归零。另一次触手尖刺 63 次攻击后冻死。 | 两例已登记。第 2 轮改 raid_response、village_gear、worker_dispatch 和单测，等到接敌才拔耗理智的武器，安全返程再次检查手部，已在追来的巨鹿前守住火堆。Lua 204、Python 247、来源 46/46，固定清单 2835，另计应答 41。0m6c16j5 进行中。 |
| 2026-12-23 | Codex SV · SV1 理智与走位第 2 轮固定档，未过 | 0m6c16j5 预警前完整九例七次击杀。固定 289 号理智最低 54.4，疯狂、冷伤、黑暗伤害均为零，无光 0.283 秒/日。战后收剑和普通进食生效，未证实专用随身回理智料理。warning_freeze 低温 82.204 秒/日，64 击均远离篝火，冻死。 | 全库仍在后台。第三轮先登记提前退出一直直走导致的偏离。理智沿用 sword_recovery，检查猎犬实际接战后脱战仍未收剑。 |
| 2026-12-23 | Codex SV · SV1 理智与走位第 2 轮交接，未过 | 0m6c16j5 通过 16/46，无运行错误。sword_recovery 过，duel_drift 未过。290 号同源六次均无攻击且冻死，固定例草木足够，预警已结束，等待制作授权。V14 80311/22/33、V13 80411/22/33 跑满 3600，四次浇水失败。 | 第 3 轮补 early_exit，改 combat_duel、raid_response、worker_dispatch 和两份单测。提前和即时闪避共用同一处火源，猎犬安全间隙允许收剑；两例先失败后通过。语法、Lua 204、Python 247、来源 47/47 通过。1hcwabx6 后台回放，未改制作权限。 |
| 2026-12-23 | Codex SV · SV1 理智与走位三轮停手，未过，释放认领 | 1hcwabx6 通过 19/47，无执行错误。原六例三轮疯狂 101.61、12.63、11.24 秒/日。预警前十例均击杀且设施无损，三例进入疯狂。固定 290 号三轮零攻击，均冻死。固定清单 2836 → 2835，加应答 2873 → 2876。V14 80511/22/33、V13 80611/22/33 各 3600 步 OK，五次浇水失败。语法、Lua 204、Python 247、差异检查通过。 | 详见报告。已结束测试，未验真人对话、矮星、专用回理智料理、五档十日、36 日和百日。未改权限。待决定是否继续统一接敌与反击选位，是否允许把仅限本次巨鹿主动应战的普通火堆制作权限延续至事毕。 |
| 2026-12-23 | Codex SV · SV1 用户批准继续 | 开发隔离环境默认通过所有玩家授权，沿用主动应战，正式服保留玩家界面和权限选择，不再把开发批准限定为巨鹿预警。未授权修改物资、属性、玩家指令或主线开关。 | 用户允许短暂疯狂十几秒，出现来袭暗影怪就击杀。按单次连续不足 20 秒、恢复正常且有接战则核对原版击杀记录，仍检查理智不归零与五日净变化。 |
| 2026-12-23 | Codex SV · SV1 开发授权第一轮，未过 | 改 modmain、craft_permission、raid_response、train、observe、death_scenarios、deaths 和测试。w2tmbflo 旧档 290 号七局均正常建火，零制作请求，低温合并 8.02 秒/日，三死，零击中。289 号已确认原版爬行恐惧击杀一次。Lua 204、Python 248、来源 48/48。 | 全库与 Gym 后台。浇水壶无攻击磨损却只有空手伤害，被当成装备，返回仓库边缘时绕路。登记失败再改取装。玩家游戏仍询问，开发许可不写存档。 |
| 2026-12-23 | Codex SV · SV1 开发授权第 1 轮交接，未过 | w2tmbflo 22/48，零运行错误，5293 条角色采样全部开启开发授权，零人工制作请求。V14 80711/22/33、V13 80811/22/33 均 3600 步 OK，四次浇水动作失败。290 号原六例只算首死前低温 65.96 → 9.74 秒/日，设施损失 33 → 40。 | 第 2 轮改 raid_response、village_gear 与单测。补死亡场景 raid_weapon，更新 survival_daily、death_scenarios、home_trial 和测试，按原生帧数精确区分 599 和 600 帧。Lua 204、Python 249，来源 49/49，t88g4bci 后台复验中。 |
| 2026-12-23 | Codex SV · SV1 开发授权第 2 轮交接，未过 | t88g4bci 22/49，零运行错误，5552 条开发授权、零制作请求。V14 80911/22/33、V13 81011/22/33 均 3600 步 OK，四次浇水动作失败。同源 289 号六例均击杀且设施无损，290 号六例 119 击，低温 1.80 秒/日，无光 8.78 秒/日，六例均在首次攻击前遭巨鹿激光破坏。 | 第 3 轮登记 postcombat 死亡，替换黄昏守点直接等待。改 raid_response、survival、raid_response 单测与 deaths.json。语法、Lua 204、Python 249、来源 50/50，imrnro2k 后台复验中。 |
| 2026-12-23 | Codex SV · SV1 开发授权第 3 轮交接，未过，按三轮规则停手 | imrnro2k 24/50，零运行错误。三轮共同 48 例各通过 22 例，固定规则 2835，含单列五模块 3504 → 3504 → 3503 → 3503。V14 81111/22/33、V13 81211/22/33 均 3600 步 OK，四次 WATER_TO_BANK 失败。5658 条开发授权、零制作请求。全库暗影怪击杀 2/5。289 号十次均击杀巨鹿，四次夜间死亡。 | 290 号同源六次低温 7.81 秒/日、无光 5.29 秒/日，损失 50 处。三轮 18 次首次破坏均早于首次有效攻击。取武器、退避与守火争用时机。[三轮证据与建议](docs/reports/sv_existing_home.md#开发授权三轮停止点)。未验真人联机、矮星实战、五档十日、过冬及百日。未提交、未上传。 |
| 2026-12-24 | Codex SV · SV1 引离第 1 轮接敌检查，未过 | 按用户批准续做，改 raid_response、worker_dispatch、survival、observe、death_scenarios、deaths、相关单测与报告，均在已有工作区基础上增量修改。dutn20fr 原 290 号同源六例低温及无光均 0 秒/日，损失 36 处，巨鹿转向 0/6。原版栅栏是 wall，采集路径也会拒绝攻击目标本身。语法、Lua 204、Python 250、来源 51/51。 | 第 2 轮先登记 fence 死亡，替换 field_safety、raid_response 的接近路径，普通任务不放行目标。单测补墙目标、其他敌人和黑暗，Lua 204、Python 250、来源 52/52。第一轮全库和 Gym 后台，第二轮已排队。 |
| 2026-12-24 | Codex SV · SV1 引离第 1 轮交接，未过 | dutn20fr 全库 27/51，零运行错误，V14 81311/22/33 与 V13 81411/22/33 全部 3600 步 OK，五次浇水失败。289 号同源六次均家外击杀，四次到火堆，设施无损，一次战后死亡。290 号十例未触发引离。 | 已在报告记下原因。第 2 轮 0_mlwts1 后台中，固定清单 2835，含单列模块 3503。 |
| 2026-12-24 | Codex SV · SV1 引离第 2 轮接敌检查，未过 | 0_mlwts1 第 290 号 11 例均拉到仇恨且首死前无设施损失，全部死亡。六例对照 56 段引离，战斗失血 128.52/日。raid_dark 第 30.6 秒建火，31.8 秒被击杀。 | 第 3 轮先登记 handoff，按原版追击范围连续引离，提前接通闪避与守点战斗。改 raid_response、combat、combat_duel、raid_response 单测及 deaths，Lua 204、Python 250、来源 53/53，排队等待上轮完成。 |
| 2026-12-24 | Codex SV · SV1 引离第 2 轮交接，未过 | 0_mlwts1 18/52，零运行错误。4647 条开发授权，零制作请求。V14 81511/22/33、V13 81611/22/33 六世界各 3600 步 OK，三次浇水失败。289 号十例九次家外击杀，损失一处，三死。 | 第 3 轮 qnztonzf 已启动，固定规则 2835，同口径计入 combat、field_safety 与之前五模块后，前轮和三轮均为 3616。 |
| 2026-12-24 | Codex SV · SV1 巨鹿引离第三轮交接，未过 | 三轮改 wicker_{raid_response,worker_dispatch,survival,field_safety,combat,combat_duel}.lua、playtest/{training/{deaths.json,observe.lua},death_scenarios.py,test_death_scenarios.py,unit/raid_response.lua}、计划单及 sv_existing_home.md。第三轮语法、Lua 204、Python 250、来源 53/53 通过。qnztonzf 全库 15/53，零执行错误。V14 81711/22/33 与 V13 81811/22/33 各 3600 步 OK，五次浇水失败。扩展清单仍 3616。 | 289 号 8/10 家外击杀。290 号 12/12 破坏前转向，2/12 同到火堆，0 击杀，8 死，损失 13 处。引离仍被反复取消。未验证联机、矮星、五档新增 10/36/100 日。按三轮规则停手，待用户决定是否提前备战并取消引离途中制甲和折返，见[三轮停止点](docs/reports/sv_existing_home.md#巨鹿引离三轮停止点)。 |
| 2026-12-24 | Codex SV · SV1 巨鹿备战第 1 轮接敌，未过 | 按授权在原工作区增量改 raid_response、combat_gear、village_gear、survival、deaths、combat_gear 和 raid_response 单测、报告。9i_ojiez 语法、Lua 204、Python 250、快照 54/54 通过。固定 2835，扩展 3616，含 combat_gear 前后均 3728。 | 290 号六例 2 次同到火堆，零击杀，六死，损失 4 处，战斗失血 173.10/日。全库与 Gym 后台。下一轮先登记 raid_weapon 的失守，处理未点火时闪避退回普通撤退的问题。 |
| 2026-12-24 | Codex SV · SV1 巨鹿备战第 2 轮接敌，未过 | 9i_ojiez 全库 14/54，零执行错误，V14 两路端口占用待重开。hpk8yrsa 改 raid_response、survival、raid_response 单测和场景库，语法、Lua 204、Python 250、快照 55/55 通过。 | 290 号六例 1 次同到火堆，零击杀，六死，损失 7 处，战斗失血 239.66/日。第二轮全库与 Gym 后台。先记录 raid_dark，第三轮处理第一次挥击与到位后的折返。 |
| 2026-12-24 | Codex SV · SV1 巨鹿备战第 3 轮接敌，未过 | hpk8yrsa 全库 20/55，零执行错误。09cmfwt0 改 raid、raid_response、survival、raid_response 单测、deaths 和报告。语法、Lua 204、Python 250、来源 56/56 通过。固定 2835，扩展 3616，含 combat_gear 3728，三轮不变。 | raid_dark 第 29 秒建火，第 37.8 秒同到火堆，后续仍有普通撤退，219 秒战死。全库及 Gym 尚在跑。范围外另记 Wickerbot RECORDER 的 json.lua:151 gsub 类型错误，改前 qnztonzf 已有 29 例，可能漏记部分诊断事件，未改记录器。 |
| 2026-12-24 | Codex SV · SV1 巨鹿备战三轮交接，未过 | 在既有改动上增量修改 wicker_{raid,raid_response,survival,combat_gear,village_gear}.lua、playtest/{training/deaths.json,unit/{combat_gear,raid_response}.lua}、计划单和报告。全库 14/54、20/55、17/56，均无执行错误；三轮 V14 和 V13 共 18 世界跑满 3600 步，14 次 WATER_TO_BANK 失败。末轮 35 个 Master.log 有既有 RECORDER 告警，范围外只记。 | 第三轮晚接手六例 5 建火、3 同到、0 击杀、6 死，早接手十例 6 家外击杀、4 死、损失 3 处，5 例有黑暗伤害。未验联机、矮星、五档新增 10/36/100 日。按三轮规则停，待用户决定是否保留原危局并增加自然备战后连续运行与读档接手对照。见[三轮停止点](docs/reports/sv_existing_home.md#巨鹿备战三轮停止点)。 |
| 2026-12-24 | Codex SV · SV1 失守原因复核，未过 | 仅改计划单、docs/reports/sv_existing_home.md。比对原版源码、旧档库存、逐次动作和原版伤害。sv1-post-compare-q1thm4i8 同版四路 16 倍读档到 D243，零执行错误，均家外击杀且无损，只有两次同到火堆。无光 5.03–6.27 秒，黑暗伤害 0。对应连续运行三例有黑暗伤害。 | 备草跟火把一起被降级，空矿工帽、猎犬催离和回家寻光冲突，萤火虫靠近熄灭，失败后等待 4 秒。另查到激光沿射线后退和脱离火堆后回落普通撤退。旧危局未过，详见[复核](docs/reports/sv_existing_home.md#sv1-巨鹿和战后黑暗失守复核)。未改 Lua，未重跑全库、Gym 或百日。按三轮规则待用户决定是否继续修改。 |
| 2026-12-24 | Codex SV · SV1 紧急寻光短测，未过 | 改 wicker_dark、robot/actuator、unit/darkness、deaths、计划单和报告。8cif89cx 固定十例无光 8.076 → 1.467 秒/日，黑暗失血 19.954 → 5.148/日，损失 3 → 8。Lua 204、Python 250、58 来源通过，规则 2835/3728/4759 持平。 | 两个新键仍有无光。[冬季照明对照](docs/reports/sv_existing_home.md#sv1-冬季照明对照)。全库和 Gym 继续后台核对，下一步拆分火堆备料。 |
| 2026-12-24 | Codex SV · SV1 寻光全库与备料五档，未过 | 8cif89cx 18/58，V14、V13 共六世界跑满，3 次浇水失败。wicker_survival、wicker_provisions、unit/climate_trip、deaths、报告和计划单拆分火堆备草，规则 2834/3727/4758。sv1-winterlights-mpy5ae_d 五档均新增三日、无黑暗伤害，春/冬/257 仍有地表无光 3/1/1 帧。 | [五档数据与接管条件](docs/reports/sv_existing_home.md#sv1-冬季备料五档短测)。Love LXX 两趟带回 0、15 颗，plant-demon 晾肉架被巨鹿毁。3q5_794d 同版回放中，待核对备草和猎犬往返。 |
| 2026-12-24 | Codex SV · SV1 备料同源短测，未过 | 3q5_794d 固定十例均按两堆火取草，光照核账无光 1.466 → 0.572 秒/日，黑暗失血 5.147 → 0/日。九次家外击杀、一死、损失两处。新键 fire_stock 死于巨鹿。 | 返程照明不足仍打断迎战点候场。下一步预制并核对能维持的光源，保留指令和权限。全库、Gym 后台中。 |
| 2026-12-24 | Codex SV · SV1 备料全库补录，未过 | 3q5_794d 20/59，执行错误 0，原 18 个光照键计入无光 0.852 秒/日、黑暗失血 0，五例提前终止。两版 Gym 六世界跑满，四次 WATER_TO_BANK 失败，37 份 Master 有旧 RECORDER 报错。 | 同一冬档火堆材料和应急火把已拆分。下一轮 1pj8io2g 检查预警时原版预制和候场期间折返。 |
| 2026-12-24 | Codex SV · SV1 猎犬候场短测，未过 | 1pj8io2g 改 survival、retreat、raid_response、decision、对应单测、deaths、计划和报告。十例无光 0.572 → 0.203 秒/日，黑暗失血 0，返程照明不足 77 → 8 次。规则 2833/3726/4757。Lua 204、Python 250、来源 60 通过。 | 新键无光 0.30 秒。三次建火被 cold 中断，按实测降温提前部署。全库和 Gym 后台中。[候场数据](docs/reports/sv_existing_home.md#sv1-猎犬预警照明归类)。 |
| 2026-12-24 | Codex SV · SV1 候场全库及接手失守，未过 | 1pj8io2g 23/60，原 18 个照明键无光回升到 2.058 秒/日、黑暗失血 12.683/日。V14 端口忙的零帧世界还需补。降温前部署改 survival 和 unit/climate_trip，Lua 204、Python 250、规则 2832/3725/4756。 | [十日试验](docs/reports/sv_existing_home.md#sv1-降温前部署与原档十日试验)发现 plant-demon 火炉被拆，回家身上缺木、箱内有木仍冻死。春档做饭时被眼球草杀死。先固定两例，下批起加入全库，当前 hq_ol7gu 已冻结 61 例。 |
| 2026-12-24 | Codex SV · SV1 降温前布火与十日验证，未过 | sv1-winterlights-6brkt74r 仅 Love LXX 单档通过光照。冬、257 活满十日但有地表无光，春、plant-demon 已死。新增 home_lost_furnace_cold、home_cooking_eyeplant 来源校验通过。hq_ol7gu 十例无光 0.461 秒/日、黑暗失血 0，避寒折返下降但无光反弹。 | [十日账与条件](docs/reports/sv_existing_home.md#sv1-降温前部署与原档十日试验)。额外五键中一例在同一个被拒绝位置三次尝试生火后死亡，下一步修执行前选址。全库与两版 Gym 待补录。 |
| 2026-12-24 | Codex SV · SV1 候场及降温轮补录，未过 | 1pj8io2g 的 82933 补跑 3600 帧通过。hq_ol7gu 全库 22/61，原 18 个照明键计入无光 2.058 → 0.414 秒/日、黑暗失血 12.683 → 0/日，四例提前终止。两轮两版 Gym 分别 4 次 WATER_TO_BANK 失败。 | 已登记 [预警中建火](docs/reports/sv_existing_home.md#sv1-预警期间紧急建火归类) 单测先红后绿，64 例回放中。 |
| 2026-12-24 | Codex SV · SV1 预警建火短测，未过 | vi5v_93_ 改 survival、unit/climate_trip、deaths、计划及报告。新键 D243 无光和损失均零，十例无光 0.461 → 0.606 秒/日，黑暗失血 0。Lua 204、Python 250、来源 64 通过，规则持平。 | 三例无灯出门迎战猎犬。先查分段离家的选点和补料，64 例全库及 Gym 待补录。 |
| 2026-12-24 | Codex SV · SV1 预警建火全库补录，未过 | vi5v_93_ 25/64，blocked_fire 通过。原 18 个照明键计入无光 0.923 秒/日、黑暗失血 7.389/日。两版 Gym 六项最终满帧，5 次 WATER_TO_BANK 失败。 | [猎犬预警首段照明](docs/reports/sv_existing_home.md#sv1-猎犬预警首段照明归类) 新键和预制取料已接入。zknr1g6t 与 sv1-winterlights-a8h5w1jt 并行核账。 |
| 2026-12-24 | Codex SV · SV1 猎犬首段与五档接手，未过 | 改 survival、raid_response、retreat、对应单测、deaths、计划及报告。zknr1g6t 冬十例计入无光 0.606 → 0.018 秒/日，650 秒后归零，黑暗失血 0，设施损失 11。规则 2830/3724/4755。Lua 204、Python 250、来源 65 通过。 | [五档十日核账](docs/reports/sv_existing_home.md#sv1-首段照明五档十日核账) 仅 plant-demon 满十日，激光损失 30。新增四例死亡，来源已核对。65 例全库和 Gym 后台中，下一步雨中临时火。 |
| 2026-12-24 | Codex SV · SV1 猎犬首段全库补录，未过 | zknr1g6t 26/65，depart_dark 通过。原 18 个照明键无光 1.429 秒/日、黑暗失血 6.897/日。V14 与 V13 均满帧，5 次 WATER_TO_BANK 失败。 | 黑暗失血全部来自雨夜营火。已补 [续火场景](docs/reports/sv_existing_home.md#sv1-雨夜驻点续火归类) 和单测。8wmaf_jp 70 例后台中。 |
| 2026-12-24 | Codex SV · SV1 雨夜续火，按三轮规则停手，未过 | 改 survival、retreat、raid_response、unit/climate_trip、unit/retreat_routes、deaths、计划和报告。8wmaf_jp 28/70，雨夜新键零无光，18 键无光 1.702 秒/日、失血 6.924/日。Lua 204、Python 250、来源 70 通过，V14/V13 六世界满帧，6 次 WATER_TO_BANK 失败。 | [三轮证据及定位](docs/reports/sv_existing_home.md#sv1-预警照明三轮停止点)。Love LXX 空灯到家外后等待约 273 秒，未建立过夜照明，死于黑暗。另有预制后未放火的轨迹，具体拒建原因未证实。待用户决定是否按原门槛统一出发与驻点照明检查。 |
| 2026-12-24 | Codex SV · SV1 四角色协作已落地，照明未过 | 配置 sv_combat、sv_daily、sv_dev、sv_test，更新本地 AGENTS、计划和 [协作说明](docs/design/SV_TEAM.md)。四份 TOML 解析通过。三方独立复核了原始记录。 | 39 个是实采量，短暂减速时触发返程。空灯守点到死未见接敌证据。测试确认固定 18 键只有 14 组双分片来源。保留三轮停止点，继续只读核账。 |
| 2026-12-24 | Codex SV · SV1 跨场景复核交付，照明未过 | 新增 playtest/sv_compare.py、test_sv_compare.py，更新 [SV_TEAM](docs/design/SV_TEAM.md) 与计划。测试独立重算四批 72 项，固定键无光 0.414→0.923→1.429→1.702 秒/日，按 14 组来源等权 0.519→1.215→1.903→2.916。新工具拒绝 90 秒截尾，原 475 秒回放有效。Python 257 项通过。 | 四角色实跑，由主会话承担开发，未验证桌面端自动发现。未改 Lua，未开新 Gym 或老档试验。保留原三轮停止点。下一机制候选是取代仅凭距离允许守点的判断，出发与驻守复核可持续照明，覆盖换武器、追击和转攻建筑反例。 |
| 2026-12-24 | Codex SV · SV1 未接敌照明补给第一轮，未过 | 改 survival、retreat、raid_response、observe、deaths、单测 climate_trip、giant_raid、raid_response、计划和报告。新增两处回归改前失败，改后 Lua 204、Python 257、来源 70 通过。规则 2829/3723/4754，V14、V13 各三世界 83811/22/33 满帧，各有一次 WATER_TO_BANK 失败。 | 冻结 9da48836256e，n4hxko9x 全库和 20261224-212153-n53jmg4g 五档十日均在跑。冬档 12.7 秒 351 次换帽，确认生前无光 4 帧，冻死。继续核查装备冲突，不扣死亡动画帧。 |
| 2026-12-24 | Codex SV · SV1 冬档首日复现入口 | 改 train、test_death_scenarios、deaths，双分片均为原始接管摘要才执行 resident.lua，仍不创建家或补库存。Python 9 项通过。z3p2df1y 在冻结 9da48836256e 下加载 281，首日有驻留并过清晨。 | 本次回放未触发连续换帽，不能据此判断已修。另用装备冲突和定点归置场景覆盖。 |
| 2026-12-24 | Codex SV · SV1 第一轮五档十日短试验，未过 | n53jmg4g 计入无光 0.1229 秒/日，黑暗失血 0/日。只有 plant-demon 十日照明达标，家有损。另三死，一档十日有四帧普通无光。[逐档数据](docs/reports/sv_existing_home.md#sv1-驻守与作业照明复核) | 规则含 native_actions 4790 → 4789。补记巨鹿激光与眼球草死亡，战斗和体温不在本轮改动内。 |
| 2026-12-24 | Codex SV · SV1 第二轮作业照明，未过 | 改 dark、native_actions、raid_response、survival、unit/darkness、unit/raid_response、deaths、light_scenarios、计划和报告。以动作后可用光替换原地亮度判断，防拆家期间补给。Lua 204、Python 258、来源 73 通过，规则 2829/3723/4754/4789。 | 冻结 ff6b9b7200eb，p187isrg 五档并行中。Gym 和全库按端口余量排队。 |
| 2026-12-24 | Codex SV · SV1 驻守第一轮全库，未过 | [固定对照](docs/reports/sv_existing_home.md#sv1-驻守与作业照明固定对照) n4hxko9x 31/70，原18键 1.702 → 0.123 秒/日，扩展27键 1.560 → 0.214，黑暗失血均降为 0。执行错误 0，41 份 Master 有 RECORDER 错误。 | 空灯键未见巨鹿，雨夜驻点退化。第二批 257 档是黄昏接手，月蛙击杀时有光。用原双片摘要固定首夜。 |
| 2026-12-24 | Codex SV · SV1 黄昏首夜回放入口 | 改 death_scenarios、test_death_scenarios、deaths、计划和报告。只接纳两个分片都匹配原档及锁定摘要的原始交接。月蛙首夜 359 从 D257 至 D259，旧判据不变。Python 针对性 10/10，来源 74/74。 | 新键在第二轮 73 键冻结后加入，下批跑。月蛙是否出现和是否断光仍须另核。 |
| 2026-12-24 | Codex SV · SV1 第二轮五档，未过 | [逐档证据](docs/reports/sv_existing_home.md#sv1-驻守与作业照明固定对照) p187isrg 无光 0.07684 秒/日，暗伤零，春档十日有14帧无光，只有 plant-demon 过十日照明。三死。V14/V13 六世界 83911/22/33 满帧，动作失败 0。 | 冬档首个幽灵样本增加 54 帧，照计。vomyc4cw 已冻结运行。下查普通出发与返程的照明路径，不改战斗、温度和计时。 |
| 2026-12-24 | Codex SV · SV1 第三轮出发与返家照明，未过 | 改 robot/actuator、wicker_dark、wicker_native_actions、unit/darkness、unit/failure_reasons、deaths、light_scenarios、计划和报告。三处改前失败，改后 Lua 204、Python 259、来源 76 通过。规则四口径不变。 | 冻结 7857dd56f060，mu5cnqa0 五档运行中，Gym 和全库排队。[家务原账](docs/reports/sv_existing_home.md#家务核对)看到金块、树枝反复存取，农务与火龙果任务互换锄镐，另记后续，未改其它账。 |
| 2026-12-24 | Codex SV · SV1 第二轮全库，未过 | vomyc4cw 28/73，新增冬档过，另两项失败。固定 18/27 键分别退化到 0.302/0.262 秒/日，黑暗失血均为 0。43 份 Master 有 RECORDER 错误。 | [交叉复核](docs/reports/sv_existing_home.md#sv1-归类--燃料和出手位) 体温键的猎犬追击触发 919 次攻击拒绝。第三轮短测冬档十日仍有 56 帧无光，疯狂 429.53 秒未恢复，低温 18.93 秒，另留相应账。 |
| 2026-12-24 | Codex SV · SV1 第三轮五档十日，未过 | [第三轮实测](docs/reports/sv_existing_home.md#sv1-归类--燃料和出手位) mu5cnqa0 三档十日，仅 plant-demon 照明达标。计入无光 0.51243 秒/日，黑暗失血 2.86807/日。V14/V13 六世界 84011/22/33 满帧，四次 WATER_TO_BANK 失败。 | 9z8s762l 正跑冻结 76 键。五档均有 RECORDER 错误。春档黄昏归置、夜间燃料不足，Love 实采 16 后跨片有两帧符合豁免，死于巨鹿。 |
| 2026-12-24 | Codex SV · SV1 第四轮过夜用量和实际光照，未过 | 改 fire_fuel、climate、inventory、survival、dark、raid_response、robot/actuator、unit/climate_trip、unit/darkness、unit/raid_response、deaths、light_scenarios、计划和报告。Lua 204、Python 259、来源 78 通过。规则 2828/3722/4753/4788，含 inventory 4845。 | e20c76f9a55c 冻结。五档 v4whoec2 运行中，待上一批释放端口后执行 Gym 和 78 键。 |
| 2026-12-24 | Codex SV · SV1 独立反例复核 | 灯具和第二个敌人各两种条件的组合已实测。固定光下误放行有第二只敌人的出击，增加矿帽又误拒绝单敌。主因是两种灯具使用不同的通路检查。见[第四轮复核](docs/reports/sv_existing_home.md#sv1-归类--燃料和出手位)。 | 另记 plant-demon 1685.9–1727.6 秒造金斧、丢下、再造，耗 12 枝 6 金，未见砍树。未改工具归置。保留第四轮冻结版本。 |
| 2026-12-24 | Codex SV · SV1 跨基地复核 | 生活、战斗、测试分别核对换帽、接敌和库存回执。开发在内存中复现无效已戴灯具压住备用提灯。实测冬档 15.3 秒换帽 460 次。见[归类](docs/reports/sv_existing_home.md#sv1-第四轮跨基地复核)。 | plant-demon 第三个黄昏缺观测，计未过。冰箱实际增加 18 颗。保留失败与缺数，等两批固定场景结束。 |
| 2026-12-24 | Codex SV · SV1 第三轮场景库未过 | 9z8s762l 通过 31/76。固定 18、27 键分别从 0.302、0.262 升至 1.071、0.594 秒/日，黑暗伤害零，最大单例春档灯具 13.73 秒。 | [复核](docs/reports/sv_existing_home.md#sv1-第四轮跨基地复核)。固定批已连续两轮退化。 |
| 2026-12-24 | Codex SV · SV1 第四轮五档未过 | v4whoec2 计入无光 0.51243 → 0.01600 秒/日，暗伤 2.86807 → 0/日。仅春档十日照明通过，16 株草被烧。冬档和 257 档仍有地表无光，plant-demon 缺黄昏数据，Love LXX 巨鹿死亡。 | [逐档数据](docs/reports/sv_existing_home.md#sv1-第四轮跨基地复核)。待 78 键同源复核。 |
| 2026-12-24 | Codex SV · SV1 第四轮并行自检 | V14、V13 各三世界，84111/22/33 全部 3600 帧，两个版本各两次 WATER_TO_BANK 失败。 | 同摘要 e20c76f9a55c 的 78 键回放 ythcovj9 在跑。 |
| 2026-12-24 | Codex SV · SV1 同源冬档复核 | [四轮时间线](docs/reports/sv_existing_home.md#sv1-冬档第-298-号回放的出发时机)。两次入暗都在 363 秒才走最后一段。火堆已经预制，首段无光 12.43 秒，暗伤 100.05，未接战。 | 已定位通路与部署共用的时间缺口。保持冻结，等 ythcovj9 全部 78 键。 |
| 2026-12-24 | Codex SV · SV1 驻守与作业照明三轮停止，未过 | [停止点与数据](docs/reports/sv_existing_home.md#sv1-驻守与作业照明三轮停止点)。ythcovj9 全库 23/78，零运行错误，43 份 Master 有记录器错误。固定 18 键 0.123 → 0.302 → 1.071 → 3.143 秒/日，27 键 0.214 → 0.262 → 0.594 → 2.568。五档改善，规则未增。 | 提前确认预制火堆，未核实走到并生火之前光照是否持续。三轮规则触发，已停行为修改、释放认领。待用户决定是否保留原门槛恢复，按共同的动作时间预算替换分散检查。 |
| 2026-12-25 | Codex SV · 用户取消三轮停手规则 | 修改本地 AGENTS、计划、生存线协作说明、sv-dev.toml、接管报告。按最新指示取代原三轮停手要求，历史记录保留。四份 TOML 解析和 git diff --check 通过。未改行为。 | SV1 仍未过，按原门槛恢复预警离家至实际点亮的连续照明验证。 |
| 2026-12-25 | Codex SV · SV1 第五轮照明预检 | 改 wicker_survival、retreat、dark、fire_fuel、bulb_expedition，unit/raid_response、retreat_routes、darkness、climate_trip、bulb_expedition，light_scenarios、计划和报告。Lua 204、Python 259、双分片来源 78 通过。规则 2828/3722/4746/4781/4838。 | [归类与反例](docs/reports/sv_existing_home.md#sv1-第五轮预警照明连续性)。实机回执和速率另核。 |
| 2026-12-25 | Codex SV · SV1 第五轮并行自检 | V14、V13 各三个种子 84211/22/33 均跑满 3600 帧，每次有一次 WATER_TO_BANK 失败。 | [同代码五档与回放](docs/reports/sv_existing_home.md#sv1-第五轮预警照明连续性) 在跑，待核速率。 |
| 2026-12-25 | Codex SV · SV1 第五轮回执复核 | 冬档换帽循环在原时间窗未再出现，仍然冻死。home_shelter_dark 暗伤降至零，仍有 0.20 秒无光。 | 继续核查整批，未勾选。 |
| 2026-12-25 | Codex SV · SV1 第五轮五档未过 | [五档及归类](docs/reports/sv_existing_home.md#sv1-第五轮预警照明连续性)。sgh8xycf 计入无光 0.24615 秒/日，暗伤 2.08075 HP/日。两档满十日，黑暗、低温、火灾各一死。 | 新增三份死亡来源。先验证返程和缺测，不改其他账。 |
| 2026-12-25 | Codex SV · SV1 第六轮返程反例 | [归类与回执](docs/reports/sv_existing_home.md#sv1-第六轮照明补给返程与黄昏盘点)。已验证稀疏路段、短路受阻、插单和到位。 | 黄昏试验观察器等待上轮回放完成后启用，保持同批版本一致。 |
| 2026-12-25 | Codex SV · SV1 第五轮结算及第六轮预检 | [第五轮 28/78](docs/reports/sv_existing_home.md#sv1-第六轮照明补给返程与黄昏盘点)。固定 18、27 键无光 1.793、1.575 秒/日。第六轮改 bulb_expedition、死亡与照明场景、observe、unit/bulb_expedition 和 dusk_stock。语法、Lua 205、Python 259、81 份来源通过。 | 规则 2828/3722/4751/4786/4843，已启动第六轮。 |
| 2026-12-25 | Codex SV · SV1 第六轮并行自检 | V14、V13 各三世界 84311/22/33 运行完成，每次有一次 WATER_TO_BANK 失败。 | 五档 iqnqg4zf 与 81 键 ltepyihd 同摘要 aa970adb5298，待核验。 |
| 2026-12-25 | Codex SV · SV1 第六轮五档未过 | [实测](docs/reports/sv_existing_home.md#sv1-第六轮照明补给返程与黄昏盘点)。计入无光 0.49179 秒/日，暗伤归零，plant-demon 过十日光照但损失七项。Love LXX 采 16 带回 13，冰箱实收 11。 | 新增三份死亡来源。继续验证追击越出光区，保留防御闪避。 |
| 2026-12-25 | Codex SV · SV1 第七轮预检 | [追击和候场补给](docs/reports/sv_existing_home.md#sv1-第七轮夜间追击与候场补给)。修改 dark、combat_movement、combat_group、combat_duel、actuator、light_control、survival、raid_response、三组单测与场景库。Lua 205、Python 259、84 个回放来源均通过。 | 扩展计数 4978 → 4977。排队等待第六轮回放释放端口。 |
| 2026-12-25 | Codex SV · SV1 第六轮回放结算及第七轮并行自检 | [第六轮](docs/reports/sv_existing_home.md#sv1-第七轮夜间追击与候场补给) 30/81，返程新键过，雨夜驻点已建火后缺燃料。第七轮 V14/V13 三种子均满 3600 帧，每次一笔 WATER_TO_BANK 失败。 | 等待同摘要 xyd79jub、4_ijkv_d。 |
| 2026-12-25 | Codex SV · SV1 第七轮五档未过 | [五档及第八轮](docs/reports/sv_existing_home.md#sv1-第七轮五档结算与第八轮驻留) 0.49179 → 0.21161 无光秒/日，暗伤零。四档满十日，洞内酸雨死亡已固定。合并驻留夜间照明检查与燃料核算。 | 第七轮 84 键仍在跑，第八轮将跟踪失光首帧。 |
| 2026-12-25 | Codex SV · SV1 用户更新连续无光要求 | AGENTS.md、计划单门槛表与 SV1 验收说明、SV_TEAM.md 已同步。单次 ≤5 秒，见光重计，黑暗伤害为零。 | 更新测量与重算，旧轨迹仅用可证上界。 |
| 2026-12-25 | Codex SV · SV1 连续无光测量与第七轮重算 | [单次连续无光要求](docs/reports/sv_existing_home.md#sv1-单次连续无光要求) 逐帧、回放和老档共用 ≤5 秒。原批按新要求 42/84，五档 3/5。修正接手时黄昏库存与按日归档，缺证据不补记。 | 第八轮并行自检、五档和 85 键。 |
| 2026-12-25 | Codex SV · SV1 复核接手首样与独立自检 | 第七轮 257 档在黄昏首样已有实测库存，9 次后续黄昏按日期均可核对。光照 4/5，原始记录未改。V14/V13 各三世界跑满，四次浇水动作失败。 | 第八轮 i0hh5xng、b256lpad。 |
| 2026-12-25 | Codex SV · SV1 第八轮五档 4/5 | [实测与第九轮备战](docs/reports/sv_existing_home.md#sv1-第八轮五档与第九轮来袭备战) 最长 3 帧，暗伤零，Love LXX 巨鹿死亡固定 611 双片。备战按携带和穿戴分判，保留玩家接手和安全检查。 | 第八轮 85 键运行中，第九轮已排队，未勾选。 |
| 2026-12-25 | Codex SV · SV1 第八轮回放及补灯返程 | [连续时长和回放](docs/reports/sv_existing_home.md#sv1-第八轮回放与照明补给返程)。全库 36/85，固定 18 键 0.088 秒/日，暗伤 0，死亡 5。第九轮 Gym 完成，第十轮补灯返程自检 205/260 项通过，87 组来源可用。 | 等第九轮结算，第十轮核对采集返程。 |
| 2026-12-25 | Codex SV · SV1 第九轮五档光照 3/5 | [五档回执与失守原因](docs/reports/sv_existing_home.md#sv1-第九轮五档与返家受阻)。0.21857 秒/日、暗伤零。春单次 175 帧，冬持灯冻死。两档家外杀巨鹿且无家损，末击均远离火堆。 | 第九轮回放中，冬档 D237 新键双片 285。 |
| 2026-12-25 | Codex SV · SV1 跨片连续无光与第九轮回放 | [证据](docs/reports/sv_existing_home.md#sv1-跨片连续计时与第九轮回放)。生存要求已写明仅换片不清零，修复 4+4 秒跨片漏判。第九轮 37/86，固定 27 键 0.051 秒/日，暗伤零，死亡 9。205/262 项通过，六个 Gym 世界跑满。 | 第十轮 2gs256zh 和 gnrio6ec 后台运行中。 |
| 2026-12-25 | Codex SV · SV1 入夜补火和改路自检 | [回归及后台安排](docs/reports/sv_existing_home.md#sv1-入夜补火与改路检查)。计时要求交付。第十轮未过，新增凝胶怪、低温两键。第十一轮 Lua 205、Python 262、90 份来源通过。 | 2gs256zh、gnrio6ec 后台运行。第十一轮已排队等端口补跑四个 Gym 世界，摘要 6baffac76bfc。先核对结果和速率，勿重复启动。 |
| 2026-12-25 | Codex SV · SV1 第十轮五档 2/5 与跨片动作回执 | [五档及三例归类](docs/reports/sv_existing_home.md#sv1-第十轮采收回执与接触危险)。0.050 秒/日、暗伤零，三死。纠正进洞重用编号漏记的 6 颗果，相关 Python 检查 32 项过。 | 第十轮场景运行中，第十一轮已排队。第十二轮复核接触区整段通行。 |
| 2026-12-25 | Codex SV · SV1 第十轮固定回放 | [速率和补给证据](docs/reports/sv_existing_home.md#sv1-第十轮固定回放与驻守补给)。43/88，固定 27 键暗伤 0.285 HP/日，驻点击杀六键未过。 | 第十一轮正补跑 Gym，下一步核对五档和回放摘要，保留第十二轮单独实测。 |
| 2026-12-25 | Codex SV · SV1 洞穴接触区返程检查 | [实现与自检](docs/reports/sv_existing_home.md#sv1-洞穴接触区返程检查)。第十一轮双批次 6baffac76bfc 运行中。第十二轮已过 205/263 项和 91 份来源校验。 | 第十二轮 e97394cd013d 已排队，等第十一轮结束。继续分析提前死亡和回放，实测前不判修复。 |
| 2026-12-25 | Codex SV · SV1 第十一轮五档 2/5 | [十日结果](docs/reports/sv_existing_home.md#sv1-第十一轮五档与守点复核)。最长连续 1.2 秒，0.04726 秒/日，暗伤零，三档早死。新增三例固定，94 份来源通过。 | 7jsw46r7 正运行，e97394cd013d 排队。复核春档提灯燃料、农田和户外驻点，百日未开始。 |
| 2026-12-25 | Codex SV · SV1 工作用油归类与对照 | [检测依据和副本](docs/reports/sv_existing_home.md#sv1-补灯前的工作用油与对照副本)。首晚约 40 秒灯油耗尽，另一个固定回放暗伤 100.05。 | 第十一轮未过，第十二轮已排队。临时对照 13–16 未写入正式 Lua，逐轮核验，勿用单测代替实档。 |
| 2026-12-25 | Codex SV · SV1 第十一轮固定回放 42/91 | [分组速率](docs/reports/sv_existing_home.md#sv1-第十一轮固定回放)。固定 27 键暗伤升至每天 2.984 HP。凝胶怪场景复现。 | 第十二轮 Gym 已开，先核对摘要和实档。临时 pass17 为稳定光源优先的独立对照。 |
| 2026-12-25 | Codex SV · SV1 农田安全返程自检 | [证据](docs/reports/sv_existing_home.md#sv1-农田采收和挖草复核)。第十二轮 lpb7j6re 和 smpe69te 运行中。第十三轮 8fb29cb8d695 已过 205/263 项和 94 份来源。 | 第十三轮排队等第十二轮回放结束。主检出与 pass13 一致，后续临时副本不可当正式交付。 |
| 2026-12-25 | Codex SV · SV1 第十二轮五档 2/5 | [实测与跨片中断](docs/reports/sv_existing_home.md#sv1-第十二轮五档与跨片中断)。春档眼球草、257 饥饿，Love LXX 第二趟无到达。其余四档计入无光 0.02240 秒/日，暗伤零。 | 第十二轮仍回放 94 键，新增两项从第十三轮起。先做第 614、615 号交接复现。 |
| 2026-12-25 | Codex SV · SV1 同档跨片恢复对照 | [双片 614 和 615](docs/reports/sv_existing_home.md#sv1-同档跨片恢复对照)。旧版两份都缺人，紧凑地图两份均完成一次入洞和返回。 | 两文件对照有效，等第十三轮冻结后将交接纳入第十四轮。 |
| 2026-12-25 | Codex SV · SV1 第十二轮固定回放 39/94 | [分组回放](docs/reports/sv_existing_home.md#sv1-第十二轮固定回放)。两组暗伤归零但早死增加，凝胶怪复现键通过。 | 第十三轮 96 键验证农田防护，交接对照排后。 |
| 2026-12-25 | Codex SV · SV1 跨片交接自检 | [摘要与验证](docs/reports/sv_existing_home.md#sv1-跨片交接自检)。205/263 项通过。 | 第十三轮正在实测，交接修复 059c903e96d7 排入第十四轮。 |
| 2026-12-25 | Codex SV · SV1 眼球草同档对照 5/5 | [复核](docs/reports/sv_existing_home.md#sv1-五个眼球草来源对照)。零死亡、零暗伤，同窗采摘增至 151，失败也增至 38。 | 仍有添火和返程无路。临时对照未计正式通过。 |
| 2026-12-25 | Codex SV · SV1 第十三轮五档 2/5 | [三类失败](docs/reports/sv_existing_home.md#sv1-第十三轮五档)。0.04157 秒/日，暗伤零。冬田种植归零，257 和冬档净供给不足。 | 96 键回放进行中，下一批 99 键。另查战后复温取材和提前备装。 |
| 2026-12-25 | Codex SV · SV1 战后火源对照 3/3 | [取材和复温](docs/reports/sv_existing_home.md#sv1-炉子损失后的复温对照)。两个失炉起点均原版取木建火，三例零冷伤。 | 临时对照，继续逐轮回归。第十三轮 home_survey_return_dark 洞穴回档导致采样中断，单独复测。 |
| 2026-12-25 | Codex SV · SV1 第十三轮固定回放 48/96 | [分组与缺测](docs/reports/sv_existing_home.md#sv1-第十三轮固定回放)。冬田三例均过，洞穴一例回档断样，独立复验通过，整批仍未过。 | 第十四轮交接修复。独立装备对照又固定两例，共 101 键。 |
| 2026-12-25 | Codex SV · SV1 提前备装对照 0/3 | [取装、击杀和阵地](docs/reports/sv_existing_home.md#sv1-提前备装独立对照)。两次击杀，三例未守住，新增两份死亡来源。 | 暂存副本未计正式交付。核对侧绕与回位。 |
| 2026-12-25 | Codex SV · SV1 眼球草路线自检 | [第十四轮和新主检出](docs/reports/sv_existing_home.md#sv1-眼球草路线自检)。语法及 205/263 项通过。 | 第十四轮正在实测，眼球草路线 f2affa281f85 排入第十五轮。 |
| 2026-12-25 | Codex SV · SV1 第十四轮五档 3/5 | [光照与家务](docs/reports/sv_existing_home.md#sv1-第十四轮五档)。单次最长 28 帧，零暗伤，眼球草和巨鹿各一死。两例已入库，共 103 份。 | 固定回放在跑，检查备装后阵地丢失与猎犬驻守。 |
| 2026-12-25 | Codex SV · SV1 激光与阵位复核 | [临时对照](docs/reports/sv_existing_home.md#sv1-激光期间的火堆状态)。只在火存续时回位的版本 0/3。确认激光动作中火失效。 | 验证侧绕保持阵位和返程照明储备。 |
| 2026-12-25 | Codex SV · SV1 两组驻点试验均未过 | [独立对照](docs/reports/sv_existing_home.md#sv1-驻点和返程的独立对照)。第二次建火获实证，战损仍高。 | 同档比较护甲的实际移速、驻点和出刀。 |
| 2026-12-25 | Codex SV · SV1 第十四轮回放 51/101 | [同源速率与退化项](docs/reports/sv_existing_home.md#sv1-第十四轮固定回放)。驻点待机提灯用尽，暗伤 122。 | 第十五轮眼球草路线，继续复核灯火接续。 |
| 2026-12-25 | Codex SV · SV1 矮星同档三次家外击杀 | [备战护甲和矮星](docs/reports/sv_existing_home.md#sv1-备战护甲和矮星)。155/177 刀在星或火附近，战损仍使三个固定键失败。 | 查重复取放与换手失光，未勾选。 |
| 2026-12-25 | Codex SV · SV1 猎犬驻守自检 | [规则替换与独立检查](docs/reports/sv_existing_home.md#sv1-猎犬驻守自检)。205/263 项、103 来源通过。 | 第十五轮回放运行中，驻守机制已排第十六轮。 |
| 2026-12-25 | Codex SV · SV1 备战保留与换手对照 | [三例回放](docs/reports/sv_existing_home.md#sv1-备战留装和施法窗口) 取放循环消失，施法前核对光源后 3/3 家外击杀，原判据 2/3。 | 补验持灯离家和战后返程，等主检出回归。 |
| 2026-12-25 | Codex SV · SV1 返程四例及春档反例 | [实际轨迹](docs/reports/sv_existing_home.md#sv1-夜间返程与补灯反例) 持灯回放 1/4。春档最长无光 3.4 秒，低温死。 | 在已有改动上补齐动作复核和收灯耗时，登记扩展认领。 |
| 2026-12-25 | Codex SV · SV1 第十五轮老档 3/5 | [五档光照和收支](docs/reports/sv_existing_home.md#sv1-第十五轮五档) 计入 0.41950 秒/日，暗伤 2.02650 HP/日。两档五次下洞均返回，三次空返。 | 继续复核驻守与补灯。食物账另查 257 取食重复和异步储物判断。 |
| 2026-12-25 | Codex SV · SV1 第十五轮冷藏量具 | [回执和双片库存](docs/reports/sv_existing_home.md#sv1-冷藏回执复核) 原样本重算植物档 7、Love LXX 12 入冰箱。264 Python 通过。 | 酸雨时保留安全撤回，复核下次出发与照明余量。 |
| 2026-12-25 | Codex SV · SV1 春档留灯对照 | [走路、收灯和日出时机](docs/reports/sv_existing_home.md#sv1-春档离家燃料复核) 通过一份十日照明短试验，仍未成功补灯。 | 对照日出实测，继续主检出逐项回归。 |
| 2026-12-25 | Codex SV · SV1 第十五轮回放 62/103 | [分组与固定来源](docs/reports/sv_existing_home.md#sv1-第十五轮固定回放) 固定 27 键暗伤每天 4.053 → 0，仍有七次终止。 | 测第十六轮驻守，核对警报结束后能否正常补给。 |
| 2026-12-25 | Codex SV · SV1 家外战场间距自检 | [规则替换与核对](docs/reports/sv_existing_home.md#sv1-战场与家园间距自检) 已验证固定来源、单测与语法，未验收。 | 第十六轮冻结运行中，第十七轮等端口释放后进入独立检查。 |
| 2026-12-25 | Codex SV · SV1 春档两份十日对照 | [连续 130 帧通过](docs/reports/sv_existing_home.md#sv1-春档十日燃料对照) 均无暗伤、无火把，未找到洞口。 | 继续验证地表探路、家损与实际补给。 |
| 2026-12-25 | Codex SV · SV1 第十六轮五档 3/5 | [同四档光照账](docs/reports/sv_existing_home.md#sv1-第十六轮五档) 暗伤归零，Love LXX 仍失温，植物档一次短驻留遗漏，不能通过。 | 补充跨片观察，保留原始失败记录。 |
| 2026-12-25 | Codex SV · SV1 短时跨片观察器 | [实档与帧级复现](docs/reports/sv_existing_home.md#sv1-交接瞬间补样) 同帧去重、保留原接手时钟，205 Lua 通过。 | 后续批次继续核对连续性，不回填缺证的旧档。 |
| 2026-12-25 | Codex SV · SV1 第十六轮回放 55/106 | [两场驻守与固定来源](docs/reports/sv_existing_home.md#sv1-第十六轮固定回放) 驻守能进食，固定 27 键暗伤升到 2.645 HP/日。 | 复核战场、雨天避光与作业留灯。 |
| 2026-12-25 | Codex SV · SV1 补灯预留主检出自检 | [日出备粮及工作用灯](docs/reports/sv_existing_home.md#sv1-预留补灯燃料自检) 205 Lua、264 Python、107 来源通过。 | 等待第十七轮结束后启动第十八轮并行验证。 |
| 2026-12-25 | Codex SV · SV1 第十七轮老档 3/5 | [十日光照和家损](docs/reports/sv_existing_home.md#sv1-第十七轮五档) 两档家外击杀，仅 Love LXX 同时零家损。冬档冻死，257 月蛙杀。 | 补验冬季接战和避雨照明竞争。 |
| 2026-12-25 | Codex SV · SV1 照明和避雨对照 | [同源选点与撤离](docs/reports/sv_existing_home.md#sv1-避雨与照明共同选点) 选树 39 → 1，余灯 0 → 157.5 秒，首次接敌时间改变。 | 尚需正式五档及全库验证。 |
| 2026-12-25 | Codex SV · SV1 第十七轮回放 60/107 | [固定来源和全库](docs/reports/sv_existing_home.md#sv1-第十七轮固定回放) 固定 27 键暗伤归零，全库仍有六例地表暗伤。 | 继续验证日常用灯和补灯储备。 |
| 2026-12-25 | Codex SV · SV1 应急找光落点自检 | [择点和检查](docs/reports/sv_existing_home.md#sv1-应急找光落点自检) 205 Lua、264 Python、108 来源通过。 | 等第十八轮查明最长连续无光，随后实测第十九轮。 |
| 2026-12-25 | Codex SV · SV1 第十八轮老档 2/5 | [五档与归类](docs/reports/sv_existing_home.md#sv1-第十八轮五档) 冬档家外击杀无家损，春档失温后受暗伤，257 与 Love LXX 死于战斗。 | 继续紧急寻光验证，保留两份新来源。 |
| 2026-12-25 | Codex SV · SV1 第十八轮回放 59/108 | [分组与速率](docs/reports/sv_existing_home.md#sv1-第十八轮固定回放) 固定 27 键无光升至 0.574 秒/日。 | 复核应急光圈和迎战供暖。 |
| 2026-12-25 | Codex SV · SV1 热源损失后取料自检 | [缺料和取消条件](docs/reports/sv_existing_home.md#sv1-失去热源后的取料自检) 已完成主检出自检，尚缺全库。 | 等第十九轮后跑第二十轮。 |
| 2026-12-25 | Codex SV · SV1 第十九轮老档 4/5 | [五档证据](docs/reports/sv_existing_home.md#sv1-第十九轮五档) 植物档击杀零损，Love LXX 持灯耗尽后暗伤死。 | 保留提前取装与预备火源的回归。 |
| 2026-12-25 | Codex SV · SV1 第十九轮回放 55/110 | [固定来源](docs/reports/sv_existing_home.md#sv1-第十九轮固定回放) 两组走势不同，27 键暗伤升至 3.494 HP/日。 | 继续按现场燃料和撤离条件复核。 |
| 2026-12-25 | Codex SV · SV1 巨鹿来袭前取装自检 | [动作边界与优先级](docs/reports/sv_existing_home.md#sv1-备战取装时机自检) 主检出自检通过，家外迎战尚未达标。 | 下一轮复验装备回执、光照及家损。 |
| 2026-12-25 | Codex SV · SV1 第二十轮老档 3/5 | [五档证据](docs/reports/sv_existing_home.md#sv1-第二十轮五档) 计入无光 0.41846 秒/日，暗伤 3.05888 HP/日。巨鹿与眼球草阻断添火各一死。 | 保留接触危险拦截，查备用照明。 |
| 2026-12-25 | Codex SV · SV1 春档空坑与脱困对照未过 | [同来源对照](docs/reports/sv_existing_home.md#sv1-春档接触风险与空火坑对照) 一次火把耗尽连续暗 193 帧，一次湿冷中死于眼球草。 | 审计白天补灯探路中断。 |
| 2026-12-25 | Codex SV · SV1 第二十轮回放 62/111 | [固定回放与地表探路](docs/reports/sv_existing_home.md#sv1-第二十轮固定回放) 27 键暗伤归零但终止上升，守家 0/6。 | 复验预警及时取装与家外接战。 |
| 2026-12-25 | Codex SV · SV1 家外接战与撤步自检 | [自检](docs/reports/sv_existing_home.md#sv1-家外接战与撤步自检) 调整回位与熄火后的站位，保留真实照明要求。 | 第二十一轮十日及固定回放正在跑，下一轮用 d9be4472b489。 |
| 2026-12-25 | Codex SV · SV1 第二十一轮老档 2/5 | [五档证据](docs/reports/sv_existing_home.md#sv1-第二十一轮五档) 最大连续 52 帧，暗伤为零。两档低温、一档影怪死亡。 | 对照家外回位，追踪现场热源及补给。 |
| 2026-12-25 | Codex SV · SV1 第二十一轮回放 59/113 | [固定来源](docs/reports/sv_existing_home.md#sv1-第二十一轮固定回放) 27 键暗伤升至 3.586 HP/日。 | 查回位路线并检查接战备用光源。 |
| 2026-12-25 | Codex SV · SV1 预警备用光源自检 | [材料及时限](docs/reports/sv_existing_home.md#sv1-预警备用光源自检) 按下一夜实际续航查备用材料。 | 第二十二轮实测中，下一轮核对取用和消耗。 |
| 2026-12-25 | Codex SV · SV1 第二十二轮老档 3/5 | [五档与巨鹿实测](docs/reports/sv_existing_home.md#sv1-第二十二轮五档) 近火位出手 100/142，无暗伤，巨鹿击杀一场、两场闪避中死亡。 | 复核引离与下一击预算，保留装备和移动对照。 |
| 2026-12-25 | Codex SV · SV1 第二十二轮回放 49/116 | [固定与侧绕对照](docs/reports/sv_existing_home.md#sv1-第二十二轮固定回放) 预判候选近火位次数增多，但三例对照战损反升，未采用。 | 转查实际命中时刻和装备。 |
| 2026-12-25 | Codex SV · SV1 迎战护甲移动自检 | [自检与条件](docs/reports/sv_existing_home.md#sv1-迎战护甲移动自检) 改为同时比较防护与移动速度。 | 第二十三轮实测中，第二十四轮核对穿戴与命中。 |
| 2026-12-25 | Codex SV · SV1 第二十三轮老档 3/5 | [五档证据](docs/reports/sv_existing_home.md#sv1-第二十三轮五档) 冬档在点家外击杀零损，春档火坑受阻暗伤死。 | 复核同源装备选择和不可达火坑。 |
| 2026-12-25 | Codex SV · SV1 第二十三轮回放 53/118 | [固定来源](docs/reports/sv_existing_home.md#sv1-第二十三轮固定回放) 两组无光速率均升高，27 键暗伤速率下降。 | 第二十四轮装备及移动。 |
| 2026-12-25 | Codex SV · SV1 迎战装备取用自检 | [取装和保留](docs/reports/sv_existing_home.md#sv1-迎战装备取用自检) 把备战取用与存回放在同一套判断下。 | 第二十四轮实测中，下一轮核对拿取与归仓回执。 |
| 2026-12-25 | Codex SV · SV1 第二十四轮老档 3/5 | [五档证据](docs/reports/sv_existing_home.md#sv1-第二十四轮五档) 两次家外击杀零损，春档失光、Love LXX 洞震死亡。 | 核对洞穴危险避让，继续同源验证。 |
| 2026-12-25 | Codex SV · SV1 洞震落点诊断 | [落点与采摘回执](docs/reports/sv_existing_home.md#sv1-洞震落点对照) 临时副本实际避石两次、恢复采摘，未证实减伤。 | 正式保留下洞前来源，后续核对完整往返。 |
| 2026-12-25 | Codex SV · SV1 第二十四轮回放 51/120 | [同源账](docs/reports/sv_existing_home.md#sv1-第二十四轮固定回放) 27 键暗伤升至 4.653 HP/日，终止多 2。 | 复核返程迎战和补给衔接。 |
| 2026-12-25 | Codex SV · SV1 第二十六轮施法自检 | [占手期间的照明](docs/reports/sv_existing_home.md#sv1-第二十六轮施法照明自检) 205 Lua、264 Python、122 来源通过。 | 接续第二十五轮五档和固定库，再对照施法变更。 |
| 2026-12-25 | Codex SV · SV1 撤离取物对照 | [余灯与出发时间](docs/reports/sv_existing_home.md#sv1-撤离灯油与取物时限对照) 临时三例暗伤降到零，战损上升、激光例未过。 | 保留反例并复核老档。 |
| 2026-12-25 | Codex SV · SV1 失效炉具对照 | [无效坐标追溯](docs/reports/sv_existing_home.md#sv1-失效炉具与预警施法对照) Lua 回归通过，短回放先死，未复现原时刻。 | 同一来源继续固定库核验。 |
| 2026-12-25 | Codex SV · SV1 预警施法选点对照 | [首选点被拒、越界及破甲](docs/reports/sv_existing_home.md#sv1-失效炉具与预警施法对照) 临时副本未触发施法，不能判通过。 | 分别核查退距与护甲耗尽。 |
| 2026-12-25 | Codex SV · SV1 第二十五轮五档 3/5 | [分档照明和守家](docs/reports/sv_existing_home.md#sv1-第二十五轮五档) 两次击杀均有损失。春档被火坑接触危险阻断，植物破甲死亡。 | 比对完整回放，继续修复照明链。 |
| 2026-12-25 | Codex SV · SV1 第二十五轮回放未完成 | [121 个完成来源和单独复算](docs/reports/sv_existing_home.md#sv1-第二十五轮固定回放) 原始判真 53，失效炉具触发脚本异常，不计通过。 | 修复候选已通过单元检查，待单独对照。 |
| 2026-12-25 | Codex SV · SV1 第二十七轮炉具自检 | [缓存有效性回归](docs/reports/sv_existing_home.md#sv1-第二十七轮失效炉具自检) 主检出 205 Lua、264 Python 通过。 | 对照第二十六、二十七轮的固定回放。 |
| 2026-12-25 | Codex SV · SV1 主动退距对照 | [交战轨迹](docs/reports/sv_existing_home.md#sv1-植物档主动退距对照) 临时单例击杀后仍有 6 项家损。 | 保留守家未过，核对装备损耗。 |
| 2026-12-25 | Codex SV · SV1 破甲换装对照 | [两件甲的取用回执](docs/reports/sv_existing_home.md#sv1-植物档护甲耗尽对照) 穿冬装时无法备甲的早期候选弃用，修订版实战换甲。 | 需验证多档守家与耗材成本。 |
| 2026-12-25 | Codex SV · SV1 跨日预警对照 | [换日和真实回档](docs/reports/sv_existing_home.md#sv1-跨日预警对照) 临时版 59 刀全在火边，击杀后遇变异巨鹿，撤离失光。 | 单独核对二次来袭的光照预算。 |
| 2026-12-25 | Codex SV · SV1 第二十六轮五档 2/5 | [无暗伤但超时](docs/reports/sv_existing_home.md#sv1-第二十六轮五档) 春档连续 244 帧无光，冬与 Love LXX 战中死亡。 | 核对完整回放与跨日对照。 |
| 2026-12-25 | Codex SV · SV1 第二十六轮回放 59/124 | [完整回放](docs/reports/sv_existing_home.md#sv1-第二十六轮固定回放) 固定 27 键无暗伤，但新增及其余来源仍有 7 例受暗伤。 | 对照失效炉具，排查雨夜避雨与回灯。 |
| 2026-12-25 | Codex SV · SV1 第二十八轮避雨照明自检 | [雨夜选点](docs/reports/sv_existing_home.md#sv1-第二十八轮避雨照明自检) 205 Lua、264 Python、126 来源通过。 | 等第二十七轮固定库后核验回灯和避雨。 |
| 2026-12-25 | Codex SV · SV1 第二十七轮五档 3/5 | [实测照明和守家](docs/reports/sv_existing_home.md#sv1-第二十七轮五档) 无暗伤、最长 3 帧，植物与冬未活满十日。 | 比对炉具回放和后续避雨供灯。 |
| 2026-12-25 | Codex SV · SV1 第二十七轮回放 55/126 | [炉具回放完成](docs/reports/sv_existing_home.md#sv1-第二十七轮固定回放) 失效炉具原来源通过，27 键仍有 13 例提前终止。 | 继续避雨回灯和添火安全检查。 |
| 2026-12-25 | Codex SV · SV1 第二十九轮添火自检 | [火坑选择与复核](docs/reports/sv_existing_home.md#sv1-第二十九轮火坑接触危险自检) 205 Lua、264 Python、128 来源通过。 | 对照雨夜和春档接触危险。 |
| 2026-12-25 | Codex SV · SV1 第二十八轮五档 3/5 | [雨夜和三趟补灯](docs/reports/sv_existing_home.md#sv1-第二十八轮五档) 两档击杀，一档无损。春档添火被拒，冬档低温死亡。 | 复核春档接触危险前后数据。 |
| 2026-12-25 | Codex SV · SV1 第二十八轮回放 56/128 | [同源光照账](docs/reports/sv_existing_home.md#sv1-第二十八轮固定回放) 补灯返程再现迎战暗伤，27 键升至 4.719 HP/日。 | 核验添火选点，保留备战预算反例。 |
| 2026-12-25 | Codex SV · SV1 第三十轮绕行自检 | [接触危险路径](docs/reports/sv_existing_home.md#sv1-第三十轮接触危险绕行自检) 205 Lua、264 Python、130 来源通过。 | 先核对火坑选择，再比较寻路。 |
| 2026-12-25 | Codex SV · SV1 第二十九轮五档 2/5 | [接触危险选点实测](docs/reports/sv_existing_home.md#sv1-第二十九轮五档) 春档无暗伤但撤离后超时，另两档死亡。 | 固定来源复核火坑和撤离路径。 |
| 2026-12-25 | Codex SV · SV1 猎犬撤离照明对照 | [持续时间与抵达时间](docs/reports/sv_existing_home.md#sv1-猎犬撤离后的连续无光对照) 临时两份均在五秒内，未复现原超时。 | 继续核对固定库和跨档结果。 |
| 2026-12-25 | Codex SV · SV1 第二十九轮回放 55/130 | [拒绝危险火坑后的失光](docs/reports/sv_existing_home.md#sv1-第二十九轮固定回放) 固定 27 键暗伤下降，原火坑来源未过。 | 接续半格绕行并检查湿冷返程。 |
| 2026-12-25 | Codex SV · SV1 第三十一轮探路自检 | [补灯路线切换](docs/reports/sv_existing_home.md#sv1-第三十一轮补灯探路自检) 205 Lua、264 Python、132 来源通过。 | 对照半格寻路后再看洞口搜索与往返。 |
| 2026-12-25 | Codex SV · SV1 第三十轮五档 2/5 | [窄路与战中失光](docs/reports/sv_existing_home.md#sv1-第三十轮五档) 春档过照明，冬档受暗伤，257 饿死。 | 查冬档预警与暗影追击，复核固定回放。 |
| 2026-12-25 | Codex SV · SV1 闲置武器对照 | [拾取后收剑](docs/reports/sv_existing_home.md#sv1-预备武器理智对照) 单独候选确认收剑，最低理智 116.06。 | 核验对接战和灯具的影响。 |
| 2026-12-25 | Codex SV · SV1 预警与自卫对照 | [近身反击边界](docs/reports/sv_existing_home.md#sv1-预警中的近身自卫对照) 临时 Lua 通过，实机未重现同时追击。 | 继续同源回归，仍待实战确认。 |
| 2026-12-25 | Codex SV · SV1 第三十轮固定回放 63/132 | [半格绕行回归](docs/reports/sv_existing_home.md#sv1-第三十轮固定回放) 27 键暗伤归零，终止仍有 11 例。 | 接续洞口搜索和洞震避让。 |
| 2026-12-25 | Codex SV · SV1 第三十二轮洞震避让自检 | [主检出与自检](docs/reports/sv_existing_home.md#sv1-第三十二轮洞震避让自检) 基于原有未提交的 wicker_brain 改动继续。31 双 Gym 完成。 | 等三十一轮五档及回放，接续三十二轮。 |
| 2026-12-25 | Codex SV · SV1 驻点夹击临时对照 | [冬档复核](docs/reports/sv_existing_home.md#sv1-驻点夹击对照) 同源对照 59.18 → 0 战损 HP/日，未重现同时夹击，暂不判机制通过。 | 继续五档与固定批。 |
| 2026-12-25 | Codex SV · SV1 第三十一轮十日照明 5/5 | [五档速率](docs/reports/sv_existing_home.md#sv1-第三十一轮五档) 零暗伤，最长 4.47 秒，巨鹿三杀但植物损失 54。 | 这版进入十日回归。固定库及巨鹿守家未过，继续补灯与守家验证。 |
| 2026-12-25 | Codex SV · SV1 洞穴岔路临时对照 | [同源回放](docs/reports/sv_existing_home.md#sv1-洞穴岔路对照) 探路可恢复，采获仍为零。 | 保留原返程预算，继续复核。 |
| 2026-12-25 | Codex SV · SV1 第三十一轮固定回放 63/135 | [短测与固定回归分开](docs/reports/sv_existing_home.md#sv1-第三十一轮固定回放) 27 键暗伤仍零，提前终止 12，库中另两键受暗伤。 | 继续洞震回归和预警持灯对照。 |
| 2026-12-25 | Codex SV · SV1 第三十二轮五档回归 4/5 | [五档速率与冬档死因](docs/reports/sv_existing_home.md#sv1-第三十二轮五档) 无光 0.04263 秒/日，暗伤零。冬档未下洞，失甲后巨鹿致死。 | 无证据替换 31 基准，继续验证来袭持灯、备用甲。 |
| 2026-12-25 | Codex SV · SV1 夜间火坑临时对照 | [目标和落脚点](docs/reports/sv_existing_home.md#sv1-夜间火坑与落脚点对照) 火坑误选已复现，雨档仍死，另档暗伤为零，原判据 0/2。 | 继续补给与战损核对。 |
| 2026-12-25 | Codex SV · SV1 第三十三轮预警持灯时限自检 | [时限与回归](docs/reports/sv_existing_home.md#sv1-第三十三轮预警持灯时限自检) 32 双 Gym 完成。 | 等三十二轮固定回归，再测 33。 |
| 2026-12-25 | Codex SV · SV1 雨夜应急材料临时对照 | [取料与耗用](docs/reports/sv_existing_home.md#sv1-雨夜应急材料对照) 雨档最长 1.93 秒，暗伤为零，未证实是备用量所致。 | 持续检查优先灯具与补灯的回执。 |
| 2026-12-25 | Codex SV · SV1 第三十二轮固定回放 69/135 | [洞震与账本速率](docs/reports/sv_existing_home.md#sv1-第三十二轮固定回放) 27 键暗伤零，无光 0.626 秒/日，守家 0/6。 | 第三十三轮持灯取物回归。 |
| 2026-12-25 | Codex SV · SV1 第三十四轮矮星施法自检 | [检查施法通路](docs/reports/sv_existing_home.md#sv1-第三十四轮矮星施法自检) 33 双 Gym 完成。 | 等 33 五档与固定回归，再测 34。 |
| 2026-12-25 | Codex SV · SV1 第三十三轮五档 2/5 | [死亡归类](docs/reports/sv_existing_home.md#sv1-第三十三轮五档) 暗伤零，低温、巨鹿、眼球草各一死。 | 三个同源死亡与六个守家来源并行比对，原全库继续。 |
| 2026-12-25 | Codex SV · SV1 九例对照，组合不采用 | [预警前后分组](docs/reports/sv_existing_home.md#sv1-预警前后分组核对) 三个较早起点 3/3 → 1/3，六个晚起点同源，均未击杀。 | 拆查引离与出刀共用的攻击窗口。 |
| 2026-12-25 | Codex SV · SV1 春档火坑受困对照 | [撤离与自卫](docs/reports/sv_existing_home.md#sv1-春档火坑受困对照) Lua 205 过，实机未触发近身出刀，设施损失待核。 | 复核损失来源及巨鹿引离。 |
| 2026-12-25 | Codex SV · SV1 快照加载自检，春档损失已定位 | [加载与设施核对](docs/reports/sv_existing_home.md#sv1-回放加载与春档设施核对) 保留 train.py 和两份场景文件既有修改，265 项 Python 和 139 个来源通过。 | 实测两组同载，五株浆果烧毁记入家账。 |
| 2026-12-25 | Codex SV · SV1 第三十三轮固定 62/136 | [固定回放](docs/reports/sv_existing_home.md#sv1-第三十三轮固定回放) 27 键暗伤回升，守家 0/6。 | 保留 31 照明基线，34 继续对照。 |
| 2026-12-25 | Codex SV · SV1 引离与攻击的闪避对照 | [六键三版](docs/reports/sv_existing_home.md#sv1-引离与出刀的闪避时间) 2/6、3/6、2/6。晚接手仍无击杀，未判通过。 | 检查阻塞退路时的任务唤醒。 |
| 2026-12-25 | Codex SV · SV1 无路时的唤醒核对 | [单改等待 0/6](docs/reports/sv_existing_home.md#sv1-受阻撤离的唤醒核对) 两份各损失 4 处。 | 不并入。34 版已冻结，按序验证主动退距。 |
| 2026-12-25 | Codex SV · SV1 第三十五轮主动退距自检 | [自检与排队](docs/reports/sv_existing_home.md#sv1-第三十五轮主动退距自检) 34 双 Gym 完成，35 自检通过。 | 等 34 五档及回放，35 双 Gym、五档和回放已排队。 |
| 2026-12-25 | Codex SV · 用户要求冻结 SV1，解除认领供复核 | [第 33 轮全库 62/136](docs/reports/sv_existing_home.md#sv1-第三十三轮固定回放)，守家 0/6。34 的 eljhd79e、8ld7n81e 中途停测，shadow 报停止推进且有记录器栈溢出。35 工作区 6c5290d1dc75 仅自检，205 Lua、265 Python 通过，已取消排队。临时 pond 对照 woi32zsh 2/3，雨夜仍失败，未并入。 | 保留未提交修改，等待用户恢复，不自动再跑。 |
| 2026-12-26 | Claude · SV1 五档百日试跑，逐个修死因（进行中，未勾选） | 第七轮 `20261226-014616-z1z_jewp`：plant-demon 满 100 天，其余 12–62 天。第八轮 `20261226-032710-jt0c324a`：spring 28 天、day257 约 18 天死于夏天猎犬加高温，其余活着时停止。改动：平时备长矛和草甲、小座狼打法、夏天守冷火堆等猎犬（两档回放 9/9 存活）；够不着的变异鸟不算危险；天黑前撤离亮茄；会砸家的巨兽往外引（四次各损 5、1、1、1 件，无同条件对照）；巨兽追近时先穿护甲（注入女王 2/2 换上）。改过的 Lua 语法检查与全部单元测试通过，DST Gym V14 种子 11、22、33 正常。场景库新增 3 例。第九轮 `20261226-040548-axx9h4v1` 因合盖休眠中断，不计。第十四轮 winter 从头满 100 天。第十五轮 `20261226-150356-jjw0oau8`：plant-demon、love-lxx、day257 从头满 100 天，最长单次黑暗 1.5 秒，暗伤 0；spring 第 228 天、winter 第 311 天死亡，死因已改，winter 从该段回放到达第 333 天。之后的改动：找斧头不再逐棵树重算（停止推进的原因）；理智低时先做安神菜、清掉锅里的腐烂物；受冻后烤暖再离开；远处猎犬不再盖住身边的青蛙；撤离路线按实际落脚点复核；猎犬预警时备第二件护甲。场景库 247 例，单元测试全过，Gym V14 种子 11、22、33 正常。第十六轮 `20261226-170225-0hvivb0d`（五档同一份代码）在跑。 | 等第十六轮结束，用 home_trial.py 核对六本账再决定勾选；固定场景库全库还没重跑。 |
| 2026-12-26 | Claude · SV1 雨具与两类死因（进行中，未勾选） | love-lxx 第 384 天死于未烧的巨鹿尸体变异；现在家 45 格内的巨兽尸体一律烧，非夏季院内起火也开灭火器，第 382 天起重放 6 份全活。spring 第 248 天淋雨冻死；现在先烤暖、预警时守火、受冻不换草帽，重放最低 96 血。根因是 12 蛛丝做了两顶高礼帽，伞没有缝纫包可修；新增 `wicker_rain_kit.lua`：蛛丝、猪皮先留给缝纫包和伞，缺料时捡取或打蜘蛛，眼球伞优先；删去花伞和留花瓣规则。单元测试、DST Gym V14 种子 11/22/33 通过。旧代码单独重跑 spring 177→277 两份满百日，最长单次黑暗 4.83 秒，无暗伤。死亡场景库现有 249 条，未整库重跑。 | 看 `sv0-replay-ryf3hd76`（spring 第 177 天起三份）是否修伞、补蛛丝，再用同一份代码跑五档百日。 |
| 2026-12-26 | Claude · SV1 三类死因与新一轮五档（进行中，未勾选） | plant-demon 第 237 天在洞穴回程被蜘蛛洞挡住冻死；现在受阻 8 秒或受冻时越过生物继续走，重放两份存活。spring 第 276 天过热时开燃料箱五次都被影怪打断，热死；现在过热且血量高于四成时先取完燃料，按升温速度提前降温，夏天随身留 4 个硝石，重放两份活到第 280 天。love-lxx 第 425 天点燃熊獾尸体后跑远，尸体休眠后仍变异；现在守到烧完，重放一份未再变异。缺蛛丝且不知蜘蛛巢时晴天外出探路，尚未见到实际取回蛛丝。单元测试、DST Gym V14 种子 11/22/33 通过；死亡场景库 252 条，未整库重跑。旧代码第十六轮 `20261226-170225-0hvivb0d`：winter 满百日，day257 活过 82 天时停止让位。 | 第十七轮 `20261226-182940-mqxh2wa7`，五档从头跑百日，同一份代码。通过后核对六本账并写入报告。 |
| 2026-12-26 | Claude · SV1 火把打冰晶巨鹿、丢人与两类背包死因（进行中，未勾选） | 用户说明火把打法：第二发冰晶砸下时绕到身边，冰晶用掉后用火把打，巨鹿虚弱后输出。`Duel.TorchBlow` 替换原来点不着它的 LIGHT 分支；只带火把试打，改好后 3 局 3 胜，剩 112、103、95 血；胜算判断和冬季备战改认火把。第十九轮 `20261226-191240-cu79l3za`：spring 第 214 天死于食人花（重放两份存活）；plant-demon 第 176 天从洞穴返回时丢失，洞穴发往地面的消息都没送到，推测是 48 KB 的地图让回执过大，现在只带有名字的地点、回执只带编号，从该存档续跑已到家；winter 第 307 天背包被装备占满、取不出箱里的草，死于黑暗，新增 `Storage.ShedGear`，重放两份活到第 312 天，最长黑暗 81 帧；同档第 298 天反复捡扔燧石，`Jettison` 不再丢齐套的镐子材料，只过单元测试；love-lxx、day257 存活时停止。场景库 257 例。单元测试全过，Gym 11、22、33 通过。 | 第二十轮 `20261226-201458-pskroa6y` 五档同一代码跑 100 天，通过后核对六本账。 |
| 2026-12-26 | Claude · SV1 第 21 轮开跑 | 第 20 轮（`20261226-201458-pskroa6y`，旧代码）主动停止，未过：plant-demon 第 170 天、love-lxx 第 382 天死亡，其余三档停止时存活。三类死因已改并加入场景库（261 条）：月亮风暴里护目镜用坏后做不出下一副（背包满被判没地方放）；洞里被黏液怪围住；夜里在火边不还手打变异鸟。同一存档重跑：风暴夜 2/2 到第 173 天，洞穴 2/2 到第 383 天且无光 0 帧；变异鸟从 25 血起跑 1/2，从更早的夜里起跑时鸟没有来，尚无满血样本。单元测试全过，DST Gym V14 种子 11、22、33 均 OK。 | 第 21 轮五档从头跑 100 天：`training/runs/20261226-203959-l90airqn`。五档全过才核对六本账。场景库未整体重跑。 |
| 2026-12-26 | Claude · SV1 分片丢人改走第二条通道 | 第 21 轮 love-lxx 第 409 天从洞穴返回时丢失（无死亡，试验因两边都找不到人中止）。存档显示包裹只有 4–6 KB，**更正第 19 轮“消息过大”的推测**；`SendRPCToShard` 双向静默 45 秒，同时模组的 presence 消息正常。根因未查清，同轮另有三次 9 秒左右的同类停顿。改动：重发改为分片经模组通道 `parcel` 投递，仍用原事务编号；邻居编号已超过包裹时视为已收到。把原版通道整条切断的对照 2/2 约 10 游戏秒内到家，正常重放 3/3 到第 412 天。单元测试通过。 | 第 21 轮其余四档跑完后，五档用同一份代码跑第 22 轮。 |
| 2026-12-26 | Claude · SV1 守家新标准与巨兽来袭（进行中，未勾选） | 用户追加标准：“家中任何建筑被砸/任何建筑/作物起火 都判定为失败”。记录器和 `home_trial.py` 已按此判定；按新标准，第 21 轮及以前满百日的 12 局都不算通过。原因：巨鹿落在她 40 格外，并以她 40 格内的建筑为据点，她过去在家边等它。改动：按原版计时器提前 100 秒准备，走陆路到所有建筑 50 格左右以外，夜里先戴灯，来袭前半天先烤暖，预警期不再被叫回家。重跑：winter 第 241–243 天、day257 第 308–311 天（用上一版改动）、plant-demon 第 159–163 天巨鹿，winter 第 287–289 天熊獾，家里均完好，各一份。夏天起火档 spring 第 201–205 天、第 200–202 天和 plant-demon 第 212–214 天家里完好。起火来源查到夏季自燃、雷击、火狗死后的火苗、她引开巨鹿时手里的火把；避雷针石料和火把已改。第 22、23 轮因记录器打印的调用栈被当成崩溃而作废，记录器已改。单元测试全过，DST Gym V14 种子 11、22、33 均 OK。场景库 268 条，新增四条守家场景，未整库重跑。 | 第 24 轮五档：`training/runs/20261226-222147-mu0njkxi`。须五档满百日且家里完好，再核对六本账。 |
| 2026-12-26 | Claude · SV1 守家：第 24 轮与修正（进行中，未勾选） | 第 24 轮（`20261226-222147-mu0njkxi`，手动停止）没通过：plant-demon 第 171 天因原版两只月灵附同一具尸体而崩溃；spring 第 233、234、237 天被巨鹿砸坏 15 处，第 237 天受一次黑暗伤害；winter 第 271、276 天自燃烧了草丛；day257 第 284、285 天熊獾砸坏火炉；love-lxx 到停止时家里完好。五档都没有死亡。改动：尸体防护；离家路线逐段检查障碍，体温 45 度即可出发；扑烟范围从家中心 28 格扩到 48 格，并包括冒烟的栅栏；与巨兽夜战不再退向家里的灯；黄昏按还有多久天黑判断能否去引开；围攻时饥饿不低于 15% 就先处理巨兽；背包满时丢物被拒不再重复；秋季猎犬也按火狗处理。单次重跑：spring 第 233–235 天杀死巨鹿、winter 第 274–278 天、day257 第 282–287 天家里均完好（三档洞穴存档都借用了相近一代；day257 前两次重跑仍有损失，第三次才完好，且那次熊獾没有走近家）。plant-demon 从第 170 天重跑（用较早一版改动）没有再崩溃，但第 207 天蘑菇农场自燃烧开，当时灭火器被亮茄挡住无法加燃料，扑烟范围也还没扩大。全部单元测试和 DST Gym 11/22/33 通过。未解决：又冷又暗时“躲冷”和“找光”来回切换；spring 夏季理智曾到 0；灭火器旁长出亮茄时无法加燃料。 | 第 25 轮 `20261226-231932-xrn12m23` 五档同一份代码运行中，看家是否完好、是否满百日。 |
| 2026-12-27 | Claude · SV1 守家：第 25 轮与修正（进行中，未勾选） | 第 25 轮（`20261226-231932-xrn12m23`）没通过：spring 第 233 天、plant-demon 第 206 天死亡；winter 活到第 333 天，但第 271、283 天草地自燃；day257 活到第 333 天、love-lxx 到第 431 天时家里完好（最后一次查看时）。新代码单档重跑又查出并修改：（1）草丛枯萎后才会自燃，施肥可复活且采摘前不再枯萎，夏天优先给灭火器管不到的枯草施肥，已施的先不采；散落的易燃物先捡走；炎热时不在这类地方附近做杂事；身边的烟先于降温。（2）火狗来袭后灭火器多开 150 秒，火狗在易燃物旁时先引到空地（重跑中还没触发过）。（3）背包放不下降温材料时放下工具。（4）木头不足一半时白天优先砍树，砍树带松果安抚树精（重跑中还没遇到），树精睡处 22 格内不砍；白天逐个清掉占住树林的残留猎犬（重跑刚开始）。（5）夜里火把与武器争手时先撤。结果：winter 第 271–280 天，加施肥后两份重跑，一份家里完好，另一份开局 89 秒散落的腐烂食物起火，之后到第 280 天没有新的火；plant-demon 整段重跑到第 250 天家里完好，最低 58 血（用的是较早的代码）；spring 第 212–236 天一份通过，一份第 229 天被树精打死；第 227 天起再跑一份，第 234 天与巨鹿战后冻死。单元测试通过，DST Gym 种子 11/22/33 结果与平时相同，场景库新增 5 例；spring 第 214 天起火、winter 第 283 天起火因存档已轮换未能加入；整库未重跑。 | 第 26 轮（`20261227-014006-je56rmef`）正在跑，看结果。 |
| 2026-12-27 | Claude · SV1 守家：巨鹿上门与第 26 轮（进行中，未勾选） | 更正上一行：第 25 轮 love-lxx 第 446 天被巨鹿砸了多个建筑，winter 第 315 天被砸 2 个蘑菇农场；day257 活满 100 天且家里完好；plant-demon 整段重跑活满 100 天且家里完好（较早的代码）。又修改：（1）天黑后拿火把走到巨鹿 9 格内才换武器，换手的两秒里不再换回火把；（2）有自己的灯且不低于 25 度时，夜里也不回炉子取暖；（3）背包里能生的营火算作过夜的光，不再在院子内外来回；（4）给灭火器添燃料途中看到烟，先去灭烟；（5）清猎犬只在不下雨时进行；（6）没去引开巨鹿时日志写出原因。结果：spring 第 227–238 天、winter 第 271–280 天、love-lxx 第 445–448 天各两份重跑，都没死且家里完好；love-lxx 两份都打死了巨鹿，最低 121 血；spring 的巨鹿只是被引开，还活着。winter 第 315 天为什么没去引开巨鹿还没查清。单元测试通过，DST Gym 种子 11/22/33 结果与平时相同，场景库 278 例，整库未重跑。 | 第 26 轮出结果后，按出事点处理，或核对六本账并写报告。 |
| 2026-12-27 | Claude · SV1 守家：第 26 轮与修正（进行中，未勾选） | 第 26 轮（`20261227-014006-je56rmef`，手动停止）没通过：plant-demon 第 170 天被巨鹿打死；winter 第 281 天烧蜘蛛巢引燃作物；其余三档停止时存活、家里完好。改动：（1）离家迎上巨鹿后，身上不低于 25 度且看得见，就在碰上的地方打，不再一路退回营火；（2）夜里引怪不再要求光撑到天亮，手里的光够走回家里的灯下即可，替换原来按所站位置判断的规则；（3）夜里巨鹿离家 60 格内就出发；（4）营火照得到时收起火把；（5）院子里的蜘蛛巢周围有任何可燃物就不点，替换只数建筑、放过两个的检查。重跑：plant-demon 第 169–173 天两份打赢；love-lxx 第 445–448 天两份家里完好，其中一份巨鹿没有靠近家。单元测试、Gym 11/22/33 通过，场景库 281 条（未整体重跑）。第 27 轮 `20261227-021451-oazny2jy` 正在跑。 |
| 2026-12-27 | Claude · SV1 守家：第 27 轮与修正（进行中，未勾选） | 第 27 轮（`20261227-021451-oazny2jy`，手动停止）没通过：spring 第 185 天雷击引燃 3 丛浆果和 7 丛草；其余四档停止时存活、家里完好。winter 单档重跑（`sv0-replay-l5f71tlq`）第 286 天熊獾砸了厨房，第 287 天死亡。改动：（1）能打雷的大雨里她留在避雷针管得到的范围内，范围外的家务等雨小；（2）引巨兽离家时，若去营地要穿过院子，就从所站一侧直接出去；（3）夜里换好武器后的最后几步不再因太暗退回；（4）巨兽已进院子时，剩下的火把够走回灯下即可；（5）听到巨兽吼声后一天内，黄昏就先做火把，替换“天黑前 45 秒才做”的限制。验证：spring 第 185→195 天、winter 第 286→290 天两份，均存活且家里完好（其中一份被蜘蛛战士打到 45 血）。单元测试、Gym 11/22/33 通过；死亡场景库 284 条，未整库重跑。第 28 轮已用这份代码开跑。 |
| 2026-12-27 | Claude · SV1 守家：第 28 轮与修正（进行中，未勾选） | 第 28 轮（`20261227-023947-52xy40mi`）没通过：spring 活满 100 天，但第 233 天家被巨鹿砸过；winter 第 308 天饿冻而死；day257 第 292 天死亡；plant-demon 第 170 天被巨鹿砸家；love-lxx 活满 100 天（第 378.47–478.48 天），家完好，最低 100 血。修正：（1）撤离路线选定后不再每 12 秒重画，石墙缺口在远处也检查；（2）岗位火与缺柴补救，备柴期限改用世界时间；（3）巨鹿没有盯上她时，先估算能否在冻僵前打赢，算不赢不靠近。验证：spring 第 233 天起重跑三份，都到第 242 天，未掉血，家完好（`sv0-replay-02tc9_fo`）。试过主动猎杀留在附近的巨鹿，三份死两份，已撤掉。未解决：winter 第 303 天留下的巨鹿第 314 天自己走回来砸家。未验证：winter 第 304 天黑暗约 9 秒的修正。单元测试、Gym 11/22/33 通过；场景库 291 条，未整库重跑。下一步：用同一份代码开第 29 轮。 |
| 2026-12-27 | Claude · SV1 守家：第 29 轮与修正（进行中，未勾选） | 第 29 轮（`20261227-041946-_lgy8zxc`，手动停止）没通过：winter 活满 100 天（第 233–333 天），家完好，最低 50 血，最长连续黑暗 107 帧；spring 第 241 天饿死；plant-demon 第 234 天饿死；day257 第 284 天熊獾砸家；love-lxx 第 423 天熊獾砸毁鱼人工具棚、第 429 天火狗引燃两口锅。用户新规则：不烧蜘蛛巢，三级巢才用武器打掉，在家做家务时顺手打小型敌对生物；旧的烧巢和专程清蛛已删。修正：（1）同一件装备 15 秒内来回换超过 5 次即拒绝，替换雨伞与火把的专用规则；（2）做镐子前按缺几样材料腾几个空格，腾出去的东西 120 秒内不再捡；（3）猎犬过后灭火器多开一天（原 150 秒），火狗引到 56 码内的空地再打，不再因灭火器开着就地打；（4）黑暗中手边有火把时只走 1 秒内能到的光。重跑：day257 第 284 天两份、love-lxx 第 429 天两份、第 423 天一份，家都完好；plant-demon 第 233 天到第 235 天 125 血；第 209 天过热活下来，最低 50 血。未验证：蜘蛛女王来时先穿甲、换装规则的实际效果、第 423 天找不到路的原因（已加日志）。单元测试、Gym 11/22/33 通过；场景库 296 条，未整库重跑。下一步：用同一份代码开第 30 轮。 |
| 2026-12-27 | Claude · SV1 守家：第 30 轮与修正（进行中，未勾选） | 第 30 轮（`20261227-053317-yhj1kpe2`，手动停止）没通过：spring 第 236 天饿死；winter 第 241 天、day257 第 309 天因同一行日志写错（`tostring` 无参数）崩溃；love-lxx 第 418 天烧了一丛草、第 423 天熊獾砸厨房；plant-demon 停止时在第 245 天，家完好，最低 87 血。修正：（1）崩溃行；（2）可选制作的预留不再扣住普通种子，先播种，spring 从第 177 天重跑两份到第 199 天，前 9 天播种 21、26 次（第 30 轮 5 次），家完好，最低 125、97 血；（3）夜里找不到空地时，把火狗引到亮处可燃物最少的角落，第 418 天重跑两份没着火；（4）白天熊獾离她 120 码内、离家 100 码内就去迎（原 80 码），离开 64 码后停住不动的也回去引；它闲站在建筑 7.5 码内时最多等 8 秒再打，因为挨第一下会捶地砸坏周围 6 码。第 422 天重跑：改（4）的迎击距离和等待之前两份，一份砸了灭火器等 5 件；改完后三份家都完好，其中一份打死并烧了熊獾。spring 第 199 天以后未单独重跑。单元测试、Gym 11/22/33 通过；场景库 299 条，未整库重跑。下一步：第 31 轮，五档同一份代码。 |
| 2026-12-27 | Claude · SV1 守家：第 31 轮与修正（进行中，未勾选） | 第 31 轮（`20261227-062851-o7fupu6z`）没通过：spring 第 194、195 天雷击烧了一丛草和 3 个箱子，第 233 天巨鹿砸了 2 个箱子和鸟笼；winter 第 269 天野火烧了树苗和草；其余三档仍在跑。修正：（1）找材料时从新看到的地方接着往下走，不再每看一格就回家，先看远处；远路按直线的 1.35 倍估算回程；在石头旁先挖完再回家。spring 从第 177 天重跑两份，家完好，一份第 182 天挖到石头并建成第二根避雷针，另一份到第 188 天还没找到；（2）灭火器的管理范围从储物半径放宽 10 码，winter 的第四台（31 码）第一次被添燃料和打开，第 266→272 天家完好；（3）打巨兽的随从时，同一位置连续下令 12 次未成就搁置 30 秒，plant-demon 第 192→194 天打果蝇王全程满血（原来十分钟空打 1.7 万次，饿到 20 血）；（4）巨兽来袭时，一两只零散或睡着的猎犬只占 6 码，不再各封住 20 码，spring 第 232→235 天两份都在巨鹿落地前离开，家完好；（5）夜里手上没有光源时，火把不受换装次数限制。场景库加 4 条，共 303 条。单元测试全部通过；DST Gym 种子 11/22/33 在第（1）项后半和第（4）项改动之前通过，最终代码只跑完一个种子，其余待补。下一步：继续第 31 轮剩余三档；spring 从第 232 天、winter 从第 266 天用新代码跑到底，再开第 32 轮 |
| 2026-12-27 | Claude · SV1 守家：第 31 轮结果与修正（进行中，未勾选） | 第 31 轮（`20261227-062851-o7fupu6z`，手动停止）只有 plant-demon 通过（第 259 天，家完好，最低 20 血）。love-lxx 停止时在第 455 天，家完好。spring 第 268 天死亡（猎犬、影怪、过热，理智低）；winter 活到第 333 天，但第 269 天野火、第 314 天巨鹿砸了 3 个蘑菇农场；day257 第 338 天过热死亡，家完好。更正上一行：spring 从第 177 天的单档重跑漏掉了储藏柜（只有整轮导入时才转成冰箱），食物少一整柜，两份的食物、理智和存活结果作废（一份第 236 天饿死，另一份第 235 天被巨鹿砸家）。修正：（1）停在家附近不动的巨鹿也算在场，先暖身；夜里有自己的火时，去迎巨鹿所需的火把时间按距离算。spring 第 232→235 天三份家完好，最低 125 血；（2）食人花旁过热时先砍掉花再走，不再因过热中断。day257 第 338→340 天两份都活着，家完好，最低 101 血；（3）巨兽来袭前不再摘不能直接吃的石果，时间不够就不停下找吃的。winter 第 313→315 天三份家完好，最低 125 血，巨鹿停在离家 100 码外；（4）墙外游荡猎犬满 4 只就清，打的时候手里的矛不再被阳伞换下；拿花和冰时绕过围墙。spring 第 265 天起的两份仍有一份第 272 天死亡，猎犬几乎没减少，**未证明有效**，靠第 32 轮从第 177 天验证。场景库加 3 条，共 306 条。单元测试全过；DST Gym 种子 11/22/33 用最终代码全部 OK。 | 第 32 轮（`20261227-075847-sz0_ejpo`）五档同一份代码 |
| 2026-12-27 | Claude · SV1 守家：第 32 轮结果与修正（进行中，未勾选） | 第 32 轮（`20261227-075847-sz0_ejpo`，手动停止）五档都不合格：plant-demon 第 171 天死于月亮风暴里打巨鹿；spring 第 233 天被砸、第 243 天死于猎犬潮；winter 第 272 天着火、第 314 天黑死；day257 第 309 天、love-lxx 第 423 天家里被砸。机制与修正：两只以上敌人时先穿甲再打（替代原来较晚的穿甲步骤）；出门避巨鹿走过 50 后不再绕回家附近；打三级蜘蛛巢时出手间隔不让出任务。winter 有三个原因：燃料账只看总燃烧秒数，19 份格罗姆黏液掩盖了木头、树枝、草、燧石归零，改为四样各自低于一半即补；包满拿不了柴，改为先放下一件装备；理智 28% 时影手灭火，新增夜里赶走影手。day257 是冻着时允许回家用火炉，改为血量过半且能生火时留在外面自己点火，密林里也找更窄的空地。love-lxx 改为巨兽落在守点附近时直接迎上去，缺存档，未复验。复验：winter 第 314 天四份（`sv0-replay-nh6az33i`）写本行时都活着，一份赶走影手，三份开始砍树，一份的避雷针在开局巨鹿战中被砸；plant-demon、spring 的同时刻重跑全部存活且家完好。单元测试通过，V14 种子 11、22 正常。场景库 310 条，未全部重跑。 | 用同一份代码跑第 33 轮五档 100 天，每隔几代存档留一份。 |
| 2026-12-27 | Claude · SV1 守家：第 33 轮结果与修正（进行中，未勾选） | 第 33 轮（`20261227-091134-g69btp2f`）只有 plant-demon 合格（第 159–259 天，家完好，无黑暗伤害）。love-lxx 活满第 378–478 天，但第 446 天巨鹿激光砸了鱼人工具棚，家里不合格；winter 第 303–304 天巨鹿进家砸了东西，第 307 天死于黑暗；day257 第 302 天饿死；spring 第 257 天死于影怪（两档家完好）。机制与修正：巨鹿落地后不再因饥饿 40% 丢下它回家，守点前先吃饱，背包满先腾格子做火把，追击瞄准它的前方，22 度一律撤退改为按剩余血量估算打不打得完；背包全满时允许把杂物丢在脚下；夜里对正在追她的已知敌人，火把和武器只在出手时交换（替代“只有巨型 Boss 才允许换手”）；采冰途中不再重选目标。蜘蛛巢边等蛛丝的专程没有收获，已关闭。复验：winter 第 303 天四份活到第 307 天、家完好（`sv0-replay-lpix3ycg`）；day257 第 300 天三份活到第 308 天、家完好（`sv0-replay-a64bjy88`）；love-lxx 第 444 天三份到第 446–447 天、家完好，当时没带远的原因未查清；spring 第 251 天四份过了猎犬潮，其中一份第 255 天夜里打果蝇王时黑暗 197 帧、两次黑暗伤害，换手已再改，正在重跑。场景库 313 条，未全部重跑。 | 看 spring 重跑，跑单元测试和 V14 种子 11、22、33，再用同一份代码跑第 34 轮。 |
| 2026-12-27 | Claude · SV1 守家：第 34 轮结果与修正（进行中，未勾选） | 第 34 轮（`20261227-110538-dv0cpbfj`）spring 合格，第一次活满第 177–277 天且家完好。plant-demon 第 170 天在月亮风暴里没戴护目镜打巨鹿死亡；day257 第 284 天在熊獾守点死于青蛙（两档家完好）；winter 第 285 天熊獾砸坏一台灭火器，第 290 天夜里站在火里反复换两根火把 178 次后烧死。love-lxx 到约第 443 天活着、家完好，为了换新代码主动停下，不算通过。机制与修正：风暴中巨兽来前先取得护目镜；贴身或刚咬过她的青蛙一律算危险（未复现）；巨兽正走来时不再外出摘吃的，并更早迎上；手上已有光源就不再换火把；家里长出亮茄时不分季节先备够武器再清除（替代只在秋冬备武器），站到机器离亮茄远且最近的一侧制作；守点前先捡炉边火把，拿不到箱里的草就去摘，最后用唤星者法杖（未复现）；备战装备一天内不再放下。复验：plant-demon 第 170 天四份活到第 172 天，第 197 天两份清掉三棵亮茄、给灭火器加上燃料、到第 201 天家完好；winter 第 284 天两份到第 287 天、第 290 天两份到第 294 天，家完好；day257 旧一版新代码两份到第 317、320 天，其中一份第 309 天夜里巨鹿进家砸了东西，修正后未重跑。单元测试通过，V14 种子 11、22、33 正常。场景库 318 条，未全部重跑。 | 用同一份代码跑第 35 轮，五档都要活满 100 天且家完好。 |
| 2026-12-27 | Claude · SV1 守家：第 35 轮结果与修正（进行中，未勾选） | 第 35 轮（`20261227-122005-4wc5_z_z`）五档都不合格。love-lxx 第 379 天在洞穴里被凝胶怪吞掉，winter 第 246 天死于蜘蛛女王带来的小蜘蛛，day257 第 273 天热死（三档家完好）；plant-demon 第 201、205 天家里起火；spring 第 234–235 天夜里巨鹿砸了避雷针、雨量计、巨型蔬菜秤和晾肉架。plant-demon 和 spring 此后主动停下。机制与修正：凝胶怪冒到脚下时立刻走开（未复现）；先把小蜘蛛引离女王再杀（替代以女王默认奔跑速度判断能否甩开）；避暑回家和去打巢可用长途寻路；夏天先开完所有灭火器再加燃料，应急冷火堆避开灭火器射程；打巢时穿冬衣上路，近处才换护甲；不急的饥饿不再打断取暖，刚为天黑拿出的火把 30 秒内不收。复验：winter 第 246 天两份到第 249 天，最低 101、61 血；day257 第 273 天两份都过当天，最低 114、109 血；plant-demon 第 201 天两份到第 203 天，家里没起火。打三级巢仍走不到最后一段，spring 的两处修正尚未从存档复验。单元测试通过；V14 种子 11、22、33 正常，但在最后两处修正之前跑的。场景库 323 条，未全部重跑。 | 复验 spring 和打巢，用同一份代码跑第 36 轮，五档都要活满 100 天且家完好。 |
| 2026-12-27 | Claude · SV1 守家：第 36 轮结果与修正（进行中，未勾选） | 第 36 轮（`20261227-130138-8p64mux6`）不合格，主动停下。spring 第 221 天夜里家里起火，第 233–234 天巨鹿砸家，第 255 天冻死；love-lxx 第 422–423 天家里起火（人活着）。winter、day257、plant-demon 停下时活着、家完好，未满 100 天。另从 spring 第 221 天用中途代码长跑两份，家完好，分别在第 267 天（理智归零，被影怪打死）和第 270 天（被果蝇王追着热死）死亡，其中一份有一次连续黑暗 154 帧，超过 5 秒。机制与修正：秋天火狗还在时灭火器不因火坑而停；火坑烧着时不给会浇灭它的灭火器添燃料；不足 12 秒的火把不再算光源；附近有火时，开着的灭火器燃料低于 35% 就添；非巨兽战斗中过冷或过热时退到烧着的火坑或冷火坑边打；果蝇王不再压过降温；捡冰和采花保留已找到的路线 6 秒；战斗间隙可以打开待命的灭火器。复验：第 221 天夜里两份无黑暗、无起火；第 254 天两份过了出事那天，但没冷到要退，新动作未用上；第 264 天两份到第 268 天，最低 77 血；第 270 天三份都过当天，最低 99 血。love-lxx 的船火读档即灭，只有单元测试。单元测试通过；V14 种子 11、22、33 正常。场景库 328 条，未全部重跑。 | 用同一份代码跑第 37 轮，五档都要活满 100 天且家完好。 |
| 2026-12-27 | Claude · SV1 守家：第 37 轮结果与修正（进行中，未勾选） | 第 37 轮（`20261227-141618-w3p_g185`）五档用同一份冻结代码都活满 100 天，无死亡，最低血量依次为 spring 69、winter 87、love-lxx 117、day257 101、plant-demon 114；最长连续黑暗 70 帧，黑暗伤害 0。守家标准只有 spring 通过。plant-demon 第 235 天巨鹿砸锅和冰箱；winter 第 314 天巨鹿砸四个蘑菇农场和两个晾肉架；love-lxx 第 458 天烧 13 丛草；day257 第 346 天大火，烧 25 个箱子、8 口锅等。机制与修正：巨鹿落点离她 40，守点离最近建筑由 56 加到 90，找不到这样的地时沿用原距离；守点旁 12 以内允许拾取；血量高于 65% 的部分折算成受冻时间，够打完就不撤；冬天以外有火狗在家 40 以内就开灭火器，离开或死后再保持 60 秒；没有灭火器覆盖的家，夏天用冰给水壶灌 5 次水，成片冒烟时浇灭。复验：plant-demon 两份、winter 两份、love-lxx 两份、day257 两份都过了出事那天，家完好，最低血量 121；day257 两份没有再出现冒烟，灌水已用上，浇灭只有单元测试。单元测试通过；V14 种子 11、22、33 正常。场景库 332 条，未全部重跑。 | 用同一份代码跑第 38 轮，五档都要活满 100 天且家完好。 |
| 2026-12-27 | Claude · SV1 守家：第 38 轮结果与修正（进行中，未勾选） | 第 38 轮（`20261227-154310-5_yrilcw`）不合格。love-lxx 活满 100 天，最低 105，家完好；winter 活满 100 天，最低 100，但第 321–322 天家里起火；day257 第 273 天热死；spring 第 251 天冻死；plant-demon 第 210 天模组报错停服。从未跑到的日子接着重跑，另查出 day257 第 310 天、plant-demon 第 244 和 246 天三处。机制与修正：灭火器不再为远处的火狗常开，雨天和冬天不管，不浇火坑（spring 死因，原规则是第 37 轮后加的）；取暖认营火和火坑的火苗，去火炉的路被挡就先不去，冬天烤到 35 度、有亮茄时 50 度再走；盐箱被亮茄挡住且饿急时穿甲冲进去取食；武器按合计耐久算够不够打巨鹿，洒水壶不算武器；火狗引不到空地时用 2 格步长再找并重试；家附近 130 以内有游荡的巨鹿时，不分季节，白天吃饱烤暖后先去守点生火。复验：day257 热死处六份、spring 两份、winter 两份（到第 333 天）、day257 第 310 天两份（到第 357、355 天）、plant-demon 从第 246 天三份（到第 252 天）都活着且家完好；plant-demon 从第 241 天的两份仍在跑。火狗细步长、冲盐箱两处只有单元测试。单元测试通过；V14 种子 11、22、33 正常。场景库 339 条，未全部重跑。 | 用同一份代码跑第 39 轮，五档都要活满 100 天且家完好。 |
| 2026-12-27 | Claude · SV1 守家：第 39 轮结果与修正（进行中，未勾选） | 第 39 轮（`20261227-173927-lrvfvq05`）五档都不合格。spring 活满第 177–277 天且家完好，但最后 28 天理智大多接近 0；plant-demon 活满第 159–259 天，第 235–236 天家里被砸、着火；winter 第 312 天夜里没有燃料，死于黑暗；love-lxx 第 456 天夜里被月亮青蛙围攻，手里没有武器，死亡；day257 第 272 天因电脑内存不足被停，不计她的失败。用户新增两条要求：家里物资应持续增长，每轮用 `playtest/home_stock.py` 出表；家里移植的草、树枝、作物等熟了就收。用户 2026-12-28 指定：day257 冰眼旁的亮茄特意留着，不打，可用冰魔杖冻住；尖刺灌木只用暗影镰刀或穿荆棘甲收。查明并修正的机制：离家 60 格内的移植植物熟了不收；winter 一块田超出 28 格，外圈作物不归她管，熟后烂掉（现按相连农田算到 44 格）；田里播种总排在除草前，成熟缠人藤守住作物（现先挖藤，替换“守着熟作物才优先”的规则）；家里地上的工具离远了看不见，回来做新的又作废；灭火器夏季以外反复加燃料；理智装备反复捡放；理智接近满时仍磨损海象帽；没有退路时站着挨打。第 40 轮用含这些修正的同一份冻结代码。 |
| 2026-12-27 | Claude · SV1 守家：第 40 轮结果与修正（进行中，未勾选） | 第 40 轮（`20261227-202227-5g26vw02`）不合格。love-lxx D393 黄昏连续黑 535 帧、1 次黑暗伤害（三株亮茄围家，未做火把），停跑。plant-demon D201 模拟几乎停住被判卡死（镰刀割下的 224 根树枝逐帧逐根算路），家完好。spring D276 夜死于 crawlinghorror，此前火狗累计 132 伤害，无护甲（树枝 201→1，其中 603 根作燃料，同期草 100→473）。day257 D309 制图桌和冰箱被巨鹿激光砸毁（她退回家中熔炉取暖，巨鹿跟入）。winter D285 前后人工停跑，家完好，但理智曾到 0。修正：家有野生亮茄时黄昏前备火把；就地候选限 24 个、散落 12 件起先拾；草与树枝少者不作燃料；巨鹿追击时不退回家中取暖；冰魔杖冻住保留的亮茄后用镰刀收割（D272 两份重跑，36 丛草各收 35 丛）。单元测试整套与 DST Gym V14 11/22/33 通过。未解决：spring、winter 的理智，winter 的木头与食物下降，D273 火狗引燃草丛。 |
| 2026-12-27 | Claude · SV1 守家：第 41 轮结果与修正（进行中，未勾选） | 第 41 轮（`20261227-213642-15un9sdc`）不合格。spring D243 冻死（家完好）：湿帽子整冬不干，理智归零，又与够不着的猎犬对峙两分钟。love-lxx D414 电网旁的蜂箱起火，九次去扑都被判为不安全。winter 停跑时活到 D317、家完好；day257 D283、plant-demon D217 返程时两个分片都找不到她，被测试器中止，当时血量和家正常。**修正**：随身物品按真实时间晾干；冷时找火坑的范围扩到 64；20 秒双方不掉血就回家；电网旁的箱子可以站在线外处理；受冻且只有弱敌追时先点火取暖；冰猎犬算进果蝇王的战斗；追打巨鹿按本场实测速度估算；白天旧武器够打掉它剩余血量一半就迎战；草和树枝满 80 时田里的活优先，冬天种子不足 60 颗时不种反季作物；分片心跳按真实时间限速（16 倍速下空洞穴的消息积压，返程越等越久）。**重放**：spring 自 D229 三份都到 D239，家完好，最低血 110、69、108（前一版四份中两份家被砸）；winter 自 D249 两份 D259 存粮 509、575，旧代码 206，种子数未明显增加。分片限速只过了单元测试，待第 42 轮验证。场景库 350 条，全部未重跑。单元测试与 Gym V14 种子 11、22、33 通过。按用户要求撤掉“天黑前在家先拿武器”和“没有退路时还手”两处改动，带着它们的 `20261227-225238-e6bntnwj` 开跑不久即停；love-lxx D456 月亮青蛙那次死亡因此仍未解决。随后按用户要求把收尖刺灌木改为先荆棘甲、没有才用暗影镰刀、都没有就不收（原来是镰刀优先），第 42 轮再次重开为 `20261227-230158-2omhnys_`，后按用户要求中途停止，见下一行。第 42 轮开跑后又改（未进第 42 轮，留给第 43 轮）：背着背包时先脱包穿甲，一口气收完再背回，优先于普通备料；荆棘甲在整个家里找；尖刺灌木黄昏也收（plant-demon 30 丛从 D165 熟到 D201 没收，因为只许白天收）。plant-demon 从 D181 重跑：D183 收完 30 丛，未掉血，背包随即背回。 |
| 2026-12-28 | Claude · SV1 交接（未勾选） | 用户要求停止测试、存档并交接。第 42 轮（`20261227-230158-2omhnys_`）中途停止，不算通过：spring D269、plant-demon D237、winter D286、love-lxx D429、day257 D287，五档都活着、家都完好、黑暗伤害为 0；spring 理智在 D263–265 停在 0，winter 木头 0、食物 3。第 42 轮之后只加了背着背包时用荆棘甲收尖刺灌木，单元测试与 Gym V14 种子 11、22、33 通过，plant-demon 重跑一份通过，未跑五档。全文见 [SV1 交接](docs/reports/sv1_handoff_20261228.md)。下一步：spring 雨季缺雨具，winter 不砍树，love-lxx D456 月亮青蛙。测试须先得到用户同意。 |
| 2026-12-28 | Codex · SV1 接手与生命账夜战（未勾选） | [证据与五档库存](docs/reports/sv1_r42_review.md)。替换单挑和群战中无光接近时的无条件等待，敌人已能打到她时交回撤退逻辑。规则清单 3920。Lua 243、Python 268 通过，V14 三种子完成，11/33 仍有取水失败。改前后 D456 各三份都未复现月蛙袭击，实战效果未知。修后短回放 `sv0-replay-c5nn779n` 5/6，另一个春档 D263 雷击引火。补录月蛙、受冻和雷击。核验工具按保留副本来源找原日志，254/348 来源通过，94 条仍阻塞，全库及第 43 轮未跑。下一步查 `sv0-replay-1itx6ox_/home_probe_1` D251 取燃料取消。 |
| 2026-12-28 | Codex · SV1 第 43、44 轮（未勾选） | [43](docs/reports/sv1_r43.md) 冬档黑暗、植物魔档冻死。[44](docs/reports/sv1_r44.md) 失光修复后五档停盘时仍活着，冬档天亮巨鹿拆三处。两轮均附季节库存。修正防守出门时限、合堆取料和洞穴返程，3914 条规则。第 45 轮五档新开，另查旧档女皇堵路。 |
| 2026-12-28 | Codex · SV1 第 45 轮（未勾选） | [五档与库存](docs/reports/sv1_r45.md)。植物魔档 D206 满包过热死亡。腾格改后 5/5 存活但仍有过热。口粮同帧重复求解和饥饿时取肥已改，第 46 轮五档冻结启动，规则 3917。场景来源核验 267/361。 |
| 2026-12-28 | Codex · SV1 第 46 轮（未勾选） | [五档库存、速率和回放](docs/reports/sv1_r46.md)。冬档 D242 击杀巨鹿。植物魔档 D185 冻死，追击路径拒绝 1400 次。第 240 代同起点改后两次都到 D186，不冻不饿，但理智仍为零。另有月风暴火花起火和藤蔓死亡，已登记。 |
| 2026-12-28 | Codex · SV1 第 47 轮（未勾选） | [五档与回放](docs/reports/sv1_r47.md)。均存活、无家损，spring D202 两次关机后超时，最长 9.53 秒，暗伤 40.02。冬档预煮收锅各 4 次，库存仍下降。关机前改查现场独立光源，[第 48 轮](docs/reports/sv1_r48.md)五档从原档起跑。 |
| 2026-12-28 | Codex · SV1 第 48 轮（未勾选） | [库存和证据](docs/reports/sv1_r48.md)。春档 D201 火狗引燃花台，次日原建筑仍在，判失败。预警保护与降温冲突已调整，三次均未过热或起火。冬档短试验巨鹿拆两座蘑菇农场，预警备灯路线修正后三次回放均零家损。已启动[第 49 轮](docs/reports/sv1_r49.md)。 |
| 2026-12-28 | Codex · 评分指引 | 新增[生存评分表](docs/design/SV_SCORING.md)，更新本机 AGENTS.md 和计划判负说明。已核对入口和分值示例。未改运行代码或跑游戏，后续 SV1 需核查家损监测范围。 |
| 2026-12-28 | Codex · 评分补充 | 更新 AGENTS.md、[评分表](docs/design/SV_SCORING.md)和本计划。核对黑暗、潮湿边界和精神下降算例。仅文档，未跑游戏，SV1 进度不变。 |
| 2026-12-28 | Codex · 巨兽评分 | 更新 AGENTS.md、[评分表](docs/design/SV_SCORING.md)及本节，核对两组独立计分算例。仅文档，未跑游戏，SV1 进度不变。 |
| 2026-12-28 | Codex · 自动计分与版本对照 | train.py、sv_auto.py、test_sv_auto.py、AGENTS.md 和评分说明。复用 SV1 正在开发的 observe.lua 和 sv_home.lua，未改模组。272 项 Python 测试通过。隔离春档 sv-auto-agtvk7v6 → sv-auto-c23aj36o，双片同起点各约 130 秒，82.38901 → 82.38899，自动对比仅精神分微降，不据此判断优劣。未回填旧记录。后续每轮读逐档报告并查退化原因，其他档与长期生存仍待验。 |
| 2026-12-28 | Codex · SV1 第 49 轮（未勾选） | [逐档库存和三种反例](docs/reports/sv1_r49.md)。春档 48,015 秒，冬档 39,185 秒爬行恐惧击杀，其余中止。改冬季采收、途中火坑预算和单程返家。加强损伤监测，[第 50 轮](docs/reports/sv1_r50.md)五档已启动。旧场景库预检仍失败。 |
| 2026-12-28 | Codex · SV1 第 50 轮（未勾选） | [库存、计分、对照](docs/reports/sv1_r50.md)。257 档 D274 在距家 27.759 处生成火狗火焰，−999。改引离选点和出手复核，同起点 7 次短测存活，仍需火狗实战。[第 51 轮](docs/reports/sv1_r51.md)同版五档已启动。 |
| 2026-12-28 | Codex · SV1 第 51 轮（未勾选） | [库存、计分、月雹对照](docs/reports/sv1_r51.md)。257 档 D260 变异鸟敲骨。警戒后落鸟远离，前后各一次陨石伤树仍判负。两次读书导致一局精神降分。保留边界和旧库预检失败记录。[第 52 轮](docs/reports/sv1_r52.md)已开。 |
| 2026-12-28 | Codex · SV1 第 52 轮（未勾选） | [逐档季节库存、计分与回放](docs/reports/sv1_r52.md)。冬档 D253 猎犬先咬栅栏。调整候战距离、火狗战临时冷火和家内活物扑烟。最后 4 个短测通过，混合犬群仍有风险。旧库来源修复 18 条后仍 76 条阻塞。规则 3953。[第 53 轮](docs/reports/sv1_r53.md)五档同版启动。 |
| 2026-12-28 | Codex · SV1 第 53 轮（未勾选） | [五档库存、计分与短测](docs/reports/sv1_r53.md)。春档 62.7747 日暗伤致死，Love LXX D412 蜜蜂起火，257 档 D267 陨石伤树，各 −999。冬档与植物档中止。修正致死回调计分、扑烟、返程光照、避炉和野火选位。在途搜索 27.81→6.12 次/游戏秒。最后短测 5/5，场景库仍有旧来源错误，未通过。规则 3964，[第 54 轮](docs/reports/sv1_r54.md) 35935b68 开始。 |
| 2026-12-28 | Codex · SV1 第 54 轮（未勾选） | [季节库存、分项计分与回放](docs/reports/sv1_r54.md)。257 档 D267 陨石伤树 −999，春档 57.6875 日冻死，余三档中止。替换巨鹿脱战等待与远程回暖估时，最后 5/5 生还守家，4/5 无冻伤。场景库来源仍有阻塞。规则 3968。[第 55 轮](docs/reports/sv1_r55.md)已启动。 |
| 2026-12-28 | Codex · SV1 第 55 轮（未勾选） | [季节库存、分项计分与回放](docs/reports/sv1_r55.md)。257 档 D260 陨石伤树、春档 D200 背包起火，均 −999。五档中止时均活着，无暗伤。修正扑烟等待、战斗添火与火把保留。最后短测 3/3，唯一遇果蝇王的一局击杀成功。规则 3968，旧场景库仍有来源阻塞。[第 56 轮](docs/reports/sv1_r56.md)已启动。 |
| 2026-12-28 | Codex · SV1 第 56 轮（未勾选） | [分项、季节库存与短测](docs/reports/sv1_r56.md)。五档中断均存活，Love LXX D409 杀人蜂起火、257 档 D270 陨石伤树，均 −999。冬档无暗伤但连续 5.367 秒失光。取回水壶、留水与安全侧交互、近坑添火短测完成，未复现实际泼蜂。Lua 243、Python 272，V14 两个种子取水受阻。场景库旧来源预检仍失败。第 57 轮 7357c56bc 五档已启动。 |
| 2026-12-28 | Codex · SV1 第 57 轮（未勾选） | [逐档计分、季节库存与短测](docs/reports/sv1_r57.md)。冬档 100.021 天守家 23665.00，粮食及理智未过。春档 40.719 日火狗余火死亡，9637.48。两 Love 档起火、植物魔巨鹿伤冰箱，三档 −999。火狗退路、灭火器范围与燃料、扑烟、预警备火及缺粮采收短测，衣服反复归类 51→0。Lua 243、Python 272、末版 V13/V14 三种子均零任务失败，整库旧事故预检冲突。第 58 轮 b96c6c468 五档已启动。 |
| 2026-12-28 | Codex · SV1 第 58 轮（未勾选） | [逐档计分、季节库存和回放](docs/reports/sv1_r58.md)。冬档 24102.20 与植物魔 40791.30 各守家 48015 秒，冬档精归零，两档跨片首十日粮食比未知。春档巨鹿激光、Love LXX 蜜蜂起火、257 陨石伤树，均 −999。短测近战除两株野生亮茄，另一次一发冻住保留株取腐补机。第 59 轮 9a5ab665c 五档原档重开。 |
| 2026-12-28 | Codex · SV1 第 59 轮（未勾选） | [分项、季节库存、短局](docs/reports/sv1_r59.md)。五档均−999。春档满百日但巨鹿拆蘑菇农场，冬档熊獾拆箱，Love LXX 玩具马撞实验室，257 陨石伤树，植物魔 D246 火狗起火。短局确认野生两株击杀、保留株一发冻结，取腐烂物补机。第60轮 d51e7d73b 五档已启动，继续查植物魔追猎落水与失守。 |
| 2026-12-28 | Codex · SV1 第 60 轮（未勾选） | [评分、分片与季节库存、伞具和双石回放](docs/reports/sv1_r60.md)。Love LXX 46541.98、植物魔 29611.67、冬档 24699.24 守家满百日，植物魔理智归零、冬档食物比 0.45。春档 23.906 日过热死 6742.36，257 档 D280 陨石伤树 −999。后续替换火源选址、制伞备料和暖石轮换，Lua 246、Python 272、V13/V14 三种子通过，场景源 351/420，整库仍因旧记录不符中断。[第 61 轮](docs/reports/sv1_r61.md) fa114c235d1c 五档从原档重开，继续核对降温、首起家损和光照。未提交、未发布。 |
| 2026-12-28 | Codex · SV1 第 61 轮中途规则更新 | [陨石豁免和雨夜回放](docs/reports/sv1_r61.md)。按用户指示只豁免陨石直接家损，仍记原始事件，持续监测。257 档停测片段修正为 1783.82 分，旧监测缺口不能判过。另批 20261228-201654-r61b-spqOzRC6 与其他四档机器人代码相同，从原存档重开。 |
| 2026-12-28 | Codex · SV1 第 61 轮（未勾选） | [季节库存、陨石豁免、分项及短局](docs/reports/sv1_r61.md)。植物魔 38045.10、冬档 26392.06 守家满百日，冬档十日食物比 0.453。春档 13921.65，83.61 日死亡，最长失光 5.9 秒。Love LXX D424 熊獾伤冰箱、257 档三次陨石免罚后 D271 火狗点火，各 −999。新批次 20261228-212439-zqh17nb3 同版五档重开。 |
| 2026-12-28 | Codex · SV1 第 62 轮（未勾选） | [逐档成绩、库存、吸热火与火狗复核](docs/reports/sv1_r62.md)。植物魔 36445.01，春档 93.59 日过热死 22656.07。冬档、Love LXX、257 档各 −999，停测仍活 24.96、36.30、93.38 日。五档观察均值 69.65，排除 −999 后 96.80。冷石成功取用后取消旧预冷，采矿和库存调整。新批次 20261228-231903-1qqdyyst 同版重开，保留守家锁分并跟踪首命。 |
| 2026-12-29 | Codex · SV1 第 63 轮中途，任务抢占 | [同日起点、分项与原版中断回执](docs/reports/sv1_r63.md)。候选 1515312161ea，春 D188 制甲被打断 30→0，植物魔 D200 播种被饿打断 38→0，实际播种 11→6，冬 D269 夜间浇水被黑暗打断 12→0。257 档 D271 无取腐烂物或捡矛离岗循环，补料 7 次。Lua 246、Python 273、V13/V14 各三个独立种子通过，来源 379/448，全库未通过，规则 4068。R63 旧版春档死亡，冬档蜘蛛打围栏、257 档野火均锁 −999，继续跟踪四档首命。另有短局 rqhevspx 火狗打栏，已入库，后续查追击走位。SV1 未勾选，未提交、未发布。 |
| 2026-12-29 | Codex · SV1 第 63 轮（未勾选） | [成绩、库存、反例与逐次对照](docs/reports/sv1_r63.md)。Love LXX 49942.07、植物魔 38093.09 守家百日。春档 18.82 日死于黑暗，冬档蜘蛛伤栏、257 档野火仍活 100.02、100.01 日，三档 −999。纠正原生中断原因、开箱后折返、取暖和守点照明。94dfa898b77c 七例短局无硬失败，全库来源仅 380/449。[第 64 轮](docs/reports/sv1_r64.md)已启动，认领延续。 |
| 2026-12-29 | Codex · SV1 第 64 轮中途，任务反复切换 | [同起点评分、回执及限制](docs/reports/sv1_r64.md)。候选 4efbfce5f930。冬临战身甲换回 8→0，Love 灯伞换回 31→2，春矿场拒绝换镐 19→0，采回 3 石。新增岸边寻路后暗死例，修正原地等待与火把备料。植物魔疯猪和返程争用 18 次，原坐标已验证，独立短局未复现完整循环，两组分数下降。Lua 246、Python 273、双 Gym 6/6。历史来源 381/450。五档百日原冻结 94dfa898b77c 仍在跑，认领延续，未验收。 |
| 2026-12-29 | Codex · SV1 第 64 轮中途，开箱与战斗 | [回执与分项](docs/reports/sv1_r64.md)。冻结 94dfa898b77c 春档兔子被火把点燃、95.24 日热死，Love 蜂起火，均 −999。候选 90c43f546，取硝石中断 48→0，热伤 25.208→2.542 未过，旧眼球草同一挥击被拒 37→0，仍失 16 血。果蝇王夜战累计暗 43.067 秒，分析中。Lua 246、Python 273、双 Gym 六项通过。历史来源 384/453。百日仍在跑，认领延续。 |
| 2026-12-29 | Codex · SV1 第 64 轮中途，重试仲裁 | [同一步重试与热险](docs/reports/sv1_r64.md)。冬 28972.15、植物魔 39884.31 已守百日。重复被同一需求截断且无进展的普通工作复用输入重查。补饥饿升级、同工具换地块反例，保留真正热险、追击、烟警。取腺 60 次连续撤回未再出现，取硝仍有热伤。7d4220953 Lua 246、Python 273、双 Gym 六项通过，源 384/453。Love 与 257 原冻结仍跑，保留认领。 |
| 2026-12-29 | Codex · SV1 第 64 轮（未勾选） | [成绩、季节库存、动作回执和配对](docs/reports/sv1_r64.md)。平均首命 99.06 日，冬 28972.15、257 档 53824.11、植物魔 39884.31 守住百日。春兔起火后热死 95.23 日，Love 蜂起火后活满 100 日，均 −999。农田实际用量接入收纳，春 D215 取还 14→0，施肥仍 3 次。按缺料腾格，已在冰箱轮换不日常预制吸热营火。撤回退热余量实验。a123a307c8a5 九短局未见连续两次同因中断，Lua 246、Python 273、V13/V14 各三种子通过，场景来源 385/454。[R65 五档复测](docs/reports/sv1_r65.md)已开，保持认领。 |
| 2026-12-29 | Codex · SV1 第 65 轮中途，备料腾位 | [同一需求两种做法与回执](docs/reports/sv1_r65.md)。R65 冻结 a123a307c8a5。Love 转片快照回退后采样超时，首段无效，R65b 同冻结同原档从零重计，不拼接。另四档继续。冬 D243 为餐食腾格后立刻重做护目镜，后续 d9d028c10 同起点制作 2→0、丢物 9→5，两版均完成三餐。冬 D242 收割和 Love D417 最低精神下降，保留数据。Lua 246、Python 273、双 Gym 六项通过，场景源 385/454。保持认领。 |
| 2026-12-29 | Codex · SV1 第 65 轮中途，取暖和折返 | [短局分项和动作](docs/reports/sv1_r65.md)。长局春 75.72 日死于尖喙，冬档 D298 猎犬咬围栏，257 档扩区起火，两档均锁分续测。后续 c23514cf8758 同起点 D252 湿冷返家 28→2、找野外热源 12→0，D251 两日由死亡到活完，仍有冻伤与零精神。继续排查出树冠返家、破伞及围栏。两次校验 Lua246 Python273 V13/V14 各三种子通过，场景库 389/458，未验收。 |
| 2026-12-29 | Codex · SV1 第 65 轮中途，取甲、缝纫与石果 | [三组动作及退化](docs/reports/sv1_r65.md)。取木甲中断 1→0，缝纫重复 662、590→0。夜里拒换镐 13→0，打断浆果 3→0，秋档另见蜘蛛退化。植物魔长局新增 100.02 日 36434.09。257、Love 尚在运行，下一步核对远处巨鹿与追击换装。Lua246 Python273，两次 V13/V14 三种子通过。来源 392/461，未验收。 |
| 2026-12-29 | Codex · SV1 第 65 轮中途，巨鹿和亮茄任务归属 | [短局与原始编号](docs/reports/sv1_r65.md)。守点黄杖星可用于回程，g411 引离涉冷中断 17→0，击杀巨鹿。D252/254 同起点，取餐被亮茄打断 15→0，亮茄和追击在途互抢 75→2。残余突围各一次，仍有重湿、果蝇王、变异鸟退化。三批 Lua246 Python273，全局 0，V13/V14 各三独立种子通过，来源 398/467，旧死因不符未验收。下一步冻结 ae34eeff0 五档。 |
| 2026-12-29 | Codex · SV1 第 65 轮结算，第 66 轮追击和洞口折返 | [65](docs/reports/sv1_r65.md) a123a307c 五档平均 89.08 天，冬围栏、257 树火锁分，春恐怖尖喙死亡。Love 同版重起合格样本。 [66](docs/reports/sv1_r66.md) Love 同版重起 2.385 天冻死，保留失败。另测变异鸟干扰治疗和洞内返程连续丢失避障记忆。D200 取糖后存活仍挨打。两地表起点共三次下洞均返回，未复现女王追击，种植、精神退化。Lua246 Python273，V13/V14 三种子通过。来源 399/468。继续复核长局中断，未验收。 |
| 2026-12-29 | Codex · SV1 第 66 轮反复取存和围栏 | [现场、分数与配对](docs/reports/sv1_r66.md)。冬 D254 40 次交替，取料签名变化撤销了喂鸟，便便被园艺书预留，D255 镐、257 D279 木头候选与执行口径不同。已修取料延续、整格支出和缝具保留。另有 D254 夜间蜘蛛打栏，改按实际移动方向判断，保持预判不主动拉怪。三组 Lua246 Python273，全局 0，V13/V14 三种子通过，最终来源 400/469，旧死因不符未通过。四对围栏回放均安全但无实际夜拦，保留缺口。下一步查春 D232 树精。 |
| 2026-12-29 | Codex · SV1 第 66 轮树精、夜路与火狗 | [现场与各账](docs/reports/sv1_r66.md)。春 D232 树精矛余 2 次后原地挨打，加撤退中的起手闪避和砍树顺捡松果。冬 D254 取餐与捡剑夜路 4+4 拒绝已拆分重试信号。D270 浇水与避火反复，先对齐停点，再检查整段。真实火狗重现有限，不能以 5 对短局无损认定通过。trial_report 增加交替失败与反向取存定位，Python 276 通过。继续复核发现的春 D195 装灯收灯循环。 |
| 2026-12-29 | Codex · SV1 第 66 轮同一夜间预算 | [选灯与补料的配对证据](docs/reports/sv1_r66.md)。0888cfdf8cdd 春 D195 和冬 D265 出发前补料被拒 7+4→0，实际添料 17+23→21+25，开机不减。春 D195 重湿多 1.93 秒，冬 D254 轻湿与精神退化。246 Lua、276 Python、两版 Gym 六局通过，旧库仍 401/470。继续等待 66 轮三个世界并做交接。 |
| 2026-12-29 | Codex · SV1 第 66 轮收局及同箱折返 | [各档分数、库存与配对](docs/reports/sv1_r66.md)。春 55.80 树精，Love 2.39 洞内冻死，257 活 100.01 日、第 90.15 日野火 −999，冬和植物魔满百无锁分。电线旁按站位扑烟，同一冰箱开盖后实站危险按来源退避，取腐被拒 21→3，首添 86→34 秒。两版各 246 Lua、276 Python、V13/V14 六局通过。来源 402/471，旧死亡不符。Love 短局另有火狗伤害和精神退化。[第 67 轮](docs/reports/sv1_r67.md) 独立起跑。 |
| 2026-12-29 | Codex · SV1 第 67 轮巨鹿预警 | [亮茄与守家冲突、跨任务取存](docs/reports/sv1_r67.md)。植物魔主局 D161 巨鹿预警后主动诱藤，拆四箱一神龛。ca5b0853d 先躲当下攻击再撤离，不再起新一轮，另保护同目标攻击帧。6 对短局无硬失败，混战未同时复现，D254 受击、重湿退化。Lua 246、Python 277、V13/V14 六局通过，来源 403/472，旧死因仍挡全库。主批继续观测。 |
| 2026-12-29 | Codex · SV1 第 67 轮领料后收纳 | [原始回执与四对短局](docs/reports/sv1_r67.md)。7eab88377 保护当前和暂停任务刚领的用量，保留真缺格和救命抢占。257 D259 取 3 果后 1 秒实放，冬 D237 取消后仍可还料。四对都没有完整复现原循环，冬施肥、257 重湿有退化。Lua 246、Python 277、V13/V14 各三世界过。旧死亡不符，来源 403/472，SV1 未过。 |
| 2026-12-29 | Codex · SV1 第 67 轮种子与离炉 | [两组各四对回放与退化](docs/reports/sv1_r67.md)。eae4baae4 优先留格备地，Love 无完整复现，春松果仍被腾格抢走。2b87f4ef4 检查锄地停点与余温，植物魔 D196 同起点中断 1→0，新局路线较短。炉边断灯反例 vlhtz9is 另有野火扑烟无路 −999。两版各 Lua 246、Python 277、V13/V14 各三局过，403/472，旧库仍阻断。 |
| 2026-12-29 | Codex · SV1 第 67 轮猎犬嘲讽 | [双档原始证据、6 对回放](docs/reports/sv1_r67.md)。Love D413 火狗在家死亡，四机均开，最近还剩约 420 秒。257 D284 返冰箱途中被打断 15 次。11c7355c5 同步群战和追击对嘲讽的判断。新局未再交战，未证实实战效果。257 D284 两侧均熊獾击树 −999。Lua 246、Python 277、双版 Gym 各三局通过，404/473。 |
| 2026-12-29 | Codex · SV1 第 67 轮树精与取暖 | [原始 429 次路线拒绝及 7 次取暖中断](docs/reports/sv1_r67.md)。春 D235 冻死，fb06c5db1 预检松果落点，并保护安全取暖窗口。五对都存活无硬失败，均未重现树精。D232 冰狗伤 12；前推 D234 有冻伤 40.54。Lua 246、Python 277、V13/V14 各三局过，405/474。 |
| 2026-12-29 | Codex · SV1 第 67 轮湿冷及取料 | [胡萝卜种子、眼球伞与回温十对回放](docs/reports/sv1_r67.md)。7ed89a00c 冬档四起点取伞撤销 53→0，5b31a99f3 采木不再靠重复派单续期。猎犬哨点新增 8 伤、最长暗 3.07 秒。两步 Lua 246、Python 277、双 Gym 通过，场景来源 406/475。未验收。 |
| 2026-12-29 | Codex · SV1 第 67 轮备针线包 | [冬档三对同起点](docs/reports/sv1_r67.md)。159d91239 统一备包边界，D274 同因取草中断 3→0，扑烟仍可抢占。两组夜间理智退化。Lua 246、Python 277、双 Gym 通过，全库未过。 |
| 2026-12-29 | Codex · SV1 第 67 轮预警采食 | [植物魔三对实测及原始回执](docs/reports/sv1_r67.md)。c5e9cc99a 满包先腾位，D229 回放实测采香蕉吃饱 12.5，最低饥饿仍退化，D231 晚起点两版均饿死。Lua 246、Python 277、双 Gym 通过，来源 408/477。 |
| 2026-12-29 | Codex · SV1 第 67 轮满包取退 | [春、257 三对照](docs/reports/sv1_r67.md)。05525dfcb 让满包普通整理保留上一步实收料，真缺格可放行。春 D204 立即退存消失但延后退存两次，转查种植选址。Lua 246、Python 277、双 Gym 通过，来源 408/477。 |
| 2026-12-29 | Codex · SV1 第 67 轮火把取料 | [257 档 D308–310 三对回放](docs/reports/sv1_r67.md)。9840ca9c0 巨兽警报已出营不再回仓备火把。D308 由死转活，D309 少一次巨鹿击杀。Lua 246、Python 277、双 Gym 通过，全库未过。 |
| 2026-12-29 | Codex · SV1 第 67 轮种树选址 | [春档 D202–204 三对](docs/reports/sv1_r67.md)。a95aa162a 复核取料前树位，D204 一取一种但新增角色火伤 9。D202 仍有厨房为配料腾位的退存。Lua 246、Python 277、双 Gym 通过，来源 408/477。 |
| 2026-12-29 | Codex · SV1 第 67 轮警报取餐 | [植物魔三对回放](docs/reports/sv1_r67.md)。c4327ecef 取暖等候中可在家内取食，规则 4161→4170。D230 尝试取巨鹿眼球未成交，D231 仍死。后续收窄备战口粮。Lua 246、Python 277、双 Gym 通过，全库未过。 |
| 2026-12-29 | Codex · SV1 第 67 轮夜间存箱 | [Love 及 257 四对](docs/reports/sv1_r67.md)。fa758910f 选箱及开箱复核整段照明，D450 拒绝 5→0，257 读高级园艺书损失理智 33。Lua 246、Python 277、双 Gym 通过，全库未过。 |
| 2026-12-29 | Codex · SV1 第 67 轮预警口粮 | [两对反例](docs/reports/sv1_r67.md)。bd1aa3385 等待出营的库存口粮复用随身食物安全条件，D230 无再取眼球，D229 新增狗伤 12。4170，Lua 246、Python 277、双 Gym 通过，场景来源 408/477。 |
| 2026-12-29 | Codex · SV1 第 67 轮结束与第 68 轮启动 | [五档成绩及季节库存](docs/reports/sv1_r67.md)。Love 100、植物魔 71.30 均 −999，春 58.38、冬 59.57、257 52.70 均冻死。无暗伤，冬十日食物比未知，春冬重湿退化。0/5 守家百日。[第 68 轮](docs/reports/sv1_r68.md) 统一 bd1aa3385，4170，隔离 12 倍，五档留双片。 |
| 2026-12-29 | Codex · SV1 第 68 轮避雷 | [雷击与三组对照](docs/reports/sv1_r68.md)。春 D178 直接雷击三箱。7aace42e2 检查备料实际落点，取物直到开箱读取紧迫度，抵达避雷范围不再误报失败。D177 起撤离 3 败→1 成，D178 起 2 成，均无暗伤，未复现同一次落雷。旧库 409/478 可核，全库仍阻塞。 |
| 2026-12-29 | Codex · SV1 第 68 轮牧场 | [三对照](docs/reports/sv1_r68.md)。b8b7deb92 在牧场行走前共用照明检查，保留行程，D181 出程打断与失败各 1→0。D185/188 少做饭，三组净分下降，原始连拒未在短测完整复现，待长局。 |
| 2026-12-29 | Codex · SV1 第 68 轮行粮 | [冬档三个起点](docs/reports/sv1_r68.md)。3e6d68a8c 灯具可用再取粮。D240 起照明行程西瓜取还 2→0，D242 进食取用 2→2，D241 起跨日撤火损血 1.51。 |
| 2026-12-29 | Codex · SV1 第 68 轮扩展区和闪避 | [六组对照](docs/reports/sv1_r68.md)。b59c83581 恢复外围动物活动，fe843bff0 预查闪避线路。D272 起闪避寻路拒绝 160→0，D273 起 624→0 但未再尝试，火狗在家死亡点火，−999，已保留 oddoup4z g375。 |
| 2026-12-29 | Codex · SV1 第 68 轮补料 | [Love 三起点](docs/reports/sv1_r68.md)。0a2e50466 正常运行的灭火器按取送路线避开野火时段无覆盖动物。D410 取腐 13→2，日均收获分下降 12.44，三组无家火，另有三次浇水未确认。 |
| 2026-12-29 | Codex · SV1 第 68 轮返家 | [吼叫和返程交接](docs/reports/sv1_r68.md)。539277635 复用近期追击和已到家判断。D273 起 BULB_HOME 19→0，两次营外反击，仍有一次吼叫结束后拒绝。D261 起点藤蔓伤增加 33。 |
| 2026-12-29 | Codex · SV1 第 68 轮觅食 | [三起点两次改动](docs/reports/sv1_r68.md)。盲搜不抢占，急餐先吃再带。春 D239 起盲搜打断 9→0，仍走 122 步。D240 起 0.89→两日存活，但理智归零，D239、D243 起仍 D244 饿死。 |
| 2026-12-29 | Codex · SV1 第 68 轮出发 | [夜间出发、制石、取水](docs/reports/sv1_r68.md)。7e5b558e8 结算火把使用中的燃料，返灯 3→1，仍有轻伤。fc319046e 统一制石和整理范围，仍造过吸热火。00310b6fe 取水同岸拒绝分组 13→0、2→3、13→0，地面树枝野火两版均 −999。植物魔长局 100.01 天 35549.79，无家损。全批未通过。 |
| 2026-12-29 | Codex · SV1 第 68 轮工具 | [同物抵消](docs/reports/sv1_r68.md)。257 镰刀 33+24 次、冬镐 10 次。86c5403a3 实际拿到才保留选中工具。两条真实入口旧失败新通过，短局两侧均无同物循环，257 夜间打亮茄暗时增加，继续查。冬长局 100.01 天 28817.23，无家损。 |
| 2026-12-29 | Codex · SV1 第 68 轮诱敌 | [照明覆盖接敌路](docs/reports/sv1_r68.md)。0eaa703dc 257 D270 起双日反复诱敌躲黑 31→0，暗时 13.467→0.033。另两起点伤害反增。长局 D333 饿着逃离恐怖尖喙时死亡，实活约 76.4 天，已另存 g435 双片证据。 |
| 2026-12-29 | Codex · SV1 第 68 轮收尾暂停 | [成绩、季节库存、进食和攻击交接](docs/reports/sv1_r68.md)。bd1aa3385 冬和植物魔守家百日，春 67.32、257 档 76.39、Love 90.53 日仍活着时按用户要求停止，后三档均已起火锁分。381e1230c 春档烤后首餐吃生食 3/7→0/7，未跑五档。过热与亮茄撤退互抢、火灾、断粮仍待验证。保留原始记录，SV1 暂停未勾选。 |
