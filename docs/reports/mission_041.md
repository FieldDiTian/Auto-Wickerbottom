# E02 任务层的节点格式与接入 / Mission layer（0.4.1）

2026-12-16 · 对应 [计划单 E02](../../DEVELOPMENT_PLAN.md#endgame)（G01 收窄）· 只做单条主线的顺序推进，不做 A、B、C 之间的调度。

## 节点格式

`robot/mission.lua` 从 `robot/guide_index.lua` 生成节点，每条主线一份有序列表（月线 107 项、暗影线 93 项，均含子项）。

| 字段 | 来源 | 说明 |
| --- | --- | --- |
| `id` | 索引 | 稳定 ID，如 `celestial_C073` |
| `parent`、`prereq` | 索引的父节点字段 | 按树的先序排列：父节点后紧跟子节点（C105 跟在 C024 后，不落到终点之后）。同一父节点下按编号依次前置，第一个子节点沿用父节点的前置 |
| `materials` | 索引的需求字段 | `Mission.Targets` 只取写明数量的项；未写数量（`false`）不产生缺口；可复用工具按 1 件；`choice_*` 取第一个备选 |
| `done` | `Mission.Overlay` | 只读原版持久状态（`TheWorld.components.X:Call()`）或世界事件。读不到（如在另一分片）返回“不可读”，不猜测 |
| `skill`、`retry`、`commit` | `Mission.Overlay` | 负责的技能、失败后的重试方式、是否需要 [E01 承诺窗口](commitment_041.md)。未填写为 `unassigned` / `replan` / `false` |

本版填写的判据：`celestial_C073` 天体英雄（`moonstormmanager:GetCelestialChampionsKilled() ≥ 1`）、`celestial_C104` 天体后裔（`wagboss_tracker:IsWagbossDefeated()`）、`shadow_S094` 暗影憎恶（世界事件 `ms_defeated_shrouden`，观察到时记录天数并存档）。三者都需要承诺窗口。其余节点的判据由 E08 补齐。

## 当前阶段

`Mission.Stage` 先找最后一个判据已满足的节点，它之前的全部视为完成（已通关的存档可跳过前置，但不算奶奶自主首通）。之后第一个可执行节点（任务，或自带材料的分组）就是当前阶段：

- 判据未满足：`active`，交出本阶段材料；
- 没有判据：`unverified`，阻塞本线，不交材料，不以“动作已提交”代替完成；
- 判据读不到：`unreadable`；
- 终点已完成：`archived`，换下一条线（先月线后暗影线）。

因为目前只有三个判据，真实世界里月线停在 C001 的 `unverified`，不会因此改变奶奶现有的行为；E08 补齐判据后才会实际推进。

## 接入

- `wicker_mission.Update` 每帧在仲裁前运行，把阶段发布到 `wicker_survivor.missionStage`（不存档），世界事件回执存入 `missionEvents`。
- `robot/goals`：`Goals.Stock` 先看本阶段缺口，有缺口时返回来源为 `mission` 的请求（数量取本阶段与本地目标中较大者）；缺口补齐即停止。`Scope` 带上阶段 ID，换阶段触发重新规划。
- `robot/tasks.RankTier`：来源为 `mission` 的工作至少排在 2.5 层，高于家务（1–2 层），低于生存需求、危险与附魔书指令（3 层以上）。这是计划单指定的来源优先级，不是评分加成。
- `wicker_stock:target` 与 `wicker_decision` 的资源层级判断把本阶段数量当作目标，于是 HTN/GOAP 只收到当前阶段的材料缺口。
- `robot/planning` 在计算规划范围前把承诺与阶段带到观测表上，保证与 `robot/schedule` 用存活组件算出的范围一致（同时修正了 E01 承诺键只在一侧出现的问题）。

## 用例

`playtest/unit/mission_layer.lua`：节点数与树序、材料与缺口、`unverified` 阻塞、夹具判据逐阶段推进、后段完成覆盖前段、不可读、`mission` 请求与本地目标、规划范围随阶段变化、排序层级。

## 已知限制

`ms_defeated_shrouden` 只在发生的分片上被记录；跨分片的胜利进度由 P28 处理。
