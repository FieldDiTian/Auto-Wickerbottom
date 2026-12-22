# DST 原版仿真性能对照 / Native DST benchmark

本包用于比较同一份 wild-dev 开发快照在不同机器上的单步时延和神经网络训练吞吐。已在 Mac 上运行。Linux x86-64 启动器的私有目录和管道逻辑已用测试文件检查，尚未运行实际 Linux 版游戏或 CUDA。包中只有脚本、开发快照、两份照明辅助文件和可选的本机结果，不含游戏、账号、Steam 凭据或正式存档。不要上传到公共服务。

This kit compares native single-tick latency and neural training throughput on the same wild-dev snapshot. The Mac path was run locally. Linux staging was checked with fixtures only. The Linux game executable, WSL and CUDA remain unverified. No game executable or production save is included. Keep this private.

## Linux x86-64 / WSL 2

使用自己安装的独立 Linux DST 专用服务器和可用的 NVIDIA 驱动。在 Linux 文件系统解压本包，进入包含 README.md 的目录。用实际服务器路径代替示例路径。服务端目录下应有 bin64/dontstarve_dedicated_server_nullrenderer_x64 和 data/databundles/scripts.zip。需要 Python 3.10–3.12、venv、GNU coreutils 和支持 FIFO 的本地文件系统。

Use a separate Linux DST dedicated server installation. Extract the kit to a Linux filesystem and run from the directory containing this README. Replace the path below. The launcher expects the bin64 executable and data directory described above. It creates private copies for the binaries and writable files, links data assets, and uses ports 11000–11018. The test runs offline. A compatible CUDA driver is required for the GPU trial.

```sh
export DST_TEST_SERVER="$HOME/dst-test-server"
python3 -m venv .venv
. .venv/bin/activate
python -m pip install numpy==1.26.4 orjson==3.11.5
python -m pip install torch==2.8.0 --index-url https://download.pytorch.org/whl/cu128
python -B playtest/dst_compare.py results-4090 --workers 1 --require-cuda
```

若 CUDA 不可用，--require-cuda 会报错停止，防止把 CPU 结果当成显卡结果。可省略该参数只测本机能使用的设备。不要在 Windows 原生 PowerShell 直接执行此版本。

The CUDA check fails explicitly when the driver or installed PyTorch cannot expose a GPU. Omit --require-cuda to benchmark available backends. Native Windows PowerShell is unsupported. See [NVIDIA WSL](https://docs.nvidia.com/cuda/wsl-user-guide/index.html), [PyTorch 2.8 installation](https://pytorch.org/get-started/previous-versions/) and [Linux server layout](https://github.com/digiboid/dst-server-nix/blob/main/TESTING_RESULTS.md).

## macOS

需要已经隔离安装的 ~/Library/Application Support/DST-Test/DST-Test.app。使用相同的 Python 依赖，macOS 版 torch 直接从默认软件源安装。

The Mac launcher uses the private DST-Test.app only. With a dedicated Python environment activated, use the macOS wheel.

```sh
python -m pip install numpy==1.26.4 orjson==3.11.5 torch==2.8.0
python -B playtest/dst_compare.py results-mac --workers 1
```

## 如何看结果 / Reading results

每次使用新的输出目录。host.json 记录设备、Python 依赖、游戏脚本摘要与快照标识。results.jsonl 逐项追加记录，complete.json 只在全部通过后写入。每项原始输出和错误日志也在同一目录。优先比较 latency 的 mean_us、p50_us 和 p95_us，越低越好。训练看 rate 与 inclusive，前者计入推理与梯度更新，后者额外计入服务器启动和退出。两者都不含 Python 导入和创建模型。GPU 仅运行网络，游戏逻辑仍由原版服务端执行。

Use a new output directory each time. Inspect host.json before comparing the results.jsonl files. A different game script digest, CPU, software version or server build may affect measurements. The completion marker complete.json is written only after all requested trials pass. The latency test measures 7,200 ticks after 90 warm-up ticks. The training test uses a small 136 → 64 → 34 Q-network for movement and gathering with one action per native tick and one Adam update per 256 transitions including a partial last batch. Only the learner can use a GPU. A speedup on this workload does not establish which machine is faster for larger models.

加入 --workers 4 --paired --repeats 3 可另测并行训练和地洞联动。端口与内存不足时减少并发。双分片测试中的角色在地表，洞穴同步推进。时钟检查只覆盖指定快照的黄昏与入夜。实际跨洞口、完整游戏逐帧一致性和策略质量不在本包的验证范围内。

For additional tests use --workers 4 --paired --repeats 3. Reduce concurrency if local resources are limited. Paired runs keep the actor on the surface and advance both shards. The tests do not certify all game events, migration or policy quality.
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

## 训练停顿检查 / Controller delay regression

在 wild-dev 地表黄昏和入夜前 3 帧各暂停 180 毫秒，检查游戏逻辑是否仍在原生时钟切换后一帧收到通知。这里只检查该快照的两个事件。

This pauses the controller for 180 ms three ticks before dusk and night. It checks the one-tick delivery delay for these two surface events on wild-dev.

```sh
python3 -B playtest/dst_clock_check.py --stall-before 3
```
