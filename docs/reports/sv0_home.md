# SV0 百日守家事件 / Home threats in the first 100 days

2026-12-22 静态核对隔离版 `DST-Test.app/Contents/data/databundles/scripts.zip`，SHA-256 `ac1addacf787fc28935843ae2e0a3a6d0d93a20054bfdb26ccffbd3ed201ee21`。下文文件均相对包内 scripts，省略 .lua。按地表默认秋季开局，显示日为 cycles + 1。tuning:2238–2241、3051、6026–6033 给出四季 20、15、20、15 天和 NO_BOSS_TIME=26。对应 D1–20 秋、21–35 冬、36–55 春、56–70 夏、71–90 秋、91–100 第二个冬季的前十天。事件用原版条件描述，随机时间不能当成确定日期。应对列是原版允许的手段，未把它们接入决策。

## 时机、损失和应对 / Trigger, damage and response

| 事件 | 何时、找谁 | 威胁与守家手段 | 原版依据 |
| --- | --- | --- | --- |
| 猎犬波次 | 看活跃玩家平均整日年龄。低于 8、25、50、100 及此后，普通间隔依次为 5–8、5–10、7–12、9–14、11–16 天，预警 120、60、45、30、30 秒。另检查入局时长和个人年龄。 | 攻击角色，冰狗会干扰行动，火狗死亡产生三团火。读取 GetWarning、GetTimeToAttack，家外迎敌，可能有火狗时提前开启灭火器。 | components/age:55–57，components/hounded:54–69、112–147、185–199、249–265、395–424、736–742，prefabs/hound:634–645、666 |
| 火狗与冰狗 | 秋夏为火，冬春为冰。平均整日年龄严格大于 15、30、50、75 时特殊概率依次为 0.1、0.2、0.333、0.5。循环提前返回，只有越过最后一档才走末行夏季 ×1.5；默认第一夏未越过。 | 不能仅凭季节确定本波成员。波前按可能出现火狗准备，不能等死亡火焰出现。 | tuning:1491–1498，components/hounded:395–424 |
| 冬季巨鹿 | 冬季、有活跃玩家且 cycles > 26。普通计时 (15−1)/(4+1)=2.8 天，击杀后间隔乘 6；暂停、续计会改变日期。首次连续计时约 D30 夜，预警 60 秒。优先选择周围 20 格内有 4 件建筑的玩家，搜寻有次数上限。 | 会记住目标附近建筑并摧毁可破坏实体。用 deerclops_timetoattack 提前离开家园，在家外接战并击败。 | components/deerclopsspawner:17–34、55–101、118–131、293–305，prefabs/deerclops:103–110、252–254 |
| 春季麋鹿鹅及幼崽 | 入春且 cycles > 26，抽取向上取整的一半巢，延迟 8–24 个时间段，即 240–720 秒。巢附近才是风险区。 | 护巢攻击、缴械、雷击可能打断作业或起火。避免把巢区战斗带进厨房和种植区，保护雷击范围，只处理上门威胁。 | components/moosespawner:84–106，prefabs/moose:44–79，stategraphs/SGmoose:61–78、347–406，SGmossling:76–83、360 |
| 夏季蚁狮 | 沙尘暴激活后延迟 10–20 秒生成。愤怒初始 4.2 天，发作后间隔乘 0.8，最短一天。原版按客户端列表选地陷目标。 | 预警后地陷可摧毁或损伤可工作物和作物。预警时远离设施；原版贡品可延迟发作，不派她出门寻敌。 | prefabs/antlion_spawner:17–31，prefabs/antlion:141–154、167–171、470，tuning:3329–3333，components/sinkholespawner:16–38、90–117，prefabs/antlion_sinkhole:130–150 |
| 第二秋熊獾 | 秋季且 cycles > 26，默认一次，击杀后有保护期。延迟为剩余天数的四分之一除以生成数，上下浮动 25%，预警 60 秒。看 bearger_timetospawn。 | 碰撞和范围破坏可拆建筑、毁树或矿。远离设施接敌，避免横穿仓库。 | components/beargerspawner:18–38、54–58、108–116、159–177，prefabs/bearger:201–243 |
| 野火 | 夏季白天、干燥、世界温度和候选点温度均高于 80。每 45 秒对玩家尝试，基础概率 0.2，附近 25 格筛选可燃物，并排除免疫、遮阴和受保护对象等。 | 阴燃蔓延到建筑和植物。入夏前开机，夏季补燃料。原版半径 15，满燃料 5 天，待机只保留紧急机制。 | components/wildfires:21–34、51–108，tuning:2348–2350、2945–2947，prefabs/firesuppressor:85–105、347，components/firedetector:18、144、236 |
| 雷暴、蛙雨 | 天气计时到期且降水强度 >0.75 或强制雷电模式。春雨起始概率 0.16，降水强度 >0.55 且湿度上限 >2500 才更新蛙雨。 | 雷击会引火，利用原版避雷针覆盖。蛙群攻击、偷取物品，避开群体，回收掉落。 | components/weather:628–690、1103–1114，components/frograin:97–103、137，tuning:1100–1102，prefabs/frog:103、117 |
| 陨石区 | 区域冷却与附近玩家有关，三级冷却基值 6、9、12 天，另有随机项和无人时重试。 | 撞击可对建筑及其他可工作物造成破坏，选址避开陨石区。 | tuning:3129–3134，components/meteorshower:166、201、252–274，prefabs/shadowmeteor:84–93 |

