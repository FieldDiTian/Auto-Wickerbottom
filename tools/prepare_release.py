"""Prepare the GitHub source tree, local-install ZIP and Steam Workshop upload."""

import argparse
import json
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
    "DEVELOPMENT_PLAN.md", "tools/index_handbook.py",
    "docs/reports/guide_index.md", "docs/reports/planning_boundary.md", "docs/reports/requirements_matrix.md",
    "docs/reports/knowledge_coverage.md", "docs/reports/migration_040.md", "docs/reports/acceptance_040.md",
    "docs/reports/decision_ownership_040.md", "docs/reports/ownership_results_040.md", "docs/reports/methods_040.md",
    "tools/prepare_release.py", "tools/build_guide_ground_anim.py", "run-isolated.sh", "test-worldgen.lua",
    "启动测试.command", "playtest/*.lua", "playtest/unit/*.lua", "playtest/*.py", "playtest/fixtures/*.lua",
    "playtest/training/worlds.json", "playtest/training/observe.lua", "playtest/training/resident.lua",
    "playtest/training/fault.lua", "playtest/run_unit.sh", "playtest/README.md",
    "release/README.md", "release/notes-0.4.0.txt", "docs/README.md", "docs/GUIDE.md", "docs/BEHAVIOR.md",
    "docs/ARCHITECTURE.md", "docs/ROBOT_LOGIC.md", "docs/COMBAT_DESIGN.md",
    "docs/reports/ARCHITECTURE_AUDIT.md", "docs/reports/SURVIVAL_TRIALS.md",
    "docs/images/decision-logic.html", "docs/images/decision-logic.png", "tools/render_decision_logic.py",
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
            if any(re.search(r" [0-9]+$", Path(name).stem) for name in relative.parts):
                raise ValueError(f"Numbered sync copy in release inputs: {relative}. Resolve the duplicate before building.")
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


def workshop_id(output, requested):
    ids = set()
    for directory in {output, ROOT / "dist"}:
        manifest = directory / "workshop-item.vdf"
        if manifest.exists():
            text = manifest.read_text(encoding="utf-8-sig")
            match = re.search(r'(?im)^\s*"publishedfileid"\s*"(\d+)"', text)
            if not match or not re.search(r'(?im)^\s*"appid"\s*"322330"', text):
                raise ValueError(f"Cannot identify a DST Workshop item in {manifest}")
            ids.add(int(match[1]))
        receipt = directory / "steam-private-item.json"
        if receipt.exists():
            record = json.loads(receipt.read_text(encoding="utf-8"))
            if not isinstance(record, dict) or record.get("app_id") != 322330 or not isinstance(record.get("item"), int):
                raise ValueError(f"Invalid DST Workshop receipt: {receipt}")
            ids.add(record["item"])
    if requested is not None and (requested <= 0 or requested >= 2**64):
        raise ValueError("--published-file-id must be a positive Steam item ID")
    if requested:
        ids.add(requested)
    ids.discard(0)
    if len(ids) > 1:
        raise ValueError(f"Conflicting Workshop item IDs: {sorted(ids)}")
    return next(iter(ids), 0)


def vdf_quote(value):
    return '"' + str(value).replace('\\', '\\\\').replace('"', '\\"') + '"'


def verify_zip(path, files, prefix):
    with ZipFile(path) as archive:
        if sorted(archive.namelist()) != sorted(f"{prefix}/{name}" for name in files):
            raise ValueError(f"{path.name} file list differs from the release inputs")
        for name, source in files.items():
            if archive.read(f"{prefix}/{name}") != source.read_bytes():
                raise ValueError(f"{path.name} differs from source: {name}")


def verify_workshop(directory, archive_path, runtime):
    expected = set(runtime)
    actual = set()
    for path in directory.rglob("*"):
        if path.is_symlink():
            raise ValueError(f"Unexpected symlink in upload folder: {path}")
        if path.is_file():
            actual.add(path.relative_to(directory).as_posix())
    if expected != actual:
        extra, missing = sorted(actual - expected), sorted(expected - actual)
        raise ValueError(f"Workshop folder differs from release inputs. Extra: {extra[:5]}; missing: {missing[:5]}. "
                         "Rebuild with --output-dir outside your cloud-sync folders.")
    verify_zip(archive_path, runtime, MOD)
    for name, source in runtime.items():
        if (directory / name).read_bytes() != source.read_bytes():
            raise ValueError(f"Workshop folder differs from source: {name}")


