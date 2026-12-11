"""Render docs/images/decision-logic.html to the README PNG and the Workshop gallery JPEG.

Uses the local Google Chrome in headless mode and macOS sips; no extra Python packages.
"""
import pathlib, re, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/images/decision-logic.html"
PNG = ROOT / "docs/images/decision-logic.png"
JPEG = ROOT / "release/gallery/06-decision-logic.jpg"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
WIDTH = 1600


def chrome(*args):
    return subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                           "--force-device-scale-factor=1", *args, SOURCE.as_uri()],
                          check=True, capture_output=True, text=True).stdout


def main():
    dom = chrome(f"--window-size={WIDTH},2000", "--dump-dom")
    match = re.search(r'data-height="(\d+)"', dom)
    if not match:
        sys.exit("could not measure the page height")
    height = int(match.group(1))
    chrome(f"--window-size={WIDTH},{height}", f"--screenshot={PNG}")
    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "90", str(PNG), "--out", str(JPEG)],
                   check=True, capture_output=True)
    print(f"{PNG.relative_to(ROOT)} and {JPEG.relative_to(ROOT)}: {WIDTH}x{height}")


if __name__ == "__main__":
    main()
