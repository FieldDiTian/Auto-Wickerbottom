# 0.3.28 → 0.4.0 决策归属 / Decision ownership

基线为 `2cea625`。本表仅记录源码检查。方法、权限、素材、旧入口和针对性用例见[逐项矩阵](requirements_matrix.md)。本轮结果见[同任务复核](methods_040.md)。
This source index does not certify execution. A worker must recheck its subject and native receipt after interruption. UI events, direct orders and emergency controllers keep their native paths.

## 手册和补充 / Manual

|编号|功能|复核决策或职责|正式路径|回执和恢复|
|---|---|---|---|---|
|01|1 自主控制和任务记录|任务来源、优先级和继续条件|observation.Build → planning.Rank / Sequence → actuator|零客户端自然执行，失败可追溯|
|02|2 原版实体、饥饿理智、温湿死亡|原版体征与危险反射|vitals → homeostasis → 原版组件事件|受伤、进食和死亡按组件变化，复活重读|
|03|2 原版动画与联机|动作执行、装备分流与回执|actuator.Submit / UpdateStep → driver|客户端目视移动、采集、重连网络身份|
|04|2 一纸一书配方与召唤|召唤条件、纸书与唯一实体|summoning → shard_travel.TrySummon|灵子分解器解锁，地面、火堆、龙鳞炉、装饰逐项看纸耗与特效，失败退还检查|
|05|2 双片唯一性与异常丢失|分片归属、移交与丢失补偿|guide_registry → shard_travel.MissingResident|离线、鬼魂、过洞仍占位，确认失联后才重召|
|06|2 书、区域及队列|持有人、权限、撤回与排队|player_orders.Issue → order_queue → Tasks.Authority|核实授权、选区和进度序列化|
|07|3 家园锚点|火堆锚点和位置记忆|hearth.SetHome → world.Capture / atlas.Observe|缺设施只做可行工作，迁家重读范围|
|08|3 储备及维护区|库存、用途预留及禁区|hearth → world.Spendable / Goals.Stock|箱子移走或玩家补足时重算，显式目标优先|
|09|3 移植与回收|区域、目标、工具和返仓|worksite.Area → HTN.Tool → haul.Store|挖丛、掉落和入库，留给玩家放置|
|10|4 现用配方、工具替代、中间件|配方、替代工具、原料分解和许可|knowledge.Recipes → fabrication.Choose → Knowledge.Craft / Place|先取后制，工具损坏或玩家递交后重查|
|11|4 烧焦树、木炭、树桩|烧树、斧头与树桩收尾|causes.Apply → production.Select / worksite.Timber|烧焦状态、实际砍伐与掉落，途中达标仍清场|
|12|4 农田清杂、锄播、缺水、照料|清杂、取种、锄播、补水路线|field.Select / Till / Plant / Refill → farm / farm_water|回田复查地块，水壶空、岸边有敌、队友代劳|
|13|4 养分与野外复苏|地块缺口、肥料剂量与野外目标|field.Dose / maintenance.Survey → farm_nutrients.Apply / resources.Work|肥料变化与下一阶段缺口，没肥料报告|
|14|4 应季与巨大化排布决策|普通与巨型方案、种类比例、照料和余季|cultivation.Layout → field.Select / Plant → crop_group|余季短、种子不足和缺水，查实际播种|
|15|4 采收与巨大作物|收获、破巨型和拾取|field.Select → giant_harvest.Work|相邻90秒，采、敲、收，换目标时保持归属|
|16|4 猪人、疯猪及草原|固定最近活猪，比较批量、携带、支付与回程|manure.Batch / Road / Trip / Pack / Payment / Pasture → pig_village / pasture|最近活跃猪、四肉、余饵、撤退与返仓实收，途中召回|
|17|4 书架、使用和借还|书、施法位置、借阅、还书与修复|reading.Survey / Select / Return → fabrication.Choose → book_craft / book_shelf|1.99等到2次，扣理智及次数后归还，读档不重读|
|18|4 资源书覆盖与收尾|覆盖、延迟生效及实收|reading.Select → book_harvest.Observe / Work → production.Gather / worksite.Timber|半径30复查株数，实长、捡木、铲桩再捡|
|19|4 回理智与装备冲突|食物、烤制与装备冲突|recovery.Choose → sanity / roasting|食物、熟绿蘑菇和帽子，照明防雨优先|
|20|4 牛喂养、刷毛、骑乘及圈门|牛只、目标、刷毛、喂食、骑乘与关门|husbandry.Survey / Feed → beefalo_care / beefalo_feed|蒸树枝缺货开锅，骑乘中断、饱食和驯化复核|
|21|4 水中木|浇灌或采摘与耗材|production.Select → watertree|施肥、采果，材料或目标改变重查|
|22|4 战斗备装与补给|备战装备、槽位与补给|equipment.Choose → village_gear|保留照明，检查身上、地面、库、制作，途中换装|
|23|4 单敌与群敌|敌群识别，近战时机走即时控制|encounter.Track / Observe → arbitration.Resolve → combat|猎犬、疯猪，原版命中与脱离后续工|
|24|4 池塘与亮茄|岸线、威胁与攻击窗口|encounter.Observe → field.Refill / combat_brightshade|换岸、避开不可达及受保护植株，打完再打水|
|25|4 协战、巨兽与撤退|指令选敌，遭遇和撤退走即时控制|Tasks.Authority → combat_assist / retreat → Goals.Fast|长途遇预警、援助持书人、撤到安全处再续单|
|26|4 装备维修、季装与手杖|修理对象、工具和装备来源|equipment.Choose → gear_repair / season_gear / walking_cane|缝补耐久及消耗，换工具不丢光，装备已修好则停|
|27|4 火、灯、燃料、夜长与矮星|照明手段、热源与燃料|preparation.Select / Fuel → survival / fire_fuel|实际亮度与燃料，天亮收灯，夜间短缺复核|
|28|4 雨、温度、避险|避雨、保温、降温与灭火器目标|preparation.Select / methods.Select / maintenance.Survey → summer / climate / rain / wetcold / flingomatic|换伞、温度回升、添燃料，环境安全后续单|
|29|4 自餐、野外与药品|可食成品、换蛋、配料、炉具和治疗|nutrition.Plan / Servings → provisions.Camp / production.Gather / recovery.Treatment|菜单顺序、保留玩家菜、烤食、危急进食及实际回血|
|30|4 四料竞争、价格与保留|原版竞争产品、指定食材、成本与分锅|knowledge.Cook → cook_solver.Options → menu.Round / nutrition.Plan|当前完整配方，竞争菜、两倍价、易腐优先、留种|
|31|4 备餐、残锅与成品|跨锅取料、装锅、残锅归还与结单|menu.Round / maintenance.Survey → kitchen.Start / Settle → pot_receipt / provisions.Pack|自有锅被占、撤离回来、菜被取走，查实物|
|32|4 盐盒和冷藏|保鲜目标、容器和有效期|haul.Preserve → food_storage / saltbox|生料优先盐盒，半堆、满箱转冰箱，种子冷藏|
|33|4 火龙果派|各锅的保鲜时限、开果缺口与配料|kitchen.Pie / Start → pie_batch / dragonpie|1果3肉，实得派入冰箱，队友提前补料|
|34|4 石果|整批上限、落地堆、取料与随机产出|stone.Limit / Strategy / Choose → stone_fruit|≤20补到40，按容量批量开、收、存|
|35|4 晾晒、蜂场、捕鸟、钓鱼与冰|设施、捕获物、鱼群、冰矿和装备|production.Select → crystal_ice / 各设施原版动作|挂取、蜂蜜、捕获、加工及实际入库，失效重查|
|36|4 换蛋与换金|换物、路线、付款与实收|nutrition.Tree → HTN.Exchange / exchange.Survey / Payout → trade / trade_routes|肉扣除、地面蛋、拾蛋、交蛋、收金分开，断线不重交|
|37|4 日常搬运和防盗|现场物品、存放目标与被盗标记|production.Local / maintenance.Survey → haul.Store / stolen|物堆合并、满包、物资被拿走按净增结算|
|38|4 背包、装备与查看|直接背包操作，暂停与释放|command_collect → backpack.Wear / PauseForInspection|指定地面包换装、清旧包，多人查看暂停，最后一人离开续工|
|39|5 风险、时限、来源与优先|仲裁优先级与来源复核|Goals.For / Scope → Tasks.Authority → arbitration.Resolve|低库存不能独立开工，插单和急救后先续单|
|40|6 等待基地、准备、执行|工人派发与抢占|planning.Sequence → schedule.Next → actuator|动作超时、目标失效、重试换路，查回执|
|41|6 中断、等待与读档|中断保存、醒来与恢复|Goals.Fast → task_state.Reconcile / survivor.OnLoad|重启后实体复核，箱满等事件，确认进度保留|
|42|6 死亡及回家|原版死亡流程、救援与复活反射|survival.Danger → ghost / ghost_search|查试金石、无人救援回家，无家等待|
|43|7 隔离、长尾、性能|隔离与诊断工具，不提交常规技能|playtest/launch.py → performance / recorder|重连、饥饿占锅、追击撤退、重复交互、帧耗时内存|
|44|8 本地入口和参考模组|注册和客户端辅助|modmain → test_home / autopause / update_notice|隔离开关、暂停、更新提示、移箱与合堆兼容，客户端辅助非依赖|
|45|9 条件、动作、结果与原因|动作回执对应学习样本|proposal.Submitted / Result → estimates.Record|失败、中断、队友代交、完整成功分别估计|
|46|9 路程、风险和冷启动|区域风险、可达性与行程成本|atlas.RouteMap → proposal.Solve → estimates.Cost / encounter.Cost → goap.Resume|搬家失效、开关、回退和持久化，估计仅排序|
|47|9 季节收益、长期照明与菜品经验|条件化历史收益估计|history → learning / estimates.Predict|区分样本和规则，检查已有农收、耗光与用时指标|

