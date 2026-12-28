# C3 持书人协战 / Fighting alongside the Guide holder

2026-12-22 · 初筛依据为 [作战手册](../BOSS_COMBAT.md)、`wicker_combat_profiles`、`wicker_combat_duel`、各专用战斗脚本和当前原版状态图。`boss_suite.CASES` 的 42 个入口包含默认配置的 scion。先列清单，再以玩家在场的实际回执决定支持状态。

普通地表打法可以按本人位置、技能朝向和目标逐次计算。单人仪式、船位、换阶段和控血不交给跟随、待机接管。通用跟打只对当前可攻击且安全的同一目标生效。受保护、无敌、无法选中或低血时应停止攻击，坚守地皮和独立讨伐保留原逻辑。

| 入口 | 初筛 | 仇恨在持书人身上时的走位、攻击对象或无法沿用的原因 |
|---|---|---|
| `leif` | 候选 | 挥臂第 25 帧按树精体型退出再进，打原树精。 |
| `leif_sparse` | 候选 | 稀疏树精复用挥臂窗口，距离仍按该实体算。 |
| `spiderqueen` | 候选 | 女王咬击要退，产蛛时贴回，保留清贴身小蜘蛛的判断。 |
| `lordfruitfly` | 候选 | 按第 8 帧攻击和实际距离打果蝇王，不把农田当目标。 |
| `warg` | 候选 | 跟随座狼本体，嚎叫空档切回，猎犬只清拦路者。 |
| `deerclops` | 候选 | 冰刺和节日光束都有范围，指向玩家也要撤。 |
| `moose` | 候选 | 啄击按近身时机躲，鸣叫收自己的武器再装备。 |
| `antlion` | 候选 | 只打已进入战斗的蚁狮，横移避沙刺，不代玩家交暖石。 |
| `bearger` | 候选 | 挥爪与砸地均会波及旁人，按自身距离退再进。 |
| `mutatedbearger` | 候选 | 连爪按朝向和弧角绕背，砸地仍退，不把玩家当安全点。 |
| `mutateddeerclops` | 候选 | 冰环外等待，按原弱点窗口打本体，不对队友放火。 |
| `mutatedwarg` | 候选 | 喷火按朝向绕侧，躲火并处理座狼自己的随从。 |
| `beequeen` | 通用 | 蜂群仇恨分散，单挑流程绑定蜂巢、蜂后与蜂兵分波。 |
| `dragonfly` | 通用 | 熔岩池转场和催眠需独占计时，队友攻击会唤醒。 |
| `eyeofterror` | 通用 | 单挑接管宝盒、离场与续夜，协战没有该订单。 |
| `twins` | 通用 | 两个实体与宝盒管理器绑定，单挑轮换和控血会受队友输出干扰。 |
| `klaus` | 通用 | 双鹿施法和复活阶段要绑定赃物袋与原鹿。 |
| `daywalker` | 通用 | 囚笼解锁、锁链和跳扑落点依赖单挑状态。 |
| `daywalker2` | 通用 | 废料堆、拆件与冲撞目标随仇恨切换。 |
| `stalker` | 通用 | 洞穴化石召唤、骨牢和撤离坐标由仪式脚本绑定。 |
| `stalker_forest` | 通用 | 林中形态不追击，单挑依赖化石倒计时和连续硬直。 |
| `toadstool` | 通用 | 孢子炸弹会挂在其他玩家身上，单人砍树与放药路线不安全。 |
| `toadstool_dark` | 通用 | 强化孢子与多人放药范围重叠，无法沿用单人引爆窗口。 |
| `minotaur` | 通用 | 冲撞引柱失去固定方向，终结阶段还需追踪犀牛与眼球。 |
| `fuelweaver` | 通用 | 远古大门仪式、精神切换和打手顺序依赖专属承诺。 |
| `chess` | 通用 | 三棋升级顺序依赖单人控血，不能替队友决定击杀顺序。 |
| `crabking` | 通用 | 船位、镶嵌、修船和破冰需要甲板路线。 |
| `malbatross` | 通用 | 只能在可接敌时跟打，不能接管玩家航向和补漏。 |
| `sharkboi` | 通用 | 冰洞交易和浮冰落点依赖专属路线。 |
| `towers` | 通用 | 四塔共用试炼，轮换目标可能违背玩家选塔。 |
| `bat_boss` | 通用 | 洞口与附头解脱逻辑以本人为宿主。 |
| `bat_boss_shadow` | 通用 | 枯萎形态附头与仪式实体需要绑定，无法替玩家脱离。 |
| `rocky_boss` | 通用 | 石虾群归属和冲撞撤离点依赖原群绑定。 |
| `rocky_boss_shadow` | 通用 | 仪式石虾的标记和掉落回收依赖专属承诺。 |
| `worm_boss` | 通用 | 多节共用本体，需要土堆、头尾和吞食状态绑定。 |
| `worm_boss_shadow` | 通用 | 仪式蠕虫同样要识别被吞者与可打节段。 |
| `wagboss_robot` | 通用 | 场地屏障与充能路线依赖工作站和机甲绑定。 |
| `alterguardian_phase1_lunarrift` | 通用 | 月灵捕获需追踪遗迹场地、容器和捕获阶段。 |
| `champion` | 通用 | 三阶段换实体，激光、召唤物与终局状态需连续绑定。 |
| `scion` | 通用 | 封场内弹道、落点与阶段目标依赖单人承诺。 |
| `charlie_boss` | 通用 | 女王和后继形态换实体，场地与闪现点由试炼控制。 |
| `abomination` | 通用 | 抓取对象和踩踏终结需要独立跟踪。 |

