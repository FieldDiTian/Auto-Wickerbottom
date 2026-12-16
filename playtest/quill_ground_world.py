"""Exercise the quill's real client wheel, native ground reticle, cancel and confirm."""
import argparse
import itertools
import json
from contextlib import ExitStack
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time

from core_world import start
from decision_trace import capture
from farm_world import send
from launch import PROJECT, command, contents, dedicated_bundle, free_port, installed_game, join, observer_profile, wait_for


def capture_window(pid, output):
    # Select only this test client's rendered window, even if another DST is open.
    source = '''
import CoreGraphics
import Foundation
let pid = Int(CommandLine.arguments[1])!
let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
for w in windows where w[kCGWindowOwnerPID as String] as? Int == pid && w[kCGWindowLayer as String] as? Int == 0 {
    if let bounds=w[kCGWindowBounds as String] as? [String: Double], (bounds["Width"] ?? 0)>400 {
        print(w[kCGWindowNumber as String]!); break
    }
}
'''
    result = subprocess.run(["/usr/bin/swift", "-", str(pid)], text=True, input=source, capture_output=True, check=True)
    window = result.stdout.strip()
    if not window.isdecimal():
        # A player can minimize the private window while we check the RPC.
        # Never raise it, switch desktops or capture a different client.
        print(f"SKIP {output.name} (test window is not visible)", flush=True)
        return
    subprocess.run(["/usr/sbin/screencapture", "-x", "-o", "-t", "jpg", "-l", window, str(output)], check=True)


def finish_client(client, server, client_log, server_log, auto_close, error):
    # This callback runs before ExitStack closes either process. Only write to
    # the pipes of the private server and client started by this particular run.
    if error:
        print(f"验收中断 / Check stopped: {error}", flush=True)
    cleanup_commands = [
        (client, client_log, "local q=rawget(_G,'WICKER_QUILL_TEST'); if q and q.release then q.release() end",
         "CLIENT_RELEASED"),
        (server, server_log, "local w=TheWorld; local t=w._wickerQuillWatch; if t then "
         "if t.actor and t.actor:IsValid() then t.actor:RemoveEventCallback('wicker_order_changed',t.report) end; "
         "if t.pending then t.pending:Cancel() end; w._wickerQuillWatch=nil end", "SERVER_RELEASED"),
    ]
    for process, log, lua, marker in cleanup_commands:
        if process.poll() is not None:
            continue
        offset = len(contents(log))
        try:
            command(process, f"{lua}; print('[QuillGround] {marker}')")
            wait_for(None, log, rf"^\[[\d:]+\]: \[QuillGround\] {marker}\s*$",
                     6, offset=offset, client=process)
        except (OSError, RuntimeError) as exc:
            print(f"清理回执 / Cleanup status ({marker}): {exc}", flush=True)
    if not auto_close and client.poll() is None:
        print("测试客户端已保留。直接在游戏窗口游玩，关闭该窗口后测试服会保存退出。\n"
              "The client is yours to play. Close the game window to save and stop its test server.",
              flush=True)
        client.wait()


def check_work_cadence(log, kind):
    events = re.findall(r"^\[[\d:]+\]: \[GuideCadence\] ([\d.]+) " + kind + r" ([^\n]+)", contents(log), re.M)
    hits = [float(when) for when, event in events if event.startswith("worked ")]
    assert len(hits) >= 4, f"{kind}: too few native hits to check repeat input"
    intervals = [b - a for a, b in zip(hits, hits[1:])]
    assert all(abs(gap - 14 / 30) < .036 for gap in intervals), f"{kind}: unexpected hit intervals {intervals}"
    assert not any(event.strip() == "state=idle" and hits[0] < float(when) < hits[-1]
                   for when, event in events), f"{kind}: idle between hits"
    print(f"[GuideCadence] {kind} {len(hits)} hits, {min(intervals):.3f}–{max(intervals):.3f}s intervals", flush=True)


def setup_wheel(server, scenario):
    fixtures = PROJECT / "playtest/fixtures"
    send(server, (fixtures / "guide_wheel_setup.lua").read_text()
         + (fixtures / f"guide_wheel_{scenario}.lua").read_text())


