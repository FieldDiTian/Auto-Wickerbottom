# C2 玩家触发的战斗 / Player-triggered combat

2026-12-22 · 默认关闭自主任务。只比较持书人下令的结果，不推断单挑胜率或长期生存能力。

## 入口和存档

- 全模组检索开战调用。大脑只在开关开启、有战斗承诺或有已切换的宝盒订单时调用 `Runtime.Update`。遗迹、月台、海上、冰洞、瓦格、暗影竞技场和洞穴蠕虫的自主候选都在开关后面。持书人开启宝盒走独立分支。追击入口 `Offer` 要求实际攻击目标是她。
- 新战斗记录来源。开关关闭后，恢复时先经 `ReleaseCommitment` 交还排队指令，再允许仲裁。旧存档没有来源时，仅阻止无订单的远征阶段和对应特殊路线重新接管。普通遭遇保持原有重新观察逻辑。不会把单纯经过的 Boss 当成讨伐目标。
- 隔离进程存读档测试 `wicker-core-world-moqp4zo6`。在 smoke 结束时写入测试战斗记录（`origin=autonomous`、`moonStep=start`），同帧正常存盘关服。重新启动同一私有存档，14 秒时记录 `COMMIT end alterguardian_phase1 stage=1/1 reason=autonomous missions disabled`。这验证恢复分支，未实跑整条月台远征。
- `playtest/unit/companion_orders.lua` 覆盖默认关闭、追击目标、切换后恢复、旧档、排队备战与坚守地皮。另有 `battle_order`、`boss_commitment`、`combat_hunt`、`player_orders` 等回归。备战和坚守仅做离线单测。

## 对照方法

DST build 768736，隔离离线无界面，私有存档和 UGC。基线为 `f2b786b` 的模组，使用与当前版完全相同的测试脚本。各场独立生成世界，比较击杀和订单回执，随机种子和战斗用时不要求相同。每个版本每场一次，启动失败单列。

`python3 -B playtest/champion_world.py --native-vitals --timescale 4 --insert -1 --results <file>` 后分别加下列参数。使用 [Boss 夹具](../BOSS_COMBAT.md) 规定的试验场地、装备、补给和触发物。原版战斗和死亡规则，关闭旧夹具对奶奶生命、饥饿、理智、体温的重置。座狼用地皮标记，宝盒场交一次完整指令，蚁狮专项按手册使用两块预冷暖石。

| 入口 | 参数 |
|---|---|
| 座狼 | `--boss warg --hunt --field-light --limit 220` |
| 恐怖之眼 | `--boss eyeofterror --terrarium --hunt-box --limit 800` |
| 双子魔眼 | `--boss twins --terrarium --hunt-box --shore --night-segs 12 --limit 1900` |
| 蚁狮 | `--boss antlion --antlion-tribute --scene summer --limit 850` |

基线双子第一次启动 `wicker-champion-6tyqbbm9` 报 UDP 端口占用，未进入战斗。释放本次失败进程后换测试端口重试。

V13 各 3600 tick，种子 111、122、133 分别完成 20、20、21 项，均 0 失败。报告目录依次为 `build/v13/20261222-164230-` 下同前缀的 `fc_tj3gh`、`9ysn_rrs`、`o9p1s6cs`。

## 对照回执

四组配置逐对相等，测试期间代码摘要未变。每组各自的结果与指令完成状态一致。三胜一超时。双子两边均为订单 1、同盒再开 3 次、四夜击杀 1 只，第 1900 秒超时，未完成全歼。C2 的结果一致性通过，双子胜利没有通过。仅测这四条讨伐路线，未重跑全部单挑。

| 入口 | 版本与源码摘要 | 世界种子 | 结果及游戏秒 | 夹具确认 | 本机临时目录 |
|---|---|---|---|---|---|
| warg | pre e05646fd4b66 | 1176443736 | win 72 | hunt_marked=true hunt_kills=1 | wicker-champion-i6mw4efd |
| warg | post c03c8bd5661c | 1221827135 | win 52 | hunt_marked=true hunt_kills=1 | wicker-champion-c5qyle35 |
| eyeofterror | pre e05646fd4b66 | 1233355374 | win 164 | box_hunt=true box_done=true box_solo=true box_cooldown=true | wicker-champion-cw3nkwn2 |
| eyeofterror | post c03c8bd5661c | 1271930954 | win 157 | box_hunt=true box_done=true box_solo=true box_cooldown=true | wicker-champion-ff89gad7 |
| twins | pre2 e05646fd4b66 | 1378095034 | timeout 1900 | box_hunt=false box_done=false box_solo=false box_cooldown=false | wicker-champion-nuhhflgh |
| twins | post c03c8bd5661c | 1341621014 | timeout 1900 | box_hunt=false box_done=false box_solo=false box_cooldown=false | wicker-champion-20ccizac |
| antlion | pre e05646fd4b66 | 1550284518 | win 312 | ant_tribute=true hunt_marked=true hunt_kills=1 | wicker-champion-549ky4df |
| antlion | post c03c8bd5661c | 1628456376 | win 301 | ant_tribute=true hunt_marked=true hunt_kills=1 | wicker-champion-9o42v0ue |
