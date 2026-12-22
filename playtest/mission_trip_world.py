"""Mission journey (E11 travel step) on a fresh linked Master/Caves cluster.

Nothing drives her. The fixture sets a home fourteen units from a real
sinkhole (no icebox, so the ordinary bulb trip has no reason to leave),
gives her a miner hat, a pickaxe and travel food, and reads vanilla state
on both shards:

  1. seeing the sinkhole meets celestial_C003; the next node (C004, a
     criterion that only the cave shard can read) becomes the active
     stage through its travel step, and a journey request is published;
  2. the cave expedition takes the request as an ordinary round trip
     flagged with the node, and she descends by the vanilla MIGRATE;
  3. underground the rooms she stands in are recorded as facts;
  4. back home the step is re-judged from those facts: met when she stood
     in a light flower plain (the line advances), otherwise held with the
     journey's long backoff and the request withdrawn.

The sinkhole is chosen for the cave exit nearest to natural light flowers
that grow in a LightPlantField room. Which of the two endings happens
depends on the generated world; both are checked and the driver says
which one it saw.

    python3 playtest/mission_trip_world.py --again
"""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import re
import sys
import tempfile
import time

from bulb_shards_world import GROUND, cluster_files
from core_world import start
from farm_world import send
from launch import DEDICATED, PROJECT, dedicated_bundle, free_port, installed_game, wait_for

MARK = r"^\[[\d:]+\]: \[TripQA\] "
BOT = r"^\[[\d:]+\]: \[Wickerbot\] "
NODE = "celestial_C004"

# Caves: every active stair, with the distance to the nearest natural
# light flower growing in a LightPlantField room and the hostiles nearby.
CAVE_EXITS = """
local flowers={}
for _,v in pairs(Ents) do
    if v.prefab and v.prefab:find("^flower_cave") and v:IsValid() then
        local p=v:GetPosition()
        local id=TheWorld.Map:GetTopologyIDAtPoint(p.x,0,p.z)
        if id and id:find("LightPlantField",1,true) then flowers[#flowers+1]=p end
    end
end
local rows={}
for _,v in pairs(ShardPortals) do
    local m=v.components.worldmigrator
    if v.prefab=="cave_exit" and m:IsActive() then
        local p=v:GetPosition()
        local best=9999
        for _,q in ipairs(flowers) do best=math.min(best,math.sqrt(p:DistSq(q))) end
        local hostile=#TheSim:FindEntities(p.x,0,p.z,24,nil,{"INLIMBO","playerghost"},
            {"hostile","tentacle","mosquito","spiderden","frog","houndmound"})
        local own=TheWorld.Map:GetTopologyIDAtPoint(p.x,0,p.z)
        rows[#rows+1]={id=m.id,d=best,hostile=hostile,own=tostring(own)}
    end
end
table.sort(rows,function(a,b)
    if (a.hostile>0)~=(b.hostile>0) then return b.hostile>0 end
    return a.d<b.d
end)
local parts={}
for _,r in ipairs(rows) do parts[#parts+1]=string.format("%d:%d:%d",r.id,r.d,r.hostile) end
TheWorld._wickerTripRows=rows
print(string.format("[TripQA] field_flowers=%d exits=%s",#flowers,table.concat(parts,",")))
"""

# Master: the first sinkhole, in that order, that is linked and has open
# ground for a home beside it.
CHOOSE = GROUND + """
local function choose()
    for _,want in ipairs(QA_ORDER) do
        for _,v in pairs(ShardPortals) do
            local m=v.components.worldmigrator
            if (v.prefab=="cave_entrance" or v.prefab=="cave_entrance_open") and m:IsLinked()
                and Shard_IsWorldAvailable(m.linkedWorld) and m.receivedPortal==want then
                local q,d=openSpot(v:GetPosition(),14)
                if q then
                    TheWorld._wickerTripQA={portal=v,home=q,dir=d}
                    print(string.format("[TripQA] portal=%d exit=%d prefab=%s",m.id,m.receivedPortal,v.prefab))
                    return true
                end
            end
        end
    end
end
local probe
probe=TheWorld:DoPeriodicTask(.3,function() if choose() then probe:Cancel() end end)
"""