def check_combat(server, client, server_log, client_log):
    def expect(log, pattern, offset=0, timeout=28):
        match = wait_for(server, log, r"^\[[\d:]+\]: " + pattern, timeout, offset=offset,
                         client=client, reject=r"^\[[\d:]+\]: \[QuillGround\] FAIL")
        print(match[0], flush=True)
        return match

    send(client, (PROJECT / "playtest/fixtures/quill_ground.lua").read_text())
    command(client, 'WICKER_QUILL_TEST.combatLabels()')
    expect(client_log, r"\[GuideFlow\] LOCALE zh")
    setup_wheel(server, "combat")
    post = expect(server_log, r"\[Audit\] POST ([-.0-9]+) ([-.0-9]+)")
    command(client, 'WICKER_QUILL_TEST.chooseLeaf("wicker_battle",1)')
    expect(client_log, r"\[GuideFlow\] LABELS 备战\|坚守阵地\|讨伐[ \t]*$")
    expect(client_log, r"\[GuideFlow\] NOTICE 备战[ \t]*$")
    expect(server_log, r"\[Audit\] RECEIPT #1 .*Gear ready")
    time.sleep(.6)
    command(client, f'WICKER_QUILL_TEST.chooseLeaf("wicker_battle",2,{post[1]},{post[2]})')
    expect(client_log, r"\[GuideFlow\] NOTICE 坚守阵地[ \t]*$")
    expect(server_log, r"\[Audit\] ON POST")
    for wave in (1, 2):
        before = len(contents(server_log))
        command(server, 'TheWorld._wheelAudit.attack()')
        expect(server_log, r"\[Audit\] NEUTRAL untouched", before)
        expect(server_log, rf"\[Audit\] RETURNED left=true hp=125 wave={wave}", before, timeout=80)
    command(server, 'assert(require("wicker_player_orders").Scripted("wheel","cancel",{}))')
    for name, cane in itertools.product(("pigman", "merm", "mermguard"), ("false", "true")):
        before, clicked = len(contents(server_log)), len(contents(client_log))
        command(server, f'TheWorld._wheelAudit.prepare("{name}",{cane})')
        expect(server_log, rf"\[Audit\] KIT {name} cane={cane}", before)
        pos = expect(server_log, r"\[Audit\] TARGET ([-.0-9]+) ([-.0-9]+) (\d+)", before)
        command(client, f'WICKER_QUILL_TEST.chooseLeaf("wicker_battle",3,{pos[1]},{pos[2]})')
        expect(client_log, r"\[QuillGround\] CONFIRM CASTAOE .*", clicked)
        expect(client_log, r"\[GuideFlow\] NOTICE 讨伐[ \t]*$", clicked)
        order = expect(server_log, rf"\[Audit\] ORDER (\d+) hunt {name} matched=true", before)
        expect(server_log, rf"\[Audit\] DEAD {pos[3]} .*", before, timeout=120)
        expect(server_log, rf"\[Wickerbot\] STEP duel {name} .*speed=[0-9.]+ cane={cane}", before, timeout=2)
        result = expect(server_log, rf"\[Audit\] RESULT id={order[1]} hits=[1-9]\d* killed=true .*"
                        rf"god=false receipt=#{order[1]} .*Tile cleared.*", before)
        assert re.search(r" taken=0 lost=0 windups=[1-9]\d* runs=\d+ chase=0\.00 ", result[0]), result[0]


def check_wheel_actions(server, client, server_log, client_log):
    setup_wheel(server, "actions")
    prefix = r"^\[[\d:]+\]: \[GuideFlow\] "
    ready = wait_for(server, server_log, prefix + r"READY (-?[\d.]+) (-?[\d.]+)", 15, client=client)
    send(client, (PROJECT / "playtest/fixtures/quill_ground.lua").read_text())
    for group, leaf, kind in [("axe", 1, "mine"), ("axe", 3, "dig"), ("axe", 2, "chop"),
                              ("read", "book_web", "read"), ("beefalo", 2, "beefalo"),
                              ("farm", 4, "tend"), ("manure", 3, "fertilize")]:
        args = "" if kind == "beefalo" else f",{ready[1]},{ready[2]}"
        before = len(contents(client_log))
        command(client, f'WICKER_QUILL_TEST.chooseLeaf("wicker_{group}",{json.dumps(leaf)}{args})')
        clicked = wait_for(server, client_log, prefix + rf"CLICK wicker_{group} -> [^\n]+",
                           30, offset=before, client=client, reject=r"^\[[\d:]+\]: \[QuillGround\] FAIL")
        print(clicked[0], flush=True)
        if args:
            cast = wait_for(server, client_log, r"^\[[\d:]+\]: \[QuillGround\] CONFIRM CASTAOE ([^ ]+) ([\d.-]+)",
                            12, offset=before, client=client, reject=r"^\[[\d:]+\]: \[QuillGround\] FAIL")
            assert abs(float(cast[1])-float(ready[1]))<.05 and abs(float(cast[2])-float(ready[2]))<.05
        accepted = wait_for(server, server_log, prefix + rf"RECEIVED \d+ {kind} [^\n]+", 15, client=client)
        outcome = wait_for(server, server_log, prefix + rf"PASSED {kind} [^\n]+", 90, client=client, reject=prefix+"FAIL")
        print(accepted[0], outcome[0], sep="\n", flush=True)
        if kind in ("mine", "chop"):
            check_work_cadence(server_log, kind)
    wait_for(server, server_log, prefix + "DONE", 5, client=client)