## 已验证的协战范围

上表的 12 个候选均有玩家在场的专用打法通过记录。其余 30 个入口退回通用跟打。按清单覆盖全部 42 个入口的实际实体名、三棋与双子成员、天体英雄后续阶段。通用分支实跑龙蝇，另外 29 个只验证分派与安全前提，未声称能穿过无敌、反伤、甲板或仪式限制。

跟随、待机和巨兽来袭统一先选队友身边的目标，再对该目标防御。专用打法使用原有 `Duel.Guard` 和 `Duel.Work`。普通座狼在协战选中后才取得专用档案，突变巨鹿不代队友点火。撤单、持书人失效、强制移动和脱离距离均使协战资格失效。原来的坚守地皮、讨伐和独立战斗承诺继续使用各自入口。

## 首次协战验证

2026-12-22，隔离版 build 768736，单场一世界。运行 `python3 -B playtest/companion_assist.py --cases <入口> --order follow`，待机把最后一个参数换成 `standby`。允许端口被占用时排队，首次并发申请未拿到端口的 7 个入口未开战，已补跑。夹具按现有协战场使用独立空地、白天、各入口基准季节与指定 Boss。蚁狮使用 Boss 直接战斗夹具的 `StartCombat(player)`。威尔逊代表持书人，加入 AllPlayers，穿木甲、橄榄球头盔、长矛。奶奶用铥甲、铥帽、火腿棒、手杖和一份饺子。全部是夹具初始装备。双方均走原版状态图，不改属性、补血、造伤害或循环指定仇恨。

通过回执包括威尔逊先用原版 ATTACK 造成伤害、离线持书人发单、Boss 仇恨在威尔逊身上时观察到协战、奶奶对同一实体产生实际伤害、撤单后解除协战。专用打法还须观察到以该 Boss 为目标的打法调用与 `DUEL_STRIKE` 完成，龙蝇对照须有 `HUNT_STRIKE`。日志中动作完成次数可能包括未造成伤害的动作，命中单独按 `onhitother.damageresolved` 正值计。验证限协战，不代表完整击杀、所有阶段、真人联机或全部季节。

蚁狮首测 `wicker-assist-antlion-ouxsxwpv` 在 45 秒超时，双方命中 90 / 0。原版本体普攻伤害为零，沙刺单独结算。改成只在协战中识别已有的沙刺伤害来源后，复测双方 2 / 1 命中。普通无害目标仍被拒绝。

