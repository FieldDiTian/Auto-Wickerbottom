# E05 R09 消费者审计 / Resource consumer audit

2026-12-19 · [计划与验收门槛](../../DEVELOPMENT_PLAN.md#e05-resources) · 本表记录源码调用路径，运行结果另记。文件名相对 [scripts](../../autonomous_wickerbottom/scripts/)。

## 谁可以花这份材料 / Allocation and authorization

每次普通决策由 robot/observation 清除上轮事实，wicker_resource_plan.Observe 从当前角色、分片、可访问容器、保留数、已有设施、任务和工具重算。紧急观察可省略常规展开。robot/resource_account.Live 按实体去重，排除锁定、已失效和不可访问批次。地面与在途只影响选源。Account.Net 先扣玩家保留量，robot/resource_plan.Assign 先分配执行中的票据，再分配工具和近期任务。预测和暂停的请求不锁料。种植与战略库存下限通过 Floor 影响缺口，不能当成又一笔扣料。

- 原始库存交给 World.Spendable 或 Spend.Hold 计算可用数。净库存交给 Plan.Allocate。制作按 ProtectedFor 排除本任务份额，不能再扣一次全体份额。
- robot/actuator 在派发前登记任务实例、动作令牌和账单。原版 validfn 再核实持有人、物品、数量和权限。Spend.Validate 的豁免只覆盖同一票据的同步校验，异常也会恢复。失败、取消和成功都释放原票据。拒绝不会把地点记成走不通。
- 持书人、任务指令、安全和紧急生存可借自主软预留，仍检查玩家底线和他人的已承诺扣料。借料后按实物重算。制作审批单独保留。撤单后不能凭旧单号开锅。
- 例如四份同种物资，玩家留一份，近期制作占两份，日常交易最多给一份。整组收取的交易对象不能拿走四份。途中玩家改留两份则原来的单份交易也要停止。

## 核对表 / Consumer paths

| 入口 | 读取与扣料 | 成功依据及中断恢复 |
| --- | --- | --- |
| 建家、自动制作、中间品、任务制作节点 | wicker_knowledge、robot/fabrication 展开实际配方，wicker_craft_permission.Buffer 在预付前复核。普通 BUILD 用资源票据 | 原版建造事件匹配产品，放置须见建筑。已预付只重试放置。中间品完成后重算剩余配方 |
| 火堆、照明、冬季 | wicker_survival、wicker_fire_fuel 检查可用燃料、工具及应急条件。ADDFUEL、ADDWETFUEL 走 Spend | 火源、温度及剩余燃料重新观察。取回营地的木头仍在库存内 |
| 开田、播种、施肥、浇水 | wicker_field_expand、wicker_farm、wicker_farm_nutrients、wicker_farm_water、robot/field 查询农具和可花种子。部署、播种、施肥按动作校验 | 地块土壤、植株、养分或水量重新观察。工具耐久按能力检查，不把一次浇水算作消耗一只水壶 |
| 正餐、治疗、烤制、锅料理、牛食、晒制 | robot/menu、robot/nutrition、wicker_ingredients、wicker_meals、wicker_medicine 等检查份额。EAT、HEAL、单份 COOK 等走 Spend。wicker_kitchen 对四格合并计数，装锅前查总量，开锅前查余量 | 原版 COOK 及烹饪回执。wicker_partial_pot 只回收自己移动的物品。半锅、撤单、取走成品都需重读 |
| 交易、喂猪、鸟笼、狩猎 | wicker_trade、wicker_pig_bait、wicker_resources、wicker_bird_harvest。GIVE 读取收整组能力和容量，DROP 检查整组标记，入笼 STORE、BAIT、MURDER 也校验 | 交易和占用状态由各 worker 确认。击杀、掉落和入包分开记录，未拾取不增加库存 |
| 装备、战斗与修理 | wicker_combat_gear、wicker_gear_repair 检查可用装备，ATTACK 在命中前再查手持武器，SEW、REPAIR、钥匙和充能物走 Spend | 装备、耐久和命中按原 worker 回执。磨损不扣整件。CONSTRUCT 创建工地容器前保守占整组，APPLYCONSTRUCTION 处理已转入材料，不重复扣背包 |
| 洞穴、野外、船 | robot/resource_kit、robot/resource_trip、wicker_bulb_expedition、wicker_boat_trip、wicker_sea_route 读可用工具、口粮、槽位与往返预算，修船及消耗品再校验 | 到场重看工具和环境。取消或换分片后不复用旧实体与票据。路线与工作量估计仍需实测 |
| 持书人、任务步骤及插单 | wicker_worker_dispatch、wicker_command_cook、wicker_cooking 及各 worker 共用动作入口。延后开锅对照当前订单对象和编号 | 失败后原单重新观察，取消不再用旧权限。原任务恢复前重算，禁用预测独立发起采集 |
| 取物、入库与搬运 | wicker_inventory、wicker_stock、wicker_food_storage、wicker_rations、wicker_book_shelf 处理位置变化，可访问库存内搬运不产生净支出 | 核对槽位及转移数。robot/resource_delivery 按实见净增和实际入库量结算。玩家主动换包不作为自主消费 |

## 失效与例外 / Invalidation and exceptions

普通扫描复用容器事件索引。单物品复核用 eachStockOf，锅只查本批品种。无任务、票据、待核实随身收获或其他需求时跳过全量账户遍历。已结清的历史回执不会单独触发遍历。需求签名变化使空搜索也失效。诊断仅录制开启时按变化输出，单次最多 24 条。现场收获记录有界，换世界失效。读档从世界实体、实际库存、预付状态和有效指令重建，旧票据和临时掉落引用不写入存档。读档后能否重新发现未入包掉落需要专项确认。

地面直接吃掉的物品不扣背包。原版工具磨损、装备时间、法杖次数、乐器和书本使用由能力与各 worker 校验，不伪造整件原料开销。原版工地是否接受整组在创建前未知，保守检查可能推迟本可拆分的施工。未接入生产的 wicker_combat_wag_supply 含独立打包动作，架构扫描仍报未分类，未来接入前需核对打包原料与归还。未改战斗战术。

R10 需核对新增[用例](../../playtest/unit/resource_spend.lua)、多人改库存、锁箱、撤单、部分转移、同帧重复回执、工具耗尽及存读档。记录每帧耗时、首次建成时间和死亡原因。静态检查无法证明实机吞吐和百日生存。

<a id="r10"></a>

## R10 首轮回归 / Initial regression results

2026-12-19，使用隔离 DST-Test 的原版脚本。Lua 194/194（193 个 unit 文件和一组 architecture_checks），Python 214/214。架构扫描另有三组循环依赖、wicker_combat_toad 饥饿阈值和 wicker_combat_wag_supply 未分类，未消除。

首次 Lua 回归暴露了两处问题。没有交付记录的动作也调用了游戏时钟，导致任务重试夹具失败，现已跳过空结算。两处做饭夹具没有像正式观察那样同步任务单，已补齐，保留撤单检查。Python 存档测试使用旧应用路径，且把 Steam 进程检查错当作启动客户端。已改用临时目录内的 WickerDedicated.app 模型，并分别验证 Steam 开启和关闭分支，没有放宽启动器限制。

[隔离资源专项](../../playtest/resources_world.py)的临时目录在本机系统临时目录下，每轮文件为 resources.log。

| 运行目录 | 观察与处置 |
| --- | --- |
| wicker-resources-world-eir5d95c | 选中木头重访 9 次、草重访 3 次，11 个 WALKTO 成功。00:00:43–00:00:55 砍树和重访交替，期间没有木头入包。草丛已入库、木炭已拾取，随后无人回答树木营养剂制作请求，超时。 |
| wicker-resources-world-bzugcpci | 修订后重访动作 0 次。00:00:52 同一开箱批次记录 STORE dug_grass x1，主任务标签为 STORE_log。夹具只等 STORE_dug_grass，超时，未进入后续检查。 |
| wicker-resources-world-elnocerf | 通过。00:00:34 选中刚做工的掉落并拾木，00:00:36 实查箱内草丛，00:00:44 木炭入包，00:00:47 采无花果，00:00:49 同次开箱取出两个无花果和一个格罗姆黏液并制作，00:00:50 施用树木营养剂并核实成长进度与剩余果实。重访动作 0 次。 |

第三轮 4 倍速的首个 30 秒计时窗口记录到 156 次决策，brain_tick_elapsed_ms 平均 19.68，P95 为 52.69，最大 85.51。此处为墙钟耗时，缺少同场基线，不能归因于某个模块。后续对照需分别记录决策和模拟帧间隔。

R06 回修将重访起点限制在现场扫描半径外。到场后同片现场、同种物品的旧记录不能再次引发远行，仍可现场拾取。部分入包后有剩余才可据此再次出发。沿用散草与树枝只顺路捡的通用限制。[交付用例](../../playtest/unit/resource_delivery.lua)覆盖到场后空跑、不同品种、跨世界和部分拾取。专项只给树木营养剂设置已有许可，接受单独或批量存入信号，再读取箱内实物。以上世界分别生成，不能用两轮次数差推断总体改善。

### 火坑阶段顺拾金块 / Forecast pickup during the opening

[独立开局专项](../../playtest/resource_opening_world.py)通过。临时目录 wicker-opening-world-qyu0bs38 的 opening.log 中，00:00:12 火坑所需木材 12/2、石头 0/12。00:00:13 通用顺拾候选入选，原版 PICKUP goldnugget +1。现场断言确认火坑尚未建，石头在当前账单，金块只在预测账单，原金块实体归奶奶持有。此时才给 20 块石头。00:00:20 收到火坑建成事件，00:00:21 收到科学机器建成事件。两次 BUILD 均有任务完成回执。最终两座建筑有效，原金块实体已消耗，背包无剩余金块，下一项切换为箱子。

这是 3 倍速隔离场景的服务器日志时间。夹具预选基地、给基础工具食物及部分原料、预批两张建造配方，把金块放在一单位外。没有给金块设库存目标，没有替奶奶选择任务、发起拾取或放置建筑。它只证明预测、顺拾、持有和建造衔接，未覆盖自然找矿、挖矿、长途返程、多人竞争或生存天数。
