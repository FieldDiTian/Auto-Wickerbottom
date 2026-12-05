# 奶奶的后台训练场 / Headless training worlds

在项目根目录运行。macOS 需要安装 Steam 版《饥荒联机版》。首次下载存档需要联网，训练使用本机的离线专用服务器。地面和洞穴各运行一个无画面的进程，可用多个隔离集群并行训练。

Run these commands from the project root on a Mac with the Steam edition of DST installed. Fetching the saves requires internet access. Training runs locally with one offline, headless dedicated process per shard and supports concurrent worlds in separate clusters.

```sh
python3 playtest/train.py fetch
python3 playtest/train.py start
python3 playtest/train.py status
python3 playtest/train.py stop
```

默认依次训练春、夏、冬，每个世界 10 分钟。启动命令会立即返回，可以关闭终端。再次启动会从各世界上次成功保存的进度继续。要只训练冬季 30 分钟，请运行 `python3 playtest/train.py start winter --minutes 30`。停止时会先保存当前世界的两个分片。

By default the trainer runs spring, summer and winter for 10 minutes each. The start command returns immediately, and the terminal can be closed. The next run resumes each world’s last successful checkpoint. Use `python3 playtest/train.py start winter --minutes 30` to run winter alone. Stopping saves both shards of the current world.

### 长时和并行测试 / Accelerated parallel trials

以下命令让三个存档同时连续运行 10 个完整游戏日。地面和洞穴各自使用游戏的模拟倍速，角色经过每一帧的原版动作和伤害判定。一次使用六个专用服进程。

This command runs the three worlds simultaneously for ten game days each with six dedicated processes. Both shards use DST’s simulation time scale. The resident goes through the native actions, hunger, weather and damage on that timeline.

```sh
python3 playtest/train.py start --parallel 3 --speed 8 --days 10 --trial
python3 playtest/train.py status
python3 playtest/train.py report
```

`--days` 从角色出现后开始累计模拟秒数，`--minutes` 按现实时间计时，两者择一。`--trial` 将测试结果保存在本轮目录，下一轮仍可从原起点出发。每个世界各自保存经验。普通训练只在结束时观察到存活角色才更新续训起点。每轮冻结一份模组，供所有副本共用。

Choose `--days` for simulated time after the resident appears or `--minutes` for wall time. Trial mode saves the full run separately. The workers use the same frozen mod and keep their experience in each world. An ordinary run promotes the checkpoint when the final sample includes a living resident.

`report` 统计实际倍速、三个世界共同运行的时间段、原版死亡事件、复活后是否再次观察到存活角色，以及原存档是否触发重置。行动记录中的一次装备成功只说明该动作执行成功。世界模拟达到目标天数后，请同时查看角色生存记录。可以在命令末尾加 `--run 运行目录` 查看以前的报告。

The report measures speed against the host clock, finds the interval when all shards overlapped, and records native deaths, subsequent living samples and world resets. A successful equip receipt counts the individual action. Check survival alongside elapsed simulation time. Append `--run RUN_DIRECTORY` to inspect an earlier run.

按游戏日测试时，报告中的 `continuous_survival` 给每个世界单独判定。奶奶第一条命连续达到目标、结束时存活、两个分片都保存成功，才记为 `passed`。死亡或世界重置记为 `failed`。仍在运行或证据不足记为 `incomplete`。随身暖石的 `stone_guid` 和 `stone_durability` 可用于核对维修前后是否为同一块石头，耐久取值为 0 到 1。

For day-based trials, each world gets a `continuous_survival` verdict. A pass requires the first life to reach the target, a living resident at the end and verified saves on both shards. Death or a world reset fails the trial. A shorter observation or missing evidence is incomplete. Samples identify the carried thermal stone by `stone_guid` and record its remaining durability from 0 to 1 in `stone_durability`.

默认保留存档的团灭重置规则。要在团灭后继续观察鬼魂和服务器，可加 `--keep-world`，它只在训练副本中关闭团灭重建倒计时。生命、饥饿、理智、伤害与复活仍按游戏处理。`--repeat 运行目录` 使用指定轮次的起始快照与模组版本，自动进入独立试验模式，适合换倍速做对照。若只需对照首次死亡，可加 `--until-death`，每个副本观察到鬼魂后单独存档退出，其余副本继续。

The original wipe settings apply by default. For a server soak that continues after a party wipe, add `--keep-world` to disable the all-dead reset timer in the working copy. The game still handles health, hunger, sanity, damage and resurrection. Use `--repeat RUN_DIRECTORY` to replay the same starting save and mod in trial mode at a different speed. Add `--until-death` to save each trial at its first observed ghost while the other trials continue.

| 存档 / World | 起点 / Starting day | 作者 / Source |
| --- | --- | --- |
| `spring` | 春季第 177 天 / Spring, day 177 | [zhufree · Cluster_7](https://github.com/zhufree/DST-save-game/tree/0e7c4c932627ab05e81894f66f9dbbe16705c459/Cluster_7) |
| `summer` | 夏季第 130 天 / Summer, day 130 | [QiaoKes · Cluster_1](https://github.com/QiaoKes/dont-starve/tree/880d0bfd4e99bca43ca53c9bb9a86a00a5e5c706/DoNotStarveTogether/DoNotStarveTogether/Cluster_1) |
| `winter` | 冬季第 233 天 / Winter, day 233 | [shulingWarm](https://github.com/shulingWarm/dont_starve_save/tree/65351a7c4ce4525d9c606873021ef0ba3fb08661) |

每个世界保留对应版本的地面和洞穴、同一代世界快照、原有地形和世界设置。只导入世界数据，专用服只启用奶奶模组。原作者使用的第三方模组物件可能缺失，具体名称可在分片日志中搜索 `Can't find prefab`。初次进入时，奶奶在已有建筑集中的位置出生。之后按模组的正式决策行动。每个世界分别保存奶奶的状态、行动历史，以及当前学习组件对任务和路线的估计。

The import retains both shards, their matching snapshots, terrain and world settings. It imports world data and enables only the Wickerbottom mod. Objects supplied by the authors’ other mods can be missing. Search the shard logs for `Can't find prefab` to identify them. On first entry, Wickerbottom starts near a cluster of existing structures. Her normal controller takes over there. Each world saves her state, action history and learned task and route estimates independently.

- `training/worlds/` 存放校验过的起始存档。 / Verified starting saves.
- `training/runs/` 存放每轮的工作副本、分片日志和采样。 / Per-run working copies, shard logs and samples.
- `samples.jsonl` 每 5 个模拟秒记录分片、连接数和经验更新次数。奶奶所在分片另记任务、生命、体温、昼夜、光照、手部与头部装备，以及随身暖石温度。 / Each shard reports client and experience update counts every five simulation seconds. Her shard also records her task, health, body temperature, clock phase, light exposure, equipped hand and head items, and the temperature of a carried thermal stone.
- `result.json` 记录两个分片读入与保存的快照编号。 / Snapshot generations loaded and saved for both shards.
