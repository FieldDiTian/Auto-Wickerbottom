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


# A lunar frog in front with five others flanking the survivor. Keep
# ordinary player health, native aggro, combat and real buffered walks.
POND_GROUP = POND_ENCOUNTER.split("local frog,bug")[0] + """
TheSim:SetTimeScale(1)
local group={}
local start=GetTime() local before=a.components.health.currenthealth
for i,t in ipairs({{3,0},{-6,0},{0,7},{0,-7},{6,5},{6,-5}}) do
 local v=SpawnPrefab(i==1 and "lunarfrog" or "frog")
 v.entity:SetCanSleep(false)
 v.Physics:Teleport(p.x+t[1],0,p.z+t[2])
 group[i]=v
end
group[1].components.combat:SetTarget(a)
local old=nil local count=0 local furthest=0 local hit=0
a:ListenForEvent("attacked",function() hit=hit+1 end)
local check
check=TheWorld:DoPeriodicTask(.12,function()
 local act=a:GetBufferedAction()
 if act and old~=act and act.wickerStep=="RETREAT_POND" then
  count=count+1 old=act
  local len=a:GetPosition():Dist(act:GetActionPoint())
  print("[PondGroup] leg",count,len,act.wickerRetreat.between)
  assert(len<=10.1)
 end
 local nearest=100
 for _,v in ipairs(group) do nearest=math.min(nearest,math.sqrt(a:GetDistanceSqToInst(v))) end
 local pos=a:GetPosition()
 furthest=math.max(furthest,p:Dist(pos))
 local dt=GetTime()-start
 if dt>15 or a.components.health:IsDead() or (count>=1 and not require("wicker_pond_threat").Observe(a) and nearest>10) then
  check:Cancel()
  print("[PondGroup] result",dt,before,a.components.health.currenthealth,hit,nearest,furthest,count)
  assert(not a.components.health:IsDead() and nearest>10 and count>0)
  print("[PondNight] escaped six frogs")
 end
end)
"""


# Four native horsemen can share a pursuit past the normal sight radius.
KNIGHTS = POND_GROUP.split("local group={}")[0] + """
local group={}
local start=GetTime() local before=a.components.health.currenthealth
assert(not a.components.health:IsInvincible())
for i,t in ipairs({{8,0},{9,-2},{11,1},{13,2}}) do
 local v=SpawnPrefab("knight_yoth")
 v.entity:SetCanSleep(false)
 v.Physics:Teleport(p.x+t[1],0,p.z+t[2])
 group[i]=v
 v.components.combat:SetTarget(a)
end
local old=nil local count=0 local furthest=0 local hit=0
a:ListenForEvent("attacked",function() hit=hit+1 end)
local check local safe
check=TheWorld:DoPeriodicTask(.2,function()
 local act=a:GetBufferedAction()
 local near=1000 local active=0
 for _,v in ipairs(group) do if v:IsValid() and v.components.combat.target==a then
  active=active+1 near=math.min(near,v:GetPosition():Dist(a:GetPosition()))
 end end
 furthest=math.max(furthest,a:GetPosition():Dist(p))
 if act and old~=act then
  count=count+1 old=act
  print("[KnightQA] step",count,act.wickerStep or act.action.id,math.floor(a:GetPosition():Dist(p)),math.floor(near),active,a.components.health.currenthealth)
 end
 assert(not a:HasTag("playerghost") and not a.components.health:IsDead(),"died during knight pursuit")
 if active==0 and count>0 and a._wickerPursuer==nil then
  safe=safe or GetTime()
  if GetTime()-safe>5 then
   print("[KnightQA] escaped",furthest,hit,before,a.components.health.currenthealth,GetTime()-start)
   check:Cancel()
  end
 else safe=nil end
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
        if case in ("group", "knights"):
            offset = len(log.read_text(errors="replace"))
            send(server, POND_GROUP if case == "group" else KNIGHTS)
            expected = r"\[PondNight\] escaped six frogs" if case == "group" else r"\[KnightQA\] escaped"
            result = wait_for(server, log, r"^\[[\d:]+\]: " + expected + ".*", 90, offset=offset)
            print(result[0], flush=True)
            return
        for name, source, expected in (("pond", POND_ENCOUNTER, "native retreat cleared both"),
                                       ("fire", NIGHT_FIRE, "zero clients, burning firepit")):
            if case in ("all", name):
                offset = len(log.read_text(errors="replace"))
                send(server, source)
                result = wait_for(server, log, r"^\[[\d:]+\]: \[PondNight\] " + expected + r".*", 55, offset=offset)
                print(result[0], flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=("all", "pond", "group", "knights", "fire", "clear"), default="all")
    run(parser.parse_args().case)
