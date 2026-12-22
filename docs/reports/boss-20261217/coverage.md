# 战斗覆盖 / Encounter coverage

共 1133 场开发试验，557 场达到各自终点。29 个入口有同一配置的四季通过记录。
按当前脚本可运行的 396 个入口与场景组合统计，292 个有至少一次历史通过，104 个尚无通过记录。只核对场景名，早期直接生成 Boss 的结果也计入。
按[逐场记录](index.md)的场景名列出通过次数。横线表示没有该场景的通过记录，可能未跑，也可能失败。默认场和混合场不拆进四季。旧回执缺场景的计入未标。
最后一栏只查带完整参数的 JSONL，要求游戏和源码版本、物资、速度及非季节参数一致，每季至少过一次，种子不重复，无重放或运行中源码变更。可能同时有失败。场地和前置按各次回执解释。

Cells count development successes per named scenario. The last column lists matching four-season configuration IDs. These counts include different stages of development and cannot establish reliability.

| 入口 | 总场次 | 达标 | 默认 | 秋 | 冬 | 春 | 夏 | 昏 | 夜 | 石 | 增援 | 混合 | 未标 | 同配置四季 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| `antlion` | 16 | 11 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 2 | 1 | – | `f1c4d227d444` |
| `bearger` | 15 | 11 | 1 | 2 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | – | `e5640b7af153` |
| `beequeen` | 41 | 22 | – | 4 | 4 | 3 | 5 | – | 3 | – | – | 3 | – | – |
| `crabking` | 50 | 23 | – | 4 | 4 | 4 | 6 | – | 2 | – | – | 3 | – | – |
| `daywalker` | 41 | 11 | – | 2 | 3 | 2 | 2 | – | – | – | 1 | 1 | – | `b51ffca0782e` |
| `daywalker2` | 23 | 15 | – | 4 | 2 | 3 | 2 | – | 2 | – | – | 2 | – | `1cf50130db02` `0d6953090b0d` |
| `deerclops` | 21 | 14 | 1 | 1 | 1 | 1 | 1 | 3 | 3 | 1 | 1 | 1 | – | `4367b6892e33` |
| `dragonfly` | 23 | 17 | – | 3 | 4 | 3 | 4 | – | 1 | 1 | – | 1 | – | `f4478c637f19` `3792139647ca` |
| `eyeofterror` | 28 | 17 | 1 | 3 | 3 | 2 | 2 | 1 | 2 | 1 | 1 | 1 | – | `60befd7286f0` |
| `klaus` | 19 | 14 | – | 2 | 4 | 2 | 2 | – | 2 | – | – | 2 | – | `c3bbd6d6b216` `26ba6c25b660` |
| `leif` | 15 | 13 | 1 | 1 | 2 | 2 | 2 | 1 | 1 | 1 | 1 | 1 | – | `2ef3f570f537` |
| `lordfruitfly` | 10 | 10 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | – | `6fe7bda41ceb` |
| `malbatross` | 29 | 17 | 1 | 1 | 2 | 2 | 3 | 1 | 1 | 1 | 1 | 4 | – | – |
| `minotaur` | 16 | 10 | – | 3 | 3 | 2 | 2 | – | – | – | – | – | – | `9ac69c65c4d2` `f77edde41ea5` |
| `moose` | 11 | 8 | 1 | – | – | 2 | – | 1 | 1 | 1 | 1 | 1 | – | – |
| `mutatedbearger` | 7 | 6 | 1 | 1 | 1 | 1 | 1 | – | 1 | – | – | – | – | `62a1fbcc10a9` |
| `mutateddeerclops` | 8 | 6 | 1 | 1 | 1 | 1 | 1 | – | 1 | – | – | – | – | – |
| `mutatedwarg` | 90 | 50 | 3 | 8 | 6 | 7 | 6 | 4 | 5 | 4 | 3 | 4 | – | `b35dbf8ad061` `fa2b3873713d` |
| `sharkboi` | 29 | 22 | 1 | 2 | 5 | 2 | 2 | 1 | 2 | 1 | 1 | 5 | – | `cf65b59c9ca4` |
| `spiderqueen` | 21 | 15 | 1 | 3 | 2 | 2 | 2 | 1 | 1 | 1 | 1 | 1 | – | `4603af8bf84b` |
| `stalker` | 18 | 16 | 1 | 3 | 5 | 3 | 2 | – | – | – | – | 2 | – | `930a840400cc` `ccca731b9ef5` |
| `stalker_forest` | 12 | 9 | – | 2 | 2 | 2 | 1 | – | – | – | – | 2 | – | `3b84e8ff39f6` |
| `toadstool` | 45 | 13 | 1 | 2 | 1 | 1 | 2 | – | 1 | 1 | 2 | 2 | – | `b3de2dd438a6` |
| `toadstool_dark` | 46 | 4 | – | 1 | – | 2 | 1 | – | – | – | – | – | – | – |
| `worm_boss` | 12 | 9 | – | 2 | 2 | 1 | 1 | – | – | – | – | 3 | – | `953829beb121` |
| `worm_boss_shadow` | 13 | 6 | – | 1 | 2 | 1 | 1 | – | – | – | – | 1 | – | `3f79a8741027` |
| `rocky_boss_shadow` | 19 | 9 | – | 2 | 2 | 2 | 2 | – | – | – | – | 1 | – | – |
| `bat_boss_shadow` | 13 | 7 | – | 1 | 3 | 1 | 1 | – | – | – | – | 1 | – | `4e08290ec8b9` |
| `alterguardian_phase1_lunarrift` | 15 | 13 | 3 | 1 | 1 | 1 | 1 | 1 | 2 | 1 | 1 | 1 | – | `b0246501679c` |
| `wagboss_robot` | 130 | 40 | 1 | 5 | 8 | 4 | 8 | 1 | 2 | 1 | 4 | 6 | – | `56de2003fcc5` |
| `charlie_boss` | 19 | 1 | – | 1 | – | – | – | – | – | – | – | – | – | – |
| `leif_sparse` | 10 | 10 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | – | `9b02c41b6c78` |
| `warg` | 19 | 15 | 1 | 2 | 2 | 2 | 2 | 1 | 1 | 2 | 1 | 1 | – | `6314cd0d16ee` `6cc27f684b3d` |
| `rocky_boss` | 8 | 7 | – | 1 | 2 | 1 | 1 | – | – | – | – | 2 | – | – |
| `bat_boss` | 11 | 7 | – | 2 | 1 | 2 | 1 | – | – | – | – | 1 | – | – |
| `twins` | 29 | 13 | – | 2 | 2 | 3 | 3 | – | 2 | 1 | – | – | – | `8471940333e3` |
| `chess` | 13 | 10 | – | 1 | 2 | 2 | 2 | – | 1 | 1 | – | 1 | – | `f1d3da0469e7` |
| `towers` | 19 | 8 | – | 2 | 1 | 1 | 1 | – | – | 1 | – | 2 | – | `46569727cb85` |
| `champion` | 83 | 17 | 1 | 3 | 7 | 3 | 1 | – | 1 | – | – | 1 | – | – |
| `scion` | 7 | 4 | 1 | – | – | 1 | – | – | – | – | – | – | 2 | – |
| `abomination` | 40 | 8 | – | 2 | 2 | 1 | 3 | – | – | – | – | – | – | – |
| `fuelweaver` | 39 | 19 | 1 | 5 | 5 | 3 | 4 | – | – | 1 | – | – | – | `2c6bce2c03eb` |