## 附魔书 / Guide

H、G 和各入口缩写沿用矩阵。操作先检查权限及参数。排队任务由 Tasks.Authority 重新核对订单身份，撤销后不得恢复。施法还要复核原书、点位与余次，等待世界效果再结算。

|编号|操作|权限和参数|正式路径|回执或失效条件|
|---|---|---|---|---|
|Q001|打开|H|Q guide_animation / quill_target|右键展开|
|Q002|合上|H|Q guide_animation / quill_target|中途关闭倒放|
|Q003|翻页|H|Q guide_animation / quill_target|逐帧页码|
|Q004|鼠标确认|H|Q guide_animation / quill_target|左键一次提交|
|Q005|鼠标取消|H|Q guide_animation / quill_target|右键无订单|
|Q006|手柄瞄准|H|Q guide_animation / quill_target|预览与范围一致|
|Q007|手柄确认|H|Q guide_animation / quill_target|单次原版施法|
|Q008|手柄取消|H|Q guide_animation / quill_target|无订单|
|Q009|农务|L|Q farm_menu|子页，关闭后重开|
|Q010|采收这片作物 harvest|G x,z|field.Select → field / giant_harvest|熟作物清空，巨大作物敲开收完|
|Q011|做饭|L|Q cook_menu|子页，关闭后重开|
|Q012|照料皮弗娄牛|L|Q beefalo_menu|子页，关闭后重开|
|Q013|粪肥|L|Q manure_menu|子页，关闭后重开|
|Q014|补充荧光果 bulbs|H 1–999|W chores → expedition.Surface / Portal / Lamps / Leg → light_fuel / bulb_expedition|冰箱净增，出洞补剩余|
|Q015|开采、砍伐和挖掘|L|Q axe_menu|子页，关闭后重开|
|Q016|战斗|L|Q battle_menu|子页，关闭后重开|
|Q017|读书|L|Q read_menu|子页，关闭后重开|
|Q018|查看或撤回指令|L|Q manage_menu|子页，关闭后重开|
|Q019|查看当前指令和进度 status|H|I status|进度、排队、身体和估时|
|Q020|撤回当前指令 cancel|H|I cancel|撤当前，收尾不中断已结算动作|
|Q021|走到指定地点 move|G x,z|I move → expedition.Journey → boat_trip|抵达并扩家，阻路改道或用船|
|Q022|待机：到指定地点等候 standby|G x,z|I standby|原点待机，抢险后返回|
|Q023|召唤奶奶 online|H|I online|唯一角色上线，保留进度|
|Q024|到指定地点下线 offline|G x,z|I offline|到点才掉物，途中可撤|
|Q025|在地图上选目的地，让她过去 map_move|H x,z|I map_move → expedition.Journey → boat_trip|点陆地转 move，跨海查桨船|
|Q026|交换控制权：你操控奶奶，她操控你的角色 swap|H|I swap|身体和物品互换，指南随人，鬼魂拒绝|
|Q027|把这里也当作家来维护 home_area|G x,z|I home_area|标一格，读档保留|
|Q028|以后干活和走路都避开这里 avoid_area|G x,z|I avoid_area|绕开一格，强制移动例外|
|Q029|收纳并整理这里的物品 collect|G x,z|W collect → schedule.Site → backpack.Wear / haul.Store|查地面与箱，背包换装，留陷阱|
|Q030|报告异常 report|H|I report|本片保存上下文，异片转发|
|Q031|跟随：跟着你走，你打什么她帮着打 follow|H|I follow|六格追随，协战再跟上|
|Q032|备战 battle|H|W chores → equipment.Choose → village_gear|装备复查|
|Q033|坚守阵地 hold|G x,z|I hold|地皮中心反击再回防|
|Q034|讨伐 hunt|G x,z|W hunt → proposal.Select → combat.Work|仅清目标地皮，保护亮茄除外|
|Q035|锄这片田 till|G x,z|W landwork → field.Till → farm.Hoe|剩余可锄点为空|
|Q036|给这片作物浇水 water|G x,z|field.Select / Refill → farm_water|查湿度，空壶换岸取水|
|Q037|在这片田播种 plant|G x,z|field.Plant → farm|先包后家，余种归冰箱|
|Q038|照料这片作物 tend|G x,z|field.Select → farm|可照料标记消失|
|Q039|开采矿物 mine|G x,z|W landwork → worksite.Area → HTN.Tool → work / material|矿物工作量和掉落|
|Q040|砍这片树 chop|G x,z|W landwork → worksite.Area → HTN.Tool → work / material|伐、捡、铲、再捡|
|Q041|挖掘 dig|G x,z|W landwork → worksite.Area → HTN.Tool → work / material|可挖目标与掉落|
|Q042|战牛 beefalo|H ornery|W chores → beefalo_training.Assign，后续 husbandry.Survey|牛的倾向随牛存档|
|Q043|行牛 beefalo|H rider|W chores → beefalo_training.Assign，后续 husbandry.Survey|牛的倾向随牛存档|
|Q044|宠物牛 beefalo|H pudgy|W chores → beefalo_training.Assign，后续 husbandry.Survey|牛的倾向随牛存档|
|Q045|普通牛 beefalo|H default|W chores → beefalo_training.Assign，后续 husbandry.Survey|牛的倾向随牛存档|
|Q046|自定义食谱 cook|H ticket|Q dishes|双菜单读写，票据匹配|
|Q047|按玩家的菜单做饭，用完多余的食材 cook_now|H|W cook → menu.Round → kitchen.Start / Settle → WithdrawMany / fill / collect / deliver|按序开锅、收菜、冷藏，无空锅等待，余料或指定原料不足时说明原因并结单|
|Q048|喂疯猪换便便 manure|H 近身物堆和数量|W chores → manure.Batch / Road / Trip / Pack / Payment → pig_village|交饵、换肥、返仓查账|
|Q049|去草原捡便便 pasture_manure|H|W manure → manure.Pasture → pasture|草原实收并入库|
|Q050|给这片农田或植株施肥 fertilize|G x,z|W manure → field.Select / Dose → farm_nutrients.Apply|农田下一阶段缺口|
|Q051|读书 tentacles|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q052|读书 birds|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q053|读书 brimstone|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q054|读书 sleep|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q055|读书 gardening|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q056|读书 horticulture|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q057|读书 horticulture_upgraded|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q058|读书 silviculture|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q059|读书 fish|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q060|读书 fire|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q061|读书 web|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q062|读书 temperature|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q063|读书 light|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q064|读书 light_upgraded|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q065|读书 rain|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q066|读书 moon|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q067|读书 bees|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q068|读书 research_station|G x,z,book|reading.Select / Return → books.Order|按目录半径复核耐久、理智、归架，缺书申请制作|
|Q069|范围 till|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q070|范围 water|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q071|范围 plant|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q072|范围 tend|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q073|范围 harvest|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q074|范围 chop|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q075|范围 mine|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q076|范围 dig|房主 1–8|modinfo → command_area|默认4，指示圈与实际边界一致|
|Q077|解除待机|H|end_standby|标记清除|
|Q078|停止跟随|H|end_follow|清跟随者|
|Q079|解除坚守|H|cancel|无候补时清防区|
|Q080|撤最新候补|H|cancel|收尾时第二次撤尾|
|Q081|候补|H|order_queue|FIFO 六项，第七拒绝且不扣饵|
|Q082|换人|H|order_queue|清原候补，原单收尾新单接替|
|Q083|换回|H|swap|仅原发起者，断线自动还原|
|Q084|撤维护区|G|home_area|重复标记清除|
|Q085|撤避开区|G|avoid_area|重复标记清除|
|Q086|地图拖动|H|map_pick|只平移|
|Q087|地图取消|H|map_pick|Esc 不发单|
|Q088|野外施肥|G|field.Select → command_fertilize|贫瘠标记清除或明示无肥|
|Q089|选饵|H|supplies|仅本人可交付素饵|
|Q090|遣散鼠标|H|quill_dismiss|近身 Ctrl 右键，包内物品仍在包里|
|Q091|遣散手柄|H|quill_dismiss|对奶奶使用，交换中拒绝|
|Q092|重新召唤|召唤纸|shard_travel|旧队列清除，附近保留家园标记|
|Q093|玩家菜单|L|screens/wicker_order_cookbook + Q cookbook_submit|按序保留|
|Q094|奶奶菜单|L|screens/wicker_order_cookbook + Q cookbook_submit|空列表自由选餐|
|Q095|全部|L|screens/wicker_order_cookbook + Q cookbook_submit|取消筛选|
|Q096|收藏|L|screens/wicker_order_cookbook + Q cookbook_submit|按玩家本机持久化|
|Q097|饱食|L|screens/wicker_order_cookbook + Q cookbook_submit|≥60|
|Q098|生命|L|screens/wicker_order_cookbook + Q cookbook_submit|≥20|
|Q099|理智|L|screens/wicker_order_cookbook + Q cookbook_submit|≥15|
|Q100|星标|L|screens/wicker_order_cookbook + Q cookbook_submit|再点取消|
|Q101|添加|L|screens/wicker_order_cookbook + Q cookbook_submit|同菜可进两表|
|Q102|移除|L|screens/wicker_order_cookbook + Q cookbook_submit|右侧叉或手柄 A|
|Q103|上移|L|screens/wicker_order_cookbook + Q cookbook_submit|手柄 Y 或箭头|
|Q104|下移|L|screens/wicker_order_cookbook + Q cookbook_submit|序号重排|
|Q105|打开配料|L|screens/wicker_order_cookbook + Q cookbook_submit|锅钮或 X|
|Q106|部分指定|L|screens/wicker_order_cookbook + Q cookbook_submit|缺料显示差额|
|Q107|四样指定|L|screens/wicker_order_cookbook + Q cookbook_submit|错菜禁止完成保存和切换|
|Q108|清除指定|L|screens/wicker_order_cookbook + Q cookbook_submit|恢复自由补料|
|Q109|保存|H|screens/wicker_order_cookbook + Q cookbook_submit|复核 ticket，保留两表|
|Q110|冲突合并|H|screens/wicker_order_cookbook + Q cookbook_submit|另一玩家更新后复核|
|Q111|放弃|L|screens/wicker_order_cookbook + Q cookbook_submit|未保存再次关闭|
|Q112|制作许可 1|同片公共聊天|craft_permission|永久允许|
|Q113|制作许可 2|同片公共聊天|craft_permission|仅一次|
|Q114|制作许可 3|同片公共聊天|craft_permission|持久禁止|
|Q115|制作许可 超时|同片公共聊天|craft_permission|60秒后次日或新单重问|
|Q116|制作许可 烹饪和烤食|同片公共聊天|craft_permission|免审批|
|Q117|背包 打开|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q118|背包 取出|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q119|背包 放入|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q120|背包 堆叠|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q121|背包 交换|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q122|背包 Shift 整组|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q123|背包 装备互换|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q124|背包 背包转移|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|
|Q125|背包 远离或断线关闭|近身玩家|pack / wicker_pack_panel|实际槽位，最后查看者关闭后恢复|

