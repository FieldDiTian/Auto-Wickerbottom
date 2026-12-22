# 0.4.0 需求与验收索引 / Requirements and parity

> 本轮 M01–M03 本地复验完成。见[13 组同任务对照、原版回执和复验限制](methods_040.md)。末列按本轮日志逐行核对。

> 2026-12-16 重新核对 P15 和 M01–M03。源码覆盖与实际执行分开记录，旧成绩不计入本轮。

> 前一列保留历史结果。末列指向本轮实际用例，按[决策归属](decision_ownership_040.md)和[同任务证据](methods_040.md)核对。
> The last column lists the checks for this run. The previous column preserves historical results.

对照 2cea625。状态栏保留旧版源码评估，新版证据见末列。模块名省略 scripts/、wicker_、.lua。D 代表 Brain.Step → Planning.Rank / Sequence → Dispatch.Run → 对应同名任务的 worker。动作由 Actuator.UpdateStep 核对，失败进入 Machine.Park / Defer，恢复重读现场。

[历史报告 / Previous report](migration_040.md) · [Lua 用例 / Lua checks](../../playtest/unit/) · [架构断言 / Architecture checks](../../playtest/architecture_checks.lua)

末列用例名指同名 Lua 文件，test_save_clone 为 Python 用例。K 为八锅烹饪，F 为跨读档种植与收获，C 为客户端七项指令，B 为驻守和讨伐，S 为召唤与原版选区，R 为客户端问题反馈，X 为跨洞穴交付，P 为同局插单、遇险和撤回，U 为旧档迁移与连续观察。M01 为规划及家庭动作记录。每行“通过”限于末列写明的路径。目录检查逐书验证选取、范围和订单参数，书的实际效果由专门用例抽查。未逐项人工点按所有客户端控件或与全部第三方模组联测。

Evidence refers to the specific checks in the last column. Native input, worker tests, source comparisons and in-game sessions cover different parts of each path. The report lists the test commands and limits.

## 开发手册与增补 / Manual

