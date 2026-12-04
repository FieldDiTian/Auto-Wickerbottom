"""Prepare the GitHub source tree, local-install ZIP and private Steam upload."""

import argparse
import re
import shutil
import stat
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
MOD = "autonomous_wickerbottom"
NOTICES = ("LICENSE", "ASSET-NOTICES.md")
DESCRIPTION = "release/workshop-description.txt"
PREVIEW = "release/workshop-preview.jpg"
MOD_PATTERNS = (
    "modinfo.lua", "modmain.lua", "scripts/**/*.lua", "anim/wicker_*.zip",
    "images/wicker*.xml", "images/wicker*.tex",
    "images/inventoryimages/wicker_*.xml", "images/inventoryimages/wicker_*.tex",
)
SOURCE_PATTERNS = (
    ".gitignore", "README.md", *NOTICES, DESCRIPTION, PREVIEW,
    "tools/prepare_release.py", "run-isolated.sh", "test-worldgen.lua",
    "启动测试.command", "playtest/*.lua", "playtest/*.py", "playtest/fixtures/*.lua",
)


def collect(folder, patterns):
    files = {}
    for pattern in patterns:
        matches = sorted(folder.glob(pattern))
        if not matches:
            raise ValueError(f"Missing release input: {folder.name}/{pattern}")
        for path in matches:
            relative = path.relative_to(folder)
            if any(name.startswith(".") for name in relative.parts) and pattern != ".gitignore":
                continue
            if not path.is_file() or path.resolve() != path:
                raise ValueError(f"Expected a regular file in the project: {relative}")
            files[relative.as_posix()] = path
    return files


def copy_files(target, files):
    for relative, source in sorted(files.items()):
        dest = target / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, dest)
        dest.chmod(0o755 if source.stat().st_mode & stat.S_IXUSR else 0o644)


def write_zip(path, files, prefix):
    with ZipFile(path, "w") as archive:
        for relative, source in sorted(files.items()):
            entry = ZipInfo(f"{prefix}/{relative}", date_time=(1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            mode = 0o755 if source.stat().st_mode & stat.S_IXUSR else 0o644
            entry.external_attr = (stat.S_IFREG | mode) << 16
            entry.compress_type = ZIP_DEFLATED
            archive.writestr(entry, source.read_bytes())


def workshop_id(manifest, requested):
    previous = 0
    if manifest.exists():
        text = manifest.read_text(encoding="utf-8-sig")
        match = re.search(r'(?im)^\s*"publishedfileid"\s*"(\d+)"', text)
        if not match:
            raise ValueError(f"Cannot read the publishedfileid in {manifest}")
        previous = int(match[1])
    if requested is not None and (requested <= 0 or requested >= 2**64):
        raise ValueError("--published-file-id must be a positive Steam item ID")
    if requested and previous and requested != previous:
        raise ValueError(f"Manifest already belongs to Workshop item {previous}")
    return requested or previous


def vdf_quote(value):
    return '"' + str(value).replace('\\', '\\\\').replace('"', '\\"') + '"'


def build(published_id):
    dist = ROOT / "dist"
    runtime = collect(ROOT / MOD, MOD_PATTERNS)
    source = collect(ROOT, SOURCE_PATTERNS)
    source.update({f"{MOD}/{name}": path for name, path in runtime.items()})
    runtime.update({name: source[name] for name in NOTICES})
    info = runtime["modinfo.lua"].read_text(encoding="utf-8")
    version = re.search(r'(?m)^version\s*=\s*"(\d+\.\d+\.\d+)"', info)
    if not version:
        raise ValueError("Expected a three-part version in modinfo.lua")
    stem = f"{MOD}-{version[1]}"
    description = source[DESCRIPTION].read_text(encoding="utf-8").strip()
    if not description or len(description.encode("utf-8")) > 8000:
        raise ValueError("Workshop description must be between 1 and 8000 UTF-8 bytes")
    if not 0 < source[PREVIEW].stat().st_size < 1024**2:
        raise ValueError("Workshop preview must be smaller than 1 MiB")
    dist.mkdir(exist_ok=True)
    manifest = dist / "workshop-item.vdf"
    fields = {
        "appid": "322330",
        "publishedfileid": workshop_id(manifest, published_id),
        "contentfolder": str(dist / "workshop"),
        "previewfile": str(source[PREVIEW]),
        "visibility": "2",
        "title": "Autonomous Wickerbottom · 自主维克巴顿",
        "description": description,
        "changenote": version[1],
    }
    with tempfile.TemporaryDirectory(prefix=".prepare-", dir=dist) as temp:
        stage = Path(temp)
        copy_files(stage / "github", source)
        copy_files(stage / "workshop", runtime)
        write_zip(stage / f"{stem}.zip", runtime, MOD)
        write_zip(stage / f"{stem}-source.zip", source, stem)
        lines = [f"    {vdf_quote(key)} {vdf_quote(value)}" for key, value in fields.items()]
        (stage / manifest.name).write_text('"workshopitem"\n{\n' + "\n".join(lines) + "\n}\n", encoding="utf-8")
        for name in ("github", "workshop"):
            current = dist / name
            if current.is_symlink() or (current / ".git").exists():
                raise ValueError(f"Expected a generated staging directory at {current}")
        for artifact in sorted(stage.iterdir()):
            current = dist / artifact.name
            if current.is_dir():
                current.rename(stage / f".previous-{artifact.name}")
            artifact.replace(current)
    print(f"{len(runtime)} Workshop files, {len(source)} source files")
    print(f"Manual install: {dist / (stem + '.zip')}")
    print(f"Source: {dist / (stem + '-source.zip')}")
    print(f"Private Workshop manifest: {manifest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--published-file-id", type=int, help="Steam item ID when rebuilding an existing item in a fresh checkout")
    try:
        build(parser.parse_args().published_file_id)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
