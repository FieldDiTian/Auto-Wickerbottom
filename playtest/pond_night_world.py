"""Test nearby pond animals and a fixed fire's real light with zero network clients."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from farm_world import send
from launch import PROJECT, dedicated_bundle, free_port, installed_game, wait_for


POND_ENCOUNTER = """
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
TheSim:SetTimeScale(2)
local s=TheWorld.components.wicker_survivor
local a=s.actor
local h=TheWorld.components.wicker_hearth:GetHome()
local p
for r=30,54,6 do
    for i=0,15 do
        local q=h+Vector3(r*math.cos(i*PI/8),0,r*math.sin(i*PI/8))
        if TheWorld.Map:IsPassableAtPoint(q:Get()) and not TheWorld.Map:IsPointNearHole(q)
            and not TheWorld.Map:IsGroundTargetBlocked(q) then
            local clear=true
            for j=0,7 do
                local x,z=q.x+9*math.cos(j*PI/4),q.z+9*math.sin(j*PI/4)
                if not TheWorld.Map:IsPassableAtPoint(x,0,z) or not TheWorld.Pathfinder:IsClear(q.x,0,q.z,x,0,z,{}) then clear=false;break end
            end
            if clear then p=q;break end
        end
    end
    if p then break end
end
assert(p,"expected an open patch for the live animal approach")
a.Physics:Teleport(p:Get())
local frog,bug=SpawnPrefab("frog"),SpawnPrefab("mosquito")
frog.entity:SetCanSleep(false)
bug.entity:SetCanSleep(false)
frog.Physics:Teleport(p.x+6,0,p.z+2)
bug.Physics:Teleport(p.x+13,0,p.z-2)
local start=GetTime()
local preexisting={}
for _,entry in ipairs(s.history) do preexisting[entry]=true end
local attacked=false
local function hit(_,data)
    if data and (data.target==frog or data.target==bug) then attacked=true end
end
a:ListenForEvent("onhitother",hit)
local probe
probe=TheWorld:DoPeriodicTask(.2,function()
    local completed=false
    for _,r in ipairs(s.history) do
        if not preexisting[r] and r.task=="survive_pond_animals" and r.action=="RETREAT_POND" and r.event=="step" then completed=true end
    end
    if completed and not attacked and not a.components.health:IsDead()
        and a:GetDistanceSqToInst(frog)>9*9 and a:GetDistanceSqToInst(bug)>22*22 then
        probe:Cancel()
        a:RemoveEventCallback("onhitother",hit)
        local fd=math.sqrt(a:GetDistanceSqToInst(frog))
        local md=math.sqrt(a:GetDistanceSqToInst(bug))
        frog:Remove();bug:Remove()
        print(string.format("[PondNight] native retreat cleared both animals in %.1f seconds without counterattacking (frog %.1f, mosquito %.1f)",GetTime()-start,fd,md))
    end
end)
"""


NIGHT_FIRE = """
local s=TheWorld.components.wicker_survivor
local a=s.actor
local _,pit=TheWorld.components.wicker_test_site.resolveHome()
local p=pit:GetPosition()
local inv=a.components.inventory
local portable=require("wicker_dark").Portable
local depot=SpawnPrefab("treasurechest")
depot.Transform:SetPosition(p.x+85,0,p.z+35)
for _,v in ipairs(inv:FindItems(function(v)
    return portable[v.prefab] or v.prefab=="cutgrass" or v.prefab=="twigs"
end)) do
    local item=inv:RemoveItem(v,true)
    if item then depot.components.container:GiveItem(item) end
end
TheWorld:PushEvent("ms_setclocksegs",{day=4,dusk=2,night=10})
TheWorld:PushEvent("ms_setphase","night")
pit.components.fueled:DoDelta(TUNING.LARGE_FUEL*3)
local pt=FindWalkableOffset(p,0,1.6,16,true,false)
assert(pt,"expected an accessible side of the firepit")
a.Physics:Teleport(p.x+pt.x,0,p.z+pt.z)
local start=GetTime()
local sample,lit,minimum=0,0,math.huge
local hits=0
local function onHit(_,data)
    if data and data.stimuli=="darkness" then hits=hits+1 end
end
a:ListenForEvent("attacked",onHit)
local probe
probe=TheWorld:DoPeriodicTask(.2,function()
    if GetTime()-start>2 then
        sample=sample+1
        minimum=math.min(minimum,TheSim:GetLightAtPoint(p.x,0,p.z,.09))
        local carried=false
        for _,worn in pairs(inv.equipslots) do
            if portable[worn.prefab] then carried=true end
        end
        local fx=pit.components.burnable.fxchildren[1]
        local source=fx and fx.components.firefx and fx.components.firefx.light
        if source and not source:IsAsleep() and source.entity:GetParent()==pit
            and source:GetPosition():Dist(p)<.05 and not carried
            and a:IsInLight() and not a.components.grue.level then lit=lit+1 end
    end
    if GetTime()-start>22 then
        probe:Cancel()
        a:RemoveEventCallback("attacked",onHit)
        if minimum>=.09 and lit==sample and hits==0 and not a.components.health:IsDead() and pit.components.burnable:IsBurning() then
            print(string.format("[PondNight] zero clients, burning firepit, native light %.3f, protected samples %d/%d",minimum,lit,sample))
        else print("[PondNight] fire exposure failed",minimum,lit,sample) end
    end
end)
TheSim:SetTimeScale(3)
"""


def run(case="all"):
    root = Path(tempfile.mkdtemp(prefix="wicker-pond-escape-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage" if case == "clear" else "home", DST_TEST_PORT=str(free_port()))
    log = root / "test.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        if case == "clear":
            wait_for(server, log, r"Spawning player at:", 120)
            fixture = PROJECT / "playtest" / "fixtures" / "frog_irrigation.lua"
            offset = len(log.read_text(errors="replace"))
            send(server, fixture.read_text())
            result = wait_for(server, log, r"^\[[\d:]+\]: \[PondClearQA\] PASS.*", 180, offset=offset)
            print(result[0], flush=True)
            return
        wait_for(server, log, r"\[Wickerbot\] TEST_HOME position", 110)
        for name, source, expected in (("pond", POND_ENCOUNTER, "native retreat cleared both"),
                                       ("fire", NIGHT_FIRE, "zero clients, burning firepit")):
            if case in ("all", name):
                offset = len(log.read_text(errors="replace"))
                send(server, source)
                result = wait_for(server, log, r"^\[[\d:]+\]: \[PondNight\] " + expected + r".*", 55, offset=offset)
                print(result[0], flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=("all", "pond", "fire", "clear"), default="all")
    run(parser.parse_args().case)
