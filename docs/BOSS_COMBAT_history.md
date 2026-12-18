> **历史研究档案，已停用。** 下列物资、命令、胜场仅用于解释旧日志。当前打法和允许装备请看[现行手册](BOSS_COMBAT.md)。
> Historical evidence only. These commands and supplies have been retired.

# 维克巴顿单人 Boss 战斗手册 / Solo Wickerbottom combat manual

2026-12-17 · 本机 DST build 765779 / 768513 · 0.4.1 E03/E04 开发记录。**本页是作战方案。** 实际通过的场景看[战报](reports/boss_trials.md)和[按季节、时段、障碍和增援拆分的覆盖表](reports/boss-20261217/coverage.md)。图鉴的 41 项按 `screens/redux/scrapbookdata.lua` 中 `type="giant"` 逐项核对。双子与三棋各合为一战，四座戍卫塔同时出场。另测稀疏树精、普通座狼、普通猎犬蝙蝠与岩石大师，共 42 个场景入口。限联机版常驻生存世界，含洞穴、远洋、裂隙和跨界事件。熔炉活动、单机 DLC、其他模组另算。

The index covers all 41 giant records in this local survival build, plus four related variants. The tables describe intended solo play. A spawned encounter tests combat only. A route also needs its natural trigger, loot and progression receipts.

## 1. 奶奶什么时候出手 / When to engage

1. **来源**。持书人的有效指令优先。没有指令才从 `robot/mission` 的月线、暗影线取当前节点，也可因正在遭受袭击而自保。表中可选 Boss 不会因缺一张草图而自动抢占主线。E05–E09 负责长期物资和旅行。
2. **观察与准备**。知识库给出配方、招式和召唤条件，世界模型记分片、坐标、活跃裂隙、同伴和已见退路。HTN 拆成找地点、备战、到场、复查、触发、战斗、确认、回收。GOAP 在已有库存、制作、延后或换场间比较代价。别人补上的物资立即扣掉，预留物资不能动。**不可逆的最后一步放在复查之后**，例如最后一颗宝石、最后一份施工材料或放入心房。
3. **准入**。`wicker_boss_commitment.Facts → robot/commitment.Check` 已检查订单、治疗和血线、武器护甲、时段照明及撤退路径。现有五项不能保证够打一整场。还需按下表核实专用工具、体温、备用耐久、目标是否可伤害、撤离点是否会被墙或潮水封住。承诺入口已排除手杖、耗尽的武器、腐坏的火腿棒和损坏的护甲。**未落实的条件仍是开发项**。
4. **执行**。`wicker_combat_response → wicker_combat → wicker_combat_duel` 走正式服务端动作。每次 `newstate` 对照 `wicker_combat_profiles` 重算第一击、末击、跟踪截止和可走区域。下一刀的前摇、出招、切杖和逃到安全点的时间之和大于剩余窗口时停刀。动作发出后重看血差、物品栏、实际位置和目标形态。闪避期间禁止为了换满耐久的同级装备停步。
5. **中断**。已开承诺窗口的战斗把普通插单放入候补，强制移动、撤回、死亡仍立即生效。转阶段绑定新实体，不能趁空档外出采集。撤退后先核对原目标是否回血、脱战、换形、回巢，再决定补给或重试。退出承诺后交还候补。无承诺的普通遭遇仍走原仲裁。
6. **学习**。建议按 Boss、阶段、招式、武器、实际移速、地形和气候分别统计命中、损耗、治疗、撤退、掉线和复位。只用原版回执更新估计。世界种子分开发集和保留集，保留集不能回流调参。当前夹具默认关闭在线学习，手工修订档案与跨局自动学习分开记录。

**旧配装中的护符。** 奶奶不应自主穿戴或使用护符。梦魇疯猪现在全程穿身甲，靠生绿蘑菇和烤仙人掌切换理智状态。旧天体英雄和织影者路线的魔光护符、噩梦护符仅作历史对照。天体英雄的新装置路线保留身甲，旋转期间只用手杖提速。织影者从空门开始的路线也保留身甲，用生绿蘑菇降理智。两项旧胜场均不计无护符验收。

## 2. 打包与场地 / Packing and terrain

以下是首轮预算，不能当作保底数量。按奶奶满血 125 算，不能靠睡觉恢复。尽量带适合长途的料理并补精神，预留治疗和回程照明。作战中观察饥饿、精神或启蒙、潮湿、体温和装备槽冲突。食物治疗用实际可食用量，过期、掉落、被偷另记。

| 方案 | 起步物资与用法 |
|---|---|
| A 短战 | 新鲜火腿棒、手杖、头甲与身甲各一、备用头甲、4 份饺子、照明。首次遇敌先骗一招测范围，场地狭窄先引到空地。 |
| B 长战 | A 加备用武器、至少两轮换甲、12–30 份新鲜回血菜、精神食物。按预计总血量加回血除以每击实伤向上取整。例：英雄初始合计 37000 血，以 68 伤估计需 545 刀，六把满耐暗夜剑才够纯剑预算，另考虑精神和无效命中。可改火腿棒续航，随新鲜度重算。 |
| P 位面 | 逐件比较物理减伤、位面防御及阵营加成。对暗影试亮茄剑与亮茄装，对月亮试暗影武器与虚空装。对照组可试亮茄剑加虚空装。未开对应科技就不能把该套列为首杀前置。 |
| 海、洞、冷热 | 海上另带船补丁、桨、锚与返航手段。洞穴带两套独立光源，手持灯与武器冲突，落地灯必须覆盖退路。冬天准备热暖石、离战区有安全距离的火源；夏天备冷暖石、降温点；雨天保证走位和防雷，雨具与甲抢槽时先换场。 |
| 书 | 催眠书只在目标有睡眠组件、能读完且能承受理智代价时用。龙蝇暴怒优先排箫。触手书只在不破坏队友资产、不会误杀宝石鹿或堵退路时作独立对照。**携带、读完、有效命中**分别记录。主测不用其他玩家或外援击杀。 |

## 3. 全遭遇表 / Encounter playbooks

[逐场备战清单](reports/boss_packing.md)把下表的前置和各场默认夹具中的穿戴、装备、材料与食物数量并排列出。每行末列给出受阻时的选择或下一步。英文代码就是 `--boss` 参数。首杀尽量从 A/B 起步，避免依赖该 Boss 自己的掉落。

### 地表与季节 / Surface

