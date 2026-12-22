"""Migrate a fresh baseline save, then verify a second offline save and bounded learning."""
from contextlib import ExitStack
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from core_world import start
from launch import PROJECT, DEDICATED, command, dedicated_bundle, free_port, installed_game, send_script, wait_for

OLD = """
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local w=c.wicker_survivor
assert(not w.atlas and w.actor and not w.actor.components.health:IsInvincible())
local f=c.wicker_test_site.frame
local order=require("wicker_player_orders").Scripted
local p={x=f.x,z=f.z}
assert(order("QA040","till",p))
assert(order("QA040","mine",p))
assert(order("QA040","standby",p))
c.wicker_hearth:SetReserve("rocks",3)
print("[Upgrade] saved",TheWorld.meta.session_identifier,w.playerOrder.id,w.orderQueue[1].id)
"""
MIGRATED = """
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local w=c.wicker_survivor
assert(w.actor and not w.actor.components.health:IsInvincible())
assert(w.playerOrder and w.playerOrder.id==1 and w.playerOrder.kind=="till")
assert(w.orderQueue[1].id==2 and w.orderQueue[1].kind=="mine" and w.standby)
assert(c.wicker_hearth.reserves.rocks==3)
local order=require("wicker_player_orders").Scripted
assert(order("QA040","end_standby",{}))
assert(order("QA040","cancel",{}))
print("[Upgrade] migrated",TheWorld.meta.session_identifier,w.playerOrder.id,w.orderQueue[1].id)
local timer
timer=TheWorld:DoPeriodicTask(.2,function()
    if w.playerOrder and w.playerOrder.id==2 and not w.playerOrder.cancel then
        assert(order("QA040","cancel",{}))
    elseif not w.playerOrder and w.atlas and #w.atlas.keys>0 then
        timer:Cancel()
        print("[Upgrade] quiet",w.playerOrderSerial,#w.atlas.keys)
    end
end)
"""
SAVE = """
local c=TheWorld.components
local w,m=c.wicker_survivor,c.wicker_experience
assert(w.atlas and w.atlas.session==TheWorld.meta.session_identifier and #w.atlas.keys>0)
local best,most=nil,1
for k,row in pairs(m.models) do
    if k:find("^primitive1/") and row.seconds and row.seconds.n>most then best,most=k,row.seconds.n end
end
assert(best and m.enabled)
local t=m:Predict(best,"seconds",-1,2)
assert(t>0)
m:SetLearning(false)
assert(m:Predict(best,"seconds",-1,2)==-1)
print("[Upgrade] checkpoint",best,most,t,#w.atlas.keys)
"""
RELOAD = """
local c=TheWorld.components
local w,m=c.wicker_survivor,c.wicker_experience
local key="KEY040"
assert(w.actor and not w.actor.components.health:IsInvincible())
assert(not w.playerOrder and not w.standby and w.playerOrderSerial==2 and #w.orderQueue==0)
assert(w.atlas and w.atlas.session==TheWorld.meta.session_identifier and #w.atlas.keys>0)
assert(not m.enabled and m:Predict(key,"seconds",-1,2)==-1)
m:SetLearning(true)
assert(m.models[key].seconds.n>=SAMPLES040 and m:Predict(key,"seconds",-1,2)>0)
assert(c.wicker_hearth.reserves.rocks==3)
print("[Upgrade] restored",TheWorld.meta.session_identifier,m:Predict(key,"seconds",-1,2),m.models[key].seconds.n,#w.atlas.keys)
-- Observe the actual arbiter after the old orders have been cancelled.
-- Keep the native return values and timing, never offer work from the test.
local mstate=assert(w.machine)
local consider=mstate.Consider
local counts={["local"]=0,survival=0,safety=0}
mstate.Consider=function(self,option,...)
    local origin=assert(option.origin,"no source for "..option.id)
    assert(counts[origin.source] and origin.exit and origin.quantity>0,"unexpected authority for "..option.id)
    counts[origin.source]=counts[origin.source]+1
    return consider(self,option,...)
end
local first=TheWorld.state.cycles
local hits=0
local function attacked(_,data)
    if data and data.stimuli=="darkness" then
        hits=hits+1
        print("[Upgrade] darkness hit",GetTime(),data.damageresolved)
    end
end
w.actor:ListenForEvent("attacked",attacked)
local timer
timer=TheWorld:DoPeriodicTask(60,function()
    local cells,models,work=0,0,0
    for k in pairs(w.atlas.cells) do cells=cells+1 end
    for k in pairs(m.models) do models=models+1 end
    for k in pairs(m.workRoutes) do work=work+1 end
    assert(cells<=192 and models<=384 and work<=128 and not w.playerOrder)
    local a=assert(w.actor)
    assert(not a:HasTag("playerghost"),"resident died during continuous observation")
    assert(not a.components.health:IsInvincible(),"invincible living resident")
    print("[Upgrade] watch",TheWorld.state.cycles-first,GetTime(),cells,models,work,a.components.health.currenthealth,a:HasTag("playerghost"))
    if TheWorld.state.cycles-first>=3 then
        timer:Cancel()
        mstate.Consider=consider
        w.actor:RemoveEventCallback("attacked",attacked)
        print("[Upgrade] darkness",hits)
        assert(hits==0,"night work exposed the resident to darkness")
        assert(counts["local"]>0)
        print("[Upgrade] authority",counts["local"],counts.survival,counts.safety)
        print("[Upgrade] PASS",TheWorld.state.cycles-first)
    end
end)
"""