def build(published_id, dist, verify_only):
    dist = dist.expanduser().resolve()
    if dist == ROOT or dist in ROOT.parents or any(
        folder == dist or folder in dist.parents for folder in (ROOT / MOD, ROOT / "tools", ROOT / "playtest", ROOT / "release")
    ):
        raise ValueError("--output-dir must be separate from the source inputs")
    runtime = collect(ROOT / MOD, MOD_PATTERNS)
    patterns = list(SOURCE_PATTERNS)
    if any((ROOT / "release/gallery").glob("*.jpg")):
        patterns.append("release/gallery/*.jpg")
    source = collect(ROOT, patterns)
    source.update({f"{MOD}/{name}": path for name, path in runtime.items()})
    runtime.update({name: source[name] for name in NOTICES})
    info = runtime["modinfo.lua"].read_text(encoding="utf-8")
    version = re.search(r'(?m)^version\s*=\s*"(\d+\.\d+\.\d+)"', info)
    if not version:
        raise ValueError("Expected a three-part version in modinfo.lua")
    stem = f"{MOD}-{version[1]}"
    # Workshop stays on 0.3.28. Keep its staging tree and manifest intact.
    if version[1].startswith("0.4."):
        if published_id is not None:
            raise ValueError("0.4.x Workshop releases are on hold. Omit --published-file-id for local ZIPs.")
        archives = [(f"{stem}.zip", runtime, MOD), (f"{stem}-source.zip", source, stem)]
        if verify_only:
            for name, files, prefix in archives:
                verify_zip(dist / name, files, prefix)
        else:
            dist.mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryDirectory(prefix=".prepare-", dir=dist) as temp:
                for name, files, prefix in archives:
                    write_zip(Path(temp) / name, files, prefix)
                    verify_zip(Path(temp) / name, files, prefix)
                for name, _, _ in archives:
                    (Path(temp) / name).replace(dist / name)
        print(f"Verified local ZIPs for {stem} in {dist}. Workshop staging unchanged.")
        return
    if verify_only:
        verify_workshop(dist / "workshop", dist / f"{stem}.zip", runtime)
        print(f"Verified {len(runtime)} files against the install ZIP and source: {dist / 'workshop'}")
        return
    description = source[DESCRIPTION].read_text(encoding="utf-8").strip()
    if not description or len(description.encode("utf-8")) > 8000:
        raise ValueError("Workshop description must be between 1 and 8000 UTF-8 bytes")
    if not 0 < source[PREVIEW].stat().st_size < 1024**2:
        raise ValueError("Workshop preview must be smaller than 1 MiB")
    dist.mkdir(parents=True, exist_ok=True)
    manifest = dist / "workshop-item.vdf"
    item_id = workshop_id(dist, published_id)
    fields = {
        "appid": "322330",
        "publishedfileid": item_id,
        "contentfolder": str(dist / "workshop"),
        "previewfile": str(dist / "github" / PREVIEW),
        "visibility": "0" if item_id == 3850506692 else "2",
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
        verify_workshop(stage / "workshop", stage / f"{stem}.zip", runtime)
        lines = [f"    {vdf_quote(key)} {vdf_quote(value)}" for key, value in fields.items()]
        (stage / manifest.name).write_text('"workshopitem"\n{\n' + "\n".join(lines) + "\n}\n", encoding="utf-8")
        for name in ("github", "workshop"):
            current = dist / name
            if current.is_symlink() or (current / ".git").exists() or (current.exists() and not manifest.exists()):
                raise ValueError(f"Expected a generated staging directory at {current}")
        for artifact in sorted(stage.iterdir()):
            current = dist / artifact.name
            if current.is_dir():
                current.rename(stage / f".previous-{artifact.name}")
            artifact.replace(current)
    verify_workshop(dist / "workshop", dist / f"{stem}.zip", runtime)
    print(f"{len(runtime)} Workshop files, {len(source)} source files")
    print(f"Manual install: {dist / (stem + '.zip')}")
    print(f"Source: {dist / (stem + '-source.zip')}")
    print(f"Workshop manifest: {manifest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--published-file-id", type=int, help="Steam item ID when rebuilding an existing item in a fresh checkout")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "dist", help="Local build directory (default: dist)")
    parser.add_argument("--verify-only", action="store_true", help="Verify local ZIPs for 0.4.x, or the Workshop tree and install ZIP for other releases")
    args = parser.parse_args()
    try:
        build(args.published_file_id, args.output_dir, args.verify_only)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