|章与需求|基线状态和缺口|旧入口与模块|0.4.0 入口（开发复核）|回执、恢复和验收场景|迁移与验收|历史实测|验收路径|
|---|---|---|---|---|---|---|---|
|1 自主控制和任务记录|已接入，缺统一规划|brain.Step, survivor.Record|observation.Build → planning.Rank / Sequence → actuator|零客户端自然执行，失败可追溯|P02 P10 M01|通过 · 无客户端行动和事件 / M01 + recorder|通过 · M01 + recorder + task_catalog + sources_040|
|2 原版实体、饥饿理智、温湿死亡|已接入|survivor.Attach, robot/vitals|vitals → homeostasis → 原版组件事件|受伤、进食和死亡按组件变化，复活重读|P15 M02|通过 · 原版体征和死亡 / robot_kernel + wet_cold + ghost_state|通过 · robot_kernel + wet_cold + ghost_state|
|2 原版动画与联机|旧版需客户端核验|driver, robot/actuator.Submit|actuator.Submit / UpdateStep → driver|客户端目视移动、采集、重连网络身份|P13 M02|通过 · 客户机与服务端交互 / C + work_cadence + guide_animation|通过 · C + work_cadence + guide_animation|
|2 一纸一书配方与召唤|已接入|summoning, papyrus, shard_travel.TrySummon|summoning → shard_travel.TrySummon|灵子分解器解锁，地面、火堆、龙鳞炉、装饰逐项看纸耗与特效，失败退还检查|P15 M02|通过 · 原版消耗及重复召唤 / S + ritual_visuals + guide_singleton|通过 · S + ritual_visuals + guide_singleton|
|2 双片唯一性与异常丢失|已接入|guide_registry, shard_travel.MissingResident|guide_registry → shard_travel.MissingResident|离线、鬼魂、过洞仍占位，确认失联后才重召|P08 P15 M02|通过 · 唯一角色及交接 / X + shard_handoff|通过 · X + shard_handoff + bulb_expedition|
|2 书、区域及队列|已接入，详见下表|quill_ui.Register, player_orders.Issue|player_orders.Issue → order_queue → Tasks.Authority|核实授权、选区和进度序列化|P10 P13 M02|通过 · 指令与队列 / quill_ground + player_orders + C|通过 · quill_ground + player_orders + C + P + control_swap|
|3 家园锚点|按实际召唤位置。未定家的旧档用新召唤纸设家|hearth.SetHome, home_range|hearth.SetHome → world.Capture / atlas.Observe|缺设施只做可行工作，迁家重读范围|P06 P08 M02|通过 · 按召唤位置恢复 / S + shard_handoff + storage_state + home_marks|通过 · S + shard_handoff + storage_state + home_marks|
|3 储备及维护区|已接入|hearth.SetReserve/SetTarget, stock|hearth → world.Spendable / Goals.Stock|箱子移走或玩家补足时重算，显式目标优先|P06 P10 M03|通过 · 库存、区域和禁区 / stock_tally + keepout + home_marks|通过 · stock_tally + keepout + home_marks + sources_040|
|3 移植与回收|已接入|D resources, command_landwork|worksite.Area → HTN.Tool → haul.Store|挖丛、掉落和入库，留给玩家放置|P13 M02|通过 · 现场分类及复苏 / quill_field + command_fertilize + field_continuity|通过 · quill_field + command_fertilize + field_continuity|
|4 现用配方、工具替代、中间件|已接入|knowledge, materials, craft_permission|knowledge.Recipes → fabrication.Choose → Knowledge.Craft / Place|先取后制，工具损坏或玩家递交后重查|P03–05 P11 M01|通过 · 材料、工具磨损与许可 / craft_plan + tool_wear + craft_permission|通过 · craft_plan + tool_wear + craft_permission + domains_040|
|4 烧焦树、木炭、树桩|已接入|resources.Work, timber.Work|causes.Apply → production.Select / worksite.Timber|烧焦状态、实际砍伐与掉落，途中达标仍清场|P05 P14 M01|通过 · 烧焦和树桩判别 / sources_040 + werepig_sleep + C|通过 · sources_040 + werepig_sleep + C + domains_040 + M01|
|4 农田清杂、锄播、缺水、照料|已接入|D farm, farm_water, field_trip|field.Select / Till / Plant / Refill → farm / farm_water|回田复查地块，水壶空、岸边有敌、队友代劳|P11 P15 M02|通过 · 原生锄播水与照料 / quill_field + farm_water + C|通过 · quill_field + farm_water + C + K + F|
|4 养分与野外复苏|已接入|D fertilize_field/fertilize_transplant, farm_nutrients|field.Dose / maintenance.Survey → farm_nutrients.Apply / resources.Work|肥料变化与下一阶段缺口，没肥料报告|P15 M02|通过 · 养分及移植施肥 / command_fertilize + C|通过 · command_fertilize + C + F|
|4 应季与巨大化排布决策|部分接入，最优搭配未确认|farm, garden, crop_group|cultivation.Layout → field.Select / Plant → crop_group|余季短、种子不足和缺水，查实际播种|P15 M02，新增策略延后|通过 · 已有种植组合 / crop_group + farm_fill，最优策略不在基线|通过 · crop_group + farm_fill + ownership_040 + F + decision_changes_040|
|4 采收与巨大作物|已接入|D harvest/tend, giant_harvest|field.Select → giant_harvest.Work|相邻90秒，采、敲、收，换目标时保持归属|P05 P15 M02|通过 · 收成与搬运 / giant_harvest + pack_haul|通过 · giant_harvest + pack_haul + F|
|4 猪人、疯猪及草原|已接入，批量依据可携带货物|pig_village, pig_bait, pig_claims, pasture|manure.Batch / Road / Trip / Pack / Payment / Pasture → pig_village / pasture|最近活跃猪、四肉、余饵、撤退与返仓实收，途中召回|P15 M02|通过 · 付款、中断与归属 / pen_manure + pig_village + pasture_state|通过 · pen_manure + pig_village + pasture_state + domains_040 + ownership_040 + decision_changes_040|
|4 书架、使用和借还|已接入|D read_book, book_lending, book_shelf|reading.Survey / Select / Return → fabrication.Choose → book_craft / book_shelf|1.99等到2次，扣理智及次数后归还，读档不重读|P15 M02|通过 · 归架和借还 / C + book_lending + book_loans|通过 · C + book_lending + book_loans + ownership_040 + decision_changes_040|
|4 资源书覆盖与收尾|已接入|silviculture_sites, book_growth, D harvest_book/timber_cleanup|reading.Select → book_harvest.Observe / Work → production.Gather / worksite.Timber|半径30复查株数，实长、捡木、铲桩再捡|P05 P14 M02|通过 · 施法和产出 / books_state + silviculture_coverage|通过 · books_state + silviculture_coverage + darkness + U|
|4 回理智与装备冲突|已接入|D recover_sanity, sanity, light_gear|recovery.Choose → sanity / roasting|食物、熟绿蘑菇和帽子，照明防雨优先|P15 M02|通过 · 理智和装备 / sanity_state + sanity_crockpot|通过 · sanity_state + sanity_crockpot + domains_040|
|4 牛喂养、刷毛、骑乘及圈门|已接入|D feed_beefalo/care_beefalo/close_pen|husbandry.Survey / Feed → beefalo_care / beefalo_feed|蒸树枝缺货开锅，骑乘中断、饱食和驯化复核|P15 M02|通过 · 训练与喂养 / beefalo_care + C + M01|通过 · beefalo_care + C + M01 + domains_040 + ownership_040 + P|
|4 水中木|已接入|D resources, watertree|production.Select → watertree|施肥、采果，材料或目标改变重查|P15 M02|通过 · 水中木流程 / water_tree|通过 · water_tree|
|4 战斗备装与补给|已接入|combat_gear, gear_claims, spare_gear|equipment.Choose → village_gear|保留照明，检查身上、地面、库、制作，途中换装|P15 M02|通过 · 备装 / B + battle_order|通过 · B + battle_order + domains_040|
|4 单敌与群敌|已接入|D survive_pursuit, combat_duel/group|encounter.Track / Observe → arbitration.Resolve → combat|猎犬、疯猪，原版命中与脱离后续工|P10 P15 M02|通过 · 单敌和群敌 / B + combat_duel + combat_group|通过 · B + combat_duel + combat_group + domains_040 + decision_changes_040|
|4 池塘与亮茄|已接入|pond_threat, brightshade_access, combat_brightshade|encounter.Observe → field.Refill / combat_brightshade|换岸、避开不可达及受保护植株，打完再打水|P15 M02|通过 · 危险与保护 / pond_evasion + combat_brightshade|通过 · pond_evasion + combat_brightshade|
|4 协战、巨兽与撤退|已接入|combat_assist, D giant_raid/hound_shelter/retreat_recover|Tasks.Authority → combat_assist / retreat → Goals.Fast|长途遇预警、援助持书人、撤到安全处再续单|P10 P15 M02|通过 · 撤离和协战 / combat_assist + giant_raid + retreat_routes|通过 · combat_assist + giant_raid + retreat_routes|
|4 装备维修、季装与手杖|已接入|D repair_gear/season_gear/prepare_walking_cane|equipment.Choose → gear_repair / season_gear / walking_cane|缝补耐久及消耗，换工具不丢光，装备已修好则停|P15 M02|通过 · 装备与季节 / gear_repair + walking_cane + summer_heat|通过 · gear_repair + walking_cane + summer_heat|
|4 火、灯、燃料、夜长与矮星|已接入|D prepare_survival, fire_fuel, light_budget, light_control|preparation.Select / Fuel → survival / fire_fuel|实际亮度与燃料，天亮收灯，夜间短缺复核|P15 M02|通过 · 燃料与紧急照明 / darkness + light_fuel + light_control|通过 · darkness + light_fuel + light_control + domains_040 + U|
|4 雨、温度、避险|已接入|climate, rain, wetcold, summer, D flingomatic|preparation.Select / methods.Select / maintenance.Survey → summer / climate / rain / wetcold / flingomatic|换伞、温度回升、添燃料，环境安全后续单|P15 M02|通过 · 温湿复温 / wet_cold + rain_refuge + summer_fires|通过 · wet_cold + rain_refuge + summer_fires + decision_changes_040|
|4 自餐、野外与药品|已接入|D self_meal/forage_supplies/treat_injury/emergency_ration|nutrition.Plan / Servings → provisions.Camp / production.Gather / recovery.Treatment|菜单顺序、保留玩家菜、烤食、危急进食及实际回血|P11 P14 M01|通过 · 进食回血 / M01 + brain_meal_recovery + campfire_meals|通过 · M01 + brain_meal_recovery + campfire_meals + domains_040 + decision_changes_040|
|4 四料竞争、价格与保留|已接入|recipe_oracle, cook_solver, ingredient_price|knowledge.Cook → cook_solver.Options → menu.Round / nutrition.Plan|当前完整配方，竞争菜、两倍价、易腐优先、留种|P04 P11 M01|通过 · 配方和预算 / cook_solver + dish_pins + M01|通过 · cook_solver + dish_pins + M01 + K + architecture_checks + ownership_040 + decision_changes_040|
|4 备餐、残锅与成品|已接入|D recover_pot/collect_dishes/pack_rations, pot_receipt|menu.Round / maintenance.Survey → kitchen.Start / Settle → pot_receipt / provisions.Pack|自有锅被占、撤离回来、菜被取走，查实物|P07 P13 M02|通过 · 撤单、残锅和成品 / command_cook + partial_pot + order_delivery|通过 · command_cook + partial_pot + order_delivery + K + architecture_checks + decision_changes_040|
|4 盐盒和冷藏|已接入|D food_storage, saltbox, food_transfer|haul.Preserve → food_storage / saltbox|生料优先盐盒，半堆、满箱转冰箱，种子冷藏|P06 P15 M02|通过 · 双向计数 / storage_state|通过 · storage_state + architecture_checks|
|4 火龙果派|已接入|D dragonpie, pie_batch|kitchen.Pie / Start → pie_batch / dragonpie|1果3肉，实得派入冰箱，队友提前补料|P15 M02|通过 · 烹饪和储藏 / dragonpie|通过 · dragonpie + K + ownership_040|
|4 石果|已接入|D resources, stone_fruit, stone_pantry|stone.Limit / Strategy / Choose → stone_fruit|≤20补到40，按容量批量开、收、存|P05 P15 M02|通过 · 加工、竞争、装载 / stone_fruit + stone_session|通过 · stone_fruit + stone_session + ownership_040 + decision_changes_040|
|4 晾晒、蜂场、捕鸟、钓鱼与冰|已接入|resources, drying, bird_harvest, shore_fishing, crystal_ice|production.Select → crystal_ice / 各设施原版动作|挂取、蜂蜜、捕获、加工及实际入库，失效重查|P05 P15 M02|通过 · 晾晒和制冰 / drying_rack + storage_state，鸟与海钓条件 / sources_040，蜂箱路径按原工人审阅|通过 · drying_rack + storage_state + sources_040 + production_040 + home_foraging + decision_changes_040|
|4 换蛋与换金|已接入|D bird_trade/gold_trade/scout_pig_king, trade_routes|nutrition.Tree → HTN.Exchange / exchange.Survey / Payout → trade / trade_routes|肉扣除、地面蛋、拾蛋、交蛋、收金分开，断线不重交|P03 P14 M01 M03|通过 · 交易与条件 / trade_route + trade_search + planner_040 + M01|通过 · trade_route + trade_search + planner_040 + M01 + decision_changes_040|
|4 日常搬运和防盗|已接入|D gather/tidy_ground/store/recover_stolen|production.Local / maintenance.Survey → haul.Store / stolen|物堆合并、满包、物资被拿走按净增结算|P06 P15 M02|通过 · 库存与掉落 / storage_state + combat_group|通过 · storage_state + combat_group + ownership_040 + decision_changes_040 + darkness + U|
|4 背包、装备与查看|已接入|D equip_backpack, pack, widgets/wicker_pack_panel|command_collect → backpack.Wear / PauseForInspection|指定地面包换装、清旧包，多人查看暂停，最后一人离开续工|P15 M02|通过 · 槽位和检查 / resident_controls + control_swap|通过 · resident_controls + control_swap|
|5 风险、时限、来源与优先|部分接入，缺统一来源|robot/arbitration, decision, robot/tasks|Goals.For / Scope → Tasks.Authority → arbitration.Resolve|低库存不能独立开工，插单和急救后先续单|P09–13 M01 M03|通过 · 指令和收益分离 / P + sources_040|通过 · P + sources_040 + domains_040 + planner_040|
|6 等待基地、准备、执行|已接入|task_state.Begin/BeginStep, robot/actuator|planning.Sequence → schedule.Next → actuator|动作超时、目标失效、重试换路，查回执|P13 M02|通过 · 状态机与拒绝处理 / core + task_handoff + chore_sequence|通过 · core + task_handoff + chore_sequence + task_catalog|
|6 中断、等待与读档|已接入|task_state.Park/Reconcile, survivor.OnLoad|Goals.Fast → task_state.Reconcile / survivor.OnLoad|重启后实体复核，箱满等事件，确认进度保留|P08 P13 M03|通过 · 中断、读档与恢复 / P + U + task_subject_reload|通过 · P + U + task_subject_reload|
|6 死亡及回家|已接入|ghost, ghost_search, D return_home|survival.Danger → ghost / ghost_search|查试金石、无人救援回家，无家等待|P15 M02|通过 · 复活和回家 / ghost_state + ritual_visuals|通过 · ghost_state + ritual_visuals|
|7 隔离、长尾、性能|旧版需本版重新核验|playtest/launch.py, performance, recorder|playtest/launch.py → performance / recorder|重连、饥饿占锅、追击撤退、重复交互、帧耗时内存|M01–03|通过 · 独立本地世界与性能 / U + observer_guard + test_save_clone|通过 · U + observer_guard + test_save_clone|
|8 本地入口和参考模组|部分接入，外部模组需独立环境|modmain, test_home, autopause, update_notice|modmain → test_home / autopause / update_notice|隔离开关、暂停、更新提示、移箱与合堆兼容，客户端辅助非依赖|P04 P15 M02|通过 · 暂停和版本提示 / autopause_native + update_notice，未捆绑外部模组|通过 · autopause_native + update_notice|
|9 条件、动作、结果与原因|部分接入|history, robot/learning, experience|proposal.Submitted / Result → estimates.Record|失败、中断、队友代交、完整成功分别估计|P09 P13 M03|通过 · 实际事件分类 / M01 + task_feedback + planner_040|通过 · M01 + task_feedback + planner_040 + U|
|9 路程、风险和冷启动|部分接入|work_travel, trade_routes, experience|atlas.RouteMap → proposal.Solve → estimates.Cost / encounter.Cost → goap.Resume|搬家失效、开关、回退和持久化，估计仅排序|P09 P12 M01 M03|通过 · 回退、持久化和风险 / U + work_travel + robot_kernel|通过 · U + work_travel + robot_kernel + planner_040 + decision_changes_040|
|9 季节收益、长期照明与菜品经验|部分接入，长期策略后续|history, robot/learning|history → learning / estimates.Predict|区分样本和规则，检查已有农收、耗光与用时指标|P09 M03，扩展 P31|通过 · 原有成本指标 / farm_learning + work_travel + light_control，新增策略另列|通过 · farm_learning + work_travel + light_control|
|补充 三条长期目标|缺失，本版不开发|仅索引|G01 后续范围|不得错误宣告首通或自行开主线|G01 P16–32 V01–06|后续范围，非旧功能|不计入迁移|

