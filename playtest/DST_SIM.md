# 原版无画面单步环境 / Native headless stepping

在项目根目录运行。仅使用 DST-Test、独立 UGC 和临时分片存档，默认 wild-dev，停机后丢弃。每个分片独占一个游戏端口。没有加载机器人模组。

Run from the project root on macOS with the isolated DST-Test installation and the local wild-dev snapshot. Each shard owns a private save, UGC directory and game port. No bot mods are loaded. A cold reset discards the temporary copy.

```sh
python3 -B playtest/dst_bench.py --speeds 64 128 256 128 64
python3 -B playtest/dst_bench.py --workers 2 --speeds 128 256 128 --count 1800
python3 -B playtest/dst_vector_check.py
python3 -B playtest/dst_parity.py
```

```python
# PYTHONPATH=playtest
from dst_env import VectorEnv

with VectorEnv(2, speed=128) as sim:
    obs = [e.state for e in sim.envs]
    for i in range(1000):
        actions = [2, 6] if i % 90 < 45 else [6, 2]
        obs = sim.step(actions, ticks=1)
        for j, state in enumerate(obs):
            if state["done"]:
                obs[j] = sim.envs[j].reset()
```


## Gymnasium 单步训练接口 / Gymnasium training API

在包根目录激活 Python 环境，安装可选的 Gymnasium 后，使用以下命令。训练接口只依赖 NumPy 与 Gymnasium，PyTorch 用于神经网络基准。

Activate the Python environment in the extracted directory. The training adapter needs NumPy and Gymnasium. PyTorch is only needed for the neural benchmark.

```sh
python -m pip install numpy==1.26.4 gymnasium==1.1.1 orjson==3.11.5
export PYTHONPATH="$PWD/playtest"
python -B playtest/dst_gym_check.py latency
python -B playtest/dst_gym_check.py vector
```

```python
import numpy as np
from dst_gym import DSTEnv

with DSTEnv(horizon=12000, extra_actions=("eat:petals", "craft:torch")) as env:
    obs, info = env.reset(seed=41)
    for _ in range(12000):
        action = env.np_random.choice(np.flatnonzero(info["action_mask"]))
        obs, reward, terminated, truncated, info = env.step(action)
        if terminated or truncated:
            break
```

每步推进一个原版 tick。136 维浮点观测包含部分状态，完整接口观测可从 env.native.state 读取。基础动作 0 继续、1 停止、2–9 八向跑动、10–33 采集或拾取当前观测的 24 个目标。额外动作从 34 起按配置排序。目标索引每帧重排。掩码只作提示，引擎判定实际成功。等待动作完成时只提交继续。默认奖励为背包物品总数增量减去死亡惩罚 1，用 reward=函数 替换。函数接收上一帧原始状态、实际提交的动作、本帧原始状态。请勿修改这两个状态。seed 控制 Python 采样，原版游戏仍有随机性。

One step advances one native tick. The 136 floats are selected features. For the underlying observation use env.native.state. Actions 0 and 1 are continue and stop, 2–9 are eight directions, 10–33 request a gather or pickup from the current target list. Extra commands start at 34. Target indices can change every tick. Masks are hints. Pending actions force continue. The default reward is the change in total inventory count minus one on death. Supply reward=callable to compute a task-specific reward from previous raw state, submitted command and next raw state. Treat states as read-only. Seeding controls Python sampling only.

```python
from contextlib import closing
from dst_gym import DSTVector

with closing(DSTVector(2, loaders=4, prefetch=2)) as env:
    rows, info = env.reset()
    for _ in range(12000):
        rows, rewards, died, cut, info = env.step([0, 0])
        train_on = ~info["is_reset"]
```

DSTVector 使用 NEXT_STEP 自动重置。死亡或时间上限所在帧保留终态，下一步该行只返回新回合初始观测，训练时排除 is_reset 为真的行。reset(options={"reset_mask": [True, False]}) 只重置第一行。跨进程异步采样时可直接使用 dst_async.AsyncWorlds 减少等待。

The vector API retains terminal observations and resets finished rows on the next call. Exclude reset-only rows from replay. A boolean reset_mask restarts selected worlds while preserving others. For asynchronous collection without a per-batch barrier use dst_async.AsyncWorlds.


集成验证 / Integration checks in evidence/dst-sim/gym-development include the Gymnasium checker, a 300-step truncation test, natural death with two independent resets, 9,296 neural transitions through death and a 7,200-step latency run from the extracted package. Gymnasium warns about unbounded float ranges. The reset-only observation is excluded from the vector transition count.

## 跨设备对照 / Cross-device benchmark

[独立包说明 / Portable instructions](DST_PORTABLE.md)。dst_pack.py 仅选择 wild-dev 的地表与洞穴文件、两份照明脚本和仿真依赖。可附加本机基准结果。Linux 和 WSL 2 需自备独立服务器。仅验证了 Linux 目录、文件和 FIFO 隔离逻辑。Mac 解压版 7,200 步均值 359.48 µs，中位数 281.10 µs，P95 为 469.83 µs。单世界小型网络训练 CPU 2,459 步/秒，MPS 984 步/秒。每项一轮。

