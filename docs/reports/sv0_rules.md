# SV0 生存规则清单 / Survival rule inventory

首轮登记于 2026-12-22。生存线开工工作区共 **2,892 处**，历史试验副本 `c022a4c` 共 **2,891 处**。两者间的唯一增量是原工作区 `wicker_survival.lua` 里 `windup.prefab=="spiderqueen"` 的开场加载条件（C1.2）。本轮未改行为，增量 0。保留两份数字，未调整 SV2 退出条件。

## 复核 / Audit

- `python3 playtest/sv_rules.py` 列文件计数。`--list` 逐处给出文件、行号、种类、值和完整代码行。`--root training/runs/sv0-20261222-164247-xk46i5_3/mod/scripts` 对照历史副本。
- 以源码中出现的位置为单位，同值多处按出现次数算。显式数字比较计门槛，预设多成员 true 表、字符串列表、prefab/product 等于或不等于固定名字计名单，其他数字计手写常数（跳过数组下标和普通 0、1，具名大写常量保留）。同一位置不重复计。跳过注释和字符串内的数字。
- 限定在下表的生存、资源、家务和守家模块。决策文件只统计候选准入，排除优先级和排序评分。此数用于复查修改，包含搜索半径、标签和时间常数，不代表 2,892 条独立行为。扫描器不理解跨函数语义、动态构造的表或全部 Lua 语法。复查时结合逐项差异和机制记录，尤其检查移到其他文件或换成动态条件的旧规则。
- The table counts source occurrences in the listed surfaces. The seven named burnables, outing gates and investment parameters are reviewed below. This is a source inventory, not a semantic equivalence test.

## 三处起点 / Starting points

1. `wicker_decision.lua` 37–83。避难限制 tier < 4、距离 2，猎犬限制 tier ≤ 2、距离 8；出门 0 < tier ≤ 2、距离 8 或专门往返估计；往返多留 8 秒；气候风险拒绝或准备装备；入夜余量 6 秒；口粮未就绪先准备或拒绝；无口粮方案时返程多留 8 秒。扫描计 12 个数字位置，风险调用和派生条件不另计数。
2. `wicker_fire_fuel.lua` 30–38。除原版接收判断和副燃料分支，可燃物白名单为 log、driftwood_log、glommerfuel、cutgrass、twigs、pinecone、charcoal 共 7 项。整份文件 53 处，含冷热源表、保留量、紧急搜寻距离等。
3. `robot/investment.lua` 14–22、85。预警 6 天、平时 1.5 天和预警 3 天食物、保存假设 6 天、备燃料 3 晚、木头上限 30、暖石 10 石和 3 燧石、肉 6、狩猎估计每天 40、理智 0.7。加 4 个零值判断合计 15 处。

| 模块 | 数字门槛 | 名单 | 常数 | 总数 |
| --- | ---: | ---: | ---: | ---: |
| wicker_decision.lua | 9 | 0 | 3 | 12 |
| wicker_climate.lua | 74 | 49 | 127 | 250 |
| wicker_fire_fuel.lua | 16 | 29 | 8 | 53 |
| wicker_flingomatic.lua | 3 | 10 | 3 | 16 |
| wicker_food_policy.lua | 18 | 0 | 10 | 28 |
| wicker_food_storage.lua | 13 | 7 | 1 | 21 |
| wicker_food_transfer.lua | 3 | 0 | 0 | 3 |
| wicker_foraging.lua | 66 | 26 | 123 | 215 |
| wicker_light_budget.lua | 0 | 0 | 1 | 1 |
| wicker_light_control.lua | 2 | 0 | 5 | 7 |
| wicker_light_fuel.lua | 23 | 24 | 39 | 86 |
| wicker_light_gear.lua | 6 | 6 | 4 | 16 |
| wicker_meals.lua | 22 | 14 | 23 | 59 |
| wicker_night_fuel.lua | 2 | 8 | 3 | 13 |
| wicker_rations.lua | 24 | 1 | 8 | 33 |
| wicker_sanity.lua | 32 | 19 | 20 | 71 |
| wicker_sanity_need.lua | 3 | 0 | 2 | 5 |
| wicker_season_gear.lua | 13 | 15 | 16 | 44 |
| wicker_settle.lua | 15 | 38 | 40 | 93 |
| wicker_strategy.lua | 7 | 7 | 33 | 47 |
| wicker_survival.lua | 96 | 45 | 131 | 272 |
| wicker_survival_policy.lua | 0 | 0 | 0 | 0 |
| wicker_wetcold.lua | 18 | 10 | 24 | 52 |
| wicker_summer.lua | 39 | 10 | 39 | 88 |
| wicker_provisions.lua | 2 | 0 | 12 | 14 |
| wicker_rain.lua | 24 | 5 | 19 | 48 |
| wicker_equipped_light.lua | 6 | 9 | 7 | 22 |
| wicker_emergency_observation.lua | 1 | 7 | 4 | 12 |
| wicker_camp_stock.lua | 0 | 0 | 5 | 5 |
| wicker_home_food.lua | 5 | 13 | 8 | 26 |
| wicker_spider_hunt.lua | 11 | 13 | 19 | 43 |
| wicker_roasting.lua | 15 | 38 | 28 | 81 |
| wicker_cooking.lua | 26 | 3 | 24 | 53 |
| wicker_cook_solver.lua | 9 | 0 | 7 | 16 |
| wicker_cook_job.lua | 1 | 0 | 0 | 1 |
| wicker_raid.lua | 8 | 11 | 36 | 55 |
| wicker_raid_food.lua | 3 | 8 | 3 | 14 |
| wicker_retreat.lua | 77 | 17 | 173 | 267 |
| wicker_farm.lua | 79 | 40 | 67 | 186 |
| wicker_farm_nutrients.lua | 17 | 0 | 14 | 31 |
| wicker_farm_water.lua | 68 | 15 | 91 | 174 |
| robot/homeostasis.lua | 16 | 6 | 33 | 55 |
| robot/investment.lua | 4 | 0 | 11 | 15 |
| robot/ledger.lua | 11 | 9 | 11 | 31 |
| robot/preparation.lua | 1 | 2 | 15 | 18 |
| robot/resource_account.lua | 2 | 0 | 0 | 2 |
| robot/resource_delivery.lua | 14 | 6 | 16 | 36 |
| robot/resource_kit.lua | 14 | 0 | 1 | 15 |
| robot/resource_outcome.lua | 4 | 117 | 11 | 132 |
| robot/resource_plan.lua | 13 | 0 | 6 | 19 |
| robot/resource_spend.lua | 10 | 21 | 0 | 31 |
| robot/resource_trip.lua | 3 | 0 | 2 | 5 |
| Total | 948 | 658 | 1286 | 2892 |

