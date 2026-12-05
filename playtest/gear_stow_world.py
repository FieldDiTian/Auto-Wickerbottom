"""Run six equipment trials on one new offline DST server (python3 playtest/gear_stow_world.py)."""
from argparse import ArgumentParser
from contextlib import ExitStack
import json
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


SCENARIO = r'''
local w=TheWorld
assert(w.ismastersim and TheNet:IsDedicatedOfflineCluster() and not w:HasTag("cave"))
local owner=w.components.wicker_survivor
local actor=assert(owner.actor)
local inv=actor.components.inventory
local clock=w.net.components.clock
local trials={{"torch","dawn"},{"minerhat","dawn"},{"umbrella","rain"},{"eyebrellahat","rain"},
              {"umbrella","sun"},{"eyebrellahat","sun"}}
local r,task
local function worn()
    return inv:GetEquippedItem(r.item.components.equippable.equipslot)==r.item
end
local function slot()
    local overflow=inv:GetOverflowContainer()
    return inv:GetItemSlot(r.item) or overflow and overflow:GetItemSlot(r.item)
end
local function sunlight()
    if not w.state.isday or not actor:IsInLight() then return false end
    local x,y,z=actor.Transform:GetWorldPosition()
    for _,offset in ipairs({{22,0},{-22,0},{0,22},{0,-22}}) do
        if TheSim:GetLightAtPoint(x+offset[1],0,z+offset[2],.09)<.09 then return false end
    end
    return true
end
local function hotSun()
    local p=actor:GetPosition()
    return w.state.issummer and sunlight() and not w.state.israining
        and GetTemperatureAtXZ(p.x,p.z)>=actor.components.temperature.overheattemp
end
local function begin(index)
    local spec=trials[index]
    if not spec then
        task:Cancel()
        print("[GearTest] PASS all six native trials")
        return
    end
    r={index=index,name=spec[1],need=spec[2],phase="weather",start=GetTime()}
    w:PushEvent("ms_setseason",r.need=="sun" and "summer" or "autumn")
    -- Summer's first morning can still be cool. Stage sustained ambient heat.
    if r.need=="sun" then w.net.components.worldtemperature:SetTemperatureMod(0,82) end
    w:PushEvent("ms_setphase",r.need=="dawn" and "night" or "day")
    if r.need=="dawn" then w:PushEvent("ms_setmoonphase",{moonphase="new",iswaxing=true}) end
    w:PushEvent("ms_forceprecipitation",r.need=="rain")
    actor.components.temperature:SetTemperature(22)
    actor.components.moisture:SetPercent(r.need=="rain" and .55 or 0)
    actor.components.hunger:SetPercent(.98)
    print("[GearTest] START "..r.name.." "..r.need)
end
local function failure(reason)
    task:Cancel()
    print("[GearTest] FAIL "..r.name.." "..r.need.." phase="..r.phase.." "..reason)
end
actor:ListenForEvent("unequip",function(_,data)
    if not r or not r.item or data.item~=r.item then return end
    local action=actor:GetBufferedAction()
    local machine=owner.machine
    local step=machine.current and machine.current.inProgress
    local native=action and action.action==ACTIONS.UNEQUIP and action.invobject==r.item
    local stow=machine.pending and machine.pending.name=="STOW_UNUSED_GEAR" and step and step.trace.guid==r.item.GUID
    if not native and not stow then r.error="replaced or removed without its own native UNEQUIP"; return end
    if r.need=="dawn" and not sunlight() or r.need=="rain" and w.state.israining
        or r.need=="sun" and hotSun() then
        r.error="removed while protection was required"
        return
    end
    r.receipt=GetTime()
    print(string.format("[GearTest] UNEQUIP %s guid=%d day=%s rain=%s temp=%.2f",
        r.name,r.item.GUID,tostring(w.state.isday),tostring(w.state.israining),actor.components.temperature:GetCurrent()))
end)
local function poll()
    if not owner.machine or not r then return end
    if r.error then return failure(r.error) end
    local now=GetTime()
    if now-r.start>85 then return failure("timeout") end
    if actor.components.health:IsDead() or actor:HasTag("playerghost") then return failure("actor died") end
    if r.phase=="weather" then
        -- A forced night phase fades from daylight over several seconds.
        -- Establish an actual dark control before jumping the clock near dawn.
        local p=actor:GetPosition()
        local ready=r.need=="dawn" and w.state.isnight and not w.state.israining
                and TheSim:GetLightAtPoint(p.x+22,0,p.z,.05)<.05
            or r.need=="rain" and w.state.israining and w.state.isday
            or r.need=="sun" and hotSun()
        if not ready then return end
        if r.need=="sun" then actor.components.temperature:SetTemperature(actor.components.temperature.overheattemp-3) end
        r.item=assert(SpawnPrefab(r.name))
        local fuel=r.item.components.fueled
        inv:GiveItem(r.item)
        inv:Equip(r.item)
        if not worn() or not fuel or not fuel.consuming then return failure("could not stage working stock equipment") end
        if r.need=="dawn" then
            -- Advance only to the end of night. Normal clock updates produce dawn.
            clock:LongUpdate(math.max(0,clock:GetTimeUntilPhase("day")-12))
        end
        r.phase,r.equipped,r.initial="protect",now,fuel.currentfuel
        return
    end
    if not r.item:IsValid() then return failure("tested item lost") end
    local fuel=r.item.components.fueled
    if r.phase=="protect" then
        if not worn() then return failure("discarded protection during control period") end
        local protected=r.need=="dawn" and w.state.isnight and actor:IsInLight()
            or r.need=="rain" and w.state.israining and actor.components.moisture:GetWaterproofness()>.5
            or r.need=="sun" and hotSun() and r.item.components.insulator:IsType(SEASONS.SUMMER)
        if not protected then
            if now-r.equipped>3 then return failure("protection control could not be established") end
            r.since=nil
            return
        end
        r.since=r.since or now
        if now-r.since<5 then return end
        if fuel.currentfuel>=r.initial then return failure("equipped item did not spend fuel") end
        print(string.format("[GearTest] HELD %s %s guid=%d fuel=%.2f->%.2f",
            r.name,r.need,r.item.GUID,r.initial,fuel.currentfuel))
        r.phase="release"
        if r.need=="rain" then w:PushEvent("ms_forceprecipitation",false) end
        if r.need=="sun" then
            w.net.components.worldtemperature:SetTemperatureMod(1,0)
            w:PushEvent("ms_setseason","autumn")
            actor.components.temperature:SetTemperature(22)
        end
    elseif r.phase=="release" then
        if not r.receipt then return end
        if not sunlight() or w.state.israining or not slot() or worn() or fuel.consuming then
            return failure("native UNEQUIP did not put the inactive item in an inventory slot in clear daylight")
        end
        r.phase,r.stored,r.savedFuel="in_pack",now,fuel.currentfuel
    elseif r.phase=="in_pack" then
        if not slot() or worn() or fuel.consuming or math.abs(fuel.currentfuel-r.savedFuel)>.001 then
            return failure("item moved, re-equipped, or kept consuming in inventory")
        end
        if now-r.stored<8 then return end
        print(string.format("[GearTest] STORED %s %s guid=%d slot=%d fuel=%.2f->%.2f seconds=%.1f",
            r.name,r.need,r.item.GUID,slot(),r.savedFuel,fuel.currentfuel,now-r.stored))
        local finished=r.item
        r.item=nil
        finished:Remove() -- discard only this completed fixture before the next trial
        begin(r.index+1)
    end
end
task=w:DoPeriodicTask(.2,poll)
begin(1)
'''


