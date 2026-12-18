# 维克巴顿单人战斗复测 / Wickerbottom solo field tests

2026-12-17 · [战斗手册](../../BOSS_COMBAT.md) · [按场景统计](coverage.md) · [当前试验背包](../boss_packing.md)

## 普通与稀疏树精 / Treeguards

同一树精变体的五局使用相同源码和背包，不同种子。四季各打一场，再测一次春季黄昏开局的混合场，预置降雨、石块和猎犬。两场混合战实际都从黄昏打到夜里，奶奶各因猎犬掉了 2 血。八场单季试验没有记录到失血。

| 目标 | 秋季 | 冬季 | 春季 | 夏季 | 混合 |
|---|---:|---:|---:|---:|---:|
| [树精守卫](treeguard/receipts.jsonl) | 40 秒 | 37 秒 | 40 秒 | 41 秒 | 44 秒 |
| [稀疏树精](sparse/receipts.jsonl) | 43 秒 | 38 秒 | 40 秒 | 40 秒 | 40 秒 |

实战都用到火腿棒和暗夜剑。按挥臂前摇退开，出招后回身补刀。背包里还有手杖、矿工帽、铥矿头甲和身甲、睡前故事和饺子。十场回执都显示满血目标、奶奶亲自命中 45 次并完成最后一击，其他来源未命中目标。每场预置战斗目标。这批试验没验证自然砍树触发、所有体型和同时多只树精。

Both Treeguard variants passed each season and one mixed run. These are prepared combat trials, with one world per cell. [Treeguard log](treeguard/trials.txt) · [Sparse Treeguard log](sparse/trials.txt)

## 暗影憎恶 / Umbral Abomination

以下为单独进入地下竞技场的开发试验。每场只给本体预装 10 颗犬牙，打空切亮茄剑。表内的季节是开场条件，地下不下雨。版本和背包会改变，不能按季节推断胜率。女王到憎恶的[连续战斗](../boss-queen-modes-20261217/index.md)另计。

| 场次 | 场景 | 时长 | 最后目标血量 | 实战观察 |
|---|---|---:|---:|---|
| 105 | 秋季 | 563 秒 | 6,127 | 阵亡。锁定后重新选路和避手已触发。拳击损失 568 血，出土损失 547 血，冲刺手损失 37 血。 |
| 106 | 冬季 | 298 秒 | 10,076 | 阵亡。追踪出土改读内部减速计时，场边找不到步行路线，受击后被吞。 |
| 107 | 夏季 | 739 秒 | 2,481 | 阵亡。允许场边紧急瞬移，带第三根懒人魔杖和九颗糖豆。最后一次光束预警仍有 16 次瞬移，找不到落点。 |
| 108 | 春季 | 675 秒 | 1,925 | 阵亡。增加落点，按石柱状态筛选，未再记录落点搜索失败。60 次瞬移耗尽，32 次用于光束。 |
| 109 | 默认 | 875 秒 | 888 | 阵亡。光束出现时尝试先跑。耗尽三根魔杖、38 份派及 20 杯 `vegstinger`。 |
| 110 | 夜晚 | 1,043 秒 | 1,390 | 阵亡。用第四根魔杖替换备用长袍，回理智料理换成 20 份 `leafymeatsouffle`。最后一轮光束预警时瞬移和料理都已用尽。吃到连续光束后被拳击打死。 |
| 111 | 冬季 | 860 秒 | 1,560 | 阵亡。锁定拳击后优先瞬移到近处背后。记录到收拳时出剑，最后一轮光束没有瞬移可用。 |
| 112 | 秋季 | 885 秒 | 1,939 | 阵亡。按光束减速和再加速分段预判。记录 25 次光束预警、36 次躲光束瞬移。 |
| 113 | 春季 | 661 秒 | 2,851 | 阵亡。追踪钻地减速后试近处落点，出土后缩短撤退。19 次光束预警、34 次躲光束瞬移。 |

[105–108 回执](shrouden/receipts.jsonl) · [对应战斗事件](shrouden/trials.txt) · [109 回执](beam/receipts.jsonl) · [对应战斗事件](beam/trials.txt)

[110 回执](night/receipts.jsonl) · [战斗事件](night/trials.txt)

第 110 场种子 `1356761662`。嚎弹炮 10 发全中，另记录亮茄剑 226 次。没有进入踩眼阶段。四根魔杖需要四根步行手杖和八颗橙宝石，成本已经很高。不同种子和背包的结果不能用来判定多带一根是否划算。

The night trial ended before the eye phase. All ten shots landed. Four Lazy Explorers were depleted before the final beam. These are standalone tests with prepared supplies.