## SV1 食物变动 / Food changes

- 第 1 轮。robot/investment.lua 移除两档库存目标，wicker_foraging.lua 合并可见食物搜索半径。wicker_strategy.lua 读取原版饥饿上限。规则 2892 → 2890，门槛 948、名单 658、常数 1284。
- 第 2 轮。侦察期和野外使用同一个路粮目标，复用 Hunger.URGENT。2890 → 2889，门槛 948、名单 658、常数 1283。
- 第 3 轮。wicker_foraging.lua 不再把有收获目标的紧迫度重写为 40，仅无目标的搜索使用原低分。2889 → 2889，门槛 948、名单 658、常数 1283。
- 第 4 轮。wicker_foraging.lua 将满格即停替换成原版堆叠检查，出发与途中都核验。把相同的补仓和觅食范围上限合并为 SEARCH_LIMIT，数值仍为 144。2889 → 2888，门槛 950、名单 658、常数 1280。
- 第 5 轮。robot/investment.lua 移除固定六块怪物肉、每日加 40 的预估和仅为丝开猎的规则。wicker_strategy.lua 要求仍有食物缺口且结束侦察。wicker_spider_hunt.lua 用调查记录、当前目标的掉落表、原版装备与行程预算替换只找蜘蛛的分支。2888 → 2878，门槛 948、名单 658、常数 1272。扫描器只认特定形式的名单，新增的产品映射还需人工核对。映射共 6 个 prefab，覆盖高脚鸟、夏冬两种大象、牛、兔子和普通蜘蛛，未放开其他物种。
- 第 6 轮。wicker_roasting.lua 以加工后能安全进食的原料替换只减轻怪物肉惩罚的单一选择，保留原紧急减伤路径。wicker_spider_hunt.lua 只在库存有缺口时提交加工。三个找火点入口共用同一原版查找，三个新鲜度估算共用一个公式。2878 → 2865，门槛 948、名单 650、常数 1267。减少量主要来自合并重复出现的搜索范围、标签和系数。
- 第 7 轮。wicker_strategy.lua 中侦察期按路粮及原版光照判断能否顺路采收。wicker_foraging.lua 用实际可采份数和往返预算替换多汁浆果的固定奖励，按再生时间和到达回执重访。2865 → 2859，门槛 948、名单 650、常数 1261。
- 第 8 轮。wicker_foraging.lua 以现有探图网格、视野和已侦察资源的往返范围替换“近处至少两株”及反复本地盲走。有限范围内没有有效目标就退出该次补仓搜索。2859 → 2856，门槛 946、名单 650、常数 1260。

### 既有基地接管