| 入口 | 指令 | 世界种子 | 持书人 / 奶奶命中 | 指向持书人采样 / 专用打法调用 | 确认出手 / 闪避 | 本机临时目录 |
|---|---|---|---|---|---|---|
| bearger | standby | 2053209921 | 3 / 1 | 10 / 4 | 2 / 0 | wicker-assist-bearger-kdwapbv4 |
| dragonfly | follow | 2053209898 | 3 / 1 | 12 / 0 | 1 / 0 | wicker-assist-dragonfly-1x5e49b9 |
| leif | follow | 2053210006 | 3 / 1 | 9 / 3 | 1 / 0 | wicker-assist-leif-cv84uz82 |
| spiderqueen | standby | 2096818604 | 3 / 1 | 9 / 3 | 1 / 0 | wicker-assist-spiderqueen-_wfewjkp |
| deerclops | follow | 2096818616 | 2 / 1 | 7 / 3 | 1 / 1 | wicker-assist-deerclops-96ke5esq |
| warg | standby | 2096822517 | 2 / 1 | 6 / 1 | 1 / 0 | wicker-assist-warg-q6uk4g4o |
| lordfruitfly | standby | 2137859583 | 3 / 1 | 12 / 4 | 2 / 0 | wicker-assist-lordfruitfly-eu3hsd82 |
| moose | follow | 2137859590 | 2 / 1 | 5 / 1 | 1 / 0 | wicker-assist-moose-n62efvir |
| leif_sparse | follow | 2137859635 | 2 / 1 | 8 / 3 | 1 / 0 | wicker-assist-leif_sparse-mmcy45_u |
| mutatedbearger | follow | 16644195 | 2 / 1 | 6 / 3 | 3 / 0 | wicker-assist-mutatedbearger-vbiulw0b |
| mutateddeerclops | standby | 37104571 | 2 / 1 | 6 / 1 | 2 / 1 | wicker-assist-mutateddeerclops-kcsdy5go |
| mutatedwarg | follow | 40878725 | 3 / 1 | 11 / 4 | 2 / 0 | wicker-assist-mutatedwarg-mxw6c8da |
| antlion | standby | 82786948 | 2 / 1 | 7 / 4 | 1 / 0 | wicker-assist-antlion-mmgd4pbd |

## 交换指令后持续协战

按首轮表逐项交换跟随与待机，增加 `--observe 8`。首次共同命中后再观察 8 个游戏秒或到目标死亡，45 秒游戏时限不变。每个入口均有两种指令下的通过回执。统计口径同上。

| 入口 | 指令 | 世界种子 | 持书人 / 奶奶命中 | 指向持书人采样 / 专用打法调用 | 确认出手 / 闪避 | 本机临时目录 |
|---|---|---|---|---|---|---|
| spiderqueen | follow | 144132393 | 19 / 17 | 52 / 17 | 19 / 0 | wicker-assist-spiderqueen-nqgtich9 |
| bearger | follow | 144131991 | 19 / 18 | 54 / 16 | 18 / 0 | wicker-assist-bearger-lcnza38w |
| antlion | follow | 173816784 | 17 / 5 | 83 / 32 | 5 / 2 | wicker-assist-antlion-6j0_l9rd |
| moose | standby | 200895093 | 19 / 17 | 54 / 19 | 17 / 0 | wicker-assist-moose-0ltjx_q4 |
| warg | follow | 225472437 | 18 / 12 | 44 / 8 | 12 / 0 | wicker-assist-warg-iz4n99i0 |
| deerclops | standby | 228993147 | 19 / 4 | 79 / 20 | 4 / 4 | wicker-assist-deerclops-2xx9knpg |
| lordfruitfly | follow | 251805317 | 17 / 16 | 48 / 15 | 16 / 0 | wicker-assist-lordfruitfly-gooys_6a |
| mutatedbearger | standby | 254927590 | 19 / 18 | 48 / 13 | 18 / 0 | wicker-assist-mutatedbearger-3hudlkm1 |
| mutateddeerclops | follow | 255617442 | 19 / 9 | 85 / 24 | 9 / 7 | wicker-assist-mutateddeerclops-cdw9g5k6 |
| mutatedwarg | standby | 277548028 | 19 / 13 | 60 / 12 | 13 / 0 | wicker-assist-mutatedwarg-yg6rzalj |
| dragonfly | standby | 575252747 | 19 / 18 | 92 / 0 | 18 / 0 | wicker-assist-dragonfly-dz3fq_ke |
| leif_sparse | standby | 318172964 | 17 / 18 | 49 / 14 | 19 / 0 | wicker-assist-leif_sparse-6l8hn19p |
| leif | standby | 318187014 | 19 / 18 | 50 / 13 | 18 / 0 | wicker-assist-leif-4f5d55r9 |