The extracted kit passed the clock, interaction, inference and timed trials on macOS. The Mac reference and staging checks are under evidence/dst-sim/portable-development. The final archive uses the same tested code and snapshot, plus documentation and reference measurements. Linux and CUDA still need native execution.

```sh
python3 -B playtest/dst_pack.py DST-benchmark.zip --reference evidence/dst-sim/portable-development/mac
```

## 神经网络训练基准 / Neural training benchmark

在本机项目目录运行。NumPy 1.26.4 和 PyTorch 2.8.0 仅装在项目的 training/dst-sim/neural，orjson 位于 training/dst-sim/lib。原版环境本身不依赖神经网络包。

Run the following from the project root on this Mac. Project-local dependencies are NumPy 1.26.4 and PyTorch 2.8.0. These packages are optional for the native environment.

```sh
export PYTHONPATH=training/dst-sim/neural:training/dst-sim/lib
python3 -B playtest/dst_neural_check.py --workers 1 --verify
python3 -B playtest/dst_neural_check.py --workers 1 --inference torch
python3 -B playtest/dst_neural_check.py --workers 1 --device mps
python3 -B playtest/dst_neural_check.py --workers 1
python3 -B playtest/dst_neural_check.py --workers 17
python3 -B playtest/dst_neural_check.py --workers 9 --paired --steps 8800
```

dst_tensor.encode 把完整观测投影为 136 个 float32 特征与 34 个布尔动作标志。包括人物状态、时间、部分背包计数和最多 24 个附近实体，实体种类用确定性数值标识，可能碰撞。场景目标使用原始顺序，实际交互仍由引擎判断。动作包含继续、停止、八向移动与 24 个采集或拾取请求。等待未完成的交互时只允许继续，这些帧仍进行推理并计入样本。

The sample encoder uses 136 float32 features and 34 action flags. It includes selected inventory counts, vitals, time, and up to 24 nearby entities in native order. Name features can collide. Native rules decide if an interaction succeeds. This workload uses continue, stop, eight movement directions and gathering or pickup requests. Pending interactions restrict actions to continue, with inference and training still performed on those ticks.

网络为 136 → 64 → 34，隐藏层 ReLU。用背包数量变化和死亡惩罚作为奖励，探索率 15%。每个原版 tick 产生一条样本，按到达顺序每 256 条用 Adam 做一次梯度更新，最后的不足批也更新。每 16 次更新同步目标网络。计时包括动作选择、观测编码、原版世界推进、梯度计算和参数更新。含启动速度另计私有服务器启动和关服，不含 Python 导入和创建网络。每项配置一次，初始世界相同，轨迹随游戏和调度变化。此处测吞吐，未评价策略质量，也不保存策略。

The 136 → 64 → 34 ReLU network uses a one-step Q target, 15% exploration, inventory count changes and a terminal penalty. Each transition enters one update. Adam processes batches of 256 with a final partial batch. Target weights refresh every 16 updates. Loop timing includes inference, observation encoding, native steps and backpropagation. Inclusive rates add server startup and shutdown, excluding Python imports and model construction. These are single runs on a shared starting snapshot. Trajectories vary. The benchmark measures throughput and discards weights. It does not evaluate policy quality.

| 配置 / Setup | 样本 / Samples | 梯度更新 / Updates | 训练 steps/s | 含启动退出 / Inclusive steps/s |
| --- | ---: | ---: | ---: | ---: |
| 1 × CPU PyTorch | 6,000 | 24 | 2,256 | 499 |
| 1 × Apple MPS | 6,000 | 24 | 826 | 356 |
| 1 × CPU NumPy + PyTorch | 6,000 | 24 | 2,325 | 504 |
| 17 × CPU NumPy + PyTorch | 102,000 | 399 | 14,636 | 2,614 |
| 9 对 / pairs CPU NumPy + PyTorch | 79,200 | 310 | 5,513 | 1,826 |

CPU 快速路径通过 NumPy 直接读取 PyTorch 的同一份参数。独立复核中，6,000 个观测的贪心动作与 PyTorch 一致。MPS 结果只适用于本机这个小网络。CUDA 选项只控制学习器，Linux x86-64 启动器未在真实服务端验证。原始记录位于 evidence/dst-sim/neural-*-v8.jsonl。

CPU inference uses NumPy views of the live PyTorch weights. An independent 6,000-observation check matched PyTorch greedy actions on every frame. MPS results apply to this small workload on this Mac. The CUDA flag affects the learner only. The Linux x86-64 path has not run on a real server yet. Evidence is in evidence/dst-sim/neural-*-v8.jsonl.

## 双分片时钟观测 / Linked clock observations

完整观测与 peer 都提供三个字段。phase 表示角色所在环境的本地阶段，洞穴中可持续为 night。clockphase 读取各分片自身收到的昼夜阶段，地表为 phase，洞穴为 cavephase。time 为原版当天已过比例。判断实际照明仍要看 lit。切换洞口后，顶层字段跟随角色所在分片，peer 始终来自另一端。