## 缺少通过记录的场景 / Gaps by encounter

尚未通过的 104 个组合中，26 个有尝试记录，78 个找不到具名尝试。场景优先读结算行，缺失时查启动配置。6 场无法确定场景，不推测为默认。括号内是尝试次数，含中断、环境不符和重放。
An attempt can end before combat. No record means no named run in this archive. A clear does not prove the natural trigger or reliability.

| 入口 / Encounter | 已试未过 / Attempted | 无具名记录 / Unrecorded | 不适用 / Skipped |
|---|---|---|---|
| `beequeen` | baseline (1) | dusk, rocks, adds | – |
| `crabking` | baseline (1), rocks (1) | dusk, adds | – |
| `daywalker` | baseline (1) | night, rocks | dusk |
| `daywalker2` | baseline (1) | dusk, rocks, adds | – |
| `dragonfly` | baseline (1) | dusk, adds | – |
| `klaus` | baseline (3) | dusk, rocks, adds | – |
| `minotaur` | baseline (1) | night, rocks, adds | dusk, mixed |
| `moose` | – | – | winter, summer, autumn |
| `mutatedbearger` | – | dusk, rocks, adds, mixed | – |
| `mutateddeerclops` | – | dusk, rocks, adds, mixed | – |
| `stalker` | – | night, rocks, adds | dusk |
| `stalker_forest` | baseline (1) | night, rocks, adds | dusk |
| `toadstool` | – | – | dusk |
| `toadstool_dark` | baseline (1), winter (8), mixed (1) | night, rocks, adds | dusk |
| `worm_boss` | baseline (1) | night, rocks, adds | dusk |
| `worm_boss_shadow` | baseline (1) | night, rocks, adds | dusk |
| `rocky_boss_shadow` | baseline (1) | night, rocks, adds | dusk |
| `bat_boss_shadow` | baseline (1) | night, rocks, adds | dusk |
| `charlie_boss` | baseline (1), winter (2), spring (1), summer (2) | night, rocks, adds | dusk, mixed |
| `rocky_boss` | baseline (1) | night, rocks, adds | dusk |
| `bat_boss` | baseline (1) | night, rocks, adds | dusk |
| `twins` | baseline (2) | dusk, adds, mixed | – |
| `chess` | baseline (2) | adds | dusk |
| `towers` | baseline (2) | night, adds | dusk |
| `champion` | – | dusk, rocks, adds | – |
| `scion` | – | winter, summer, autumn, dusk, night, rocks, adds, mixed | – |
| `abomination` | baseline (4) | night, rocks, adds | dusk, mixed |
| `fuelweaver` | – | night, adds | dusk, mixed |

[中文作战手册与前置](../../BOSS_COMBAT.md) · [战报](../boss_trials.md) · [原始记录](trials.txt)

复核配置编号用 `python3 playtest/boss_report.py --seasons docs/reports/boss-20261217/*.jsonl`。
