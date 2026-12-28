# 自主维克巴顿 · 文档 / Autonomous Wickerbottom docs

[安装与首次召唤 / Quick start](../README.md#install) · [工坊更新记录 / Workshop changes](https://steamcommunity.com/sharedfiles/filedetails/changelog/3850506692)

## 玩家 / Players

| 想做什么 / Task | 从这里开始 / Start here |
| --- | --- |
| 召唤、定家或重新召唤 / Summon, set home or resummon | [配方 / Recipes](../README.md#summon) · [遣散与恢复 / Dismissal and recovery](GUIDE.md#dismiss) |
| 指挥奶奶 / Give orders | [轮盘 / Wheel](GUIDE.md#controls) · [各项指令 / Actions](GUIDE.md#actions) · [排队与撤回 / Queue and cancel](GUIDE.md#queue) |
| 做饭、读书和收纳 / Cook, read and store items | [菜单和配料 / Recipes](GUIDE.md#cooking) · [定点读书 / Reading](GUIDE.md#reading) · [背包 / Inventory](GUIDE.md#inventory) |
| 看懂她在做什么 / Understand her behavior | [避险 / Safety](BEHAVIOR.md#safety) · [采荧光果和换肥 / Bulbs and manure](BEHAVIOR.md#trips) · [日常家务 / Chores](BEHAVIOR.md#chores) |
| 战斗与驻守 / Combat and tile defense | [战斗菜单 / Combat menu](GUIDE.md#actions) · [她怎么打 / How she fights](BEHAVIOR.md#gear) · [战斗设计与实测 / Combat design and trials](COMBAT_DESIGN.md) |
| 排查异常 / Investigate a problem | [在游戏内标记 / Mark an issue](../README.md#feedback) · [按编号查记录 / Read the trace](../playtest/README.md#decision-trace) |

## 开发与复测 / Development and testing

- [开发任务单与交接 / Development plan and handoff](../DEVELOPMENT_PLAN.md) 后续开发从第一个未完成项继续。
- [逐文件决策归属 / Ownership](reports/decision_ownership_040.md) · [同任务改选 / Fixed-task review](reports/methods_040.md) · [前次复核 / Prior review](reports/ownership_results_040.md) · [历史复验 / Earlier checks](reports/acceptance_040.md) · [逐项对照 / Coverage](reports/requirements_matrix.md) · [原发布报告 / Previous report](reports/migration_040.md) · [更新说明 / Release notes](../release/notes-0.4.0.txt)

- [决策流程图 / Decision diagrams](ROBOT_LOGIC.md) 从感知、排序到原版动作和结果确认。Follow one decision through sensing, ranking, execution and confirmation.
- [战斗设计 / Combat design](COMBAT_DESIGN.md) 怪物档案的帧数据、单挑和群战的打法、姿态与讨伐，以及每轮实测。Frame data, duel and group tactics, stances, hunts and trial results.
- [42 场打法和阶段成果 / Solo boss progress](reports/boss_progress_20261217.md) · [出发清单 / Loadouts](reports/boss_packing.md)
- [奶奶单人 Boss 手册 / Solo boss manual](BOSS_COMBAT.md) · [实战分析 / Battle reports](reports/boss_trials.md) · [各场景覆盖 / Coverage](reports/boss-20261217/coverage.md) · [逐场结果 / Trial index](reports/boss-20261217/index.md)
- [架构与数据归属 / Architecture](ARCHITECTURE.md) 查[模块职责](ARCHITECTURE.md#layers)、[指令抢占](ARCHITECTURE.md#arbitration)、[存档](ARCHITECTURE.md#saves)和[扩展方法](ARCHITECTURE.md#extend)。Find the owner of a decision, order, save record or new task.
- [外部顾问接口 / Adviser interface](design/AGENT_INTERFACE.md) 给大模型或脚本的只读简报、有限建议和信箱传输，默认关闭。The read-only brief, bounded advice and mailbox transport for an outside model or script; off by default.
- [测试手册 / Test guide](../playtest/README.md) 覆盖[离线单测 / unit tests](../playtest/README.md#unit)、[实机场景 / scenarios](../playtest/README.md#scenarios)和[生存试验 / survival runs](../playtest/README.md#trials)。
- [打包与校验 / Release checklist](../release/README.md) · [模组说明 / Workshop text](../release/workshop-description.txt) · [素材来源 / Asset notices](../ASSET-NOTICES.md)

## 历史报告 / Historical reports

每份报告记录当时的代码、存档和测试条件。当前行为见[行为说明](BEHAVIOR.md)。Each report describes the build and save used in that run. See [Behavior](BEHAVIOR.md) for current rules.

| 报告 / Report | 记录内容 / Coverage |
| --- | --- |
| [架构复测 / Architecture audit](reports/ARCHITECTURE_AUDIT.md) | 以 0.3.20 为基线，复现读档、队列和物资预留问题。Reload, queue and reservation failures against 0.3.20. |
| [生存试验 / Survival trials](reports/SURVIVAL_TRIALS.md) | 2026-12-09 起各轮生存试验的存活时间、死因和中断记录，随 E05 持续更新。Survival times, deaths and stalled tasks from the December 9 saves onward, updated with each E05 round. |

<a id="layout"></a>
## 目录怎么分 / Project layout

| 目录 / Path | 用途 / Purpose |
| --- | --- |
| [autonomous_wickerbottom/](../autonomous_wickerbottom/) | 模组脚本、界面、美术和动画。Mod runtime, UI and art. |
| [docs/](./) | 操作手册、行为规则、[架构图](images/decision-logic.png)和历史报告。Player guides, behavior, diagrams and reports. |
| [playtest/](../playtest/) | [单元测试](../playtest/unit/)、[场景](../playtest/fixtures/)和[离线试验](../playtest/training/)。Tests, scenarios and offline experiments. |
| [tools/](../tools/) · [release/](../release/) | 构建脚本、工坊说明与配图。Build scripts, Workshop text and gallery. |
| `training/` · `evidence/` · `dist/` | 本机存档与试验、验证记录、打包产物。Local saves and runs, evidence and builds. |