[111 回执](punch/receipts.jsonl) · [战斗事件](punch/trials.txt)

第 111 场种子 `1634251964`。背包和第 110 场相同。第 198.5 秒和 328.6 秒，憎恶处于收拳阶段，奶奶距它约 6 个单位，当前动作是出剑。动作记录只能说明尝试反击。全场嚎弹炮 10 发全中，瞬移用在躲光束 39 次、躲钻地 22 次、躲拳 16 次及其他脱困 3 次。第 857.07 秒光束预警时剩余瞬移为零。下一步优先研究宽光束前后两次加速之间能走出多远，减少同一轮反复瞬移。

The winter run recorded attacks during punch recovery. Beam dodges alone used 39 of 80 casts. Wickerbottom died before reaching the eye. The shorter blink has yet to show a consistent benefit.

[112 回执](pulse/receipts.jsonl) · [光束事件](pulse/trials.txt) · [113 回执](return/receipts.jsonl) · [钻地和反击](return/trials.txt)

第 112 和 113 场仍各用 4 根魔杖和 10 颗犬牙，嚎弹炮均 10 发全中。两次都耗尽了 80 次瞬移。新判断没有解决续航问题。下一步重点是让有路可跑的拳击和追踪钻地更多依靠走位，保留末段躲宽光束的次数。

Both runs depleted all 80 charges. Neither reached the eye phase. The current kit does not establish a reliable or affordable solo clear.

## 独眼巨鹿 / Deerclops

普通独眼巨鹿的原版满血为 4,000。孤立世界直接布置战斗，含冬季盛宴的激光攻击。其他季节是压力测试，自然遭遇仍按冬季预警准备。背包为火腿棒、暗夜剑、步行手杖、矿工帽、铥矿甲和头甲各两件、睡前故事、30 份饺子和 4 片干火荨麻叶。物资沿用默认配装，尚未验证最低需求。

[修复前的七场](deer/receipts.jsonl)中有六场通过。普通巨鹿战未建立特殊战斗绑定，食用动作却要求该绑定。冬季白天、夜晚、黄昏的[服务端记录](deer/trials.txt)分别出现 493、786 和 726 次食用失败。夜晚因寒冷掉 22 血，黄昏因寒冷掉 49 血，在巨鹿剩 736 血时撤离。修复后按当前决斗复核目标和温度，已绑定的特殊战斗保留原检查。

第一次[单独增援](guard/trials.txt)中，奶奶只击中猎犬一次，巨鹿在第 16.47 秒杀死猎犬。巨鹿受到的 59 次伤害和最后一击都来自奶奶，但这一场还要求奶奶击杀猎犬，所以单列为 `unconfirmed_guard`。随后增加冷却空档提前迎击的动作，保留巨鹿起手时的避险优先级。

### 保温修复后的十场 / Ten scenarios after the warming fix

同一版本 `bed5707`，每行一个不同种子。十场均核对原版满血、奶奶亲自命中巨鹿 59 次、无其他伤害来源并完成最后一击。八场通过全部条件。两场增援遇到巨鹿打死猎犬，不计通过。所有冬季场景都确认干火荨麻叶消耗和火毒生效，各付出 3 点生命，没有冻伤。

| 初始场景 | 游戏秒 | 结果与观察 |
|---|---:|---|
| 默认 | 110 | 冬季白天，通过 |
| 冬季 | 109 | 通过 |
| 春季 | 102 | 有降雨，通过 |
| 夏季 | 110 | 通过 |
| 秋季 | 94 | 通过 |
| 黄昏 | 117 | 冬季，从黄昏打到夜晚，通过 |
| 夜晚 | 80 | 冬季，通过 |
| 石块 | 107 | 冬季，通过 |
| 猎犬 | 107 | 冬季，巨鹿杀死猎犬 |
| 混合 | 113 | 春雨、石块、猎犬、黄昏转夜。奶奶被雷击扣 11 血，巨鹿杀死猎犬 |

[冬季和夜晚](warming/receipts.jsonl) · [保温事件](warming/trials.txt) · [黄昏、石块和猎犬](guard/receipts.jsonl) · [猎犬事件](guard/trials.txt) · [其余五场](seasons/receipts.jsonl) · [场景事件](seasons/trials.txt)

### 猎犬和混合场 / Hound interception