def check_feedback(server, client, server_log, client_log):
    command(server, "assert(TheNet:IsDedicatedOfflineCluster() and TheWorld.components.wicker_survivor.actor); "
            "for _,p in ipairs(AllPlayers) do if p.prefab=='wilson' and p.userid~='' then "
            "assert(p.components.inventory:GiveItem(SpawnPrefab('wicker_command_quill'))); "
            "print('[GuideFlow] GIVEN') end end")
    wait_for(server, server_log, r"^\[[\d:]+\]: \[GuideFlow\] GIVEN", 15, client=client)
    send(client, (PROJECT / "playtest/fixtures/quill_ground.lua").read_text())
    command(client, "local old=ChatHistory.OnSystemMessage; ChatHistory.OnSystemMessage=function(self,msg,...) "
            "if msg:find('Issue marked',1,true) then print('[GuideFlow] ACK '..msg); "
            "ChatHistory.OnSystemMessage=old end; return old(self,msg,...) end; "
            "WICKER_QUILL_TEST.chooseLeaf('wicker_manage',12)")
    clicked = wait_for(server, client_log, r"^\[[\d:]+\]: \[GuideFlow\] CLICK wicker_manage -> [^\n]+",
                       30, client=client, reject=r"^\[[\d:]+\]: \[QuillGround\] FAIL")
    print(clicked[0], flush=True)
    saved = wait_for(server, server_log, r"^\[[\d:]+\]: \[Wickerbot\] REPORT (\S+) reason=guide file=(wicker_report_\d+.json)",
                     12, client=client)
    ack = wait_for(server, client_log, r"^\[[\d:]+\]: \[GuideFlow\] ACK [^\n]*" + re.escape(saved[1]), 12, client=client)
    print(ack[0], flush=True)
    path = server_log.parent / "save" / saved[2]
    deadline = time.monotonic() + 50
    while time.monotonic() < deadline:
        try:
            doc = capture(path)
        except (OSError, ValueError):
            time.sleep(.2)
            continue
        assert doc["meta"]["id"] == saved[1]
        if doc["meta"]["complete"]:
            assert any(r["type"] == "marker" and r["id"] == saved[1] for r in doc["events"])
            assert any(r["sim"] > doc["meta"]["marked"] for r in doc["events"])
            print("PASS client feedback, matching marker and post-event trace", path, flush=True)
            return
        time.sleep(.5)
    raise RuntimeError(f"Missing completed capture {path}")


