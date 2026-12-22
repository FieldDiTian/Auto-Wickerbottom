"""Private native server layouts for the isolated DST simulation launcher."""
import os
from pathlib import Path
import platform
import shutil
import sys

from launch import installed_game, dedicated_bundle, DEDICATED

LINUX_EXE = DEDICATED + "_x64"


def linux_copy(source, private):
    """Create a disposable server with private scripts, mods and binaries."""
    source = Path(source).expanduser().resolve(strict=True)
    binary = source / "bin64" / LINUX_EXE
    data = source / "data"
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise FileNotFoundError(binary)
    if not (data / "databundles/scripts.zip").is_file():
        raise FileNotFoundError(data / "databundles/scripts.zip")
    if private.resolve().is_relative_to(source):
        raise ValueError("temporary root must be outside the server installation")
    private.mkdir()
    shutil.copytree(binary.parent, private / "bin64", symlinks=False)
    if (source / "lib64").is_dir():
        shutil.copytree(source / "lib64", private / "lib64", symlinks=False)
    (private / "mods").mkdir()
    (private / "mods/modsettings.lua").touch()
    (private / "data").mkdir()
    # Same layout as the private macOS bundle. Never put a FIFO or a
    # generated Lua file inside an installed game's data directory.
    for path in data.iterdir():
        if path.name.startswith(("step_", "sim_")):
            continue
        (private / "data" / path.name).symlink_to(path, target_is_directory=path.is_dir())
    return private / "bin64" / LINUX_EXE


def prepare(root):
    if sys.platform == "darwin":
        binary = dedicated_bundle(installed_game(), root) / "Contents/MacOS" / DEDICATED
        cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
        return binary, [str(binary)], cache, None
    if sys.platform != "linux" or platform.machine() != "x86_64":
        raise RuntimeError("Use macOS or a Linux x86-64 environment with POSIX FIFOs")
    source = os.environ.get("DST_TEST_SERVER")
    if not source:
        raise RuntimeError("Set DST_TEST_SERVER to a dedicated Linux test installation")
    stdbuf = shutil.which("stdbuf")
    if not stdbuf:
        raise RuntimeError("GNU coreutils stdbuf is required for interactive observations")
    binary = linux_copy(source, root / "server")
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home()/".cache") / "WickerbottomPlaytest"
    env = os.environ.copy()
    paths = [binary.parent, binary.parent/"lib64", binary.parent.parent/"lib64"]
    env["LD_LIBRARY_PATH"] = os.pathsep.join(
        [str(p) for p in paths if p.is_dir()] +
        ([env["LD_LIBRARY_PATH"]] if env.get("LD_LIBRARY_PATH") else []))
    return binary, [stdbuf, "-oL", "-eL", str(binary), "-console"], cache, env
