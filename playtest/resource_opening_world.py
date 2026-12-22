"""Check a forecast pickup before supplying the current structure's stone."""
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def run():
    root = Path(tempfile.mkdtemp(prefix="wicker-opening-world-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    log = root / "opening.log"
    with ExitStack() as stack:
        cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
        cache.mkdir(parents=True, exist_ok=True)
        port = free_port(locks=stack, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(port))
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"Spawning player at:", 100)
        # Begin at a chosen site. Leave the two structures, decisions, action
        # picker, debit and collection to the resident. No gold stock target.
        command(server, """
local r=TheWorld.components.wicker_survivor
local a=r.actor local p=a:GetPosition()
local hearth=TheWorld.components.wicker_hearth
hearth:SetHome(p)
r.atlas=r.atlas or {version=1,session=TheWorld.meta.session_identifier,shard="surface",keys={},cells={},peers={}}
r.atlas.settle={stage="build",site={x=p.x,z=p.z},chose=0}
r.craftPermissions={firepit=1,researchlab=1}
OPQA={a=a,p=p}
OPQA.give=function(k,n)
 local v=assert(SpawnPrefab(k)) if n>1 then v.components.stackable:SetStackSize(n) end
 a.components.inventory:GiveItem(v)
end
for k,n in pairs({axe=1,pickaxe=1,meat_dried=5,log=12,torch=1,twigs=8,cutgrass=8,flint=5}) do OPQA.give(k,n) end
OPQA.gold=SpawnPrefab("goldnugget")
OPQA.gold.Transform:SetPosition(p.x+1,0,p.z)
a:ListenForEvent("buildstructure",function(_,data)
 if data.item then OPQA[data.item.prefab]=data.item print("[OpeningQA] BUILT",data.item.prefab) end
end)
print("[OpeningQA] READY")
TheSim:SetTimeScale(3)
""".replace("\n", " "))
        wait_for(server, log, r"\[Wickerbot\] PICKUP goldnugget \+1", 35)
        command(server, """
local q=OPQA local r=TheWorld.components.wicker_survivor
local facts=q.a._wickerBrain.house.resourcePlanFacts
assert(not q.firepit and r.atlas.settle.stage=="build")
assert(facts.due.rocks and not facts.due.goldnugget and facts.total.goldnugget)
assert(q.gold:IsValid() and q.gold.components.inventoryitem:GetGrandOwner()==q.a)
print("[OpeningQA] FORECAST_CONFIRMED")
q.give("rocks",20)
""".replace("\n", " "))
        wait_for(server, log, r"\]: \[OpeningQA\] FORECAST_CONFIRMED", 6)
        wait_for(server, log, r"\]: \[OpeningQA\] BUILT\s+researchlab\b", 55)
        command(server, """
local q=OPQA
assert(q.firepit:IsValid() and q.researchlab:IsValid())
assert(not q.gold:IsValid() and not q.a.components.inventory:Has("goldnugget",1))
print("[OpeningQA] CONFIRMED")
""".replace("\n", " "))
        wait_for(server, log, r"\]: \[OpeningQA\] CONFIRMED", 6)
    print("PASS forecast gold in bag before stone supply, then native firepit and researchlab")


if __name__ == "__main__":
    run()