- [提前迎击](intercept/receipts.jsonl)后，冬季增援场第 16.70 秒奶奶击杀猎犬，119 秒击杀巨鹿。混合场在猎犬咬后失去目标时转为撤退。第 41.80 秒奶奶杀死猎犬，巨鹿还剩 3,456 血，未通过。[行动记录](intercept/trials.txt)
- [另一次混合场](trace/receipts.jsonl)第 18.37 秒击杀猎犬，85 秒击杀巨鹿。第 57.23 秒巨鹿有一次 10 点伤害未能识别来源，标为 `unverified_surface`。没有把它归因于雷击。[原始记录](trace/trials.txt)
- 追击判断会保留两秒内刚攻击过奶奶的猎犬。若猎犬刚丢失目标，而巨鹿仍在追奶奶，就沿用当前决斗。重新检查装备、路线、敌人数和血量。此时不扩大对猎犬的攻击范围，也不追击已转向其他目标的猎犬。

| 最新复测 | 种子 | 奶奶杀死猎犬 | 击杀巨鹿 | 奶奶损失 |
|---|---:|---:|---:|---|
| 春季混合 | 529880432 | 14.73 秒 | 98 秒 | 0 |
| 冬季增援 | 570999622 | 16.90 秒 | 115 秒 | 干叶 3 血、猎犬 2 血 |

[两场回执](bite/receipts.jsonl) · [伤害与死亡事件](bite/trials.txt)。两场巨鹿都是满血开战，奶奶造成全部 59 次伤害和最后一击。春季混合场预置石块和猎犬，实测降雨、黄昏转夜。新种子下两场通过，不能据此断言旧场次撤退的唯一原因，也不能证明长期稳定。

Across builds, Deerclops passed all ten scenarios at least once. The warming fix was tested in all ten on one build, with eight full passes and two hound kills by Deerclops. In the last two runs, Wickerbottom killed the hounds and dealt every hit to Deerclops. Natural spawning and resource gathering remain untested.

## 蜘蛛女王、熊獾与麋鹿鹅 / Spider Queen, Bearger and Moose/Goose

[分场实战与动作证据](field.md)按种子链接到原始事件。三个目标共 27 种适用场景，每种跑一个独立世界。奶奶从满血打到最后一击，目标没有其他伤害来源。增援和混合场也都由奶奶亲自杀死猎犬。另加三次冬季熊獾试验。全部为预置背包和目标的战斗，尚未验证自然触发和同一条件的长期成功率。

| 目标 | 常规场景 | 耗时范围 | 具体表现 |
|---|---:|---:|---|
| [蜘蛛女王](brood/receipts.jsonl) | 10/10 | 38–59 秒 | 每场对女王命中 37 次。产蛛时共命中 45 次。共记录普通蜘蛛 7 只、战士蜘蛛 6 只、护士蜘蛛 2 只，按实体编号核实 15 只都由奶奶击杀。 |
| [熊獾](bearger/receipts.jsonl) | 10/10 | 138–242 秒 | 冬、春和春雨混合场各吃 8 份蘑菇蛋糕，44 次哈欠波及奶奶时均有免疫。其他七场没有吃蛋糕。 |
| [麋鹿鹅](moose/receipts.jsonl) | 7/7 | 82–89 秒 | 春季实测 40 次鸣叫，40 次收起武器，第 14 帧均为空手，没记录到武器掉落。未布置雏鹅群。其余三季原版离场。 |

### 冬季熊獾 / Bearger in winter

默认夜战是秋季，额外用 `--field-season winter` 测试冬季低温。三场均从体温 10 起步，携带矿工帽，每场 16 次哈欠都确认有免疫。每场使用 8 份蘑菇蛋糕。

| 试验 | 带入干火荨麻叶 | 实吃 | 最低体温 | 冻伤 | 耗时 |
|---|---:|---:|---:|---:|---:|
| [改动前的冬夜](coldbear/receipts.jsonl) | 0 | 0 | -4 | 121 | 255 秒 |
| [改动后的冬夜](warmbear/receipts.jsonl) | 4 | 3 | 4 | 0 | 252 秒 |
| [改动后的黄昏至白天](warmbear/receipts.jsonl) | 4 | 3 | 6 | 0 | 253 秒 |

[之前的战斗](coldbear/trials.txt)需要恢复 80 点生命。[两次复测](warmbear/trials.txt)先吃蘑菇蛋糕防催眠，在体温下降、生命和理智足够时吃干叶。各自确认三次原版食用和火毒生效，吃叶共消耗 9 点生命。两场都没用治疗。不同种子仍会影响天气和走位，携带量是试验配置。哈欠和冻伤需要分别判断。

All 27 standard combinations passed once. A further winter night exposed 121 HP of cold damage despite a win. The two retests used three dried fire nettles each after sleep protection was active, with zero cold damage. The trials started with prepared equipment, and no Mossling swarm was present.

## 普通座狼 / Warg hunt