Full observations and the peer clock expose phase, clockphase and time. The cave's local phase can stay at night while its cavephase tracks the surface cycle. clockphase preserves the phase reported locally on each side. time is the native fraction of the day. Use lit for the actor's actual illumination. These fields follow the actor across portals.

```sh
export PYTHONPATH=training/dst-sim/lib
python3 -B playtest/dst_link_check.py --speed 128
python3 -B playtest/dst_link_check.py --speed 512
python3 -B playtest/dst_phase_scale.py --workers 17
python3 -B playtest/dst_phase_scale.py --workers 9 --paired
python3 -B playtest/dst_migration_check.py
```

首个测试在同一局自然采集并制作火把，过夜后再观察 90 帧。比较使用地表帧号，洞穴相差帧数按黄昏、夜晚、次日白天排列。时钟偏差按当天比例之差取跨午夜的较短距离，再按标准一天 14,400 帧换算。常速对照只运行到黄昏后，两端同在 3234 帧收到通知。128 倍上限下洞穴分别落后 3、2、2 帧。512 倍上限下为 0、0、1 帧，但该轮地表黄昏本身晚一帧。保留 128 倍上限和八帧缓冲。预留四帧的试验中，一组双分片入夜也出现一帧额外延迟。

The interaction test follows the player through dawn plus 90 ticks. Cave delays relative to the surface are listed in order of dusk, night and the next day. Skew uses the shortest circular difference between normalized times, scaled to the default 14,400 ticks per day. In the normal-speed reference both sides reported dusk at surface tick 3234. The 128× ceiling produced delays of 3, 2 and 2 ticks. The 512× run produced 0, 0 and 1 tick, but surface dusk itself arrived a tick late. These are individual runs. The default stays at 128× with the eight-tick reserve.

每个活跃世界连续移动 8,800 步，每次获取完整观测。17 个地表和 9 个双分片地表都在第 3234、8634 帧进入黄昏与夜晚。九个洞穴的对应延迟为 0–3 帧与 1–4 帧。最大时钟差约 3.98 帧。这里统计仿真采样，未计入策略训练。使用同一开发快照，并非不同种子。

All 26 surface processes in the two sweeps reported dusk and night at 3234 and 8634. Cave notifications lagged by 0–3 ticks and 1–4 ticks respectively, with peak normalized time skew equivalent to 3.98 ticks. Each worker stepped 8,800 times from the same development snapshot. These are sampling rates without policy updates.

| 配置 / Configuration | 步数 / Steps | 热态 / Warm steps/s | 含启动和退出 / Inclusive steps/s |
| --- | ---: | ---: | ---: |
| 17 地表 / Surface | 149,600 | 19,392 | 3,907 |
| 9 双分片 / Linked pairs | 79,200 | 7,439 | 2,035 |

记录 / Evidence in evidence/dst-sim includes normal-v7.jsonl, linked128-v7.jsonl, linked512-v7.jsonl, phase17-v7.jsonl, phase9-v7.jsonl and migration_check-v7.jsonl.

## 昼夜时序与预加载 / Phase timing and prefetch

**本节取代上文旧版固定倍率的使用建议。** 在 wild-dev 存档中，时钟已推进至首日中段。128 倍固定加速会导致原版时钟已进入黄昏但游戏逻辑仍处于白天。先前的移动和训练吞吐量保留为历史记录，不能代表纠正时序后的速度。现在 speed 是倍率上限。每个原生 tick 读取游戏时钟，在切换前降低倍率，留出八帧缓冲。游戏照常触发昼夜变化。多 tick 请求也逐帧控速。

**This section supersedes earlier fixed-speed recommendations.** The snapshot starts partway through day one. With a fixed high time scale, the native clock could advance to dusk before gameplay received the phase event. The requested speed now sets a ceiling. The wrapper checks the original clock each tick and reduces time scale near transitions, including within multi-tick actions. It does not set the phase or synthesize events. Prior throughput measurements predate this correction.

```sh
export PYTHONPATH=training/dst-sim/lib
python3 -B playtest/dst_clock_check.py --speed 1
python3 -B playtest/dst_clock_check.py --speed 128
python3 -B playtest/dst_clock_check.py --speed 512
python3 -B playtest/dst_clock_check.py --paired
python3 -B playtest/dst_actions_check.py --cycle
python3 -B playtest/dst_bench.py --count 7200 --speeds 128
for n in 0 3
do
  python3 -B playtest/dst_train_check.py --workers 1 --episodes 6 --steps 18000 --loaders 4 --prefetch "$n"
done
```

常速对照在 tick 3233 进入黄昏，3234 反映到世界状态。修正后的地表 128、512 和双分片地表 128 观测到相同的一帧延迟。三轮加速测试的入夜延迟也均为一帧。常速对照止于黄昏。没有验证所有世界、联网事件或洞穴端同步延迟。切换前的余量是实测参数。