def run(replay=None):
    root = Path(tempfile.mkdtemp(prefix="wicker-upgrade-"))
    print(root, flush=True)
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    base = root / "baseline"
    base.mkdir()
    # Export only the mod and the offline launch files. Never touch the installed mod or Git checkout.
    if replay:
        # Copy only the isolated test cluster. Never roll back the source save.
        previous = Path(replay).resolve(strict=True)
        assert previous.name.startswith("wicker-upgrade-")
        log = (previous / "migrate.log").read_text(errors="replace")
        original = re.search(r"\]: \[Upgrade\] migrated\s+([A-F0-9]+)\s+1\s+2", log).groups()
        key, samples, mean, keys = re.search(r"\]: \[Upgrade\] checkpoint\s+(\S+)\s+(\d+)\s+(\S+)\s+(\d+)", log).groups()
        assert re.fullmatch(r"[a-zA-Z0-9/_,.\-]+", key)
        snapshot = re.findall(r"Serializing world: session/[A-F0-9]+/(\d+)", log)[-1]
        cluster = Path("state/DoNotStarveTogether/WickerTest")
        save = cluster / "Master/save/session" / original[0]
        assert (previous / save / snapshot).is_file()
        def newer(folder, names):
            if Path(folder) == previous / save:
                return [n for n in names if n.split(".")[0].isdigit() and int(n.split(".")[0]) > int(snapshot)]
            return []
        shutil.copytree(previous / cluster, root / cluster, ignore=newer)
        print("Rechecking isolated snapshot", original[0], snapshot, flush=True)
    else:
        archive = subprocess.check_output(["git", "archive", "2cea625", "autonomous_wickerbottom", "test-worldgen.lua",
                                           "run-isolated.sh", "playtest/performance.py"], cwd=PROJECT)
        subprocess.run(["tar", "-xf", "-", "-C", str(base)], input=archive, check=True)
    app = dedicated_bundle(installed_game(), root)
    with ExitStack() as locks:
        port = free_port(locks=locks, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_LEARNING="true", DST_TEST_PORT=str(port))
        for stage in (("restore",) if replay else ("old", "migrate", "restore")):
            with ExitStack() as stack:
                log = root / (stage + ".log")
                if stage == "old":
                    server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, base)
                else:
                    launch = app / "Contents/MacOS"
                    link = app / "Contents/mods/autonomous_wickerbottom"
                    link.symlink_to(PROJECT / link.name, target_is_directory=True)
                    stack.callback(link.unlink)
                    args = [sys.executable, "-u", str(PROJECT/"playtest/performance.py"), str(root/(stage+".jsonl")),
                            str(launch/DEDICATED), "-offline", "-skip_update_server_mods",
                            "-persistent_storage_root", str(root/"state"), "-conf_dir", "DoNotStarveTogether",
                            "-cluster", "WickerTest", "-shard", "Master", "-ugc_directory", str(root/"ugc")]
                    server = start(stack, args, log, env, launch)

                def expect(name, timeout=60):
                    line = wait_for(server, log, r"^\[[\d:]+\]: \[Upgrade\] " + name + r"[^\n]*", timeout)
                    print(line[0], flush=True)
                    return line[0].split()[3:]

                wait_for(server, log, r"TEST_HOME position=.*restored=" + ("false" if stage=="old" else "true"), 150)
                version = "0.3.28" if stage=="old" else "0.4.0"
                assert "Autonomous Wickerbottom) Version:"+version in log.read_text(errors="replace")
                if stage == "old":
                    send_script(server, OLD)
                    original = expect("saved")
                    assert original[1:] == ["1", "2"]
                elif stage == "migrate":
                    send_script(server, MIGRATED)
                    assert expect("migrated") == original
                    command(server, "TheSim:SetTimeScale(3)")
                    expect("quiet")
                    wait_for(server, log, r"TASK harvest completed", 100)
                    wait_for(server, log, r"TASK store completed", 100)
                    send_script(server, SAVE)
                    key, samples, mean, keys = expect("checkpoint")
                    assert re.fullmatch(r"[a-zA-Z0-9/_,.\-]+", key) and samples.isdigit()
                else:
                    if replay:
                        assert "Loading world: session/" + original[0] + "/" + snapshot in log.read_text(errors="replace")
                    send_script(server, RELOAD.replace("KEY040", key).replace("SAMPLES040", samples))
                    restored = expect("restored")
                    assert restored[0]==original[0] and int(restored[3])>=int(keys)
                    command(server, "TheSim:SetTimeScale(6)")
                    assert expect("darkness", 540) == ["0"]
                    expect("PASS", 5)
                    expect("authority", 5)


if __name__=="__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--replay", type=Path, help="Recheck a copy of a previous isolated upgrade checkpoint")
    run(parser.parse_args().replay)