[十场记录](hunt/receipts.jsonl)和[动作明细](field.md)逐场核对讨伐标记、满血座狼与死亡事件的同一编号。每场都靠火腿棒对本体命中 31 次。召唤的 68 只猎犬里，战斗结束前奶奶亲杀 56 只。另两只场景增援也由奶奶亲杀。春雨局受雷击，增援局累计失血 128，靠补给撑过。预置起点已见座狼，没测循迹、战后余犬或月亮裂隙下的附身。

All ten marked hunts passed on one build and kit. The trials start with a visible Warg and stop at its death. Tracking from dirt piles, remaining hounds and the lunar mutation still need separate checks.

## 麋鹿鹅带巢 / Moose/Goose and Mosslings

[逐场动作](field.md)将带巢专项单列。普通七场打到母鹅死亡即止。带巢试验另要求满血母鹅与五只原版孵出的雏鹅均由奶奶独立击杀。每只雏鹅 525 血，核对同一枚蛋、守护关系、母鹅死后五只雏鹅的反应、各自受伤和死亡事件。

* [前三场](nest-link/trials.txt)没有验到死后追击。第三场记录到孵化时呼叫从 0 到 1，20 秒后衰减到 0，母鹅还活着。后续用原版 `Guardian:Call` 预置五次呼叫，此后正常衰减。另将孵化计时缩短至 1 秒。
* [拉远](nest-away/trials.txt)和[弧线闪避试验](nest-sleep/trials.txt)都没触发旋风。后者五只雏鹅距奶奶约 54 单位，已锁定她，但在观察者模拟范围外休眠。撤回弧线改动，改为让雏鹅和母鹅一样保持模拟。原版催眠仍生效。
* [换甲循环](nest-armor/trials.txt)时没有打中雏鹅。修复了同等防护反复换装。[提前撤离](nest-retreat/trials.txt)时，母鹅还活着，雏鹅看向奶奶就被误认作外敌。现核对实际守护关系和攻击状态。
* [四只雏鹅同时受外来伤害](nest-storm/trials.txt)后，在预定退路旁预置一根固定避雷针，记录接雷事件。[首次击杀雏鹅](nest-dizzy/trials.txt)在母鹅死亡后 120 秒截止，亲杀 1 只，19 次命中里 9 次处于停转阶段。后续观察时限为母鹅死后 330 秒，整场最多 480 秒。
* [群战可用火腿棒](nest-hambat/trials.txt)后亲杀 3 只。44 次命中里 33 次处于停转阶段，避雷针接雷 14 次。转入单挑时仍用手杖，之后将雏鹅加入两种模式共用的火腿棒目标列表。

* [单挑延用火腿棒](nest-bat/trials.txt)的世界记录了暗夜剑 100 次、火腿棒 27 次攻击，没有手杖攻击。亲杀 3 只，两只残血雏鹅都跑到 16 单位外，群战仍在追踪，选武器时却报无可用装备，错过停转。后续把雏鹅接近距离对齐群战的 24 单位观察范围。实际攻击仍要走到原版武器范围内。
* [接近距离修正后](nest-reach/trials.txt)亲杀 2 只，37 次命中里 26 次在停转，另有一只雏鹅受到 10 点外来伤害。避雷针本场没有接雷。追击经过的位置离最初场地较远，需要继续验证能否将交战位置保持在避雷针保护范围内。

最初十二场带巢专项均未通过整巢验收。已观察到横移后回身输出，单场最高亲杀 3 只。

The first twelve nest trials produced no complete clear. The best run confirmed three Mossling kills. The fixture accelerates the hatch, supplies an alert nest and keeps the brood active. Later trials also place one fixed lightning rod. A full clear still requires five individually verified deaths after the mother falls.

### 从旋风撤离到停转补刀 / Timing the follow-up

