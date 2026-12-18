# 维克巴顿单人 Boss 战斗手册 / Solo Wickerbottom combat manual

2026-12-17 · 本机 DST build 765779 / 768513 · 0.4.1 E03/E04 开发记录。**本页是作战方案。** 旧规则数据见[战报](reports/boss_trials.md)和[按季节、时段、障碍和增援拆分的覆盖表](reports/boss-20261217/coverage.md)。图鉴的 41 项按 `screens/redux/scrapbookdata.lua` 中 `type="giant"` 逐项核对。双子与三棋各合为一战，四座戍卫塔同时出场。另测稀疏树精、普通座狼、普通猎犬蝙蝠与岩石大师，共 42 个场景入口。限联机版常驻生存世界，含洞穴、远洋、裂隙和跨界事件。熔炉活动、单机 DLC、其他模组另算。

The index covers all 41 giant records in this local survival build, plus four related variants. The tables describe intended solo play. A spawned encounter tests combat only. A route also needs its natural trigger, loot and progression receipts.

## 当前规则 / Combat limits

远程武器只给两处。藏影女王防近战时允许阴郁回旋镖和嚎弹炮，暗影憎恶本体 `shrouden` 只允许嚎弹炮。其余目标用近战武器，吹箭、普通回旋镖、伤害与控场法杖均不带，也不使用火药、火腺或亮茄炸弹。橙色法杖用于瞬移，排箫用于催眠。长战缺武器耐久时缩短练习或退出。旧战果与[现行规则下的实战](reports/boss-live-20261217/coverage.md)分开统计。