At normal speed the clock entered dusk at tick 3233 and gameplay reflected it at 3234. The adjusted 128× and 512× surface tests and the surface side of a linked 128× run matched that lag. Their nightfall lag was also one tick. The normal-speed reference stops at dusk. The margin is empirical. This check does not cover every seed, network event or cave-side synchronization.

AsyncWorlds(1, loaders=4, prefetch=3, episode_limit=6) 同时最多占用四份私有世界。只有一个世界收动作。其他世界加载后阻塞在首个观测，切换时不跳过任何游戏帧。episode_limit 为所有工作进程共享的总回合数，包含首次启动，连续训练可省略。预加载默认关闭。活跃和备用世界共用隔离端口，地表最多 19 份，双分片最多 9 份。预加载消耗额外内存和 CPU，启动未完成时仍需等候。

One active worker with three spares uses up to four private worlds. Each spare stops at its first observation. A reset exchanges the finished world for a fresh one while background loaders recycle retired processes. The optional episode_limit counts initial launches across all workers and avoids extra starts at the end of a finite job. Prefetch defaults to zero. Active worlds and spares share the 19-port budget. Reserve worlds use memory and CPU. A reset still waits when none is ready.


地表单步 7,200 帧平均 357.26 µs，中位数 279.90 µs，P95 为 458.75 µs。包含黄昏切换。另一次从快照开始，采集、制作、装备火把、过夜至次日白天，10,427 步耗时 4.33 秒。两组均使用完整观测。以下其他章节中的速度均为早期版本测量。

The 7,200-step movement test crossed dusk at 2,799 steps/s. A separate interaction run reached the next morning with 125 HP and a torch at 20% fuel after 10,427 steps in 4.33 seconds. Both used full observations. Performance figures in subsequent sections are historical.

同一时序修正版，一个活跃世界每帧更新一次导航 Q 表，各跑六局自然死亡。每种配置跑一次，死亡时间有随机差异。重置等待为请求到获得首个观测的时间，不含提前加载。端到端计入首次启动、重置和退出。

Each setting ran six surface episodes with a tabular navigation update per tick. Native deaths varied slightly. Reset wait measures only the interval from the reset request to the initial observation. End-to-end rates include first launch, resets and shutdown.

| 备用世界 / Spares | 更新次数 / Updates | 五次等待合计 / Reset wait | 首帧后 / Streaming updates/s | 端到端 / Inclusive updates/s |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 56,292 | 46.219 s | 822 | 724 |
| 3 | 55,916 | 0.207 ms | 2,490 | 1,699 |

原始记录 / Evidence in evidence/dst-sim includes normal-v6.jsonl, guard128-v6.jsonl, guard512-v6.jsonl, pairedguard-v6.jsonl, finalcycle-v6.jsonl, finalbench-v6.jsonl, finaltrain0-v6.jsonl and finaltrain3-v6.jsonl.

## 接口 / Interface

- 每步默认 1 个原生 tick，约 1/30 游戏秒。可选 1–300 tick，动作只提交一次。Lua 在决策边界阻塞等动作，Python 校验前后 tick 和序号。可用 send 和 recv 分离提交和接收。
- One step submits a single action and advances 1–300 native ticks. The server waits at each observation until the policy supplies an action. The wrapper rejects tick or sequence gaps. Separate send and recv support asynchronous collection.
- 0 继续，1 停止移动，2–9 沿 0° 至 315° 每隔 45° 跑动，10–33 尝试采集或拾取上个观测中第 1–24 个目标。动作提交不代表成功，检查 seq、receipt 和 inventory。
- 0 continues, 1 stops locomotion, 2–9 run in 45° increments starting at 0°, and 10–33 request PICK or PICKUP on nearby[action-10]. Track seq, receipt and inventory until the native action resolves. Each nearby row contains prefab, relative x, relative z and a hint (0 other, 1 pick, 2 pickup). The native picker checks validity. Target indices change across frames.
- done 表示死亡，奖励由具体训练任务计算。full=False 仅供移动与时延对照，没有采集动作或附近实体、背包观测。
- Death ends the episode. Rewards are task-specific. Compact mode omits inventory, nearby entities and gathering. Timings include Python communication and observation decoding. They exclude policy computation, startup and cold reset. The private shard redirects server_log.txt to the null device. Python retains a bounded diagnostic tail and decodes the stdout pipe.
- 默认仅地表，双分片用 paired=True。两个模式单独计时。常速复跑本身有数值波动，差分脚本报告逐帧差异。脚本检查原版采集结果，不能证明全游戏逐帧一致。
- Surface-only and paired runs are measured separately. The parity check measures drift against one repeated normal-speed trajectory and verifies a real inventory change. It does not certify universal equivalence.

## 双分片 / Linked shards

```python
# PYTHONPATH=playtest
from dst_env import Environment

with Environment(paired=True, shard="Master") as env:
    observation = env.step("craft:torch")
    # A fresh player lacks the ingredients.
    assert observation["receipt"] == "invalid"
    print(observation["tick"], observation["peer"]["tick"])
```

