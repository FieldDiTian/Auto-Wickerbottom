"""Exercise autonomous recovery in one disposable offline DST home, without a client."""
from contextlib import ExitStack
import os
from pathlib import Path
import re
import tempfile

from core_world import start
from farm_world import send
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, scenario_command, wait_for


# Run both lifecycle transitions in the same shard, without a client. Test
# the resident component entry points, leaving ritual UI to separate tests.
LIFECYCLE = """
assert(TheNet:IsDedicatedOfflineCluster())
local c=TheWorld.components
local o,t=c.wicker_survivor,c.wicker_shard_travel
local a=assert(o.actor)
local f=c.wicker_test_site.frame
local point={x=f.x,z=f.z}
local orders=require("wicker_player_orders")
for _,kind in ipairs({"till","tend","standby"}) do
    assert(orders.Scripted("lifecycle",kind,point))
end
local first,second=o.playerOrder.id,o.orderQueue[1].id
assert(t:SetOnline(false))
assert(not o.actor and o.record and o.offline)
assert(t:SetOnline(true))
assert(o.actor and o.actor~=a and o.playerOrder.id==first and o.orderQueue[1].id==second and o.standby)
print("[ResidentTest] rejoined with orders",first,second)
local resumed=o.actor
assert(t:Dismiss(resumed,require("wicker_quill_dismiss").DropPossessions))
assert(not t:HasSummoned() and not o.actor and not o.machine and not o.record and not o.taskState)
assert(t:TrySummon(point))
local fresh=assert(o.actor)
assert(fresh~=resumed and not o.playerOrder and not o.standby and not o.moveOrder and not o.meals)
assert(not o.orderQueue or #o.orderQueue==0)
assert(o.playerOrderSerial==second)
print("[ResidentTest] fresh resident, no old orders or checkpoints")
local timer
timer=TheWorld:DoPeriodicTask(.1,function()
    local m=o.machine
    if m and m.current and m.current.confirmed>0 then
        assert(o.actor==fresh and not o.playerOrder and not o.standby and not o.moveOrder)
        assert(m.current.id~="player_order" and m.current.id~="standby" and m.current.id~="force_move")
        timer:Cancel()
        print("[ResidentTest] PASS confirmed new autonomous step",m.current.id,m.current.confirmed)
    end
end)
"""


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-architecture-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    log = root / "console.log"
    with ExitStack() as stack:
        port = free_port(locks=stack, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="home", DST_TEST_PORT=str(port),
                   DST_TEST_AUTO_SUMMON="true", DST_TEST_LEARNING="false")
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"^\[[\d:]+\]: \[Wickerbot\] TEST_HOME position=", 150)
        failures = []
        for name in ("wet_return", "ghost"):
            # Stage exposure before the first ordinary action. Teleporting during
            # an existing walk can take her out of the cold before she reacts.
            command(server, 'assert(TheNet:IsDedicatedOfflineCluster()) ' + scenario_command(name))
            if name == "wet_return":
                command(server, 'TheSim:SetTimeScale(3)')
            prefix = r"^\[[\d:]+\]: \[WickerScenario\] "
            # Do not match the server echo of a console command.
            verdict = wait_for(server, log, prefix + r"(?:" + re.escape(name) +
                               r" #\d+ (PASS|FAIL|INCOMPLETE)|REFUSED " + re.escape(name) + r")[^\n]*", 135)
            print(verdict[0], flush=True)
            if verdict[1] != "PASS":
                failures.append(name)
        if failures:
            raise SystemExit("No verified recovery for " + ", ".join(failures))
        send(server, LIFECYCLE)
        verdict = wait_for(server, log, r"^\[[\d:]+\]: \[ResidentTest\] PASS [^\n]*", 75)
        print(verdict[0], flush=True)


if __name__ == "__main__":
    run()
