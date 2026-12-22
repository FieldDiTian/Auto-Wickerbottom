"""Adviser bridge check on a private offline server, with the real game.

Starts a headless world with the bridge in "advise" mode and talks to it
through the same mailbox files an outside adviser uses
(tools/wicker_adviser.py): reads the tool catalogue and the brief, sends
accepted and refused calls, and checks the game's answers, the brief and
the server log. The test home gives her a daily agenda, so the advice is
also followed into the planner's stock targets. No model is called.

    python3 playtest/agent_world.py
"""
import argparse
from contextlib import ExitStack
import importlib.util
import json
import os
from pathlib import Path
import tempfile
import time

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for

SPEC = importlib.util.spec_from_file_location("wicker_adviser", PROJECT / "tools/wicker_adviser.py")
adviser = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(adviser)


def wait_brief(box, test, timeout=60):
    end = time.monotonic() + timeout
    last = None
    while time.monotonic() < end:
        try:
            last = box.brief()
            if test(last):
                return last
        except (OSError, ValueError):
            pass
        time.sleep(0.5)
    raise RuntimeError(f"brief never satisfied the check; last: {json.dumps(last, ensure_ascii=False)[:600]}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int)
    opts = parser.parse_args()
    root = Path(tempfile.mkdtemp(prefix="wicker-agent-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_AGENT="advise",
               DST_TEST_PORT=str(opts.port or free_port()))
    log = root / "server.log"
    save = root / "state/DoNotStarveTogether/WickerTest/Master/save"
    box = adviser.Mailbox(save)
    checks = []

    def check(name, ok, detail=""):
        checks.append((name, bool(ok)))
        print(("PASS " if ok else "FAIL ") + name + (" | " + str(detail) if detail and not ok else ""), flush=True)

    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] AGENT bridge advise on Master", 240)
        wait_for(server, log, r"\[Wickerbot\] AGENDA day", 300)
        tools = box.tools()
        check("catalogue lists ten tools", tools.get("mode") == "advise" and len(tools.get("tools", [])) == 10, tools.get("mode"))
        brief = wait_brief(box, lambda b: b.get("self", {}).get("present"))
        check("brief describes her", brief["schema"] == 1 and brief["self"]["vitals"]["health"]["max"] > 0
              and isinstance(brief["clock"]["day"], int) and "counts" in brief["stock"], brief.get("self"))
        results = box.send([
            {"tool": "set_stock_target", "args": {"item": "log", "count": 25, "reason": "smoke: winter fuel"}},
            {"tool": "add_craft_goal", "args": {"item": "spear", "reason": "smoke: spiders by the road"}},
            {"tool": "write_note", "args": {"key": "smoke", "text": "信箱往返正常"}},
            {"tool": "say", "args": {"text": "Quiet, please. I am reading."}},
            {"tool": "request_exploration", "args": {"reason": "smoke: look around", "seconds": 60}},
            {"tool": "set_stock_target", "args": {"item": "no_such_prefab_xyz", "count": 3, "reason": "smoke: refused"}},
            {"tool": "set_stock_target", "args": {"item": "log", "count": 999, "reason": "smoke: refused"}},
            {"tool": "issue_order", "args": {"user": "KU_smoke", "kind": "summon_twins"}},
        ], author="agent_world")
        oks = [r.get("ok") for r in results]
        check("accepted and refused calls", oks == [True, True, True, True, True, False, False, False], results)
        brief = wait_brief(box, lambda b: len(b.get("advice") or []) == 2)
        check("advice is live in the brief", {a["tool"] for a in brief["advice"]} == {"set_stock_target", "add_craft_goal"})
        check("note survives the round trip", (brief.get("notes") or {}).get("smoke") == "信箱往返正常", brief.get("notes"))
        text = log.read_text(errors="replace")
        check("every call is logged", text.count("[Wickerbot] ADVICE ") >= 8 and "ADVICE set_stock_target refused" in text)
        strategy = brief.get("strategy") or {}
        check("advice reached the agenda", "[Wickerbot] ADVISED" in text and (strategy.get("targets") or {}).get("log", 0) >= 25
              and "spear" in (strategy.get("goals") or []), strategy)
        command(server, 'print("[AgentWorld] TARGET "..tostring(TheWorld.components.wicker_survivor.strategyTargets.log))')
        found = wait_for(server, log, r"^\[[\d:]+\]: \[AgentWorld\] TARGET (\S+)", 30)
        check("the planner's stock target rose", float(found.group(1)) >= 25, found.group(1))
        check("no game object in the brief", "GUID" not in json.dumps(brief) and isinstance(brief["self"]["vitals"].get("weapon", ""), str),
              brief["self"]["vitals"].get("weapon"))
        # The console entry is the same call.
        command(server, 'print("[AgentWorld] SUBMIT "..WickerAgentSubmit(\'{"id":"console-1","calls":[{"tool":"acknowledge","args":{"id":"smoke"}}]}\'))')
        found = wait_for(server, log, r"^\[[\d:]+\]: \[AgentWorld\] SUBMIT (.*)$", 30)
        check("console entry answers", '"ok":true' in found.group(1), found.group(1))
        stock = next(a["id"] for a in brief["advice"] if a["tool"] == "set_stock_target")
        results = box.send([{"tool": "retract_advice", "args": {"id": stock}}], author="agent_world")
        brief = wait_brief(box, lambda b: len(b.get("advice") or []) == 1)
        check("advice can be withdrawn", results[0].get("ok") and len(brief["advice"]) == 1, results)
        withdrawn = (brief.get("strategy") or {}).get("targets") or {}
        check("withdrawn advice leaves the agenda", withdrawn.get("log", 0) < 25 and brief["advice"][0]["tool"] == "add_craft_goal", withdrawn)
    failed = [name for name, ok in checks if not ok]
    print(("FAILED: " + ", ".join(failed)) if failed else f"agent world ok ({len(checks)} checks)", flush=True)
    print(log)
    raise SystemExit(1 if failed else 0)


if __name__ == "__main__":
    main()