## 附魔书 / Guide

Q 为 quill_ui.Configure → Register。客户端 L 仅本地交互。H 须 guide_inventory.HeldBy，G 另需 aim 和原版 CASTAOE 通过 IsGround。I 为 player_orders.Issue，W 为 I → order_queue → D player_order → Orders.Work → command_*.Work。0.4 的 D 使用 Goals.For → Decision.Sequence → Schedule.Next → Machine.Consider，控制与避险使用同一仲裁的直达分支。W 任务中断后按 id 复核目标，只有 worker 结单才出队。图标未标扩展名时为游戏资源，轮盘复用 wickerbottom_folio_rim，书体、展开页及纸使用 images/inventoryimages 与 anim 内登记资源。旧入口与本版保留接口分列，内部计划由 P13–15 接入。

|编号|菜单 / 子操作|权限和参数|2cea625 入口|素材|回执、复核或失败场景|0.4 入口|本轮|历史 M02|验收路径|
|---|---|---|---|---|---|---|---|---|---|
|Q001|打开|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|右键展开|Q guide_animation / quill_target|沿用|通过 · guide_animation + guide_ground + C|通过 · guide_animation + guide_ground + C|
|Q002|合上|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|中途关闭倒放|Q guide_animation / quill_target|沿用|通过 · guide_animation + guide_ground + C|通过 · guide_animation + guide_ground + C|
|Q003|翻页|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|逐帧页码|Q guide_animation / quill_target|沿用|通过 · guide_animation + guide_ground + C|通过 · guide_animation + guide_ground + C|
|Q004|鼠标确认|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|左键一次提交|Q guide_animation / quill_target|沿用|通过 · quill_ground + S|通过 · quill_ground + S|
|Q005|鼠标取消|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|右键无订单|Q guide_animation / quill_target|沿用|通过 · quill_ground + S|通过 · quill_ground + S|
|Q006|手柄瞄准|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|预览与范围一致|Q guide_animation / quill_target|沿用|通过 · quill_ground 手柄输入|通过 · quill_ground|
|Q007|手柄确认|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|单次原版施法|Q guide_animation / quill_target|沿用|通过 · quill_ground 手柄输入|通过 · quill_ground|
|Q008|手柄取消|H|Q guide_animation / quill_target|wicker_command_book, wicker_guide_turn|无订单|Q guide_animation / quill_target|沿用|通过 · quill_ground 手柄输入|通过 · quill_ground|
|Q009|农务|L|Q farm_menu|dragonfruit.tex|子页，关闭后重开|Q farm_menu|沿用|通过 · quill_ground 菜单|通过 · quill_ground|
|Q010|采收这片作物 harvest|G x,z|W field|wickerbottom_harvest_twigs.tex|熟作物清空，巨大作物敲开收完|field.Select → field / giant_harvest|已接入|通过 · quill_ground 菜单|通过 · quill_ground + giant_harvest|
|Q011|做饭|L|Q cook_menu|meatballs.tex|子页，关闭后重开|Q cook_menu|沿用|通过 · quill_ground 菜单|通过 · quill_ground|
|Q012|照料皮弗娄牛|L|Q beefalo_menu|beef_bell.tex|子页，关闭后重开|Q beefalo_menu|沿用|通过 · quill_ground 菜单|通过 · quill_ground|
|Q013|粪肥|L|Q manure_menu|poop.tex|子页，关闭后重开|Q manure_menu|沿用|通过 · quill_ground 菜单|通过 · quill_ground|
|Q014|补充荧光果 bulbs|H 1–999|W chores|lightbulb.tex|冰箱净增，出洞补剩余|W chores → expedition.Surface / Portal / Lamps / Leg → light_fuel / bulb_expedition|已接入|通过 · X + light_fuel|通过 · X + light_fuel + domains_040 + ownership_040|
|Q015|开采、砍伐和挖掘|L|Q axe_menu|axe.tex|子页，关闭后重开|Q axe_menu|沿用|通过 · quill_ground + C + B|通过 · quill_ground + C + B|
|Q016|战斗|L|Q battle_menu|spear.tex|子页，关闭后重开|Q battle_menu|沿用|通过 · quill_ground + C + B|通过 · quill_ground + C + B|
|Q017|读书|L|Q read_menu|book_silviculture.tex|子页，关闭后重开|Q read_menu|沿用|通过 · quill_ground + C + B|通过 · quill_ground + C + B|
|Q018|查看或撤回指令|L|Q manage_menu|papyrus.tex|子页，关闭后重开|Q manage_menu|沿用|通过 · quill_ground + C + B|通过 · quill_ground + C + B|
|Q019|查看当前指令和进度 status|H|I status|wicker_order_lens.tex|进度、排队、身体和估时|I status|沿用|通过 · player_orders + P|通过 · player_orders + P|
|Q020|撤回当前指令 cancel|H|I cancel|close.tex|撤当前，收尾不中断已结算动作|I cancel|沿用|通过 · player_orders + P|通过 · player_orders + P|
|Q021|走到指定地点 move|G x,z|I move|cane.tex|抵达并扩家，阻路改道或用船|I move → expedition.Journey → boat_trip|沿用|通过 · player_orders + quill_ground|通过 · player_orders + quill_ground + decision_changes_040|
|Q022|待机：到指定地点等候 standby|G x,z|I standby|tent.tex|原点待机，抢险后返回|I standby|沿用|通过 · resident_controls + architecture_checks|通过 · resident_controls + architecture_checks|
|Q023|召唤奶奶 online|H|I online|lifeinjector.tex|唯一角色上线，保留进度|I online|沿用|通过 · resident_controls + quill_ground|通过 · resident_controls + quill_ground|
|Q024|到指定地点下线 offline|G x,z|I offline|bedroll_straw.tex|到点才掉物，途中可撤|I offline|沿用|通过 · resident_controls + quill_ground|通过 · resident_controls + quill_ground|
|Q025|在地图上选目的地，让她过去 map_move|H x,z|I map_move|compass.tex|点陆地转 move，跨海查桨船|I map_move → expedition.Journey → boat_trip|已接入|通过 · quill_ground + map_pick|通过 · quill_ground + map_pick + ownership_040 + decision_changes_040|
|Q026|交换控制权：你操控奶奶，她操控你的角色 swap|H|I swap|waxwelljournal.tex|身体和物品互换，指南随人，鬼魂拒绝|I swap|沿用|通过 · control_swap|通过 · control_swap|
|Q027|把这里也当作家来维护 home_area|G x,z|I home_area|homesign.tex|标一格，读档保留|I home_area|沿用|通过 · home_marks|通过 · home_marks|
|Q028|以后干活和走路都避开这里 avoid_area|G x,z|I avoid_area|trap_teeth.tex|绕开一格，强制移动例外|I avoid_area|沿用|通过 · keepout|通过 · keepout|
|Q029|收纳并整理这里的物品 collect|G x,z|W collect|backpack.tex|查地面与箱，背包换装，留陷阱|W collect → schedule.Site → backpack.Wear / haul.Store|已接入|通过 · collect_recovery + quill_ground|通过 · collect_recovery + quill_ground|
|Q030|报告异常 report|H|I report|featherpencil.tex|本片保存上下文，异片转发|I report|沿用|通过 · R + recorder|通过 · R + recorder|
|Q031|跟随：跟着你走，你打什么她帮着打 follow|H|I follow|torch.tex|六格追随，协战再跟上|I follow|沿用|通过 · combat_assist + quill_ground|通过 · combat_assist + quill_ground|
|Q032|备战 battle|H|W chores|spear.tex|装备复查|W chores → equipment.Choose → village_gear|已接入|通过 · B + combat_hunt + battle_order|通过 · B + combat_hunt + battle_order|
|Q033|坚守阵地 hold|G x,z|I hold|wall_stone_item.tex|地皮中心反击再回防|I hold|沿用|通过 · B + combat_hunt + battle_order|通过 · B + combat_hunt + battle_order|
|Q034|讨伐 hunt|G x,z|W hunt|spear_wathgrithr.tex|仅清目标地皮，保护亮茄除外|W hunt → proposal.Select → combat.Work|已接入|通过 · B + combat_hunt + battle_order|通过 · B + combat_hunt + battle_order|
|Q035|锄这片田 till|G x,z|W landwork|golden_farm_hoe.tex|剩余可锄点为空|W landwork → field.Till → farm.Hoe|已接入|通过 · quill_field + quill_ground|通过 · quill_field + quill_ground|
|Q036|给这片作物浇水 water|G x,z|W field|wateringcan.tex|查湿度，空壶换岸取水|field.Select / Refill → farm_water|已接入|通过 · quill_field + quill_ground|通过 · quill_field + quill_ground|
|Q037|在这片田播种 plant|G x,z|W field|dragonfruit_seeds.tex|先包后家，余种归冰箱|field.Plant → farm|已接入|通过 · quill_field + quill_ground|通过 · quill_field + quill_ground + ownership_040|
|Q038|照料这片作物 tend|G x,z|W field|friendlyfruitfly.png|可照料标记消失|field.Select → farm|已接入|通过 · C + quill_field|通过 · C + quill_field|
|Q039|开采矿物 mine|G x,z|W landwork|pickaxe.tex|矿物工作量和掉落|W landwork → worksite.Area → HTN.Tool → work / material|已接入|通过 · C + quill_field|通过 · C + quill_field|
|Q040|砍这片树 chop|G x,z|W landwork|axe.tex|伐、捡、铲、再捡|W landwork → worksite.Area → HTN.Tool → work / material|已接入|通过 · C + quill_field|通过 · C + quill_field|
|Q041|挖掘 dig|G x,z|W landwork|shovel.tex|可挖目标与掉落|W landwork → worksite.Area → HTN.Tool → work / material|已接入|通过 · C + quill_field|通过 · C + quill_field|
|Q042|战牛 beefalo|H ornery|W chores|beefalo ornery|牛的倾向随牛存档|W chores → beefalo_training.Assign，后续 husbandry.Survey|已接入|通过 · beefalo_care + quill_ground|通过 · beefalo_care + quill_ground|
|Q043|行牛 beefalo|H rider|W chores|beefalo rider|牛的倾向随牛存档|W chores → beefalo_training.Assign，后续 husbandry.Survey|已接入|通过 · beefalo_care + quill_ground + C|通过 · beefalo_care + quill_ground + C|
|Q044|宠物牛 beefalo|H pudgy|W chores|beefalo pudgy|牛的倾向随牛存档|W chores → beefalo_training.Assign，后续 husbandry.Survey|已接入|通过 · beefalo_care + quill_ground|通过 · beefalo_care + quill_ground|
|Q045|普通牛 beefalo|H default|W chores|beefalo default|牛的倾向随牛存档|W chores → beefalo_training.Assign，后续 husbandry.Survey|已接入|通过 · beefalo_care + quill_ground|通过 · beefalo_care + quill_ground|
|Q046|自定义食谱 cook|H ticket|Q dishes|cookbook.tex|双菜单读写，票据匹配|Q dishes|沿用|通过 · cookbook_screen + quill_ground + command_cook|通过 · cookbook_screen + quill_ground + command_cook|
|Q047|按玩家的菜单做饭，用完多余的食材 cook_now|H|W cook|meatballs.tex|按序开锅、收菜、冷藏，无空锅等待，余料或指定原料不足时说明原因并结单|W cook → menu.Round → kitchen.Start / Settle → WithdrawMany / fill / collect / deliver|已接入|通过 · cookbook_screen + quill_ground + command_cook|通过 · cookbook_screen + quill_ground + command_cook + K + architecture_checks + ownership_040 + decision_changes_040|
|Q048|喂疯猪换便便 manure|H 近身物堆和数量|W chores|pigman|交饵、换肥、返仓查账|W chores → manure.Batch / Road / Trip / Pack / Payment → pig_village|已接入|通过 · quill_ground + pig_village|通过 · quill_ground + pig_village + ownership_040 + decision_changes_040|
|Q049|去草原捡便便 pasture_manure|H|W manure|beefalo|草原实收并入库|W manure → manure.Pasture → pasture|已接入|通过 · pasture_state + player_orders|通过 · pasture_state + player_orders|
|Q050|给这片农田或植株施肥 fertilize|G x,z|W manure|fertilizer.tex|农田下一阶段缺口|W manure → field.Select / Dose → farm_nutrients.Apply|已接入|通过 · C + command_fertilize|通过 · C + command_fertilize|
|Q051|读书 tentacles|G x,z,book|W field → books.Order|book_tentacles|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q052|读书 birds|G x,z,book|W field → books.Order|book_birds|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q053|读书 brimstone|G x,z,book|W field → books.Order|book_brimstone|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q054|读书 sleep|G x,z,book|W field → books.Order|book_sleep|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q055|读书 gardening|G x,z,book|W field → books.Order|book_gardening|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q056|读书 horticulture|G x,z,book|W field → books.Order|book_horticulture|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q057|读书 horticulture_upgraded|G x,z,book|W field → books.Order|book_horticulture_upgraded|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q058|读书 silviculture|G x,z,book|W field → books.Order|book_silviculture|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q059|读书 fish|G x,z,book|W field → books.Order|book_fish|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q060|读书 fire|G x,z,book|W field → books.Order|book_fire|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q061|读书 web|G x,z,book|W field → books.Order|book_web|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · C 原生读书后归架 + quill_ground|通过 · C + quill_ground|
|Q062|读书 temperature|G x,z,book|W field → books.Order|book_temperature|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q063|读书 light|G x,z,book|W field → books.Order|book_light|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q064|读书 light_upgraded|G x,z,book|W field → books.Order|book_light_upgraded|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q065|读书 rain|G x,z,book|W field → books.Order|book_rain|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q066|读书 moon|G x,z,book|W field → books.Order|book_moon|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q067|读书 bees|G x,z,book|W field → books.Order|book_bees|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q068|读书 research_station|G x,z,book|W field → books.Order|book_research_station|按目录半径复核耐久、理智、归架，缺书申请制作|reading.Select / Return → books.Order|已接入|通过 · quill_ground 目录、范围与读书参数 + books_state|通过 · quill_ground + books_state|
|Q069|范围 till|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q070|范围 water|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q071|范围 plant|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q072|范围 tend|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q073|范围 harvest|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q074|范围 chop|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q075|范围 mine|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q076|范围 dig|房主 1–8|modinfo → command_area|reticuleaoe_1d2_12|默认4，指示圈与实际边界一致|modinfo → command_area|沿用|通过 · quill_ground 原生圈选与独立配置|通过 · quill_ground|
|Q077|解除待机|H|end_standby|tent|标记清除|end_standby|沿用|通过 · quill_ground + combat_assist + B|通过 · quill_ground + combat_assist + B|
|Q078|停止跟随|H|end_follow|torch|清跟随者|end_follow|沿用|通过 · quill_ground + combat_assist + B|通过 · quill_ground + combat_assist + B|
|Q079|解除坚守|H|cancel|close|无候补时清防区|cancel|沿用|通过 · quill_ground + combat_assist + B|通过 · quill_ground + combat_assist + B|
|Q080|撤最新候补|H|cancel|close|收尾时第二次撤尾|cancel|沿用|通过 · player_orders + architecture_checks|通过 · player_orders + architecture_checks|
|Q081|候补|H|order_queue|papyrus|FIFO 六项，第七拒绝且不扣饵|order_queue|沿用|通过 · player_orders + architecture_checks|通过 · player_orders + architecture_checks|
|Q082|换人|H|order_queue|papyrus|清原候补，原单收尾新单接替|order_queue|沿用|通过 · player_orders + architecture_checks|通过 · player_orders + architecture_checks|
|Q083|换回|H|swap|waxwelljournal|仅原发起者，断线自动还原|swap|沿用|通过 · control_swap|通过 · control_swap|
|Q084|撤维护区|G|home_area|homesign|重复标记清除|home_area|沿用|通过 · home_marks|通过 · home_marks|
|Q085|撤避开区|G|avoid_area|trap_teeth|重复标记清除|avoid_area|沿用|通过 · keepout|通过 · keepout|
|Q086|地图拖动|H|map_pick|compass|只平移|map_pick|沿用|通过 · map_pick|通过 · map_pick|
|Q087|地图取消|H|map_pick|compass|Esc 不发单|map_pick|沿用|通过 · map_pick|通过 · map_pick|
|Q088|野外施肥|G|command_fertilize|fertilizer|贫瘠标记清除或明示无肥|field.Select → command_fertilize|已接入|通过 · command_fertilize|通过 · command_fertilize|
|Q089|选饵|H|supplies|pigman|仅本人可交付素饵|supplies|沿用|通过 · pig_bait + quill_ground|通过 · pig_bait + quill_ground|
|Q090|遣散鼠标|H|quill_dismiss|wicker_command_book|近身 Ctrl 右键，包内物品仍在包里|quill_dismiss|沿用|通过 · quill_dismiss|通过 · quill_dismiss|
|Q091|遣散手柄|H|quill_dismiss|wicker_command_book|对奶奶使用，交换中拒绝|quill_dismiss|沿用|通过 · quill_dismiss|通过 · quill_dismiss|
|Q092|重新召唤|召唤纸|shard_travel|wicker_summoning_papyrus|旧队列清除，附近保留家园标记|shard_travel|沿用|通过 · guide_singleton + ritual_visuals|通过 · guide_singleton + ritual_visuals|
|Q093|玩家菜单|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|按序保留|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · personal_menu + quill_ground|通过 · personal_menu + quill_ground|
|Q094|奶奶菜单|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|空列表自由选餐|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · personal_menu + quill_ground|通过 · personal_menu + quill_ground|
|Q095|全部|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|取消筛选|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q096|收藏|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|按玩家本机持久化|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q097|饱食|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|≥60|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q098|生命|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|≥20|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q099|理智|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|≥15|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q100|星标|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|再点取消|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q101|添加|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|同菜可进两表|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q102|移除|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|右侧叉或手柄 A|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q103|上移|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|手柄 Y 或箭头|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q104|下移|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|序号重排|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen|通过 · cookbook_screen|
|Q105|打开配料|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|锅钮或 X|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · dish_pins + command_dish_picker|通过 · dish_pins + command_dish_picker|
|Q106|部分指定|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|缺料显示差额|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · dish_pins + command_dish_picker|通过 · dish_pins + command_dish_picker|
|Q107|四样指定|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|错菜禁止完成保存和切换|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · dish_pins + command_dish_picker|通过 · dish_pins + command_dish_picker|
|Q108|清除指定|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|恢复自由补料|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · dish_pins + command_dish_picker|通过 · dish_pins + command_dish_picker|
|Q109|保存|H|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|复核 ticket，保留两表|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen + personal_menu|通过 · cookbook_screen + personal_menu|
|Q110|冲突合并|H|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|另一玩家更新后复核|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen + personal_menu|通过 · cookbook_screen + personal_menu|
|Q111|放弃|L|screens/wicker_order_cookbook + Q cookbook_submit|cookbook|未保存再次关闭|screens/wicker_order_cookbook + Q cookbook_submit|沿用|通过 · cookbook_screen + personal_menu|通过 · cookbook_screen + personal_menu|
|Q112|制作许可 1|同片公共聊天|craft_permission|聊天|永久允许|craft_permission|沿用|通过 · craft_permission + command_cook|通过 · craft_permission + command_cook|
|Q113|制作许可 2|同片公共聊天|craft_permission|聊天|仅一次|craft_permission|沿用|通过 · craft_permission + command_cook|通过 · craft_permission + command_cook|
|Q114|制作许可 3|同片公共聊天|craft_permission|聊天|持久禁止|craft_permission|沿用|通过 · craft_permission + command_cook|通过 · craft_permission + command_cook|
|Q115|制作许可 超时|同片公共聊天|craft_permission|聊天|60秒后次日或新单重问|craft_permission|沿用|通过 · craft_permission + command_cook|通过 · craft_permission + command_cook|
|Q116|制作许可 烹饪和烤食|同片公共聊天|craft_permission|聊天|免审批|craft_permission|沿用|通过 · craft_permission + command_cook|通过 · craft_permission + command_cook|
|Q117|背包 打开|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q118|背包 取出|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q119|背包 放入|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q120|背包 堆叠|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q121|背包 交换|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q122|背包 Shift 整组|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q123|背包 装备互换|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q124|背包 背包转移|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|
|Q125|背包 远离或断线关闭|近身玩家|pack / wicker_pack_panel|原版格子|实际槽位，最后查看者关闭后恢复|pack / wicker_pack_panel|沿用|通过 · resident_controls|通过 · resident_controls|