双分片模式启用原版分片连接。每对占用两个隔离端口，最多 9 对。单个角色的起始分片由 shard 指定，可选 Master 或 Caves。另一个分片也推进，原版进程的初始 tick 可不同。每步检查两端原生分片连接、各自推进量及序号。支持通过已打开的洞口迁移。洞穴直接出生没有地表带来的装备。

Paired mode connects two native shards using two isolated game ports per pair, up to nine pairs. Choose the actor's starting shard with Master or Caves. The peer advances by the same number of ticks. Initial tick numbers can differ. Both workers check their native link and Python checks both tick deltas and sequence counters. Starting in a cave does not simulate a prior trip through a portal. An actor may travel through an open portal.

动作使用当前观测里的目标下标，示例为 scene:0:PICK、scene:5:CHOP、eat:petals、craft:axe、equip:torch。场景动作下标从 0 开始，字符串只接受白名单，不能传入 Lua。物品按背包槽位升序查找。制作支持原版已知且无需摆放的配方。材料不足时接口在提交前拒绝。每个非移动请求更新 seq，receipt 只代表最近一次请求。用 0 等待，结合 inventory 与 hand 核对结果。

Scene actions use zero-based indices from the latest nearby array. The wrapper accepts PICK, PICKUP, CHOP, DIG, MINE and HAMMER through the native action picker. PICK, PICKUP, CHOP and the separate MIGRATE path have integration evidence here. Inventory requests use the first matching usable slot. Crafting is limited to known, non-placeable recipes. Missing ingredients fail before submission. Send 0 while waiting for a pending receipt and confirm the resulting inventory and hand. A CHOP receipt covers one action, not the whole tree.

```sh
python3 -B playtest/dst_shards_check.py --shard Master
python3 -B playtest/dst_shards_check.py --shard Caves
python3 -B playtest/dst_actions_check.py --paired
python3 -B playtest/dst_train_check.py --workers 9 --loaders 3 --paired
python3 -B playtest/dst_bench.py --paired --speeds 128 --count 7200
```

原版双分片的秋季开局 6,000 步，春、夏、冬开发存档各 3,600 步。两端每步 tick 增量相同。洞穴从出生开始采草，第 55 步拿到草，第 471 步死亡，原版 attackedbygrue 与死亡事件同 tick。重置后两端回报序号从 1 开始。地表交互专项共 1,524 步，包含消耗花瓣、采树枝、拾燧石、制斧、砍树一次、制火把和切换手持装备。无额外物品或无敌。

Both shards advanced equally on the autumn opening (6,000 steps) and three separate seasonal saves (3,600 each). A cave run gathered grass at step 55 and died on step 471 with a native darkness attack event on the same tick. Both streams restarted at sequence 1. A separate 1,524-step surface interaction used naturally collected materials and verified food use, crafting, a chop and equipment changes. The 9-pair Q-learning test ran before the named action extension and logged 54,000 updates at 7,669/s warm and 1,356/s inclusive. Evidence under evidence/dst-sim/paired-*.jsonl counts one sample per pair, with no extra credit for the companion clock.

### 洞口与连续训练 / Travel and continuous training

```sh
python3 -B playtest/dst_migration_check.py --speed 1
python3 -B playtest/dst_migration_check.py --speed 128
python3 -B playtest/dst_train_check.py --workers 4 --loaders 4 --steps 18000 --episodes 2
```

双分片完整观测模式下提交 scene:目标下标:MIGRATE，等待期间只发送 step(0)。shard 是角色当前分片，shard_tick 是当地帧号，tick 始终沿用起始分片时钟。原版动作触发洞口后，由 Python 转发无账号角色存档，目标分片按原版入口放置。跨分片时核对帧号、动作序号、背包计数、手持物、三维与手持燃料。借用了项目中的 wicker_light_gear.lua 和 wicker_equipped_light.lua 维持无人分片上的装备照明。没有模拟真人客户端登录或网络延迟。

With paired=True and full=True, submit scene:<index>:MIGRATE and keep sending step(0) while pending. Read shard and shard_tick for local time. The global tick follows the starting shard. The native action triggers a Python relay of the offline actor's save record. The receiver checks tick continuity, sequence, item counts, hand, vitals and fuel. Two project lighting helpers keep equipped lamps active on empty servers. The relay omits account login and network delays.

春季存档同一洞口往返两次，采单株洞穴花，常速 859 步，128 倍设置 844 步。结束背包相同，四次迁移时三维及燃料变化均小于 0.0001。无光对照在另一个秋季存档第 395 步死于黑暗。四世界各两局，共 74,342 次表格 Q 更新，含冷启动、重置和退出每秒 2,516 次。八局均自然死亡。

Two round trips from the spring save yielded one light bulb at both speeds. Final inventories matched, with a 15-tick difference in duration. Transfer deltas stayed below 0.0001. An unlit autumn control died in darkness at step 395. Four surface worlds each reached two natural deaths. Across 74,342 tabular Q updates the inclusive rate was 2,516/s. See evidence/dst-sim/single-flower-*.jsonl, without-lamp.jsonl and continuous-v3.jsonl.