def run(auto_close=False, actions=False, feedback=False, combat=False):
    root = Path(tempfile.mkdtemp(prefix="wicker-quill-ground-", dir="/tmp"))
    print(root, flush=True)
    app = installed_game()
    private = dedicated_bundle(app, root)
    cluster = "Wicker Quill Ground " + root.name.rsplit("-", 1)[-1]
    profile = observer_profile(root)
    server_log = root / "state/DoNotStarveTogether/WickerTest/Master/server_log.txt"
    client_log = profile / "DoNotStarveTogether/client_log.txt"
    prefix = r"^\[[\d:]+\]: \[QuillGround\] "
    with ExitStack() as stack:
        cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
        cache.mkdir(parents=True, exist_ok=True)
        port = free_port(locks=stack, cache=cache)
        env = dict(os.environ, DST_APP=str(private), DST_TEST_PORT=str(port), DST_TEST_MODE="forage",
                   DST_TEST_AUTO_SUMMON="true" if actions or feedback or combat else "false", DST_TEST_CLUSTER_NAME=cluster)
        server = start(stack, ["bash", "run-isolated.sh", str(root)], root/"console.log", env, PROJECT)
        wait_for(server, server_log, r"Telling Client our new session identifier", 120)
        client, _ = join(stack, server, app, root, profile, port, cluster, "wilson", reconnect=None)
        def hand_back(exc_type, error, traceback):
            finish_client(client, server, client_log, server_log, auto_close, error)
        stack.push(hand_back)
        if combat:
            check_combat(server, client, server_log, client_log)
            return root
        if feedback:
            check_feedback(server, client, server_log, client_log)
            return root
        if actions:
            check_wheel_actions(server, client, server_log, client_log)
            return root

        def expect(log, pattern, offset=0):
            result = wait_for(server, log, prefix+pattern, 25, offset=offset, client=client,
                              reject=prefix+"FAIL")
            print(result[0], flush=True)
            return result
        command(server, "local w=TheWorld; assert(not w.components.wicker_survivor.actor); w:PushEvent('ms_setphase','day'); local p=AllPlayers[1]; local pt=p:GetPosition(); SpawnPrefab('researchlab4').Transform:SetPosition(pt.x+1,0,pt.z); for _,v in ipairs({'papyrus','papyrus','nightmarefuel','nightmarefuel','featherpencil','reviver'}) do p.components.inventory:GiveItem(SpawnPrefab(v)) end")
        send(client, (PROJECT/"playtest/fixtures/quill_ground.lua").read_text())
        expect(client_log, r"CAMERA [\d.]+")
        command(client, "Q=WICKER_QUILL_TEST; Q.when(Q.craft,22)")
        expect(client_log, "CRAFT guide and paper separately")
        capture_window(client.pid, root/"crafted-guide-and-paper.jpg")
        command(client, "Q.dropPaper()")
        wait_for(server, client_log, r"^\[[\d:]+\]: \[WickerTest\] REPLICA \d+", 25, client=client)
        command(server, "local s=TheWorld.components.wicker_survivor; assert(s.actor and not s.playerOrderSerial); local t={actor=s.actor}; TheWorld._wickerQuillWatch=t; t.report=function() local o=s.playerOrder; if o and o.kind=='water' then print(string.format('[QuillGround] SERVER %s %.3f %.3f radius=%d',o.kind,o.x,o.z,require('wicker_command_area').Radius(o.kind))) end end; s.actor:ListenForEvent('wicker_order_changed',t.report); print('[QuillGround] WATCH summoned actor')")
        expect(server_log, "WATCH.*")
        command(client, "Q.selectWater(); Q.when(function() if Q.aim() then Q.cancel(); return true end end)")
        expect(client_log, "WHEEL.*")
        expect(client_log, "RETICULE.*")
        expect(client_log,"CANCEL.*")
        command(server, "local t=TheWorld._wickerQuillWatch; t.pending=TheWorld:DoTaskInTime(.5,function() t.pending=nil; local s=TheWorld.components.wicker_survivor; print((not s.playerOrder and not s.playerOrderSerial) and '[QuillGround] CANCEL no order received' or '[QuillGround] FAIL unexpected order after cancelled aim') end)")
        expect(server_log,"CANCEL.*")
        offset=len(contents(client_log))
        command(client, "Q.selectWater(); Q.when(Q.aim)")
        expect(client_log,"RETICULE.*",offset)
        capture_window(client.pid, root/"quill-ground.jpg")
        command(client, "Q.when(Q.confirm)")
        xy=r" (-?\d+\.\d+) (-?\d+\.\d+)"
        aimed=expect(client_log,"CONFIRM CASTAOE"+xy,offset)
        accepted=expect(server_log,"SERVER water"+xy+" radius=16")
        for i in (1,2):
            assert abs(float(aimed[i])-float(accepted[i]))<.05, "server target differs from reticle"
        send(server,(PROJECT/"playtest/fixtures/summoning.lua").read_text())
        wait_for(server,server_log,r"^\[[\d:]+\]: \[Summoning\] PASS",15,client=client)
        print("PASS client wheel, ground preview, right-click cancellation, left-click and matching server world coordinates", flush=True)
    return root


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--auto-close", action="store_true",
                        help="close this test client and its server when the check finishes")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--actions", action="store_true",
                        help="click nested Guide choices and verify Wickerbottom's actual work")
    group.add_argument("--feedback", action="store_true", help="click Report issue and verify the saved capture")
    group.add_argument("--combat", action="store_true", help="verify preparation, tile defense and tile hunts")
    args = parser.parse_args()
    run(auto_close=args.auto_close, actions=args.actions, feedback=args.feedback, combat=args.combat)
