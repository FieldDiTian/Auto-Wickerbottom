"""Import a local DST cluster archive as a training baseline (E05 acceptance set).

    PYTHONPATH=<zstandard> python3 tools/import_world.py ARCHIVE.tar.zst NAME
    python3 tools/import_world.py RUN/state/DoNotStarveTogether/WickerTest NAME

Keeps, per shard, only the latest committed world generation, its .meta and
a cleaned shardindex (playtest/train.py clean_index: map settings kept,
server identity, password and mod list dropped). Player folders, tokens and
cluster settings are not copied. Registers the baseline in
training/local-worlds.json in the same form as the existing local worlds.
"""
from pathlib import Path
import configparser
import hashlib
import json
import re
import shutil
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "playtest"))
from train import clean_index  # noqa: E402
from launch import validate_snapshot  # noqa: E402


def sha(data):
    return hashlib.sha256(data).hexdigest()


def extract(archive, dest):
    if archive.suffix == ".zst":
        import zstandard
        with archive.open("rb") as f, zstandard.ZstdDecompressor().stream_reader(f) as r:
            with tarfile.open(fileobj=r, mode="r|") as t:
                for m in t:
                    if not (m.isfile() or m.isdir()) or m.name.startswith("/") or ".." in Path(m.name).parts:
                        continue
                    if "/save/" in m.name or m.name.endswith("server.ini"):
                        t.extract(m, dest)
    else:
        with tarfile.open(archive) as t:
            t.extractall(dest, [m for m in t.getmembers() if "/save/" in m.name or m.name.endswith("server.ini")])


def main(archive, name):
    archive = Path(archive)
    registry_path = ROOT / "training/local-worlds.json"
    registry = json.loads(registry_path.read_text())
    target = ROOT / "training/worlds" / name
    if name in registry or target.exists():
        raise SystemExit(f"{name} already registered")
    with tempfile.TemporaryDirectory() as tmp:
        if archive.is_dir():
            cluster = archive  # an isolated run's cluster folder
            spec = {"cave_id": "2", "source_archive_sha256": None, "shards": {}}
        else:
            extract(archive, Path(tmp))
            clusters = [p for p in Path(tmp).iterdir() if p.is_dir()]
            assert len(clusters) == 1, clusters
            cluster = clusters[0]
            spec = {"cave_id": "2", "source_archive_sha256": sha(archive.read_bytes()), "shards": {}}
        stage = Path(tmp) / "stage"
        for shard in ("Master", "Caves"):
            save = cluster / shard / "save"
            raw_index = (save / "shardindex").read_bytes()
            sid = re.search(rb'session_id="([0-9A-F]{16})"', raw_index)[1].decode()
            folder = save / "session" / sid
            gens = sorted(p.name for p in folder.iterdir() if re.fullmatch(r"\d{10}", p.name)
                          and (folder / (p.name + ".meta")).exists())
            gen = gens[-1]
            out = stage / shard / "save"
            (out / "session" / sid).mkdir(parents=True)
            cleaned = clean_index(raw_index, sid)
            (out / "shardindex").write_bytes(cleaned)
            for f in (gen, gen + ".meta"):
                shutil.copy2(folder / f, out / "session" / sid / f)
            validate_snapshot(out, sid, gen)
            spec["shards"][shard] = {
                "session": sid, "generation": gen,
                "sha256": {"shardindex": sha(raw_index),
                           f"session/{sid}/{gen}": sha((folder / gen).read_bytes()),
                           f"session/{sid}/{gen}.meta": sha((folder / (gen + ".meta")).read_bytes())},
                "clean_index_sha256": sha(cleaned)}
            if shard == "Caves" and (cluster / shard / "server.ini").exists():
                c = configparser.ConfigParser(interpolation=None)
                c.read(cluster / shard / "server.ini")
                spec["cave_id"] = c.get("SHARD", "id", fallback="2")
        shutil.copytree(stage, target)
    registry[name] = spec
    registry_path.write_text(json.dumps(registry, ensure_ascii=False, indent=2) + "\n")
    print(name, {s: (i["session"], i["generation"]) for s, i in spec["shards"].items()}, "cave_id", spec["cave_id"])


if __name__ == "__main__":
    main(*sys.argv[1:])