### v3 单步耗时 / Historical v3 latency

同一 wild-dev 存档，128× 设置，分别独立冷启动，原版角色往返移动，预热 90 步再计时 7,200 步。每行仅一次运行。 One run per configuration, separate cold starts, 90 warm-up ticks then 7,200 measured movement steps. Warm timings include IPC and full observations. See surface-v3.jsonl and paired-v3.jsonl.

| 分片 / Shards | 步每秒 / Steps per second | 平均 / Mean µs | P95 µs | P99 µs |
| --- | ---: | ---: | ---: | ---: |
| 地表 / Surface | 3,144 | 318.0 | 447 | 740 |
| 双分片 / Linked | 2,545 | 393.0 | 635 | 2,242 |

同一地表任务在 256 倍设置下平均 316.7 µs，P95 为 473 µs。256 倍洞穴往返也是 844 步，物品相同。128 倍保留为默认值。时间倍率仅为引擎参数。

The 256× surface run averaged 316.7 µs with a P95 of 473 µs. Portal travel took 844 ticks with matching inventory. The 128× default remains in place. Actual speedup depends on workload. See surface-256-v3.jsonl and sweep-v3.jsonl.

## 2026-12-19 初始基线 / Initial baseline

本机 M5 Pro，wild-dev，原版 Wickerbottom。测试期间另有专服负载。采集测试用同一个自然生成的花，常速两轮与 128×、256× 四轮均在第 26 次动作后的观测看到成功。180 步中，背包、回执、角色状态机、生命和理智相同。常速复跑的最大位置偏差为 0.436，两个加速回放为 0.191，饥饿最大差值均为 0.15625。此结果只涵盖该短场景。

Both normal-speed runs and the 128× and 256× runs picked a flower at action step 26. The largest position difference was 0.436 units in the normal-speed repeat and 0.191 in each accelerated run. All three comparisons had maximum hunger drift of 0.15625. Inventory, action result, state graph state, health and sanity agreed over 180 steps. Other servers were active during testing.

双世界同步测试共计 4,800 步，3,687 步/秒。一个环境重置时另一个保持在 tick 2494，继续推进 537 ticks 后在 3031。独立线程采样在 128× 设置下两段为 3,786 与 3,691 步/秒。速度设置是请求值，实际吞吐以 tick 计数为准。

Two synchronized worlds completed 4,800 steps at 3,687 combined steps/s. The second stayed at tick 2494 during a cold reset of the first, then reached 3031 after advancing 537 ticks. Independent collectors measured 3,786 and 3,691 combined steps/s at the requested 128× setting. Raw local records are under evidence/dst-sim/.

独立冷启动各一轮，预热 90 步，左右移动 7,200 步。含完整附近观测。Each fixed-speed run used a separate cold start, 90 warm-up ticks and 7,200 measured movement ticks with full observations.

| 请求倍速 / Requested | 步每秒 / Steps per second | 平均 / Mean µs | P95 µs |
| --- | ---: | ---: | ---: |
| 128 | 2252 | 444 | 729 |
| 256 | 2112 | 473 | 795 |
| 512 | 2107 | 475 | 767 |

```sh
for speed in 128 256 512; do
    python3 -B playtest/dst_bench.py --speeds "$speed" --count 7200
done
```

## 异步采样 / Asynchronous sampling

```python
# PYTHONPATH=playtest
from dst_async import AsyncWorlds

with AsyncWorlds(4, loaders=2) as pool:
    transitions = 0
    while transitions < 10000:
        for world, episode, is_reset, obs in pool.receive():
            if not is_reset:
                transitions += 1
            if obs["done"]:
                pool.reset(world)
            else:
                pool.send(world, 2 if obs["idx"] % 90 < 45 else 6)
```

按 world 和 episode 配对动作与观测。is_reset 为真时收到的是初始观测，不计入训练样本。终止观测保留，调用 reset 后异步加载私有存档。每个世界最多有一条请求在途。示例只展示调度，完整在线更新见 dst_train_check.py。

Match each transition to its own world and episode. Ignore initial observations for transition counts. Record terminal observations before scheduling a reset. Each worker can have one pending action or load. For an executable feedback loop including policy updates see dst_train_check.py.

```sh
python3 -B playtest/dst_codec_check.py
python3 -B playtest/dst_episode_check.py
python3 -B playtest/dst_async_check.py
python3 -B playtest/dst_train_check.py
python3 -B playtest/dst_scale.py
python3 -B playtest/dst_scale.py --widths 8 10 12 14 16 16 14 12 10 8
```

在同一原版 tick 上核对两种编码，800 份完整观测逐字段相同。交替测试中，固定字段编码均值 360 µs，默认 JSON 编码 383 µs。独立 7,200 步移动测试均值 376 µs，P95 608 µs。角色静止 9,209 步后自然死亡，终止帧生命为零，继续发送动作被拒。新局生命恢复至 125，初始物品和下一步验证通过。四世界中一个重载时另一个连续推进 1,000 步。

