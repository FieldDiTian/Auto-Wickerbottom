# 自主维克巴顿 0.4.1 生存线冻结交接

**2026-12-25，主检出 main，供独立复盘。SV0 已交付，SV1 未通过，SV2、SV3 未开始，正式百日验收从未启动。** 用户已暂停目标，原认领已解除，试验进程已退出，第 35 轮队列已取消。本文件只整理冻结前的工作和证据。复核期间请保留工作区和原始记录，不恢复开发或启动试验。

**Review status.** Development is paused at SV1. Round 31 passed a ten-day lighting check across five established saves. Round 33 is the last batch with full replay verdicts. Round 34 stopped partway through. The workspace contains round 35, which has local checks only. No 100-day acceptance run has started.

## 一页结论

- **没解决的核心问题是重复性。** 好的一局能守住火堆并击杀巨鹿，不能保证下一局也带齐装备、按时点火、把战斗留在家外并安全收尾。五档接管和晚接手回放暴露的是不同起点的问题。
- **最好的一轮也没过 SV1。** R31 五档都活满新增十天、零暗伤，春档最长连续无光 4.47 秒。同期固定库只过 63/135。植物档击杀了巨鹿，却记录到巨鹿直接造成 1 处损失、激光造成 53 处损失。冬档末储仅 2.375 天，春、冬两档的净供给均未达标。
- **最后一轮完整结果是 R33。** 五档仅 2/5 活满十日，固定库 62/136，守家 0/6。五档暗伤为零，同版固定回放仍有暗伤。当前工作区比 R33 多两次行为改动，不能拿 R33 或 R31 的结果当作当前代码的验收结果。
- **最大的方法失误是没有尽早把失败按进入战斗前的条件分开。** 我重复用同一个残血、无甲、巨鹿已到家的起点判断备战改动，又在多处各自加了距离、时限和状态判断。多次修改改善了局部动作，却没有证据证明整个守家过程更可靠。我也花了太多时间向用户确认普通玩法细节、反复等全库结果，太晚才并排检查相同来源、实际装备、失血和设施损失。