Use the Gloomerang or the Howlitzer against the Queen’s vine counter. Switch to melee during reflection and hold fire through transitions. The only other permitted Howlitzer target is the Abomination itself. Teleportation and pan flutes remain available. Both Toadstools are practice encounters. [Earlier research](BOSS_COMBAT_history.md) preserves the old observations and equipment for log interpretation.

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
| 树精守卫 `leif`、稀疏树精 `leif_sparse` | 砍常青树触发，按体型重测距离，A | 退过挥臂判定后贴回，原版挥击在第 25 帧。[四季和混合场](reports/boss-live-20261217/index.md)都测过。多只一起醒先拉散；只为逃生可种松果安抚。 |
| 蜘蛛女王 `spiderqueen` | 成熟三级巢游走，A，离开蛛网 | 躲第 28 帧咬击，产蛛期间补刀，清贴身小蜘蛛。刚亲自命中过且原目标暂时丢失仇恨时，留在附近等待重选目标。落巢变形不计击杀。 |
| 果蝇王 `lordfruitfly` | [农田刷王](#果蝇王农田专项--farm-spawn)，默认首次计时 35 天，作物腐烂可加快。触发点半径 4 内至少 15 株符合条件的成熟作物，A | 引离田地，短前摇第 8 帧攻击，贴身压制或提前退步。清普通果蝇。世界里没有友好果蝇时，收取掉落的友好果蝇果。 |
| 座狼 `warg` | 可疑土堆追踪或野外已有个体，B | 绕开犬群，先清拦路猎犬，嚎叫时回切本体；普通遭遇仍以撤离为默认。月线要在陆上留未燃烧尸体。 |
| 独眼巨鹿 `deerclops` | 冬季预警后离家，A 加保温、精神恢复。长夜备矿工帽和 4 份干火荨麻叶 | 引背朝建筑，挥击开始拉出冰区，结束再进。受冻减速就停止换血，保温后重试。节日版按激光冷却提早撤出射线末端。 |
| 麋鹿鹅 `moose` | 春季池塘草窝，A，加防雨。夜间换矿工帽，留双手拿武器。非春季会直接飞走 | 躲啄击，鸣叫前收手中物，确认重新装备。雏鹅旋风横切，晕眩时逐个解决。 |
| 蚁狮 `antlion` | 夏季绿洲沙漠，沙漠护目镜、身甲、冷饮、自用冷石和另一块极冷或极热暖石，[交石开战](#蚁狮暖石专项--antlion-tribute)，A | 沙刺锁定后横移，出刺再贴身打。夜间靠发光浆果照明，腾出头部戴护目镜。普通贡品只安抚。 |
| 熊獾 `bearger` | 常规第二个秋季起，远离食物箱，A。冬春遇到冬眠熊獾加 10 份蘑菇蛋糕，低温备干火荨麻叶 4 片 | 绕背骗爪击，砸地前离开整圈。冬眠时先吃蘑菇蛋糕，确认免疫。哈欠第 50 帧前退出下一击的范围，避免停步后被打掉武器。 |
| 龙蝇 `dragonfly` | [原生岩浆池](#龙蝇--dragonfly)，新鲜火腿棒、手杖、排箫、铥矿甲和皇冠、矿灯帽、回血和降温食物，留两格 | 巢内无墙绕行，躲挥击，把幼虫引离回程路线，暴怒后吹眠，拾鳞片与龙鳞火炉蓝图。 |
| 蜂王 `beequeen` | [原生巨大蜂巢](#蜂王--bee-queen)，锤、铥矿皇冠、坎普斯背包、手杖、排箫、火腿棒和发光浆果 | 避蜂蜜，绕开兵蜂，吹眠后近身短打。清完残余兵蜂再捡王冠、捆绑包装蓝图和全部蜂王浆。 |
| 克劳斯 `klaus` | 冬季赃物袋、无眼鹿角，B | 只锁本体，避红蓝圈和双挥，不打宝石鹿。首条命后等挣链，第二条横躲扑咬。确认第二次死亡与钥匙。 |
| 恐怖之眼 `eyeofterror` | 附魔书标记普通盒中泰拉、矿工帽、木甲、火腿棒、手杖，[详见实测](#恐怖之眼--eye-of-terror) | 垂直让过连续冲撞，落地咬击后回打；雏眼先清。天亮飞走记录续战。 |
| 双子魔眼 `twins` | 附魔书标记盒中泰拉，普通盒另备噩梦燃料 1 份，B | [优先集火召唤快的一号](#双子魔眼--twins-of-terror)，横切躲两条冲锋路线，排箫控雏眼。两只都死后核对恐怖盾牌和草图。 |
| 拾荒疯猪 `daywalker2` | [洞穴认输后等跨分片刷新](#拾荒疯猪--scrappy-werepig)。近战武器、手杖、头身护甲、治疗、照明 | 分三次翻找原生大垃圾堆。横扫退，冲撞和炮击横移。核实本人触发认输，收回单片眼镜、零件和自动修理机或蓝图。 |

### 海洋与洞穴 / Ocean and caves

| 目标 | 开战前 | 奶奶如何打，何时停 |
|---|---|---|
| 邪天翁 `malbatross` | [深海斑鱼群、海钓和船具](#邪天翁--malbatross) | 把船速压低，横移避俯冲，回到甲板边缘趁停顿打。拍浪先稳船，离场改追踪。 |
| [帝王蟹](#帝王蟹--crab-king) `crabking` | 海上定位，B 加船具、近战武器、绞盘。月线必须先修屋并提升寄居蟹奶奶好感至 10，取珍珠加八宝石填满九槽 | 试八绿配色，从船边接近，守船、破墙、打断修复、打捞贡品和拾取开裂珍珠。上冰近战和融冰前回船待测。 |
| 大霜鲨 `sharkboi` | [冰钓三条鱼、配装与换靴](#大霜鲨--frostjaw) | 横移避冰刺和连招，始终留回船路径。进入认输状态立即停手，用之前留下的重活鱼交易。 |
| 远古守护者 `minotaur` | 遗迹迷宫，B，加灯与路标 | 让冲锋撞柱，眩晕输出，后段躲跳砸与暗影地面攻击。开大号华丽箱找远古钥匙。 |
| 梦魇疯猪 `daywalker` | [原生洞穴柱阵](#梦魇疯猪--nightmare-werepig)，强力开采工具、生绿蘑菇和烤仙人掌、头部防护、照明、身甲、手杖、武器和补给 | 三柱共振，清三只寄生虫，等满血转敌对。引重砸破至少两柱，打到原版认输后收石、纯粹恐惧和两张护甲图。 |
| 毒菌蟾蜍 `toadstool` | [紫色菇帽](#毒菌蟾蜍与悲惨变体--toadstool-and-misery-toadstool)，月光玻璃斧、亮茄剑、照明和退路 | 练习砍强化树、躲震地和孢子、切剑回击。只记技能，不追击杀 |
| 悲惨的毒菌蟾蜍 `toadstool_dark` | 中毒金丝雀染黑菇帽，带备用斧，先规划避毒路线 | 同样只练三项。新落点覆盖原路线时先走，等安全再回场 |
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
| 晶体独眼巨鹿 `mutateddeerclops` | 确认普通巨鹿尸体能变异，带近战武器、保温品和矿工帽 | 看冰枪落点，绕出冻结区，躲过投掷后短打。迟缓中不贴身 |
| 装甲熊獾 `mutatedbearger` | P，带矿工帽，在树木和建筑之外留大回旋区 | 连拍未结束不回身，追踪停后绕到侧后。砸地退整圈，等收招再追。 |
| 附身座狼 `mutatedwarg` | 月亮裂隙活跃，世界允许变异，普通座狼在陆地死亡且未燃烧，等尸体成功附身。P，另备橙色法杖和治疗 | 喷吐前绕后，优先截杀反咬犬，亮茄剑在喷吐循环打出硬直。[路线和备选打法](#附身座狼单人打法--possessed-varg)。 |
| 天体仇灵 `alterguardian_phase1_lunarrift` | [实验场](#天体仇灵--celestial-revenant)，外围一级一台、二级五台，另留空机 | 照英雄一阶处理滚动与盾。核心外露立刻换机靠近捕获，拾取新生成的三级机，交给瓦格斯塔夫，等中央装好、拉杆解锁。 |
| 战争瓦器人 `wagboss_robot` | [实验场](#战争瓦器人--wagboss-robot)，七台捕获机、备用亮茄剑、头身甲、修补套件、瞬移和温控物资 | 踩踏离圈，跃击读条末尾瞬移，导弹前拉开到 21.5，光束引离机体。击倒后定位落地机械腿，别在腿后堆火。机体单测仅记录前半战。 |
| 天体后裔 `scion` | 上一战结束即衔接，P，先标两条可用机械腿的后方 | 远距冲刺等到将发射再横切，近距先拉开。把重砸引到空边。超新星一蓄力就绕到腿背面，须同时满足腿在身前、角色离腿不超过 4、视线被挡，持续爆发结束后再出。实战有屏障，跑出 24 仅是无竞技场特例。 |

### 暗影线 / Shadow route

普通心房配正确的八片化石骨架，夜晚复活。地点决定地表、地下、已激活中庭门旁三种结果。**附身暗影心房**在地下召出引导腐化用的友方织影者，不能替代普通心房去打中庭首战。

| 目标 | 开战前 | 奶奶如何打，何时停 |
|---|---|---|
| 远古织影者 `fuelweaver` | 迷宫守护者的远古钥匙、8 块化石碎片和暗影棋子的普通心房。洞穴夜晚，门旁 8.5 内拼装。亮茄套装、步行手杖、生绿蘑菇、精神料理、补热。另存 5 绝望石供战后使用 | 挥击第 32 帧前撤，骨牢前拉开。截击编织暗影，护盾期吃生绿蘑菇至疯狂，击破引导者再回理智。始终穿甲。确认末击、香炉、骨甲和骨头盔。门衰亡不算胜利。 |
| 远古戍卫塔 `towers` | [四塔与钥石试炼](#四座远古戍卫塔--four-ancient-guard-towers)。织影者战后交 5 绝望石开裂隙。海上巨型漩涡进圣殿、装绳，档案馆供电，导航仪接四个安全脉冲，充能四座基座。P | 四塔共享仇恨。外圈引开，避开旋转和连击，贴近落单的一座短打。四只卷缩的辉光象鼻虫入槽才开圣匣，取钥石 |
| 猎犬蝙蝠 `bat_boss` → 枯萎猎犬蝙蝠 `bat_boss_shadow` | [专属大洞和扑头应对](#猎犬蝙蝠与枯萎猎犬蝙蝠--hound-batilisk-and-blighted-hound-batilisk)，祭品路线先引腐化 | 侧移避扑，被咬住立刻摘下。枯萎版追踪所有分身，查最后一只的喉头和草图。 |
| 岩石大师 `rocky_boss` → 枯萎岩石大师 `rocky_boss_shadow` | [等成熟石虾离屏升级](#岩石大师与枯萎岩石大师--rock-master-and-blighted-rock-master)，备剑甲、照明和退路 | 普通用镐破壳，眩晕换剑。枯萎版带织影者转化，无需镐。两种都横避夹击和冲刺。 |
| 巨大洞穴蠕虫 `worm_boss` → 枯萎洞穴巨虫 `worm_boss_shadow` | [洞穴波次与转化](#巨大洞穴蠕虫与枯萎洞穴巨虫--great-depths-worm-and-blighted-great-depths-worm)，枯萎版带织影者、香炉、备用甲 | 近战打仍连着本体的土堆，避开吞噬。普通版收对应草图，枯萎版收内脏和枯萎草图。 |
| 藏影女王 `charlie_boss` | 修复大门，按需补钥匙，交圣殿钥石，及时捡附身心房。地下召友方织影者，用暗影香炉引至上述三王，依次腐化。三种祭品交门前法阵，备两战 P | [藤蔓反击时拉开投镖，反射时贴身用剑](#藏影女王的切换条件--shrouded-queen)，转形停射。收尾看暗影憎恶生成，不能离场。 |
| 暗影憎恶 `abomination` | [嚎弹炮](#暗影憎恶实战--umbral-abomination-in-the-cave-arena)可选，另备近战剑、位面防具、瞬移和回理智食物 | 拳击第 4 帧停跟踪，按锁定朝向离开宽 7 的矩形。暗影手用石林挡，翅膀时拉开，地下追踪中转向，光束横切。血空后走穿眼球、折返，共踩 12 次，等 `death_final`、胜利出口和返程。 |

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
- **分别记录动作与胜负。** 学会一招要看到实际动作和结果，例如成功避开一轮攻击、砍倒树后重新命中。撤退、死亡和脚本异常都不能计胜。若要评估稳定性，再固定配置，按环境分层，用独立种子复验。
- 最后在无预置物资的自然世界核召唤、战斗、原版结算和下一节点。预制场无法证明奶奶能从第一天独立推进。

### 分场景批测 / Encounter suite

[批测入口](../playtest/boss_suite.py)对 42 个入口逐个选配装和场地。批量实跑时默认略过两种蟾蜍，仍可在完整的预览矩阵中检查它们的准备和触发条件。

```sh
python3 playtest/boss_suite.py --dry-run --scene baseline winter spring summer autumn dusk night rocks adds mixed
python3 playtest/boss_suite.py --boss crabking --scene summer --timescale 1 --results /tmp/crab-summer-new.jsonl
python3 playtest/boss_report.py /tmp/crab-summer-new.jsonl
python3 playtest/melee_audit.py --archive /tmp/crab-summer-events /tmp/crab-summer-new.jsonl
```

批测逐场核对服务器的 `TRIAL`、`WEAPONS`、配装和禁用项。嚎弹炮另核对发射目标与命中对象，命中须有实际伤害。命令末行需要新的输出目录和仍可读取的原始日志。保留失败场次。旧日志缺少武器事件时标为未知。参见[实例](reports/boss-melee-20261217/field.md)。

The audit matches the server receipt, kit and weapon counts. Pipe hits must match a shot at the same Abomination. Keep the original logs until export to a new directory.

地表夹具可把季节与时段、障碍或增援叠加。例如下方命令测试冬夜熊獾。季节参数沿用冬季低温、夏季高温和春季降雨设置，适用于带 `--field-light` 的 `night`、`dusk`、`rocks`、`adds`。麋鹿鹅只用春季。额外测试按具体场景计一次，四季对照仍用单季入口。

```sh
python3 playtest/champion_world.py --boss bearger --field-light --bear-cakes --field-season winter --scene night --limit 480 --insert -1 --trace --timescale 10 --results /tmp/bearger-winter-night.jsonl
```

十种场景共 420 项，396 项生成实跑参数。17 项不兼容黄昏起步，4 项不支持混合场，3 项是原版麋鹿鹅离场的非春季场景，计划中列为 `skip`。生成参数不等于通过。

The suite prints each supported configuration or its skip reason. A results path starts fresh offline trials and must be new. Runs stop on the first failed check. A route tests the listed part of an encounter, with the listed supplies. It cannot establish autonomous preparation or day-one progression.

### 地表夜战和突发增援 / Surface responses

以下规则对应[六个地表入口的战报](reports/boss_trials.md#地表六场与突发增援--six-surface-encounters)。直接战斗只用来测临场反应。自然路线仍需等到对应季节、找到出生点，或完成表中的召唤条件。

[最新三场打法的逐局记录](reports/boss-live-20261217/field.md)按原版事件核对每一只新生蜘蛛、哈欠免疫及鸣叫前的手持物。可用 `python3 playtest/field_mechanics.py` 从本地战报重新生成。

- **蜘蛛女王。** `SGspiderqueen.lua` 的 `birth` 是出场。产蛛依次经过 `poop_pre`、一个或多个 `poop_loop`、`poop_pst`。循环第 10 帧尝试生成跟随者。奶奶利用这三段补刀。普通蜘蛛、战士蜘蛛或护士蜘蛛接近后，先检查女王下一击，再对付进入近战距离的威胁。小蜘蛛和女王的伤害、死亡分别记录。离巢挑空地是自然遭遇的准备步骤，预置场没覆盖主动引离蛛网。
- **熊獾。** `prefabs/bearger.lua` 在冬春设冬眠标记。`SGbearger` 的哈欠第 22 帧开始 14 秒冷却，第 50 帧才作用于 25 单位内的玩家。看见计时器刚启动也要躲。蘑菇蛋糕在锅里放红、绿、蓝、月亮蘑菇各一。吃下后查 `shroomsleepimmunity`，通常持续 30 秒，尚有免疫时不用重复吃。奶奶依然会做哈欠动作，提前撤至约 9 单位外，避开紧跟的爪击或砸地。免疫不存在且无可吃的蛋糕时不追。若熊獾失去仇恨、回去冬眠，先核对任务与战场，不能把睡着当作击杀。冬夜先确认吃蛋糕后的睡眠免疫，再找安全窗口吃干火荨麻叶保温。若免疫过期，取消旧的保温动作。低温战保留矿工帽和身甲，不能把吃蛋糕当成取暖。
- **麋鹿鹅与巨鹿。** `prefabs/moose.lua` 按春季状态置位离场。自然战找春季池塘附近的窝。黄昏转夜不能只靠出发点的地灯。背包用矿工帽换手提灯，亮度不足时戴帽，保留身甲和持械手。麋鹿鹅鸣叫时先收起手中物，第 14 帧核对空手，原版第 15 帧执行缴械，判定过后再拿剑。巨鹿把下一步的冰冻、重击范围和防寒一起检查。
- **冬夜和黄昏。** 身上备照明，给防具和武器各留耐久。按手册 `side_ref_firenettles_dried`，成熟火荨麻采叶后晾一天。直接吃干叶会损失 3 生命、5 理智，火毒期间提高温度修正。普通巨鹿战中，环境温度不高于 8、体温不高于 12 且还在降温或已经受冻时才考虑。生命至少 85%、理智至少 55 才吃，已有保温效果、物资被预留或巨鹿起手时不吃。核对原版食用事件、库存减少和火毒生效。四片是试验的携带量。详见[巨鹿实战](reports/boss-live-20261217/index.md#独眼巨鹿--deerclops)。
- **巨鹿与猎犬。** 巨鹿还在追奶奶时，等上一击结束，若冷却还超过一秒，先截住正冲来的无主普通猎犬。只在有通路且离近战范围不超过 5 个单位时提前迎击。巨鹿再次抬手就中断。猎犬咬后短暂清空目标时，还要确认它刚咬过奶奶且刚被奶奶击中，或处于原有的吠叫窗口。只要它转向巨鹿，就停止主动追击。
- **节日巨鹿。** 原版 `SGdeerclops.lua` 的 `laserbeam` 只标了 `busy`。第 18 帧锁方向，19 帧开始沿直线从 1.25 推到 8.75，末端重复到第 30 帧。`deerclops_laser.lua` 的半径是 0.7，命中还要加人物碰撞半径。奶奶查看攻击和激光两个冷却。若下次起手时激光可用，按当前速度提前退到能在 19 帧前抢出射线的距离。起手后换手杖继续退到 10.15 单位外，末次伤害过后再进。冻住、受阻或没有退路时仍可能挨打。

- **蜘蛛女王。** 产仔时留意最近威胁是否已换成跟随同一女王的小蜘蛛。女王仍在追奶奶时，按原战斗的咬击时机躲开，再打近处的随从。目标暂时为空时核对自己最近的命中和对方挥击，别把仇恨已经转到其他玩家的个体算进来。
- **猎犬。** 地表单挑时，只有一只无主普通猎犬在近处追奶奶，且 Boss 仍在追她，才用闪避后的机会反击。猎犬咬后可能清空目标并吠叫，只有在最近一次攻击后 3 秒内、上一个目标仍是奶奶且还在吠叫时才保留。外围 22 单位的敌群检查只容纳一只，搜索反击目标仍限 12 单位，真正出手还要进入近身范围。重验目标、敌友关系、武器和伤害帧。第二只无关攻击者仍可迫使撤退。麋鹿鹅、巨鹿、熊獾、蜘蛛女王、两种树精、果蝇王和蚁狮的增援专项另查 `guard_own`，猎犬死于 Boss 范围攻击也不能通过这项检查。

### 三只变异巨兽 / Lunar mutants

这三场都直接放入满血目标。自然路线还需月亮裂隙、合适的尸体、附身和到场，不能把直接战斗的四季结果当成全年自然刷新。见[逐场证据](reports/boss_trials.md#变异巨兽与伤害归属--lunar-mutants-and-damage-sources)。

- **装甲熊獾。** 避开扇形第一拍后继续沿侧面走，确认后续连拍和砸地结束才上前。旧冬季场两拍各损失 39 血，低到 40。现在低于 72% 血就找空档治疗。长夜带矿工帽，白天能照明时换回铥矿头盔。普通熊獾的防哈欠物资不沿用。

### 附身座狼单人打法 / Possessed Varg

**找到它。** 查看月亮裂隙和世界变异选项。裂隙已开且本世界尚未登记击败附身座狼时，普通脚印路线会优先出座狼。沿可疑土堆确认终点，辨认普通座狼 `warg`。选开阔陆地，避开海岸、火和会参战的生物。击杀后留在附近，等实际出现 `mutatedwarg` 才进入下一场。变异有原版资格和概率判定，尸体消失也要重新搜索。若目标是核化液，先确认战争瓦器人已被击败，战后再验地上掉落和入包。只打附身座狼无需先打战争瓦器人。

先看火焰朝向。喷吐锁定后绕侧后，必要时提前瞬移。亮茄剑在持续喷吐期间打出硬直，反咬的犬只进入近战距离才截击。低温时检查体温、现有余温和饮食代价。干火荨麻叶能暂时补热，会损失生命和理智，不可连续叠吃。

嚎叫后为了读书可能瞬移到 13.6 单位外。原版重新索敌半径只有 10。若座狼暂时丢失目标，确认奶奶血量高于 62%、路线通畅且没有其他目标才向圈内走。等瞬移动画结束再走，起步被打断可在原时限内重试，只计一次完成。2.5 秒内仍未恢复、座狼改追别的生物或路线受阻，就结束这次尝试。喷吐闪避不触发这段回走。

携带火龙果派 30 份和干火荨麻叶 4 份用于测试。血量低且犬群贴身时，选一个还在索敌圈内、与犬群拉开距离的落点，瞬移后再吃派。夜战已观察到这两个动作连续成功。春雨增援场既有独立击杀，也有猎犬反咬后撤退。[逐场回执](reports/boss-melee-20261217/field.md)

Blink clear of hounds before eating. Stay inside the Varg’s targeting radius when possible. Flank the breath and stagger with the Brightshade Sword. Intercept hounds only at close range. Monitor temperature and the cost of dried fire nettles before taking another dose.

### 当前配装 / Loadouts

`--recorded-kit` 读取[现行训练配装](../playtest/fixtures/boss_loadouts.json)。保留这个参数名方便现有脚本调用。已更换物资的条目没有胜场种子。旧胜场物资另存于[历史档案](reports/boss-20261217/legacy_kits.json)。

### 不同环境的决策 / Environmental decisions

| 观察 | 接战和续战要求 | 夹具能证实的部分 |
|---|---|---|
| 冬季、冰冻或过热 | 估算安全体温剩余时间，先把取暖或降温点布在战区外，转阶段再次检查。戴矿灯帽时靠身甲抵挡。热源和冷火堆不能放在巨鹿、熊獾的行进线上 | `winter` / `summer` 改变季节与起始体温。记录最低和最高体温，未验证长途补温 |
| 春雨、雷暴 | 保留防雷和烘干手段，潮湿导致武器掉落时先看地面和替补。落雷、湿滑、降温分别核验 | `spring` 要求实际降水。降水不能证明已遇到雷击 |
| 黄昏、黑夜、洞穴 | 提灯放地后核查整段退出路线，手持灯不计武器。矿灯帽耗尽时要有替代光源。离明亮区不得盲追 | `dusk` 允许过渡，普通 `night` 场开局有落地灯。拾荒疯猪、梦魇疯猪、蜂王、龙蝇、原生围墙花园、化石拼装、中庭和暗影房间不送落地灯。暗处采样另记，普通场不复现实洞穴永暗，织影者另测真实中庭 |
| 障碍、海岸、召唤物 | 移动前检查脚下、路径、终点和下一段退路。远离原战区时收回到开阔地，避免把追踪攻击引向基地。威胁消失后重新清点药品、护甲和目标血量 | `rocks` 固定两处障碍，`adds` 12 秒加一只额外敌人，`mixed` 叠加春雨、黄昏、障碍和增援。岩石与怪物分开验证 |

### 海上触发条件 / Ocean encounter triggers

以下按本机原版脚本 768513 核对。海战改为近战后，需要重新量船位、武器触及范围和回船路径。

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

寒冷时把施工、三阶段、过场和挖取残骸都算入保温时长。白天可用牛帽，雨天检查防水，夜间换帽前先确认照明。可选干火荨麻叶按体温和剩余生命使用。优先离开旋转和召唤范围。

### 帝王蟹 / Crab King

珍珠加八颗绿宝石，留船补丁、桨、锚、排箫、火腿棒和绞盘。拉近船位，只从甲板能触及的位置攻击。优先处理登船者和漏水，再打冰墙或修复单位。走不到目标时调整船位，保留返航的船体耐久。月线须打捞天体贡品并收回开裂珍珠。

### 邪天翁 / Malbatross

带海钓竿、鱼饵、浮标、桨和补丁。进入鱼群后记录生成个体，稳定船速。横移让过俯冲，趁停顿到甲板边缘打，停留区离船太远则重新接近。取回喙再返航。

### 大霜鲨 / Frostjaw

海冰上用海钓竿收鱼三次，保留够重的活鱼。躲冰刺、起跳和连续攻击，收招后回到内圈打。观察原生认输和交易状态，交鱼后检查新靴的所有权。下面两组配装仍待近战实测。

```sh
python3 playtest/champion_world.py --boss sharkboi --ice-hole --ice-trade \
  --recorded-kit --scene winter --limit 530 --timescale 10 --trace --insert 8
python3 playtest/champion_world.py --boss sharkboi --ice-hole --ice-trade \
  --scene mixed --limit 530 --timescale 1 --trace --insert 8 \
  --worn armorruins ruinshat hambat --kit oceanfishingrod orangestaff minerhat \
  --food dragonpie=12 vegstinger=5 --books
```

### 天体仇灵 / Celestial Revenant

**先查中央是否已有三级机。** 还没有三级机时，带一级一台、二级五台和一台空机到工作台。已有三级成品要走下节的顺序，提前装中央。原版是外围六个位置全部装好而中央仍空才尝试召出仇灵。一滚五飞是为下一战选的配比。参照《主线引导手册》天体线 C097–C101 和本机 768513 的 `wagpunk_arena_manager:CheckConstructCompleted`、`gestaltcage:Capture`、`SGwilson` 及 `SGalterguardian_phase1`。

1. 穿亮茄盔甲、亮茄头盔，拿火腿棒。另带一套亮茄甲盔、暗夜剑、步行手杖、矿工帽、饺子 20、干火荨麻叶 10 和冰香蕉冻唇蜜 10。加七台机器正好 15 格。成品机已在包里，空机留在手边。数量是测试携行量。
2. 观察到 C098 且到达工作台后，逐台交给瓦格斯塔夫，等他腾手。检查实际无人机，预留中央。如果猎犬追来，先防身再交机。冬夏按体温和现有效果决定是否吃东西。夜间到场要求已戴可用的亮茄头盔。
3. 等原版刷出满血仇灵。横移躲滚动，停滚后再接近。遇盾停刀，等砸地结束再追击。倒至 1 血时，锁定属于本体且可捕获的核心，换空机扑捕。错过窗口、核心复起就继续打。
4. 原版先触发 `captured`，再消耗空机，在奶奶脚下生成新机。跟踪该物品，亲手拾取并确认归属。回到同一实验场，交付后等中央插槽接通、拉杆伸出且可点。丢失、被抢、撤单或死亡均不能报胜。这里暂停补给，未验证自动备齐下场物资。

只捕获已暴露的核心。确认新生成的三级机进入背包，再向原实验场交付，等控制杆解锁。

### 战争瓦器人 / Wagboss Robot

交付一台一级、五台二级和一台三级捕获机。拉杆前确认身甲、修补套件、备用剑、温控和瞬移次数。绕开踩踏，跃击锁定后瞬移，导弹锁定前拉远，收招后用剑。不要追进无人机的交叉火力。机体倒下立即标出两处机械腿掩体，后裔超新星时确认角色与腿的距离、方位及遮挡。连战不能中间补发装备。

[第 72 次试验](reports/boss-melee-20261217/field.md)用坎普斯背包、亮茄头盔、亮茄剑共 4 把、亮茄盔甲 1 件、手杖、橙色法杖 5 根（最多 100 次瞬移）、火龙果派 40、蔬菜鸡尾酒 40、亮茄修补套件 20、发光浆果 8、温控食物 10。算上七台捕获机，除已穿戴的三件外占 23 格。交齐后占 16 格，穿上身甲后占 15 格。出发前按实际堆叠检查。引招路线安全、时间够时步行，保留瞬移应对紧急情况。此为高成本动作试验，后裔仍未通过。

This experimental setup uses five Lazy Explorers for movement only. After handing over the cages and equipping body armor, the remaining gear fits in 15 slots. The Scion is still undefeated under the current rules.

**连战走位。** 从远处起跳时，先按起跳帧、最高速度和落地减速算它能到达的最远位置，再加上踩踏和玩家的碰撞半径。有完整退路才用手杖拉开，危险距离仍用瞬移。不能靠走位躲开所有近身跃击。

**后裔双砸。** 按八个实际朝向估算新增裂隙，机械腿周围的地面优先保留。仅在当前朝向不会多损失太多地面时留在原地引招。朝向确定后找正后方约 3.75 单位的完好落点。两拳的中心分别在前方左右 45°、距后裔 3 单位处。落点须避开两拳的 5 单位范围，另加奶奶的碰撞半径与余量，并通过亮茄剑实际攻击距离检查。每剑前重新确认。打不开这个窗口就退远，不能追着砍。

安全落点始终优先。若连续 12 秒打不到后裔，又没有完好的背击落点，才检查短暂穿过裂隙的条件。血量至少 90%、理智至少 60、带可吃的派、当前杖够两次瞬移，且附近有能瞬移回去的完整地块。仅在本轮双砸内尝试，血量低于 70% 停手恢复。[实战记录和限制](reports/boss-melee-20261217/arena/index.md)

**超新星。** 选机械腿背面，确认原版遮挡判定。路上不能穿过后裔、机械腿或裂隙。直线不通时尝试从两侧绕行，预留至少约一秒给瞬移。已经爆发就不再尝试绕行，等爆发结束再回场。

For a long leap, calculate maximum travel before deciding whether to spend a blink. Aim slams away from intact cover and check both fist circles before every rear strike. During the nova charge, walk around a leg only with a clear path and time for a fallback blink.

### 四座远古戍卫塔 / Four Ancient Guard Towers

带四个装满的火花柜和耐用近战武器。每次使用后确认对应基座已充能。全场同时追击时，绕外圈错开攻击时机，避过近处旋转再接近血量低的一座。若所有退路被覆盖，先拉开。四座均毁后核对零件来源、推虫入槽、开匣与钥石归属。

### 猎犬蝙蝠与枯萎猎犬蝙蝠 / Hound Batilisk and Blighted Hound Batilisk

看大洞的眼睛确认首领在巢，等黄昏或夜间出洞。横移避扑头，附着后先摘除。枯萎形态要在变异后重绑目标并跟踪分身，最后检查喉头和草图。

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

原生虫潮出现后检查土堆和控制器是否还相连。近战打土堆，只有来自对应土堆的重定向伤害才能确认。头部钻出先横移。一旦断连就重新找土堆。枯萎版先引导腐化，等目标切换完成，最后核对内脏和草图。

### 毒菌蟾蜍与悲惨变体 / Toadstool and Misery Toadstool

**普通和悲惨版暂停击杀训练。** 两者只观察以下三个动作。可保留现有夹具供今后按需单练。

1. 砍树时选仍连着本体的强化树。本人最后一斧让工作量归零，才算砍倒。
2. 躲招优先于砍树和出刀。孢子带去外圈，落点不能封住回程。震地时离开范围，等余震结束。
3. 回场重新确认原本体和安全路线，切剑短打。砍倒树后本体受到奶奶的近战伤害才算恢复输出。没有安全窗口就不追。

Practice only. Track felling, safe movement and a confirmed melee hit after returning. A practice result never counts as a solo kill.

### 拾荒疯猪 / Scrappy Werepig

等洞穴认输通知传到地表，原生大垃圾堆就绪后分三次翻找。扫击向后退，冲撞和炮击向侧面走，近身收招后短打。认输即停，区分裂隙前的自动修理机和裂隙后的蓝图。

同版四季各一场，穿铥矿甲盔、持新鲜火腿棒，备头盔 2、身甲 1、矿工帽、手杖、火龙果派 20、烤仙人掌肉 12、发光浆果 4。另一次裂隙后秋季实战中，疯猪开炮 19 次，奶奶的武器记录仍只有火腿棒。混合场受外来伤害干扰。[实测](reports/boss-melee-20261217/field.md)

Scrappy surrendered in each season and in a separate post-rift fight. The fixture supplied the earlier cave event. Wickerbottom used only a Ham Bat to attack.

### 梦魇疯猪 / Nightmare Werepig

开采原生三柱，调整理智以清理寄生虫。等敌对状态后引重砸破柱，保留一条回撤线，扑击和双挥结束再近战。认输后核对石材、纯粹恐惧和护甲蓝图。

### 蜂王 / Bee Queen

锤击原生巨大蜂巢。兵蜂包围时往干净地面走，排箫确认入睡后再贴身打蜂王。绕过蜂蜜，兵蜂重新加速就拉开。核对蜂王冠、蓝图和蜂王浆。

### 龙蝇 / Dragonfly

在岩浆池附近找无障碍回路。躲爪击，出幼虫时绕池带走，避免退路被封。暴怒时拉开吹排箫，确认平静后切回近战。看鳞片和龙鳞火炉蓝图。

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

### 盒中泰拉指令 / Terrarium orders

按《主线引导手册》「击败恐怖之眼」「用猩红的盒中泰拉找双子魔眼」，先把盒子放在地表空地。黄昏或夜间，从附魔书的战斗菜单选择召唤目标，再点盒子所在的地皮。每块标记地皮只留一个盒子。普通讨伐和坚守阵地不会开盒。单次召唤在目标降临时结单。选择「跨夜讨伐恐怖之眼」或「跨夜讨伐双子」时，一条指令持续到击杀或中止。

| 指令 | 开战前检查 |
|---|---|
| 召唤恐怖之眼 | 只接受普通盒。至少 65% 生命，可用回复量至少 100。 |
| 召唤双子魔眼 | 至少 60% 生命，可用回复量至少 200。普通盒消耗 1 份未预留的噩梦燃料，确认变红再启动。猩红盒直接开。不会覆盖暂时飞走的普通眼。 |

两类指令都检查近战武器、护甲、照明头装、可撤退路线和其他指令。盒子正在使用、冷却或不可用时不消耗燃料。奶奶按原版 `GIVE` 和 `ACTIVATE` 执行，只认对应的原盒和原目标。召唤期间即使被猎犬打断，开战前仍会复查。单次召唤可以在次日黄昏或夜间重新标记。

**跨夜讨伐。** 仅在实际锁定奶奶的目标通过接战检查后开始。若天亮飞走，她等原目标离场，走回原盒旁边，黄昏再次启动，入夜等它回来。两夜之间会补血、保暖或降温。天亮交接时若有候补指令就交回队列。撤回、死亡、低血撤退或失去原目标均中止续战。跨夜绑定只在当前游戏会话有效，读档后若无法核对原目标，重新标记。确认击杀与掉落，未包含捡取。

Use Combat → Hunt the Eye across nights or Hunt Twins across nights. Wickerbottom returns to the same box at dawn and activates it at dusk. A normal box costs one Nightmare Fuel for the initial Twins conversion. A one-time summon still ends when the target arrives. All trials supply the Terrarium and gear.

### 双子魔眼 / Twins of Terror

夜里召双子，先集火召唤更快的那只。每次走位都同时检查两条冲锋轨迹，避完最后一段才近身。雏眼扎堆用排箫。天亮记下管理器与两只的身份，下一夜续战。两只都死并出现专属掉落才算胜。

**两条冲锋线交叉时。** 手杖换好后按实际跑速选路。普通冲锋起手追踪到第 11 帧，变形后到第 25 帧，连冲的下一段追踪到第 13 帧、第 17 帧出发。变形后过早横跑，双子会跟着转向。奶奶在 16 个方向上比较自己与两只眼前方碰撞区的最近距离，把跑到终点停下后仍会被撞的情况也算进去。海岸或石头挡路时尝试短步。一只眼转身准备再冲，就重新选路。近身追击同样要避开另一只眼。

**排箫被打断时。** 原版第 30 帧才吹响，雏眼在这一秒能走约 4 个单位。若它们仍在围攻，先尝试沿空地跑 12 个单位，走不通再试 8 个。撤开后 2.4 秒内，若半径 12 内仍有至少两只清醒的雏眼追击、最近的距离至少 6.75，才用这次空档补吹。躲冲锋和低血时安全吃派优先。距离和时间是机器人的试验参数。[逐场记录](reports/boss-live-20261217/field.md#双子冲锋--twin-charges)中内陆场撤开后补吹 14 次全部完成，整夜共用了 27 次。三支全新的排箫合计只能用 30 次，仍需省着用。

Check both paths even when closing in for a hit. Use open ground to get clear of the hatchlings before retrying a failed flute play. The inland trial used 27 of 30 plays in one night. A successful retry alone does not establish that the supplies will last.

天亮就停止攻击。即使一号已经起飞，二号也可能把连冲打完。奶奶撤离时继续判断两条路线，有危险就拿手杖侧移，最多 0.35 秒重新判断一次。[专项练习](reports/boss-twins-dawn-20261218/index.md)单独验证这一步。

双子飞走后，雏眼可能还在追。白天和黄昏回盒子时，只反击 3.5 单位内清醒且以奶奶为目标的雏眼，保持近战。双子回场、雏眼睡着或血量低于 35% 就停手。选开阔的内陆地面，海岸附近要确认绕行和撤退空间。测试中首夜延长，后续按自然昼夜运行。[逐夜复盘](reports/boss-live-20261217/index.md#盒中泰拉--terrarium)标出每次召回后有没有打中本体。

当前纯近战练习用火腿棒、亮茄头盔及备用头盔、铥矿甲和两件备甲、步行手杖、三支排箫、四份亮茄修补包、火龙果派 36 份、糖豆 6 份。跨夜冬天另备 6 份干火荨麻叶，夏天另备 6 份冰香蕉冻唇蜜。小眼只在远处聚集时留着排箫，贴身成群再吹。趁冲锋结束、近处没有雏眼时吃糖豆，回血效果还在就不再吃。生命低于 68% 时优先找吃派的空档。当前仍在练习，[实战记录](reports/boss-live-20261217/field.md#双子魔眼--twins-of-terror)中分别列出两只的余血。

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
python3 playtest/boss_suite.py --boss eyeofterror --scene autumn winter spring summer --timescale 10 --results /tmp/guide-eye.jsonl
python3 playtest/champion_world.py --boss eyeofterror --hunt-box --night-segs 4 --return-night --scene night --limit 950 --timescale 10 --trace --insert -1 --results /tmp/guide-return.jsonl
python3 playtest/champion_world.py --boss twins --hunt-box --shore --night-segs 12 --return-night --scene night --limit 1900 --timescale 10 --trace --insert -1 --results /tmp/guide-twins.jsonl
```

`--hunt-box` 只下一次跨夜讨伐指令。冬季另带 6 份干火荨麻叶，夏季另带 6 份冰香蕉冻唇蜜。`--guide-box` 保留夹具每晚代下召唤指令的对照，冬季配 4 份干火荨麻叶。[实战记录](reports/boss-live-20261217/field.md#恐怖之眼--eye-of-terror)列出季节、耗时、命中和总失血。[两夜专项](reports/boss-terrarium-recall-20261218/index.md)同版四季各过一次。夏季 6 份冷饮全用完，最高 69°C，不宜据此削减。只传 `--terrarium` 可复现旧版由夹具启动的对照。指定 `--return-night` 要求实际跨夜、同一只眼回来并再次受到奶奶伤害。初夜分段只设置第一夜，后续昼夜长度由原版调整。

The Guide route verifies native activation and tracks the same eye or twin manager on return. Finding the chest and collecting the drops remain unverified. Local sources include `prefabs/terrarium.lua`, `prefabs/eyeofterror.lua`, `prefabs/eyeofterror_mini_projectile.lua`, `stategraphs/SGeyeofterror.lua`, `tuning.lua`, `recipes.lua` and `preparedfoods.lua`.

### 蚁狮暖石专项 / Antlion tribute

1. 夏天在绿洲钓起皱的包裹，学沙漠护目镜蓝图，做完要换的交易。手册「挑战蚁狮」建议另备一块极冷或极热的暖石。奶奶只在附魔书标记讨伐的地皮上交石。防守、路过和一般安抚都不会主动开战。
2. 试验装带暗夜剑、火腿棒、手杖、铥矿甲与头盔各两件、矿工帽、睡前故事、饺子 30 份、冰香蕉冻唇蜜 4 份。交石场另戴沙漠护目镜，给两块已冷却的暖石。黄昏和夜间再给 4 颗发光浆果。这些是测试数量。交易前确认已穿身甲、有可用近战武器、交完还有一块冷石自用。物品被预留、换主或石温回落时重新选，普通温度不交。
3. 交冷石后蚁狮会冻结。若普通猎犬趁机攻击，先应对猎犬。它咬完暂时丢失目标时，短暂复查，等蚁狮解冻再接战。留在沙墙内，沙刺前摇锁定后沿圈内空处横移，冒刺后回身短打。温度距离过热不足 7°C 且还在升高时，利用收招空档喝冷饮。夜间先确认发光效果，再换回护目镜。若仍缺光，优先保命。
4. [交石事件与失败复盘](reports/boss-live-20261217/index.md#蚁狮--antlion)逐场核对交出去的石头、原版接受事件、剩余冷石、解冻锁敌和同一只满血蚁狮的死亡。普通场直接开战，反季结果只说明战斗动作。交石专项从原版夏季出生点附近起步，装备和冷石已备好。极热石只做了动作条件检查。

Mark the trader for a hunt. Keep a cold stone for personal cooling and offer a separate extreme-temperature stone. Dodge sideways after the spikes lock on, then step in for melee. Use a Glow Berry at night to keep the goggles on. The summer fixture supplies the kit and starting position.

```sh
python3 playtest/champion_world.py --boss antlion --antlion-tribute --scene night --limit 850 --trace --timescale 10 --results /tmp/antlion-night.jsonl
```

### 果蝇王农田专项 / Farm spawn

默认首次等待 35 天，之后每次击杀重新计时 20 天。计时结束后，选一块靠近玩家的田。让 15 株作物在同一触发点半径 4 内保持成熟，最后一株成熟时人站在 15 单位内。没有另一个果蝇王时，观察原版从天降落。留出撤路，把王引开，近战短打。已有友好果蝇时不会再掉一颗果实。

```sh
python3 playtest/champion_world.py --boss lordfruitfly --crop-spawn --field-light --recorded-kit \
  --scene mixed --limit 350 --trace --timescale 10 --results /tmp/fruit-farm.jsonl
```

夹具把初次倒计时调至 0.1 秒，布置耕地和 15 株胡萝卜，逐株推进到成熟。第 1–14 株不应出现首领，第 15 株记录原版农场管理器刷出的实体编号。再核对满血、每次受伤、死亡、该实体掉落的果实和重置计时。没有验证自然种植、捡果或连续等候 35 天。见[逐场记录](reports/boss-live-20261217/field.md)，引导手册“果蝇王”和本机原版 `farming_manager.lua`、`farm_plants.lua`、`fruitfly.lua`、`tuning.lua`。

The farm trial advances the timer and grows carrots. The native farming manager spawns the boss. The check ends with a verified fruit drop and a fresh respawn timer.

### 麋鹿鹅带巢专项 / Moose/Goose with Mosslings

春季池塘边先看巢，确认有无已孵化的雏鹅。用暗夜剑和新鲜火腿棒，备两套铥矿甲和头盔、手杖、矿工帽、睡前故事和饺子 30 份。夜里检查照明。提前在空地退路旁造一根避雷针，材料为 4 金块和 1 石砖。原版天气系统从落雷点附近 40 单位搜索避雷针，出圈仍会被劈。

1. 母鹅啄击前撤，回身打。看见避雷针时，在能及时走出啄击范围的前提下向针的方向稍微转弯，避免连续直退走出保护区。第 15 帧鸣叫缴械前收起手中物。只把该母鹅守护、尚未出招的雏鹅视作同巢，其他巢的攻击者仍算额外威胁。
2. 近处确认母鹅死亡后，检查其他巨兽和地陷预警，安全时结束原先的撤退。旋风循环第 0、35、70 帧都能伤人。横切躲开，尽量留在避雷针附近。
3. 确认雏鹅转过身边且仍在远离，距离 7–32 单位，才沿安全路线跟进最多 4 单位，保留至少 5 单位间隔。群战要同时查其他雏鹅的距离。邻近旋风挡路就先闪。
4. 只有雏鹅在追时，按血量和预估损失决定是否读睡前故事。催眠会打断追击，醒来后雏鹅可能吃掉地上的怪物肉或红蘑菇。清理场地时把这些食物收走。
5. 转晕时优先打近处停下的一只，开始下一轮旋转就撤。身上已有同等护甲时保留原件。暗夜剑打完，群战和单挑都用新鲜火腿棒接上。实际清巢进度见[带巢专项](reports/boss-live-20261217/field.md)。

```sh
python3 playtest/champion_world.py --boss moose --moose-nest --field-light --recorded-kit \
  --scene baseline --limit 480 --trace --timescale 10 --results /tmp/moose-nest.jsonl
```

参考《主线引导手册》“麋鹿鹅”“麋鹿鹅幼崽”“避雷针”和本机原版 `moosespawner.lua`、`mooseegg.lua`、`SGmooseegg.lua`、`SGmossling.lua`、`guardian.lua`、`weather.lua`。

The optional spring fixture hatches one linked egg, stages five prior calls and keeps the brood active outside the observer’s simulation radius. It places a fixed lightning rod before combat. Sidestep the spin and focus on nearby dizzy Mosslings. Mother-only and full-nest outcomes are tracked separately.

### 普通座狼 / Warg hunt

**何时接战。** 沿可疑土堆追踪，先认出大个体并把战场移到开阔陆地。普通座狼没有 `epic` 标签。附魔书指定讨伐地皮后，核对选中的座狼个体。站岗或协助时也要有实时目标，目标撤销后恢复普通避险。原版 `SGwarg.lua` 的咬击在第 11 帧，嚎叫在第 10 帧召唤猎犬。避开咬击后用火腿棒还击，附近有猎犬冲到身边时先击退猎犬。复查随从的实际首领，不能把另一只座狼或玩家的跟随者当成召唤物。额外野狗必须确实在攻击奶奶。

**实测携行。** 新鲜火腿棒、橄榄球头盔、木甲，包里带步行手杖、备用木甲和头盔、矿工帽、饺子 12 份。天黑换矿工帽，手里留武器。冬季体温曾降到 4，夏季升到 60。赶路和长战另备保温或降温。春雨局中过雷，出发前检查防雷。长矛对照局同样打中本体 31 次，仅造成 1054 伤害，吃了 10 份饺子仍然阵亡。

[当前十场](reports/boss-live-20261217/field.md)各打中本体 31 次，耗时 43–66 秒，吃了 0–3 份饺子。猎犬贴脸就切目标，空档立即回头打座狼。只计满血座狼原版死亡前的随从击杀。增援和混合场还需亲杀额外的野狗。战后清理余犬另验。

```sh
python3 playtest/boss_suite.py --boss warg --timescale 10 \
  --scene autumn night winter spring summer dusk rocks baseline adds mixed \
  --results /tmp/warg-hunt.jsonl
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

先交钥匙、拼对骨架，检查黑暗防护、精神食物和退路，再放普通心房。留在门附近，避挥击和骨牢，近战拦截将被吞噬的编织暗影。护盾期吃生绿蘑菇降理智，攻击可见且可打的引导者，再恢复理智。门衰亡不计胜。

### 织影者与回血 / Fuelweaver healing

逐次记录编织暗影的出生、死亡、吞噬及本体回血。若本体净回血且武器或护甲无法支撑，优先撤离。

### 藏影女王的切换条件 / Shrouded Queen

[实测记录](reports/boss-queen-modes-20261217/index.md)单列两种远程武器，不计入旧版纯近战统计。单独核对嚎弹炮备用和保留犬牙时运行以下短测。它只移除回旋镖，不修改女王血量或形态。

```sh
python3 playtest/champion_world.py --boss charlie_boss --shadow-chain --recorded-kit --queen-pipe-probe --scene winter --limit 160 --insert 60 --trace --timescale 10
```

开战前检查近战和远程武器。阴郁回旋镖在游戏里叫「阴郁回旋镖」`voidcloth_boomerang`。地下开启暗影裂隙后，在暗影术基座旁用纯粹恐惧 4 份、暗影碎布 2 块制作。每把原始耐久 85 次。配方见引导手册 `side_late_w_voidcloth_boomerang` 和原版 `recipes.lua`。嚎弹炮的配方见下一节。

交齐三件祭品后先用亮茄剑。原版 `charlie_boss.lua` 在 95% 血启用藤蔓反击，85% 起能反复换形。判定看当前能力和反射是否生效，血量只做提示。

| 出手前看到的状态 | 奶奶的动作 |
|---|---|
| 近身触发藤蔓反击 `canvinecounter` | 侧绕躲三路，拉开再投阴郁回旋镖。优先站在距女王约 9 个游戏距离单位处，出手时须大于 5.5。场上飞镖达到原版上限就等它回手，耐久不足四分之一时找安全空档用虚空修补包修复。 |
| 镖已坏或没有可用镖，仍是藤蔓形态 | 嚎弹炮备用。连战装 20 颗犬牙，最后 10 颗留给憎恶。另有物资预留时禁射。两种都用不了就先躲和找修理机会。 |
| 反射远程 `canreflectprojectiles` 或 `isreflectingprojectiles` | 换亮茄剑绕背短打。反射期间不发射任何投射物。 |
| 即将嘲讽、正在嘲讽，或藤蔓已开但反射尚未解除 | 取消旧攻击，保持走位，再次读取形态。召唤物始终不消耗远程武器。 |

女王倒地后等原版生成憎恶再切换目标。连战试验带阴郁回旋镖和嚎弹炮各 1 把、亮茄剑 2 把、虚空长袍 2 件（含身穿）、虚空修补包 20 个，橙色法杖含手持共 3 根。另带彩虹糖豆 9 个、火龙果派 38 个、回理智料理 `leafymeatsouffle` 20 份和发光浆果 6 个。[旧版纯近战夏夜连战](reports/boss-melee-20261217/arena/index.md)击杀了女王，转场时糖豆和派均已吃完，尚未完成第二战。

- 预留三锅彩虹糖豆。每锅蜂王浆 1 份和浆果 3 份，产出 3 颗。原版每 2 秒回 2 血，持续 120 秒。只在安全时补充，效果还在就不重复吃。突然掉血先找脱身路线，需要急救时吃火龙果派。
- 起手看朝向。女王第 33 帧在正前方召唤，第 37、40 帧在左右两侧各召唤一次。第一侧出现后，另一侧也就确定了。近身尽量绕到身后，远处横穿最外侧。三路共享命中记录，已经打中过奶奶的同一轮攻击不重复躲。
- 受击反击有 8 帧预告。反击第 19 帧开启范围，至第 39 帧关闭。按半径 6 加角色碰撞半径计算整段路，不能只看走到目标后离得够不够远。
- 单人时，女王到 20% 血会启用扑击怪。提前在 28% 血时找安全窗口，尽量修补耐久不足 68% 的虚空装备。附近有扑击怪就中断。近扑第 11 帧、远扑第 16 帧落地，前 6 帧仍会转向。比较自己和它在落地时的位置，再决定向哪侧绕。
- 藤蔓会转向。选路线时逐帧比较奶奶和藤蔓的位置，避开中途被定住的路线。如果步行都来不及，且能安全撑过施法前 8 帧，就检查落点并尝试瞬移。主动躲藤蔓时给后半场预留 40 次，边缘脱困单独处理。
- 反击结束后重新看形态，反射时回身短打，藤蔓形态保持距离。安全窗口内优先修耐久不足四成的虚空装备，生成阶段可以提前补到满。战后看 `queen_down`、`successor` 和最终死亡事件，分别记录两个阶段。

Predict the three spawn lanes at frames 33, 37 and 40. Cross behind the Queen when close. Use the Lazy Explorer against vines only when walking fails, there is time to cast and the landing is clear. The chain carries one pipe with 20 teeth. Keep at least 10 teeth for the Abomination.

### 暗影憎恶实战 / Umbral Abomination in the cave arena

按《主线引导手册》条目 `side_late_w_houndstooth_blowpipe` 和本机 `recipes.lua`，辉煌铁匠铺旁用装满的火花柜 1、亮茄外壳 3、纯粹辉煌 3、月岩 3 制作嚎弹炮。每发消耗一颗犬牙，空仓自动失去远程攻击。憎恶单战夹具预装 10 颗作小样，不承诺自然世界的生产或装填。

本体进入有效距离且有安全窗口，才用已装填的 `houndstooth_blowpipe`。锁定目标后再核对实际武器、弹仓与目标。空仓、贴身或犬牙被预留时换剑。单战夹具带两把亮茄剑、十个虚空修补包、含手持共四根懒人魔杖、九颗糖豆、38 份火龙果派、20 份 `leafymeatsouffle` 和 6 个发光浆果。长袍含身穿共两件。第四根魔杖占用一件备用长袍的位置，未增加背包容量。按原版配方，四根共需步行手杖 4、橙宝石 8、噩梦燃料 8，在完整远古伪科学站制作。此为[单战试验配置](reports/boss-live-20261217/index.md)，连战从女王转场时沿用现有库存。横躲拳击和光束，借石林挡手。血量清零后要折返踩眼 12 次，核对最终死亡和出口。

**拳击和冲刺手**　憎恶在攻击前 4 帧跟踪，锁定后沿拳头的侧面撤离。距出拳还有 10 至 14 帧时，比较离开攻击范围需要走的距离与可走距离。来不及且有多余次数时用橙色法杖穿到身后。锁定后先找离憎恶约 6 个单位的背后落点，避开黏液，方便回身补刀。近处被堵就重新找远处落点。场边无路可走时可以动用为光束保留的次数。手沿直线冲刺，即使撞到石柱仍可能再跑一步。先看多个来向，确认接下来的吃派时间不会被手打断，才开始治疗。

**光束**　预警初段若脚下有路且能跑出初始范围，先持杖跑开，进入追踪阶段再评估瞬移。被减速或来不及就直接尝试瞬移。瞬移前优先检查常用落点。石柱堵住所有常用落点时，在房内再检查 196 个候选位置。避开爆炸预警、正在升起的石柱、仆从和其他玩家。静止石柱也留出碰撞空间，施法时复查落点。宽光束会在第 84 帧重新加速，不能按第一段的减速推算整段距离。走位时估算接下来 19 帧内可能扫过的距离，计入第 75 帧开始的扩宽和再次加速，给瞬移起手留 8 帧。

钻地要分两种。定点出土就让开落点和来路。追人时在下潜前就绕开本体约 4 单位内的减速区，顺着已有方向继续跑。实测持杖移速也会从 7.5 降到 2.25。憎恶追到人会把内部计时直接推进到 2.7 秒，提前减速。奶奶看实际减速时机和距离，在出土前决定是否瞬移。确认已经减速时先找距本体 7.5 单位的落点，出土时躲过末段半径 3.9 的冲击再回身，避免已经安全却仍跑向另一端。普通追逐按剩余血量每 450 点预留一次瞬移，至少留 5 次。没有可走路线时优先脱困。这个预算仍可能在战斗结束前耗尽，尤其要防连续咬击接光束。

The standalone trial starts with ten teeth in the Howlitzer, reserved for `shrouden`. Each `PIPE_TARGET` is a launch. A `PIPE_HIT` requires positive damage from her own `houndstooth_proj` on that boss. A dry chamber sends her back to the sword. Avoid gel before the dive, leave fixed emergence points and keep moving during a pursuit. Saving casts for the beam remains experimental.

### 数据复查 / Reading the results

[按现行武器规则合并的覆盖表](reports/boss-live-20261217/coverage.md)由 `python3 playtest/melee_progress.py --current` 生成。旧版纯近战女王、投射物休眠故障与冬季限弹短测在各自的原始报告里保留。

`boss_report.py` 按版本、源码指纹、Boss、场景、开场参数与实际物资分组，把失败与撤退保留在各组内。只有每局均胜、种子齐全且不重复、源码首尾相同且有版本号时，才列全胜样本的单侧 95% 下限 `perfect_run_lower95`。脚本不认定开发集是验收集。老回执没有指纹，`tracked=false`。汇总中的 `observed` 给出各项实际观测数、最小值与最大值，含失败场次。缺失值不补零。脚本另核对开场时段、季节、竞技场、要求的降水和增援，以及多人目标数量。温度记录为角色体温。开局季节和时段只说明起点，长战会经历自然变化。

### 依据 / Sources

优先读本机主线引导手册 `3825818675/data/{side,celestial,shadow}.json`（[工坊条目](https://steamcommunity.com/sharedfiles/filedetails/?id=3825818675)），再对照本机游戏同版本 `data/databundles/scripts.zip` 解包后的 `tuning.lua`、`screens/redux/scrapbookdata.lua`、各自 prefab 与 SG、`prefabs/fossil_mound.lua`、`prefabs/wagboss_util.lua` 和 `components/lunarsupernovaburning.lua`。动作以当前服为准。

社区交叉核对见 [天体英雄](https://dontstarve.wiki.gg/wiki/Celestial_Champion)、[天体后裔](https://dontstarve.wiki.gg/wiki/Scion)、[织影者](https://dontstarve.wiki.gg/wiki/Fuelweaver)、[藏影女王](https://dontstarve.wiki.gg/wiki/Shrouded_Queen)、[暗影憎恶](https://dontstarve.wiki.gg/wiki/Umbral_Abomination)、[戍卫塔](https://dontstarve.wiki.gg/wiki/Ancient_Guard_Tower)、[猎犬蝙蝠](https://dontstarve.wiki.gg/wiki/Blighted_Hound_Batilisk)、[岩石大师](https://dontstarve.wiki.gg/wiki/Rock_Master)、[毒菌蟾蜍](https://dontstarve.wiki.gg/wiki/Toadstool)、[海冰](https://dontstarve.wiki.gg/wiki/Ice_Sheet)、[邪天翁](https://dontstarve.wiki.gg/wiki/Albatross)。这些是打法参考，胜负以本地原始日志为准。