| 目标 | 开战前 | 奶奶如何打，何时停 |
|---|---|---|
| 树精守卫 `leif`、稀疏树精 `leif_sparse` | 砍常青树触发，按体型重测距离，A | 退过挥臂判定后贴回，原版挥击在第 25 帧。多只一起醒先拉散；只为逃生可种松果安抚。 |
| 蜘蛛女王 `spiderqueen` | 成熟三级巢游走，A，离开蛛网 | 躲第 28 帧咬击，生产时补刀，清贴身战士蛛。刚亲自命中过且原目标暂时丢失仇恨时，留在附近等待重选目标。落巢变形不计击杀。 |
| 果蝇王 `lordfruitfly` | 默认首次计时 35 天，腐烂作物可加快；触发点半径 4 内至少 15 株符合条件的作物，A | 引离田地，短前摇第 8 帧攻击，贴身压制或提前退步。清普通果蝇，取友好果蝇果。 |
| 座狼 `warg` | 可疑土堆追踪或野外已有个体，B | 绕开犬群，先清拦路猎犬，嚎叫时回切本体；普通遭遇仍以撤离为默认。月线要在陆上留未燃烧尸体。 |
| 独眼巨鹿 `deerclops` | 冬季预警后离家，A 加保温、精神恢复。长夜备矿工帽和 4 份新鲜火腺 | 引背朝建筑，挥击开始拉出冰区，结束再进。受冻减速就停止换血，保温后重试。节日版按激光冷却提早撤出射线末端。 |
| 麋鹿鹅 `moose` | 春季池塘草窝，A，加防雨。夜间换矿工帽，留双手拿武器。非春季会直接飞走 | 躲啄击，鸣叫前收手中物，确认重新装备。雏鹅旋风横切，晕眩时逐个解决。 |
| 蚁狮 `antlion` | 夏季绿洲沙漠，护目镜、降温点、极冷或极热暖石触发战斗，A。另带 2 支普通吹箭拦截猎犬 | 贴近环走避脚下沙刺，给沙墙保留缺口；战场温度失控先退出。交普通贡品安抚不计击杀。 |
| 熊獾 `bearger` | 常规第二个秋季起，远离食物箱，A。冬春遇到冬眠熊獾加 10 份蘑菇蛋糕 | 绕背骗爪击，砸地前离开整圈。冬眠时先吃蘑菇蛋糕，确认免疫。哈欠第 50 帧前退出下一击的范围，避免停步后被打掉武器。 |
| 龙蝇 `dragonfly` | [原生岩浆池](#龙蝇--dragonfly)，新鲜火腿棒、手杖、排箫、冰杖、铥矿甲和皇冠、矿灯帽、回血和降温食物，留两格 | 巢内无墙绕行，躲挥击，冻每波最后出生的幼虫，转火后吹眠，拾鳞片与龙鳞火炉蓝图。 |
| 蜂王 `beequeen` | [原生巨大蜂巢](#蜂王--bee-queen)，锤、吹箭、铥矿皇冠、坎普斯背包、手杖、排箫、火腿棒和发光浆果 | 避蜂蜜，在射程内绕行。清完残余兵蜂再捡王冠、捆绑包装蓝图和全部蜂王浆。 |
| 克劳斯 `klaus` | 冬季赃物袋、无眼鹿角，B | 只锁本体，避红蓝圈和双挥，不打宝石鹿。首条命后等挣链，第二条横躲扑咬。确认第二次死亡与钥匙。 |
| 恐怖之眼 `eyeofterror` | 普通盒中泰拉、矿工帽、木甲、火腿棒、手杖，[详见实测](#恐怖之眼--eye-of-terror) | 垂直让过连续冲撞，落地咬击后回打；雏眼先清。天亮飞走记录续战。 |
| 双子魔眼 `twins` | 用噩梦燃料改变泰拉状态后夜间召唤，B | [优先集火召唤快的一号](#双子魔眼--twins-of-terror)，横切躲两条冲锋路线，排箫控雏眼。两只都死后核对恐怖盾牌和草图。 |
| 拾荒疯猪 `daywalker2` | [洞穴认输后等跨分片刷新](#拾荒疯猪--scrappy-werepig)。近战武器、吹箭、手杖、头身护甲、治疗、照明 | 分三次翻找原生大垃圾堆。横扫退，冲撞和炮击横移。核实本人触发认输，收回单片眼镜、零件和自动修理机或蓝图。 |

### 海洋与洞穴 / Ocean and caves

| 目标 | 开战前 | 奶奶如何打，何时停 |
|---|---|---|
| 邪天翁 `malbatross` | [深海斑鱼群、海钓和船具](#邪天翁--malbatross) | 把船速压低，横移避俯冲，回到甲板边缘趁停顿打。拍浪先稳船，离场改追踪。 |
| [帝王蟹](#帝王蟹--crab-king) `crabking` | 海上定位，B 加船具、冰冻手段、绞盘。月线必须先修屋并提升寄居蟹奶奶好感至 10，取珍珠加八宝石填满九槽 | 已通过船上八绿打法，守船、破墙、打断修复、打捞贡品和拾取开裂珍珠。上冰近战和融冰前回船待测。 |
| 大霜鲨 `sharkboi` | [冰钓三条鱼、配装与换靴](#大霜鲨--frostjaw) | 横移避冰刺和连招，始终留回船路径。进入认输状态立即停手，用之前留下的重活鱼交易。 |
| 远古守护者 `minotaur` | 遗迹迷宫，B，加灯与路标 | 让冲锋撞柱，眩晕输出，后段躲跳砸与暗影地面攻击。开大号华丽箱找远古钥匙。 |
| 梦魇疯猪 `daywalker` | [原生洞穴柱阵](#梦魇疯猪--nightmare-werepig)，强力开采工具、生绿蘑菇和烤仙人掌、头部防护、照明、身甲、手杖、武器和补给 | 三柱共振，清三只寄生虫，等满血转敌对。引重砸破至少两柱，打到原版认输后收石、纯粹恐惧和两张护甲图。 |
| 毒菌蟾蜍 `toadstool` | [找紫色菇帽](#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)，用斧镐砍三次。携行版带坎普斯背包、三支排箫、火腺和亮茄装备 | 孢子放到外圈，砍强化树再打，连震离圈，不能拉到它钻回洞。可试天气风向标清树。 |
| 悲惨的毒菌蟾蜍 `toadstool_dark` | [中毒金丝雀染黑菇帽，拾羽后再砍](#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)。携行版用坎普斯背包、亮茄头盔和月光玻璃斧，备五支排箫 | 先控睡眠，断树后爆破，冰杖灭火。收尾留空间拾两皮四蓝图。寒冷时带火腺，注意斧头耐久。 |
| 地表复活骨架 `stalker_forest` | 夜间、远离建筑的地表空地，8 化石拼对骨架，普通暗影心房 | 等复活无敌结束，追上主动打，回收心房和八片化石。天亮衰亡不算战胜。 |
| 洞穴复活骨架 `stalker` | 夜间、地下非中庭场地，同样的骨架和心房，B 加灯 | 躲挥击和骨牢，回身打，回收心房和八片化石；腐化任务另用附身心房召出友方织影者，不能打错。 |
| 暗影棋子 `chess` | 修复三种雕像或备陶轮棋子，新月夜激活，B 加灯 | 一种顺序为骑士→主教→战车，穿甲抢杀、远离群鸦、检查能否跑出传送范围。也可先车后主教，保留最熟悉的一种到三级。三者全灭并取得普通暗影心房才推进。 |

### 月线 / Lunar route

1. 档案馆取得星象探测仪方案，找齐天体圣殿两件；月岛开采天体祭坛三件；含珍珠帝王蟹取天体贡品。三组装入彼此足够近、能形成神秘能量的裂隙。月亮风暴找瓦格斯塔夫、学蓝图并完成约束静电。
2. 月岛中心初建需废料 4、月熠 5、电子元件 2。第一轮再交废料 4、月熠 10、注能月亮碎片 10。第二轮交约束静电 1、注能月亮碎片 20、天体宝球 1。最后一件触发战斗。
3. 英雄胜后交启迪碎片开月亮裂隙。确认裂隙活跃、世界准许变异，巨鹿、熊獾、座狼在陆地死亡时不能燃烧。各击败一种变异体，等对话取火花柜。重复同一种不抵数。
4. 找猴岛资源，带地图卷轴到隐士小岛与瓦格斯塔夫、寄居蟹奶奶推进工程，按标记铺 76 个基底扩展器。六台幻灵捕获机共用六把铥矿捕虫网和十二份废料，至少一台一级和一台二级，其余可混配。**另留空机捕核心**。交三级机、拉动杠杆前备够连续两战消耗。

| 目标 | 开战前 | 奶奶如何打，何时停 |
|---|---|---|
| [天体英雄](#天体英雄--celestial-champion) `champion` | 约束静电、20 注能月亮碎片、天体宝球、镐、手杖、矿工帽、备用甲或修补套件，留宽直道 | 一阶横让滚动，停滚后等第 18 帧冲击，盾期不磨武器。二阶直退，旋转前摇和追击期间保持身甲，手杖拉开距离；地刺第 32 帧定向时持续横移，三波小虚影向外跑穿整轮。三阶刺击第 29、45 帧，避过两击再进。激光第 21 帧定点，三束第 35 帧、扫射第 37 帧，分别横移和离开锁定半径。召唤圈必须跑到 20 外，陷阱密集就引离。三阶死亡后等结算，捡碎片、镐挖残骸。 |
| 晶体独眼巨鹿 `mutateddeerclops` | P、两支火杖、四份火腺和矿工帽，先确认普通巨鹿的尸体能发生变异 | 看冰枪落点，绕出冻结区，弱点开放时点燃，再切回武器。迟缓中不贴身。 |
| 装甲熊獾 `mutatedbearger` | P，带矿工帽，在树木和建筑之外留大回旋区 | 连拍未结束不回身，追踪停后绕到侧后。砸地退整圈，等收招再追。 |
| 附身座狼 `mutatedwarg` | 月亮裂隙活跃，世界允许变异，普通座狼在陆地死亡且未燃烧，等尸体成功附身。P，[冬季单场用过 32 支吹箭](#附身座狼单人打法--possessed-varg)，另备橙色法杖和治疗 | 喷吐前绕后，优先截杀反咬犬，亮茄剑在喷吐循环打出硬直。[路线和备选打法](#附身座狼单人打法--possessed-varg)。 |
| 天体仇灵 `alterguardian_phase1_lunarrift` | [实验场](#天体仇灵--celestial-revenant)，外围一级一台、二级五台，另留空机 | 照英雄一阶处理滚动与盾。核心外露立刻换机靠近捕获，拾取新生成的三级机，交给瓦格斯塔夫，等中央装好、拉杆解锁。 |
| 战争瓦器人 `wagboss_robot` | [实验场血线与连战](#战争瓦器人--wagboss-robot)，C101 七台成品，亮茄套装、通常五杖 180 弹，冬夏四杖加温控，混合场五杖 160 弹加两支吹箭、8 份发光浆果，拉杆前自行打包 | 踩踏离圈，跃击读条末尾瞬移，导弹前拉开到 21.5，光束引离机体。击倒后定位落地机械腿，别在腿后堆火。机体单测仅记录前半战。 |
| 天体后裔 `scion` | 上一战结束即衔接，P，先标两条可用机械腿的后方 | 远距冲刺等到将发射再横切，近距先拉开。把重砸引到空边。超新星一蓄力就绕到腿背面，须同时满足腿在身前、角色离腿不超过 4、视线被挡，持续爆发结束后再出。实战有屏障，跑出 24 仅是无竞技场特例。 |

### 暗影线 / Shadow route

普通心房配正确的八片化石骨架，夜晚复活。地点决定地表、地下、已激活中庭门旁三种结果。**附身暗影心房**在地下召出引导腐化用的友方织影者，不能替代普通心房去打中庭首战。

| 目标 | 开战前 | 奶奶如何打，何时停 |
|---|---|---|
| 远古织影者 `fuelweaver` | 迷宫守护者的远古钥匙、8 块化石碎片和暗影棋子的普通心房。洞穴夜晚，门旁 8.5 内拼装。亮茄套装、步行手杖、生绿蘑菇、精神料理、补热。另存 5 绝望石供战后使用 | 挥击第 32 帧前撤，骨牢前拉开。截击编织暗影，护盾期吃生绿蘑菇至疯狂，击破引导者再回理智。始终穿甲。确认末击、香炉、骨甲和骨头盔。门衰亡不算胜利。 |
| 远古戍卫塔 `towers` | [四塔与钥石试炼](#四座远古戍卫塔--four-ancient-guard-towers)。织影者战后交 5 绝望石开裂隙。海上巨型漩涡进圣殿、装绳，档案馆供电，导航仪接四个安全脉冲，充能四座基座。P | 实测路线等激活结束，逐座放下游戏火药、点燃后撤离。直接开打会引起群体追击。四只卷缩的辉光象鼻虫入槽才开圣匣，取钥石。 |
| 猎犬蝙蝠 `bat_boss` → 枯萎猎犬蝙蝠 `bat_boss_shadow` | [专属大洞和扑头应对](#猎犬蝙蝠与枯萎猎犬蝙蝠--hound-batilisk-and-blighted-hound-batilisk)，祭品路线先引腐化 | 侧移避扑，被咬住立刻摘下。枯萎版追踪所有分身，查最后一只的喉头和草图。 |
| 岩石大师 `rocky_boss` → 枯萎岩石大师 `rocky_boss_shadow` | [等成熟石虾离屏升级](#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)，备剑甲、照明和退路 | 普通用镐破壳，眩晕换剑。枯萎版带织影者转化，无需镐。两种都横避夹击和冲刺。 |
| 巨大洞穴蠕虫 `worm_boss` → 枯萎洞穴巨虫 `worm_boss_shadow` | [洞穴波次与转化](#巨大洞穴蠕虫与枯萎洞穴巨虫--great-depths-worm-and-blighted-great-depths-worm)，枯萎版带织影者、香炉、备用甲 | 对准仍连着本体的土堆射击，避开吞噬。普通版收对应草图，枯萎版收内脏和枯萎草图。 |
| 藏影女王 `charlie_boss` | 修复大门，按需补钥匙，交圣殿钥石，及时捡附身心房。地下召友方织影者，用暗影香炉引至上述三王，依次腐化。三种祭品交门前法阵，备两战 P | 横切弹道，近身藤蔓反击后再回身，不连按站撸。收尾看暗影憎恶生成，不能离场。 |
| 暗影憎恶 `abomination` | 先按下方第 76 轮备战，亮茄炸弹主攻，双懒人魔杖，保持精神和开阔通道 | 拳击第 4 帧停跟踪，按锁定朝向离开宽 7 的矩形。暗影手用石林挡，翅膀时拉开，地下追踪中转向，光束横切。血空后走穿眼球、折返，共踩 12 次，等 `death_final`、胜利出口和返程。 |

## 4. 怎么验证 / Verification

```sh
python3 playtest/champion_world.py --verify
python3 playtest/champion_world.py --boss all --scene baseline winter spring summer autumn dusk night rocks adds mixed --dry-run
python3 playtest/champion_world.py --boss champion --insert 60 --limit 3800 --trace --results /tmp/champion.jsonl
python3 playtest/champion_world.py --boss leif --scene autumn winter spring summer --insert -1 --results /tmp/tree.jsonl
python3 playtest/boss_report.py /tmp/tree.jsonl
python3 playtest/boss_suite.py --boss mutatedwarg --scene autumn spring --results /tmp/possessed-varg.jsonl
```

- 每轮独立离线存档，烟测后启动正式脑。布置开场装备和场景，设置初始敌对目标；英雄原夹具有维持仇恨逻辑。`--moon-device` 不维持仇恨。天气、阶段、战况和结算看回执。英雄、后裔、织影者和憎恶默认在 60 秒插入一次砍树指令，其余默认关闭。纯战斗用 `--insert -1`。英雄可用 `--start-stage 2` 或 `3` 调试，跳阶段通关只记 `stage_clear`。批跑时服务器错误写入 `--results`，其余局继续，最终以非零状态退出。装备和食物可覆盖，缺件或装不下须报错。
- `baseline` 按目标选初始季节和时段。四季、春雨、黄昏转夜、夜间、挡路石、12 秒增援和组合条件是压力测试。冬夏还变更初始体温。反季召唤不代表自然刷新。洞穴默认使用地表替身场。守护者加 `--garden`、洞穴骨架加 `--fossils` 可用双分片。织影者用 `--atrium-ritual` 进入双分片真实中庭，从空门开始。女王和憎恶可加 `--shadow-arena` 进原版虚拟房间。船和海冰是人工布置，海战不计完整航行。女王、机体等分段战不计整条终战。多目标需全清。战前还有缺口就记录阻塞、撤退和恢复，不能抬高击杀率。
- **提出的稳定标准，待确认**。按自然可达条件分层，先在开发世界排错，再固定代码和物资，用未调参的独立世界复验。单个条件若要求以单侧 95% 置信下限达到 90% 胜率，零失败也需 29/29（下限为 0.05 的 1/29 次方）。每种条件独立报告，不能用秋季晴天胜场冲抵冬夜失败。另报最低血、耗材、用时、按招式失血和续单结果。不把服务器崩溃、无效环境或超时从总尝试数隐藏。撤退另验安全性。
- 最后在无预置物资的自然世界核召唤、战斗、原版结算和下一节点。预制场无法证明奶奶能从第一天独立推进。

### 分场景批测 / Encounter suite

[批测入口](../playtest/boss_suite.py)对 42 个入口逐个选配装和场地。30 个使用专门的触发或场地选项（`route`），其余 12 个从已布置的战斗开始（`combat`）。前者仍可能由夹具提供钥匙、船只、战利品前置或已到达的房间。战争瓦器人选交七台捕获机接后裔，藏影女王选女王接憎恶，另保留后裔、憎恶各自的单战入口。普通命令 `champion_world.py --boss all` 仍用于通用战斗诊断。

```sh
python3 playtest/boss_suite.py --dry-run --scene baseline winter spring summer autumn dusk night rocks adds mixed
python3 playtest/boss_suite.py --boss crabking --scene summer --timescale 1 --results /tmp/crab-summer-new.jsonl
python3 playtest/boss_report.py /tmp/crab-summer-new.jsonl
```

十种场景共 420 项，396 项生成实跑参数。17 项不兼容黄昏起步，4 项不支持混合场，3 项是原版麋鹿鹅离场的非春季场景，计划中列为 `skip`。生成参数不等于通过。洞穴组的混合条件仍按实际夜间场地解释。四季参数可用于反季压力试验，不表示原版会在该季节自然触发。实跑时使用新的结果文件，每场各开一个本地离线世界。遇到失败、种子重复、代码或版本变化就停止。各条件单独汇总，插单结果也单列。

The suite prints each supported configuration or its skip reason. A results path starts fresh offline trials and must be new. Runs stop on the first failed check. A route tests the listed part of an encounter, with the listed supplies. It cannot establish autonomous preparation or day-one progression.

### 地表夜战和突发增援 / Surface responses

以下规则对应[六个地表入口的战报](reports/boss_trials.md#地表六场与突发增援--six-surface-encounters)。直接战斗只用来测临场反应。自然路线仍需等到对应季节、找到出生点，或完成表中的召唤条件。

- **熊獾。** `prefabs/bearger.lua` 在冬春设冬眠标记。`SGbearger` 的哈欠第 22 帧开始 14 秒冷却，第 50 帧才作用于 25 单位内的玩家。看见计时器刚启动也要躲。蘑菇蛋糕在锅里放红、绿、蓝、月亮蘑菇各一。吃下后查 `shroomsleepimmunity`，通常持续 30 秒，尚有免疫时不用重复吃。奶奶依然会做哈欠动作，提前撤至约 9 单位外，避开紧跟的爪击或砸地。免疫不存在且无可吃的蛋糕时不追。若熊獾失去仇恨、回去冬眠，先核对任务与战场，不能把睡着当作击杀。
- **麋鹿鹅与巨鹿。** `prefabs/moose.lua` 按春季状态置位离场。自然战找春季池塘附近的窝。黄昏转夜不能只靠出发点的地灯。背包用矿工帽换手提灯，亮度不足时戴帽，保留身甲和持械手。麋鹿鹅鸣叫前先收起手中物，确认缴械帧过后再拿剑。巨鹿把下一步的冰冻、重击范围和防寒一起检查。
- **节日巨鹿。** 原版 `SGdeerclops.lua` 的 `laserbeam` 只标了 `busy`。第 18 帧锁方向，19 帧开始沿直线从 1.25 推到 8.75，末端重复到第 30 帧。`deerclops_laser.lua` 的半径是 0.7，命中还要加人物碰撞半径。奶奶查看攻击和激光两个冷却。若下次起手时激光可用，按当前速度提前退到能在 19 帧前抢出射线的距离。起手后换手杖继续退到 10.15 单位外，末次伤害过后再进。冻住、受阻或没有退路时仍可能挨打。
- **巨鹿夜战保温。** 冬夜换矿工帽后，旧配装黄昏与夜间分别因失温掉了 26 和 20 血。新配装带 4 份火腺（`mitegland`，洞穴喷气孔螨虫随机掉落）。出发前核对新鲜度和路程。环境温度不高于 8，体温降到 12 以下且还在下降，或已经受冻时，找攻击间隙吃一份。胃中仍在升温、火腺或火荨麻效果仍生效时不叠吃。缺货、过期或无法安全进食时，应提前安排热源和退路。4 份是试验携行量，尚未证明最小用量。
- **蜘蛛女王。** 产仔时留意最近威胁是否已换成跟随同一女王的小蜘蛛。女王仍在追奶奶时，按原战斗的咬击时机躲开，再打近处的随从。目标暂时为空时核对自己最近的命中和对方挥击，别把仇恨已经转到其他玩家的个体算进来。
- **猎犬。** 地表单挑时，只有一只无主普通猎犬在近处追奶奶，且 Boss 仍在追她，才用闪避后的机会反击。猎犬咬后可能清空目标并吠叫，只有在最近一次攻击后 3 秒内、上一个目标仍是奶奶且还在吠叫时才保留。外围 22 单位的敌群检查只容纳一只，搜索反击目标仍限 12 单位，真正出手还要进入近身范围。重验目标、敌友关系、武器和伤害帧。第二只无关攻击者仍可迫使撤退。麋鹿鹅、巨鹿、熊獾、蜘蛛女王、两种树精、果蝇王和蚁狮的增援专项另查 `guard_own`，猎犬死于 Boss 范围攻击也不能通过这项检查。

- **树精、果蝇王、蚁狮。** [四个入口的实测](reports/boss_trials.md#树精守卫果蝇王与蚁狮--surface-encounters)用矿工帽保留武器手。按原版基础血量核对开战实体，逐笔记录扣血来源、同一实体死亡和击杀归属。有外援伤害即拒收。两种树精只测标准体型，果蝇王直接入场，蚁狮用原版 `StartCombat` 起战。夜间击杀不能证明已在沙尘暴中找到绿洲，也不能代替极端温度暖石触发。

- **蚁狮场的猎犬。** 已在近身交手的无主猎犬有时会在吠叫后改咬蚁狮。若它最近 3 秒攻击过、最近目标含奶奶、4 秒内被她打伤、仍在 4.5 单位内，允许在它丢失目标或改咬蚁狮时继续反击。仅追着补刀来不及。更可靠的时机是它还在追奶奶、进入 8 单位以内且沙刺尚未威胁到她时。优先用两支普通吹箭拦截，提交和出手时都核对目标、手中武器和订单预留。猎犬已经咬到蚁狮时，即使两只都由她击杀，严格单杀也不通过。

The Treeguard tests cover standard size only. The Lord of the Fruit Flies starts in the field and Antlion enters combat directly. Each check requires full starting HP and no outside damage. Carry two plain blow darts to intercept a pursuing hound before it can bite Antlion.

`--field-light` swaps the lantern for a miner hat. `--bear-cakes` adds ten Shroomcakes. `--deer-warmth` adds four Heat Glands. These options change equipment for a direct encounter. The hound check requires Wickerbottom’s own finishing hit.

### 三只变异巨兽 / Lunar mutants

这三场都直接放入满血目标。自然路线还需月亮裂隙、合适的尸体、附身和到场，不能把直接战斗的四季结果当成全年自然刷新。见[逐场证据](reports/boss_trials.md#变异巨兽与伤害归属--lunar-mutants-and-damage-sources)。

- **装甲熊獾。** 避开扇形第一拍后继续沿侧面走，确认后续连拍和砸地结束才上前。旧冬季场两拍各损失 39 血，低到 40。现在低于 72% 血就找空档治疗。长夜带矿工帽，白天能照明时换回铥矿头盔。普通熊獾的防哈欠物资不沿用。
- **晶体独眼巨鹿。** 冰枪锁定前沿侧面绕行。背后两块冰都已投出、眼冰尚在、没有处于挣扎或重新生冰时，从约 8 单位用火杖点燃。六秒硬直优先补血或近身打，避免踩回冰圈。治疗线 76%。夏季环境炎热也可能局部受冻。体温不高于 2 且仍在降温或已受冻时，即使大环境温暖也尝试吃火腺。只有原版升温效果结束、可食用且未保留时才吃下一份。
- **附身座狼。** 看 `flamethrower_cd`，剩约 1.5 秒就绕到侧后。第 20 帧开始喷吐，站在正面再跑通常来不及。用亮茄剑在喷吐侧后连续打出硬直，先处理已经扑到身边的猎犬，不追进冷火。朝奶奶进攻的随从和咬向座狼的猎犬要分开记。另一只生物伤到座狼，严格单杀即不成立。座狼不再追奶奶时，自保任务会结束，玩家讨伐令的续追另验。
- **核对伤害。** 启动器从 `mutantProof` 开始要求原版满血、每次减血的来源和最后一击。原版火杖的点火来源为攻击者，火焰的后续伤害可能没有直接来源。只在奶奶点燃且该次燃烧尚未熄灭时，把该目标的无来源火焰伤害计入并单列。无法排除同一时段叠加的环境火。熄灭后不能沿用旧归属。未启用这套核验的旧回执仍按原口径列出。

All three tests start at combat. A natural possession and the trip to it remain unverified. New trials require full health, attributed damage and a fatal hit. Fire ticks during Wickerbottom’s own ignition are counted separately. Concurrent environmental fire can still confound that attribution.

### 附身座狼单人打法 / Possessed Varg

**找到它。** 查看月亮裂隙和世界变异选项。裂隙已开且本世界尚未登记击败附身座狼时，普通脚印路线会优先出座狼。沿可疑土堆确认终点，辨认普通座狼 `warg`。选开阔陆地，避开海岸、火和会参战的生物。击杀后留在附近，等实际出现 `mutatedwarg` 才进入下一场。变异有原版资格和概率判定，尸体消失也要重新搜索。若目标是核化液，先确认战争瓦器人已被击败，战后再验地上掉落和入包。只打附身座狼无需先打战争瓦器人。

**打包。** 当前供装试验给两把亮茄剑、两套虚空头身甲、手杖、矿工帽、橙色法杖各一，40 支普通吹箭、一本睡前故事、30 份波兰水饺和 4 份火腺。第 53 组冬季用了 32 支箭、1 份火腺，耗时 96 秒。第 27 组秋季曾打光 40 支箭且有外来伤害。这个数量是对照试验的起点，未测最低消耗。先检查科技解锁、可用耐久、书和法杖的理智成本、照明与回程保温。冬季和冷焰都会降低体温，夏季要预留降温手段。四季首过时没有火腺，春季最低体温 −2。新配置加入火腺，未配专门的降温物资。先保留玩家订单所需物品。

1. **走位和吹箭。** 喷吐前侧移，火焰方向锁定后去侧后方。被堵在正面时，前九帧内尝试向背后三单位的可通行位置瞬移。落地后最多保留同一目标 1.1 秒，目标转火、死亡或离开 15 单位立即放弃这次保留。避开冷焰，用亮茄剑打中喷吐循环，观察硬直再追打。没有法杖时依赖步行，20 支吹箭的对照场在秋季和夜里各成功过一次。
2. **先防反咬。** 有手杖和至少四支未预留的吹箭时，观察 22 单位内追来的犬群。喷吐冷却剩 3.1 秒以内时，尝试每次跑 3.4 单位，让跑得更快的狗先追上来。每轮最多主动拉开 2.5 秒，射程内优先开火。无法拉开时，尽量用短距离侧移引导座狼朝犬少的一侧喷吐。每次重新检查落脚点和通路。观察狗的实际目标。被冷焰击中后转咬座狼的犬优先，接着打能一箭收掉的犬。9.5 单位内才考虑吹箭。已经转咬座狼的犬若还在 9.5 到 14 单位之间，且手里有可用的箭，最多等 0.45 秒再挥剑，每两帧复查一次。射出后核对同一支飞箭和同一个目标的伤害，没命中就重新判断，弹药耗尽后切回近战。控制组曾在座狼只剩 47 血时阵亡。
3. **有安全窗口再读书。** 嚎叫第十帧召犬。可用吹箭少于四支、喷吐还在冷却、落点安全且远离其他玩家时，才考虑为读书主动瞬移拉开。估算咬到奶奶前能否读完，附近有其他敌人贴上来就放弃。书只控狗，读完要看入睡和苏醒事件。没有可睡目标、动作被打断、狗醒来或读书后理智余量不足时，回到走位和吹箭。不要把座狼本体当作催眠目标。

4. **硬直期补给。** 血量低于 62% 时先找治疗机会。贴身进食要看硬直剩余时间，还要检查周围能否扑过来的狗。周围很冷且体温已经降到 12 以下，或冷焰使体温降到 2 以下时，检查是否仍在降温或已经受冻。没有其他升温效果再考虑吃火腺。用原版增益确认生效。

**当前结果。** 原速混合场的第 52 组用时 58 秒，最低 105 血。第 53 组春季有一次反咬，严格单杀未通过。

**验收边界。** [这些场次](reports/boss_trials.md#附身座狼与猎犬反咬--possessed-varg-and-hounds)从满血变异体开打。土堆、普通座狼击杀、自然附身、核化液回收和自主制作需要单独验收。对照用户手册 `side.json` 的核化液条目，以及本机原版 build 768513 的 `components/hunter.lua`、`componentutil.lua`、`prefabs/corpses_defs.lua`、`prefabs/warg.lua`、`prefabs/hound.lua`、`prefabs/books.lua`、`stategraphs/SGwarg.lua` 和 `SGwilson.lua`。

With an active lunar rift and mutations enabled, follow tracks to an ordinary Varg, kill it on land without fire and wait for actual possession. Defeat Wagboss first if collecting coolant. The test kit provides two Brightshade Swords, two sets of Void gear, a cane, a miner hat, a Lazy Explorer, 40 darts, Sleepytime Stories, 30 pierogies and four mite glands. The first matching four-season clears used no glands. Spring temperature reached −2. The new kit adds warmth and uses stagger windows for healing below 62% health. It cleared all four seasons at 16× and a mixed fight at normal speed before the latest timing change. A hound bite still invalidated the baseline and extra-hound trials. Winter trial 53 used 32 darts and one mite gland in 96 seconds. The minimum loadout and seasonal travel supplies still need testing.

Flank the fixed breath or blink behind it early. Land planar damage during the flame loop to stagger the Varg. With a cane and at least four spare darts, draw the faster dogs ahead of their leader before the breath locks. Otherwise sidestep to aim the sweep away from the pack. Intercept hounds that turn on their leader, then finish wounded dogs. With fewer than four unreserved darts, a clear howl window may allow a lateral blink followed by a book cast. Confirm actual sleep and watch for immediate wakeups. The direct fixture covers combat only.

### 复用实测装备 / Recorded loadouts

[历史胜场配装](../playtest/fixtures/boss_loadouts.json)按入口保存实测开场的背包、已穿装备、弹药、书、食物、来源场景和种子。用 `--recorded-kit` 只恢复这些物资，保留新世界和指定场景。织影者要另加 `--atrium`、暗影憎恶另加 `--shadow-arena` 才能复现原版场地。藏影女王连战须另加 `--shadow-chain`。暗影棋子从挥锤开始要另加 `--new-moon`。远古守护者的原生围墙花园用 `--garden`。克劳斯从鹿角试开赃物袋开始用 `--stash`。两种中庭外骨架从放第一片开始用 `--fossils`。龙蝇的原生岩浆池用 `--lava-field`。蜂王从敲击巨大蜂巢开始须加 `--hive`。洞穴囚牢用 `--prison`。地表大垃圾堆用 `--junkyard`。毒菌蟾蜍用 `--cap`，巨虫用 `--worm-wave`，石虾群用 `--rock-herd`。猎犬蝙蝠用 `--bat-cave`，洞穴白天另加 `--bat-day`。枯萎岩石大师和枯萎猎犬蝙蝠另加 `--raise-stalker` 才从化石和附身暗影心房开始。四塔用 `--vault-trial`，取钥石加 `--vault-key`。战争瓦器人用 `--wag-arena`，交七台捕获机另加 `--wag-build`，后裔连战另加 `--wag-chain`。大霜鲨用 `--ice-hole`，验交鱼与取靴另加 `--ice-trade`。邪天翁用 `--shoal`，开场船体漏水另加 `--leak`。帝王蟹从原生礁石圈、空槽到打捞用 `--reef`。配合 `--boss all` 时只运行有胜场配装的入口。单独指定无胜场的对手会报错。查全部入口用不带该选项的 `--boss all --dry-run`。此选项与手动指定物资互斥。记录是可复验的一套，并非最低物资，也不保证新环境必胜。

### 不同环境的决策 / Environmental decisions

| 观察 | 接战和续战要求 | 夹具能证实的部分 |
|---|---|---|
| 冬季、冰冻或过热 | 估算安全体温剩余时间，先把取暖或降温点布在战区外，转阶段再次检查。戴矿灯帽时靠身甲抵挡。热源和冷火堆不能放在巨鹿、熊獾的行进线上 | `winter` / `summer` 改变季节与起始体温。记录最低和最高体温，未验证长途补温 |
| 春雨、雷暴 | 保留防雷和烘干手段，潮湿导致武器掉落时先看地面和替补。落雷、湿滑、降温分别核验 | `spring` 要求实际降水。降水不能证明已遇到雷击 |
| 黄昏、黑夜、洞穴 | 提灯放地后核查整段退出路线，手持灯不计武器。矿灯帽耗尽时要有替代光源。离明亮区不得盲追 | `dusk` 允许过渡，普通 `night` 场开局有落地灯。拾荒疯猪、梦魇疯猪、蜂王、龙蝇、原生围墙花园、化石拼装、中庭和暗影房间不送落地灯。暗处采样另记，普通场不复现实洞穴永暗，织影者另测真实中庭 |
| 障碍、海岸、召唤物 | 移动前检查脚下、路径、终点和下一段退路。远离原战区时收回到开阔地，避免把追踪攻击引向基地。威胁消失后重新清点药品、护甲和目标血量 | `rocks` 固定两处障碍，`adds` 12 秒加一只额外敌人，`mixed` 叠加春雨、黄昏、障碍和增援。岩石与怪物分开验证 |

### 海上触发条件 / Ocean encounter triggers

下面按本机原版脚本 768513 核对。大霜鲨已通过冰洞到换靴试验，邪天翁已通过深海鱼群到取喙试验。[帝王蟹](#帝王蟹--crab-king)已从空槽打到绞盘回收贡品并取得开裂珍珠。上船先确认有锚、桨、船补丁和备用照明，记录船体耐久、漏水、风向和回船路线。退潮、融冰、离开巡游区或移除实体都不能判胜。

- **大霜鲨**。冬季找到生成的海冰场和冰钓洞，用海钓竿实际收鱼。管理器在冰洞收鱼事件上计数，每三次触发一次检查。鱼种可随附近鱼群变化，抛竿、咬钩和逃鱼都不能代替成功收鱼。观察场地从 `CREATEDARENA` 变为 `BOSSSPAWNED` 并绑定新目标。第三条鱼上岸后让开洞口，防止出场击退。等 8,000 血的本体出现，奶奶第一击应让场地进入 `BOSSFIGHTING`。冰面随后收缩，沿当前可走的内圈横移。原版生命下限为 1，看到 `defeat` 就停手，待同一实体带上 `notarget` 并开放交易再判认输。五笔普通交易接受游戏称重值至少 150 的海鱼，处于该鱼种重量区间的最高 20% 可换两份 `bootleg`。首次双份还给草图，冬季盛宴活动期间会包进礼物。普通库存耗尽后，另留一条达到重鱼标准的海鱼换一次冰鞋帽，确认商人已结束前一笔交易。参见 `components/sharkboimanager.lua`、`stategraphs/SGsharkboi.lua` 和 `prefabs/sharkboi.lua`。
- **邪天翁**。先查现存目标，再到深海斑鱼群 20 单位内等候。备选方法是在没有活跃目标、刷新计时已结束或剩余不足 10 秒时钓斑鱼。上钩事件走基础值 0.3 的幸运判定，成功会改变候选鱼群，仍要观察实体出现。鱼群名、上钩和击杀分别记录，别追着一群空鱼耗尽补给。参见 `components/malbatrossspawner.lua`、`tuning.lua`。
- **帝王蟹**。月线保留真珍珠并记下另外八格。珍珠给每种颜色加 3，彩虹宝石各加 1，但不能代替珍珠拿天体贡品。蓝色提高冰冻抗性和冰墙耐久，黄色增加炮塔，绿色强化钳子，紫色每两点增加召唤量。先用相同船况对比配色，再改动船距。死亡第 26 帧单有地图卷轴不足以证明月线完成。需核对 `moon_altar_crown`、`hermit_cracked_pearl`，再单独验证绞盘打捞和装船。参见 `prefabs/crabking.lua` 与 `stategraphs/SGcrabking.lua`。

Count landed fish through an ice hole for Frostjaw. At a Malbatross shoal, a hook can change the selected shoal but cannot guarantee a spawn. For Crab King, keep the real pearl in the socket log and verify recovery of the Celestial Tribute separately. Frostjaw has passed on native ice. Malbatross has passed from a native shoal through bill recovery. Crab King has passed from empty sockets through recovery of both quest items.

### 天体英雄 / Celestial Champion

**从哪里开始。** 先按《主线引导手册》C068–C072 找到祭坛连接处，完成装置的第一轮建设，取得约束静电、注能月亮碎片和天体宝球。第二轮工地的原版配方是 `moonstorm_static_item` ×1、`moonglass_charged` ×20、`moonrockseed` ×1。留出一条能撤离落点的路和四格战利品空间，带足以挖开残骸的镐、能腾出双手的光源、武器、身甲、手杖及多日食物。注能材料有时效，开工前看背包和工地已收数量。包里的宝球可能已让任务跳到 C073，所以 C071 和 C073 都查附近的未完工装置。

**奶奶的决策。** 有持书人指令、没有退路、血量或药食不够时不交材料。每次把一种材料送入原版施工栏并确认工地收到，再交下一种。工地换成装置后立即离开 5.5 范围，预留余量。第一阶段现身才绑定战斗目标。战中书单留在候补，强制移动、死亡、失去目标或触及撤退线会中止本次承诺。35% 生命是撤退线。开战检查的 150 点食物回血量只是最低门槛，不能预测三阶段的消耗。

| 阶段 | 看什么 | 怎么做 |
|---|---|---|
| 一阶 10,000 血 | 滚动、停滚冲击、护盾 | 侧移避滚，停滚先等冲击，再靠近。盾开时退开，等收盾。 |
| 二阶 13,000 血 | 旋转、地刺、小虚影 | 手杖直退避旋转，地刺横移，穿过整排小虚影再折返。距离拉开后每段最多走 6，直路过不去时查陆地绕行路径。旋转把双方拉到 60 外时，最多给 20 秒恢复接战。旋转预备超过 0.8 秒或已开始旋转时，距离缩到 9 内就重算，尝试闪到距 Boss 23 处。实测跑速低于 5.8 时在 15 内提前重算，目标半径 29。落点必须在法杖范围内且可通行。 |
| 三阶 14,000 血 | 刺击、激光、扫射、陷阱和召唤 | 刺击等两段，光束等锁点再横移。距离 11 以内且生命低于 75%、身甲耐久不超过 300 或未穿身甲时，锁点后可闪到另一侧。召唤冷却 45 秒，剩 3 秒找退路，尽量在距 Boss 12.5 处等出招，能退到 23 再站定。圈内会反复刷新虚影，先出 20 范围。懒人魔杖有次数、理智足且落点有效时可闪到 22，落点交给动作执行器核实。 |
| 结算 | 三阶死亡、过场、世界计数、残骸 | 拾取启迪碎片和雕像草图，等瓦格斯塔夫取走宝球，再挖残骸，取启迪之冠和升级宝球。核对六块祭坛组件生成，组件留在地上。世界击杀数应增一。要把启迪碎片交给瓦格斯塔夫时另走 C074，本项留在背包。 |

**过场。** 原版在死亡动画后才生成宝球。宝球再等 5 秒启动瓦格斯塔夫的登场。默认未开启月亮裂隙时，瓦格斯塔夫可以再等 119 秒。等待期间继续照明、进食和保温，给整个收尾留 210 秒。过场参考 `SGwagstaff_npc.lua` 的 `capture_appearandwork`。

**环境和装备。** 矿工帽占用头部时仍要保留身甲。火龙果派补血兼保温，夏季优先用冰香蕉冻唇蜜降温。糖豆的持续恢复不能叠加，等效果消失再吃。铥矿甲路线需要多件备用。若已有虚空装备，另可带虚空修补套件，确认血量、敌方冷却和附近虚影后修补。这条打法另有暗影装备前置，不应把装备当作从新世界直接可得的资源。

**按季节准备。** 分开算能回多少血、还能保温或降温多久。冬季出发前看食物剩余热效，预留可换的保暖物和补热地点，预演穿回头甲、身甲后如何维持体温。第 35 场 40 个派中只有 4 个在吃时还能升温。夏季给赶路、三阶和战后等待分别留降温手段。第 36 场 40 杯冷饮在撤退前约 426 秒耗尽。春季检查雷雨、湿度和修甲空档，修补失败后应先确认装备再近身。上述补给与退路要在真实地图复验，当前开战检查尚未能保证覆盖整场。

Budget healing and thermal protection separately. Check how much warmth the food still provides. Reserve cooling for phase three and the cutscene. Confirm armor after a failed repair before closing in again. These are planning requirements still under evaluation.

**天气与移速。** 身甲耐久高于 300 时，白天可用牛帽减缓失温，或用眼球伞防雨、减缓升温。夜里优先照明。火腺来自地下喷气孔旁的地热螨，见《主线引导手册》支线“认认火荨麻叶和火腺”。给奶奶保留生火腺，检查剩余保质期。原版生火腺给不习惯生肉的角色增加 60 点温度修正，持续 60 秒。不要把它当成瞬间加 60 度。奶奶在环境温度不超过 8、体温不超过 12 且正在变冷或已到零下时才考虑吃，已有热效时等它结束。烤熟的火腺没有这项作用。

二阶旋转在第 32 帧根据目标跑速取值，基础 7.6，锁定正常目标时最低约 7.35。手杖跑速 7.5 时余量很小，碰到障碍或连续拐弯仍会被追上。三阶陷阱可让奶奶困倦。红、绿、蓝、月亮蘑菇各一个做蘑菇蛋糕。吃下清除当前困倦，免疫 30 秒，额外抗性持续 480 秒。在二三阶确认已困倦、血量至少 70%、没有短时免疫并有进食空档时才用。实际移速低也可能是其他原因。原版依据见 `prefabs/meats.lua`、`preparedfoods.lua`、`prefabs/foodbuffs.lua`、`components/grogginess.lua` 和 `SGalterguardian_phase2.lua`。

**修甲。** 虚空长袍满耐久 830，低于一半且血量至少 70% 时寻找修补空档。附近有陷阱、虚影或 Boss 即将出手就不修。耐久已降到 300 或以下且仍有套件时，修不了就先拉开，再读实际耐久和背包。套件耗尽后这条保护不再生效。不要把“尝试修甲”计为修好。

Use a Beefalo Hat to slow winter heat loss or an Eyebrella against rain and summer heat. Raw vent mite glands provide temporary heat. Check body temperature and the existing buff before using another. Shroomcake clears grogginess and grants 30 seconds of immunity. Recheck distance during a spin even at full speed. A failed repair leaves the robe vulnerable to the next laser pulse.

**已通过的配装。** [秋季第 31 场](reports/boss_trials.md#天体英雄末段施工与回收--celestial-champion-device-and-recovery)穿虚空长袍、铥矿头盔，手持火腿棒。另带暗影剑 1、懒人魔杖 2、手杖 1、矿工帽 2、黄金鹤嘴锄 1、虚空修补套件 20、火龙果派 40、冰香蕉冻唇蜜 40、彩虹糖豆 28 和三种施工材料。背包 15 格全满，交料后腾出三格，战中消耗装备后再腾出位置。此场用完 20 个修补套件，确认闪现 28 次，不能据此下调物资。法杖靠瞬移拉开距离，无护符。该配装要求先能制作虚空装备。上文的铥矿身甲方案仍是候选打法。

复现开场物资可用下列命令。种子会改变。把 `--timescale 24` 改为 `--timescale 1` 才是常速。只加 `--recorded-kit` 会读旧的直接开战配装，须同时指定 `--moon-device`。

```sh
python3 playtest/champion_world.py --boss champion --moon-device --recorded-kit --scene autumn --limit 3800 --insert 60 --trace --timescale 24
```

**按不同物资复验。** 下面两条命令与[新一轮战报](reports/boss_trials.md#天体英雄四季补给与移动--champion-supplies-and-movement)的第 48–50 场初始配置对应。两套都穿虚空长袍、持火腿棒，带懒人魔杖 2、手杖 1、矿工帽 2、黄金鹤嘴锄 1、虚空修补套件 20、火龙果派 40、蘑菇蛋糕 40、彩虹糖豆 28 和三种材料。牛帽配 20 个生火腺，眼球伞配 40 杯冰香蕉冻唇蜜。均无备用暗影剑。吃掉的食物不只用于回血，也会用于缓解困倦、调温、补饥饿和回理智。旧的 `--recorded-kit` 配装另存。两套新装备都属于开发试验，开战不会自动获得这些物资。

```sh
python3 playtest/champion_world.py --boss champion --moon-device --moon-pack beefalo --scene winter --limit 3800 --insert 60 --trace --timescale 24
python3 playtest/champion_world.py --boss champion --moon-device --moon-pack eyebrella --scene summer spring --limit 3800 --insert 60 --trace --timescale 24
```

Each command fixes a loadout independently of the season. Use `--scene winter spring summer autumn` to compare one pack across all four seasons. Leave out `--recorded-kit` when choosing a new pack.

**冬季长战。** 把赶路、施工、战斗和剧情等待都计入食物寿命。即使全程干燥且处于零下，一组全新火腺约 3072 秒就会触及奶奶的拒食线，增加同一批的数量无助于延长使用时间。夜间换矿工帽时另算失温风险。第 58 场最后一次吃火腺在 2831 秒，战后最低体温 −20。没有该场新鲜度记录，原因尚未确定。

**备用补热。** 原版手册 `side_ref_firenettles_dried` 要求采下成熟火荨麻叶，晾一天。干叶不腐烂，直接吃会触发火毒。按 `prefabs/driedplants_defs.lua` 和 `prefabs/firenettles.lua`，每次基础代价为 3 血和 5 理智，给温度计算增加 60 的修正，持续 60 秒。体温不会立刻升高 60 度。只在体温不高于 12、环境温度不高于 8、没有正在起效的补热效果、没有可用火腺、生命至少 85%、理智至少 55 时考虑。普通攻击与走位仍优先检查躲招窗口。用 `--moon-pack nettle` 将牛帽包中的 20 个火腺换成 20 份干叶。

**绕障与闪现。** 二阶旋转必须考虑闪现后下一段路。优先选择还能顺着远离方向跑出 14 个单位的干地，找不到时保留已检查的近处落点。常规攻击被地形挡住时，短程绕障会优先选择可重新出手的位置，超过 12 个单位后不再为了疏通攻击路线继续远离。真正的躲招不受这个距离限制。

**闯入与回收。** 开工前先排查猎犬、蜘蛛巢和可能切断退路的水岸。已开战时，在 Boss 招式安全空档，只自卫攻击近处正在追奶奶、没有领主且可合法攻击的普通猎犬。猎犬转向或变友军立即取消。三个施工材料栈只腾出三格，四件奖励至少还需再腾一格。第三阶段死亡后暂停日常收集，等掉落和过场，拾取前检查容量，拾取与开采重新查陆路。遇阻先找短程绕行，若无路且还有法杖和理智，再检查战利品附近的落脚点。走不通时暂停该目标，继续检查其他掉落。混合环境仍可能出现旁怪伤害，必须核对 `moon_solo`。

For long winter fights, include the journey and the post-fight wait in the food budget. Dried fire nettles keep indefinitely but cost health and sanity. For a separate defence test, add `--moon-hound` to a device command. Twelve seconds into phase three the fixture introduces one hound targeting Wickerbottom. The extra check requires her killing blow on that hound. All boss damage must still come from her.

**试验边界。** `--moon-device` 提供第二轮工地和初始物资，战斗、转阶段和结算使用原版实体。不强设 Boss 仇恨、不补货、不替奶奶挖矿。该场不能证明她能自己探索到月岛、完成之前的祭坛与月暴任务，或带着战利品回家。原版依据见 `prefabs/moon_device.lua`、三份 `SGalterguardian_phase*.lua`、`prefabs/alterguardian_phase3dead.lua` 和 `components/moonstormmanager.lua`。[逐场记录](reports/boss-20261217/device.jsonl)

The device trial starts with the second construction site and a stocked inventory. Wickerbottom supplies one static charge, 20 infused moon shards and one celestial orb. The game spawns all three stages and chooses their targets. Clear the 20-unit summon circle before attacking again. The trial checks her damage, the world counter, mining, four recovered items and six altar pieces on the ground. Exploration, earlier construction, supply gathering and the trip home remain separate tests.

### 帝王蟹 / Crab King

[实船记录](reports/boss_trials.md#帝王蟹--crab-king) · [战斗逻辑](../autonomous_wickerbottom/scripts/wicker_combat_crabking.lua)

**主线准备。** 按《主线引导手册》C057、C058、C059、C106 和 C107 核对准备与回收。完成隐士之家前三轮修复、友谊至少 10，取得完整的 `hermit_pearl`。在隐士商店买夹夹绞盘蓝图需空瓶子 1，读图后用木板 2、石砖 1、绳子 2 制作。先装绞盘，留空位给重物，再出海找礁石圈。船上带锚、桨、镐、补丁和照明。春雨加避雷。避开会漂移的风帆，保留能走到船沿的空间。先查空槽和补给，再交珍珠与宝石。

**配色和代价。** 第九格会立即激活，珍珠进入中央第 5 槽。以下是原版脚本值，涉及的颜色点数都已计入珍珠每色加 3 的效果。

| 另外八格 | 战斗变化 | 单人取舍 |
| --- | --- | --- |
| **绿宝石 ×8** | 绿 11，最多 10 只钳子，每只 1,000 血，打人基础伤害 90。冰墙 100 血，每次修复 125，普通随从 4 只 | 目前打通的配色。别逐只清钳子。保留头盔，吹排箫控随从，连续打墙和本体。 |
| 紫宝石 ×8 | 紫 11，每轮冰场有 8 只普通随从，低血另有骑士。蓝、橙、红和黄各 3 | 普通冰墙 100 血。优先在船上打墙与本体，避免踏冰后被包围。 |
| 橙宝石 ×8 | 橙 11，每次修复可回 425，受击时修复动画回退幅度缩小。紫 3，普通随从 4 只 | 适合能在嘲讽期内打掉足够血量的打法，长时间脱离会吃亏。 |
| 蓝宝石 ×8 | 蓝 11，冰墙 900 血，破墙后约 3 秒开始退冰 | 多带弹药，谨慎上冰。 |
| 红宝石 ×8 | 红 11，炮弹基础伤害升到 100，直接命中船体扣 50 并可造成中漏 | 对单船风险大。红点数在 4 以内时，迫击炮这条伤害路径不额外开漏。 |

本体 12,000 血。打满 1,500 累计伤害且血量降至 90% 以下，原版脑开始检查结冰条件。读 `cast_pre` 和 `cast_loop`，留意推船浪和喷泉。冰墙出现期间检查 `notarget`，击破一根冰柱可连锁破坏邻柱，首根移除后可重新锁定本体。蓝 3 时约 19 秒后结束冰场。嘲讽计时 10 秒，随后能修复。橙 3 时每次恢复 125，修复可在特定动画窗口被打断。优先按实时状态判断，不能只按秒表放箭。

**甲板远程打法。** 礁石场用背包、铥矿头盔、黄金鹤嘴锄，另带两顶备用铥矿头盔、浮木桨、矿工帽、排箫、20 个船补丁、16 份火龙果派、6 份蔬菜鸡尾酒、3 颗发光浆果和 200 支吹箭。另带真珍珠和八绿。先挖挡路的海蚀柱，再贴船沿逐件给予，九个槽逐个核对。拉开后按射程划近，近身时下锚。在船上破墙，不踩冰。先封漏，生命低于 72% 时吃派，船体低于 55% 用补丁修。夜间优先吃浆果保留头盔。两只以上普通小蟹进入排箫范围时，按睡眠抗性和上次演奏时间决定是否吹奏。本体低于 35% 后，冰场会多一只骑士。紫 3 时骑士落地睡眠抗性 12，第一声排箫只积累 10 睡意，观察到仍醒再补吹。它旋转时每秒前进 8 单位，持续 0.7 秒，船沿被撞可能落水。蟹死后先清干扰升锚的残兵。蟹钳绕船时会贴近船沿，长动作容易被打断。船体超过 35% 且路线畅通时，优先在船心修船。若船体已经很低，先就地抢修。

**投入前复查。** 这套打通过的装备昂贵，200 支箭是开发备量。现有程序检查船体至少八成、甲板退路、空绞盘、锚、无在推船的帆、桨、至少四个补丁、治疗预算 200、护甲和武器，满血蟹最低需 132 箭。最低准入量不保证足够。八蓝已实测 160 箭不足。冬季第 35 场虽胜，修船耗完 20 个补丁，16 份派吃完后仍有失温。没有返航储备时不宜照搬这一背包。战前要另查桨和镐的耐久、头盔、照明时长、天气与备用补丁。绿宝石不足时不要默认其余颜色等价。

**加量方案。** 小猪包比普通背包多四格，走速降为 90%。试过带五顶铥矿头盔（含身上）、28 个补丁、20 份火龙果派、10 份辣椒炖肉，其余同上。春雨有成功记录，冬季仍在护甲耗尽后死亡，暂保留普通背包作为复验基线。

**回收。** 单杀后第 26 帧检查掉落。追踪这次掉落的开裂珍珠和 `moon_altar_crown`。贡品沉入 `underwater_salvageable` 后，要把绞盘中心移到标记 2.5 单位内，船心进圈可能仍会落空。放爪、等升起、取下、放在原船甲板，另查开裂珍珠的持有人。打捞时绕开睡着的骑士，清醒后仍需防旋转。地图卷轴和普通战利品不能证明贡品已经上船。

The tested approach uses eight green gems, spare helmets and ranged fire from the deck. Glow berries let her keep a helmet on at night. For C058, socket the real pearl and eight gems only after fitting the winch and stocking the boat. Break a nearby ice wall when the king cannot be targeted. Watch for healing and drifting. Align the winch itself with the submerged tribute, lift it, take it off the hook and stow it aboard. Verify the cracked pearl separately.

依据为本机 768513 的 `prefabs/crabking.lua`、`brains/crabkingbrain.lua`、`stategraphs/SGcrabking.lua`、`prefabs/mortarball.lua`、`prefabs/winch.lua`、`components/submersible.lua` 和 `tuning.lua`。


复用第 20 场装备，新世界种子另记。原速改用 `--timescale 1`。

```sh
python3 playtest/champion_world.py --boss crabking --reef --recorded-kit --scene mixed --limit 580 --insert 8 --trace --timescale 10
```

### 邪天翁 / Malbatross

**[实船记录](reports/boss_trials.md#邪天翁--malbatross)**。手册主项看奶奶的 `killed` 事件，两个子项分别看发现 `oceanfish_shoalspawner` 和取得一只喙。试验从鱼群外 24 单位开始，验证划入、到场或钓出、单杀、原船取回本次掉落的喙。未验从岸边寻鱼群、收羽毛和回航。

**出航清单。** 第 13 场采用有锚、普通避雷针、无帆的船。带浮木桨、3 块船补丁、海钓竿、椭圆浮标、雨天假饵、80 支普通吹箭、两套铥矿甲盔、矿工帽、火腿棒、16 个火龙果派和 6 杯蔬菜鸡尾酒。无雨白昼场用红色旋转亮片，黄昏和夜间场用蓝色。进场前为喙留出背包位置。第 24 场混合减配通过，去掉备用甲盔，保留 55 支箭、2 块补丁、6 个派和 2 杯蔬菜鸡尾酒。杀人蜂另耗一箭，遇到杂兵别只带 50 支。海钓、补漏和打杂兵都会打乱预期耗时。

**接战决策。** [正式逻辑](../autonomous_wickerbottom/scripts/wicker_combat_malbatross.lua)在甲板上寻找 40 单位内的鱼群。主动接战前检查收帆、有锚、有装好钓具的海钓竿，春季或下雨时还要查避雷。船体低于 55%、缺桨、缺补丁、弹药不足或没有安全横移点都不接。另查武器、护甲、至少 160 治疗量及当前指令。已经遇袭时按剩余血量估算弹药，省去诱鱼检查。先补漏，抬锚过程中不要走动或换武器。210 秒未到场就停止续抛，最多再等 20 秒收竿，一个游戏日内跳过这群鱼。75 秒没有命中机会或死后 75 秒未完成打捞也要报告失败并重新评估。

1. **找鱼群。** 首次计时为零，管理器每次只查打乱后前一半鱼群，数量向上取整。进入一群斑鱼的 20 单位内不一定触发。若没出现，换一群或在边缘钓鱼。成功触发时，核对敌人的 `feedingshoal` 和到场动作 `arrive`。默认再生计时是 10 天上下浮动 5 天，要查实际世界配置。
2. **保船。** 甲板上的落脚点要随船移动。每次出手前重查同一船体、漏水、手持装备、目标距离和落脚点。它进入 `swoop_pre` 后到第 11 帧才停止追踪，随后以每秒 15 单位冲 1 秒，沿途每约 0.1 秒检查半径 2。让冲线避开桅杆，锁向后往侧面走。撞上可破坏的桅杆会推船、毁桅。普通攻击和 `wavesplash` 的伤害判定在第 29 帧，朝向前方约 3.5 单位命中船时会推船并对有船壳组件的船造成 5 点伤害，落在水面上还可能打出三道浪。
3. **输出与取喙。** 满血 5,000，按每支普通吹箭实伤 100 估算需 50 次命中，预留落空和额外威胁的弹药。实测用吹箭，离开射程就走向船沿或起锚追赶，重新接敌后下锚。近战短打只作待验备选。潜水后它可能在远处重新出现，暂停出手，别让近战追击把奶奶带离甲板。先核对死亡与伤害归属，再划到掉落点捞取这次掉落的喙。丢目标和重新选鱼群不能当作击杀。

Search multiple shoals. A hook can influence the selection. Keep an oar available even with a mast, dodge across the locked swoop line and check the hull before firing again. Verify the kill and the recovered bill separately. Trials started aboard a supplied boat 24 units from a natural shoal. Wickerbottom patched a leak, rowed in, fought from the deck and retrieved the bill. Building the boat, finding a shoal from shore and returning home remain open.

复用第 13 场配装，在新世界复验。原场种子 1401787230 仅用于核对记录。

```sh
python3 playtest/champion_world.py --boss malbatross --shoal --leak --recorded-kit --scene mixed --limit 420 --trace --insert 8 --timescale 10
```

依据为《主线引导手册（客户端版）》的“邪天翁”“认一群深海斑鱼”“捞起邪天翁喙”，以及本机 768513 的 `components/malbatrossspawner.lua`、`prefabs/malbatross.lua`、`stategraphs/SGmalbatross.lua`、`simutil.lua`、`tuning.lua`。

### 大霜鲨 / Frostjaw

**终点是认输。** 冰钓洞、鲨鱼和商人都要来自同一原版场地。奶奶不攻击已认输的商人。手册支线“换一只出逃腿靴”另要求交易、确认库存变化、拾取。普通开荒没有这条指令时，不因路过冰洞主动开战。

**备料和开场**。冬季原生海冰半径 24，战斗中通常每 2 秒减少 0.1，部分动作会暂停收缩，最小 10。其他季节原生小场实测半径 10。到场测内圈的可通行地面和退路，不用陆地的直退 12 单位判据。夹具从冰洞旁约 3.7 单位起步，未验证从海岸造船、定位、靠岸、撤离和返航。

| 用途 | 已实测的准备与决策 |
|---|---|
| 触发 | 一支空海钓竿，无需浮标和鱼饵。抛向冰洞中心，空钩留在洞中。鱼上钩后，高张力松手，低张力或停止挣扎时收线。原版出现收鱼动作才起鱼。只按冰洞累计的成功次数计数 |
| 输出 | 普通吹箭单发 100，8,000 血打到 1 至少 80 发命中。带 120 发留出打断、落空和猎犬的余量。手上先拿火腿棒通过通用近战预检 |
| 防护 | 铥矿甲和皇冠各两件，矿灯帽一顶，懒人魔杖两支。黄昏和夜里优先免手持照明，保留胸甲。出场范围 5 内可能被击退，落地先查冰面 |
| 续航 | 火龙果派 20 份、蔬菜鸡尾酒 10 杯。派吃热的，检查剩余热效，避免上一份还在生效时连吃。有旧派可治疗不代表有热食可以回温 |
| 换靴 | 第一条合格的活海鱼上冰就捡起来，再继续钓。按鱼种、重量和钓鱼人核实归属，交鱼前查商人是否接受。第一笔换靴后库存应从 5 变成 4。原版可能给两只，支线只需收回一只。特重鱼草图、礼物与换冰鞋帽另验 |

**战斗**。第一击后确认冰洞消失且管理器进入战斗。普通横扫从第 16 帧开始判定，二连击起手更快。先拉开，三连结束再出手。鱼雷冲刺秒速 16，沿途半径 3 有伤害，横移避让。只见背鳍时目标无敌，不浪费弹药。跳跃前摇仍会预判玩家位置，起跳后方向和距离才固定。起跳早期向侧面瞬移约 5.2 单位，避开第 20 帧的落点攻击。趁它倒插冰面时连中三次，观察 `dive_dig_stun` 再追加输出。钻冰被打中的短动画本身不能再次打断，等它回到可打断动作。战斗时远离冰缘，小场不要沿鱼雷轨迹追出内圈。

**交易阈值**。游戏内部重量至少 150 才能换普通库存。双份奖励用的是鱼种重量区间中的位置。以实测鱼种 `oceanfish_medium_2` 为例，范围 172.41–228.88，达到 80% 的理论界线为 217.586，游戏称重到百分位，因此至少 217.59。第 2 场 208.73 只换一只，第 3 场 226.81 换到两只。交鱼后核实新靴子的持有人。最后一支吹箭用完后，原版拾取会把靴子直接装备在空手上，单查背包会漏报。参见[逐场复盘](reports/boss_trials.md#大霜鲨--frostjaw)。

**站位与减配。** 靠近冰缘时先绕到商人朝向圆心的一侧再交鱼。原版朝交鱼人方向抛靴，左右随机偏转最多 30°。落地后确认在可通行冰面再捡。常速春雨混合第 18 场只带一套甲、一支魔杖、90 支吹箭、12 份派和 5 杯蔬菜鸡尾酒，最终用了 83 箭。夏季第 16 场带 80 箭恰好用完。有猎犬干扰时，80 箭连理论用量都不够。

以下分别复验标准装备和常速减配。两条命令都会生成新世界。仅验认输时去掉 `--ice-trade`。

```sh
python3 playtest/champion_world.py --boss sharkboi --ice-hole --ice-trade \
  --recorded-kit --scene winter --limit 530 --timescale 10 --trace --insert 8
python3 playtest/champion_world.py --boss sharkboi --ice-hole --ice-trade \
  --scene mixed --limit 530 --timescale 1 --trace --insert 8 \
  --worn armorruins ruinshat hambat --kit oceanfishingrod orangestaff minerhat \
  --food dragonpie=12 vegstinger=5 --books --darts 90
```

Use the generated fishing hole. Keep the first qualifying fish. Wait for three fish to land, stop attacking at 1 HP and verify the original shark becomes a trader. Blink sideways after takeoff and interrupt the dig three times. Trade from the center side and check ownership of a newly landed Bootleg, including the hand slot. The reduced kit used 83 of 90 darts in one normal-speed mixed trial. A normal trip to and from the ice still needs verification.

依据为《主线引导手册（客户端版）》支线“从冰洞引出大霜鲨”和本机 768513 的 `components/sharkboimanager.lua`、`components/oceanfishingrod.lua`、`components/weighable.lua`、`prefabs/oceanfishdef.lua`、`prefabs/sharkboi.lua`、`stategraphs/SGsharkboi.lua`。

### 天体仇灵 / Celestial Revenant

**先查中央是否已有三级机。** 还没有三级机时，带一级一台、二级五台和一台空机到工作台。已有三级成品要走下节的顺序，提前装中央。原版是外围六个位置全部装好而中央仍空才尝试召出仇灵。一滚五飞是为下一战选的配比。参照《主线引导手册》天体线 C097–C101 和本机 768513 的 `wagpunk_arena_manager:CheckConstructCompleted`、`gestaltcage:Capture`、`SGwilson` 及 `SGalterguardian_phase1`。

1. 穿亮茄盔甲、亮茄头盔，拿火腿棒。另带一套亮茄甲盔、暗夜剑、步行手杖、矿工帽、饺子 20、火腺 10 和冰香蕉冻唇蜜 10。加七台机器正好 15 格。成品机已在包里，空机留在手边。数量是测试携行量。
2. 观察到 C098 且到达工作台后，逐台交给瓦格斯塔夫，等他腾手。检查实际无人机，预留中央。如果猎犬追来，先防身再交机。冬夏按体温和现有效果决定是否吃东西。夜间到场要求已戴可用的亮茄头盔。
3. 等原版刷出满血仇灵。横移躲滚动，停滚后再接近。遇盾停刀，等砸地结束再追击。倒至 1 血时，锁定属于本体且可捕获的核心，换空机扑捕。错过窗口、核心复起就继续打。
4. 原版先触发 `captured`，再消耗空机，在奶奶脚下生成新机。跟踪该物品，亲手拾取并确认归属。回到同一实验场，交付后等中央插槽接通、拉杆伸出且可点。丢失、被抢、撤单或死亡均不能报胜。这里暂停补给，未验证自动备齐下场物资。

Carry one level-one cage, five level-two cages and an empty cage. Leave the center empty while installing all six drones. Sidestep rolls, wait out shields and pounce on the exposed core at 1 HP. Pick up the exact cage created by that action, bring it back to Wagstaff and wait for the center socket and lever. A prepared level-three cage follows the earlier insertion order below.

```sh
python3 playtest/champion_world.py --boss alterguardian_phase1_lunarrift --revenant-site \
  --scene autumn winter spring summer --timescale 16 --limit 1100 --insert 8 --trace
```

### 战争瓦器人 / Wagboss Robot

**当前连战配装。** 先找珍珠岛的实验场，核对任务、屏障范围和同场玩家。试验从 C101 已激活、七台机已捕获、整套物资已带到工作台开始。要从零出发，还要完成捕获、制作打包纸、备齐装备与食物和海上运输。以下数量是[实测携行量](reports/boss_trials.md#自行打包与实验场连战--packing-for-both-arena-fights)，不能据此认定是最低需求。

1. 出发时穿坎普斯背包、亮茄头盔，手持满耐久亮茄剑（200 次）。带亮茄盔甲、10 份亮茄修补套件、5 支满耐久懒人魔杖、180 枚亮茄炸弹、40 份新鲜火龙果派、20 杯蔬菜鸡尾酒、8 份发光浆果、1 张捆绑包装纸。另带装满的一级捕获机 1 台、二级 5 台、三级 1 台。15 个随身格加背包 14 格，按满堆计算占 27 格。夜战按原版光效和可食用浆果续光。
2. 装配时如果无主猎犬追到工作台，暂停交付，用手里的亮茄剑击杀，再读已安装的核心与外围数量。交完七台后剩 20 格物品。选两组满堆炸弹和两支满耐久魔杖，在工作台处用 `BUNDLE` 打开包装，把四组物资转进去，执行 `WRAPBUNDLE`。包装纸和四组物资变成一包，剩 16 格。把所有物品转出背包、穿甲，检查 15 个随身格、140 枚散弹和包内物资，再拉杆。受订单或打击中断时取消未封好的包装，重新盘点。
3. 身上腾出三格后，丢掉导弹锁定再补给。离机体超过 18.1，处于导弹阶段或刚进入失锁后的短窗口，检查落点、危险与空位。执行 `UNWRAP` 后包装本身也让出一格。按本次新生成的四个实体逐件拾取。核对实增 40 枚和 40 次瞬移。场内没有补发物资。过早回头、只捡到一部分、旧包或少一支满杖都不能按完整补给计。
4. 机械腿挡住超新星时仍要检查脚下裂隙。原版 `prefabs/wagboss_util.lua` 先乘月亮伤害倍率，再减位面防御之和的四分之一。以每秒 25 点为例，完整亮茄套装约为 `25 × 0.75 − (10 + 10) / 4 = 13.75`，虚空套装约为 20。两者都要找完好的地面。亮茄甲反伤也可能记在奶奶名下，不能把全部本人伤害事件当成挥剑次数。

**预期战斗中遇犬时。** 常见普通猎犬 150 血。带两支普通吹箭（`blowdart_pipe`），命中各 100。八距离内只打正在追击的无主敌犬，不追出结界。确认箭真的命中，攻击间隔重新看 Boss，尤其留出重砸、瞬移和找掩体的时间。机体连续踩踏时，离机体超过 4.8 且没有其他迫近的威胁才允许射击。后裔冲刺前摇只在头 0.45 秒考虑射箭。来不及就先避险。第 122、129 场就有猎犬死于后裔重砸或冲刺的记录。原版掉落和战斗目标完成情况与亲自清犬分开核验。

- **四杖 180 弹**用一格换两支吹箭。适合炸弹消耗大的局。第 118 场剩 3 次瞬移，第 121 场用光魔杖，后裔剩 566 血时死亡。
- **五杖 160 弹**用一组炸弹换箭或温控食物。出发仍占 27 格，封包里仍是 40 弹和两杖，穿甲后 120 弹、60 次瞬移可用。第 124 场用尽 160 弹，余 30 次瞬移。被打断的瞬移须查受击时间和杖耐久，如果没消耗则重新检查危险与落点，不能凭动作发出就记成功。详见[吹箭与五杖试验](reports/boss_trials.md#实验场吹箭与五杖--arena-darts-and-five-staves)。

When hounds are likely, take two plain darts. Replace either one staff or one stack of bombs. The second option leaves 120 loose bombs and three ready staves at the lever. Keep the two remaining staves and 40 bombs in the bundle. The hound can still die to a slam before two shots are possible.

**冬夏换一格。** 穿甲后只有 15 个随身格。冬夏批测默认把第五支杖换成一组 20 份温控食物，封包仍放两支满杖。拉杆前有 40 次可用瞬移，拾回后总预算 80 次，普通配装共 100 次。机体残血时就要看剩余次数，给后裔的冲刺、重砸和掩体转移留余量。第 111 场曾耗尽 80 次，后裔仍有 1,261 血。冲刺前摇中，若能瞬移且相距不到 4.25，约 1.33 秒就尝试横切，留出转身、施法和传送的时间。后裔余血不超过 5,000、可用瞬移不超过 12 次时，若脚下完好、距离在 5.6–9.8 之间且对面有安全落点，原地引重砸，省下一次调整方向的瞬移。20 份是按一组满堆备货，目前没有测出最低安全数量。

- 冬季带洞穴地热螨掉落的火腺（`mitegland`）。环境温度不高于 8，体温不高于 12 且仍在下降，或已挨冻时，检查已有保温效果。火腺效果仍在、食物正加温或有火荨麻毒素时不重复吃火腺。
- 夏季用一根洞穴香蕉加三块冰做冰香蕉冻唇蜜（`frozenbananadaiquiri`），别加树枝。距过热不足 7 度且仍在升温，或已过热时，检查还有没有降温效果，再吃一份。温度检查会在装配、导弹失锁、转场和后裔收招时执行。危急时优先保命，出手前重新检查订单预留、可食性和体温，吃完检查实际效果。
- 装配增援和战斗增援分开测。交战中只对付追到 3.5 距离内的敌对无主猎犬。夜间若 5 距离内有追来的猎犬，先推迟提前补光，剩余光照不足 2 秒仍要应急续光。检查到猎犬的路径是否穿过炸点，安全时留剑等下一刀，每次挥剑前重读 Boss 动作。机体发信号、踩踏和导弹优先躲。后裔冲刺收招 0.4 秒后或嘲讽最初 0.7 秒可出刀，重砸引位和超新星找掩体优先。猎犬反咬 Boss 即使最后通关也失去单杀证据。见[逐场核验](reports/boss_trials.md#实验场温控与交战增援--arena-temperature-and-reinforcements)。

For winter and summer, swap the fifth staff for 20 mite glands or frozen banana daiquiris. Pack two of the remaining four staves. That leaves 40 blinks available at the lever and another 40 in the bundle. Confirm the food actually changes her thermal state. Against a hound, keep the sword ready only while the boss leaves room for another swing. Check both who killed the hound and whether it hit the boss.

The new route starts with the seven filled cages and supplies already at the workstation. Pack two full bomb stacks and two fresh staves before pulling the lever. Open the bundle with three free slots during a safe missile window and recover each new item. A leg can block a nova while the tile underneath still burns. Check the surface and healing budget separately. Native actions follow `components/bundler.lua`, `components/unwrappable.lua` and `SGwilson`.

**春季第 49 场首次连战通关。** 从已备齐七台捕获机的 C101 开始。奶奶交付、换甲、拉杆，击杀机体及原版接手的天体后裔，实验场解锁。秋季相同装备败在第二战。复测使用下面第 4 条命令，默认加载第 49 场的背包。仅测机体时默认加载第 28 场的装备。

**装配顺序取决于手上有没有三级机。** 旧夹具直接放机体，4 秒脱战。新入口从珍珠岛原版实验场开始，预置瓦格斯塔夫的场地与地板。手上已有三级机时，先交一台一级、一台二级，第三次交三级，确认中央机体已装核心，再交剩余四台。每次都等瓦格斯塔夫安装完成，检查实际生成的滚动和飞行无人机。六个外围位置至少各有一种，原版允许其余四个位置自由搭配。第 27–30 场用了三滚动、三飞行。第 49、50 场改用一滚动、五飞行，两个实验场均可启动。

**如果手上没有三级机，装满外围会引出仇灵。** 第 4 场先交完六台再给三级，杠杆虽然能拉，仇灵在机体转敌对之前就击杀了奶奶。此时要先处理仇灵和捕获任务，再回来装核心。仇灵夹具已覆盖捕获后回场装核心。机体连战仍从七台成品开始。两段之间的补给和衔接待验。开战前把战斗补给转出背包，换上护甲。两场之间没有出场补货机会。

**早期虚空套装配（对照）**。一级一台、二级五台、三级一台，交付顺序为一级、二级、三级，再连续四台二级。只留一个滚动单位，避免与第二台连接电网，代价是增加飞行弹。用虚空套装和一把亮茄剑，把备用剑和皇冠腾出的格子留给弹药与魔杖。满包时最后一组补给先拿到鼠标上，与物品栏里的长袍交换，再穿上长袍，复核背包已空、护甲已装备，才能拉杆。不要把有物资的背包留在屏障外。

**已测到的伤害。** 机体有 22,500 血和位面减伤。实测亮茄剑基础每刀约 56.79，亮茄炸弹每次命中 200。若全靠炸弹且机体不回血，至少要命中 113 次。预留亮茄剑给近战和后裔。在场内找有余量的投掷位置，避开玩家、设施和未落地的己方炸弹。连续输出会提升威胁，普通攻击间隔从 3.5 秒缩到 2 秒，最高威胁时两轮导弹发射仅隔约 1.5 秒。

| 触发血线 | 原版启用的特殊动作 | 奶奶下一步 |
|---|---|---|
| 开场至 95% | 以普通踩踏为主 | 看 `stomp` 第 27、29、30 帧。离机体中心至少 3.3 加角色半径并预留移动余量 |
| 95% | 暴走、跃击 | 起跳前摇约 1.87 秒时用懒人魔杖向场内瞬移。直跑会被继续追踪。`leap_pst` 第 4、6、7 帧都有踩踏判定 |
| 75% | 导弹和连续弹幕 | 三枚会追踪体温。在屏障内移到距机体 21.5 处等初始索敌失败，再等约 4.4 秒。若已锁定，趁机体站定用炸弹打到 65% |
| 65% | 接管无人机 | 重新检查滚动、飞行单位的目标和奶奶两侧的退路 |
| 60% | 接管、暴走、跃击 | 躲落点时避开滚动单位的冲线 |
| 40% | 接管、导弹、弹幕、轨道打击 | 在信号前摇时先和机体拉开，见光束预警再瞬移。初击有 50 位面伤害，半径 3 加角色半径内会持续灼烧，机体进入光束则每次回 5 血 |
| 30% | 接管、暴走、跃击、轨道打击 | 起跳后沿光束外侧移动，不在落点吃东西 |
| 25% | 暴走、跃击、导弹、接管、轨道打击，连续弹幕关闭 | 只在本轮判定结束后出手。先找三条机械腿可能落下的位置，再转入后裔战 |

**导弹索敌。** 初始搜索半径 18，飞行中每秒还会重选一次，搜索范围包括当前弹着点附近 8 个单位。落点选在场内，距发射者 21.5，离屏障至少 1，避开不可通行点和禁区。发射时看到原版 `missiles_target_fail` 才能确认这一轮没锁定。第 16 场证实过早回头仍可能被命中。附近有其他热源、魔杖耗尽或施法被撞断时，先看落地时间与剩余护甲，不能假定必定脱锁。

**验收分开记录。** 机体由奶奶击杀，死亡动画第 159 帧检查废料与专属草图、三个机械腿以及管理器接手同一只天体后裔。齿轮和电子元件各只有一半概率。不能用机体消失、试验场重置、手放三腿或单测后裔推断连战完成。战后回收与最终世界解锁另查。

**装包实测**。实验场第 27–30 场各一季。两把亮茄剑、两顶铥矿皇冠、一件虚空长袍、一根手杖、两支懒人魔杖、120 枚亮茄炸弹、40 份火龙果派、20 杯蔬菜鸡尾酒和 10 份虚空修补套件。装配组另背背包，带三级一台、一级二级各三台。最低血量依次为 30、38、55、75。第一战结束时魔杖只余 2、1、7、0 次，不能把这套装备当成连战的充足预算。[逐场消耗和失败记录](reports/boss_trials.md#战争瓦器人--wagboss-robot)

**第 49 场旧配装**。一把亮茄剑、虚空长袍和兜帽各一件、手杖、三支懒人魔杖、160 枚亮茄炸弹、40 份火龙果派、20 杯蔬菜鸡尾酒、10 套虚空修补工具。配合一滚动、五飞行。春季转场还剩 66 枚炸弹、22 次瞬移和 33 份派。第二战打完所有炸弹，最后靠剑收尾。秋季转场还剩 58 枚、19 次和 28 份，全程吃了 28 份派，仍在冲刺时倒下。实战要盯住完好地格、能否绕至背面、是否留有躲避下一次冲刺和爆发的手段。两次结果还不足以给出安全下限。

**后裔的重砸**。后裔转向每帧最多 2 度，目标绕到背面超过 90 度时停止跟随。第 34 帧锁方向，第 43–44、76–77 帧两轮判定。第 59 帧起正面地格出现扇形裂隙，一路直退即使躲过拳头仍会灼烧和减速。第 37 场起，嘲讽时把后裔引向场边，重砸开始后立即瞬移至其背面。优先找距离约 7 的完好地面，那里还有投弹的空间。没有合适位置就尝试其他角度和距离。等第二击结束再近身。场内超新星会从场地中心搜索 40 单位，优先让一条落地机械腿挡在奶奶与后裔之间。场外单挑的 25 单位打法不适用于这里。第 37 场躲过三次爆发，第四次死亡。落点和掩体必须每一轮重算。每条腿的遮挡角取决于后裔到腿的距离。朝背面 1.7–3.8 处选点，并调用原版遮挡判定。必要时先跳到中途。不能把成功瞬移当成已经躲过爆发。

**别在转场停下来**。第 44 场机体死亡后不到一秒，之前发出的光束命中，奶奶没能等到后裔。直到场地管理器换成后裔，都要继续躲避在途伤害，安全时再吃派。

**实验场携行与时机。** [第 51 场以后的记录](reports/boss_trials.md#实验场连战的走位与物资--arena-movement-and-supplies)使用相同的七台捕获机。带齐装备进入工作台 12 单位内，立即重读一次当前任务，避免等待三秒的过程中走去采树枝。只有 C101 或 C102 活跃、没有玩家订单且装备和场地通过检查才开始。夜间能续光与最终打赢分开核对。

- **旧日间对照。** 原版 `prefabs/staff.lua` 赋予懒人魔杖和手杖同样的 1.25 倍移速，普通走路不消耗瞬移次数。将单独的手杖换成第四支满耐久懒人魔杖，同样的格子从 60 次变成 80 次。第 60 场秋季完整通过，转场还剩 42 次。单场胜利不能作为安全余量。
- **旧夜间、黄昏和组合场对照。** 只带三支懒人魔杖，留一格给 8 份完整发光浆果。检查可食用数量。首次入夜或原版光效不足 14 秒时，找空档续吃，读取身上的发光实体和剩余时间。普通发光浆果每份 240 游戏秒。预置测试未验证采集、从洞穴带回或保鲜。第 66 场三次确认发光，死于后裔战。
- **机体起跳。** `leap_pre` 第 41 帧移动，44 帧起不能攻击。最晚 1.05 秒前，在近处、生命大于 58%、没有待落地炸弹且剑耐久超过 58 次时抢一剑，走近时间也要扣除。随后换魔杖躲跃击。
- **后裔。** 嘲讽第 80 帧会朝奶奶当时的位置起手。按重砸方向吸附到的八个方位逐行算裂隙，计入场边回退行和已有裂隙，优先保住机械腿附近能抵挡超新星的地格。撤出时优先找背后的完好地格。正面两拳均有命中风险时，必要时短暂停在背面的裂隙上。超新星收招后及时吃派，再找可瞬移的安全落点。脚下安全、冲刺起手前半秒内且满足距离和爆炸检查时可以先投弹。近身冲刺要给施法第 8 帧留足时间。

- **光束追踪。** 机体准备发信号且轨道打击可用时，先拉开到 10 单位，起手 1.1 秒后收住攻击。读取 `wagboss_beam_fx` 的目标和追踪时长。仍在追踪奶奶、未开始伤害判定且位置相近时瞬移。若光束已生效，优先离开光柱。第 73–78 场没有光束命中，六场仍都败给后裔。
- **投弹与收尾。** 出手前再检查机械腿是否挡住弹道。有安全弹道优先投弹。没有在途爆炸时分两种情况。无弹时要求后裔剩余血量不超过 1500、奶奶血量高于 48%。还有炸弹但不能立即投掷时，收紧到后裔不超过 400 血、奶奶血量高于 75%。只在收招、短暂嘲讽或正常移动等窗口接近，投身近战前复查状态。无杖时允许在裂隙上短距离跑向掩体，仍检查禁区、障碍、屏障和己方炸弹。这是待验证的应急策略。冬季日间开战也可能拖到黑夜，保留浆果。

**首杀结算**。原版后裔血量下限在某些冲刺和超新星动作中暂时为 1，等原生死亡与后续剧情，不凭血条判胜。首次正常剧情应掉落天体珠宝 5 颗、纯粹辉煌 5–7、齿轮 1–2、电线 2–3、草图、手套与剪贴板。检查同一实体发出 `ms_wagboss_alter_defeated`，屏障解除，世界解锁生效。手套和剪贴板只验初次剧情。物品生成和奶奶亲自收回分别记。

```sh
# 预装六台外围和一个核心，核对机体、掉落和后裔 / Robot checkpoint
python3 playtest/champion_world.py --boss wagboss_robot --wag-arena --recorded-kit --scene autumn --limit 1800 --timescale 10 --trace --insert 8
# 从七次交付开始，保留同一检查点 / Autonomous assembly
python3 playtest/champion_world.py --boss wagboss_robot --wag-arena --wag-build --recorded-kit --scene winter --limit 1800 --timescale 10 --trace --insert 8
# 第 37 场的连战物资，仍需调试 / Experimental two-fight kit
python3 playtest/champion_world.py --boss wagboss_robot --wag-arena --wag-chain --scene autumn \
  --worn armor_voidcloth voidclothhat sword_lunarplant --kit cane orangestaff orangestaff orangestaff \
  --food vegstinger=20 dragonpie=40 voidcloth_kit=10 --books --bombs 160 --limit 1800 --timescale 10 --trace --insert 8
# 一滚动、五飞行，从 C101 交付到首杀解锁 / Full spring clear, trial 49
python3 playtest/champion_world.py --boss wagboss_robot --wag-arena --wag-build --wag-chain --recorded-kit --scene spring --limit 1800 --timescale 10 --trace --insert 8
# 自行打包，亮茄套装 / Self-packed lunar kit
python3 playtest/champion_world.py --boss wagboss_robot --wag-arena --wag-build --wag-chain --wag-wrap --wag-lunar --scene winter --limit 1800 --timescale 16 --trace --insert 8
python3 playtest/boss_suite.py --dry-run --boss wagboss_robot --scene autumn winter spring summer night dusk mixed
python3 playtest/wag_trace.py docs/reports/boss-20261217/trials.txt --trial wag_85_1
```

With a captured tier-three cage, socket it after one delivery of each drone type. Filling the perimeter first summons another Revenant if the center is empty. The lever starts a two-boss encounter. Track the original robot, its native successor, all three legs and the supplies remaining at the transition. All four seasonal starts reached that checkpoint. The winter and spring runs also verified seven deliveries. Trial 49 cleared both fights in spring with one roller, five flyers and 160 bombs. The Scion dropped five jewels, the sketch, the glove and the clipboard. The barrier lifted and the queued order became active. The same kit failed in autumn. Gathering supplies, sailing to the island and collecting the final drops are still unverified.

核对依据为本机 768513 的 `components/wagpunk_arena_manager.lua`、`prefabs/wagboss_robot.lua`、`stategraphs/SGwagboss_robot.lua`、`prefabs/wagboss_missile.lua`、`prefabs/wagboss_beam.lua`、`stategraphs/SGalterguardian_phase4_lunarrift.lua`、`prefabs/wagboss_util.lua` 和引导手册 `celestial.json`。

### 四座远古戍卫塔 / Four Ancient Guard Towers

**已跑通从房内充能到钥石入包。** 第 9 场始于联机洞穴的原版 `key1` 房间，四座各 6,000 血。预先备好四个装满的安全脉冲笼，先装入四处基座。每次检查笼子已空、对应基座的 `GotSpark()` 已变为真。开裂隙、造笼、捕捉、运送和找房仍属上游准备。参见[逐场实测](reports/boss_trials.md#四座远古戍卫塔--four-ancient-guard-towers)。

**实测配装**为虚空长袍、亮茄头盔和亮茄剑。背包带四个满笼、火把、步行手杖、四组各 40 个游戏火药、12 个火龙果派、10 个发光浆果、4 个糖豆。火药是高成本预置物资。每座理论需要 30 个，背包自动合堆，120 个通常只形成三组。正式决策按可用的独立堆数检查。不要把初始携带量当成最低消耗。

**打法一，守卫未锁敌时逐座处理。** 原版守卫的警戒转身和锁定目标是两个状态。先观察攻击目标、移动和出场保护。接近静止的守卫，在朝向房间中心的一边用原版丢弃动作放下一整组，按落地后的距离、附近玩家、可燃物和实际退路决定能否用火把点燃。点燃后优先离开，等死亡和掉落事件。放偏就收回，连续失败则中止。每堆都要能从奶奶的丢弃、点燃事件追溯到该守卫的扣血和死亡。不要先用剑或吹箭打一下，直接命中会引起全组追击。

**四杀后**先收齐五件掉落物，再一次拉一根拉杆。等对应吊灯放下活虫，用亮茄剑打到卷缩。观察 `pushable`，站到虫和空槽连线的反向延长线上，短推后重算角度。只有虫的 `socket` 指向不同的实槽且每个槽都确认占用才算完成。等圣匣结束出现动画，执行 `PICK`，核对圣匣交给奶奶的同一把钥石。

The tested route starts inside key1 with four filled cages. Place and light one in-game stack per unprovoked guard, retreat, and verify the exact drops. Collect the parts before releasing one crawler at a time. Realign after every push. Four occupied sockets unlock the pedestal. Collecting the key is a separate objective.

```sh
python3 playtest/champion_world.py --boss towers --vault-trial --vault-key --recorded-kit --scene autumn --timescale 1 --limit 1200 --trace --insert 8
```

省略 `--vault-key` 时在四杀和五件物品入包后结束。Omit `--vault-key` for the combat and loot test alone.

**开战前。** 沿暗影线在织影者战后交 5 块绝望石开启裂隙。经海上巨型漩涡进圣殿、装绳，给档案馆供电，按导航仪找路标。把四个安全脉冲带到钥石大殿，让光球靠近各自的基座（约 6 单位）。检查四个不同基座都充能，单凭光球数量无法判断。最后一座亮起前留好两条侧退路线、独立照明、足够的背包格、治疗与备用甲。四座各 6,000 血，合计 24,000 血。根据首场剑击实测伤害和眩晕期占比再核算耐久。原版基础攻击 150，对玩家的倍率是 0.5。连续拳击和重砸仍可击倒 125 血的奶奶。

**打法二，已发生追击时的走位方案，尚未通过。** 原版 `vault_key_trial` 在四处充能后约 3 秒开始，每隔 1.5 秒尝试激活下一座。守卫会共享仇恨，冲击范围会跳过其他试炼守卫。围绕房间外圈转，把前排拉到同侧，检查所有存活守卫的下一次伤害时间再决定能否出剑。只打一个，避免四座一起进入会旋转和快速跳砸的阶段。若四面受夹，先离开交叉攻击区，再决定能否回身。

- 左右拳分别在 `attack1` 第 29 帧、`attack2` 第 26 帧判定，攻击中心向前 1 单位、半径 4、前方 180 度。侧绕过出拳方向，注意另一座塔的朝向。
- `attack3` 在落点第 45–47 帧覆盖半径 4。重砸前横移，离开落点再停。掉到 75% 血后会旋转，`spin_loop` 每帧检查半径 5.6，离开外沿并保留角色碰撞半径余量。别在旋转中途贴回去。
- 半血后可快速跳砸。半血触发的眩晕计时会等可中断的受击状态，看到 `stunned` 再攻，承伤倍率 1.5。低于三分之一血时剩余眩晕可能缩短或取消，不按固定 15 秒连续输出。另一条待测路线是在拉杆出现后引守卫到对应吊灯下，拉杆让辉光象鼻虫坠落砸晕它，同时要留出处理活虫的空间。

**终点分两层。** 核对同一试炼的四个守卫编号、逐只伤害和死亡，拾取 1 个戍卫塔核心、1 个火花插槽、2 个曲柄关节器和最后一座的雕塑草图。拉杆可提前出现，不能当作四杀证明。后续逐个放下辉光象鼻虫，确认落地，卷缩后推入不同插槽，检查四处入槽、圣匣开放和钥石入包。独立记录四杀与取钥石。

依据为引导手册 `shadow.json` 的安全脉冲、守卫与拉杆条目，以及 `vault_key_trial.lua`、`vault_pillar_guard.lua`、`SGvault_pillar_guard.lua`、`SGvault_crawler.lua`。The encounter needs four guards tracked by the same vault trial. Focus one at a time, keep clear of overlapping hits, and check the final sketch separately from opening the reliquary. Live verification is pending.

### 猎犬蝙蝠与枯萎猎犬蝙蝠 / Hound Batilisk and Blighted Hound Batilisk

**普通击杀和枯萎版完整仪式均已实测。** [旧场回执](reports/boss-20261217/trials.txt)中，普通版第 54 秒奶奶死亡，首领仍满血。125 点损血中 120 点记在 `chomp_fail`。枯萎版第 59 秒奶奶死亡，首领剩 1,182 血。旧通用档案把整段扑空动画当作反击机会。现在等到第 5 帧再接近，单独处理活蝙蝠占用头部槽位。

**找巢与备料。** 到地下蕨类蝙蝠区 `FernyBatCave` 找专属大洞 `batbosscave`。普通蝙蝠和小洞无法确认。看洞口眼睛，检查洞里是否还有首领，已离巢时先找原来的个体。大洞最多存一只，原版再生周期 10 天，进入洞穴黄昏或夜间时启动出巢，初次可以立即发生，周期参数为 20 秒。洞穴白天走近到 6 单位也能把它引出。洞穴通用 `phase` 固定是夜，出巢看的是 `cavephase`。给照明留独立来源，扑头会打掉头盔。实测带手杖、亮茄剑、三套虚空长袍与亮茄头盔（含身上）、20 份火龙果派、8 个发光浆果和 4 颗彩虹糖豆，预留格子捡回掉落的头盔和战利品。当前准入为 160 点可用治疗、独立照明、撤退路线、普通至少 35 次或枯萎至少 90 次剑击耐久。夏季有一场分裂 5 次、有效命中 96 次，90 次只够通过准入，长战建议带满耐久。可另测从远处用吹箭抢伤害，记录实际耗箭与被扑次数。

**减配对照。** 普通春季试过只多带一顶头盔、不带备用身甲，带 6 份火龙果派、2 个发光浆果、1 颗糖豆，实际各吃一份。冬季枯萎场用一套备用头甲和身甲，带 10 份派、3 个浆果、2 颗糖豆，实际消耗 7 份派、1 个浆果和 1 颗糖豆。两场各一例。分裂次数、低温和小蝙蝠打断都可能增加用量。

**普通战。** 目标 1,500 血，打中可吸血对象会按结算伤害的三倍回血。避免长时间对咬。每隔至少 15 秒且能补出至少两只小蝙蝠时可能嚎叫。先向开阔地移动，避开小蝙蝠围堵。它在 4 单位内准备扑头，第 6 帧开始冲，第 10 帧开始检查贴头。侧移穿过攻击轴，等 `chomp_fail` 第 5 帧清掉目标后再回身打，刚进入扑空动画仍能附着。

**被咬住时。** 观察头部槽位，核对原头盔是否被打落。活蝙蝠变成头部装备后每 0.6 秒再咬一次。立即对头部槽位里那只活蝙蝠执行原版 `UNEQUIP`。它不能进容器，会自行落地。指定地面落点的 `DROP` 在岸边可能被寻路拒绝。检查槽位、换回头盔，优先清掉打断进食的小蝙蝠。战后尽量捡回先前被打落的头盔。普通版在附着 2.5 秒内被摘下会眩晕约 3 秒，趁机追击。枯萎版没有这段快速摘除眩晕，还会损耗易腐物品。不要用普通版眩晕时长估算枯萎版的输出时间。普通击杀收取 `bat_bosscorpsehat`。这顶帽子带 `monsterhat` 标签，可以阻止扑头，但穿上时受击、持续扣血，只有合适的近战命中才吸血。可列为高风险对照，不能直接当作稳定解。

**枯萎战。** 先留住普通目标。按[岩石大师的仪式步骤](#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)复活织影者或复用已在场的织影者，持香炉引到距首领或有首领的洞口 16 单位内。原版可以把对洞口的腐化重定向到出巢的那一只。跟踪原巢、原个体和替换后的 3,000 血实体。半血以下有攻击目标且没有同伴时可能再次分裂，分裂出的个体继承当时的血量比例，两个个体互相记录对方。优先集中打掉一个，再迅速处理另一个，防止再次分裂。首个死亡只掉燃料也很正常，最后活下来的任一只都可能给出枯萎喉头和草图。验收要查整条分裂链、每只的独立伤害、死亡和剩余同伴数，最终本人拿到最后一只掉落的 `atrium_ritual_organ_bat` 和 `chesspiece_batboss_shadow_sketch`。

参考引导手册 `shadow.json` 3831–4044、本机 `batbosscave`、`bat_boss`、`bat_bossbrain`、`SGbat`、`hats` 与 `tuning`。普通洞口接近、洞口腐化、出洞后腐化、附着后摘除和分裂续战均有[隔离服记录](reports/boss_trials.md#猎犬蝙蝠与枯萎猎犬蝙蝠--hound-batilisk-and-blighted-hound-batilisk)。酸蚀、原头盔逐件回收、跨房间搜索和自然物资取得仍需分开验。

**复跑。** `--bat-cave` 使用原生洞口，`--bat-day` 让大洞在洞穴白天保留首领，`--raise-stalker` 另配 8 块化石及 1 颗附身暗影心房。正常出巢会改变战前距离，完整仪式优先选洞穴白天。此时原版心房交付仍能通过。枯萎版省略最后一个参数时由夹具提供已有的织影者。

```sh
python3 playtest/champion_world.py --boss bat_boss --bat-cave --bat-day --recorded-kit --scene spring --timescale 10 --limit 480 --insert 8 --trace
python3 playtest/champion_world.py --boss bat_boss_shadow --bat-cave --bat-day --recorded-kit --scene spring --timescale 10 --limit 480 --insert 8 --trace --raise-stalker
python3 playtest/champion_world.py --boss bat_boss_shadow --bat-cave --recorded-kit --scene winter --timescale 10 --limit 480 --insert 8 --trace
```

The cave can redirect corruption to its resident. Avoid the opening frames of a missed leap. Unequip an attached bat immediately. Only the ordinary form staggers on quick removal. Either surviving shadow twin can drop the final organ. Both routes have passed isolated trials with supplied gear.

### 岩石大师与枯萎岩石大师 / Rock Master and Blighted Rock Master

**先决定要甲壳还是钳爪。** 洞穴石虾约 4.8 天长到最大。保留一群成年石虾，离开加载范围，让它们进入休眠。地下 `rockybossspawner` 默认每 15±5 天按群规模抽取，尝试把休眠的满体型成员替换为 4,000 血的 `rocky_boss`。无合格成员时约 1–2 天后重试。先检查是否已有首领。法阵还缺枯萎钳爪时保留普通首领，先完成转化。普通击杀只能拿到嶙峋甲壳，不能再拿同一只补交祭品。

**出发前。** 两条路线都留一条可以侧退的陆路，带亮茄剑、亮茄头盔、虚空长袍、手杖、发光浆果和治疗食物。当前备战检查要求至少 200 点可用治疗量，剑的剩余攻击次数普通至少 60、枯萎至少 90。普通另需至少 20 次采矿耐久。实测给了三套头甲和身甲（含身上）、20 份火龙果派、8 个发光浆果、4 颗彩虹糖豆。这是开发供给量。普通冬季第 25 场只多带一套备用头甲和身甲、6 份派、2 个浆果、1 颗糖豆也打赢了。仅试一场，尚未求最低用量。要给战利品留空位。

**普通版破壳。** 先用剑贴侧面短打。累计受伤后它可能缩壳，吸收 95% 伤害、每秒恢复 10 血。仅在原目标进入 `shield` 且开放 `MINE` 后换金镐。读实际工作量，原版金镐每次约 27.2 伤害，剩余量依次为 3、2、1、0。进入 `stun_pre` 后立即换剑，约 4 秒的眩晕内按动作冷却追击，每次约 76.8。它可能再次缩壳。第 1 场共挥镐 16 次、破壳 4 次。眩晕、石块外观和旧目标消失均不能判胜。

**枯萎版先做仪式。** 有可腐化的织影者时直接点燃暗影香炉带路。没有时在中庭外、距离首领超过 16 的洞穴空地，夜间从身边能部署的地块中选距首领最远的一块，用一块化石部署，逐块修补七次。拼到第五块前随身带好附身暗影心房 `shadowheart_infused`，保持在骨架 8.5 单位内。核实形态为 1、大小为 8，再交这颗心。普通暗影心房不能替代。确认同一骨架被消耗且新织影者在原处出现。香炉有燃料且拿在手里时检查跟随关系。每次只走一小段，离得超过 9 就等它。首领在拼装期间可能走远，遇洞穴断口改找可达的侧面落脚点。织影者进入 16 单位后交给原版行为靠近、施法，切勿提前砍。只认原位置从腐化前摇换成的 5,000 血 `rocky_boss_shadow`。**枯萎版不会主动缩壳，不带镐。** 亮茄剑单次约 69.48，满血需约 72 次有效命中。

**夹击与冲刺。** 夹击在第 10 帧对齐八方向，第 15 帧打前方近身圆和狭长区域。冲刺在第 12 帧左右开始扫过。看到起手就向攻击轴侧方走，冲刺时换手杖，同一次侧移不要反向。枯萎版半血后连续冲刺，逐段重新观察朝向。被猎犬或影怪近身追打时先清掉再接回原任务。照明将尽时补浆果，低血补派，检查头甲与身甲耐久。酸蚀、狭道、低温、附近石虾参战仍需单列。

**验收和复跑。** 由正式战斗入口 `OpenRock` 接单，核对同群原生成熟石虾升级、全血、本人伤害和致死者，普通收原物 `armor_rocky`，枯萎收 `atrium_ritual_organ_rocky` 和对应草图。夹具加速一只野生石虾的成长和世界计时，提供库存及开战位置。完整仪式场没有预置织影者。见[逐场战报](reports/boss_trials.md#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)。依据为引导手册 `shadow.json` 的枯萎钳爪条目，以及本机 `rockybossspawner`、`rocky_bossbrain`、`SGrocky`、`stalkerbrain` 与 `fossil_stalker`。

```sh
python3 playtest/champion_world.py --boss rocky_boss --rock-herd --recorded-kit --scene mixed --timescale 1 --limit 600 --insert 8 --trace
python3 playtest/champion_world.py --boss rocky_boss_shadow --rock-herd --raise-stalker --recorded-kit --scene mixed --timescale 1 --limit 600 --insert 8 --trace
```

Mine the ordinary shell, switch back to the sword on stun, and dodge across each attack. For the blighted fight, preserve the ordinary boss, assemble eight fossils, give the infused heart at night and lead the Stalker with a fueled thurible. Wait for the replacement before attacking. Both kills and their original drops have been verified in supplied cave encounters.

### 巨大洞穴蠕虫与枯萎洞穴巨虫 / Great Depths Worm and Blighted Great Depths Worm

[逐场证据](reports/boss_trials.md#巨大洞穴蠕虫与枯萎洞穴巨虫--great-depths-worm-and-blighted-great-depths-worm) · [原始回执](reports/boss-20261217/worm.jsonl)

**当前证据。** 同一开发版下，两种巨虫在春夏秋冬各赢一场。后续常速版完成冬季枯萎和普通春雨混合两场。开局、控温和清杂没有在最终版逐季重复验证。

**先选目标。** 普通虫给普通草图。要枯萎内脏就保留普通虫，先完成转化。若祭坛仍缺内脏又没带来织影者，奶奶不主动接普通虫击杀任务。优先在洞穴找一处有退路的空地，备好长效照明。洞穴袭击须开启。普通世界超过 25 个昼夜后，未升级的波次每次把下轮升级概率提高 5 个百分点，上限 50%。给远古大门交钥石、开启祭品法阵且仍缺内脏时，仪式会安排加快的袭击。已有巨虫也可以用。

**枯萎路线。** 先找同洞穴可腐化目标的织影者。它可重复用于三种祭品，衰亡后及时回收附身暗影心房。若没有，在中庭外用八块化石碎片拼成正确完整的骨架，在洞穴当地夜间交附身暗影心房 `shadowheart_infused`。原版交付检查还会拒绝错误形态、已有织影者或中庭没有活跃大门的情况。有燃料的暗影香炉要拿在手里，缺燃料用噩梦燃料。引织影者靠近虫头，等原版腐化动画完成。巨虫会换一个实体，血量从 5,000 变成 6,000。仅一段虫体时新头可能没出现，按转化位置和新土堆认领，不能继续打旧土堆。

**交战。** 本体承担生命值，普通玩家能瞄准的是土堆。每次出手先看土堆是否仍属于活跃的同一段，再用吹箭。通过投射物、被重定向的伤害和本体掉血逐次确认。站在土堆外约 3–4 个游戏单位，不要沿着虫头前进方向退到六单位，那里容易正撞下一个出土点。遇到吞噬，脱离后先补血、换甲、确认照明再找新土堆。枯萎虫半血后加速，旧土堆消失时立即放弃这一箭。普通虫每箭约 100，枯萎虫约 54.16，枯萎版满血至少要 111 次等量有效命中。别把反伤也算成吹箭。

**干扰与恢复。** 已经咬向奶奶的猎犬或紧追的影怪进入 7 单位时，用亮茄剑处理，再取回香炉或重新找土堆射击。若猎犬转火巨虫，单杀测试要查巨虫是否实际受到了外来伤害。需要保暖时，奶奶从随身食物中选仍有温度效果的食物。体温低于 7 且还在下降，或已降至 0 时，在上一次同方向效果结束后才再吃。冷透的火龙果派不能保证保温。若同时需要补血，先救命。

**收尾。** 等本体死亡和原版掉落事件。普通虫捡本次掉落的巨虫雕塑草图，枯萎虫先捡枯萎内脏，再捡对应的枯萎草图。检查物品的实际持有者后才释放战斗承诺。原版也可能放出暗影炸弹，不能把它当成可拾取物。

| 场次配置 | 出发时穿戴 | 包内物资 |
|---|---|---|
| 普通 | 亮茄盔甲、亮茄头盔、亮茄剑 | 步行手杖、吹箭 80、火龙果派 20、发光浆果 6 |
| 枯萎 | 虚空长袍 `armor_voidcloth`、亮茄头盔、亮茄剑 | 暗影香炉、备用虚空长袍和亮茄头盔各一、吹箭 140、火龙果派 20、发光浆果 6、彩虹糖豆 4 |

这是成功配置的携行量。自动接战另查血量、近战备用武器、护甲、至少 160 点治疗、退路、发光浆果和吹箭数量（普通至少 55，枯萎至少 120）。这些最低门槛没有独立验证。亮茄甲会反伤，带织影者时先换虚空长袍。若没有可用替换，不启动这条转化路线。

**复验范围。** 新开隔离双分片世界。夹具设置季节、夜间、物资和起点，加速一次原版洞穴袭击的计划和到达，枯萎版预置一名可用的织影者。奶奶自己发现目标并行动。大门交付、从零收集物资、复活织影者、跨区牵引和祭品交付仍需另验。去掉 `--dry-run` 才实际开服。

```sh
python3 playtest/champion_world.py --boss worm_boss --worm-wave --recorded-kit --scene autumn --insert 8 --trace --timescale 10 --limit 750 --dry-run
python3 playtest/champion_world.py --boss worm_boss_shadow --worm-wave --recorded-kit --scene spring --insert 8 --trace --timescale 10 --limit 750 --dry-run
```

常速复验沿用相同的物资、插单和时限，普通版改用 `--scene mixed --timescale 1`，枯萎版改用 `--scene winter --timescale 1`。实际地图会随新世界种子变化。

The Great Depths Worm takes damage through linked dirt mounds. For the Blighted Great Depths Worm, bring an existing Stalker NPC with a fueled Shadow Thurible. Wait for conversion before firing. A shadow clear requires both the original organ and the matching sketch in Wickerbottom’s inventory. These trials start with supplies and accelerate the native cave wave.

### 毒菌蟾蜍与悲惨变体 / Toadstool and Misery Toadstool

**普通版四季已有同配置实测。** [新一轮试验与物资消耗](reports/boss_trials.md#蟾蜍洞穴随身补给--toadstool-cave-loadouts)从天然有菇帽的洞口开始，测试脚本负责定位、备货和委派战斗。奶奶执行砍帽、战斗、熄火、拾取。两种形态都要见原洞口记杀和重生计时，插入的附魔书指令等拾取完再交接。

- 普通版携行打法用坎普斯背包代替身体护甲，穿亮茄头盔、持亮茄剑。带斧镐、手杖、冰杖、火把、排箫 3、糖豆 10、发光浆果 8、火腺 10、亮茄修补套件 10、游戏火药 258、吹箭 20、亮茄炸弹 60。四季四场没用到清树炸弹。这是有余量的测试配置，不能据此要求生存局先做满 60 枚。
- 出土吼叫将结束时开始吹排箫，等实际进入睡眠再放置。若已开喷，先避开投射物和爆炸圈。原版落点距本体最多 8.75，半径 3.5。尽量退出 12.8，再观察实际落点。不能穿过毒云或自己的投掷物。控制失败时优先处理震地，避开后再把孢子带到外圈。
- 冷天检查体温趋势和火腺效果。短暂的睡眠必须留给撤退和续控。在没有点燃物且睡眠和抗性还足够时，可以先吃火腺。归属、实体、距离、剩余时间和退路不满足时放弃点火。等实际受伤、灭火和抗性衰减后再开始下一次。
- 悲惨版新增月光玻璃斧对照。菇帽的工作量 3，斧镐需三下，玻璃斧两下。悲惨版单棵树工作量 14，玻璃斧完整砍六下，斧镐十一下。按原版 `prefabs/axe.lua` 和 `tuning.lua`，玻璃斧每次用掉 1.25 耐久，一把新斧只能砍 80 下。开战前需考虑多轮强化树，不能把单次砍得快当成长战够用。

- 悲惨版新配装沿用普通版的背包、头盔、剑、手杖、冰杖、火把、治疗、照明、修补与保温。换月光玻璃斧，带中毒金丝雀，排箫增到 5 支，游戏火药增到 496 份，亮茄炸弹减到 40 枚，取消吹箭。腰带 15 格和背包 14 格全满。先等染黑并拾羽，打完要有地方收两皮四蓝图。四季批测用 `toadstool_dark` 替换下方的 `toadstool`。旧版 492 份和箱子路线在下文单列。
- 末段若 12 批全部打满且没有其他伤害，余血 3,999。第 13 批 16 份命中后预计还剩 799，留给本人补刀。必须重读当前血量，预期剩余不超过 400 就不点火。春季落石打断过续控，导致末批一直没用出去。突然长树时先断连接。清树进度只认原版工作量下降且来源是奶奶或她的亮茄炸弹。连续 130 秒没削血后，最近 35 秒的真实清树可延后撤退，250 秒为上限。
- 洞穴混合场固定黑暗，附加春雨、岩石和猎犬。新版 `--cap-pack` 只要加猎犬，就要求死亡事件能确认奶奶本人击杀。普通版四季、混合场和悲惨版胜场的消耗不同，不能共用一个最低预算。

```sh
python3 playtest/champion_world.py --boss toadstool --cap --cap-pack \
  --scene winter spring summer autumn --timescale 10 --limit 3600 --insert 30 --trace
```

The packed route starts beside a naturally generated cap with supplies already carried. Time the first flute during the roar, leave the mushroom ring, prioritize shockwaves over parking spores and count real tree work when checking for stalls. Wickerbottom must own the drops and the original cap must report the kill and start its respawn timer. The four regular clears used separate world seeds.


**早期对照**　普通版秋季第 36 场、夏季第 38 场通过击杀、拾取及重生检查。春季停滞，冬季受冻撤退。悲惨版第 55 场春季首次击杀、拾齐两皮四蓝图并确认重生计时。 [逐场证据](reports/boss_trials.md#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)。 《主线引导手册》`side_play_w_toadstool` 建议先找到紫色菇帽，运齐照明、护甲、斧头和武器。挑战悲惨版要在地下鸟笼中养出中毒金丝雀。普通版和悲惨版共用洞口，选择其一。首次就可挑战悲惨版，无需先杀普通版。已杀过则要等菇帽重生，默认 20 天后随机选择洞口，需重新定位。

**开战前先分辨菇帽。** 在洞穴找已长好、可以 `CHOP` 的 `toadstool_cap`。空洞和生长动画都不算。普通版确认菇帽未染黑。悲惨版在菇帽 3 单位内放下活的 `canary_poisoned`，原版鸟的爆炸状态第 52 帧发送 `poisonburst`。等菇帽变黑、`darktimer` 生效再砍。染黑默认保留一个游戏日。病鸟丢失、站得太远、染黑超时则停下重查。菇帽初始工作量为 3，普通斧三下。砍完等原版动画和洞口的 `entitytracker` 指向实际出土的个体，核对变体。误召普通版不能给悲惨版记进度。

| 实际连接的孢子树 | 普通减伤 | 悲惨减伤 | 单人决策 |
|---|---:|---:|---|
| 0 | 0% | 0% | 近身连续输出，预留撤出路线 |
| 1–4 | 20% | 25% | 躲开炸菇后砍最近的树，等连接断开再判断 |
| 5–7 | 40% | 50% | 先降到 4 棵，再看剩余斧头和光照 |
| 8 及以上 | 80% | 99% | 优先断第一条连接，悲惨版从 8 棵降到 7 棵，普通伤害由 1% 回到 50% |

**物资怎么估。** 两版生命分别为 52,500、99,999。每轮最多 8 棵强化树，单棵工作量为 10 或 14。用普通斧硬砍一整轮加开战，需要 83 或 115 次有效砍伐，一把全新普通斧有 100 次耐久，悲惨版要在第一轮前就备好第二把。后续轮次另算。可对照天气风向标清树，必须确认树已断连、伤害恢复、敌人还在原战区。冰冻和解冻期间实际减伤可能暂未刷新。不要只按附近树的数量估伤。光源和备用口粮分开放，把能腐败的备份放进关好的固定箱，不能依赖背包隔绝毒云。

**走位与验收。** 中孢子炸弹后有 3.5 秒，沿预留路线把云放到外侧，别经过物资箱和回程路。云半径 3.5，持续 60 秒，每秒检查伤害和腐败，受影响的物品每轮扣 7 个百分点新鲜度。以洞口为中心留在 25 单位内。两版 70%、40% 切阶段，40% 后防震地，悲惨版 20% 后震地间隔还会随机缩短。看到 `pound_pre` 就撤，该状态第 36 帧第一次震地，紧接的 `pound` 第 7 帧再次震地并触发落石。每次震地各有三圈。确认本人击杀、原洞口的 `toadstoolkilled` 和重生计时。普通版应有 1 张蘑菇皮、1 张蘑菇帽蓝图与两种灯中任意一种蓝图。悲惨版有 2 张皮、2 种帽子蓝图、菌伞灯与睡袋蓝图（`sleepbomb`）。两版均有雕塑草图。还要核实奶奶实际拿回关键掉落，回程不再穿过残留云。

**两条单人路线。** 先从原版洞口取得正确个体。受委派的 `OpenCap` 会检查斧镐、手杖、亮茄剑和头盔、亮茄甲（悲惨版可选坎普斯背包替换）、发光浆果、亮茄修补套件、亮茄炸弹以及通用治疗和退路条件。普通版也能用坎普斯背包，须有满额爆破物资、冰杖和至少两支排箫。普通版至少 5 套修补、16 枚炸弹，悲惨版至少 10 套、32 枚。数值只控制能否开战，远低于已观察到的长战消耗。护甲和剑按实际耐久修理。头盔能防查理，不能替代操作所需的照明。

1. **砍树和近战。** 只攻击当前蟾蜍连接的树，优先用一枚亮茄炸弹覆盖多棵，再用斧镐收尾。等解绑再追击。第 9 场普通版断了 198 条连接，耗尽 120 枚炸弹，仍剩 27,463 血。第 10 场悲惨版连中两次炸菇，1 血撤出。两版都耗尽了可食用的派和发光浆果。该配装不够长战，未验证天气风向标路线。
2. **先催眠再爆破。** 仅在明确指定这种打法、只有本人且有安全退路时启用。待树清空、爆炸抗性消退、周围没有会误伤的目标，再用排箫。确认睡眠后放下本人携带的整堆火药，检查距离、归属、数量和撤退路线，点燃后立刻换手杖跑开。等火熄灭后再清树。留尾血给亮茄剑，避免火烧掉落。普通版按 40 个一堆、每堆 8,000 理论伤害，6 堆全中仍需补 4,500 伤害。仅火药就要 240 个腐烂鸟蛋、240 份木炭、240 份硝石，另需排箫的曼德拉草。这是高成本实验路线。

**怎么收尾。** 常规配装清完树再打。敌血不足或等于 4,200 且只连 1–4 棵时，优先用剩余普通吹箭或亮茄剑抢输出。5–7 棵仍有亮茄炸弹就炸树，耗尽后尝试直接打。至少 8 棵时继续优先降档。本体血量连续 130 秒不变且最近 35 秒没有亲自砍掉工作量时放弃。即使仍在砍树，连续 250 秒本体血量不变也撤退。已点燃时先躲开并等待爆炸，避免困在砍树循环。普通版携带至少 240 份火药且剑甲盔全部至少 99% 耐久时，允许用修理格换补给。带冰杖时尽快灭火，确认火熄灭再出手。糖豆每 2 秒回 2 血、持续 120 秒，在饱食足够时按一半计入本战治疗预算，不能抵消瞬间叠伤。不可把试验物资当作最低消耗。


**本机原版依据。** `prefabs/{toadstool_cap,toadstool,mushroomsprout,canary_poisoned,sporecloud,gunpowder,panflute,books,dragonfly_chest,staff_common,healthregenbuff}.lua`、`stategraphs/{SGcanarypoisoned,SGtoadstool,SGwilson,commonstates}.lua`、`components/{toadstoolspawner,explosiveresist,explosive,sleeper,container,stackable}.lua`、`recipes.lua`、`tuning.lua`。

**复验普通版。** 第 36 场穿亮茄盔甲、亮茄头盔，手持亮茄剑。15 格装多用斧镐、手杖、冰杖、火把、排箫各一，火药 240，亮茄炸弹 20，普通吹箭 20，发光浆果 8，糖豆 10。不带修补套件、书和护符。实战确认睡眠后再放火药，点火前检查是否够等引信烧完，必要时补吹或收回。用吹箭和剑结束最后 4,200 血。三次拾取及洞口重生计时都通过。该配装依赖后期装备和大量材料，尚未验证自主备料。

```sh
python3 playtest/champion_world.py --boss toadstool --cap --recorded-kit --scene autumn --timescale 10 --limit 3600 --insert 30 --trace --results /tmp/toad.jsonl
```

该命令在新世界复用装备和试验条件。不固定地形和敌人行为。悲惨版的召唤与清树对照用 `--boss toadstool_dark --cap`，具体失败配置见[第 10 场](reports/boss-20261217/toadstool.jsonl)。不要套用普通版的击杀预算。

**反复催眠的时机。** 排箫的基础睡眠是 20 秒，每次新睡眠都会增加抗性，最低只有 4 秒。换成奶奶的《睡前故事》能把范围从 15 扩到 30，但基础时长同为 20 秒，照样受抗性限制。实测路线用排箫。爆破后先用冰杖灭火。蟾蜍起身第 45 帧恢复可催眠，排箫动作第 30 帧生效，所以在起身第 18 帧后就能开始吹。等实际入睡再接近。睡眠期间原版暂停下一轮强化树倒计时，爆炸抗性仍会消退。火药留在包里，等抗性消退才放下。引信需 3–6 秒，窗口不足则补吹或收回。点火后先拉开，再按引信和睡眠的实际剩余时间判断是否补吹。未核对到真实睡眠时不点火。

**悲惨版第 55 场成功配装。** 在可供单独作战的洞口，穿亮茄头盔，手持亮茄剑，身体栏装备坎普斯背包。省去往返箱子的时间，风险是头盔独自承担防护和磨损。不要同时把身体护甲算进去。带满下列 29 格，病鸟爆炸后，原来的格子可用来拾羽毛。

| 携带物 | 格数 | 第 55 场用途 |
|---|---:|---|
| 活的中毒金丝雀、多用斧镐、手杖、冰杖、火把 | 5 | 毒爆后确认染黑，捡羽毛，再砍菇帽。撤离时换手杖，爆破后灭火 |
| 排箫 5 支 | 5 | 实测用 45 次，包含延长本次睡眠的补吹 |
| 火药 492 份 | 13 | 12 堆各 40，末堆 12。13 堆全中共 98,400 点 |
| 亮茄炸弹 40、普通吹箭 20 | 3 | 39 枚投树，5 支吹箭参与收尾 |
| 发光浆果 8、糖豆 10、亮茄修补套件 10 | 3 | 用掉 2 颗浆果、3 颗糖豆，修补套件未用 |

最后一棵树断开后也要等空中的炸弹落地。没有安全退路、没有实际睡眠、放置点附近有可燃物或有人进入时停止点火。树重新连上或火药被挤出范围则回收重试。不要把起手预算当作通用最低需求。仅 492 份火药就需要各 492 份腐烂鸟蛋、木炭和硝石，尚未验证从新档收集这些物资。

```sh
python3 playtest/champion_world.py --boss toadstool_dark --cap --recorded-kit --scene spring --timescale 10 --limit 3600 --insert 30 --trace --results /tmp/misery-pack.jsonl
```

**同版四季的限制。** 第 56 场秋季接连被重叠炸菇打中，33 秒撤出。冬季累计冻伤 177 血，夏季消耗了全部 40 枚亮茄炸弹仍没清完树。各季仅一个种子，不能据此推断春季必胜。

**悲惨版补给试验。** 先确认病鸟毒爆、菇帽变色，再捡走这只鸟掉的可燃羽毛。开局穿亮茄甲、头盔和剑，背包放活病鸟、斧镐、手杖、冰杖、火把、排箫，另带 160 份火药、40 枚亮茄炸弹、8 个发光浆果、10 颗糖豆、10 套修补工具。仅限已有基地物资、已指定容器的场景。按原版 200 点每份计算，即使 12 次各炸 40 份、完全无减伤，也还剩 3,999 血。每次都需要重新确认树、爆炸抗性、附近的可燃物与退路。

试验在距菇帽约 20 单位的可建造地点预放一只已升级的龙鳞宝箱，放不下则试 18、16。箱内有火药 400、亮茄炸弹 200、排箫 5、冰杖和火把各 1、发光浆果 8、火龙果派 20、普通吹箭 20。只在开战前布置。实际决策通过 `OpenCap` 第五个参数接收唯一允许使用的箱子。她会走过去开箱，等待后再次检查距离、其他使用者、孢子和震地，按背包可用格取货。每次拆出不超过一组原版堆叠，核对箱内减少量和背包增加量。中断后重新读取库存。远处的孢子尽量避开补给点。独立统计每次开箱和实际转移，开箱本身不计作补给成功。

```sh
python3 playtest/champion_world.py --boss toadstool_dark --cap --cap-chest --scene autumn --worn armor_lunarplant lunarplanthat sword_lunarplant --kit canary_poisoned multitool_axe_pickaxe cane icestaff torch panflute --food gunpowder=160 wormlight=8 jellybean=10 lunarplant_kit=10 --books --bombs 40 --limit 3600 --timescale 12 --insert 30 --trace --results /tmp/misery.jsonl
```

The autumn and summer runs cleared the regular Toadstool encounter from a generated cap. Six full stacks dealt 48,000 damage. Wickerbottom finished with darts and melee and picked up both blueprints and the skin. The fixture supplied the gear and starting position. In spring, Wickerbottom defeated Misery with a Krampus Sack and Brightshade Helm. She landed 13 powder stacks, recovered two skins and four blueprints, and released the queued order after pickup. The same kit failed in autumn, winter and summer.

### 拾荒疯猪 / Scrappy Werepig

**任务来源与触发。** 先查《主线引导手册》`side_play_w_daywalker2`，再查本机原版分片、垃圾堆和疯猪的脚本。地下梦魇疯猪认输时还留在原地。它掉落后启动 240 秒离场计时，休眠时也可能提前移除。只有原版移除回调看到 `defeated`，才会通过 `Shard_SyncBossDefeated("daywalker")` 通知主分片。双分片正常轮换位置为洞穴囚牢、地表垃圾堆、洞穴囚牢。只看到疯猪剩 1 血、认输动画或手里有绝望石，都无法判断地表已经开放。

地表 `forestdaywalkerspawner` 仅在位置为 `forestjunkpile` 且没有现存疯猪或已选堆时倒计数。默认 10，每次换日减一并返回。第 10 次归零就能翻出疯猪。第 11 次换日才主动选定 `wagpunk_manager:GetBigJunk()` 并让它抖动。先看生成器和对应的实体，再决定是否派发 `wicker_boss_commitment.OpenHeap`。不靠日历直接开战，也不因路过废品场就擅自翻堆。当前由隔离夹具调用这个入口，交给正式战斗逻辑执行。尚未接入自动选目标、备料和跨分片行程。

**动手前。** 留出走向堆边的通道和背离垃圾堆的 12 单位退路。先检查身甲和头盔，再执行原版 `PICK`。第一次翻出埋藏阶段 1，第二次露出更多身体，第三次释放并击退附近角色。每次看奶奶自己的 `picked` 事件、同一只疯猪和堆当前阶段。其他角色抢先翻找则中止重查。已经翻到一半的目标可以从当前阶段继续。疯猪刚出来可以还没敌对，只有脱离埋藏、可攻击时才开第一枪，核实原版反击。对方在附近找东西时也是输出机会。

**动作与装备。** 10,000 生命，垃圾护甲使普通承伤乘 0.8。普通吹箭每次实际打出 80，纯射击约需 125 次命中。新鲜火腿棒近战开局约 47，随腐败衰减。脱战时每秒回血 25，目标距离大垃圾堆超过 24 时可能丢失仇恨。把战区放在堆外的空旷一侧。生命降到 75% 可以同时装备多件，到 50% 还可以连续翻找。从实际动作识别当前风险，不能根据血量猜它一定拿哪种武器。

| 看到的动作 | 应对 |
|---|---|
| 翻找或举起废料 | 抓住窗口射击。近身且吹箭不合适时用火腿棒，抬手攻击时优先让开。 |
| 横扫 `attack_swing` | 在距离 4 内优先出手。第 16 帧以身前 1 为中心扫 240°，范围 4.5，基础伤害 125。优先沿远离攻击者的方向退，受阻时横跑到可走侧。 |
| 冲撞 `tackle_pre`、`tackle_loop` | 检查 8 单位内的冲撞路线，速度 13.5，基础伤害 100。近距离也可能直接挑飞。沿当前朝向的垂线继续向已偏离的一侧跑，别中途反向。堆周围 5.7 单位的碰撞检查会影响起手，但太近仍可命中。 |
| 炮击 `cannon_pre`、`cannon` | 蓄力期间横移，第 5 帧停止索敌并开始放扇形激光。靠近 5.4 以内伤害系数为 2，到 10 降为 0.5，另有玩家系数。保留向外的走位空间，别钻到炮口。 |
| 抛废料 `throw` | 在堆外远距离停留时要特别留意。上升段会追踪，转为下落后才锁定落点。0.5 秒内在 12 个方向比较途中和终点离所有落点的最短距离，换手杖跑向能拉开距离且不越界的空地。 |
| 被定住或卡住时扑击 | 注意直线扑击与后续爪击，优先横让。不要为追一箭冲过堆或卡进碎片堆。 |

**两种独立前置。** 垃圾堆在唤醒时读天体英雄击败次数，有记录后才把炮加入随机候选。是否掉蓝图则看死亡掉落时月亮裂隙功能是否开启。没开时为自动修理机 `wagpunkbits_kit`。开启后四选一，候选为 `wagpunkhat`、`armorwagpunk`、`chestupgrade_stacksize` 和 `wagpunkbits_kit` 的蓝图。优先选 16 单位内玩家还没学全的配方，否则允许重复。开启裂隙不保证本场出现炮击，有炮可选也不保证一定拿炮。

**物资。** 首套配置穿铥矿甲、铥矿皇冠，拿新鲜火腿棒，另带两顶皇冠、一件铥矿甲、矿灯帽、步行手杖、140 支普通吹箭、20 份火龙果派、12 份烤仙人掌、4 颗发光浆果。合计 24 铥矿、20 噩梦燃料用于三冠两甲。光做 140 支箭就需要 280 芦苇、140 犬牙、140 雪雀羽毛。手杖用于闪避，进入黑夜用发光浆果和可换戴的头部光源。身上十五格开场占满，预留清空的弹药格收奖。装备门槛与复验装备分开看，100 箭是当前准入下限。秋季无炮场另有一套省箭打法，100 箭打掉 8,000 血，随后火腿棒近战命中 43 次，153.6 秒打到认输。该场实际经历两次投掷，共 12 个落点。只带 80 箭会在翻堆前拒绝，这个门槛不能说明更少的箭一定打不赢。

**终点。** 生命降到 1 且由奶奶击中触发 `minhealth`，原版进入 `defeat` 后第 36 帧才掉落。要求看到对应雕塑草图，捡到本场单片眼镜、全部 4–5 个掉落的 `wagpunk_bits` 及修理机或蓝图。半概率掉落的齿轮不作必需品。另查候补指令转正。绑定错误、其他实体对疯猪造成伤害、关键奖励没进包、掉线或逃出战区均不能算通关。

**如何复验。** [分场战报](reports/boss_trials.md#拾荒疯猪--scrappy-werepig)。默认大垃圾堆测试用隔离地表生成的原有实体。先供给一条模拟洞穴击败通知，再按实际换日反馈推进倒计时。开战前设置位置、物资和气候。开启 `--rifts` 只给原版开启裂隙事件，`--post-champion` 给结束月亮风暴事件，必要时补一次堆的原版唤醒检查。实战由服务端脑控制，脚本不直接指定武器或切换敌对状态。看 `scrap_shots` 能区分有资格拿炮和真的开过炮。后面的双分片命令实打地下疯猪，等待原版离场通知并核对地表解锁，未包含奶奶自己上楼和两战之间的生存、补给。

```sh
python3 playtest/champion_world.py --boss daywalker2 --junkyard --scene autumn --recorded-kit --trace --insert 30 --timescale 10 --limit 680 --results /tmp/scrap.jsonl
python3 playtest/champion_world.py --boss daywalker2 --junkyard --rifts --post-champion --scene autumn winter spring summer --recorded-kit --trace --insert 30 --timescale 10 --limit 680 --results /tmp/scrap.jsonl
python3 playtest/champion_world.py --boss daywalker2 --junkyard --post-champion --scene night --recorded-kit --trace --insert 30 --timescale 1 --limit 680 --results /tmp/scrap.jsonl
python3 playtest/champion_world.py --boss daywalker --prison --watch-junk --scene summer --recorded-kit --trace --insert 30 --timescale 10 --limit 680 --results /tmp/scrap.jsonl
python3 playtest/boss_report.py /tmp/scrap.jsonl
```

**原版对照。** `shardnetworking.lua`、`components/{daywalkerspawner,shard_daywalkerspawner,forestdaywalkerspawner,moonstormmanager,riftspawner,pickable}.lua`、`prefabs/{junk_pile_big,daywalker2,junkball}.lua`、`stategraphs/SGdaywalker2.lua`、`brains/daywalker2brain.lua`、`tuning.lua`、`recipes.lua`。

Check the generated heap and wait for each actual burial-stage change. Dodge swings outward and cross the tackle or cannon line sideways. The cannon becomes available after the Celestial Champion event. The lunar-rift setting independently determines whether the Werepig drops a usable repair kit or a blueprint. Verify the surrender and recover the actual items before releasing the queued order.

### 梦魇疯猪 / Nightmare Werepig

**定位。** 参考《主线引导手册》`side_play_w_daywalker`。洞穴的 `daywalkerspawner` 在原生囚牢生成点布置三根柱子，距中心各 6，间隔 120°。先确认同一只被锁住的疯猪和三根指向它的柱子。开局它只有 1 血，无法攻击。脱困后仍有一段时间是 1 血。看生命值不能判胜。

**备料。** 准备能强力开采的工具。铥矿镐斧 `multitool_axe_pickaxe` 需要黄金斧、黄金鹤嘴锄各一把和 2 铥矿，在完整远古伪科学站合成。亮茄粉碎者也有强力开采能力。普通鹤嘴锄只能剥外层。黄昏采绿蘑菇，保留生的。备至少 5 个新鲜绿蘑菇和 8 份新鲜烤仙人掌。留四格给绝望石、纯粹恐惧、头盔蓝图和身甲蓝图。

**凿柱。** 每根初始工作量 10。先把三根全部凿到剩余 1，再依次敲打未振动的柱芯。每根有效振动维持 6 秒，必须同时振动。转场时优先找最近的未振动柱，首根振动失效就补敲。不要盯着一根一直砸。原版 `worked` 在实际回调前发出，日志可能先显示 0，随后工作量回到 1。看柱子是否在振动和同一只疯猪是否发出 `daywalkerchainbreak`。铥矿镐斧每次挖矿消耗 3 耐久，效率 4/3，按每根 7 次去壳和一次起振估算，理想共用 72 点。额外预留重复起振和中途被打断的余量。

**干扰。** 有猎犬、爬行恐惧或恐怖尖喙主动追打奶奶，且已在 5 单位内可以攻击时，开锁和清寄生虫期间先处理它。回到柱子旁重新看共振，过期就补敲。不要追击无关的洞穴生物。

**寄生。** 锁链断裂时生成三只 `shadow_leech`，每只 100 血。未锁定玩家的暗影生物受原版攻击资格限制。保持身甲，通过原版进食动作逐个吃生绿蘑菇，每个减 50 理智。奶奶理智上限 250，按当前疯狂状态停口，确认可以锁定，再攻击在地面上、脱离无敌动作的寄生虫。贴在疯猪身上时不可选中，等它挣扎甩下，必要时敲击被寄生的疯猪触发反应。记录每只的死亡归属。原版追踪列表清空后，用烤仙人掌回理智，每份加 15。与目标保持距离，趁没有攻击动作时吃到理智至少 47%。切勿提前恢复，以免剩余寄生虫无法攻击。疯猪会自行回到满血 10,000，再进入敌对。这个过程中的回血属于开场转换，不能算脱战重置。

**扑击。** 开战初期必须造成有效伤害才会解锁疲劳。扑击起步速度 11，前 5 帧有碰撞，随后第 12 帧交叉爪，伤害基数分别为 50 和 150。冲刺时沿原方向扑击，提前朝侧面走，别沿逃跑方向直线追击。交叉爪打空增加 1 疲劳，命中非小型目标减 1.5，累计到 3 触发疲惫。周围杂物也会影响结果。抓住疲惫窗口打，吃到反击后重新观察。疲惫未受击时会每 0.4 秒回复 20 点，潜行中每 0.4 秒回复 10 点，脱战时每秒回复 25 点。

**重砸。** 低于半血后才有重砸。先把自己放在裸露的柱芯旁边，等疯猪起跳。它会追踪到第 20 帧，在第 26 帧落地，重砸基础伤害 225。诱导破柱时等到第 19 帧再撤，破够后一起跳就垂直于扑来方向跑，尽量保持在飞行轨迹的同一侧。伤害半径 3，塌陷还会检查附近可破坏物。要看实际出现的 `daywalker_sinkhole` 是否破柱，不能按重砸次数算石头。低于 30% 还要防疲惫结束时的反击。柱子每根给 3–4 块绝望石，至少两根才够做身甲。三根全破还有额外支柱蓝图。战后通常得到 4–5 份纯粹恐惧。头盔和身甲合计需要 10 石、8 纯粹恐惧，单场无法凑够两件的全部燃料。

**终点。** 敌对个体生命降到 1，须由奶奶触发 `minhealth`，确认原版进入 `defeat`。第 36 帧才掉落。核对雕塑草图、两张护甲蓝图的实体和所有本场绝望石、纯粹恐惧的入包数。认输、拾取、实体消失和跨分片下一次刷新分别记录。原版在个体移除时同步击败，不能据此推定地表拾荒疯猪已经可打。

**原版对照。** `prefabs/mushrooms.lua`、`prefabs/veggies.lua`、`components/daywalkerspawner.lua`、`components/forestdaywalkerspawner.lua`、`components/combat_replica.lua`、`prefabs/daywalker*.lua`、`prefabs/shadow_leech.lua`、`prefabs/eyeofterror_sinkhole.lua`、`stategraphs/SGdaywalker*.lua`、`stategraphs/SGshadow_leech.lua`、`stategraphs/SGwilson.lua`、`brains/daywalkerbrain.lua`、`actions.lua`、`recipes.lua`、`tuning.lua`。

**场地与物资差异。** 原生洞穴试验使用 `--prison`。隔离模组只在双分片的离线 Caves 保持疯猪、柱子、寄生虫和塌陷活动，服务端派发给 `wicker_boss_commitment.OpenPrison`。备料检查包括可用的强力采矿工具、新鲜生绿蘑菇和烤仙人掌、头部照明或黑暗防护、身甲、手杖、理论近战耐久和拾取空间。开场至少要有 64% 生命、320 点标称治疗储备和退路。24% 生命或以下撤退。触发强制移动、死亡、离开柱阵过远、开锁超时、失去目标或读档后丢失现场关联时终止并重新检查。还没有从基地自行寻路和跨存档重建本场的实测。

**无护符路线，第 20–25 场。** 穿铥矿甲、矿灯帽，拿新鲜火腿棒。另带一件铥矿甲、一顶铥矿皇冠、铥矿镐斧、步行手杖、100 支吹箭、20 份火龙果派、8 个生绿蘑菇、12 份烤仙人掌和 4 颗发光浆果。进场已有身甲，全程不靠护符。挖矿时吃发光浆果，脱困后在有照明时把矿灯帽换成皇冠。发光浆果不保暖。寒冷时按体温和变化速率检查热食。护甲破损看实际耐久，不能依赖随机护盾。

**制作成本。** 两件铥矿甲、一顶皇冠、一把镐斧共需 18 铥矿、12 噩梦燃料、黄金斧和黄金鹤嘴锄各一把。矿灯帽需草帽、金块和萤火虫各一，火腿棒需猪皮一张、树枝两根、大肉两块。100 支普通吹箭如全部制作，需要 200 芦苇、100 犬牙和 100 雪雀羽毛。先用最多 50 支，强制留 50 支给至少两根柱子破碎后。可在对方疲惫时近战补伤害。远程消耗高，低成本纯近战尚未验收。第 1–19 场为历史开发对照，护符方案已排除。

**增加防护和弹药。** 第 26 场起带两顶皇冠，铥矿合计 22，噩梦燃料合计 16。第 28 场起带 120 支箭，制作共需 240 芦苇、120 犬牙、120 雪雀羽毛。出发时手上火腿棒，矿灯帽和甲已穿好，背包栏位中工具和备用装备共五格，料理与浆果四格，吹箭六格。砸掉至少两根柱子后才消耗预留的 60 箭。破柱前发射距离下限为 2.5，破柱后降到 1.5。距离中心 16 以内且对方正在收招时，先利用 8 单位内的射程打出一击，再决定是否返回。首次拾取前至少腾出四格，避免与原有背包物资冲突。战斗结束要再查实际剩余装备和格数，不建议在没有补给的生存档先试这套。黑暗采样、战斗中断和濒死撤退都保留在统计中。

**复验。** [逐场战报](reports/boss_trials.md#梦魇疯猪--nightmare-werepig)。当前记录使用第 30 场夏季装备，重开世界，初始时刻统一为夜间。四季一组只用于开发对照。首测地表替身不能替代下面的洞穴命令。混合场保持洞穴夜间，春雨加两块岩石，第 12 秒在角色附近加入一只猎犬。候补指令于第 30 秒发出。

```sh
python3 playtest/champion_world.py --boss daywalker --prison --scene autumn winter spring summer --recorded-kit --trace --insert 30 --limit 680 --timescale 10 --results /tmp/prison.jsonl
python3 playtest/champion_world.py --boss daywalker --prison --scene mixed --recorded-kit --trace --insert 30 --limit 680 --timescale 10 --results /tmp/prison.jsonl
python3 playtest/boss_report.py --seasons /tmp/prison.jsonl
python3 playtest/boss_report.py /tmp/prison.jsonl
```

Mine the outer layers first, then strike all three cores within six seconds. Keep body armor on and eat raw green caps until insane. Kill all three detached Shadow Leeches, restore sanity with cooked cactus, wait for full hostility, and lure slams onto the pillars before finishing the fight. The prisoner starts at one HP. Require a new, attributed surrender followed by native drops and actual pickup.

地表接续见[拾荒疯猪](#拾荒疯猪--scrappy-werepig)。

### 蜂王 / Bee Queen

**开战。** 依《主线引导手册》「蜂王（蜂后）」，在草地找流着蜂蜜的巨大蜂窝。普通蜂巢、蜂箱和缩小的蜂巢都不能替代。先绕一圈看清退路，留出一片远离蜂群、海岸和树林的空地。锤子用 3 树枝、3 石头和 6 草制作。养蜂帽用 8 蜘蛛丝、1 绳，在炼金引擎制作。主打法使用排箫，先取曼德拉草。制作普通吹箭还得存冬季雪雀羽毛，每支需要 2 芦苇、1 犬牙、1 雪雀羽毛。也可冬季狩猎海象爸爸收集成品。

原版 `beequeenhivegrown` 初始工作量 16，剩余低于 12 才开始判定，普通运气下单次概率为 `min(0.8, 1 - 剩余工作量 / 12)`。剩余归零也可能没敲出来，原版会补回 1。观察 `worked` 和巢穴能否继续工作。看到停止受锤先等动画结束，地面出现蜂蜜或蜂巢块均不算召唤。通过原底座的 `entitytracker` 找到 `queen`，核对它确实属于该巢且目标是奶奶。蜂王以目标到出生点的距离判断是否保留仇恨，60 以内才保留。绕行尽量在 48 以内，超过 53 停战。

**战斗节奏。** 蜂王 22,500 血，基础移速 4，攻击周期 2 秒，起手范围 4，命中范围 6，伤害 120。前摇第 14 帧判定，还要给角色半径和转身留时间。命中会在目标位置留下蜂蜜，打空也可能把蜂蜜落在前方。蜂蜜把地面速度倍率压到 0.4。评估移动路线时沿整段检查蜂蜜，避开兵蜂与蜂王夹击。不能只检查终点。

| 剩余生命 | 原版机制 | 奶奶的应对 |
|---|---|---|
| 75% 以上 | 缺兵时一次召 4–5 只，补兵冷却 18 秒 | 先拉开射击，挥击时向干净地面退。别为了清一只兵蜂放弃对蜂王的输出。 |
| 50%–75% | 补兵目标提高到 8，可能连续补兵，冷却 16 秒 | 绕开蜂蜜，兵蜂贴近时才考虑吹奏，保留后半场用量。 |
| 25%–50% | 补兵冷却 7 秒，至少 4 名部下时可点名集火，冷却 20 秒 | 看蜂王状态和兵蜂实际锁定目标。进入集火后优先处理近身蜂群，蜂王后撤时使用远程武器。 |
| 25% 以下 | 补兵冷却 12 秒，可连召，集火冷却 16 秒 | 避免被逼出巢区。吹奏后核对睡眠，兵蜂未睡着或提前醒来就重新拉开。 |

普通兵蜂原版名 `beeguard`，180 血，初始速度 3，每 2 秒攻击 30。集火时速度 8，每 1.5 秒攻击 40。尖叫会警戒部下，集火另有独立状态。两种信号不能混用。养蜂帽带蜂类防护标签，兵蜂命中后会根据护甲标签调整后续硬直频率。养蜂帽不能保证吹奏不被打断。

**远程打法。** 在原版蜂巢上调用 `wicker_boss_commitment.OpenHive`，只接明确派发的任务。已装备坎普斯背包、铥矿皇冠、新鲜火腿棒。背包中放锤子、步行手杖、两支排箫、亮茄头盔、另 9 顶皇冠、240 支普通吹箭、20 火龙果派、12 西瓜冰、4 发光浆果。背包增加 14 格，主物品栏和背包合计 29 格。吹箭每叠 20，240 支占 12 格，消耗掉的箭腾出战利品位置。带了背包就不能再穿身甲，皇冠破损后要及时换新，夜间有实际发光效果才能安心保留皇冠。

- **材料量。** 10 顶皇冠合计 40 铥矿、40 噩梦燃料，必须在相应远古伪科学站制作。备用亮茄头盔需要 4 纯粹辉煌、2 亮茄外壳，在辉煌铁匠铺制作。240 支吹箭全做要 480 芦苇、240 犬牙和 240 雪雀羽毛。加上两支排箫还要 10 芦苇、2 曼德拉草和 2 绳。已经有成品时按缺口准备。普通运气下坎普斯背包也很难取得。这套用来检验战斗上限，暂无低成本配装通过证据。
- **接战。** 前半段也使用吹箭，距离不足时切杖向外拉开，利用兵蜂移速慢的窗口。普通吹箭每次对蜂王造成 100 点，理想命中需 225 支。后续给兵蜂留弹药。贴身、弹尽或猎犬逼近时用火腿棒。比起一看见兵蜂就吹奏，集火结束时再吹奏能减少被下一声尖叫立刻唤醒的情况。若皇冠没有触发护盾，兵蜂围攻且血量偏低时先向外跑，再吃火龙果派。夏季看体温趋势选择西瓜冰。黄昏或夜间先吃发光浆果，确认法术生效后保留皇冠。
- **收尾。** 蜂王死亡动画第 15 帧还会叫醒兵蜂，第 28 帧掉落物品。先离开近身蜂群，继续换盔、回血和吹奏。清掉醒着的兵蜂，再逐个打掉沉睡的。核对本人最后一击、蜂王冠、捆绑包装蓝图和 6–7 份蜂王浆。通过死亡事件里记录的物品编号找皇冠、蓝图和蜂王浆，处理蜂王浆合并堆叠。确认入包后交还候补单。夹具还会核对蜂王雕塑草图、蜂巢长再生计时和每只兵蜂的击杀归属。
- **中止。** 当前位置离巢过远、目标飞走、追错蜂王、离开任务、强制移动、死亡、血量不高于 24% 或超时都不能记成胜利。保存加载后丢失现场关联会退出并要求复查。尚未验证远行备料、跨存档重接和把蜂王浆送回基地。

**代码对照。** 本机原版 `prefabs/beequeenhive.lua`、`prefabs/beequeen.lua`、`prefabs/beeguard.lua`、`prefabs/honey_trail.lua`、`brains/beequeenbrain.lua`、`stategraphs/SGbeequeen.lua`、`components/commander.lua`、`recipes.lua`、`tuning.lua`。蜂王和兵蜂对玩家的基础伤害均有 0.5 倍系数，普通玩家未减伤前分别为 60 和 15，集火兵蜂为 20。

**出发检查。** 现有派单入口要求蜂巢可敲且在 24 以内、锤子总耐久至少等于当前工作量、排箫至少 20 次、手杖、免手持光源、单击至少 50 的近战武器剩余理论伤害合计至少 22,500、已装备扩展背包、铥矿皇冠总耐久至少 7,200、普通吹箭至少 240、可食用发光浆果至少 3、火龙果派至少 20。通用战斗承诺还检查没有待执行的指令、退路可走、生命值至少 64%、回血储备至少 400 点及夜间照明等。这些门槛用于避免带着明显不足的物资开战，实测配装另有余量。当前入口没有硬性要求西瓜冰，夏季应在派单前另查降温。近战备选试过养蜂帽与火腿棒，尚未通过，尤其不能把集火时段算作安全输出时间。已验证的远程方案成本很高，仍需测试普通背包和更少远古材料的组合。

**复现。** 参见[逐场战报](reports/boss_trials.md#蜂王--bee-queen)。夹具提供装备和接近蜂巢的起点，30 秒时插单。原生蜂巢生成失败时不替换成刷出的蜂王。使用新世界，具体地形和天气以回执为准。

```sh
python3 playtest/champion_world.py --boss beequeen --hive --scene autumn winter spring summer mixed night --recorded-kit --insert 30 --limit 760 --timescale 12 --trace --results /tmp/bq-seasons.jsonl
```

Start with a generated giant hive. Verify the summon through its own tracker, leave room to dodge across clean ground, and save flute charges for the end of a focus command. Keep the crown on with Glow Berries after dark. Finish the surviving guards before collecting the crown, blueprint and jelly. The trial supplies an expensive kit. Field acquisition and reliable clears remain open.

### 龙蝇 / Dragonfly

**寻巢与开战。** 按《主线引导手册》「龙蝇」，找沙漠里的岩浆池群，从空旷一侧接近。观察龙蝇的原生刷新点和退路，远离可燃物、岸边、仙人掌密集区和其他怪群。原版 `dragonfly_spawner` 持有自己的龙蝇和岩浆池。战斗时看的是龙蝇与它自己出生点的距离。按 `brains/dragonflybrain.lua`，到 60 或被水包围会重置。没有可用目标也可能软重置、回满血。玩家与龙蝇相距 60 并不必然重置，两者可能正在巢穴两侧。奶奶为转身留余量，绕行落点控制在距出生点 50 以内。

**普通挥击。** 27,500 血。常态攻击周期 4 秒，起手后第 15 帧命中，基础伤害 150，判定还要算目标半径。不要等到伤害出现才开始跑。观察上一次起手和攻击冷却，提前收刀切手杖，避开这一击再回身。暴怒后变为 3 秒周期、300 基础伤害，另有火焰与连续震地。这里是原始数值，实际掉血看护甲和护盾。

**岩浆虫。** 生命跨过 80%、50%、20% 三条线会启动产卵。龙蝇会飞往不同的岩浆池。原版 `rampingspawner` 的前三波通常依次 5、6、7 只。每只基础血量 500，移速 5.5，30 秒后自毁。计时从各自出生开始。不要以第一只死亡或母体回头作为整波结束信号。持杖沿外侧跑，避开幼虫跳扑、燃烧物和熔岩池。走直路会引到海边，贴着池子绕又可能迎面撞到新生的幼虫。即时检查下一段地面和落点是否都能走，清空后再靠近母体。

**排箫。** 原版在没有待产幼虫且最后一只死亡时尝试转火。排箫影响半径 15，默认 10 次，可用 5 芦苇、1 曼德拉草和 1 绳制作。看到转火后在安全距离吹奏，等真正进入睡眠并在第 16 帧恢复常态。吹奏成功、龙蝇睡着、暴怒解除要分开确认。不要在地震命中前硬吹。若睡眠被阻断，先退出打击区再尝试。雨天仍带排箫，不能预设降雨一定解除暴怒。

**冰杖断波。** 最后一只出生后，下一波的 30 秒计时和它的 30 秒寿命重合，不能指望它每次都先死。等这波产完，优先选择自毁倒计时最长、8 单位内的幼虫。其余幼虫近身或母体准备挥击时先躲。普通冰杖可用长矛和蓝宝石制作，有 20 发。幼虫基础冻结抗性 3，每发加 1 点寒冷，间隔太久可能衰减。冻住时原版 `SGlavae` 触发 `inevitabledeath`，母体立刻从存活数扣除这只。记录冰杖命中与实际冻结事件，不能按出手次数推算。最后一只冻住前先准备好排箫。

**代码对照。** 本机原版 `prefabs/dragonfly_spawner.lua`、`prefabs/dragonfly.lua`、`brains/dragonflybrain.lua`、`stategraphs/SGdragonfly.lua`、`components/rampingspawner.lua`、`prefabs/lavae.lua`、`stategraphs/SGlavae.lua`、`prefabs/staff_common.lua` 和 `tuning.lua`。显式开战入口是 `wicker_boss_commitment.OpenDragonfly`，本轮由夹具发起，现场条件不符就拒绝。收尾核对最后一击，拾取死亡掉落的鳞片和配方为龙鳞火炉的蓝图。眩晕期间提前打出的鳞片不算终点。

**背包与预算。** 出门已穿铥矿甲和铥矿皇冠，手持新鲜火腿棒。背包带手杖、排箫、普通冰杖、矿灯帽、暗夜剑 2 把、另 3 件铥矿甲、另 2 顶皇冠、20 火龙果派、12 西瓜冰。共 4 件铥矿甲、3 顶皇冠和 2 把暗夜剑，需 36 铥矿、38 噩梦燃料、2 活木。先解锁魔法制作并找到可用的远古伪科学站。带满耐久装备仍要留两个背包格给鳞片和蓝图。若要打整晚，普通矿灯帽在默认速率下只有约 468 秒，按最长实测时长另带替换光源。

- 主动开战先确认原生巢、尚未重置的龙蝇、退路、血量、手杖、免手持光源和至少 3 次排箫。减伤达 90% 的身甲合计耐久至少 3,000，携带的食物标称回血至少 400，单击 50 以上的可用近战武器按剩余次数覆盖本体剩余血量。火腿棒会随时间变质，最低消耗还需另测。冰杖目前是策略可选项，没带时可能出现更多波次。
- 冬天食物会逐渐变凉。奶奶在体温低于 11 时尝试在距池中心约 7.6 的位置借热，回到 34 后结束保温。原版热源影响到 10，伤害半径 5。低温接近池子时也要留躲闪距离。超过 48 且太靠近池子就退出，温度逼近过热时择机吃西瓜冰。防寒、散热与幼虫路线可能冲突，战报分别列出体温与伤害。
- 强制移动、死亡、重置、离场或血量落到 24% 时解除战斗承诺。拾取前体温仍需管理。原版龙蝇雕塑草图必须掉落，夹具不要求捡起草图或所有宝石。待派任务须在收尾后转正。没有自动从基地搜索巢穴或跨存档重接本场的证据。

**精简打法。** 用新鲜火腿棒从头打到尾，省去两把暗夜剑，护甲总量减到 3 件铥矿甲、2 顶铥矿皇冠。制作这批护甲共 26 铥矿与 20 噩梦燃料。手杖、冰杖、排箫、矿灯帽与两种食物保持不变。第 18 场秋季用火腿棒命中 475 次。出门路上耽搁太久要重算伤害和腐坏时间。两套都没用书或墙。修墙隔离幼虫的方案需另验，不能让围墙封住奶奶的退路。

**复现。** [分场战报](reports/boss_trials.md#龙蝇--dragonfly)。依次为标准、夜间开战和精简配装。第 30 秒插入候补任务。使用本机离线专用的 `active_lava` 保持原生怪物和巢穴醒着。夹具预置物资、把奶奶送到场地并调用正式开战入口，没有强设仇恨，也不送落地灯。

```bash
python3 playtest/champion_world.py --boss dragonfly --lava-field --scene autumn winter spring summer mixed rocks --recorded-kit --insert 30 --limit 940 --timescale 12 --trace --results /tmp/df-seasons.jsonl
python3 playtest/champion_world.py --boss dragonfly --lava-field --scene night --worn armorruins minerhat hambat --kit cane panflute icestaff minerhat nightsword nightsword armorruins armorruins armorruins armorruins minerhat --books --food dragonpie=20 watermelonicle=12 --insert 30 --limit 940 --timescale 12 --trace --results /tmp/df-night.jsonl
python3 playtest/champion_world.py --boss dragonfly --lava-field --scene autumn winter spring summer --worn armorruins ruinshat hambat --kit cane panflute icestaff minerhat armorruins armorruins ruinshat --books --food dragonpie=20 watermelonicle=12 --insert 30 --limit 940 --timescale 12 --trace --results /tmp/df-ham.jsonl
```

Fight inside the natural nest boundary. Kite each wave, freeze its last hatchling and play the pan flute when Dragonfly enrages. Confirm sleep before resuming melee. Keep two slots for the scale and furnace blueprint. The fixture supplies the gear and starts at the nest. Finding the desert and gathering the materials remain untested.

### 中庭外的复活骨架 / Stalkers outside the Atrium

**先决定心房的用途。** 按《主线引导手册》「中庭外的复活骨架」和原版 `prefabs/fossil_mound.lua`，在洞穴敲石笋收齐 8 片化石，打暗影棋子取普通暗影心房。主线还要用心房召唤织影者，优先留给中庭。只有明确派发这场战斗时才调用 `OpenFossil(actor, mound)`。友方引导任务的附身暗影心房不能替代普通心房。选远离家、海岸、洞穴深渊和中庭的空地，给追击和散落的化石留出空间。

**拼装与召唤。** 夜间在没有其他复活骨架的分片放下第一片，原版 `REPAIR` 加七次。第 5 片决定形态，让奶奶本人带着心房留在堆旁 8.5 单位内。认准正确形态 `form=1` 才继续。拼错要敲掉重来，目前会停手保住心房，尚未自动拆错堆。中断后可把同一堆重新派给奶奶，按实物数量补足。拼完复查时间、位置和形态，再用 `GIVE` 交心房，预留 40 理智损耗。核对世界管理器登记的实体，等复活动画的无敌结束才出手。

| 场地 | 实测物资，另带 8 化石和 1 普通心房 | 行动 |
|---|---|---|
| 地表 | 矿灯帽、木甲、新鲜火腿棒，包内手杖、4 火龙果派、2 西瓜冰 | 地表型在本版不会主动反击。主动追近连续打，走远换手杖，附近猎犬或影怪锁定自己时先处理。不能靠自卫触发。天亮会自行崩碎，即使掉了心房也不能算奶奶击杀。 |
| 非中庭洞穴 | 矿灯帽、铥矿甲、新鲜火腿棒，包内手杖、暗夜剑、另 1 铥矿甲、4 火龙果派、2 西瓜冰 | 看 `SGstalker` 起手，挥击第 32 帧、骨牢约第 26 帧前持杖向外跑，直线被挡时换角度。躲开再换武器回身打。不要把中庭织影者的地刺、仆从或护盾阶段套进来。 |

**洞穴木甲打法。** 用木甲 3 件（穿 1 备 2）替换两件铥矿甲，去掉暗夜剑，全程用新鲜火腿棒。保留矿灯帽和手杖。每次挥击或骨牢前优先跑出范围，躲完再打。冬季要给拾取留出保温时间，4 份火龙果派的实测局在收尾前已用完，受冻掉 6 血。备足矿灯燃料覆盖组装、战斗和拾取，冬季木甲组实测总用时最长 109 秒，开战前现在至少要有 145 秒。冬季改备 6 份火龙果派，正常速度实测吃了 5 份。

**何时延期。** 以下是当前策略的预算。地表开工至少剩 59 秒夜晚，交心房前至少剩 43 秒，带足约 70 秒免手持照明。洞穴也在夜间召唤，备 145 秒光源。两地近战武器按单击至少 50、总伤害至少 4000 核对。地表备至少 40 回复，洞穴至少 120 回复，洞穴身甲按减伤至少 80%、合计剩余耐久至少 650 检查。火腿棒会变质，要复查实际伤害。低温时收尾仍要进食。胜利要求奶奶补最后一击，确认原版掉落，再收回新掉的心房和八块化石。拾取允许绕行，拿不齐就报告缺件。

**复现。** [战报与逐场证据](reports/boss_trials.md#中庭外的复活骨架--stalkers-outside-the-atrium)。两种夹具均预置物资和场地，奶奶自己组装与召唤。地表首夜四格，另加 `--night-segs 1` 可测短夜拒绝。洞穴用真实双分片，固定夜间。两者都不送落地灯，混合场从夜间开始。第 15 秒插入候补任务。

```sh
python3 playtest/champion_world.py --boss stalker_forest --fossils --scene autumn winter spring summer mixed --recorded-kit --insert 15 --limit 165 --timescale 10 --trace --results /tmp/forest-bones.jsonl
python3 playtest/champion_world.py --boss stalker --fossils --scene autumn winter spring summer mixed --recorded-kit --insert 15 --limit 200 --timescale 10 --trace --results /tmp/cave-bones.jsonl
python3 playtest/champion_world.py --boss stalker --fossils --scene winter --limit 200 --timescale 1 --trace --worn minerhat armorwood hambat --kit cane armorwood armorwood shadowheart fossil_piece fossil_piece fossil_piece fossil_piece fossil_piece fossil_piece fossil_piece fossil_piece --books --food dragonpie=6 watermelonicle=2 --insert 15 --results /tmp/wood-bones.jsonl
```

The Forest Stalker wanders and collapses at dawn. Chase it and verify the killing blow. In the Caves, dodge swings and bone snares, then recover the newly dropped heart and all eight fragments. Both tests start with supplies on hand.

### 克劳斯 / Klaus

**找到袋子再决定是否开战。** 按主线引导手册 `side.json` 的「克劳斯」，冬天去桦栗树林或墓地一带找锁链赃物袋，标记袋子和两条可走的退路。赶长角无眼鹿撞一棵仍能砍的树，捡任一款鹿角。`prefabs/deer.lua` 要求碰撞速度平方至少 60，树桩无效。常规冬季服由 `klaussackspawner` 排期，按默认设置入冬后约 1–3 天生成，冬季盛宴另有计时。先查袋子是否已关联克劳斯或真钥匙，避免白耗鹿角。

**铥矿配装。** 身穿铥矿甲、铥矿皇冠，手持新鲜火腿棒。背包放 1 根鹿角、1 根手杖、2 把暗夜剑、另 2 件铥矿甲、另 2 顶铥矿皇冠、1 顶矿灯帽、15 份火龙果派和 9 份西瓜冰。不带书。三套铥矿装备和两把剑合计 30 铥矿、34 噩梦燃料、2 活木，需可用的远古伪科学站和魔法科技。普通装备另需猪皮、肉、树枝、海象牙、金块、草帽和萤火虫。火龙果派可用火龙果加三根树枝，西瓜冰可用西瓜、树枝和两块冰。西瓜冰保鲜期短，到场前复查新鲜度。以上是已测携行量，最低需求尚未测定。

**绝望石替代路线。** 先打洞穴梦魇疯猪取得头盔和盔甲蓝图。将上面的铥矿装备换成共 4 件绝望石盔甲、3 顶绝望石头盔，合计 36 绝望石、28 纯粹恐惧，武器和食物不变。穿在身上的装备可自修，修理受理智和套装影响，开战前只计算眼下剩余耐久。此套只有一场冬季胜场。

**开袋门槛。** 按本轮数据暂定，仅用于主动消耗鹿角。可切换且单击至少 50 的近战武器，按剩余次数估计总伤害至少 15000，另留击杀两只坎普斯的余量更稳。火腿棒不计次数，需另看鲜度。减伤至少 90% 的身甲耐久合计至少 3000，连同减伤至少 80% 的头甲合计至少 5800。单份实际回血至少 15 的可食用料理合计至少 480，另核对能升温、降温的食物都在。此处耐久下限是为筛掉明显不足的配装而选的经验值。大理石甲的减速、皇冠的护盾和追击路线都会改变实际损耗。触发自卫时沿用通用承诺检查和 220 点治疗门槛。

| 战况 | 决策与确认 |
|---|---|
| 接到指定袋子 | `wicker_boss_commitment.OpenStash` 检查订单、血量、武器、护甲、可撤路线、治疗量、鹿角和锁。黄昏或夜间还检查免手持照明。用原版 `USEKLAUSSACKKEY`，鹿角会消失且返回 `WRONGKEY`。只在袋子的 `entitytracker` 看到新克劳斯才转入战斗。 |
| 第一条命 10000 血 | 围绕袋子留出跑道。普通双挥第 16、27 帧结算，快挥第 1、12 帧，后者往往来不及全躲。换手杖向外撤，第二击过后再换武器回身打。半血时注意坎普斯，近处明确追奶奶的增援才切目标。绝不选中红蓝宝石鹿，减员会引发狂暴。 |
| 地面亮圈 | `SGdeer` 蓝鹿在 `magic_pre` 第 19.5 帧放冰圈，红鹿在 `magic_pst` 第 25 帧放火圈。落点取施法时的位置。提前约半秒起跑，尽量绕开鹿和本体的碰撞体。选点留出冰圈 3.4、火圈 4 的余量，直线回程穿圈就等本体走出。冰圈减速、后续冻结，红圈可点燃，碰圈会把体温拉向 −2 或 72，冬天也带冷食。 |
| 首次死亡与第二条命 | 保持原目标并等待挣链和回到半血，仍可处理体温。第二条命 5000 血，扑咬第 26 帧重瞄，第 35 帧结算。优先找横向净空大的跑道，留甲承受追踪命中。狂暴、丢鹿、目标丢失、复活超时或血量降到 23% 退出承诺。 |
| 真钥匙与掉落 | 二次死亡第 27 帧监听本体 `dropkey`，只捡同一袋子追踪的那把钥匙。等尸体消失再对原袋使用真钥匙，验证钥匙消耗、锁消失和原袋抛出的包裹。普通 4 包，冬季盛宴 6 包。坎普斯背包是随机掉落。 |

```sh
python3 playtest/champion_world.py --boss klaus --stash --scene winter spring summer autumn night mixed --recorded-kit --insert 30 --trace --timescale 10 --limit 550 --results /tmp/klaus.jsonl
python3 playtest/champion_world.py --boss klaus --stash --scene winter --books --food dragonpie=15 watermelonicle=9 --worn armordreadstone dreadstonehat hambat --kit deer_antler3 cane nightsword nightsword armordreadstone armordreadstone armordreadstone dreadstonehat dreadstonehat minerhat --insert 30 --trace --timescale 10 --limit 550 --results /tmp/klaus-dreadstone.jsonl
```

`--stash` 布置一只原版锁袋并指派目标，奶奶自行开战，原版生成克劳斯、宝石鹿和援兵。夹具不强设仇恨。战时普通砍树单先进候补，确认开袋后转正。目标已经袭击奶奶时也可进入单独自卫，未绑定袋子的自卫只跟到真钥匙掉落。此分支没有自动寻找赃物袋的任务。春、夏、秋为预置袋压力场。实测尚未覆盖自然找袋、赶鹿、取角、制备全部物资、逐包拾取拆包或存读档续战。

The assigned-stash trial starts with a stocked Wickerbottom beside a locked sack. It requires her antler action, both lives of the same Klaus, living gem deer, the matching key and native bundle drops. Off-season cases test combat in a prepared encounter.

### 远古守护者 / Ancient Guardian

**路线与触发**。按手册 `side.json` 和 `shadow.json` 的 S001、S002，从洞穴遗迹沿迷宫找到围墙花园。记下最近能退回的通路和四根遗迹柱，绕开虚空边缘。先核对有没有已经取得的远古钥匙。原版 `prefabs/minotaur.lua` 只在世界未标记 `ATRIUM_KEY_FOUND` 时往新箱里放钥匙，反复击杀未必再给。需要钥匙时应优先查已有存放位置。

**首胜配装**。穿矿灯帽和铥矿甲，持新鲜火腿棒，带手杖、备用矿灯帽、2 把暗夜剑、另 2 件铥矿甲、15 个火龙果派，留两格拿角和钥匙。此套装要先解锁魔法科技和可用的远古伪科学站。仅 3 甲和 2 剑就要 18 铥矿、22 噩梦燃料、2 活木。手杖需 1 海象牙、2 金块、4 树枝。检查明火以外的头部照明、护甲耐久、食物新鲜度和理智。两把满耐久暗夜剑共 200 次攻击，按 68 点计算，单打 10,000 血需要 148 次命中。实际会随装备损耗切换。此处没有召唤帮手。

**不用远古科技的柱侧打法**。穿矿灯帽、大理石甲，手持新鲜火腿棒，背包放手杖、备用矿灯帽、另 5 件大理石甲、15 份火龙果派。共需 36 大理石、12 绳子做甲。火腿棒用 1 猪皮、2 树枝、2 大肉。甲会减速 30%，走位成本更高。第 12 场冬季从柱侧绕到背面，4.40 秒柱子震动且守护者眩晕，火腿棒打中 170 次，跳砸仍造成 5 点伤害。第 12–15 场同一套装备四季各通过一次。开阔地没有柱子掩护时，要为正面冲锋留足护甲。

| 观察 | 奶奶的动作 | 原版依据 |
|---|---|---|
| 远距离刨地 | 1.5 秒起跑准备期会追踪朝向。若能走到柱子背面，保持柱子挡在中间。否则用手杖横移，避免向墙角或落石区直跑。 | `chaseandram.lua` 在 `canrotate` 期间持续重瞄。起跑速度 17，跑动攻击第 1 帧便命中。 |
| 贴身且甲完好 | 距离不超过 4.3，当前身甲还能扛下至少 90 点且血量高于 48%，利用刨地和咬击前摇近战。打完换甲补血。 | 近身提前跑仍可能被追踪命中。普通咬击第 16 帧命中。没有足够护甲时不套用换血打法。 |
| 冲撞障碍 | 观察真实眩晕后再上去打。小于 0.3 秒的短冲撞可只进入受击动作。柱子还会引发落石。 | `charge_barrier` 可打断，`quake_on_charge` 触发落石。绕着柱子跑过不能当成撞晕。 |
| 60% 血附近开始跳砸 | 起跳前约 1 秒锁定位置，约 1.5 秒起跳。按目标点沿起跳方向再加 2 估算落区，避开范围并观察落空眩晕，回身输出。 | `SGminotaur.lua` 的空中动作第 14 帧震地。跳跃冷却存在时，目标离开近战范围仍可能触发下一跳。 |
| 暗影触手与收尾 | 避开大血滴和触手。离开触手 6 以上，等靠近掉落点的触手消失再捡角。约 3 秒后箱子出现，按原版开箱动作只取钥匙。 | 大血滴第 21 帧出触手。触手攻击距离 4、放弃追踪距离 6，每 30 秒检查能否消失。开箱还需等待动画。 |

战斗入口使用正式 `wicker_boss_commitment.Engage`，全程保留有效的附魔书候补。取角只认本体掉落，开箱只认原版死亡生成器对应位置的新箱，实际打开后才查钥匙并转移。钥匙和角都在奶奶手中才结算本次任务。缺钥匙、物品被他人取走、目标丢失及收尾超时分别退出，不能靠原本库存冒充成功。

```sh
python3 playtest/champion_world.py --boss minotaur --garden --scene autumn winter spring summer --recorded-kit --insert 30 --trace --timescale 10 --limit 500
python3 playtest/champion_world.py --boss minotaur --garden --pillar --scene winter spring summer autumn --books --food dragonpie=15 --worn minerhat armormarble hambat --kit cane minerhat armormarble armormarble armormarble armormarble armormarble --insert 30 --trace --timescale 10 --limit 500
```

`--garden` 使用新建的地表、洞穴双分片，检查原生重生点、守护者和四根柱子。只在隔离测试的洞穴分片加载 [active_garden](../playtest/fixtures/active_garden/modmain.lua)，在原生守护者和遗迹柱生成时保持其运行，避免无人客户端导致休眠。场景不给落地灯，不强制索敌。夹具把奶奶放在战场附近并交付目标和物资。追加 `--pillar` 从某一根原生柱子的侧方出发。必须核对同一帧的柱子碰撞与冲撞眩晕事件，跳砸眩晕不计。普通 `--boss minotaur` 使用地表替身场，两者分开记录。

The linked Caves trial requires an awake, retaliating Guardian, a confirmed hit, its own horn, and the key from its own chest. It starts near the Walled Garden with a supplied kit. Independent maze navigation, crafting and taking the key onward to the Atrium remain unverified.

### 暗影棋子 / Shadow Pieces

**以拿到普通暗影心房为目标。** 三只一起出现时先打一级骑士（900），再打二级主教（2,500），留三级战车（10,000）。这条路线至少要打掉 13,400 血。剩余棋子升级时回满，提前分摊输出会浪费武器和时间。三级战车的传送落点就是奶奶当时的位置，留它到最后的代价是要备足防具。另一种思路是先杀战车、最后打骑士，可以避开三级传送，但要另测高阶突刺；当前脚本只实现前一种顺序。

**准备棋盘**

1. 天然路线按引导手册配齐三种可疑大理石部件，修好三座雕像，留到新月夜用镐开采。若需要草图，可走满月的机械棋子路线。满月不能直接拿暗影心房。天然路线尚未实测。
2. 陶轮路线先检查已有草图。陶轮需 2 石砖、2 木板、4 树枝。给陶轮对应草图，分别放入石砖或大理石，配方每尊另需 2 石头。月亮碎片材质不用。把三尊放在同一片空地，留直线退路和照明，避开其他棋子。手册写关联范围约 15，当前原版 `prefabs/chesspieces.lua` 的半径为 **12**。实测相对起点为骑士 (−3, 0)、主教 (−6, 4)、战车 (−6, −4)，最远两尊相距 8。
3. 只有明确交给 `wicker_boss_commitment.OpenChess(actor,pieces)` 的三尊才可以拆。检查地表、新月夜、三种齐全、正在挣动、都能锤、两两不超过 11.9、附近无第四尊或旧战局。检查候补、血线、照明、原版退路和物资，再用锤子敲骑士。只敲一次，等原版连锁转化。装饰雕塑不作为搜索目标。

**装备与消耗**

- 锤子、满燃料矿灯帽、行走手杖、新鲜火腿棒，大理石甲共 8 件（含身上）、橄榄球头盔 2 顶，火龙果派 17 份、西瓜冰棍 7 份。留一格给心房。白天可以换头盔分担磨损。单算这 8 件甲就要 48 大理石、16 绳子，属于高消耗方案。头盔另需 2 猪皮和 2 绳子。火腿棒需 1 猪皮、2 树枝、2 大肉。材料取自本机 `recipes.lua`。
- 主动敲击前的近战检查要求单件武器伤害至少 50 才计入，按可用次数相加估计总输出至少 13,600，躯干防具吸收率至少 90% 才计入，合计剩余耐久至少 5,000。检查可回血量至少 160。数值是本打法的备战估算，不能保证打完。第 2 场六件大理石甲起始耐久合计 4,410，战车剩 949 血时奶奶阵亡。已经被追击时不会因消耗了开战储备而重做敲击检查。

**战斗与收尾**

| 阶段 | 观察与动作 | 失败处理 |
|---|---|---|
| 出场 | 等三尊消失并在原位附近观察到不同种类的一级棋子，跟踪实体。骑士近身突刺第 3 或 5 帧命中，穿甲集中击杀。 | 不能拿别处的棋子补缺。无连锁、重复对象、错误死亡顺序都不记胜。 |
| 升级 | 死亡升级感应半径 25。攻击前核对其他活棋距目标不超过 21，等实际等级和升级来源一致再打。 | 棋子分散时停手等靠拢。漏升级不能靠杀同种棋子补算。 |
| 主教 | 出手即拉开，群鸦追身时切杖直跑，离开伤害圈再折返。战车在场时同时看传送，不能追进群鸦。 | 路线采样避开海岸和障碍。矿灯帽留在头上，甲不足时换备用。 |
| 战车 | 传送后第 17 帧打中，三级半径 5.36。常速 6 乘手杖 1.25 只能跑 4.25，大理石甲还会减速。实测跑速不够时留在原位穿甲扛，利用无敌期吃派，解除无敌立刻反击。 | 低于 65% 血开始找治疗机会，20% 触发撤退。冬天留派，夏天看体温补冷食。 |
| 心房 | 监听最后那只战车的原版掉落实体，执行拾取，核对最终持有者是奶奶。战斗承诺结束后候补书单才可转正。 | 地上掉落、其他人捡走、已有库存、附身暗影心房均不算本次拾取。 |

`--new-moon` 只预置雕塑、月相和物资。夹具从外部交付三件目标，独立检查挥锤、原位出生、逐只有效命中、死亡等级、升级来源、掉落及持有者。加 `--night-segs 2` 让战斗跨过天亮，去掉该选项可在固定夜景验证照明。普通 `--boss chess` 直接生成敌人，只适合诊断交战。实测见[逐局战报](reports/boss_trials.md#暗影棋子--shadow-pieces)。

```sh
python3 playtest/champion_world.py --boss chess --new-moon --night-segs 2 --scene autumn winter spring summer --recorded-kit --insert 30 --trace --timescale 10 --limit 500
```

The prepared-board trial starts with three ordinary sculptures. Wickerbottom swings the hammer, waits for each native upgrade, kills knight → bishop → rook and retrieves the exact heart. The fixture still supplies the kit and assigns the board. Gathering sketches, crafting, transporting and choosing the board autonomously remain open.

### 双子魔眼 / Twins of Terror

**召唤前。** 按《主线引导手册》`side_ref_twinofterror1`、`side_ref_twinofterror2`，给盒中泰拉一份噩梦燃料，确认变红后夜间开启。提前找无海岸、树墙和建筑封路的开阔地。横向至少要留出一次 5 单位的走位，最好两侧都能跑。远离营地和中立生物。黄护符占身体栏，不能同时穿木甲或背包。每次出发检查实际耐久、照明剩余秒数、全套物资能否放进身上的格子、食物新鲜度和剩余夜长。当前接战门槛只检查时段、护具、武器、治疗量等基本条件，不会自动凑齐下列整套物资。

**看两只的状态。** 本机原版 `prefabs/eyeofterror.lua` 让同一个 `twinmanager` 跟踪两只各 10,000 血的魔眼，合计低于 13,000 时向两只发出变形事件。优先压制 `twinofterror1`，它的召唤冷却只有 5.4 秒，另一只为 18 秒。第二只普通冲锋冷却只有 1.75 秒。图鉴称呼容易误导，在这个版本的 `SGeyeofterror` 中按冲锋、撕咬和召唤来防。不能按《泰拉瑞亚》的激光弹道来躲。

| 普通 / 变形 | 一次冲刺距离，速度 × 时长 | 应对 |
|---|---|---|
| 一号 | 20 × 1.0 / 22 × 0.7 | 从冲锋方向侧移。躲开后若另一只醒着且在射程内，可以换目标射击。 |
| 二号 | 23 × 0.4 / 25 × 0.5 | 变形后下一次连冲会重新瞄准。`charge_pst` 第 13 帧锁向，第 17 帧起冲，重新检查两条路线。 |

**动作顺序。** `wicker_boss_commitment` 查原版管理器，`wicker_combat_twins` 对两只分别读状态、时间、朝向和剩余冲程。两条线相交时找能同时让开且可通行的侧移点。先避伤，再补甲。附近有至少两只清醒且以奶奶为目标的雏眼时尝试排箫。按实际睡眠状态重判，另一只睡着就尽量不碰它。生命低于 76% 且 4 单位内至少两只清醒雏眼在追她时，尝试先拉开 8 单位，落脚点与当前雏眼位置至少相距 7 单位。继续检查两条冲锋路线，间隔 2.4 秒才能再次用这步走位。安全空档吃火龙果派。对飞在岸边的目标，先用执行器相同的陆路检查确认射击是否还要挪步。无法从当前位置出手时，尝试从另一个角度接近。若前方无路，沿可走的方向向开战地点退，最多连续退 2 秒，并暂缓吹奏 7 秒，给魔眼飞回陆地的机会。射击时按分出的单支吹箭核对命中，耗尽后用火腿棒。第一只死亡后继续追同组幸存者。白天离场或失去同组目标时退出，不能把消失当击杀。

**不戴护符的跨夜方案。** 亮茄头盔、铥矿甲、新鲜火腿棒，背包带手杖、两顶备用亮茄头盔、三支排箫、160 支吹箭和 36 份火龙果派。每顶亮茄头盔需要 4 纯粹辉煌、2 亮茄外壳及相应制作站。铥矿甲需要 6 铥矿和 4 噩梦燃料。仍为后期物资。头盔提供查理免疫，不能照亮周围。第 9 局三夜累计削掉约 18,334 血，限时内未击杀。第一夜结束后可能留下雏眼，白天只反击正在追她且距离不超过 3.5 的清醒个体。确认有可用近战武器才出手，血量过低先治疗或撤离。不要把白天算作没有消耗的等待时间。

**历史对照成本。** 180 支普通吹箭单靠制作就需要 360 芦苇、180 犬牙和 180 雪雀羽毛。三顶铥矿皇冠和一件魔光护符合计 14 铥矿、15 噩梦燃料、一颗黄宝石，另算改造盒子的燃料。原版皇冠每次触发护盾的概率为 33%，持续 4 秒，冷却 5 秒。两支新排箫共 20 次，若都制作还需两根曼德拉草、10 芦苇、两条绳子。不能按每次必出护盾或一次吹奏就能安全站桩 20 秒来算。配方与参数见本机 `recipes.lua`、`tuning.lua`。这是高成本验证方案，当前没有证据证明常规生存档值得凑齐这些物资。

**海岸和跨夜用第 13 局无护符配装。** 穿亮茄头盔、铥矿甲，手持新鲜火腿棒。背包放手杖、备用亮茄头盔、三支排箫、180 支吹箭、36 份火龙果派，无书。两顶头盔共需 8 纯粹辉煌、4 亮茄外壳。三支全新排箫若都制作，合计 15 芦苇、3 曼德拉草、3 绳子。第 13 局实际用尽了 180 支箭、30 次吹奏，再用火腿棒收尾。默认 `--recorded-kit` 只恢复胜场物资，需显式加 `--terrarium` 验证召唤与掉落。首夜延长的战果不能证明跨夜必胜。

**海岸与跨夜。** `--shore` 在地图上找自然海岸。沿 16 个方向在 12、14、16 单位处探测海水，结果写入 `shore_sample`。采样值不等于精确离岸距离。起点周围留有走位空间，`--scene rocks` 在起点附近额外布置两块岩石。夜间开局起点还有一盏夹具的提灯。`dark_without_helm` 表示曾不在光里且没有亮茄头盔免疫。`--night-segs` 指首夜，以后由原版季节组件调整。`returns_hit` 是重新命中过原目标的回场次数。原版盒子由夹具喂燃料和启动，白天不重置库存或角色。

```sh
python3 playtest/champion_world.py --boss twins --terrarium --recorded-kit --scene rocks --shore --limit 800 --timescale 10 --trace --results /tmp/twins-shore.jsonl
python3 playtest/champion_world.py --boss twins --terrarium --recorded-kit --scene night --night-segs 7 --return-night --limit 1800 --timescale 10 --trace --results /tmp/twins-return.jsonl
```

**四季复验优先用修补方案。** [第 24–27 局](reports/boss_trials.md#双子魔眼--twins-of-terror)在延长夜晚四季各赢一局，冬季用掉 16 份派，仍要检查低温。保留第 13 局其余物资，用同格可堆叠的 6 个亮茄修补套件换掉备用头盔。六个套件需要 6 纯粹辉煌和 6 亮茄外壳。头盔低于 48% 耐久时，奶奶在生命不低于 60%、没有逼近的冲锋、8 单位内没有正攻击她的清醒雏眼或其他处于攻击状态的敌人时尝试修补。优先躲避、恢复和控场。使用原版 `ACTIONS.REPAIR`，确认消耗一个套件、头盔耐久回满且可装备。中断时重新观察。预留给其他任务的头盔和套件不动。没有第二顶头盔兜底，套件耗尽或无安全窗口仍有风险。

```sh
python3 playtest/champion_world.py --boss twins --terrarium --scene winter spring summer autumn --limit 800 --timescale 10 --trace \
  --worn lunarplanthat armorruins hambat --kit cane lunarplant_kit lunarplant_kit lunarplant_kit lunarplant_kit lunarplant_kit lunarplant_kit panflute panflute panflute \
  --books --food dragonpie=36 --darts 180 --results /tmp/twins-repair.jsonl
python3 playtest/boss_report.py --seasons /tmp/twins-repair.jsonl
```

**第 6 局的历史对照。** 由夹具预先穿戴铥矿皇冠、魔光护符、新鲜火腿棒，带手杖、两顶备用皇冠、两支排箫、180 支吹箭和 30 份火龙果派。延长夜晚赢过一场，护符跨天耗尽后两次失败。双子逻辑不会让奶奶从背包自行佩戴护符。

**Solo procedure.** Feed one Nightmare Fuel to the Terrarium. Sidestep both charge lanes, use the flute on clustered hatchlings and focus the faster summoner. Pull inland if the shore blocks a shot. Save the ham bat for the last stretch. Both deaths, the Shield of Terror, the Twins statue sketch and the box cooldown are required. The return test also checks survivor identity and renewed damage.

### 恐怖之眼 / Eye of Terror

**找盒子和选场地。** 按《主线引导手册》支线 `side_item_eyemask_eye`，找森林里的特殊宝箱，取出盒中泰拉。用普通盒子。喂噩梦燃料会转成双子战。远离营地、海岸和密集建筑，留出绕圈和撤离空间。原版盒子夜里先等 5 秒，再预警 10 秒，随机选一名玩家，在附近召唤。奶奶单人作战时仍需检查 Boss 的实际目标。入场动画第 122 帧才解除无敌。优先在黄昏准备好，夜里开战。

**已赢过的配装。** 矿工帽、木甲、新鲜火腿棒，带手杖、备用木甲、橄榄球头盔、备用矿工帽和 14 份饺子，无书。夹具在夜间开局还放一盏亮着的提灯。追击很容易跑出灯圈，开战时戴矿工帽，白天再换防具。夜间的接战检查还要求武器、防具、能回复至少 100 血的食物、当前生命至少 65%、可走的撤退路线以及没有冲突的指令。退到 25% 血就解除战斗承诺。这些是机器人当前的准入条件，配装仍有精简空间。

| 准备 | 原版用料 |
|---|---|
| 火腿棒 ×1 | 猪皮 1、树枝 2、大肉 2。临战制作，腐败降低伤害。 |
| 木甲 ×2、橄榄球头盔 ×1 | 木头 16、绳子 5、猪皮 1。5 根绳子另需割下的草 15。 |
| 矿工帽 ×2 | 草帽 2、金块 2、萤火虫 2。两顶草帽另需割下的草 24。检查燃料。 |
| 步行手杖 ×1 | 海象牙 1、金块 2、树枝 4。需要提前备好海象牙。 |
| 饺子 ×14 | 每锅可用鸡蛋 1、小肉 1、胡萝卜 1、浆果 1。单次配齐需这四种原料各 14。四季对照组另带 3 份爆炒填馅辣椒。每锅可用辣椒 1、小肉 1、浆果 2。冬季最冷仍有失温伤害。 |

**打法。** 满血 5000，低于 65% 时触发变身。普通冲锋在起手第 11 帧结束追踪，变身后第一冲到第 25 帧才锁定方向。持续横跑，遇地形阻挡先找能重新看见目标的侧路。变身后会连冲 3–5 次。冲锋收招有两种，若还要再冲，第 13 帧停止转向、第 17 帧就再次起冲，这时别贴脸。最后一冲收招或嘲讽才追上去打。咬地第 25 帧判伤，先撤出范围，留意坑洞。优先打近身雏眼，顺手打范围内的蛋。蛋 15 秒后孵化，雏眼继承蛋的剩余血量。原版 `commander` 登记的雏眼属于本体。距离超过 40 时可能解除归属。失去归属的雏眼或无主猎犬仍在攻击奶奶时，在近距离自卫。出手时复核目标，排除盟友和其他玩家的随从。

**天亮和掉落。** 日出时松开追击，等原版飞离。之后再次开启同一个盒子。同一个体回场时，按离场以来增加的世界天数，每天回复最大生命的 5%，同一个世界日内可以不回。回到阈值以上会退回第一形态。实战区分死亡、原版生成眼面具、盒子进入冷却，以及奶奶拾取战利品四件事。现在带盒子的夹具核对前三项。

```sh
python3 playtest/champion_world.py --boss eyeofterror --terrarium \
  --books --food perogies=14 pepperpopper=3 --worn minerhat armorwood hambat \
  --kit cane armorwood footballhat minerhat \
  --scene spring summer autumn winter --limit 320 --timescale 10 --trace --results /tmp/eye.jsonl
python3 playtest/champion_world.py --boss eyeofterror --terrarium --recorded-kit \
  --night-segs 4 --return-night --scene night --limit 700 --timescale 10 --trace --results /tmp/eye.jsonl
python3 playtest/champion_world.py --boss eyeofterror --terrarium --night-segs 4 --return-night \
  --books --food perogies=14 pepperpopper=3 --worn minerhat armorwood hambat \
  --kit cane armorwood footballhat minerhat --scene mixed dusk --limit 760 \
  --timescale 10 --trace --results /tmp/eye.jsonl
```

`--terrarium` 用原版盒子组件启动召唤。开关由夹具操作。白天照常运行生存决策，第二夜不重置人物或库存。默认夜间场景是延长夜晚，只有指定循环时钟才能验证天亮中断。短夜单场可用 `--night-segs 2`，不加 `--return-night`。回场核对原实体、原盒子、`flyback` 和回场后本人再次造成伤害。详见[战报](reports/boss_trials.md#恐怖之眼--eye-of-terror)。

The Terrarium fixture operates the switch. The game selects the target and handles both arrivals. Wickerbottom supplies all combat actions. Fetching and activating the box herself and collecting the mask remain separate progression checks. Local sources include `prefabs/terrarium.lua`, `prefabs/eyeofterror.lua`, `prefabs/eyeofterror_mini_projectile.lua`, `stategraphs/SGeyeofterror.lua`, `tuning.lua`, `recipes.lua` and `preparedfoods.lua`.

### 普通座狼 / Warg hunt

**何时接战。** 沿可疑土堆追踪，先认出大个体并把战场移到开阔陆地。普通座狼没有 `epic` 标签。附魔书指定讨伐地皮后，核对选中的座狼个体。站岗或协助时也要有实时目标，目标撤销后恢复普通避险。原版 `SGwarg.lua` 的咬击在第 11 帧，嚎叫在第 10 帧召唤猎犬。避开咬击后用火腿棒还击，附近有猎犬冲到身边时先击退猎犬。复查随从的实际首领，不能把另一只座狼或玩家的跟随者当成召唤物。额外野狗必须确实在攻击奶奶。

**实测携行。** 橄榄球头盔、木甲、新鲜火腿棒，包内放步行手杖、备用木甲和橄榄球头盔、饺子 12 份。同版十个场景各赢一场，每场吃 1–3 份。黄昏、夜战和混合局开场戴矿工帽，包里保留橄榄球头盔。冬季体温曾降到 4，夏季升到 60。赶路和长战另备保温或降温，不能把这几场的吃饭量当作出门上限。春雨局中过雷，出发前检查防雷。长矛对照局同样打中本体 31 次，仅造成 1054 伤害，吃了 10 份饺子仍然阵亡。当前讨伐优先准备新鲜火腿棒。

```sh
python3 playtest/champion_world.py --boss warg --hunt --recorded-kit \
  --scene baseline autumn winter spring summer rocks adds --limit 220 --timescale 10 \
  --trace --results /tmp/warg-hunt.jsonl
python3 playtest/champion_world.py --boss warg --hunt --scene dusk night mixed \
  --books --food perogies=12 --worn minerhat armorwood hambat \
  --kit cane armorwood footballhat --limit 220 --timescale 10 \
  --trace --results /tmp/warg-hunt.jsonl
# 长矛对照，曾阵亡 / Spear comparison, previously fatal
python3 playtest/champion_world.py --boss warg --hunt --scene baseline \
  --books --food perogies=12 --worn footballhat armorwood spear \
  --kit cane armorwood footballhat spear --limit 220 --timescale 10 \
  --trace --results /tmp/warg-hunt.jsonl
python3 playtest/boss_report.py --seasons /tmp/warg-hunt.jsonl
```

`--hunt` 在座狼所在的地皮提交普通讨伐单，夹具不强行设置仇恨。核对 `hunt_marked=true`、`hunt_kills`、本人造成有效伤害和原版死亡。只给 `--recorded-kit` 只会带上同样的东西。月线另需验证活跃的月亮裂隙、陆地、目标死亡时未着火，保留尸体并等附身。当前单场按原版死亡停止。

Source checks use the installed guide entry `guide_w_bf37125b0212`, `prefabs/warg.lua`, `SGwarg.lua` and `prefabs/hambat.lua`. A marked Warg kill does not verify the later lunar mutation.

### 远古织影者的两套打法 / Fuelweaver loadouts

**亮茄路线。** 月线开裂隙后，在辉煌铁匠铺做亮茄剑 ×2、亮茄头盔 ×2、亮茄魔杖 ×4，共用 28 纯粹辉煌、34 亮茄外壳。另备铥矿甲 ×2 和步行手杖。穿头盔和甲，持一把剑。剩余装备 8 格、钥匙和心房及化石 3 格，最后 4 格分别装火龙果派 ×40、果冻沙拉 ×40、生绿蘑菇 ×40、生火腺 ×20。开打前三种仪式材料陆续消耗，腾出三个拾取格。备战量来自[空门实测](reports/boss_trials.md#织影者自主召唤与回收--fuelweaver-ritual-and-recovery)，没有测出最低携带量。最紧的一场用了 199 次魔杖和全部 40 份果冻沙拉，少一把魔杖就无法照此执行。头盔能防黑暗袭击，但不点亮地面。长途照明和回程物资应另存，尤其注意食材的剩余保鲜期。

1. **先看退路。** 从骨架复活点检查各方向至少 12 单位的可走路线。直线被挡时，试走两段，第一段为 6、9 或 7.5，第二段为 9、12 或 15。第二段不得切入复活点 5.5 内，终点离复活点至少 12。退路只用于开战检查，敌人移动后仍要重新判断。只有门口符合暗影任务或有明确战斗授权时才开门。当前最低物资检查包括能防黑暗的头盔、5 个新鲜生绿蘑菇、仍有耐久的亮茄魔杖和回理智料理。它只能排除明显缺项，5 个蘑菇不能保证够用。
2. **在晚上复活。** 插远古钥匙。普通暗影心房放在化石堆 8.5 单位内，在装上第 5 块化石前就位，保持到拼完。原版 `fossil_mound.lua` 在跨到第 5 块时查心房，附近有心房则选正确形态。八块拼好后，交心房者本人须在中庭区域，骨架离已激活的门不超过 8.5，世界中无其他存活的复活骨架。交付普通心房会扣 40 理智。消耗前检查装备、体温和回程。
3. **先保住照明和头部，再换武器。** 亮茄头盔让魔杖的单发弹射目标上限从 5 增到 7。编织暗影免疫结束后才锁定，优先拦截即将被吞的仆从。魔杖射程 8，第一发后短暂停火让弹射生效。大门挡住贴身路线时重算到仆从的路线。护盾仍在且暂时没有需要拦截的仆从时，逐个吃新鲜生绿蘑菇。确认库存减少和理智下降，原版进入疯狂后停吃，清掉引导者。门中心沿两轴各 14.55 单位内会受心控影响。理智低时，先确认能跨出边界且回得来，再持杖跑出，施法结束立即回场。清小怪不能耽误回场，织影者跟出边界会衰亡。盾消失、指挥官没有士兵且理智低于 19% 时，优先吃果冻沙拉，也可用蔬菜鸡尾酒或烤仙人掌。保留铥矿甲，换剑输出。
4. **确认结算。** 原版死亡动画第 304 帧才掉落。检查暗影香炉、骨头盔和骨甲的原版生成事件，以及任务层 `shadow_S038` 的击杀事实。若因回门衰亡只掉心房，不算胜利。战利品生成、捡入背包、交绝望石、开裂隙分别记录。

**冬夜的额外门槛**。开打前要有能反复使用的保温或补温方法。第 49 轮将一把剑换成 24 份爆炒填馅辣椒，奶奶在攻击空档依照体温、食物温度和胃中余温选餐。第 32.10 秒第一份的冷却比例为 0.07，第 513.83 秒第 15 份已达 0.85。原版 `components/perishable.lua` 和 `components/edible.lua` 使热食在携带期间降温，基础温差只剩 15% 时，这一战还要打 554 秒。该局仅寒冷就造成 573 点累计伤害。不要靠多带同一批热食批准长战。空门新配装改用生火腺。体温不高于 12、环境不高于 8 且仍在降温或已到零下时，确认没有余温或生效中的补热效果才吃。夏夜实测体温最高 58，仍未覆盖实际过热。

**未开月线时**可尝试风向标、手杖、生绿蘑菇和回理智料理的组合。第 40 轮用了亮茄剑，仍有 85 只仆从被吞。这是对照测试，不能证明纯暗影路线可行。单人首杀不能依赖自己尚未取得的骨甲、骨头盔或香炉。

```sh
python3 playtest/champion_world.py --boss fuelweaver --atrium-ritual --scene autumn winter spring summer --limit 1600 --timescale 18 --trace --insert 60 --results /tmp/atrium.jsonl
python3 playtest/boss_report.py /tmp/atrium.jsonl
```

`--atrium-ritual` 只提供双分片世界、到场位置、物资和任务入口，奶奶自己插钥匙、放第一片、修补七次、交普通心房。原版大门认领目标才转战斗，三件战利品必须由本次掉落且归奶奶持有。战后交绝望石和开启裂隙另验。开打前已插钥匙或已有正确的部分骨架时，正式决策可接着做，完整夹具只接受从空门开始。

The ritual starts with a stocked Wickerbottom at an unused gate. She assembles the skeleton, summons the gate-bound boss, fights in body armour and recovers the three tracked drops. The fixture supplies materials and transport. Opening the rift is a separate objective.

旧对照 `--atrium --recorded-kit` 使用新生成的地表、洞穴和原有的中庭大门。通过跨分片请求在洞穴生成唯一的奶奶。夹具预置装备与第一块化石堆，调用原版钥匙交易、七次修复和心房交易，后续由正式服务端决策。脚本强制夜晚并保留所选季节，拒绝黄昏和混合条件。该对照不验自主仪式。两个中庭选项都省略时走地表模拟场。

要复现障碍，保留启动器打印的临时目录。自主路线在 `--atrium-ritual` 后加 `--replay-atrium "$run"`，旧对照用它替换 `--atrium`，`run` 指向该次隔离双分片测试目录。工具在新目录复制两边存档，仅加载双方都有空时钟的第 2 号初始快照。缺失则停止。运行中决策和随机事件可能不同。第 53–55 轮即用同一张地图定位退路问题。重放不提供独立样本的胜率下限。

### 织影者与回血 / Fuelweaver healing

从第 40 轮开始，离线服保持原版 `stalker_minion` 生成的两个仆从变体常醒。回执中 `woven` 是实际生成数，`consumed` 是收到原版吞食事件的数量，`woven_hits` 是奶奶对仆从的直接伤害命中数，`boss_healed` 是实际回升的生命值。用 `--trace` 按实体编号看 `WOVEN` 的生成、命中武器与吞食时间，并对照 `BOSS_HEAL`。风向标间接击杀不能算作手杖命中。满血附近有治疗溢出，不能只按吞食数乘 400。

### 藏影女王的切换条件 / Shrouded Queen

以下是按本机 `tuning.lua`、`prefabs/charlie_boss.lua`、`stategraphs/SGcharlie_boss.lua` 和 `prefabs/charlie_boss_trial.lua` 拆出的打法。第 100 轮秋季首次击败女王，第 105 轮秋季首次打通两战。女王 18500 血。进房前给第二战留出弹药、光源、耐久、理智和回血余量。第一战单独备足亮茄剑耐久。若沿用憎恶满包方案，多带一把剑就要明确腾出一格并复核弹药缺口。不能在转场时从夹具补货。

| 看什么 | 奶奶怎么做 | 原版依据 |
|---|---|---|
| `attack` 举手施法 | 先让她瞄准，再侧绕到背后。只后退容易被三路同时追上。背后贴墙就先找能走通的切线 | 第 8 帧停止转身，第 22 帧停止修正攻击方向。第 33、37、40 帧分别生成中路和横向偏移 4 的两路仆从 |
| 95% 血开始出现暗影手和藤蔓反击 | 留退路，优先贴身打一刀后退出 6 格范围，反击结束再回身。近战距离太短且没有退路时暂缓出手 | `ShouldVineCounter` 检查攻击者距离，近战 5、远程 4，另加攻击者半径。反击第 19 帧开始、39 帧撤掉范围 |
| 85% 血开始切换反击和反射 | 反射期间停用弹射和投射武器，找近战窗口。能触发藤蔓反击时，另一套打法是拉到触发距离外投射，先看实伤再追击 | 看实际 `isreflectingprojectiles` 和 `canvinecounter`。切换受 10% 血量损失和 4–6 秒最短间隔控制，嘲讽第 23 帧切换反射效果，第 26 帧开始布置投射物或地藤 |
| 单目标 20% 血以下 | 留出回旋空间，先避开扑击方向，清贴身追兵再回击。多人时不能沿用单人阈值 | 跑者生成阈值随目标数增加，1–4 个目标依次为 20%、25%、30%、35% |
| 女王倒地 | 保留照明、准备下一战，追踪同一房间内生成的憎恶。女王的死亡只能完成第一段 | 出口由 `ms_defeated_shrouden` 结算后生成 |

**女王的光照取舍。** 原版 `charlie_boss_projectiles.lua` 只在目标有玩家视觉、没有夜视且不在光里时累积暗处时间，超过 0.3 秒才解除跟踪。亮茄头盔可提供防黑免疫，不能据此认定脚下无光或投射物已经失去目标。第 97 轮起在免疫仍生效时先省下发光浆果，按原版光照继续判断。第 104 轮起，亮茄头盔耐久低于 30% 时，在安全间隙提前吃浆果。两段的头身换装统一由 `wicker_combat_response` 处理，避免单次伤害估算和防黑要求反复互换装备。藤蔓在 6 单位内追踪，步行目标进入 1.2 单位会被缠住。侧移需兼顾下一根藤和身后的墙，进入 `pinned` 后不能继续当作可自由走位。

**躲开交叉攻击。** 第 99 轮起，奶奶先检查站定 27 帧和走近目标的路径。若会被追上，在 16 个方向中比较未来 26 帧各自与每根藤、每只仆从及飞弹的间距。原版藤蔓生成后 0.3 秒开始检测，速度从 9 降到 6，每帧最多转 5 度。预测每根藤都可能锁定她，实际锁定由原版决定。已经钻出的藤、检测时间结束的藤和同次施法已命中过她的仆从不重复避让。第 100 轮起，自己的炸弹落地后立即重选绕后路线，避免第 37 帧正好撞上侧路仆从。第 102 轮起，女王进入受击动作时检查原版已排定的反击。若没有强制嘲讽覆盖它，立即退开，争取额外 8 帧。墙边先查可走的回场路线，再看魔杖的落点和理智。

**第 105 轮首通配装。** 穿亮茄头盔、虚空长袍，手持懒人魔杖。背包里放另一把懒人魔杖、亮茄剑 1 把、虚空风帽 1 顶、虚空修补套件 10 个、亮茄炸弹 160 枚、火龙果派 38 份、果冻沙拉 20 份、发光浆果 6 颗，无书。下表按第四套做装备，食材换成 38 火龙果、114 树枝、40 叶肉和 40 蜂蜜。第一战后保住全部 40 次传送和 122 枚炸弹。第二战用尽两把杖，最后一道光束起手时仅余两次传送。下一道光束缺少余量。这套物资只证明有一场能赢。

```sh
python3 playtest/champion_world.py --boss charlie_boss --shadow-chain --recorded-kit \
  --scene autumn --limit 1600 --timescale 10 --trace --results /tmp/queen-chain.jsonl
python3 playtest/boss_report.py /tmp/queen-chain.jsonl
```

[实战第 105 轮](reports/boss_trials.md#女王到憎恶连战--native-two-boss-trial)用新世界、预置物资与原版房间。同一角色连续完成两战和 12 次踩眼。重放命令另开世界，不固定原种子。自然路线还需验证采集、制作、献祭、进场和返程。

**连续两战的开发配装。** 第 100 轮只带一把剑。反射期间近战，切到藤蔓反击且反射已消失时退到投掷距离，保留 120 枚炸弹给憎恶。该场对女王有 153 次剑击、36 次有效爆炸，第二战开场余 121 枚。第 101 轮起再尝试用一组虚空修补套件替换备用长袍。原版每件套件修满一件匹配装备。已穿戴的风帽也要检查照明。修补前查材料、预留、威胁和原版动作，完成后查套件减少一个且目标护甲回满。遇新攻击就重新判断。套件堆叠上限 10，空出一格即可携带。

下表四套早期试验都穿亮茄头盔和虚空长袍，手持懒人魔杖，另备一把懒人魔杖、一顶虚空风帽、38 份火龙果派、20 份蔬菜鸡尾酒、6 颗发光浆果。下表包括身上穿的长袍。前两套带两把亮茄剑，后两套带一把。两把魔杖另需 2 步行手杖、4 噩梦燃料、4 橙宝石。若都从零做，以上食谱合计 38 火龙果、114 树枝、20 番茄、40 胡萝卜、20 冰。原料可按原版食谱替换，未计烹饪途中食用、腐败和返程补给。

| 试验配装 | 辉煌铁匠铺直接材料 | 暗影术基座直接材料 | 消耗约束 |
|---|---|---|---|
| 120 炸弹、3 件长袍 | 92 纯粹辉煌、88 亮茄外壳、20 注能月亮碎片 | 16 纯粹恐惧、14 暗影碎布 | 全部炸弹留给憎恶 |
| 140 炸弹、2 件长袍 | 108 纯粹辉煌、104 亮茄外壳、24 注能月亮碎片 | 12 纯粹恐惧、10 暗影碎布 | 做 24 批得到 144 枚，4 枚留在营地。只在切换阶段启用藤蔓反击且没有反射时用超出 120 枚的部分。出手前重查距离、周围实体、反射和保留量 |
| 160 炸弹、2 件长袍 | 116 纯粹辉煌、113 亮茄外壳、27 注能月亮碎片 | 12 纯粹恐惧、10 暗影碎布 | 做 27 批得到 162 枚，留 2 枚。第 100 轮过女王，进入憎恶战 |
| 160 炸弹、1 件长袍、10 套件 | 116 纯粹辉煌、113 亮茄外壳、27 注能月亮碎片 | 18 纯粹恐惧、16 暗影碎布 | 每个套件用 1 纯粹恐惧、1 暗影碎布。必须有时间完成原版 REPAIR |

```sh
python3 playtest/champion_world.py --boss charlie_boss --shadow-chain --scene autumn \
  --limit 1600 --timescale 10 --trace --books --food dragonpie=38 vegstinger=20 wormlight=6 \
  --bombs 120 --worn lunarplanthat armor_voidcloth orangestaff \
  --kit sword_lunarplant armor_voidcloth armor_voidcloth voidclothhat sword_lunarplant orangestaff \
  --results /tmp/shadow-chain.jsonl
```

复验第二套时将 `--bombs 120` 改为 `--bombs 140`，在 `--kit` 中去掉一件 `armor_voidcloth`。第 100 轮配装用 `--bombs 160 --kit sword_lunarplant armor_voidcloth voidclothhat orangestaff`，保留其余参数。下列命令使用第四套，进入憎恶战时用 `carry_*` 字段记录剩余物资。头部、身体防具按槽位汇总可用耐久，剑和魔杖记录剩余次数。

```sh
python3 playtest/champion_world.py --boss charlie_boss --shadow-chain --scene autumn \
  --limit 1600 --timescale 10 --trace --books --food dragonpie=38 vegstinger=20 wormlight=6 \
  --bombs 160 --worn lunarplanthat armor_voidcloth orangestaff \
  --kit sword_lunarplant voidclothhat orangestaff $(printf 'voidcloth_kit %.0s' 1 2 3 4 5 6 7 8 9 10) \
  --results /tmp/shadow-repair.jsonl
```

第 101 轮在女王战用掉 2 套，憎恶出现时又用 1 套。第 102 轮在第四套基础上把 `vegstinger=20` 换成 `leafymeatsouffle=20`。果冻沙拉每份用两块叶肉和两份蜂蜜，共 40 叶肉、40 蜂蜜，替换上面的番茄、胡萝卜、冰。原版新鲜时每份提供 50 理智，蔬菜鸡尾酒为 33。果冻沙拉保鲜时间更短，出发前现做，并核实奶奶能吃且食物未腐坏。两种食物都得先检查持书人预留量。原版依据见 `preparedfoods.lua`、`tuning.lua` 和 `components/forgerepair.lua`。虚空套件制作另见本机引导手册的「做一份虚空修补套件」。

`--shadow-chain` 自动选用原版双分片房间。交接须看到女王死亡、原版试炼追踪器换成房间内憎恶、两者分别受奶奶有效伤害。中途不补物资、不换角色、不重置血量。第二段沿用踩眼、任务、原版结算和胜利退出检查。改用 `--shadow-arena` 只考察女王战以及下一只 Boss 是否出现。单练憎恶时仍用 `--boss abomination --shadow-arena`。这些入口均不验证自行取得入场资格。

**两战交接。** 女王死亡后，在同一房间等原版追踪器生成憎恶。第 102 轮女王死亡到换战相隔 13.23 秒，奶奶曾趁这段时间整理背包，失去一把满耐久魔杖。第 103 轮开始，有 `commitment.awaiting` 且没有即时危险时，进入 `survive_boss_transition`，每 0.2 秒复查。可响应追兵、黑暗、冷热等威胁，保留强制移动和召回。新阶段绑定、超时或撤销后退出。对照 `QUEEN` 与 `SUCCESSOR` 两行的 `carry_*`，检查物资是否在等待期间意外丢失。第 104 轮两次快照均有 37 次传送、122 枚炸弹，进入第二战后修复了耐久归零的长袍。第 8 道光束开始时尚有 16 次传送，奶奶刚被暗影嘴连咬，传送时再次受击并死于光束收招。下次要同时检查暗影嘴的攻击时机、击退恢复帧和传送实际落地。

The Queen alternates between projectile reflection and a close-range vine counter. Check the active effect before choosing a weapon. The three lanes lock before the minions spawn. The next boss must be fought with the remaining inventory.

### 暗影憎恶实战 / Umbral Abomination in the cave arena

先按第 3 节取得女王入场资格。自然路线要连续过女王和憎恶。以下预算单算憎恶一战。洞穴原版房间启用局部温控并阻挡雨水，季节主要影响途中备战、入场时的体温和出场后的生存。复验要单列穿过洞穴、进入房间、返回营地三个环节。

**低血停攻，先保命。** 原版 `charlie_boss_trial.lua` 在 `ms_defeated_shrouden` 后才生成出口。退到墙边仍会被追到。第 86 轮起，奶奶在房间内降到 20% 血或以下就停止进攻，优先躲光束、钻地和近身撕咬，检查尖刺，再找机会吃火龙果派。回到 60% 才恢复进攻。期间持书人的新指令留在原来的队列里。强制移动、撤回和死亡仍然打断战斗。第 86 轮从最低 7 血救回，胜利后原单转正。第 87 轮第二次低血仍死于光束。低血自保适用于同一房间内的女王和憎恶，其他 Boss 仍按各自原有撤退规则。

**传送预算。** 每把懒人魔杖 20 次，两把共 40 次。按本机 `prefabs/staff_common.lua` 的原版施法代价，每次消耗 15 理智。蔬菜鸡尾酒新鲜时每份恢复 33。实际还受光照、装备、食物新鲜度和理智上限影响。第 87 轮用完 12 份，最后光束时未传送。自第 88 轮起在光束现身时记录实际理智、两把魔杖合计余量和鸡尾酒库存。低于 50 理智不主动传送。即使数量充足，受击、落点阻挡和物资预留也可能打断动作。

**第 76 轮首胜配装。** 这是一套实测能装进背包的后期方案。下表按本机 `recipes.lua` 从零制作估算直接材料，不含建站、取得材料、做菜和女王战的消耗。材料与装备名按本机 `languages/chinese_s.po` 核对。

| 来源 | 携带量 | 战前备料 |
|---|---|---|
| 辉煌铁匠铺 | 120 枚亮茄炸弹、1 顶亮茄头盔、1 柄亮茄剑 | 共 88 纯粹辉煌、85 亮茄外壳、20 注能月亮碎片。炸弹分 20 次制作 |
| 暗影术基座 | 3 件虚空长袍、2 顶虚空风帽 | 共 20 纯粹恐惧、16 暗影碎布 |
| 远古科技 | 2 把懒人魔杖 | 共 4 噩梦燃料、2 步行手杖、4 橙宝石。满耐久合计可传送 40 次 |
| 补给 | 38 火龙果派、12 蔬菜鸡尾酒、6 发光浆果 | 火龙果派可用 1 火龙果加 3 树枝。蔬菜鸡尾酒可用 1 番茄、2 胡萝卜和 1 冰。留下回程份额，实际食用前查新鲜度和温度 |

进房前戴亮茄头盔、穿虚空长袍、手持懒人魔杖。其余 15 格为 6 组炸弹、3 组食物、2 件虚空长袍、2 顶虚空风帽、1 把备用懒人魔杖和 1 柄备用剑。没有额外空格拾取掉落。战后须先确认腾出的格数。秋季首胜用掉 108 枚炸弹，73 次命中，25 次传送确认到位，吃了 15 份火龙果派、8 份蔬菜鸡尾酒和 2 颗发光浆果。传送到位次数只反映成功动作，消耗还需核对法杖耐久。依赖亮茄、暗影和远古科技，不能据此判断只走暗影线就能筹齐物资。

```sh
python3 playtest/champion_world.py --boss abomination --shadow-arena --recorded-kit \
  --scene autumn winter spring summer --limit 1400 --timescale 10 --trace \
  --results /tmp/abomination-seasons.jsonl
python3 playtest/boss_report.py /tmp/abomination-seasons.jsonl
```

**先选物资。** 进场带步行手杖、亮茄头盔、虚空长袍和备用护甲。亮茄头盔能防黑暗伤害，不能照路。使用发光浆果后，核对身上的原版光源和当前亮度再换虚空风帽，光源剩余不足 18 秒时恢复防黑暗头盔。糖豆提供缓慢回血。火龙果派与饺子新鲜时都能恢复 40 生命，前者在第 12 帧进食，后者在第 28 帧。预留的食物和装备不能挪作战斗消耗。

| 距离和资源 | 怎么打 | 库存估算的依据 |
|---|---|---|
| 近身，亮茄剑 | 躲过第一拳，等连续判定结束再补刀。贴脸时切剑，避免自伤 | 第 60 轮 26 刀打掉 1807 生命。按这一局的伤害估算约需 231 刀，单把 200 次耐久不足，需备用武器 |
| 中远距离，吹箭或阴郁回旋镖 | 普通吹箭适合短时间连续攻击。回旋镖随飞行距离增加伤害，配虚空套。跟踪本次投出的弹体，等它实际命中再确认 | 吹箭第 61 轮平均约 54 点，纯吹箭需要约 296 支，几乎挤满背包。回旋镖第 65 轮平均约 35 点，单把 85 次。两者都需近战后备 |
| 原版空场，亮茄炸弹 | 只在憎恶房间中使用，距离超过 5.5，目标附近没有其他玩家、建筑或需要保护的单位时才向目标位置投掷。传送和追踪时停手。被逼近时先拉开 | 第 67 轮每次命中 220。满血 16000 理论至少 73 次有效命中。辉煌铁匠铺每组 6 枚，消耗 4 纯粹辉煌、4 亮茄外壳和 1 注能月亮碎片。120 枚占 6 格，需 20 组。先确认世界已开相应科技并能补给 |

**按血量改变走位。** 门槛对应本机构建的 `prefabs/shrouden.lua`。帧数来自 `stategraphs/SGshrouden.lua` 和 `prefabs/charliearena_spike.lua`，以每秒 30 帧计算。

- 满血时先找两条横切通道。出拳第 4 帧锁定方向，约第 18 帧进入连击。拳头两侧各 3.5，连续约一秒。近处向侧面穿出，靠近矩形末端可向外退。脱离拳头后还要检查暗影手的行进方向。场角要留击退余量。
- 到 95% 开始钻地追踪和地刺。换手杖，尽量穿过场地。从地底追上时保持移动，出土后还有连续伤害。普通刺升起第 29 帧伤人，多根一起看。另避开正在闪光、即将引爆的刺。
- 到 5/6 解锁光束。消失前留出长直道，重新出现立即按新位置选方向。到 2/3 出现额外召唤与组合攻击，不能把刚停顿当成长输出窗口。到 1/3 可放宽光束，第 75 帧还要继续跑，等第 120 帧后再确认是否能回击。
- 血空后留下眼球。保持移动穿过中心，折返时等它恢复可踩状态。原版判定为距中心小于 0.75，或小于 1.3 且朝向偏差小于 45 度。核对奶奶自身的 12 次 `ms_stompshrouden`、Boss 的 12 次 `death_hit`、`death_final`、承诺胜利、世界事件 `ms_defeated_shrouden` 和任务记录。单独的生命归零无法证明终结。

**区分两种钻地。** 在原版房间，憎恶面前 10 单位没有有效地皮时，即使普通钻地尚在冷却，也可能向场内一个固定点钻地。第 110 轮起，看 `teleport_pre` 的 `target_or_pos` 和 `teleport_loop` 的 `targetpos`。若有固定点，找一条远离它和沿途黏液的步行路线。定向追踪、无路可走时仍评估传送。投弹前计入出手时间和炸弹每秒 15 单位的飞行时间，结合普通攻击、钻地和光束冷却，避免向即将消失的位置投弹。

**躲暗影嘴。** 原版 `SGshadowthrall_mouth.lua` 里第一口在第 8 帧，连咬和最后一口在第 6 帧。伤害圆心在嘴前 0.75，半径 1 加角色碰撞半径。两口之间它会减速并转向，别趁它减速时站住投弹。第 105 轮起，近处有嘴时先算当前一口的落点，再看向哪个方向跑能给下一口留出距离。在 16 个方向中选一条可走且避开己方炸点的路线，最多走 0.55 秒再判断。遇到光束等主招立即让位。最后一口的命中帧过去后，专门的连咬预测停止。

第 111 轮起，憎恶在 `attack_loop` 召唤嘴，距光束冷却结束不足 4 秒，且奶奶距本体大于 9、不超过 17.7 时，提前寻找本体另一侧的安全落点。两把杖可用次数合计超过 5 才考虑 `DUEL_MOUTH_BLINK`，成功后留 1.1 秒间隔。原版施法有起手时间，已陷入连咬时可能被打断。这局提前躲嘴成功施法 3 次，最后仍被嘴和地刺围住，死于出土。

**用懒人魔杖避光束。** 第 70 轮起用它替代步行手杖，手持时保留相同的移速加成。等光束锁定位置，在同一房间内选 12–34 单位外的落点，避开玩家、地刺、仆从与障碍。保留至少 35 精神，扣除原版每次施法消耗后不足则改跑。用动作选择器请求 `BLINK`，施法成功后再核对实际位置与落点相距至多 1。施法中断或落点被挡时重新观察。第 70 轮有 11 次到位，一次被游戏拒绝。第 71 轮起，掷弹后即使被钻地预警打断，也会在弹体消失前检查闪避线段与预计落点的间距。检查路线到炸点的最短距离，给半径 3 的爆炸预留 1.25 的余量。撞到障碍的实际落点可能不同。

**带好备用装备。** 第 72 轮起用 `--worn` 填写入场时穿好的装备。每个栏位限一件，装备后才往原版背包里放备用物资。第 73 轮起允许在地下追踪 0.6 秒后用懒人魔杖离开，预留最后 5 次给光束。第 74 轮起近身且还有炸弹时，先离开地刺，寻找距 Boss 约 10.5 的可走点，来不及时中断拉开动作重新避险。第 75 轮改带两把懒人魔杖，背包中少一顶虚空风帽。第 102 轮起预留量按两把可用魔杖合计，锁定、受限的备用杖不算。被击退到距中心任一轴超过 16 的边缘时，用原版允许的落点回到场内。

**复现首胜物资。** 下面第一条保留第 60 秒的持书人插单。加 `--insert -1` 可单独测无插单场景。第二条把鸡尾酒从 12 份增到 20 份，其余物资相同。

```sh
python3 playtest/champion_world.py --boss abomination --shadow-arena --recorded-kit \
  --scene summer --limit 1400 --timescale 10 --trace --results /tmp/abomination.jsonl
python3 playtest/champion_world.py --boss abomination --shadow-arena --scene spring \
  --limit 1400 --timescale 10 --trace --books --food dragonpie=38 vegstinger=20 wormlight=6 \
  --bombs 120 --worn lunarplanthat armor_voidcloth orangestaff \
  --kit sword_lunarplant armor_voidcloth armor_voidcloth voidclothhat voidclothhat orangestaff \
  --results /tmp/abomination.jsonl
```

**早期对照配置。** 使用隔离服生成双分片，调用原版虚拟房间并通过女王退场状态生成憎恶。该入口跳过女王战，未支付自然路线祭品。无客户端时让飞行物和发光特效保持唤醒。照明、玩家伤害和命中均由游戏计算。普通洞穴替身场不产生完整房间结算。独立练习女王使用 `--boss charlie_boss --shadow-arena`。

```sh
python3 playtest/champion_world.py --boss abomination --shadow-arena --scene autumn \
  --limit 1350 --timescale 10 --trace --books --food dragonpie=38 jellybean=12 wormlight=6 \
  --bombs 120 --kit sword_lunarplant armor_voidcloth armor_voidcloth cane lunarplanthat voidclothhat \
  --results /tmp/abomination.jsonl
# 第 71 轮以第二顶虚空风帽换掉一组炸弹，用懒人魔杖代替手杖
python3 playtest/champion_world.py --boss abomination --shadow-arena --scene autumn \
  --limit 1400 --timescale 10 --trace --books --food dragonpie=38 jellybean=12 wormlight=6 \
  --bombs 100 --kit sword_lunarplant armor_voidcloth armor_voidcloth orangestaff lunarplanthat voidclothhat voidclothhat \
  --results /tmp/abomination.jsonl
# 第 74 轮携行，进场时身上穿一套，备用装备和食物放在背包中
python3 playtest/champion_world.py --boss abomination --shadow-arena --scene autumn \
  --limit 1400 --timescale 10 --trace --books --food dragonpie=38 jellybean=12 wormlight=6 vegstinger=12 \
  --bombs 100 --worn lunarplanthat armor_voidcloth orangestaff \
  --kit sword_lunarplant armor_voidcloth armor_voidcloth voidclothhat voidclothhat voidclothhat \
  --results /tmp/abomination.jsonl
python3 playtest/boss_report.py /tmp/abomination.jsonl
```

These are development loadouts. The isolated room skips the Queen. Count the twelve stomps by Wickerbottom and verify the arena and mission events before crediting a clear. Test the approach and return separately from the climate-controlled fight.

### 数据复查 / Reading the results

`boss_report.py` 按版本、源码指纹、Boss、场景、开场参数与实际物资分组，把失败与撤退保留在各组内。只有每局均胜、种子齐全且不重复、源码首尾相同且有版本号时，才列全胜样本的单侧 95% 下限 `perfect_run_lower95`。脚本不认定开发集是验收集。老回执没有指纹，`tracked=false`。汇总中的 `observed` 给出各项实际观测数、最小值与最大值，含失败场次。缺失值不补零。脚本另核对开场时段、季节、竞技场、要求的降水和增援，以及多人目标数量。温度记录为角色体温。开局季节和时段只说明起点，长战会经历自然变化。

查实验场连战可运行 `python3 playtest/boss_report.py --seasons docs/reports/boss-20261217/wag.jsonl`。只在 `--wag-chain` 模式中汇总 `wag_chain`。分别列出无转场证据、已确认转场但未通关和完整通关。单验机体的胜利不能进入连战胜场。

查女王连战可运行 `python3 playtest/boss_report.py --seasons docs/reports/boss-20261217/shadow_chain.jsonl`。分组字段 `shadow_chain` 单列未确认转场、原版憎恶已经出现但未通关、完整通关三种结果。只有 `full_clear` 计入连战胜场。`carry_head` 包括备用头盔耐久，不能推断当时戴的是哪一件。对照 `BOSS_HELM`、`BOSS_ARMOR` 和 `DUEL patch` 记录确认换装及维修。

`damage.sources` 按造成掉血的实体或环境原因汇总原版 `healthdelta` 记录。同一实体的多个动作先相加，每场只计一次 `trials`。`hp` 是各动作分别取整后的累计值，可能与总掉血略有差异。`damage.measured` 包括明确记录零伤害的场次，缺失或格式有误的场次另行排除。比较时同时看战斗时长和到达阶段。第 104 轮暗影嘴共造成约 96 点伤害，15 次受击需要从 `HIT` 逐条数，不能把动作种类数当成命中次数。

查四季的可比结果可运行 `python3 playtest/boss_report.py --seasons docs/reports/boss-20261217/abomination.jsonl`。只取明确指定春夏秋冬的场次，保留版本、物资、插单、时间倍率和房间差异。每季单列胜败、消耗、低血恢复、光束时资源和插单交接。缺季单列，不折算总胜率。`promoted_after_win` 表示原来的订单回到队首，不代表砍树已经完成。

最近的整战配装与所有失败例见[分场战报](reports/boss_trials.md)。英雄默认携行已按第 34 轮调整。其它入口按对手附加装备，例如巨鹿变体的火杖、龙蝇的排箫、毒菌蟾蜍的斧和海战的桨与补丁。携带不代表已能在原版窗口用好每件道具。仇灵在 1 血倒地后，奶奶会对该个体的核心执行 `POUNCECAPTURE`。直战要求亲手捡回新机，专场还要交付同一台机器并确认拉杆可用。

### 依据 / Sources

优先读本机主线引导手册 `3825818675/data/{side,celestial,shadow}.json`（[工坊条目](https://steamcommunity.com/sharedfiles/filedetails/?id=3825818675)），再对照本机游戏同版本 `data/databundles/scripts.zip` 解包后的 `tuning.lua`、`screens/redux/scrapbookdata.lua`、各自 prefab 与 SG、`prefabs/fossil_mound.lua`、`prefabs/wagboss_util.lua` 和 `components/lunarsupernovaburning.lua`。动作以当前服为准。

社区交叉核对见 [天体英雄](https://dontstarve.wiki.gg/wiki/Celestial_Champion)、[天体后裔](https://dontstarve.wiki.gg/wiki/Scion)、[织影者](https://dontstarve.wiki.gg/wiki/Fuelweaver)、[藏影女王](https://dontstarve.wiki.gg/wiki/Shrouded_Queen)、[暗影憎恶](https://dontstarve.wiki.gg/wiki/Umbral_Abomination)、[戍卫塔](https://dontstarve.wiki.gg/wiki/Ancient_Guard_Tower)、[猎犬蝙蝠](https://dontstarve.wiki.gg/wiki/Blighted_Hound_Batilisk)、[岩石大师](https://dontstarve.wiki.gg/wiki/Rock_Master)、[毒菌蟾蜍](https://dontstarve.wiki.gg/wiki/Toadstool)、[海冰](https://dontstarve.wiki.gg/wiki/Ice_Sheet)、[邪天翁](https://dontstarve.wiki.gg/wiki/Albatross)。这些是打法参考，胜负以本地原始日志为准。