All 800 same-tick decoded observation pairs matched. Alternating blocks averaged 360 µs for fixed fields and 383 µs for the stock JSON encoder. The separate 7,200-step run averaged 376 µs with P95 608 µs. Idle death at step 9,209 returned zero HP and rejected further actions. A fresh episode restored 125 HP and starting inventory. An independent world advanced 1,000 ticks during a reset.

四世界训练验证只测一维往返移动、原版碰撞和表格 Q-learning 更新。24,000 次更新中，采样和学习合计每秒 10,418 次，包括启动退出每秒 941 次。计时包含当时的串行关服，随后已将关服改成并发。请按实际回合长度测量总耗时。

The training check measured lateral navigation with native collisions and tabular Q-learning. The 24,000 updates averaged 10,418/s in the training loop and 941/s end to end, including the original sequential shutdown. The pool now closes workers concurrently. These figures do not predict neural policy cost or survival performance.

## 并发扫描 / Concurrency sweep

M5 Pro，wild-dev，每份回报都含附近实体和背包，步长 1 tick。每一档每个活跃世界 800 步，按正反顺序各测一次，交叠档合并。批次合计步数除以合计耗时，单步延迟按每条动作提交至观测批次返回计算。未含启动、重置和策略计算。

Each active world contributed 800 one-tick actions per pass. The ascending and descending sweeps include Python decoding, nearby entities and inventory. Combined rate divides total steps by total elapsed sampling time. Latency covers action submission through batch delivery. Launch, reset and policy computation are excluded.

| 世界 / Worlds | 步数 / Steps | 合计 steps/s | 范围 / Range | 平均 µs / Mean |
|---:|---:|---:|---:|---:|
| 1 | 1600 | 2974 | 2971–2978 | 335.7 |
| 2 | 3200 | 5625 | 5582–5668 | 352.7 |
| 4 | 6400 | 10153 | 10065–10243 | 391.9 |
| 6 | 9600 | 11484 | 11163–11823 | 514.5 |
| 8 | 25600 | 12582 | 10962–13283 | 623.1 |
| 10 | 16000 | 14703 | 14499–14914 | 668.4 |
| 12 | 19200 | 16406 | 16273–16542 | 719.4 |
| 14 | 22400 | 17881 | 17721–18043 | 770.2 |
| 16 | 51200 | 18057 | 16370–18987 | 863.9 |
| 17 | 27200 | 19195 | 18757–19654 | 865.9 |
| 18 | 28800 | 18847 | 18385–19332 | 934.0 |
| 19 | 30400 | 18454 | 18065–18860 | 986.7 |

最后一档需独占全部 19 个隔离游戏端口。若另有本地测试运行，请用较小并发数。全量实验只跑了短时间移动场景。

The largest test requires all 19 isolated game ports. Use fewer workers when other tests are active. The sweep covers short movement sequences only.

```sh
python3 -B playtest/dst_scale.py --widths 16 17 18 19 19 18 17 16
```

## 17 世界训练核验 / Training check with 17 workers

```sh
python3 -B playtest/dst_train_check.py --workers 17 --loaders 6 --steps 6000
```

每个世界 6,000 步，每步由策略选动作，原版引擎推进一帧，然后根据实际位移更新共享 Q 表。总计 102,000 次更新，训练循环用时 5.30 秒，包含冷启动和并发关服共 37.64 秒。只适用于当前 wild-dev 地表导航任务。短回合优先测端到端，连续长跑才适合参考热态速度。

Each world contributed 6,000 one-tick transitions. The shared table was updated on every observed displacement. In this wild-dev surface navigation task 102,000 updates took 5.30 seconds in the loop and 37.64 seconds including cold launch and concurrent shutdown. The measured rates were 19,231 and 2,710 updates/s respectively. See evidence/dst-sim/q17.jsonl. The sweep uses the same save across worlds and does not establish diversity of training data.

## 观测解码 / Observation decoding

本机加速包仅装在 training/dst-sim/lib。运行下面的命令启用。其他机器可先在独立 Python 环境安装 orjson。没有该包时仿真自动使用标准库，传输对照脚本需要两个解码器。

The optional decoder is installed locally under training/dst-sim/lib. The environment falls back to the standard library. The transport comparison requires orjson. Both modes keep the same native tick, nearby entities, inventory and action validation.

```sh
export PYTHONPATH=training/dst-sim/lib
python3 -B playtest/dst_transport_check.py --decoder
python3 -B playtest/dst_transport_check.py --workers 17
python3 -B playtest/dst_train_check.py --workers 17 --loaders 6 --steps 6000
python3 -B playtest/dst_codec_check.py
```

同一帧双解码 800 次一致，平均解码耗时从 5.86 降至 1.74 µs。异步池复用首次读取的就绪通知，分段消息仍有超时检查。17 个相同存档共 108,800 步，八组交错测试，按每种模式的步数除以累计时间。原路径 20,205 步/秒，加速路径 20,331 步/秒，差距 0.62%，低于组间波动。