## 旧版逐文件清单 / Baseline files

编号指向上表的主要职责。相同与变更按文件内容计算。辅助模块可以保留，实际决策权按上面的调用链判断。

|基线路径|主项|与基线比较|
|---|---|---|
|[anim/wicker_command_book.zip](../../autonomous_wickerbottom/anim/wicker_command_book.zip)|06|相同|
|[anim/wicker_summoning_papyrus.zip](../../autonomous_wickerbottom/anim/wicker_summoning_papyrus.zip)|04|相同|
|[images/inventoryimages/wicker_command_book.tex](../../autonomous_wickerbottom/images/inventoryimages/wicker_command_book.tex)|06|相同|
|[images/inventoryimages/wicker_command_book.xml](../../autonomous_wickerbottom/images/inventoryimages/wicker_command_book.xml)|06|相同|
|[images/inventoryimages/wicker_guide_turn.tex](../../autonomous_wickerbottom/images/inventoryimages/wicker_guide_turn.tex)|06|相同|
|[images/inventoryimages/wicker_guide_turn.xml](../../autonomous_wickerbottom/images/inventoryimages/wicker_guide_turn.xml)|06|相同|
|[images/inventoryimages/wicker_summoning_papyrus.tex](../../autonomous_wickerbottom/images/inventoryimages/wicker_summoning_papyrus.tex)|04|相同|
|[images/inventoryimages/wicker_summoning_papyrus.xml](../../autonomous_wickerbottom/images/inventoryimages/wicker_summoning_papyrus.xml)|04|相同|
|[images/wicker_order_lens.tex](../../autonomous_wickerbottom/images/wicker_order_lens.tex)|06|相同|
|[images/wicker_order_lens.xml](../../autonomous_wickerbottom/images/wicker_order_lens.xml)|06|相同|
|[images/wickerbottom_folio_rim.tex](../../autonomous_wickerbottom/images/wickerbottom_folio_rim.tex)|06|相同|
|[images/wickerbottom_folio_rim.xml](../../autonomous_wickerbottom/images/wickerbottom_folio_rim.xml)|06|相同|
|[modinfo.lua](../../autonomous_wickerbottom/modinfo.lua)|44|变更|
|[modmain.lua](../../autonomous_wickerbottom/modmain.lua)|44|相同|
|[scripts/components/wicker_beefalo_training.lua](../../autonomous_wickerbottom/scripts/components/wicker_beefalo_training.lua)|20|相同|
|[scripts/components/wicker_experience.lua](../../autonomous_wickerbottom/scripts/components/wicker_experience.lua)|45|相同|
|[scripts/components/wicker_guide_registry.lua](../../autonomous_wickerbottom/scripts/components/wicker_guide_registry.lua)|05|相同|
|[scripts/components/wicker_harvest_drop.lua](../../autonomous_wickerbottom/scripts/components/wicker_harvest_drop.lua)|15|相同|
|[scripts/components/wicker_hearth.lua](../../autonomous_wickerbottom/scripts/components/wicker_hearth.lua)|07|相同|
|[scripts/components/wicker_paper_decoration.lua](../../autonomous_wickerbottom/scripts/components/wicker_paper_decoration.lua)|04|相同|
|[scripts/components/wicker_papyrus.lua](../../autonomous_wickerbottom/scripts/components/wicker_papyrus.lua)|04|相同|
|[scripts/components/wicker_pot_receipt.lua](../../autonomous_wickerbottom/scripts/components/wicker_pot_receipt.lua)|31|相同|
|[scripts/components/wicker_shard_travel.lua](../../autonomous_wickerbottom/scripts/components/wicker_shard_travel.lua)|05|变更|
|[scripts/components/wicker_survivor.lua](../../autonomous_wickerbottom/scripts/components/wicker_survivor.lua)|41|变更|
|[scripts/components/wicker_test_site.lua](../../autonomous_wickerbottom/scripts/components/wicker_test_site.lua)|43|相同|
|[scripts/prefabs/wicker_singularity.lua](../../autonomous_wickerbottom/scripts/prefabs/wicker_singularity.lua)|04|相同|
|[scripts/robot/actuator.lua](../../autonomous_wickerbottom/scripts/robot/actuator.lua)|03|变更|
|[scripts/robot/arbitration.lua](../../autonomous_wickerbottom/scripts/robot/arbitration.lua)|39|相同|
|[scripts/robot/effects.lua](../../autonomous_wickerbottom/scripts/robot/effects.lua)|03|相同|
|[scripts/robot/governor.lua](../../autonomous_wickerbottom/scripts/robot/governor.lua)|01|相同|
|[scripts/robot/homeostasis.lua](../../autonomous_wickerbottom/scripts/robot/homeostasis.lua)|02|变更|
|[scripts/robot/kernel.lua](../../autonomous_wickerbottom/scripts/robot/kernel.lua)|01|相同|
|[scripts/robot/learning.lua](../../autonomous_wickerbottom/scripts/robot/learning.lua)|45|相同|
|[scripts/robot/observation.lua](../../autonomous_wickerbottom/scripts/robot/observation.lua)|01|变更|
|[scripts/robot/perception.lua](../../autonomous_wickerbottom/scripts/robot/perception.lua)|01|相同|
|[scripts/robot/planning.lua](../../autonomous_wickerbottom/scripts/robot/planning.lua)|01|变更|
|[scripts/robot/task_inputs.lua](../../autonomous_wickerbottom/scripts/robot/task_inputs.lua)|41|相同|
|[scripts/robot/tasks.lua](../../autonomous_wickerbottom/scripts/robot/tasks.lua)|40|变更|
|[scripts/robot/vitals.lua](../../autonomous_wickerbottom/scripts/robot/vitals.lua)|02|相同|
|[scripts/screens/wicker_order_cookbook.lua](../../autonomous_wickerbottom/scripts/screens/wicker_order_cookbook.lua)|30|相同|
|[scripts/wicker_activity.lua](../../autonomous_wickerbottom/scripts/wicker_activity.lua)|01|相同|
|[scripts/wicker_amulet.lua](../../autonomous_wickerbottom/scripts/wicker_amulet.lua)|02|相同|
|[scripts/wicker_approach.lua](../../autonomous_wickerbottom/scripts/wicker_approach.lua)|03|相同|
|[scripts/wicker_autopause.lua](../../autonomous_wickerbottom/scripts/wicker_autopause.lua)|44|相同|
|[scripts/wicker_backpack.lua](../../autonomous_wickerbottom/scripts/wicker_backpack.lua)|38|相同|
|[scripts/wicker_beefalo_care.lua](../../autonomous_wickerbottom/scripts/wicker_beefalo_care.lua)|20|变更|
|[scripts/wicker_beefalo_feed.lua](../../autonomous_wickerbottom/scripts/wicker_beefalo_feed.lua)|20|变更|
|[scripts/wicker_beefalo_home.lua](../../autonomous_wickerbottom/scripts/wicker_beefalo_home.lua)|20|相同|
|[scripts/wicker_beefalo_pen.lua](../../autonomous_wickerbottom/scripts/wicker_beefalo_pen.lua)|20|变更|
|[scripts/wicker_beefalo_training.lua](../../autonomous_wickerbottom/scripts/wicker_beefalo_training.lua)|20|变更|
|[scripts/wicker_bird_harvest.lua](../../autonomous_wickerbottom/scripts/wicker_bird_harvest.lua)|35|变更|
|[scripts/wicker_boat_trip.lua](../../autonomous_wickerbottom/scripts/wicker_boat_trip.lua)|Q025|变更|
|[scripts/wicker_book_catalog.lua](../../autonomous_wickerbottom/scripts/wicker_book_catalog.lua)|17|相同|
|[scripts/wicker_book_craft.lua](../../autonomous_wickerbottom/scripts/wicker_book_craft.lua)|17|变更|
|[scripts/wicker_book_growth.lua](../../autonomous_wickerbottom/scripts/wicker_book_growth.lua)|18|相同|
|[scripts/wicker_book_harvest.lua](../../autonomous_wickerbottom/scripts/wicker_book_harvest.lua)|18|变更|
|[scripts/wicker_book_lending.lua](../../autonomous_wickerbottom/scripts/wicker_book_lending.lua)|17|相同|
|[scripts/wicker_book_order.lua](../../autonomous_wickerbottom/scripts/wicker_book_order.lua)|17|相同|
|[scripts/wicker_book_shelf.lua](../../autonomous_wickerbottom/scripts/wicker_book_shelf.lua)|17|变更|
|[scripts/wicker_books.lua](../../autonomous_wickerbottom/scripts/wicker_books.lua)|17|变更|
|[scripts/wicker_brain.lua](../../autonomous_wickerbottom/scripts/wicker_brain.lua)|01|变更|
|[scripts/wicker_brightshade.lua](../../autonomous_wickerbottom/scripts/wicker_brightshade.lua)|24|相同|
|[scripts/wicker_brightshade_access.lua](../../autonomous_wickerbottom/scripts/wicker_brightshade_access.lua)|24|相同|
|[scripts/wicker_bulb_expedition.lua](../../autonomous_wickerbottom/scripts/wicker_bulb_expedition.lua)|Q014|变更|
|[scripts/wicker_buzzard_guard.lua](../../autonomous_wickerbottom/scripts/wicker_buzzard_guard.lua)|37|相同|
|[scripts/wicker_camp_stock.lua](../../autonomous_wickerbottom/scripts/wicker_camp_stock.lua)|08|相同|
|[scripts/wicker_climate.lua](../../autonomous_wickerbottom/scripts/wicker_climate.lua)|28|变更|
|[scripts/wicker_combat.lua](../../autonomous_wickerbottom/scripts/wicker_combat.lua)|23|相同|
|[scripts/wicker_combat_assist.lua](../../autonomous_wickerbottom/scripts/wicker_combat_assist.lua)|25|相同|
|[scripts/wicker_combat_brightshade.lua](../../autonomous_wickerbottom/scripts/wicker_combat_brightshade.lua)|24|相同|
|[scripts/wicker_combat_duel.lua](../../autonomous_wickerbottom/scripts/wicker_combat_duel.lua)|23|相同|
|[scripts/wicker_combat_gear.lua](../../autonomous_wickerbottom/scripts/wicker_combat_gear.lua)|22|相同|
|[scripts/wicker_combat_group.lua](../../autonomous_wickerbottom/scripts/wicker_combat_group.lua)|23|相同|
|[scripts/wicker_combat_movement.lua](../../autonomous_wickerbottom/scripts/wicker_combat_movement.lua)|23|相同|
|[scripts/wicker_combat_profiles.lua](../../autonomous_wickerbottom/scripts/wicker_combat_profiles.lua)|23|相同|
|[scripts/wicker_combat_response.lua](../../autonomous_wickerbottom/scripts/wicker_combat_response.lua)|23|相同|
|[scripts/wicker_combat_targets.lua](../../autonomous_wickerbottom/scripts/wicker_combat_targets.lua)|23|相同|
|[scripts/wicker_combat_timing.lua](../../autonomous_wickerbottom/scripts/wicker_combat_timing.lua)|23|相同|
|[scripts/wicker_command_area.lua](../../autonomous_wickerbottom/scripts/wicker_command_area.lua)|06|相同|
|[scripts/wicker_command_chores.lua](../../autonomous_wickerbottom/scripts/wicker_command_chores.lua)|16|变更|
|[scripts/wicker_command_collect.lua](../../autonomous_wickerbottom/scripts/wicker_command_collect.lua)|37|变更|
|[scripts/wicker_command_cook.lua](../../autonomous_wickerbottom/scripts/wicker_command_cook.lua)|31|变更|
|[scripts/wicker_command_fertilize.lua](../../autonomous_wickerbottom/scripts/wicker_command_fertilize.lua)|13|变更|
|[scripts/wicker_command_field.lua](../../autonomous_wickerbottom/scripts/wicker_command_field.lua)|12|变更|
|[scripts/wicker_command_hunt.lua](../../autonomous_wickerbottom/scripts/wicker_command_hunt.lua)|25|变更|
|[scripts/wicker_command_landwork.lua](../../autonomous_wickerbottom/scripts/wicker_command_landwork.lua)|09|变更|
|[scripts/wicker_command_manure.lua](../../autonomous_wickerbottom/scripts/wicker_command_manure.lua)|16|变更|
|[scripts/wicker_command_recipes.lua](../../autonomous_wickerbottom/scripts/wicker_command_recipes.lua)|30|相同|
|[scripts/wicker_control_swap.lua](../../autonomous_wickerbottom/scripts/wicker_control_swap.lua)|40|相同|
|[scripts/wicker_cook_job.lua](../../autonomous_wickerbottom/scripts/wicker_cook_job.lua)|31|相同|
|[scripts/wicker_cook_solver.lua](../../autonomous_wickerbottom/scripts/wicker_cook_solver.lua)|30|变更|
|[scripts/wicker_cooking.lua](../../autonomous_wickerbottom/scripts/wicker_cooking.lua)|31|变更|
|[scripts/wicker_craft_permission.lua](../../autonomous_wickerbottom/scripts/wicker_craft_permission.lua)|10|变更|
|[scripts/wicker_crop_group.lua](../../autonomous_wickerbottom/scripts/wicker_crop_group.lua)|14|相同|
|[scripts/wicker_crop_pick.lua](../../autonomous_wickerbottom/scripts/wicker_crop_pick.lua)|15|相同|
|[scripts/wicker_crystal_ice.lua](../../autonomous_wickerbottom/scripts/wicker_crystal_ice.lua)|35|变更|
|[scripts/wicker_dark.lua](../../autonomous_wickerbottom/scripts/wicker_dark.lua)|27|变更|
|[scripts/wicker_debug_log.lua](../../autonomous_wickerbottom/scripts/wicker_debug_log.lua)|43|相同|
|[scripts/wicker_decision.lua](../../autonomous_wickerbottom/scripts/wicker_decision.lua)|39|变更|
|[scripts/wicker_dish_favorites.lua](../../autonomous_wickerbottom/scripts/wicker_dish_favorites.lua)|30|相同|
|[scripts/wicker_dish_pins.lua](../../autonomous_wickerbottom/scripts/wicker_dish_pins.lua)|30|相同|
|[scripts/wicker_dragonpie.lua](../../autonomous_wickerbottom/scripts/wicker_dragonpie.lua)|33|变更|
|[scripts/wicker_driver.lua](../../autonomous_wickerbottom/scripts/wicker_driver.lua)|03|变更|
|[scripts/wicker_drying.lua](../../autonomous_wickerbottom/scripts/wicker_drying.lua)|35|变更|
|[scripts/wicker_emergency_observation.lua](../../autonomous_wickerbottom/scripts/wicker_emergency_observation.lua)|02|相同|
|[scripts/wicker_equipped_light.lua](../../autonomous_wickerbottom/scripts/wicker_equipped_light.lua)|27|相同|
|[scripts/wicker_farm.lua](../../autonomous_wickerbottom/scripts/wicker_farm.lua)|12|变更|
|[scripts/wicker_farm_nutrients.lua](../../autonomous_wickerbottom/scripts/wicker_farm_nutrients.lua)|13|变更|
|[scripts/wicker_farm_water.lua](../../autonomous_wickerbottom/scripts/wicker_farm_water.lua)|12|变更|
|[scripts/wicker_fauna_claims.lua](../../autonomous_wickerbottom/scripts/wicker_fauna_claims.lua)|35|相同|
|[scripts/wicker_feedback.lua](../../autonomous_wickerbottom/scripts/wicker_feedback.lua)|43|相同|
|[scripts/wicker_field_moisture.lua](../../autonomous_wickerbottom/scripts/wicker_field_moisture.lua)|12|相同|
|[scripts/wicker_field_safety.lua](../../autonomous_wickerbottom/scripts/wicker_field_safety.lua)|24|相同|
|[scripts/wicker_field_trip.lua](../../autonomous_wickerbottom/scripts/wicker_field_trip.lua)|12|相同|
|[scripts/wicker_fire_fuel.lua](../../autonomous_wickerbottom/scripts/wicker_fire_fuel.lua)|27|变更|
|[scripts/wicker_flingomatic.lua](../../autonomous_wickerbottom/scripts/wicker_flingomatic.lua)|28|变更|
|[scripts/wicker_food_policy.lua](../../autonomous_wickerbottom/scripts/wicker_food_policy.lua)|29|相同|
|[scripts/wicker_food_storage.lua](../../autonomous_wickerbottom/scripts/wicker_food_storage.lua)|32|变更|
|[scripts/wicker_food_transfer.lua](../../autonomous_wickerbottom/scripts/wicker_food_transfer.lua)|32|相同|
|[scripts/wicker_foraging.lua](../../autonomous_wickerbottom/scripts/wicker_foraging.lua)|29|变更|
|[scripts/wicker_garden.lua](../../autonomous_wickerbottom/scripts/wicker_garden.lua)|14|相同|
|[scripts/wicker_gear_claims.lua](../../autonomous_wickerbottom/scripts/wicker_gear_claims.lua)|26|相同|
|[scripts/wicker_gear_repair.lua](../../autonomous_wickerbottom/scripts/wicker_gear_repair.lua)|26|变更|
|[scripts/wicker_ghost.lua](../../autonomous_wickerbottom/scripts/wicker_ghost.lua)|42|相同|
|[scripts/wicker_ghost_search.lua](../../autonomous_wickerbottom/scripts/wicker_ghost_search.lua)|42|相同|
|[scripts/wicker_giant_harvest.lua](../../autonomous_wickerbottom/scripts/wicker_giant_harvest.lua)|15|变更|
|[scripts/wicker_ground_storage.lua](../../autonomous_wickerbottom/scripts/wicker_ground_storage.lua)|37|相同|
|[scripts/wicker_guide_animation.lua](../../autonomous_wickerbottom/scripts/wicker_guide_animation.lua)|06|相同|
|[scripts/wicker_guide_inventory.lua](../../autonomous_wickerbottom/scripts/wicker_guide_inventory.lua)|06|相同|
|[scripts/wicker_history.lua](../../autonomous_wickerbottom/scripts/wicker_history.lua)|47|相同|
|[scripts/wicker_home_food.lua](../../autonomous_wickerbottom/scripts/wicker_home_food.lua)|29|变更|
|[scripts/wicker_home_layout.lua](../../autonomous_wickerbottom/scripts/wicker_home_layout.lua)|07|相同|
|[scripts/wicker_home_range.lua](../../autonomous_wickerbottom/scripts/wicker_home_range.lua)|07|相同|
|[scripts/wicker_housework.lua](../../autonomous_wickerbottom/scripts/wicker_housework.lua)|37|变更|
|[scripts/wicker_ingredient_price.lua](../../autonomous_wickerbottom/scripts/wicker_ingredient_price.lua)|30|相同|
|[scripts/wicker_ingredients.lua](../../autonomous_wickerbottom/scripts/wicker_ingredients.lua)|30|相同|
|[scripts/wicker_inventory.lua](../../autonomous_wickerbottom/scripts/wicker_inventory.lua)|37|变更|
|[scripts/wicker_item_use.lua](../../autonomous_wickerbottom/scripts/wicker_item_use.lua)|03|相同|
|[scripts/wicker_keepout.lua](../../autonomous_wickerbottom/scripts/wicker_keepout.lua)|08|相同|
|[scripts/wicker_kitchen.lua](../../autonomous_wickerbottom/scripts/wicker_kitchen.lua)|31|相同|
|[scripts/wicker_knowledge.lua](../../autonomous_wickerbottom/scripts/wicker_knowledge.lua)|10|变更|
|[scripts/wicker_land_navigation.lua](../../autonomous_wickerbottom/scripts/wicker_land_navigation.lua)|46|相同|
|[scripts/wicker_landwork_loot.lua](../../autonomous_wickerbottom/scripts/wicker_landwork_loot.lua)|09|相同|
|[scripts/wicker_light_budget.lua](../../autonomous_wickerbottom/scripts/wicker_light_budget.lua)|27|相同|
|[scripts/wicker_light_control.lua](../../autonomous_wickerbottom/scripts/wicker_light_control.lua)|27|相同|
|[scripts/wicker_light_fuel.lua](../../autonomous_wickerbottom/scripts/wicker_light_fuel.lua)|27|变更|
|[scripts/wicker_light_gear.lua](../../autonomous_wickerbottom/scripts/wicker_light_gear.lua)|27|相同|
|[scripts/wicker_long_route.lua](../../autonomous_wickerbottom/scripts/wicker_long_route.lua)|46|相同|
|[scripts/wicker_map_pick.lua](../../autonomous_wickerbottom/scripts/wicker_map_pick.lua)|Q025|相同|
|[scripts/wicker_material_index.lua](../../autonomous_wickerbottom/scripts/wicker_material_index.lua)|10|相同|
|[scripts/wicker_materials.lua](../../autonomous_wickerbottom/scripts/wicker_materials.lua)|10|变更|
|[scripts/wicker_meals.lua](../../autonomous_wickerbottom/scripts/wicker_meals.lua)|29|变更|
|[scripts/wicker_medicine.lua](../../autonomous_wickerbottom/scripts/wicker_medicine.lua)|29|变更|
|[scripts/wicker_move_state.lua](../../autonomous_wickerbottom/scripts/wicker_move_state.lua)|41|相同|
|[scripts/wicker_native_actions.lua](../../autonomous_wickerbottom/scripts/wicker_native_actions.lua)|03|变更|
|[scripts/wicker_observe_spread.lua](../../autonomous_wickerbottom/scripts/wicker_observe_spread.lua)|01|相同|
|[scripts/wicker_order_delivery.lua](../../autonomous_wickerbottom/scripts/wicker_order_delivery.lua)|31|相同|
|[scripts/wicker_order_queue.lua](../../autonomous_wickerbottom/scripts/wicker_order_queue.lua)|06|相同|
|[scripts/wicker_pack.lua](../../autonomous_wickerbottom/scripts/wicker_pack.lua)|38|相同|
|[scripts/wicker_partial_pot.lua](../../autonomous_wickerbottom/scripts/wicker_partial_pot.lua)|31|变更|
|[scripts/wicker_pasture.lua](../../autonomous_wickerbottom/scripts/wicker_pasture.lua)|16|变更|
|[scripts/wicker_pasture_safety.lua](../../autonomous_wickerbottom/scripts/wicker_pasture_safety.lua)|16|相同|
|[scripts/wicker_performance.lua](../../autonomous_wickerbottom/scripts/wicker_performance.lua)|43|相同|
|[scripts/wicker_perish.lua](../../autonomous_wickerbottom/scripts/wicker_perish.lua)|32|相同|
|[scripts/wicker_pie_batch.lua](../../autonomous_wickerbottom/scripts/wicker_pie_batch.lua)|33|变更|
|[scripts/wicker_pig_bait.lua](../../autonomous_wickerbottom/scripts/wicker_pig_bait.lua)|16|变更|
|[scripts/wicker_pig_cargo.lua](../../autonomous_wickerbottom/scripts/wicker_pig_cargo.lua)|16|相同|
|[scripts/wicker_pig_claims.lua](../../autonomous_wickerbottom/scripts/wicker_pig_claims.lua)|16|相同|
|[scripts/wicker_pig_field.lua](../../autonomous_wickerbottom/scripts/wicker_pig_field.lua)|16|相同|
|[scripts/wicker_pig_presence.lua](../../autonomous_wickerbottom/scripts/wicker_pig_presence.lua)|16|相同|
|[scripts/wicker_pig_village.lua](../../autonomous_wickerbottom/scripts/wicker_pig_village.lua)|16|变更|
|[scripts/wicker_player_orders.lua](../../autonomous_wickerbottom/scripts/wicker_player_orders.lua)|06|相同|
|[scripts/wicker_pond_threat.lua](../../autonomous_wickerbottom/scripts/wicker_pond_threat.lua)|24|相同|
|[scripts/wicker_provisions.lua](../../autonomous_wickerbottom/scripts/wicker_provisions.lua)|31|变更|
|[scripts/wicker_pursuit.lua](../../autonomous_wickerbottom/scripts/wicker_pursuit.lua)|23|相同|
|[scripts/wicker_quill_dialogs.lua](../../autonomous_wickerbottom/scripts/wicker_quill_dialogs.lua)|06|相同|
|[scripts/wicker_quill_dismiss.lua](../../autonomous_wickerbottom/scripts/wicker_quill_dismiss.lua)|06|相同|
|[scripts/wicker_quill_target.lua](../../autonomous_wickerbottom/scripts/wicker_quill_target.lua)|06|相同|
|[scripts/wicker_quill_ui.lua](../../autonomous_wickerbottom/scripts/wicker_quill_ui.lua)|06|相同|
|[scripts/wicker_raid.lua](../../autonomous_wickerbottom/scripts/wicker_raid.lua)|25|相同|
|[scripts/wicker_rain.lua](../../autonomous_wickerbottom/scripts/wicker_rain.lua)|28|变更|
|[scripts/wicker_rations.lua](../../autonomous_wickerbottom/scripts/wicker_rations.lua)|31|变更|
|[scripts/wicker_recipe_oracle.lua](../../autonomous_wickerbottom/scripts/wicker_recipe_oracle.lua)|30|变更|
|[scripts/wicker_recorder.lua](../../autonomous_wickerbottom/scripts/wicker_recorder.lua)|43|变更|
|[scripts/wicker_recovery.lua](../../autonomous_wickerbottom/scripts/wicker_recovery.lua)|42|变更|
|[scripts/wicker_resources.lua](../../autonomous_wickerbottom/scripts/wicker_resources.lua)|37|变更|
|[scripts/wicker_retreat.lua](../../autonomous_wickerbottom/scripts/wicker_retreat.lua)|25|相同|
|[scripts/wicker_roasting.lua](../../autonomous_wickerbottom/scripts/wicker_roasting.lua)|19|变更|
|[scripts/wicker_route_hazards.lua](../../autonomous_wickerbottom/scripts/wicker_route_hazards.lua)|46|相同|
|[scripts/wicker_saltbox.lua](../../autonomous_wickerbottom/scripts/wicker_saltbox.lua)|32|相同|
|[scripts/wicker_sanity.lua](../../autonomous_wickerbottom/scripts/wicker_sanity.lua)|19|变更|
|[scripts/wicker_sanity_need.lua](../../autonomous_wickerbottom/scripts/wicker_sanity_need.lua)|19|相同|
|[scripts/wicker_season_gear.lua](../../autonomous_wickerbottom/scripts/wicker_season_gear.lua)|26|变更|
|[scripts/wicker_shadow_ritual.lua](../../autonomous_wickerbottom/scripts/wicker_shadow_ritual.lua)|04|相同|
|[scripts/wicker_shore_fishing.lua](../../autonomous_wickerbottom/scripts/wicker_shore_fishing.lua)|35|变更|
|[scripts/wicker_silviculture_sites.lua](../../autonomous_wickerbottom/scripts/wicker_silviculture_sites.lua)|18|相同|
|[scripts/wicker_silviculture_targets.lua](../../autonomous_wickerbottom/scripts/wicker_silviculture_targets.lua)|18|相同|
|[scripts/wicker_spare_gear.lua](../../autonomous_wickerbottom/scripts/wicker_spare_gear.lua)|26|相同|
|[scripts/wicker_stock.lua](../../autonomous_wickerbottom/scripts/wicker_stock.lua)|08|相同|
|[scripts/wicker_stolen.lua](../../autonomous_wickerbottom/scripts/wicker_stolen.lua)|37|变更|
|[scripts/wicker_stone_fruit.lua](../../autonomous_wickerbottom/scripts/wicker_stone_fruit.lua)|34|变更|
|[scripts/wicker_stone_pantry.lua](../../autonomous_wickerbottom/scripts/wicker_stone_pantry.lua)|34|相同|
|[scripts/wicker_storage.lua](../../autonomous_wickerbottom/scripts/wicker_storage.lua)|37|变更|
|[scripts/wicker_summer.lua](../../autonomous_wickerbottom/scripts/wicker_summer.lua)|28|变更|
|[scripts/wicker_summoning.lua](../../autonomous_wickerbottom/scripts/wicker_summoning.lua)|04|相同|
|[scripts/wicker_surface_bulbs.lua](../../autonomous_wickerbottom/scripts/wicker_surface_bulbs.lua)|Q014|变更|
|[scripts/wicker_survey_routes.lua](../../autonomous_wickerbottom/scripts/wicker_survey_routes.lua)|46|相同|
|[scripts/wicker_survival.lua](../../autonomous_wickerbottom/scripts/wicker_survival.lua)|02|变更|
|[scripts/wicker_survival_policy.lua](../../autonomous_wickerbottom/scripts/wicker_survival_policy.lua)|02|相同|
|[scripts/wicker_task_state.lua](../../autonomous_wickerbottom/scripts/wicker_task_state.lua)|41|变更|
|[scripts/wicker_test_dusk.lua](../../autonomous_wickerbottom/scripts/wicker_test_dusk.lua)|43|相同|
|[scripts/wicker_test_home.lua](../../autonomous_wickerbottom/scripts/wicker_test_home.lua)|43|相同|
|[scripts/wicker_test_home_forage.lua](../../autonomous_wickerbottom/scripts/wicker_test_home_forage.lua)|43|相同|
|[scripts/wicker_test_observer.lua](../../autonomous_wickerbottom/scripts/wicker_test_observer.lua)|43|相同|
|[scripts/wicker_test_rain.lua](../../autonomous_wickerbottom/scripts/wicker_test_rain.lua)|43|相同|
|[scripts/wicker_test_scenarios.lua](../../autonomous_wickerbottom/scripts/wicker_test_scenarios.lua)|43|相同|
|[scripts/wicker_test_werepig.lua](../../autonomous_wickerbottom/scripts/wicker_test_werepig.lua)|43|相同|
|[scripts/wicker_timber.lua](../../autonomous_wickerbottom/scripts/wicker_timber.lua)|11|变更|
|[scripts/wicker_trade.lua](../../autonomous_wickerbottom/scripts/wicker_trade.lua)|36|变更|
|[scripts/wicker_trade_routes.lua](../../autonomous_wickerbottom/scripts/wicker_trade_routes.lua)|36|变更|
|[scripts/wicker_trade_search.lua](../../autonomous_wickerbottom/scripts/wicker_trade_search.lua)|36|变更|
|[scripts/wicker_update_notice.lua](../../autonomous_wickerbottom/scripts/wicker_update_notice.lua)|44|相同|
|[scripts/wicker_village_gear.lua](../../autonomous_wickerbottom/scripts/wicker_village_gear.lua)|22|变更|
|[scripts/wicker_walking_cane.lua](../../autonomous_wickerbottom/scripts/wicker_walking_cane.lua)|26|变更|
|[scripts/wicker_watertree.lua](../../autonomous_wickerbottom/scripts/wicker_watertree.lua)|21|相同|
|[scripts/wicker_werepig_hunt.lua](../../autonomous_wickerbottom/scripts/wicker_werepig_hunt.lua)|16|变更|
|[scripts/wicker_wetcold.lua](../../autonomous_wickerbottom/scripts/wicker_wetcold.lua)|28|相同|
|[scripts/wicker_work_travel.lua](../../autonomous_wickerbottom/scripts/wicker_work_travel.lua)|46|相同|
|[scripts/wicker_worker_dispatch.lua](../../autonomous_wickerbottom/scripts/wicker_worker_dispatch.lua)|40|变更|
|[scripts/wicker_worn_out.lua](../../autonomous_wickerbottom/scripts/wicker_worn_out.lua)|26|相同|
|[scripts/wicker_yields.lua](../../autonomous_wickerbottom/scripts/wicker_yields.lua)|11|变更|
|[scripts/widgets/wicker_pack_panel.lua](../../autonomous_wickerbottom/scripts/widgets/wicker_pack_panel.lua)|38|相同|