建议先读 [R31 五档原记录](sv_existing_home.md#sv1-第三十一轮五档)、[R33 五档与死亡分类](sv_existing_home.md#sv1-第三十三轮五档)、[同装备读档对照](sv_existing_home.md#读档对照)。本文末尾的逐轮索引可直接定位本机原始记录。

## 1. 这约 18 小时做了什么

按最后一段连续编号的驻守与作业照明系列整理。R1 的五档批次启动于 12 月 24 日 21:21，用户于 12 月 25 日 15:52 冻结，均为本机太平洋时间。约 18.5 小时是时钟跨度，含等待和暂停。R4 至 R5 两次五档启动相隔约 5 小时 41 分，期间有按旧三轮规则暂停的记录，不能把全部间隔算作开发或实测工时。更早的报告也从“第一轮”开始编号，查证时以批次名为准。

| 时段 | 具体工作 | 得到了什么证据 |
| --- | --- | --- |
| 前置工作，未计入上述时段 | SV0 账本、日报、死亡回放和规则清单。由从零开局转为接管老档，停用简陋的 summer。处理食物、农田、冷藏、春档丢仓、灯具补给、跨片以及来袭三选一 | [老档记录](sv_existing_home.md) 第 1–1024 行。曾有一趟采 39、洞内用 4、带回 35，因返程照明预算放弃末株。少一颗不能单独证明行程失败，也不证明供给够 7–10 天 |
| R1–4，24 日晚 | 把武器占手、换装、归置、回程、整夜燃值和接敌位置纳入照明判断。战斗、生活、测试分别复核，主会话写代码 | R4 五档无光降至 0.016 秒/日，同期固定 27 键升至 2.568 秒/日、暗伤 11.616 HP/日。两个样本给出相反信号。[旧停手点](sv_existing_home.md#sv1-驻守与作业照明三轮停止点) |
| R5–10，25 日凌晨 | 预制营火与实际点亮分开，预警行程、持灯战斗、洞内返程、黄昏盘点、备战取物。按用户指令取消三轮停手，更新连续无光规则 | 旧版存在把预制当作有光、漏掉接手当日黄昏、跨日采样错位等问题。R7 原判 32/84，后来重算 42/84，保留原始判定。[判据变更](sv_existing_home.md#sv1-单次连续无光要求) |
| R11–18，清晨 | 避开接触危险，核对采收与冷藏回执、地表和洞穴地图恢复、跨片中断、驻点与家界、照明燃料预留 | R12 的 Love LXX 在两个分片都找不到角色。R14 调整地图和交接，后续仍有跨片导致食物十日证据不完整的情况 |
| R19–25，上午 | 寻光落脚点、失效热源、预警取装、出刀后向火位撤步、备用光源、护甲取用和换装 | 一些回放能够在火位附近接战，但同一批次仍有失温、护甲损耗和家损。R25 回放有服务器失败 |
| R26–30，中午 | 施杖时手部占用、失效炉具、避雨照明、火坑接触危险和绕行 | R30 固定 27 键无光 0.019 秒/日，五档暗伤仍有 1.04542 HP/日。短样本改善没有稳定迁移到五档 |
| R31–35，下午 | 探路失败换点，洞震落石短撤，预警持灯取物时限，矮星施法位置，主动退距方向。另做隔离对照和快照加载并发检查 | R31–33 的结果见下。R34 被暂停，R35 仅自检。临时试验中还试过备甲、暗影夹击、池塘避让等，未全部并入 |

四角色是[开发分工](../design/SV_TEAM.md)。游戏内仍是一套 Lua 决策程序。战斗角色核对原版攻击帧与退路，生活角色核对照明、体温和库存，测试角色核对双片来源与判据。最后阶段才系统执行了这种交叉复核。

## 2. 先看失败分布，再判断机制

### 五份已有基地接管

下表从 R1–33 的各批 `stability.json` 取每档首次记录的死亡原因，另对照 `status.json` 错误。165 次接管有 68 次记录死亡，96 次没有死亡记录且没有运行错误，1 次跨片失联。**未记录死亡不等于六账合格。** 各轮代码、天气、遇敌和初期判据有差异，不能据此估计存活概率。

| 老档 | 有死亡记录 | 首次死因分布 | 无死亡记录且无运行错误 |
| --- | ---: | --- | ---: |
| love-lxx | 24 | 巨鹿 16，冷 3，黑暗 2，落石 2，凝胶怪 1。另有 R12 失联 | 8 |
| love-lxx-day257 | 8 | 月蛙 3，饥饿 3，爬行恐惧 2 | 25 |
| plant-demon | 4 | 巨鹿 2，酸雨 1，冷 1 | 29 |
| spring | 15 | 原因字段 NIL 8，眼球草 6，火 1。NIL 保留未知 | 18 |
| winter | 17 | 冷 12，巨鹿 4，恐怖尖喙 1 | 16 |

巨鹿和低温合计 38/68，是首先值得核对的两类终点。它们常出现在同一条因果链上。例如 R33 的 Love LXX 最终死因为低温，撤离前已经损失 105 点战斗生命。仅按最后一击归因会低估前面的战斗问题。春档和 257 的失败模式不同，不能都归到巨鹿。

### 固定回放

R1–33 的 `verdict.json` 合计 3,461 个判定条目，含同源重复、不同轮次和运行异常。R33 有 136 个键，仅 103 组不同的地表与洞穴快照摘要。**固定守家六键在 33 轮中合计 0/198**。六个键始终使用冬档第 290 代同一个起点，双片摘要前缀为 `43585f68 / 865230f3`，R33 整库有 15 个键共享这个起点。

- 六键分别是 `home_winter_lure`（低温）、`home_winter_fence`（黑暗）、`home_winter_handoff`、`home_winter_defense_kit`、`home_winter_defense_post`、`home_winter_defense_anchor`（后四个查战损）。每键还要求角色存活、设施无损，按次序记录被锁定、到位和击杀。详见 [判定代码](../../playtest/death_scenarios.py#L116)。
- 198 份地表日志中，首条原版死亡事件为巨鹿 190 次、冷 6 次、NIL 1 次。唯一没找到地表死亡事件的是 [R13 fence](../../training/runs/sv0-replay-lt39_mzb/home_winter_fence/samples.jsonl)，末样到 D243，设施损失 2，只有被锁定时间，缺到位和击杀证据。
- 这组开局 D242，约 29.95 HP，冬帽、护符、无甲，约 12 秒后巨鹿攻击围栏。适合检查危急接手，不足以衡量预警前的准备。较早四个已自然取得暗夜剑和木甲的起点，连续与重载共八次均家外击杀且无设施损失，但都出现过无光。重载后装备仍在，矿工帽存档燃料本来就是零。该对照有选样条件，不能外推到残血开局。
- 判据有两层。生命账要求非战斗失血为零，部分 `avoid=combat` 的死亡回放另要求战斗失血也为零。因此打赢且掉 7.5 HP 仍可能判失败。不过 190 次明确死于巨鹿，调整统计口径无法解释这一现象。本次未改判据。

## 3. 最后五轮的证据

| 轮次 | 五档十日照明 | 五档计入无光秒/日 | 固定 27 键无光秒/日 | 固定 27 键暗伤 HP/日 | 全库 |
| --- | ---: | ---: | ---: | ---: | ---: |
| R31 | 5/5 | 0.11583 | 0.213 | 0 | 63/135 |
| R32 | 4/5 | 0.04263 | 0.626 | 0 | 69/135 |
| R33 | 2/5 | 0.09770 | 0.644 | 3.557 | 62/136 |
| R34 | 停止，未结算 | — | — | — | 失败并中止 |
| R35 | 排队取消 | — | — | — | 未跑 |

三轮五档样本的暗伤均为零。早死会截短观察时间。固定 27 键是另一个有重叠来源的小组，只有 15 组来源。R31、R32、R33 各有 12、12、11 次提前终止。全库对比中，R31 → R32 相同的 135 个键有 11 个由失败变通过，5 个由通过变失败。R32 → R33 相同的 135 个键有 6 个转好、14 个转差，新增 `home_winter_post_armor` 一个键。总数上升时也有回退。没有独立重复到足以将起伏归因于某一项修改。

**家务和储备也没有验收通过。** R31 同一批五档共观察 24,035 秒，50 次黄昏均够两夜，未见制作或装备火把。春档累计无光 5.767 秒，最长 134 帧，按连续时间合格。下表是地表动作回执次数，反复取放同一件物资也会计数，不代表净产出。十日食物缺证处保留空缺。

| R31 老档 | 采摘 / 播种 / 归仓 | 十日净供给比 | 末储天数 | 其他观察 |
| --- | ---: | ---: | ---: | --- |
| love-lxx | 201 / 50 / 45 | 缺跨片证据 | — | 1943 秒击杀，补灯两趟采 0 和 1 |
| love-lxx-day257 | 77 / 4 / 36 | 缺跨片证据 | — | 一趟零采 |
| plant-demon | 242 / 89 / 114 | 1.749 | 12.667 | 647.2 秒开始损失晒肉架，942 秒击杀 |
| spring | 316 / 10 / 112 | 0.880 | 15.833 | 另有 6 次 removed，原因未证实 |
| winter | 32 / 0 / 29 | −0.255 | 2.375 | 4422 秒击杀，未见家损 |

净供给比包含安全存粮净变化，负数表示库存下降量超过实际摄入。R32 Love LXX 两趟各采 16、带回 13、冷藏 11，植物档四趟空返。R33 只有 257 档有完整十日食物结果，净供给 0.973、末储 14.564 天。没有证明持续采 40 或 80、冷藏和补灯能覆盖 7–10 天。理智、体温、生命和家的账也无五档联合通过记录。

### 供复核的失败现场

以下时间取各自日志的 `sim`，不跨存档或分片拼接。先对照 `samples.jsonl` 的体温、装备、燃料与设施事件，再查同一时间的 `Master.trace.jsonl` 和 `Master.log`。

| 位置 | 观测事实 | 需要区分的问题 |
| --- | --- | --- |
| [R32 冬档](../../training/runs/20261225-144251-wgo0fd8n/winter/) | 4294 秒穿木甲，六次各损 15 HP，4388 秒身体栏空，未见备用甲。35 击距建火点均 ≤8，仍在亮处死于巨鹿 | 接近建火坐标不能证明火仍燃烧、护甲还够或闪避成功。该轮未触发洞震短撤 |
| [R33 Love LXX](../../training/runs/20261225-151430-i9tzbwvs/love-lxx/) | 1658 秒预警，1722 秒见巨鹿，1723 秒建火，1738 秒被锁定。24 击中 23 击距建火点 ≤8，未放出矮星，战损 105 后撤离，D382 冻死 | 取暖与攻击窗口如何争用同一段时间。对照 `home_lit_post_cold_retreat`，第 614 代 |
| [R33 冬档](../../training/runs/20261225-151430-i9tzbwvs/winter/) | 4217 秒预警，4294 秒拉仇恨，4334 秒建火中断，未落地。巨鹿 45、影怪 8、冷伤 42.17，D242 死于巨鹿 | 已预制、手里有材料、实际点火是三种状态。对照 `home_winter_uncast_fire`，第 289 代 |
| [R33 春档](../../training/runs/20261225-151430-i9tzbwvs/spring/) | 4744–4752 秒原地从 125 降至 5，提示两次没有安全撤退通道，D187 死于眼球草 | 撤离路线和近身自卫。对照 `home_spring_occupied_hearth`，第 202 代 |
| [R33 春季寻光回放](../../training/runs/sv0-replay-rup7xvtq/home_spring_reach_light/) | 455 秒在固定光下避雨，457 秒避让池塘动物，458.2 秒完成撤步，462 秒已暗，472 秒生命 24.95。身上有提灯但可用照明为零，仓里有 230 枝、114 草 | 可见库存与夜间能拿到的材料不同。尚未证明该处光照为何消失 |
| [R33 植物档成功对照](../../training/runs/20261225-151430-i9tzbwvs/plant-demon/) | 591 秒预警，631 秒已建火，642 秒见巨鹿，667 秒体温 48℃、暖石 42℃，859 秒击杀，未见家损 | 对照前两份巨鹿死亡档，优先核对首次接敌之前的差异。地图与装备不同，不能单独证明因果 |

### 暂停时尚未完成的部分

- **R34** 的 [五档状态](../../training/runs/20261225-154627-eljhd79e/status.json) 为 `stopped`。虽列出五个 completed，其他四档被停止，春档已在 D182 死于低温。[回放状态](../../training/runs/sv0-replay-8ld7n81e/status.json) 为 `failed`，139 个键中 27 个列为 completed，`shadow` 停止推进，未生成全库 verdict。不能把 completed 解释为通过。
- **日志完整性风险**。R33 有 74 份地表回放日志出现 RECORDER 错误，73 份首错为 json.lua 第 151 行 gsub 收到 table，1 份为第 520 行栈溢出。R34 [shadow 地表日志](../../training/runs/sv0-replay-8ld7n81e/shadow/Master.log) 约第 4869 行同样栈溢出，随后约 64 秒墙钟只推进约 2.6 秒模拟时间。二者时间相邻，尚未证实直接因果，缺失回执不能当作动作没发生。未修复。
- **R35** 主检出已改动，Lua 语法检查及 205 项 Lua、265 项 Python 自检通过，139 份快照来源核对通过。V14、V13、五档和全库均未跑。R34 的 V14 与 V13 各用 87111、87122、87133 三个种子各 3,600 帧，运行器均完成。两个版本的 87111 各有一次 `WATER_TO_BANK` 原版动作失败。Gym 的完成状态不证明老档或百日通过。
- **时间花在哪里**。测试器目标 16 倍、五档并行上限 5、回放上限 9，每份同时运行地表和洞穴。R33 五档实际约 8.5–15.5 倍。加载原本逐对串行，且多个批次共享 11000–11018 端口。R31 至 R34 相邻五档启动间隔约 32 分钟。后来只在快照工具加入可选的双组并发加载，默认仍一组。小批用过，R35 取消，未实测全库提速。

## 4. 代码在哪里，哪些只在临时副本

工作区根目录为 `/Users/ditian/Documents/ChatGPT/饥荒模组`。分支 `main`，HEAD 为 `f2b786b520a839d46e0e77f0835ad02850bf0187`。写本文前 Git 显示 160 项工作区变动，其中有其他工作线的既有修改，不应全部归到本次开发。未提交、推送、上传或修改 Steam 本体。冻结副本里的 `mod/` 只覆盖模组，不包含当时整个仓库的 Python、测试和文档。

| 模组 | SHA-256，按 [train.py 的文件树口径](../../playtest/train.py#L49) |
| --- | --- |
| R31 | `24ba2c58a27f102ed8558fea6c2a798feb41ea6a0ee30f66e6496647c6cbdeee` |
| R32 | `33d348f3ee65cd087ec998a410ae2ee13e3919e55405340137a67fa6ae4507ab` |
| R33 | `e03332e301f15ac16fda895367336f9769b5e966cadb13f1e42f635b885b4a26` |
| R34 | `367da4a3fc1063da1ae7d48a451a052a68026fc048ace1bac76ee95e2d89bd70` |
| R35 当前目录，本文整理时重新只读核算 | `6c5290d1dc75905ee8b5fb3a9ab09ae05cf8f5a8aeef4f541eaefb87a1044852` |

R1 与主检出各有 343 个模组文件，逐文件对比有 31 个不同。R34 到 R35 只有模组内的 `scripts/wicker_combat_duel.lua` 不同，另更新 [combat_duel 单测](../../playtest/unit/combat_duel.lua) 和 [场景说明](../../playtest/training/light_scenarios.json)。R35 将主动退距改成优先向火位一侧移动并保持武器可达，紧急闪避仍走原路径。SV0 固定范围初值 2,892，R35 为 2,848。扩大统计范围后的记录为 5,262，另列任务 52、物品使用 24、陆地寻路 82、brain 30。不同范围不能直接相减，也不能凭固定数下降证明行为更简单。[统计口径](sv0_rules.md)

| 想核对的问题 | 从当前文件的这些入口读起 |
| --- | --- |
| 来袭如何接管任务 | [worker_dispatch 的 raid](../../autonomous_wickerbottom/scripts/wicker_worker_dispatch.lua#L51) 分派准备、照明、Draw、Engage 与撤离。[raid](../../autonomous_wickerbottom/scripts/wicker_raid.lua#L162) 观察事件，[raid_response](../../autonomous_wickerbottom/scripts/wicker_raid_response.lua#L501) 的 Site、Holding、Draw、Engage 分别处理火位、驻守、引离和接战 |
| 有火为什么仍然被击中或冻死 | [survival](../../autonomous_wickerbottom/scripts/wicker_survival.lua#L525) 的 FireApproach、StageFire、RaidPost，[combat_duel](../../autonomous_wickerbottom/scripts/wicker_combat_duel.lua#L260) 的 fireExit、DodgePoint、Assess、Guard。第 873 行附近是主检出预判，第 1000 行是 R35 主动退距 |
| 有时为何站着等 | [brain 的 ReflexTick](../../autonomous_wickerbottom/scripts/wicker_brain.lua#L52)、[task_state 的 Signal](../../autonomous_wickerbottom/scripts/wicker_task_state.lua#L538)、[retreat 的 Work](../../autonomous_wickerbottom/scripts/wicker_retreat.lua#L758) 和 [actuator](../../autonomous_wickerbottom/scripts/robot/actuator.lua#L768)。核对本次动作是否真的被唤醒、能否找到路径 |
| 补灯和跨片 | [bulb_expedition](../../autonomous_wickerbottom/scripts/wicker_bulb_expedition.lua#L219) 的 ProtectCharge、Observe、Work，[dark](../../autonomous_wickerbottom/scripts/wicker_dark.lua#L455) 的 RefugeAt，[light_budget](../../autonomous_wickerbottom/scripts/wicker_light_budget.lua#L23)、[shard_travel](../../autonomous_wickerbottom/scripts/components/wicker_shard_travel.lua) 和 [atlas](../../autonomous_wickerbottom/scripts/robot/atlas.lua) |
| 采收、库存与危险路线 | [farm](../../autonomous_wickerbottom/scripts/wicker_farm.lua)、[housework](../../autonomous_wickerbottom/scripts/wicker_housework.lua)、[inventory](../../autonomous_wickerbottom/scripts/wicker_inventory.lua)、[route_hazards](../../autonomous_wickerbottom/scripts/wicker_route_hazards.lua)、[land_navigation](../../autonomous_wickerbottom/scripts/wicker_land_navigation.lua) |
| 证据和工具 | [记录器](../../autonomous_wickerbottom/scripts/wicker_recorder.lua#L27)、[观察器](../../playtest/training/observe.lua)、[死亡库](../../playtest/training/deaths.json)、[光照审计](../../playtest/light_trial.py#L103)、[首十日食物](../../playtest/home_trial.py#L113)、[并发加载](../../playtest/train.py#L472)、[回放判定](../../playtest/death_scenarios.py#L116)。死亡库共 145 条，暂停前快照检查 139 条，另有 87 条照明及关联场景说明，三者口径不同 |

### 隔离候选，勿与主检出混用

下表的链接指向各自运行目录，里面的 `mod/` 可与 [R33 基准](../../training/runs/20261225-151430-i9tzbwvs/mod/) 比对。组合版含多项改动，不能单独归因。其他临时编号 36–48 是候选顺序，主检出只到 R35。部分候选的单测和场景说明也只在临时目录，不能从主检出通过的 205 项倒推出候选已验证。

| 试验 | 已有结果 | 复盘时的限制 |
| --- | --- | --- |
| [R33 对照](../../training/runs/sv1-standalone-9zij5ni4/) 与 [组合候选](../../training/runs/sv1-standalone-_jhcgfx3/) | 三个早起点 3/3 → 1/3，春档连续无光 206 帧、暗伤 63.08，六个晚起点仍全败 | 跟连续接管不同，早起点有一例没触发交战。未整体采用 |
| [径向退步](../../training/runs/sv1-standalone-fdbg6sd2/)、[加靠近速度](../../training/runs/sv1-standalone-mbwbnngn/)、[加可走路线](../../training/runs/sv1-standalone-2u48x8eq/) | 同组三早三晚分别过 2、3、2 例，采样可见战损 24.18、12.29、10.01 HP/日。第三版的低温帧从 453 增至 1,702 | 早死可能漏掉末击。第二版两次各 59 刀、战损零，第三版击杀后有一例损失 7.5 HP 未过。均未证实能救晚接手 |
| [仅改唤醒信号](../../training/runs/sv1-standalone-xhf7gtbk/) | 0/6，两例各损失 4 处设施 | 阻路等待信号确实与战斗唤醒不同，单改信号未解决问题 |
| [眼球草受困反击](../../training/runs/sv1-standalone-jvs2waqh/) | 同源两版均活到回放结束，未触发候选出刀。838.4 秒五株浆果烧毁 | 事前两台灭火器约四成油，837 秒仍关。未确认起火原因，不能归咎于点营火 |
| [池塘避让](../../training/runs/sv1-standalone-woi32zsh/) | 2/3，春季寻光、池塘撤离通过，雨夜失败，最长无光 470 帧，暗伤 125 | 最后一个临时对照，未并入。尚无稳定改善证据 |

主机临时目录 `/tmp/svwatch.OAPvYuJ2/` 在整理时仍在，含 `homeN`、`bankpathN` 路径指针、`lua35`、`python35`、`sources35` 和 `pass35a` 至 `pass48a` 等临时副本。临时文件可能被系统清理，优先用本文链接进入 `training/runs/`。后者是本机证据，不能假定另一个干净检出也有这些文件。

## 5. 给独立分析者的核对顺序

1. **先固定比较对象。** R31 用来看成功过的部分，R33 用来看完整失败分布，R34 用来看中止和日志异常，R35 用来读现状。查每批 `code.json`、`status.json`。回放再查 `cases.json` 里的分片摘要及 `verdict.json`。同图不同代、同代不同摘要、相同摘要不同检查项都要分开。
2. **找到第一次能改变结局的决策。** 对照 R33 的植物档、Love LXX 和冬档，按预警、离家、真实光热源、实际装备和耐久、拉仇恨、首次设施损失、首次受击、撤步、补给、击杀或死亡的顺序对齐。把晚接手第 290 代单独看。到位一个采样点、靠近早已熄灭的火位、下达攻击动作都不能证明持续守火或有效扣血。
3. **区分实测和推断。** 已看到多个模块分别决定何时能撤、能等、能施法和能进攻。一个待检验的解释是它们对同一段时间的用途判断不一致，例如某一层允许回火，另一层随后派出远离火位的撤退。现有材料不足以证明这是所有失败的共同根因。也没有证据证明单靠加大闪避距离、再多备一件甲或增加决策频率能解决全局问题。
4. **单独核对观测可靠性。** 以原版死亡、伤害事件和实际物品变化校验动作记录。留意 `RECORDER error`、缺失帧、跨片中断、设施移除但来源不明、早死导致观测窗口缩短。家务动作多并不保证仓库净增。R1 春档 78 次入库中 44 次存金，植物档有 22 次存狗牙，曾观察到短期取回又归还。
5. **对照现行要求，不沿用历史停手点。** [计划单生存线](../../DEVELOPMENT_PLAN.md#convergence) 和 [团队说明](../design/SV_TEAM.md) 是当前依据。五档来自现成基地，停用 summer。每个新增日 480 秒，首死终止，百日要同版每档连续新增 48,000 秒。SV1 对应账先过十日，SV2 至少 36 日并过首冬，SV3 再做全年和百日。本次用户明确冻结优先，未授权恢复。

### 判据与测试条件速查

- 允许自主下洞补灯，主线、主动外出打 Boss、航海仍冻结。优先利用可达的固定光源和可补燃料灯具，火把最后用。连续无光 ≤5 秒，30 FPS 下 150 帧通过，151 帧失败，见光重计，跨片本身不清零。黑暗伤害为零，黄昏燃料够两夜。只有真实跨片、已装备持续发光的灯具、无暗伤且原版登记在 3 秒内完成才按规定核准延迟。
- 不挨饿。前十日净供给比为（实际摄入＋安全存粮净增量）÷实际消耗，须 ≥1.3。第十天起每日末至少存三天。理智看五日滑动净变化、单次疯狂不足 20 秒后恢复及击杀接战的暗影怪。低于零度或过热时间为零，非战斗失血为零。季节 Boss、野火和火狗造成的关键设施损失为零。
- 隔离开发副本默认主动应战和制作授权，仍消耗实际材料。正式陪伴模式保留玩家的独立应战、跟随、继续家务选择。春档仅在原始接手时用原版冰箱承接未加载仓库中原有的肉类和肉料理，保留保鲜，算期初库存。其他物资不补。机器人不自行造灭火器。入夏前和火狗来袭前开启、加燃料，以及 plant-demon 夏季给已有冰眼结晶器装眼球，均未获本轮验收证据。
- 五档和回放在隔离的原版双分片环境跑。Gym 仅作自检。固定库包含早期历史快照，不能把它们当成五份正式接管档。工作记录里的旧六档、从零起步、累计零秒或三轮停手规则不作为当前验收要求。

## 附录　逐轮定位表

五档列顺序固定为 **Love LXX、257、植物、春、冬**。符号来自当批 `stability.json` 和 `status.json`。· 表示无死亡记录且未报运行错误，错为跨片失联，停为用户中止。鹿为巨鹿，冷为低温，暗为黑暗，眼为眼球草，饿为饥饿，蛙为月蛙，爬为爬行恐惧，喙为恐怖尖喙，石为洞震落石，胶为凝胶怪，酸为酸雨，火为火焰，? 表示原日志记 NIL。

点击五档编号打开状态，点击回放结果打开当时的判定。R13 回放的 `home_survey_return_dark` 停止推进，R25 的 `home_field_raid_cold` 服务器失败，两轮原判定保留。模块列是相邻冻结副本的文件内容差异，省去 `wicker_` 和 `.lua`，不含测试与文档。日期为 2026 年 12 月本机时间。

| R | 启动 | 五档 | 模组摘要 | 五档首死 | 回放 | 回放尾号 | 相对上轮变化的模块 |
| ---: | --- | --- | --- | --- | ---: | --- | --- |
| 1 | 24日 21:21 | [n53jmg4g](../../training/runs/20261224-212153-n53jmg4g/status.json) | `9da4883625` | 鹿 · · 眼 冷 | [31/70](../../training/runs/sv0-replay-n4hxko9x/verdict.json) | `n4hxko9x` | 本表起点 |
| 2 | 24日 21:31 | [p187isrg](../../training/runs/20261224-213101-p187isrg/status.json) | `ff6b9b7200` | 鹿 蛙 · · 冷 | [28/73](../../training/runs/sv0-replay-vomyc4cw/verdict.json) | `vomyc4cw` | dark、native_actions、raid_response、survival |
| 3 | 24日 21:42 | [mu5cnqa0](../../training/runs/20261224-214249-mu5cnqa0/status.json) | `7857dd56f0` | 鹿 · · ? · | [31/76](../../training/runs/sv0-replay-9z8s762l/verdict.json) | `9z8s762l` | actuator、dark、native_actions |
| 4 | 24日 21:56 | [v4whoec2](../../training/runs/20261224-215656-v4whoec2/status.json) | `e20c76f9a5` | 鹿 · · · · | [23/78](../../training/runs/sv0-replay-ythcovj9/verdict.json) | `ythcovj9` | actuator、climate、dark、fire_fuel、inventory、raid_response、survival |
| 5 | 25日 03:37 | [sgh8xycf](../../training/runs/20261225-033748-sgh8xycf/status.json) | `0a36cd4668` | 暗 · · 火 冷 | [28/78](../../training/runs/sv0-replay-ao0ge8rg/verdict.json) | `ao0ge8rg` | bulb_expedition、dark、fire_fuel、retreat、survival |
| 6 | 25日 03:54 | [iqnqg4zf](../../training/runs/20261225-035447-iqnqg4zf/status.json) | `aa970adb52` | 鹿 爬 · · 冷 | [30/81](../../training/runs/sv0-replay-ltepyihd/verdict.json) | `ltepyihd` | bulb_expedition |
| 7 | 25日 04:13 | [xyd79jub](../../training/runs/20261225-041348-xyd79jub/status.json) | `1a1bcf5693` | · · 酸 · · | [32/84](../../training/runs/sv0-replay-4_ijkv_d/verdict.json) | `4_ijkv_d` | actuator、combat_duel、combat_group、combat_movement、dark、light_control、raid_response、survival |
| 8 | 25日 04:35 | [i0hh5xng](../../training/runs/20261225-043532-i0hh5xng/status.json) | `45ae1d9e9e` | 鹿 · · · · | [36/85](../../training/runs/sv0-replay-b256lpad/verdict.json) | `b256lpad` | climate、dark、fire_fuel、raid_response、retreat、survival |
| 9 | 25日 04:57 | [0aa8dhn7](../../training/runs/20261225-045721-0aa8dhn7/status.json) | `63465138eb` | · · · · 冷 | [37/86](../../training/runs/sv0-replay-vijfkcpx/verdict.json) | `vijfkcpx` | raid_response、village_gear |
| 10 | 25日 05:18 | [2gs256zh](../../training/runs/20261225-051855-2gs256zh/status.json) | `9d36e0bb15` | 胶 饿 · · 冷 | [43/88](../../training/runs/sv0-replay-gnrio6ec/verdict.json) | `gnrio6ec` | bulb_expedition |
| 11 | 25日 05:39 | [5qd808an](../../training/runs/20261225-053904-5qd808an/status.json) | `6baffac76b` | 鹿 · · 眼 冷 | [42/91](../../training/runs/sv0-replay-7jsw46r7/verdict.json) | `7jsw46r7` | actuator、dark、survival |
| 12 | 25日 06:00 | [lpb7j6re](../../training/runs/20261225-060048-lpb7j6re/status.json) | `e97394cd01` | 错 饿 · 眼 · | [39/94](../../training/runs/sv0-replay-smpe69te/verdict.json) | `smpe69te` | route_hazards、survey_routes |
| 13 | 25日 06:23 | [fpwt7f_1](../../training/runs/20261225-062337-fpwt7f_1/status.json) | `8fb29cb8d6` | 鹿 · 冷 眼 · | [48/96](../../training/runs/sv0-replay-lt39_mzb/verdict.json) | `lt39_mzb` | book_harvest、crop_group、farm、housework、native_actions |
| 14 | 25日 06:48 | [hpw5n7mb](../../training/runs/20261225-064808-hpw5n7mb/status.json) | `059c903e96` | 鹿 · · 眼 · | [51/101](../../training/runs/sv0-replay-hh4uacmp/verdict.json) | `hh4uacmp` | atlas、shard_travel |
| 15 | 25日 07:11 | [bfvn67dg](../../training/runs/20261225-071136-bfvn67dg/status.json) | `f2affa281f` | 鹿 · · ? · | [62/103](../../training/runs/sv0-replay-zjdw99hr/verdict.json) | `zjdw99hr` | field_safety、retreat、route_hazards |
| 16 | 25日 07:36 | [6vl3f_et](../../training/runs/20261225-073639-6vl3f_et/status.json) | `0ce0f4d3dc` | 冷 · · · · | [55/106](../../training/runs/sv0-replay-uo64v5cz/verdict.json) | `uo64v5cz` | pursuit、raid_response |
| 17 | 25日 08:01 | [l4wvw_k8](../../training/runs/20261225-080107-l4wvw_k8/status.json) | `8eb333989d` | · 蛙 · · 冷 | [60/107](../../training/runs/sv0-replay-hld42ivd/verdict.json) | `hld42ivd` | home_range、raid、raid_response、survival |
| 18 | 25日 08:25 | [0u_y5ic6](../../training/runs/20261225-082550-0u_y5ic6/status.json) | `e39091765a` | 鹿 蛙 · ? · | [59/108](../../training/runs/sv0-replay-og4pb7ku/verdict.json) | `og4pb7ku` | actuator、bulb_expedition、dark、farm、native_actions |
| 19 | 25日 08:49 | [rjb3oyem](../../training/runs/20261225-084912-rjb3oyem/status.json) | `384ea5faed` | 暗 · · · · | [55/110](../../training/runs/sv0-replay-a0jf650a/verdict.json) | `a0jf650a` | dark |
| 20 | 25日 09:14 | [jfd3n9r3](../../training/runs/20261225-091402-jfd3n9r3/status.json) | `96f220fd16` | 鹿 · · ? · | [62/111](../../training/runs/sv0-replay-cr28qe66/verdict.json) | `cr28qe66` | climate、survival |
| 21 | 25日 09:38 | [_aik99x6](../../training/runs/20261225-093830-_aik99x6/status.json) | `b3e6077dc6` | 冷 爬 · · 冷 | [59/113](../../training/runs/sv0-replay-ewvj4xvu/verdict.json) | `ewvj4xvu` | tasks |
| 22 | 25日 10:03 | [mn2up2kk](../../training/runs/20261225-100333-mn2up2kk/status.json) | `d9be4472b4` | 鹿 · · · 鹿 | [49/116](../../training/runs/sv0-replay-r0rznp1w/verdict.json) | `r0rznp1w` | combat_duel、raid_response |
| 23 | 25日 10:30 | [f5qsfs9r](../../training/runs/20261225-103042-f5qsfs9r/status.json) | `89e945afe7` | 鹿 · · ? · | [53/118](../../training/runs/sv0-replay-l6qghesx/verdict.json) | `l6qghesx` | raid_response、survival |
| 24 | 25日 10:57 | [0lzptzr_](../../training/runs/20261225-105718-0lzptzr_/status.json) | `c32e6d72a5` | 石 · · ? · | [51/120](../../training/runs/sv0-replay-8un9lbvd/verdict.json) | `8un9lbvd` | village_gear |
| 25 | 25日 11:24 | [vyojle6u](../../training/runs/20261225-112418-vyojle6u/status.json) | `7ad38e75f2` | · · 鹿 ? · | [53/122](../../training/runs/sv0-replay-dqk7g7sy/verdict.json) | `dqk7g7sy` | item_use、raid_response、village_gear |
| 26 | 25日 11:51 | [zbykafna](../../training/runs/20261225-115139-zbykafna/status.json) | `8e89d98adb` | 鹿 · · · 冷 | [59/124](../../training/runs/sv0-replay-8zs_u6oj/verdict.json) | `8zs_u6oj` | survival |
| 27 | 25日 12:18 | [7y_y6v_o](../../training/runs/20261225-121859-7y_y6v_o/status.json) | `8bdc241b3c` | · · 鹿 · 冷 | [55/126](../../training/runs/sv0-replay-e08pyo9k/verdict.json) | `e08pyo9k` | climate |
| 28 | 25日 12:46 | [yz8kgsk5](../../training/runs/20261225-124632-yz8kgsk5/status.json) | `edac5d30b3` | · · · ? 冷 | [56/128](../../training/runs/sv0-replay-omi3omvk/verdict.json) | `omi3omvk` | survival |
| 29 | 25日 13:14 | [1rub8037](../../training/runs/20261225-131436-1rub8037/status.json) | `3843956fa4` | 石 · · · 鹿 | [55/130](../../training/runs/sv0-replay-stu1tvpb/verdict.json) | `stu1tvpb` | survival |
| 30 | 25日 13:42 | [77jqpsnf](../../training/runs/20261225-134225-77jqpsnf/status.json) | `6862095b8e` | 鹿 饿 · · 喙 | [63/132](../../training/runs/sv0-replay-l_c5vrne/verdict.json) | `l_c5vrne` | land_navigation |
| 31 | 25日 14:10 | [67qgw9uh](../../training/runs/20261225-141059-67qgw9uh/status.json) | `24ba2c58a2` | · · · · · | [63/135](../../training/runs/sv0-replay-or_hb0l4/verdict.json) | `or_hb0l4` | actuator、bulb_expedition |
| 32 | 25日 14:42 | [wgo0fd8n](../../training/runs/20261225-144251-wgo0fd8n/status.json) | `33d348f3ee` | · · · · 鹿 | [69/135](../../training/runs/sv0-replay-93ezpfq0/verdict.json) | `93ezpfq0` | brain、retreat、route_hazards、survival、tasks |
| 33 | 25日 15:14 | [i9tzbwvs](../../training/runs/20261225-151430-i9tzbwvs/status.json) | `e03332e301` | 冷 · · 眼 鹿 | [62/136](../../training/runs/sv0-replay-rup7xvtq/verdict.json) | `rup7xvtq` | raid_response |
| 34 | 25日 15:46 | [eljhd79e](../../training/runs/20261225-154627-eljhd79e/status.json) | `367da4a3fc` | 停 停 停 冷 停 | [中止](../../training/runs/sv0-replay-8ld7n81e/status.json) | `8ld7n81e` | survival |
| 35 | 已取消 | — | `6c5290d1dc` | 未启动 | 未启动 | — | combat_duel，见[自检记录](sv_existing_home.md#sv1-第三十五轮主动退距自检) |