def run(gift=False):
    run_dir = Path(tempfile.mkdtemp(prefix="wicker-gear-world-"))
    log = run_dir / "gear.log"
    print(log, flush=True)
    bundle = dedicated_bundle(installed_game(), run_dir)
    mode = "home" if gift else "forage"
    env = dict(os.environ, DST_APP=str(bundle), DST_TEST_MODE=mode, DST_TEST_PORT=str(free_port()))
    with ExitStack() as stack:
        server = start(stack, [str(PROJECT / "run-isolated.sh"), str(run_dir)], log, env, PROJECT)
        if gift:
            from farm_world import send
            wait_for(server, log, r"\[Wickerbot\] TEST_HOME position", 110)
            for fixture, tag in [("gear_gift", "GearGift"), ("gear_handoff", "GearHandoff")]:
                send(server, (PROJECT / f"playtest/fixtures/{fixture}.lua").read_text())
                result = wait_for(server, log, rf"^\[[\d:]+\]: \[{tag}\] (PASS|FAIL).*", 90)
                if result[1] != "PASS":
                    raise RuntimeError(f"{result[0]} ({log})")
                print(result[0], flush=True)
            return
        wait_for(server, log, r"Spawning player at:", 100)
        command(server, 'WICKER_GEAR_FIXTURE=""')
        for line in SCENARIO.splitlines():
            command(server, "WICKER_GEAR_FIXTURE=WICKER_GEAR_FIXTURE.." + json.dumps(line + "\n"))
        command(server, "assert(loadstring(WICKER_GEAR_FIXTURE))(); WICKER_GEAR_FIXTURE=nil")
        verdict = wait_for(server, log, r"^\[[\d:]+\]: \[GearTest\] (PASS|FAIL) (.*)$", 500)
        if verdict[1] != "PASS":
            raise RuntimeError(f"{verdict[2]} ({log})")
        print(verdict[0], flush=True)


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--gift", action="store_true", help="Exercise player-given equipment during a hound warning")
    run(parser.parse_args().gift)
