"""Run the same benchmark on two hosts and keep each raw result locally."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys

from dst_env import check_baseline, WORLDS, decode_observation

HERE = Path(__file__).resolve().parent


def hardware():
    import numpy
    import torch
    gpu = torch.cuda.get_device_name(0) if torch.cuda.is_available() else None
    cpu = platform.processor()
    if sys.platform == "darwin":
        cpu = subprocess.check_output(["sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip()
        from launch import installed_game
        data = installed_game() / "Contents/data"
    else:
        cpu = next((r.split(":", 1)[1].strip() for r in Path("/proc/cpuinfo").read_text().splitlines()
                    if r.startswith("model name")), cpu)
        data = Path(os.environ["DST_TEST_SERVER"]).expanduser() / "data"
    scripts = data / "databundles/scripts.zip"
    return dict(system=sys.platform, arch=platform.machine(), cpu=cpu, cuda_gpu=gpu,
                mps=torch.backends.mps.is_available(), threads=os.cpu_count(),
                python=platform.python_version(), torch=torch.__version__, numpy=numpy.__version__,
                decoder=decode_observation.__module__,
                scripts_sha256=hashlib.sha256(scripts.read_bytes()).hexdigest(),
                save=WORLDS["wild-dev"]["shards"]["Master"]["session"])


def run(out, workers, paired, repeats, require_cuda):
    check_baseline("wild-dev")
    info = hardware()
    if require_cuda and not info["cuda_gpu"]:
        raise RuntimeError("CUDA is unavailable to this Python installation")
    out.mkdir(parents=True, exist_ok=False)
    (out/"host.json").write_text(json.dumps(info, indent=2))
    print(json.dumps(info), flush=True)

    def trial(label, command, *args):
        with (out/(label+".jsonl")).open("w") as log, (out/(label+".err")).open("w") as err:
            result = subprocess.run([sys.executable, "-B", str(HERE/("dst_"+command+".py")),
                                     *map(str, args)], stdout=log, stderr=err)
        if result.returncode:
            raise RuntimeError(f"{label} failed. Inspect {out/(label+'.err')}")
        data = [json.loads(r) for r in (out/(label+".jsonl")).read_text().splitlines()]
        with (out/"results.jsonl").open("a") as f:
            f.write(json.dumps(dict(test=label, result=data[-1]))+"\n")
        print(label, json.dumps(data[-1]), flush=True)

    trial("clock", "clock_check", "--speed", 128)
    trial("interaction", "actions_check", "--cycle")
    trial("inference", "neural_check", "--verify")
    devices = ["cpu"]
    if info["cuda_gpu"]:
        devices.append("cuda")
    elif info["mps"]:
        devices.append("mps")
    for n in range(repeats):
        trial(f"latency-{n}", "bench", "--speeds", 128, "--count", 7200)
        for width in sorted({1, workers}):
            for device in devices[::1 if n%2 == 0 else -1]:
                trial(f"{device}-{width}-{n}", "neural_check",
                      "--workers", width, "--device", device)
    if paired:
        trial("linked-cycle", "link_check")
        trial("linked-training", "neural_check", "--workers", min(workers, 9),
              "--paired", "--steps", 8800)
    (out/"complete.json").write_text(json.dumps(dict(repeats=repeats, workers=workers,
                                                       paired=paired, devices=devices)))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("out", type=Path)
    p.add_argument("--workers", type=int, default=4, choices=range(1,20))
    p.add_argument("--paired", action="store_true")
    p.add_argument("--repeats", type=int, default=1)
    p.add_argument("--require-cuda", action="store_true")
    args = p.parse_args()
    if args.repeats < 1:
        p.error("repeats must be positive")
    run(**vars(args))
