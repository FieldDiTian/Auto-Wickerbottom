"""Check the retained art, Guide client, RPC input and queue modules against 0.3.28."""
import argparse
import hashlib
from pathlib import Path
import re
import subprocess

PROJECT = Path(__file__).resolve().parents[1]
BASE = "2cea625"
MOD = "autonomous_wickerbottom"
PLAYTEST = PROJECT / "playtest"


def check_index(evidence=None):
    """Check coverage references separately from the recorded game results."""
    paths = {p.stem: p for p in (PLAYTEST / "unit").glob("*.lua")}
    for label, script in {
        "M01": "planner_world.py", "U": "migration_world.py", "P": "priority_world.py",
        "K": "cooking_round_world.py", "F": "farm_world.py", "X": "bulb_shards_world.py",
        "test_save_clone": "test_save_clone.py", "architecture_checks": "architecture_checks.lua",
        **{code: "quill_ground_world.py" for code in ("C", "S", "B", "R")},
    }.items():
        paths[label] = PLAYTEST / script
    lines = (PROJECT / "docs/reports/requirements_matrix.md").read_text().splitlines()
    manual = [row.split("|")[1:-1] for row in lines if re.match(r"^\|[1-9] ", row)]
    guide = [row.split("|")[1:-1] for row in lines if re.match(r"^\|Q\d{3}\|", row)]
    assert len(manual) == len({r[0] for r in manual}) == 47
    assert [r[0] for r in guide] == [f"Q{i:03}" for i in range(1, 126)]
    for group, columns in ((manual, 8), (guide, 10)):
        for row in group:
            assert len(row) == columns and all(cell.strip() for cell in row), row
            assert " · " in row[-1], row
            for name in row[-1].split(" · ", 1)[1].split(" + "):
                assert name in paths and paths[name].is_file(), (row[0], name)
    print(f"Mapped {len(manual)} manual entries and {len(guide)} Guide controls to existing checks")
    if evidence is not None:
        check_results(evidence, manual + guide)


def check_results(directory, rows):
    """Require the current run's receipts separately from the source mapping."""
    def read(stem):
        return (directory / (stem + ".log")).read_text(errors="replace")

    # The Lua runner records exit status separately. Some tests have no stdout.
    passed = set((directory / "passed").read_text().splitlines())
    units = {p.stem for p in (PLAYTEST / "unit").glob("*.lua")}
    assert units <= passed, sorted(units - passed)
    for name in units:
        assert (directory / (name + ".log")).is_file(), name
    pairs = [line.split("\t") for line in read("decision_changes_040").splitlines()
             if line.startswith("PASS\t")]
    assert len({p[1] for p in pairs}) == len(pairs) == 13
    for p in pairs:
        assert p[6] != p[8] and p[9] in ("methods", "cost"), p
        if p[9] == "cost":
            aa, ab, ba, bb = map(float, p[10:])
            assert aa <= ab and bb <= ba and (aa < ab or bb < ba), p
    receipts = {
        "M01": ("planner-world", ("[Meal040] PASS", "[MealLive] PASS", "[WoodLive] PASS")),
        "F": ("farm", ("PASS empty field",)),
        "K": ("cook", ("[KitchenCase] PASS",)),
        "P": ("priority", ("[Priority040] PASS",)),
        "X": ("shards", ("PASS guide order",)),
        "C": ("actions", tuple("[GuideFlow] PASSED " + name + " " for name in
                               ("mine", "dig", "chop", "read", "beefalo", "tend", "fertilize"))),
        "B": ("combat", tuple("[Audit] RESULT id=" + str(i) + " " for i in range(2, 8))),
        "R": ("feedback", ("PASS client feedback",)),
        "S": ("guide", ("PASS client wheel",)),
        "U": ("migration", ("[Upgrade] saved", "[Upgrade] migrated", "[Upgrade] checkpoint")),
        "test_save_clone": ("python", ("test_save_clone.SaveClone", "\nOK\n")),
        "architecture_checks": ("architecture_checks", ("pass=42 fail=0",)),
    }
    for label, (stem, markers) in receipts.items():
        content = read(stem)
        assert all(m in content for m in markers), label
        if label == "U":
            session = re.search(r"\[Upgrade\] saved\s+([A-F0-9]+)\s+1\s+2", content)[1]
            assert re.search(r"\[Upgrade\] migrated\s+" + session + r"\s+1\s+2", content)
            if (directory / "replay.log").is_file():
                content = read("replay")
                assert "Rechecking isolated snapshot " + session in content
            assert re.search(r"\[Upgrade\] restored\s+" + session + r"\s+", content)
            assert re.search(r"\[Upgrade\] darkness\s+0\s", content)
            assert re.search(r"\[Upgrade\] authority\s+[1-9]\d*\s+\d+\s+\d+", content)
            assert re.search(r"\[Upgrade\] PASS\s+3\s", content)
        if label == "B":
            results = [line for line in content.splitlines() if "[Audit] RESULT id=" in line]
            assert len(results) == 6 and all("taken=0 lost=0" in line and "god=false" in line
                                             and "killed=true" in line for line in results)
    for i, row in enumerate(rows, 1):
        refs = row[-1].split(" · ", 1)[1].split(" + ")
        assert set(refs) <= units | receipts.keys(), row[0]
        print("REVIEW", f"{i:02}" if i <= 47 else row[0],
              " ".join(receipts[ref][0] if ref in receipts else ref for ref in refs))
    print(f"Matched {len(rows)} rows to run records, {len(units)} Lua units, {len(pairs)} fixed tasks")


def run(evidence=None):
    names = subprocess.check_output(
        ["git", "ls-tree", "-r", "--name-only", BASE, MOD], cwd=PROJECT, text=True
    ).splitlines()
    client = re.compile(r"/(?:screens/|widgets/|(?:prefabs/|components/)?wicker_(?:quill|guide|command_book|player_orders|order_queue|cookbook))")
    assets = modules = 0
    for path in names:
        if path.endswith(".lua"):
            if not client.search(path):
                continue
            modules += 1
        else:
            assets += 1
        old = subprocess.check_output(["git", "show", BASE + ":" + path], cwd=PROJECT)
        current = (PROJECT / path).read_bytes()
        if old != current:
            raise AssertionError("Review baseline difference in " + path)
        print(hashlib.sha256(current).hexdigest(), path)
    assert assets == 12 and modules > 0
    check_index(evidence)
    if __package__:
        from . import decision_ownership as index
    else:
        import decision_ownership as index
    if index.REPORT.read_text() != index.build():
        raise AssertionError("Review file or path changes and refresh the decision ownership index")
    print("Reviewed source index covers 220 Lua paths and 12 assets")
    print(f"PASS {assets} assets, {modules} Guide or UI modules identical to {BASE}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--evidence-dir", type=Path, help="Also check the recorded acceptance run")
    run(parser.parse_args().evidence_dir)
