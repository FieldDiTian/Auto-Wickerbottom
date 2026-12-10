"""Profile the resident on an isolated, offline test home.

The macOS dedicated server's wall clock advances in 62.5 ms steps, too coarse
to time one decision. This harness samples the Lua VM every N instructions
instead, attributes the samples to mod functions (self and inclusive), and
counts the engine's spatial queries the mod issues. Run from the project root:

    python3 -B playtest/profile_world.py --seconds 240

It starts its own temporary server and leaves any running game untouched.
"""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import re
import tempfile
import time

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, send_script, wait_for

PROFILER = r"""
local P={self={},incl={},files={},brain=0,total=0,ticks=0,tickSamples={},queries={},taskSamples={}}
WICKER_PROFILE=P
local inBrain=false
local MOD="autonomous_wickerbottom"
local function src(info) return ((info.source or "?"):gsub("^@",""):gsub("^.*/scripts/",""):gsub("^.*autonomous_wickerbottom/","")) end
local function key(info) return src(info)..":"..(info.linedefined or 0) end
local function hook()
    P.total=P.total+1
    if inBrain then P.brain=P.brain+1 end
    local seen={}
    for level=2,40 do
        local info=debug.getinfo(level,"S")
        if not info then break end
        local src=info.source or ""
        if src:find(MOD,1,true) then
            local k=key(info)
            if level==2 then P.self[k]=(P.self[k] or 0)+1 end
            if not seen[k] then seen[k]=true; P.incl[k]=(P.incl[k] or 0)+1 end
            local file=k:match("^(.-):%d+$")
            if file and not seen[file] then seen[file]=true; P.files[file]=(P.files[file] or 0)+1 end
        elseif level==2 then
            P.self["[engine] "..key(info)]=(P.self["[engine] "..key(info)] or 0)+1
        end
    end
end
local function wrap(object,name,label)
    local mt=getmetatable(object)
    local index=mt and mt.__index
    local native=type(index)=="table" and index[name]
    if type(native)~="function" then print("[WickerProfile] cannot wrap "..label) return end
    index[name]=function(self,...)
        if self==object then
            local row=P.queries[label] or {calls=0,results=0,brain=0,callers={}}
            P.queries[label]=row
            row.calls=row.calls+1
            local info=debug.getinfo(2,"Sl")
            local where=info and (src(info)..":"..(info.currentline or 0)) or "?"
            row.callers[where]=(row.callers[where] or 0)+1
            if inBrain then row.brain=row.brain+1 end
            local r={native(self,...)}
            if type(r[1])=="table" then row.results=row.results+#r[1] end
            return unpack(r)
        end
        return native(self,...)
    end
end
wrap(TheSim,"FindEntities","TheSim:FindEntities")
wrap(TheWorld.Map,"GetEntitiesOnTileAtPoint","Map:GetEntitiesOnTileAtPoint")
wrap(TheWorld.Map,"IsPassableAtPoint","Map:IsPassableAtPoint")
wrap(TheWorld.Pathfinder,"IsClear","Pathfinder:IsClear")
local perf=TheWorld._wickerPerformance
local Performance=getmetatable(perf)
perf.Tick=function(self,brain)
    local before=P.brain
    inBrain=true
    Performance.Tick(self,brain)
    inBrain=false
    P.ticks=P.ticks+1
    local m=brain.machine
    local task=m.current and m.current.id or m.mode or "?"
    local used=P.brain-before
    P.taskSamples[task]=(P.taskSamples[task] or 0)+used
    P.tickSamples[#P.tickSamples+1]=used
end
debug.sethook(hook,"",SAMPLE_EVERY)
print("[WickerProfile] STARTED every="..SAMPLE_EVERY)
"""

REPORT = r"""
debug.sethook()
local P=WICKER_PROFILE
local function top(t,n,label)
    local rows={}
    for k,v in pairs(t) do rows[#rows+1]={k,v} end
    table.sort(rows,function(a,b) return a[2]>b[2] end)
    print("[WickerProfile] == "..label)
    for i=1,math.min(n,#rows) do print(string.format("[WickerProfile] %6d %5.1f%% %s",rows[i][2],100*rows[i][2]/math.max(1,P.total),rows[i][1])) end
end
table.sort(P.tickSamples)
local n=#P.tickSamples
local sum=0 for _,v in ipairs(P.tickSamples) do sum=sum+v end
print(string.format("[WickerProfile] SUMMARY total=%d brain=%d (%.1f%%) ticks=%d mean=%.1f p95=%s max=%s",
    P.total,P.brain,100*P.brain/math.max(1,P.total),n,sum/math.max(1,n),tostring(P.tickSamples[math.max(1,math.ceil(n*.95))]),tostring(P.tickSamples[n])))
top(P.taskSamples,20,"brain samples by task")
top(P.files,30,"inclusive by file")
top(P.incl,45,"inclusive by function")
top(P.self,30,"self by function")
for k,v in pairs(P.queries) do
    print(string.format("[WickerProfile] QUERY %s calls=%d in_brain=%d results=%d",k,v.calls,v.brain,v.results))
    local rows={}
    for c,n in pairs(v.callers) do rows[#rows+1]={c,n} end
    table.sort(rows,function(a,b) return a[2]>b[2] end)
    for i=1,math.min(12,#rows) do print(string.format("[WickerProfile]   %7d %s",rows[i][2],rows[i][1])) end
end
print("[WickerProfile] DONE")
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--seconds", type=int, default=240, help="real seconds to sample")
    parser.add_argument("--every", type=int, default=1000, help="VM instructions between samples")
    parser.add_argument("--timescale", type=float, default=2.0)
    parser.add_argument("--mode", default="home", choices=["home", "forage"])
    opts = parser.parse_args()
    root = Path(tempfile.mkdtemp(prefix="wicker-profile-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE=opts.mode, DST_TEST_PORT=str(free_port()))
    log = root / "profile.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"\[Wickerbot\] (TEST_HOME position|TASK )", 150)
        time.sleep(10)
        send_script(server, "SAMPLE_EVERY=%d\n" % opts.every + PROFILER)
        wait_for(server, log, r"\[WickerProfile\] STARTED", 20)
        command(server, "TheSim:SetTimeScale(%g)" % opts.timescale)
        time.sleep(opts.seconds)
        send_script(server, REPORT)
        wait_for(server, log, r"\[WickerProfile\] DONE", 60)
    text = log.read_text(errors="replace")
    for line in text.splitlines():
        if "[WickerProfile]" in line or "[WickerPerf]" in line and '"timing"' in line:
            print(re.sub(r"^\[[\d:]+\]: ", "", line)[:400])
        elif re.search(r"\[Wickerbot\] TASK \S+ (selected|completed|failed)", line):
            print(re.sub(r"^\[[\d:]+\]: ", "", line)[:200])


if __name__ == "__main__":
    main()