- 食物账执行层。wicker_brain.lua 原先在工作器返回 continue 时直接跨帧，改为先提交本次任务切换，不生成动作或库存回执。门槛 946、名单 650、常数 1260，总数 2856 → 2856。
- 食物账仲裁层。robot/nutrition.lua 由每锅展开所有合格配方，改为在每锅、每种实际可支付的换蛋方案下按价格搜索满足个人菜单、时限与缺蛋量的第一份配方，再比较取料、烹饪和直接进食。个人选餐以材料成本优先，可能放弃材料较贵但取料更近的配方。玩家的多锅菜单仍单独求解。门槛 946、名单 650、常数 1260，总数 2856 → 2856。
- 食物账技能层。wicker_trade.lua、wicker_cooking.lua 将选餐时的有效鸟笼与照明检查、失败重试时的鸟类检查替换为同一可达性检查。发现、取料、喂鸟和重试均使用导航层实时危险区，保留库存、原版接收和付货后的结算。门槛 946、名单 650、常数 1260，总数 2856 → 2856。
- 食物账知识层。wicker_farm 与 wicker_home_range 用家园圆与地块的交集替代两处固定六格判断，作物摘掉后地块仍登记。2856 → 2854（944、650、1260）。清单只覆盖前者，后者移除固定扫描跨度，改按现有仓储半径和原版地块宽度计算。
- 食物账仲裁层。robot/provisions.lua 将百分比新鲜度排序换成实际进食动作数与在原容器的剩余可用时间。此文件不在清单扫描范围，2854 → 2854（944、650、1260），未扩大扫描范围。
- 食物账技能层。wicker_roasting.lua、robot/nutrition.lua 把仅随身烤制的路径替换为对随身或可取原料计算取用、到火源和烤制的完整成本。重复选择同一堆改为重新校验已选的来源和火源。两文件不在清单扫描范围，2854 → 2854（944、650、1260）。
- 光照与燃料第 1 轮。wicker_bulb_expedition、wicker_light_fuel、wicker_decision、robot/goals 以一轮灯具充电和保鲜缺口决定独立照明行程，替换新建和在途的主线开关否决与整组门槛。wicker_survival、wicker_provisions 删除白天造备用火把，现有照明先试、失败才尝试火把。2854 → 2843（942、653、1248）。本轮夜间无光增加，未合格。
- 光照第 2 轮。wicker_native_actions、wicker_dark、wicker_survival 替换采收无照明复核和换帽时仅查脚下光照的规则，走暗路前先装备，黑暗中先启用现成灯具。wicker_bulb_expedition 按日照与灯具余量限定地表搜索，并按实际走过的路径估计返程。2843 → 2843（942、653、1248）。
- 光照第 3 轮。wicker_light_gear、wicker_light_budget、wicker_recovery、wicker_native_actions、wicker_bulb_expedition。以佩戴者的实际理智替换启迪之冠无限发光的推断，拾取与返家按路段取灯，地下逃生耗灯与地面白昼路程分别预算，按设定方向搜索，替换始终向远离家的方向走。2843 → 2843（942、654、1247）。
- 第 4 轮。wicker_survival 以真实跨片阶段替换仅在地表入口保留灯具的判断，modmain 迁移时立即同步原有发光实体，保留原版生效时机、亮度和油耗。初次同步未消除首趟 3 秒黑暗。2843 → 2843（942、654、1247）。
- 第 5 轮。wicker_survival、wicker_provisions 取消已有家的黄昏制火把与准备阶段火把选项。缺灯时按一份配方备料，替换两份以上与按整夜备料。返程和防袭申请制作时查真实黑暗，保留制作许可。2843 → 2840（942、654、1244）。
- 第 6 轮。modmain、wicker_equipped_light 仅在跨片恢复补灯行程的首次同步时，以原有发光实体所在点实测亮度替代尚未更新的角色判亮结果，沿用原有实体重登记及持有者检查。正常帧和已有亮度不变。2840 → 2840（942、654、1244）。
- 第 7 轮。wicker_bulb_expedition 将地下返程固定步长试探替换为与地表共用的陆路检查，按距目标剩余距离选择全步或缩短的路段，提交前重验。幽灵仍用原版可行性检查。2840 → 2840（942、654、1244）。
- 第 8 轮。wicker_native_actions 把采摘、收获两种动作的出发检查替换为种植、施肥、照料、采摘、收获共用的路线检查，灯具拾取仍可直接进行。2840 → 2840（942、654、1244）。
- 第 9 轮。wicker_equipped_light 在恢复补灯行程且落地点原灯未进入光场时，沿用即时唤醒重新附着，替换必须等两帧再附回的流程。其余刷新未变。2840 → 2840（942、654、1244）。
- 第 9 轮同帧重挂在相同入洞场景由 2 帧退步到 90 帧。仅撤其试验变更，保留第 8 轮版本，2840（942、654、1244）。停止依据与各轮数据见 sv_existing_home.md。
- SV1 批量补灯第 1 轮（2026-12-23）。wicker_light_fuel 以整组容量替换单次充能缺口；wicker_bulb_expedition 与 robot/expedition 共用按实际收获量的选株代价，已带灯的补给往返改用日照和灯油，替换黄昏硬截断。2840 → 2840（942、654、1244）。
- SV1 批量补灯第 2 轮。wicker_bulb_expedition 用同一组可走、未走过、可回程的候选点替换“有记忆直接追最近花群 / 无记忆才排除旧路”两条路径，泥地只作线索，优先观察范围内的 LightPlantField。2840 → 2840（942、654、1244）。
- SV1 批量补灯第 3 轮。wicker_bulb_expedition 以已探索网格和返程距离替换地表固定方向，附近短步与洞内共用。只查已记录的覆盖，不查视野外实体。2840 → 2840（942、654、1244）。