The two decoders agreed on 800 observations. Decoding averaged 5.86 µs with json and 1.74 µs with orjson. Reusing the first readiness signal and switching decoders together yielded 20,331 versus 20,205 steps/s across eight alternating 17-world blocks. The difference is smaller than block variation. These sampling runs exclude training, startup and shutdown. Evidence is in decoder-v4.jsonl and transport-v4.jsonl.

复测 128 倍、地表 7,200 步，单步中位数 291 µs，均值 323 µs，P95 为 482 µs。17 世界 102,000 次表格 Q 更新，热态 19,451/s，含启动退出 2,727/s。春季两次往返 852 步，背包结果相同。

With the optional decoder the 128× single-world run averaged 323 µs over 7,200 steps. The median was 291 µs and P95 was 482 µs. The 17-world tabular Q loop reached 19,451 updates/s warm and 2,727/s inclusive. Two spring round trips took 852 ticks and retained the light bulb. See surface-v4.jsonl, q17-v4.jsonl and migration-v4.jsonl.

## 单步开销 / Single-step latency breakdown

```sh
PYTHONPATH=training/dst-sim/lib python3 -B playtest/dst_profile.py
```

地表 wild-dev，128 倍设置，5 种模式各 5 组，每组 240 个原生 tick。表中为各组均值的中位数，单位 µs，逐行增加工作量。前四行用固定移动动作，在 Lua 里逐帧检查 tick，每组边界与 Python 同步。仅末行每帧都由 Python 提交动作。不同阶段可重叠，不能把行间差值当作精确的函数耗时。

The diagnostic rotates five modes through five positions. Each block uses the same 240 movement commands. Only the final mode is a closed loop with Python. Each number is the median of five block means in µs. Native includes movement, scheduler callbacks, tick checks and a block boundary. Transfer can overlap native updates. These are cumulative workload timings.

| 工作量 / Work | v4 | v5 |
| --- | ---: | ---: |
| 原版更新与移动 / Native + motion | 216.3 | 215.0 |
| 加观测 / With observation | 241.3 | 231.8 |
| 加编码 / With serialization | 253.3 | 250.5 |
| 加单向传输 / With one-way transfer | 276.7 | 257.0 |
| 完整单步 / Interactive | 314.5 | 303.2 |

保留原版实体查询和动作验证。每个分片复用一个调度任务。附近实体表每帧覆盖，清空多余行。观测直接交给 TheSim:LuaPrint，普通诊断日志仍走原路径。独立两世界同一地表存档，预热各 180 步，旧新新旧交替 4 轮，每组 900 步，另一世界等待。平均 312.48 → 302.55 µs，中位数 286.38 → 275.96 µs，P95 455.79 → 455.92 µs。独立世界仍有随机差异，结果限于该场景。

One periodic task per shard replaces per-step task allocation. Reused nearby rows are overwritten or cleared every tick. Machine observations go directly to the engine logger. In the separate alternating test, two worlds each ran 7,200 measured steps in four ABBA cycles. Mean latency fell 3.18% and P95 was effectively unchanged. The optimized world reached 3,305 steps/s. An independent 1,523-step action run checked each target and all four observation fields against fresh allocation on every frame. The mixed-horizon reset, natural death, paired interaction and two portal round trips passed. Diagnostic data is under evidence/dst-sim/profile-v4.jsonl and *-v5.jsonl. The archived comparison scripts and prior wrapper are in evidence/dst-sim/profile-development.

## 控制器停顿与单步实测 / Controller pauses and single-step measurements (v10)

地表 wild-dev 采用 128 倍上限，逐帧提交动作。接收观测到下发动作超过 10 ms 时，Python 通知分片。仅在阶段末尾 18 帧内，Lua 临时把时间倍率限制在 0.25，直到排队帧及随后一帧排空。普通过渡在剩余 6 至不足 16 帧时允许最高 2 倍。原版时钟和事件派发保持不变。该保护检测不到 Python 读取之前发生的所有延迟。

The previous version could deliver a phase notification three ticks after a clock change when the controller paused for 180 ms three ticks before the transition. The extracted build delivered it one tick later in all 18 checks covering eight standalone worlds and one linked surface. Standalone offsets were 1, 3, 5, 7, 9, 11, 13 and 16 ticks. Linked offset was 3. This tests two surface events per world and does not guarantee deterministic replay or cave timing.

```sh
python3 -B playtest/dst_clock_check.py --stall-before 3 --paired
python3 -B playtest/dst_bench.py --speeds 128 --count 7200
```

解压版单世界完整观测，冷启动 8.35 秒，预热后 7,200 步均值 385.95 µs，中位数 308.42 µs，P95 552.25 µs。双分片过夜 10,423 步，另用项目春季存档完成两次洞穴往返。证据在 evidence/dst-sim/edge-development。旧版对比脚本需在 work/prev 下恢复项目照明脚本路径。

In a separate alternating ABBA comparison, 7,200 steps per build averaged 388.46 µs previously and 381.43 µs now. Median and P95 were slightly higher in the new version. This small mean difference may reflect noise. Select v10 for the tested stall behavior. These runs exclude policy training.