* [记录旋风判定](nest-spins/trials.txt)后，第一场清掉 4 只。随后[阻止多余撤退](nest-watch/trials.txt)，294 次旋风攻击判定中 278 次离避雷针不超过 37 单位，但只清了 3 只。跑出攻击范围后原地等，常常来不及追上停转的雏鹅。
* [首次整巢通过](nest-follow/trials.txt)的种子为 `908767200`。横切后只跟进已从身边冲过、还在远离的雏鹅，短步接近。43 次对雏鹅的命中里，40 次发生在停转阶段。旋风有 82 次落空和 2 次命中奶奶，避雷针接雷 1 次。该版本在[春雨](nest-spring/trials.txt)、[夜间](nest-night/trials.txt)、[增援和黄昏](nest-adds-dusk/trials.txt)、[障碍](nest-terrain/trials.txt)也通过。混合场虽有 5 次亲杀，但有 10 点外来伤害，旧记录只看到随后触电，无法确定来源。
* [近处确认母鹅死亡后停止撤退](nest-return/trials.txt)的夜战通过。混合场仅清 1 只，奶奶 83 血时读了睡前故事。两只雏鹅在第 232.90、236.13 秒分别吃下怪物肉和红蘑菇，原版伤害原因是 `monstermeat` 和 `red_cap`。只剩雏鹅时改为按血量和预计伤害决定是否读书。
* [调整催眠后的混合场](nest-alert/trials.txt)成功。该批增援场在母鹅死后约两秒，三只雏鹅距避雷针 42.17–44.32 单位，伤害原因均为 `lightning`。这场有五次亲杀，仍不算整巢通过。后续把避雷针纳入母鹅啄击时的选路，只在能按时躲开时小幅转向。

The first clear came after a short follow-up when a spinning Mossling had already passed. Other runs showed why kill counts alone are insufficient. Food and lightning caused damage independent of Wickerbottom. Those runs remain in the archive as failures.

### 修正走位后的七场 / Seven spring scenarios

[同版七个独立世界](nest-aim/trials.txt)全部通过，每场都确认满血母鹅和五只雏鹅由奶奶独立击杀。默认、春雨、黄昏、夜间、石块、猎犬和混合场均在春季。增援和混合场的指定猎犬也由奶奶击杀。母鹅 42 次鸣叫时第 14 帧均已空手，没有缴械掉落。对雏鹅共 308 次有效命中，264 次发生在停转窗口。避雷针接雷 38 次。

仍有 73 次旋风命中奶奶。默认场耗时最长，348 秒，累计失血 45。黄昏场记录到手杖攻击一次，武器切换仍可改进。七场均已给装备、布置巢与避雷针、加速孵化并预置五次呼叫。未验证自主寻找春季自然巢、建针、从零筹备或同场景多种子稳定性。一次黄昏启动因隔离端口占用未进入战斗，释放后正常开局。

All seven spring scenarios passed once on the same build. Wickerbottom landed 264 of 308 hits on dizzy Mosslings and still took 73 spin hits. This batch used prepared equipment, a fixed rod and an accelerated hatch. Each scene has one seed in this batch.

## 果蝇王 / Lord of the Fruit Flies

[十场标准战](fruitfly/trials.txt)使用同一版本，每场从 1,500 血开始，15–23 游戏秒击杀，奶奶每场对本体命中 23 次。八场没有失血。增援和混合场各因普通猎犬损失 2 血，奶奶都亲自击杀了猎犬。

[农田刷王专项](crop/trials.txt)另测秋季白天和春雨混合场。两次都将初始计时缩短并逐株推进生长。前 14 株没有果蝇王，第 15 株成熟时原版刷出满血目标。两场分别用时 20 秒和 23 秒，核对到原版击杀事件、同一实体掉落的友好果蝇果和重置后的 9,599.90、9,599.80 秒倒计时。没有验证自然开田、长期照料或捡果。

All ten prepared fights passed. The two additional farm trials used an accelerated timer and mature carrots. Both verified a native spawn, a solo kill, a fruit drop and the start of the 20-day respawn timer.

## 蚁狮 / Antlion