## 新版入口与中断复核 / Migration paths

所有 D 行在同一个服务器决策周期内读 Observation.Build。Goals.For 在计算出行补给前拒绝无来源选项。只有通过 Tasks.DuringGuide、Machine.Available 及原版风险准入的工作参加实际执行。Schedule.Next 复核调度资格，各领域按目标和前提比较成本。近身战斗、紧急避险和直接控制保留短路径。没有动作时按工人的信号等待，原版提交后的有效 token 交给 Actuator.UpdateStep。

|覆盖行|0.4 新入口|保留的执行者和中断依据|
|---|---|---|
|Q001–009、011–013、015–018、019–028、030–031、033、069–087、089–092|保留 Q、I，robot/goals.Authority / Fast 和 arbitration.Resolve|UI、权限和队列仍归原模块。移动、跟随、待机、坚守及拒绝不经过耗时竞争。控制切换按绑定和队首重查|
|Q010、014、029、032、034–045、048–068、088|W 由 Tasks.Authority 和仲裁准入。各行所列规划器提交下一步，接战后使用战斗短路径|候补和取消仍由 Orders.Work 收尾，标点、范围、交付计数与耐久重读。选书用 books.Order，book_order 只检查制作许可|
|Q046–047、093–116|保留 Q 菜单协议和输入，用户开工走 W → command_cook，内含批量取料、并行开锅和 pot_receipt|保留原配方竞争、偏好、固定食材、储备、审批和锅据；被拿走的食物不计成功|
|Q117–125|pack、pack_panel → Brain.PauseForInspection|多人查看暂停，关闭重查库存和 pending token|
|手册 1–3、6–8|Survivor.Attach、atlas.Observe、World.Capture、Travel.UsePortal / Receive|保留唯一角色、读档引用、原版死亡、存储和原版行为。附加地图只传标量，不从坐标恢复实体|
|手册 4 采集、农务、照料、加工、交易、书、装备|planning.Rank 调用各领域规划，executive.Resources 区分 supply.Wood 和 production.Select|保留 D 所列各 worker 处理原动作。已确认目标复查，断料或目标消失后重新分配，已付出的猪饵、交易、读书、采伐和收纳按原记录收尾|
|手册 4 吃饭、照明、战斗、应急|encounter.Observe 区分附近与已交战，备料走 preparation，SelfMeal 走 nutrition|预留与菜谱限制在求解前校验，换蛋交给 trade.Work。已烧好的锅、在途交易和可直接使用的救命手段先复核|
|手册 5、9|proposal.Solve → htn.Expand → goap.Plan，actuator → proposal.Result|学习只改变成本。确认、干预和中断分列，预测和搜索节点不存盘|

## 已发现的文档差异 / Baseline differences

- 以 quill_ui 的命令表为准。撤退与治疗是自动应对，无独立轮盘键。普通播种先背包后家里，不要求玩家交种。
- 旧指南后半段称自动捡地面背包，backpack.Observe 只处理口袋和换包遗留物，地面包由 collect 指定。
- 固定配料短缺时，旧版 command_cook.Work 在无可行整锅时返回 failed 和缺额，指南描述为等待。M02 确认缺额和结单分支，保留旧行为。两处指南说明已更正。
- 只有八个 radius 设置，施肥另按固定范围，hold/hunt 按地皮。目录按 Prefabs 可用性过滤，不能把未装载的书记为已点选。
- 旧版默认库存阈值是技能参数。新版仅在玩家请求、已配置局部需求、现场需要或生存缺口内使用，新增主线不在本表验收范围。