CAVE = """
local Facts=require("wicker_mission_facts")
local w=TheWorld.components.wicker_survivor
local travel=TheWorld.components.wicker_shard_travel
local stair
for _,v in pairs(ShardPortals) do
    if v.prefab=="cave_exit" and v.components.worldmigrator.id==QA_EXIT then stair=v end
end
assert(stair,"missing the chosen cave exit")
local previous,room
TheWorld:DoPeriodicTask(.5,function()
    local a=w.actor
    if not a or not a:IsValid() then return end
    if a~=previous then
        previous,room=a,nil
        local picks=0
        print(string.format("[TripQA] cave arrival epoch=%d from_exit=%.0f",travel.epoch,math.sqrt(a:GetDistanceSqToInst(stair))))
        a:ListenForEvent("picksomething",function(_,data)
            local plant=data and data.object
            if plant and plant.components.pickable and plant.components.pickable.product=="lightbulb" then picks=picks+1 end
        end)
        a:ListenForEvent("death",function() print("[TripQA] cave death") end)
        a:ListenForEvent("performaction",function(_,d)
            if d.action.action~=ACTIONS.MIGRATE then return end
            local f=Facts.Store()
            local names,field={},false
            for sh,set in pairs(f and f.rooms or {}) do
                for id in pairs(set) do
                    names[#names+1]=sh..":"..id
                    if id:find("LightPlantField",1,true) then field=true end
                end
            end
            table.sort(names)
            local _,bulbs=a.components.inventory:Has("lightbulb",1)
            print(string.format("[TripQA] cave MIGRATE target=%s picks=%d bulbs=%d field=%s rooms=%s",
                d.action.target.prefab,picks,bulbs,tostring(field),table.concat(names,",")))
        end)
    end
    local p=a:GetPosition()
    local id=TheWorld.Map:GetTopologyIDAtPoint(p.x,0,p.z)
    if id~=room then
        room=id
        print(string.format("[TripQA] cave room=%s from_exit=%.0f",tostring(id),math.sqrt(a:GetDistanceSqToInst(stair))))
    end
end)
print("[TripQA] cave probe ready")
"""

SURFACE = """
local q=TheWorld._wickerTripQA
local w=TheWorld.components.wicker_survivor
local a=w.actor
assert(a and a:IsValid() and a.prefab=="wickerbottom")
local g=TheWorld.components.wicker_hearth
assert(not g:GetHome())
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
local home,dir=q.home,q.dir
local pit=SpawnPrefab("firepit");pit.Transform:SetPosition(home:Get())
g:SetHome(pit:GetPosition())
for _,name in ipairs({"log","charcoal","flint","rocks","cutgrass","twigs","poop","fig","glommerfuel",
    "dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy","berries",
    "carrot","berries_juicy","preparedfood","goldnugget"}) do g:SetTarget(name,0) end
a:ClearBufferedAction()
a.components.locomotor:Stop()
a.Physics:Teleport((home+dir*1.5):Get())
local inv=a.components.inventory
for _,name in ipairs({"minerhat","pickaxe","smallmeat_dried","twigs","cutgrass","log"}) do
    local item=SpawnPrefab(name)
    if item.components.stackable then item.components.stackable:SetStackSize(name=="smallmeat_dried" and 4 or 8) end
    inv:GiveItem(item)
end
local travel=TheWorld.components.wicker_shard_travel
local last,previous,gate
TheWorld:DoPeriodicTask(.5,function()
    local current=w.actor
    local st=w.missionStage or {}
    local step=w.missionStep or {}
    local want=w.missionTrip
    local t=travel.trip
    local m=w.machine
    local line=string.format("stage=%s status=%s travel=%s step=%s:%s want=%s trip=%s mission=%s task=%s actor=%s epoch=%d",
        tostring(st.node),tostring(st.status),tostring(st.travel),tostring(step.index),tostring(step.status),
        tostring(want and want.node),tostring(t and t.phase),tostring(t and t.mission and t.mission.node),
        tostring(m and m.current and m.current.id),tostring(current~=nil),travel.epoch)
    if line~=last then last=line;print("[TripQA] state "..line.." | "..tostring(step.reason)) end
    if current and current:IsValid() and previous~=current then
        previous=current
        if travel.epoch>0 then
            local _,n=current.components.inventory:Has("lightbulb",1)
            print(string.format("[TripQA] back epoch=%d bulbs=%d alive=%s",travel.epoch,n,
                tostring(not current.components.health:IsDead())))
        end
        current:ListenForEvent("performaction",function(_,d)
            local act=d.action
            local target=act.target
            if act.action==ACTIONS.MIGRATE or act.action==ACTIONS.MINE and target and target.prefab=="cave_entrance" then
                print(string.format("[TripQA] %s target=%s range=%.1f",act.action.id,target.prefab,
                    math.sqrt(current:GetDistanceSqToInst(target))))
            end
        end)
    end
    -- The ordinary bulb trip's own gate, read once her household exists.
    if not gate and current and current._wickerBrain and current._wickerBrain.house then
        gate=true
        local h=current._wickerBrain.house
        local goal,pack,cold=require("wicker_light_fuel").ExpeditionBatch(h,h:counts())
        print(string.format("[TripQA] ordinary bulb trip goal=%d pack=%d cold=%d",goal,pack,cold))
    end
end)
print(string.format("[TripQA] surface fixture home=%.1f,%.1f entrance=%s distance=%.1f",home.x,home.z,q.portal.prefab,
    math.sqrt(a:GetDistanceSqToInst(q.portal))))
"""