[出发清单和打法](../../BOSS_COMBAT.md#蚁狮暖石专项--antlion-tribute) · [逐场数据](field.md#蚁狮--antlion)

**直接开战。** 13 场里 11 胜，1 次退出，1 次死亡。十种标准场景跨版本各通过至少一次。[首批八场](antlion/trials.txt)黄昏因过热丢了 4 血，在第 85 次命中后退出。[第二批](ant-weather/trials.txt)黄昏虽然赢了，仍因过热损失 11 血。把喝冷饮改到沙刺收招或足够长的空档后，[黄昏复测](ant-cool/trials.txt)在 63.92、64.02 和 63.79°C 喝下三份，278 秒无伤击杀。

混合场在春雨、障碍和猎犬条件下直接开战。第一场奶奶先杀了猎犬，约第 66 秒遭遇火灾，在沙墙内找不到撤退路线，累计因火焰损失 92 血，最终死亡。改动只在火焰已经覆盖脚下、常规路线失败且蚁狮锁定奶奶时尝试短距离横移，仍检查原版地形、照明、其他威胁和第二步出口。[混合复测](ant-retry/trials.txt)在第 17.30 秒击杀猎犬，283 秒击杀蚁狮，失血 2。复测没有重现火灾，短步避火只通过了[路径回归测试](../../../playtest/unit/fire_escape.lua)。

**夏季交石。** 从已生成的出生点约 8 个单位外开始，等待原版沙暴中出现可交易的蚁狮。夹具标记地皮，提供两块已降温的暖石。奶奶用原版穿甲和交付动作，自己留下其中一块。后续核对同一只满血 6,000 的蚁狮由奶奶独立击杀。没有测试从基地找路、钓蓝图、制作护目镜或冷却暖石。

| 场景 | 结果与证据 |
|---|---|
| 白天 | [第一场](sand-first/trials.txt)打死了蚁狮，缺少交石与解冻锁敌的完整确认，未计通过。改用原版接受与交易事件核对人和石头。[复测](sand-cold/trials.txt)第 15 秒解冻后锁敌，302 秒无伤击杀。 |
| 黄昏与障碍 | [黄昏](sand-dusk/trials.txt)与[岩石障碍](sand-rocks/trials.txt)各命中 89 次，均约 298 秒无伤击杀。 |
| 夜间 | [矿工帽场](sand-lamp/trials.txt)中沙暴减速，命中 145 次仍在 850 秒超时。[发光浆果场](sand-lit/trials.txt)确认两次进食发光，80 次抽样均戴沙漠护目镜且处于光照和沙暴中。18 次速度为 6，62 次为 7.5。324 秒命中 92 次，无伤击杀。 |
| 增援 | 第 12 秒普通猎犬到场，蚁狮仍在解冻。[首场](sand-interrupt/trials.txt)尝试打冻结的蚁狮后撤退。[第二场](sand-response/trials.txt)改选猎犬，仍因同时计入冻住的蚁狮而撤退。 |

[第三次增援](sand-bite/trials.txt)先打中猎犬，猎犬咬完在第 13.70 秒丢失目标。奶奶此时撤退，蚁狮第 14.47 秒才解冻，之后由猎犬攻击蚁狮，850 秒超时。改为在近身咬击恢复期每 0.1 秒复查，保留低血撤退。[第四次增援](sand-guard/trials.txt)第 14.60 秒亲杀猎犬，蚁狮第 14.73 秒解冻锁敌，奶奶随后命中本体 89 次，293 秒无伤击杀。这场猎犬死在解冻前，尚不能确认每次咬完丢失目标都能恢复。

夏季交石专项累计 10 场通过 5 场。白天、黄昏、夜间、障碍、猎犬增援各通过一次，分属不同代码快照，未做同一版本多种子稳定性验证。极热暖石未实战。

All ten direct scenarios passed at least once across 13 trials. Five of ten separate summer tribute trials passed. Wickerbottom used a real GIVE action, kept one cold stone, and killed the same Antlion without outside damage. One clear per setup across builds does not establish reliability. The mixed retry did not reproduce the fire.

## 盒中泰拉 / Terrarium

2026-12-18 · [操作与配装](../../BOSS_COMBAT.md#盒中泰拉指令--terrarium-orders) · [逐夜命中、消耗与余血](field.md) · [标准场景覆盖](coverage.md)

**怎么测。** 夹具预置地表盒子、装备和食物，通过附魔书的指令入口下单。奶奶检查退路、生命、照明、武器、护甲和治疗量。她自己走近、交易和启动，等对应目标出现。跨夜时夹具再下一单，不换盒子、不补货。日志逐项区分指令、原版动作、实体编号、实际扣血、死亡归属、专属掉落和冷却。未测从基地找盒、备料、主动决定次夜再战、拾取和存读档恢复。

**恐怖之眼。** 累计 13 场通过 11 场，十种标准场景均有通过记录。以下是不同版本的记录，同版四季每季只跑一场。

| 场次 | 观察和调整 |
|---|---|
| [首次开盒](box-start/trials.txt) | 盒子启动后失去交易标签，召唤指令未正确确认。虽然击杀，仍记作 `unconfirmed_box`。改为跟踪同一地皮上的原盒。 |
| [同版四季](eye-seasons/trials.txt) | 秋、冬、夏、春分别用时 176、150、167、180 秒，每场本体命中 85 次。冬季受冻。 |
| [保暖和召唤中断](eye-weather/trials.txt) | 冬季复测在 5.55°C 和 8.50°C 各吃一次干火荨麻叶，未受冻伤。增援场猎犬打断指令，目标降临时还有待办指令，奶奶退出。 |
| [增援、障碍、默认、夜间](eye-guard/trials.txt) | 到场时先核对原盒与目标，及时结束召唤指令。四场均通过。增援场第 29.37 秒亲杀猎犬。 |
| [黄昏和混合](eye-evening/trials.txt) | 黄昏场 166 秒通过。混合场春雨、岩石、猎犬，首夜打中 72 次。第 180.33 秒飞走，次夜第 592.87 秒原目标以相同的 757.69 血回来。再命中 14 次，612 秒结算。 |

**双子魔眼。** 只用近战攻击。普通盒转猩红盒只交一次噩梦燃料。复战要确认原管理器和仍存活的双子，逐夜列出本人对两只眼合计的命中次数。排箫用来控制靠近的雏眼。早期吹箭击杀不计入这组结果。

| 场次 | 实际结果 |
|---|---|
| [初战](box-start/trials.txt)和[雏眼围攻](twins-swarm/trials.txt) | 前两场分别在 322、395 秒死亡。补充糖豆、备甲和修补包后活到天亮，两只仍在，记离场。 |
| [首次回场](twins-return/trials.txt) | 原管理器回来，召唤指令未及时结束，828 秒退出。 |
| [四夜](twins-four/trials.txt) | 首夜延长到 12 段，此后用原版昼夜。四夜各命中 119、0、20、4 次。两只合计余 11,819.91 血，1,900 秒超时。 |
| [海岸回场](twins-coast/trials.txt) | 先核对回场成员对奶奶的仇恨。四夜各命中 85、0、8、7 次。第二夜 827.80 秒回场，843.53 秒离场，日志记录退路检查未通过。合计余 14,291.17 血，1,900 秒超时。 |
| [黄昏召回](twins-dusk/trials.txt) | 第 2 天改在黄昏下单。雏眼追击打断回程三次。45 秒内未能开盒，第 644 秒记为 `box_unavailable`。查到反击只在白天生效。 |
| [黄昏反击与等待](twins-guard/trials.txt) | 把白天的近身反击延至黄昏。第 602.47 秒开盒，第 794.20 秒召回同一组双子，次夜命中 6 次。中间的等待超过了附魔书默认的 120 秒，第二单被取消。第三天未在规定时间内回到盒子，1,124 秒结束。 |

八场双子均未通过。可以确认原盒跨夜续战，仍需解决回程遇阻、短夜输出和治疗消耗。低血或没有撤退通道时仍允许奶奶退出。调整后，已启动的原盒可在黄昏等待入夜，夜间恢复普通超时。夹具检查历次召唤指令是否全部确认，防止最后一单掩盖之前的漏单。

The fixture supplies the Terrarium and gear and issues repeat orders. Wickerbottom converts and activates the box herself. She cleared 11 of 13 Eye trials, including a two-night spring fight. All eight Twins attempts failed. A successful return can still leave the bot with no hits, so the table in [the field report](field.md) shows hits by night.

**跨夜短测，单列。** [原始战斗事件](../boss-terrarium-recall-20261218/trials.txt)和[回执](../boss-terrarium-recall-20261218/receipts.jsonl)记录种子 `362779473`。首夜命中 91 次。第 605.40 秒黄昏开盒，原管理器在第 793.93 秒以相同的 14,691.83 总血量返回。等了 188.53 秒，召唤指令仍能正确完成。第二夜命中 13 次，第 842.73 秒飞走时合计余 13,983.80 血。880 秒到时记录为 `timeout`。仅验证跨夜动作，不并入上面八场，也未重现黄昏追兵三次打断。天亮后 `eye_return_hit` 会复位，实际命中按每次回场和离场之间的 `BOX hit` 事件统计。

Both orders completed, with one fuel trade. The second night produced 13 hits. The short trial timed out and is excluded from the full fight totals.

```sh
python3 playtest/champion_world.py --boss twins --guide-box --shore --night-segs 12 --return-night --limit 880 --trace --timescale 10 --insert -1 --scene night --results /tmp/guide-twins-recall.jsonl
```

## 单次下单跨夜讨伐 / Single-order hunts

2026-12-18 · [每次开盒后的物资使用](field.md#跨夜讨伐--single-order-hunts) · [短夜召回专项](../boss-terrarium-recall-20261218/index.md) · [操作手册](../../BOSS_COMBAT.md#盒中泰拉指令--terrarium-orders)

本组使用 `--hunt-box`。夹具只下单一次。奶奶负责原版交易、启动、确认敌人、接战、天亮撤出、返回原盒、等黄昏再启动。有新指令等候时，天亮终止跨夜讨伐并交接。正常击杀要求订单结算、目标死亡和专属掉落，拾取仍未测试。

- [春季混合恐怖之眼](hunt-mixed/trials.txt)在 156 秒通过，命中本体 85 次，雏眼造成 8 点伤害。首夜已完成，不能证明跨夜。旧召唤与新讨伐相加，标准场累计 12/14。
- [海岸双子](hunt-twins/trials.txt)只投喂一次噩梦燃料，订单 1 连续接战四夜。各夜命中 83、20、22、13 次。首夜结束余 15,157.74 血，第二夜 14,067.93，第三夜 12,934.79。第四夜连续中了双子变形后的冲锋，低血退出后被雏眼围攻，第 1,798 秒死亡。累计 540 点伤害来自雏眼。全程确认排箫 16 次、糖豆 6 次、战斗吃派 3 次、修头盔 4 次、换铥甲 2 次。第四夜没有成功吹响排箫。此时继续加派并不能解决短时间连击。下一步要在第二只眼的冲锋线上提前选择侧移方向，避免反复折返。标准场累计 0/9。

The fixture issues one order. Wickerbottom resumed the same Twins on three later nights, then died on night four. Supply counts reflect confirmed actions. The shorter seasonal Eye trials are reported separately.

## 双子冲锋 / Twin charges

2026-12-18 · [分段受击与排箫](field.md#双子冲锋--twin-charges) · [单次开盒后的补给](field.md#跨夜讨伐--single-order-hunts) · [打法](../../BOSS_COMBAT.md#双子魔眼--twins-of-terror)

六场复测均为秋季开局，奶奶只用火腿棒造成武器伤害。海岸场用批测的夜间设置，首夜 12 段、上限 1,900 游戏秒。内陆场没有指定海岸，按默认夜间开局，观察首夜与天亮时的撤离。不同种子的地形、双子出招和雏眼数量会变化。两种场景分开看。

| 场地与改动 | 每夜命中本体 | 双冲期间受击段 / 重叠段 | 雏眼造成的伤害 | 排箫完成 / 失败 | 结束原因 |
|---|---|---|---:|---|---|
| [海岸原走位](hunt-twins/trials.txt) | 83、20、22、13 | 4/23 | 540 | 16 / 48 | 第四夜阵亡 |
| [海岸预判两条路线](twins-path/trials.txt) | 114、19、12、13 | 1/26 | 608 | 11 / 60 | 四夜后超时 |
| [内陆预判两条路线](twins-inland/trials.txt) | 147 | 1/19 | 450 | 20 / 59 | 双子离场 |
| [内陆增加撤开补吹](twins-opening-inland/trials.txt) | 145 | 1/10 | 262 | 27 / 34 | 天亮撤退 |
| [海岸增加撤开补吹](twins-opening/trials.txt) | 112、18、10 | 0/14 | 354 | 17 / 26 | 第三次天亮后阵亡 |
| [内陆保留天亮侧移](twins-exit-inland/trials.txt) | 168 | 2/19 | 252 | 23 / 37 | 未到天亮阵亡 |
| [海岸保留天亮侧移](twins-exit/trials.txt) | 103、13、22、10 | 1/15 | 418 | 26 / 27 | 四夜后超时 |

**两条冲锋线。** 原走位在四个重叠段挨了六下。开始按两只眼锁定方向的时间选路后，海岸第一场有 26 个重叠段，仅一个重叠段挨打，共两下。这里统计服务器记录到的冲锋状态重叠，包含距离很远的冲锋。不能据此报告躲避成功率。

**撤开后再吹。** 排箫在原版第 30 帧才生效。复测中，内陆撤开后补吹 14 次全部完成，海岸撤开后补吹 8 次全部完成。两场仍分别有 34、26 次其他吹奏失败。内陆消耗了三支排箫共 30 次中的 27 次，首夜结束两只眼仍有 1,716 和 9,882 血。不能靠不断补排箫解决围攻。

**天亮的最后一轮。** 种子 1765957973 第三次天亮时，一号即将飞走，二号仍在连冲。奶奶已结束战斗，随后第 1,319.20、1,320.37、1,321.33、1,322.50 秒被二号撞中，最后被雏眼围攻致死。修正后，天亮仍会结束攻击。若原来那对双子还有冲锋威胁，撤离时继续用手杖侧移，一次最多走 0.35 秒，再根据两只眼的当前位置选路。该动作不续单、不攻击，也不把另一个盒子的双子当成本次对手。

最新海岸场在第二次天亮时记录到两段冲锋，奶奶提交三次侧移，没有被这两段冲锋撞中。四夜后两只眼还剩 2,636 和 9,032 血。现行规则下双子累计 0/15。[控制天亮时机的两场练习](../boss-twins-dawn-20261218/index.md)单独统计。

Wickerbottom withdrew without a charge impact on the second morning of the latest coastal run. Both Twins survived four nights. Controlled clock changes are excluded from the 15 standard attempts.
