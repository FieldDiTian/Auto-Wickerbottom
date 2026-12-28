# SV0.7 仿真核对 / Simulation checks

## 首夜死亡记录 / First-night regression

光照与燃料，执行层，试验角色缺少独立制作身份。V13 的普通 forage 使用 test_auto_summon，learning=false，没有 train.py 独立试验的 soloPlayer。无持书人时请求 torch 后等到许可超时。批次 `build/v13-check/sv-pair-b4ccsm04/fast/20261222-165418-cyv38fyu`，同一 wild-dev/Master 初始存档、Lua 种子 73433。第 10106 步，游戏 337.10 秒，第一夜，stimulus=darkness，survive_dark / REACH_LIGHT，hp=0。无物资干预。原始 summary、trace、server.log 均留在该目录。

复现对照用 `python3 playtest/sv_gym.py --seed 73433 --companion`。独立角色省略 --companion。首夜场景要求活至 10800 步，且夜间无光 0 帧。加速与常速的一致性单列，不以两边都失败代替生存通过。本例区分试验配置和生产行为，不对陪伴线的许可策略作修改。

## 持书人批准 / One-time holder approval

用户只批准本次火把。独立试验拒绝 --approve-torch。单独运行 `python3 playtest/sv_gym.py --seed 73433 --companion --approve-torch --fast-only`，批次 `sv-pair-qczv_rgj/fast/20261222-165651-ft_8w4a7`。请求 1 由试验持书人走 Reply 选项 2，原版 craft_torch 成功，白天收起、入夜装备、次日再收起。10800 步结束 HP 125，包内 1 把，1800 夜帧有 3 帧无光，未过。此批模组 167ff110，未批死亡批次 1f8c6b5c，不能把两次差异全归于批准。未改制作权限、未发道具、未用于基线。

## 版本与起点 / Versions and starts

2026-12-22 用户指定后切换到 V14。本页前两节为之前的 V13 历史记录。脚本当前命令使用 V14，两侧倍率均为 1，使用相同的 V14 寻路预算和许可时钟。常速与去等待严格核对运行包、模组副本、地图、种子和每一帧，检查决策记录和消息。死亡不能通过完整对照。未写入 DST Gym 源码或 Steam 安装。

V13 诊断 `sv-pair-4yp3n8nd`，73433，使用独立身份但保留默认自动召唤。10801 个观测、72 条消息、67 条记录一致，墙钟加速 18.42 倍。理智正常时 IsInsane 返回 nil，旧汇总初次读取缺键报错，修复后对同一批数据重新汇总。10748 帧有角色，9250 帧 waiting_base，夜间无光 3 帧，黄昏未读到燃料。只给独立身份无法证明能从零定家。

`--resident` 改用 train.py 的 resident.lua，从原版传送门正常召唤，启用同样的离线学习，定家后才由隔离工具放置灭火器。没有持书人、代批或预置资源。与 --companion 互斥。V14 临时运行包摘要包含这段观察器和启动配置。生命、饥饿用相邻帧差值比较，帧内同时增减可能相抵。库存和家每秒采样，未定家时不判损失。正式日报继续使用原版事件累计。

The portal start reuses the isolated training summon and ordinary component state. The first-night comparison tests recorded decisions and account observations only. It cannot certify long-run rates or defenses before settlement.

## V14 复现命令 / Reproduction

在模组根目录运行，结果留在相邻 DST Gym 项目的 `build/v14-check/`。同一对世界只复制一次模组，运行前后版本不一致时 V14 拒绝验证。所有对照都用无界面隔离副本、同一地图和配对种子。每次换新种子测独立世界。

```sh
python3 playtest/sv_gym.py --resident --seed 74434
python3 playtest/sv_gym.py --home --ticks 2700 --seed 74436
python3 playtest/sv_gym.py --resident --ticks 87000 --seed 74435 --fast-only
```

- 独立首夜 `sv-pair-5f4oco9q`。加速 10800 步，10742 帧有角色，90 帧 waiting_base，无代批。选中 62 项，完成 46 项，失败 0。帧间摄入 18.75、消耗 55.625，理智净变 −22.017，疯狂 0 帧，夜间无光 0/1800 帧，首黄昏只有 1.4 夜燃料，未到两夜。寒冷、过热、湿身均为 0 帧，生命维持 125。358 个家样本均未定居，不能据此判断守家。
- 模板 `sv-pair-tvcwk9pc`。加速 2700 步，选中 21 项，完成 20 项，失败 0。89 个家样本中 86 个已识别基地。末次样本显示 4 台原版满燃料待机灭火器，4 块田、8 株作物、8 个箱子、4 个锅、2 座科技站等。损失和未覆盖点均为 0。尚未到黄昏。
- 模板另用 V14 原入口跑 11、22、33 三个种子各 3600 步，`build/v14/20261222-170748-` 后缀依次为 0magxru3、t3_y49ts、tjktc3n6。完成数依次 19、20、18，均有 4 台灭火器。11 号取浇水壶目标变化失败一次。
- 更早 V13 的传送门对照 `sv-pair-wdx8odou` 73434 两侧 10801 点一致，25 帧无光。V13 的 `sv-pair-bojab64x` 73435 跑满 72200 步，但记录器序列化报错，运行判为失败。版本和种子不同，不比较成改动收益。
- V14 独立多日诊断 `sv-pair-4xvunqlz`，74435，失败。87000 步，选中 350 项，完成 259 项，失败 21 项。Recorder 在第 5 天报告 scripts/json.lua:151 的 gsub 需要字符串却收到表。V14 的原检查拒绝本批。仅记录观察到的开局路径。第 6 天选址 (−80, −16)，隔离工具在 (−74, −16) 放一台待机灭火器，随后 491 个定居样本中观测到火坑。完整生存账仍用 train.py，未以这批数据判定过关。

The V14 multi-day diagnostic reached site selection and an observed firepit. Its recorder failed serialization on day five. The worker rejected the run, so the observations only establish that the isolated start reaches settlement.

## V14 首夜死亡场景 / V14 home regression

光照与燃料，执行层，接近的光源在抵达前消失。陪伴线批次 `build/v14/20261222-170458-z5a9y2mh/world-1`，模组 138d09ba，种子 731011，home 模板，火把申请 1 从 4 变为 0。连续两次 REACH_LIGHT 失败 light_went_out，夜间 308.133 秒，9237 步，stimulus=darkness，HP 0。原始死亡报告 `save/wicker_report_01.json`。同批 731012 和 731013 存活到 14400 步。

本例与前面的野外首夜一样，起点为 wild-dev/Master 的原始第 0 周期快照，送入相同的 V14 种子和模式，无人代批。在 DST Gym 目录用 `python3 v14/run.py --fast --mode home --workers 1 --ticks 14400 --seed 731011` 单独复现。生存回归还要用模组目录 `python3 playtest/sv_gym.py --home --ticks 14400 --seed 731011 --fast-only` 检查无光帧数。必须完成 14400 步、存活且夜间无光 0 帧。此例和未批火把例另列在四份可载入的历史存档之外，不能用配对死亡代替通过。

## V14 严格对照 / Strict comparison

- sv-pair-5f4oco9q/verified.json，10801 个观测点、501 条消息、251 个记录事件、调试日志及账户汇总全部一致。墙钟加速 12.35 倍。
- sv-pair-tvcwk9pc/verified.json，2701 个观测点、126 条消息、302 个记录事件、调试日志及账户汇总全部一致。墙钟加速 12.76 倍。
