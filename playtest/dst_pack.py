"""Build a portable benchmark containing only the wild-dev test snapshot."""
import ast
import argparse
import json
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
from train import DATA, WORLDS, check_baseline

HERE = Path(__file__).resolve().parent


def functions(script, names):
    src = (HERE / script).read_text()
    methods = {node.name: ast.get_source_segment(src, node)
               for node in ast.parse(src).body
               if isinstance(node, ast.FunctionDef) and node.name in names}
    return "\n\n".join(methods[k] for k in names)+"\n"


def pack(dest, reference=None):
    check_baseline("wild-dev")
    launch = """import fcntl, os, plistlib, re, shutil, socket, subprocess
from pathlib import Path
from contextlib import ExitStack
GAME = 'dontstarve_steam'
DEDICATED = 'dontstarve_dedicated_server_nullrenderer'
""" + functions("launch.py", ["installed_game", "dedicated_bundle", "free_port",
                             "command", "validate_snapshot"])
    train = """from pathlib import Path
import fcntl, hashlib, json, socket
from launch import validate_snapshot
DATA = Path(__file__).resolve().parents[1]/'training'
WORLDS = json.loads((DATA/'local-worlds.json').read_text())
SETS = {"development": ["wild-dev"]}
CLUSTER = Path("state/DoNotStarveTogether/WickerTraining")
""" + functions("train.py", ["check_baseline", "ephemeral_port"])
    with ZipFile(dest, "x", compression=ZIP_DEFLATED) as kit:
        kit.writestr("playtest/launch.py", launch)
        kit.writestr("playtest/train.py", train)
        for stem in ("host", "env", "async", "bench", "tensor", "clock_check", "actions_check",
                     "neural_check", "phase_scale", "link_check", "compare", "train_check",
                     "gym", "gym_check", "codec_check", "shards_check", "episode_check", "vector_check"):
            path = HERE / ("dst_"+stem+".py")
            kit.write(path, "playtest/"+path.name)
        kit.write(HERE/"dst_env.lua", "playtest/dst_env.lua")
        kit.write(HERE/"DST_PORTABLE.md", "README.md")
        if reference:
            for filename in ("host.json", "results.jsonl", "complete.json"):
                kit.write(reference/filename, "mac-baseline/"+filename)
        for name in ("wicker_light_gear.lua", "wicker_equipped_light.lua"):
            path = "autonomous_wickerbottom/scripts/"+name
            kit.write(HERE.parent/path, path)
        spec = WORLDS["wild-dev"]
        kit.writestr("training/local-worlds.json", json.dumps({"wild-dev": spec}))
        for shard in ("Master", "Caves"):
            info = spec["shards"][shard]
            snapshot = "session/"+info["session"]+"/"+info["generation"]
            for file in ("shardindex", snapshot, snapshot+".meta"):
                src = DATA/"worlds/wild-dev"/shard/"save"/file
                kit.write(src, str(src.relative_to(DATA.parent)))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("destination", type=Path)
    p.add_argument("--reference", type=Path)
    args = p.parse_args()
    pack(args.destination, args.reference)
