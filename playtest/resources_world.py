"""Reproduce resource work through the normal scheduler on an isolated DST server."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import tempfile

from core_world import start
from launch import PROJECT, command, dedicated_bundle, free_port, installed_game, wait_for


def run(include_werepig):
    root = Path(tempfile.mkdtemp(prefix="wicker-resources-world-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="forage", DST_TEST_PORT=str(free_port()))
    log = root / "resources.log"
    with ExitStack() as stack:
        server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
        wait_for(server, log, r"Spawning player at:", 100)
        command(server, """
local a=TheWorld.components.wicker_survivor.actor
WRT={a=a,p=a:GetPosition(),h=TheWorld.components.wicker_hearth}
WRT.spawn=function(name,pos)
 local v=assert(SpawnPrefab(name)) v.Transform:SetPosition(pos:Get()) return v
end
WRT.give=function(name,n,owner)
 local v=assert(SpawnPrefab(name)) if n>1 then v.components.stackable:SetStackSize(n) end
 return (owner or a.components.inventory):GiveItem(v)
end
for _,id in ipairs({"log","charcoal","flint","rocks","cutgrass","twigs","lightbulb","poop","fig","glommerfuel","dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy","preparedfood"}) do WRT.h:SetTarget(id,0) end
WRT.chest=WRT.spawn("treasurechest", WRT.p+Vector3(1,0,0))
WRT.h:SetHome(WRT.spawn("firepit", WRT.p+Vector3(-2,0,0)):GetPosition())
WRT.give("shovel",1,WRT.chest.components.container)
WRT.give("axe",1,WRT.chest.components.container)
WRT.give("poop",1,WRT.chest.components.container)
WRT.give("meat_dried",6)
for _,v in ipairs(TheSim:FindEntities(WRT.p.x,0,WRT.p.z,30,{"pickable"},{"INLIMBO"})) do if v.components.pickable then v.components.pickable:MakeEmpty() end end
for i=0,71 do local theta=i*math.pi/36 local pos=WRT.p+Vector3(39*math.cos(theta),0,39*math.sin(theta))
 if TheWorld.Map:IsPassableAtPoint(pos:Get()) and TheWorld.Pathfinder:IsClear(WRT.p.x,0,WRT.p.z,pos.x,0,pos.z,{}) then WRT.wild=pos break end end
assert(WRT.wild,"no clear land for fixture")
WRT.g=WRT.spawn("grass",WRT.wild)
WRT.h:SetTarget("dug_grass",1)
print("[ResourceTest] WILD_GRASS")
TheSim:SetTimeScale(4)
""".replace("\n", " "))
        # A single native chest visit can include other stacks. The task
        # label names only the first one. Verify the actual contents below.
        wait_for(server, log, r"action=STORE_dug_grass|HOUSEWORK STORE dug_grass x[1-9]", 65)
        command(server, """
local c=WRT.chest.components.container
assert(c:Has("dug_grass",1),"the dug tuft never entered home storage")
WRT.oak=WRT.spawn("evergreen_burnt",WRT.wild+Vector3(1.5,0,0))
WRT.h:SetTarget("charcoal",1)
print("[ResourceTest] RETURNED_GRASS")
""".replace("\n", " "))
        wait_for(server, log, r"PICKUP charcoal \+", 55)
        # The offline fixture has no player to answer a crafting question.
        # Set up a prior approval only for the recipe exercised below.
        command(server, """
local resident=TheWorld.components.wicker_survivor
resident.craftPermissions=resident.craftPermissions or {}
resident.craftPermissions.treegrowthsolution=1
WRT.tree=WRT.spawn("oceantree_tall",WRT.p+Vector3(6,0,2))
WRT.lab=WRT.spawn("researchlab2",WRT.p+Vector3(4,0,-2))
WRT.give("fig",2,WRT.chest.components.container)
WRT.give("glommerfuel",1,WRT.chest.components.container)
WRT.vine=WRT.spawn("oceanvine",WRT.p+Vector3(6,0,-2))
WRT.vine.components.pickable:FinishGrowing()
WRT.h:SetTarget("fig",3)
print("[ResourceTest] START_TREE")
""".replace("\n", " "))
        wait_for(server, log, r"HOUSEWORK ADVANCE_TREE_GROWTH oceantree succeeded", 50)
        wait_for(server, log, r"HOUSEWORK PICK oceanvine succeeded", 30)
        command(server, """
assert(WRT.tree.supertall_growth_progress==1)
assert(WRT.tree:HasTag("no_force_grow"))
local figs=WRT.a.components.inventory:Has("fig",1) or WRT.chest.components.container:Has("fig",1)
assert(figs,"no fig collected")
print("[ResourceTest] CONFIRMED")
""".replace("\n", " "))
        wait_for(server, log, r"^\[[\d:]+\]: \[ResourceTest\] CONFIRMED", 8)
        print("PASS delivered a transplant, obtained charcoal, crafted tree fertilizer, harvested fig", flush=True)
        if not include_werepig:
            return
        command(server, """
local h=WRT.h
h:SetTarget("fig",0)
local field
for r=48,66,3 do for i=0,71 do
 local t=i*math.pi/36 local pt=WRT.p+Vector3(r*math.cos(t),0,r*math.sin(t))
 if not field and TheWorld.Map:IsPassableAtPoint(pt:Get()) and TheWorld.Pathfinder:IsClear(WRT.p.x,0,WRT.p.z,pt.x,0,pt.z,{}) and
 #TheSim:FindEntities(pt.x,0,pt.z,22,nil,{"INLIMBO"},{"pig","hostile","structure","beefalo"})==0 then field=pt break end
end end
assert(field,"no isolated pig in reachable pasture")
WRT.pig=WRT.spawn("pigman",field)
WRT.give("monstermeat",4,WRT.chest.components.container)
WRT.give("petals",8,WRT.chest.components.container)
WRT.pig:ListenForEvent("oneat",function(p,data)
 local w=p.components.werebeast
 print("[ResourceTest] PIG_EATS",data.food.prefab,w.triggeramount,p:HasTag("werepig"))
end)
WRT.pig:ListenForEvent("transformwere",function() print("[ResourceTest] TRANSFORMED") end)
h:SetTarget("poop",7)
print("[ResourceTest] START_PIG")
""".replace("\n", " "))
        wait_for(server, log, r"^\[[\d:]+\]: \[ResourceTest\] TRANSFORMED", 80)
        wait_for(server, log, r"^\[[\d:]+\]: \[ResourceTest\] PIG_EATS\s+petals\s+\d+\s+true", 30)
        command(server, 'local p=WRT.pig local pos=p:GetPosition() local ok=false for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,8,{"_inventoryitem"},{"INLIMBO"})) do ok=ok or v.prefab=="poop" end assert(ok,"no manure on ground") print("[ResourceTest] MANURE_CONFIRMED")')
        wait_for(server, log, r"^\[[\d:]+\]: \[ResourceTest\] MANURE_CONFIRMED", 8)
    print("PASS four native feeds, werepig transformation and manure production")



if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--werepig", action="store_true", help="also exercise native pig simulation with zero clients")
    run(parser.parse_args().werepig)