# Asked a few seconds after the trip's own report, when the mission has
# been re-judged.
SETTLED = """
local w=TheWorld.components.wicker_survivor
local a=w.actor
local st=w.missionStage or {}
local step=w.missionStep or {}
local h=a and a._wickerBrain and a._wickerBrain.house
local held=h and h.stepMemory and h.stepMemory["celestial_C004#1"]
local reader=a and require("wicker_mission_facts").Reader(a)
local field=reader and reader.biome("cave",{"LightPlantField"},{})
-- A room she did stand in underground, read with the same rule kind.
print("[TripQA] stood room=QA_ROOM read="..tostring(reader and reader.biome("cave",{"QA_ROOM"},{})))
print(string.format("[TripQA] settled stage=%s status=%s focus=%s step=%s:%s want=%s trip=%s wait=%s field=%s alive=%s",
    tostring(st.node),tostring(st.status),tostring(st.focus),tostring(step.index),tostring(step.status),
    tostring(w.missionTrip and w.missionTrip.node),tostring(TheWorld.components.wicker_shard_travel.trip~=nil),
    tostring(held and held.wait),tostring(field),tostring(a and not a.components.health:IsDead())))
"""


def ports(stack, cache):
    """Two port groups. An offline shard binds its game port and the next
    one only, so when other test servers leave no two free groups of three,
    two free pairs will do."""
    for span in (3, 2):
        with ExitStack() as held:
            try:
                master = free_port(locks=held, cache=cache, span=span)
                cave = free_port(range(master, master + span), held, cache, use_requested=False, span=span)
            except RuntimeError:
                if span == 2:
                    raise
                continue
            stack.enter_context(held.pop_all())
            return master, cave