## 数据边界 / Evidence limits

`playtest/training/sv_home.lua` 读取已有定居记录。采样包含家内设施分种数量、燃烧和烧毁数、农田地皮和作物、移栽植物、灭火器开关与燃料、未覆盖点数。监听已发现设施的烧毁、做工拆除和移除，同一 GUID 一次。日报按同类补回数量计算恢复时间。移除未必是敌损，火坑正常点燃也可能带 fire 标签，均不据此单独归因。采样之间新建又损失的设施可能漏记。十日实测见[基线](sv0_baseline.md)，未实测季节事件、真实重建或火场归因。

零客户端试验有一个需要在 SV3 前核实的限制。独立角色在 AllPlayers 中，但没有网络用户 ID。蚁狮地陷从 TheNet:GetClientTable() 筛选有 prefab 的客户端；不能凭地陷没出现就判定守住了家。猎犬等使用活跃玩家和加入事件，也需观察实际出波。未伪造客户端或强制生成袭击。

The event schedule is source-derived. The ten-day trial confirms collection and standby placement only. Client-selected attacks may not target a server-only actor. An absent attack provides no defense evidence.

## SV0.8 试验条件 / Test fixtures

家园模板只在新建时放 4 台原版灭火器，调用 machine:TurnOff() 并断言待机且有燃料。读档不重置。全部在以家为中心 15 单位内。playtest/unit/sv_home.lua 检查 85 个布置点和四块农田（包括边角和种植点），离最近一台最远 14.5。独立 wild-dev 试验没有家园模板，由隔离工具在定家后放置。五份十日基线各放 1 台，2509 个定居样本未覆盖点均为 0。两种试验都没有让她自己制造灭火器。

2026-12-22 隔离版 V13，模组 3e842239，home，3600 步。build/v13/20261222-165934- 下列后缀各自对应一份批次。三份都记录 firesuppressor=4、restored=false，全部通过待机断言。未测读档、火场和季节开关。

| seed | 后缀 | 选中 / 完成 / 失败 |
| --- | --- | --- |
| 11 | wulaw67t | 21 / 19 / 1 |
| 22 | 3r9n283i | 21 / 20 / 0 |
| 33 | eucxi5zo | 20 / 18 / 0 |

Seed 11 reported one target change during WITHDRAW_wateringcan. All three test homes started with four fueled machines on standby. These runs verify placement only. The separate five-copy solo baseline used a single machine per settled site.