树精两场首次延长观察未在 55 秒现实时间内收齐回执。观察到 `RECORDER error`、JSON 栈溢出和严重卡顿。只将测试进程等待日志的时间调整到 240 秒，重新运行后两场收到完整回执。座狼场也有记录器 JSON 错误。记录器问题未修，未测其对其他场景的影响。防御回调改为调用方传入，避免协战模块反向导入响应模块。修改后复测两种待机树精、待机龙蝇和跟随巨鹿。额外的跟随巨鹿世界 `wicker-assist-deerclops-3iyrcmb4` 确认出手 4 次、闪避 4 次。

## 工程自检和独立世界

- Lua 5.1 语法、Python 编译、离线检查 201/201 通过。架构扫描仍报 5 项，逐条与 `f2b786b` 相同。3 组延迟导入循环、蟾蜍饥饿阈值和 `wicker_combat_wag_supply` 未归类，未改动这些范围外问题。
- V13 每个世界 3600 步。144、155、166 各完成 20、20、17 项，失败 0、0、1。最后一轮 177、188、199 各完成 18、20、23 项，失败 1、1、0。166 和 177 在池塘取水时回程被挡，188 取壶时找不到安全补水路线。6 个世界均达到步数。报告位于 `build/v13/20261222-165930-*`、`build/v13/20261222-170335-*`。
- 用户随后指定使用 V14。下列独立家园运行和常速对照均用当前完整模组。V14 仅提供 home 和 forage，使用稳定次序、固定寻路预算和模拟整秒授权计时。Boss 夹具直接运行隔离原版专服。两类测试分别记录。

### V14 家园世界

从 DST Gym 根目录运行，`--mod "../饥荒模组/autonomous_wickerbottom"`。每个种子独立私有存档，无额外干预。

`python3 -B v14/run.py --fast --workers 3 --ticks 14400 --mode home --seed 731011`

`build/v14/20261222-170458-z5a9y2mh/summary.json`，2/3 跑满，整批未通过。

| Lua 种子 | 步数 | 完成任务 | 失败任务 | 结果 |
|---|---|---|---|---|
| 731011 | 9237 | 28 | 3 | 浇水不再需要，随后两次前往光源时灯灭，首夜死于黑暗。见 world-1/server.log 和 world-1/save/wicker_report_01.json |
| 731012 | 14400 | 36 | 1 | 跑满，准备生存物资时路径不安全或受阻 |
| 731013 | 14400 | 44 | 0 | 跑满 |

### V14 常速与加速严格对照

`python3 -B v14/check.py --mode home --workers 2 --ticks 14400 --seed 731021 --mod "../饥荒模组/autonomous_wickerbottom"`

`build/v14-check/pair-swcls9s9/verified.json`。两种速度均跑满，731021、731022 分别完成 46、43 项任务，失败均为 0。每个世界 14401 个观测逐帧匹配，报告加速比 13.73 倍。输入摘要 `138d09ba8d7955a08424316d357e8dcad8c6b3e1d5798e166c7671d27ce63fb4` 与三世界批次一致。对照确认两个种子的执行一致性，731011 的死亡仍保留为失败。