def run(again=False, limit=900):
    root = Path(tempfile.mkdtemp(prefix="wicker-mission-trip-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    (app / "Contents/mods/autonomous_wickerbottom").symlink_to(PROJECT / "autonomous_wickerbottom")
    binary = app / "Contents/MacOS" / DEDICATED
    logs = {name: root / f"{name}.log" for name in ("Master", "Caves")}
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    notes, failed = [], []

    def verdict(name, ok, detail=""):
        notes.append(("PASS " if ok else "FAIL ") + name + (" | " + detail if detail else ""))
        print(notes[-1], flush=True)
        if not ok:
            failed.append(name)

    try:
        with ExitStack() as stack:
            master_port, cave_port = ports(stack, cache)
            cluster_files(root, master_port, cave_port)
            servers = {}
            for name in logs:
                servers[name] = start(stack, [str(binary), "-offline", "-skip_update_server_mods",
                    "-persistent_storage_root", str(root/"state"), "-conf_dir", "DoNotStarveTogether",
                    "-cluster", "WickerBulbQA", "-shard", name, "-ugc_directory", str(root/f"ugc-{name}")],
                    logs[name], dict(os.environ), binary.parent)
            master, caves = servers["Master"], servers["Caves"]
            for name, remote in (("Master", "Caves"), ("Caves", "Master")):
                wait_for(servers[name], logs[name], rf"World .*\({remote}\) is now connected", 210)
            send(caves, CAVE_EXITS)
            found = wait_for(caves, logs["Caves"], MARK + r"field_flowers=(\d+) exits=([0-9:,]*)", 35)
            rows = [tuple(map(int, row.split(":"))) for row in found[2].split(",") if row]
            assert rows, "no active cave exit"
            send(master, "local QA_ORDER={" + ",".join(str(row[0]) for row in rows) + "}\n" + CHOOSE)
            choice = wait_for(master, logs["Master"], MARK + r"portal=(\d+) exit=(\d+) prefab=(\w+)", 35)
            reach = next(row for row in rows if row[0] == int(choice[2]))
            print(f"chosen exit {reach[0]}: nearest light flower plain flower {reach[1]} units away, "
                  f"{reach[2]} hostile nearby; sinkhole {choice[3]}", flush=True)
            send(caves, CAVE.replace("QA_EXIT", choice[2]))
            wait_for(caves, logs["Caves"], MARK + r"cave probe ready", 30)
            wait_for(master, logs["Master"], r"Spawning player at:", 45)
            send(master, SURFACE)
            wait_for(master, logs["Master"], MARK + r"surface fixture", 20)

            gate = wait_for(master, logs["Master"], MARK + r"ordinary bulb trip goal=(\d+)", 30)
            verdict("the ordinary bulb trip has no reason to leave", gate[1] == "0", gate[0].split("] ", 2)[-1])
            seen = wait_for(master, logs["Master"], BOT + r"MISSION fact seen cave_entrance\w* shard=surface", 60)
            wanted = wait_for(master, logs["Master"],
                MARK + rf"state stage={NODE} status=active travel=cave step=1:trip want={NODE} ", 90)
            verdict("seeing the sinkhole meets C003 and the cave node becomes the active stage by its travel step",
                    bool(seen and wanted), wanted[0].split("state ", 1)[-1])
            taken = wait_for(master, logs["Master"], MARK + rf"state .* trip=\w+ mission={NODE} ", 240)
            verdict("the cave expedition took the request as a trip flagged with the node", bool(taken),
                    taken[0].split("state ", 1)[-1])
            down = wait_for(master, logs["Master"], MARK + r"MIGRATE target=(cave_entrance_open) range=([\d.]+)", 420)
            verdict("she went down by the vanilla MIGRATE on the open sinkhole", bool(down), down[0].split("] ", 2)[-1])
            arrival = wait_for(caves, logs["Caves"], MARK + r"cave arrival epoch=(\d+)", 90)
            verdict("she arrived on the cave shard", bool(arrival), arrival[0].split("] ", 2)[-1])
            up = wait_for(caves, logs["Caves"], MARK + r"cave MIGRATE target=cave_exit picks=(\d+) bulbs=(\d+) field=(\w+) rooms=(\S*)", limit)
            field = up[3] == "true"
            print(f"cave leg: {up[1]} flowers picked, {up[2]} bulbs carried, stood in a light flower plain: {field}", flush=True)
            back = wait_for(master, logs["Master"], MARK + r"back epoch=(\d+) bulbs=(\d+) alive=(\w+)", 120)
            verdict("she came back to the surface alive", back[3] == "true", back[0].split("] ", 2)[-1])
            report = wait_for(master, logs["Master"],
                BOT + rf"STEP {NODE}#1 travel (cave done=true|failed: the cave trip came back without it.*)$", 300)
            time.sleep(6)
            stood = next((room.split(":", 1)[1] for room in up[4].split(",") if room.startswith("cave:")), "")
            send(master, SETTLED.replace("QA_ROOM", stood))
            settled = wait_for(master, logs["Master"],
                MARK + r"settled stage=(\S+) status=(\S+) focus=(\S+) step=(\S+) want=(\S+) trip=(\S+) wait=(\S+) field=(\S+) alive=(\S+)", 20)
            line = settled[0].split("settled ", 1)[-1]
            verdict("the trip is over and she is alive at home", settled[6] == "false" and settled[9] == "true", line)
            verdict("the facts she recorded underground are readable on the surface", settled[8] == str(field).lower(), line)
            room = wait_for(master, logs["Master"], MARK + r"stood room=(\S*) read=(\w+)", 10)
            verdict("a cave room she stood in reads as visited from the surface", bool(stood) and room[2] == "true",
                    room[0].split("] ", 2)[-1])
            if field:
                print("ENDING met: she stood in a light flower plain", flush=True)
                verdict("the step reported done from the cave facts", "done=true" in report[1], report[1])
                verdict("the line advanced past C004 and no journey is requested",
                        settled[1] != NODE and settled[5] == "nil", line)
            else:
                print("ENDING not met: no light flower plain within the expedition's reach", flush=True)
                verdict("the step reported the trip came back without it", "came back without it" in report[1], report[1])
                verdict("the step is held with the journey backoff and the request is withdrawn",
                        settled[1] == NODE and settled[4] == "1:backoff" and settled[5] == "nil" and settled[7] == "240", line)
                if again:
                    offset = len(logs["Master"].read_text(errors="replace"))
                    retry = None
                    try:
                        retry = wait_for(master, logs["Master"], MARK + rf"state stage={NODE} .* want={NODE} ", 330, offset)
                    except RuntimeError as error:
                        print(error, flush=True)
                    verdict("after the wait the journey is requested again", bool(retry),
                            retry[0].split("state ", 1)[-1] if retry else "")
    except (AssertionError, RuntimeError, StopIteration) as error:
        verdict("the run reached its end", False, str(error))
    lines = []
    for name in ("Master", "Caves"):
        if not logs[name].exists():
            continue
        for row in logs[name].read_text(errors="replace").splitlines():
            if "RemoteCommandInput" in row:
                continue
            if any(key in row for key in ("[TripQA]", "] STEP ", "] MISSION ", "] RELAY ", "LUA ERROR", "BULB_")):
                lines.append(name + " " + row.split("]: ", 1)[-1])
    out = root / "summary.txt"
    out.write_text("\n".join(lines + notes) + "\n")
    print(out)
    print("FAIL" if failed else "PASS", flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    options = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    options.add_argument("--again", action="store_true", help="when the trip comes back without the plains, wait for the next request")
    options.add_argument("--limit", type=float, default=900, help="seconds allowed underground")
    args = options.parse_args()
    sys.exit(run(args.again, args.limit))
