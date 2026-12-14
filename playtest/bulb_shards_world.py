"""Run a fresh linked Master/Caves cluster and observe two native lightbulb harvests of 80 and 40."""
import argparse
from contextlib import ExitStack
import os
from pathlib import Path
import re
import secrets
import socket
import tempfile
import sys

from core_world import start
from farm_world import send
from launch import DEDICATED, PROJECT, dedicated_bundle, free_port, installed_game, wait_for


def cluster_files(root, master_port, cave_port):
    base = root / "state" / "DoNotStarveTogether" / "WickerBulbQA"
    base.mkdir(parents=True)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        s.bind(("127.0.0.1", 0))
        shard_port = s.getsockname()[1]
    (base / "cluster.ini").write_text(f"""[GAMEPLAY]
game_mode = survival
pause_when_empty = false
max_players = 2
[NETWORK]
cluster_name = Wicker Bulb Shard QA
lan_only_cluster = true
offline_cluster = true
[SHARD]
shard_enabled = true
bind_ip = 127.0.0.1
master_ip = 127.0.0.1
master_port = {shard_port}
cluster_key = {secrets.token_hex(24)}
[MISC]
console_enabled = true
""")
    for name, port, preset in (("Master", master_port, "SURVIVAL_TOGETHER"), ("Caves", cave_port, "DST_CAVE")):
        shard = base / name
        shard.mkdir()
        (shard / "server.ini").write_text(f"""[NETWORK]
server_port = {port}
[SHARD]
is_master = {"true" if name == "Master" else "false"}
name = {name}
[STEAM]
master_server_port = {port+1}
authentication_port = {port+2}
""")
        (shard / "worldgenoverride.lua").write_text(
            f'return {{ override_enabled=true, preset="{preset}", overrides={{ resettime="none" }} }}\n')
        (shard / "modoverrides.lua").write_text(
            'return {autonomous_wickerbottom={enabled=true,configuration_options={mode="forage",test_auto_summon=true}}}\n')
    return base


GROUND = """
local function pass(p)
    return TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and TheWorld.Map:IsPassableAtPoint(p:Get())
        and not TheWorld.Map:IsPointNearHole(p)
        and not TheWorld.Map:IsGroundTargetBlocked(p)
end
local function clear(p,q)
    return TheWorld.Pathfinder:IsClear(p.x,0,p.z,q.x,0,q.z,{ignorewalls=false,allowocean=false})
end
local function openSpot(p,r)
    for i=0,31 do
        local angle=i*PI/16
        local d=Vector3(math.cos(angle),0,math.sin(angle))
        local q=p+d*r
        if pass(q) and pass(q+d*1.5) and pass(q+Vector3(-d.z*2,0,d.x*2)) and clear(p+d*2,q)
            and #TheSim:FindEntities(q.x,0,q.z,24,nil,{"INLIMBO","playerghost"},{"hostile","tentacle","mosquito","spiderden","frog","houndmound"})==0 then
            return q,d
        end
    end
end
"""

CHOOSE = GROUND + """
local function choose()
    local best,pos,dir
    for _,v in pairs(ShardPortals) do
        local m=v.components.worldmigrator
        if (v.prefab=="cave_entrance" or v.prefab=="cave_entrance_open") and m:IsLinked() and Shard_IsWorldAvailable(m.linkedWorld)
            and QA_EXITS[tostring(m.receivedPortal)]
            and (not best or m.id<best.components.worldmigrator.id) then
            local q,d=openSpot(v:GetPosition(),14)
            if q then best,pos,dir=v,q,d end
        end
    end
    if not best then return end
    TheWorld._wickerBulbQA={portal=best,home=pos,dir=dir}
    local m=best.components.worldmigrator
    print(string.format("[BulbQA] portal=%d exit=%d source=%s",m.id,m.receivedPortal,TheShard:GetShardId()))
    return true
end
local probe
probe=TheWorld:DoPeriodicTask(.3,function() if choose() then probe:Cancel() end end)
"""

CAVE_GROUND = GROUND + """
local function solidRoute(from,to)
    local delta=to-from
    local n=math.max(1,math.ceil(delta:Length()))
    for i=0,n do
        local p=from+delta*(i/n)
        if not TheWorld.Map:IsAboveGroundAtPoint(p:Get()) or TheWorld.Map:IsPointNearHole(p) then return false end
    end
    -- A stock PICK can stop on either side of its plant. Keep the bulk-yield fixture
    -- clear of a visual cave lip even when the light flower itself has solid ground.
    for i=0,7 do
        local angle=i*PI/4
        local q=to+Vector3(2.5*math.cos(angle),0,2.5*math.sin(angle))
        if not TheWorld.Map:IsAboveGroundAtPoint(q:Get()) then return false end
    end
    return true
end
local function patchPoints(e)
    local p=e:GetPosition()
    local points={}
    for sector=0,7 do
        local angle=sector*PI/4
        local dir=Vector3(math.cos(angle),0,math.sin(angle))
        local side=Vector3(-dir.z,0,dir.x)
        local near=p+dir*3.4
        if pass(near) then
            for row=0,5 do
                for col=-1,1 do
                    local q=p+dir*(6+row*1.7)+side*(col*1.45)
                    if pass(q) and clear(near,q) and solidRoute(near,q) and
                        #TheSim:FindEntities(q.x,0,q.z,19,nil,{"INLIMBO","playerghost"},
                            {"hostile","tentacle","mosquito","spiderden","frog","houndmound"})==0 then
                        table.insert(points,{pt=q,cluster=sector})
                    end
                end
            end
        end
    end
    return points
end
"""

CAVE_SITES = CAVE_GROUND + """
local ids={}
local sites={}
for _,v in pairs(ShardPortals) do
    local m=v.components.worldmigrator
    if v.prefab=="cave_exit" and m:IsActive() then
        local points=patchPoints(v)
        if #points>=66 then
            table.insert(ids,tostring(m.id))
            sites[m.id]=points
        end
    end
end
TheWorld._wickerBulbSites=sites
print("[BulbQA] safe paired exits="..table.concat(ids,","))
"""

CONTINUITY = """
local function pack(a)
    if not a then return 0,-1 end
    local inv=a.components.inventory
    local _,marker=inv:Has("trinket_6",1)
    local tools=inv:FindItems(function(v) return v.prefab=="pickaxe" end)
    return marker,tools[1] and tools[1].components.finiteuses:GetUses() or -1
end
local last
TheWorld:DoPeriodicTask(.15,function()
    local t=TheWorld.components.wicker_shard_travel
    local a=TheWorld.components.wicker_survivor.actor
    local ownerState=t.epoch*2+(a and 1 or 0)
    if last~=ownerState and t.epoch>0 then
        last=ownerState
        local marker,uses=pack(a)
        print(string.format("[BulbQA] ownership epoch=%d actor=%d marker=%d pickuses=%d",t.epoch,a and a.GUID or 0,marker,uses))
    end
end)
"""

CAVE = GROUND + """
local e
for _,v in pairs(ShardPortals) do
    if v.prefab=="cave_exit" and v.components.worldmigrator.id==QA_EXIT and v.components.worldmigrator:IsActive() then e=v;break end
end
assert(e,"missing active matching cave exit")
local candidates=assert(TheWorld._wickerBulbSites[QA_EXIT])
local planted={}
-- Two bulbs per stock flower. Leave enough ripe plants for both trips.
local plants=66
for i=1,plants do
    local row=candidates[1+math.floor((i-1)*#candidates/plants)]
    local flower=SpawnPrefab("flower_cave_double")
    flower.Transform:SetPosition(row.pt:Get())
    assert(flower.components.pickable:CanBePicked() and flower.components.pickable.numtoharvest==2)
    planted[flower]=row.cluster
end
local previous
TheWorld:DoPeriodicTask(.15,function()
    local a=TheWorld.components.wicker_survivor.actor
    if not a or not a:IsValid() or a==previous then return end
    previous=a
    local epoch=TheWorld.components.wicker_shard_travel.epoch
    local _,start=a.components.inventory:Has("lightbulb",1)
    print(string.format("[BulbQA] cave arrival actor=%d epoch=%d bulbs=%d",a.GUID,epoch,start))
    local picks,total=0,0
    a:ListenForEvent("picksomething",function(_,data)
        local plant=data and data.object
        if not plant or not plant.components.pickable or plant.components.pickable.product~="lightbulb" then return end
        -- Native picksomething precedes GiveItem; inspect the actual bag next tick.
        local _,before=a.components.inventory:Has("lightbulb",1)
        local id,cluster=plant.GUID,planted[plant] or -1
        a:DoTaskInTime(0,function()
            local _,after=a.components.inventory:Has("lightbulb",1)
            local gained=after-before
            picks,total=picks+1,total+gained
            print(string.format("[BulbQA] PICK epoch=%d flower=%d cluster=%d picked=%d gain=%d total=%d carried=%d",
                epoch,id,cluster,picks,gained,total,after))
        end)
    end)
    a:ListenForEvent("performaction",function(_,d)
        if d.action.action==ACTIONS.MIGRATE then
            print(string.format("[BulbQA] cave exit epoch=%d target=%s range=%.1f picked=%d",epoch,
                d.action.target.prefab,math.sqrt(a:GetDistanceSqToInst(d.action.target)),total))
        end
    end)
end)
print(string.format("[BulbQA] cave patch ready plants=%d ripe=%d stair=%d",plants,2*plants,e.GUID))
""" + CONTINUITY

SURFACE = """
local q=TheWorld._wickerBulbQA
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
assert(g.targets.lightbulb==nil,"test the default stock policy")
for _,name in ipairs({"log","charcoal","flint","rocks","cutgrass","twigs","poop","fig","glommerfuel",
    "dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy","berries",
    "carrot","berries_juicy","preparedfood","goldnugget"}) do g:SetTarget(name,0) end
local ice=SpawnPrefab("icebox");ice.Transform:SetPosition((home+Vector3(-dir.z*2.5,0,dir.x*2.5)):Get())
q.fridge=ice
a:ClearBufferedAction()
a.components.locomotor:Stop()
a.Physics:Teleport((home+dir*1.5):Get())
local inv=a.components.inventory
for _,name in ipairs({"minerhat","pickaxe","smallmeat_dried","twigs","cutgrass","log"}) do
    local item=SpawnPrefab(name)
    if item.components.stackable then item.components.stackable:SetStackSize(name=="smallmeat_dried" and 4 or 8) end
    inv:GiveItem(item)
end
local _,bulbs=inv:Has("lightbulb",1)
assert(bulbs==0)
local marker=SpawnPrefab("trinket_6")
inv:GiveItem(marker)
local first=a:GetPosition()
local departed,away,returned,delivered={},{},{},{}
local deadline=GetTime()+120
local previous
TheWorld:DoPeriodicTask(.25,function()
    local travel=TheWorld.components.wicker_shard_travel
    local current=w.actor
    local epoch=travel.epoch
    if current and current:IsValid() and previous~=current then
        previous=current
        current:ListenForEvent("performaction",function(_,d)
            local act=d.action
            if act.action==ACTIONS.MIGRATE then
                local distance=math.sqrt(current:GetDistanceSqToInst(act.target))
                if current:GetPosition():Dist(first)>6 and distance<6 and act.target.prefab=="cave_entrance_open" then
                    departed[travel.epoch+1]=true
                end
                print(string.format("[BulbQA] surface entrance epoch=%d target=%s range=%.1f walked=%.1f",
                    travel.epoch+1,act.target.prefab,distance,current:GetPosition():Dist(first)))
            end
        end)
    end
    if not current then away[epoch]=true end
    if current and epoch>0 and not returned[epoch] then
        local _,n=current.components.inventory:Has("lightbulb",1)
        returned[epoch]=true
        print(string.format("[BulbQA] surface return actor=%d epoch=%d carried=%d alive=%s",current.GUID,epoch,n,
            tostring(not current.components.health:IsDead())))
    end
    if current and returned[epoch] and departed[epoch-1] and away[epoch-1] and not delivered[epoch]
        and not current.components.health:IsDead() and travel.trip==nil then
        delivered[epoch]=true
        local _,n=ice.components.container:Has("lightbulb",1)
        local _,held=current.components.inventory:Has("lightbulb",1)
        local slots={}
        for slot,item in pairs(ice.components.container.slots) do
            if item.prefab=="lightbulb" then slots[#slots+1]=item.components.stackable:StackSize() end
        end
        table.sort(slots)
        print(string.format("[BulbQA] settled epoch=%d fridge=%d carried=%d stacks=%s",epoch,n,held,table.concat(slots,",")))
    end
    if GetTime()>deadline then
        deadline=GetTime()+30
        local task=w.machine and w.machine.current
        print("[BulbQA] progress",epoch,current,task and task.id,travel.trip and travel.trip.picked)
    end
end)
print(string.format("[BulbQA] surface fixture home=%.1f,%.1f, entrance=%d startingdistance=%.1f",home.x,home.z,q.portal.GUID,math.sqrt(a:GetDistanceSqToInst(q.portal))))
""" + CONTINUITY


# Simulate a teammate using a full stack, leaving 38 in the fridge and 2 carried.
USE_TEAM_STOCK = """
local c=TheWorld._wickerBulbQA.fridge.components.container
local _,before=c:Has("lightbulb",1)
assert(before==78)
c:ConsumeByName("lightbulb",40)
local _,after=c:Has("lightbulb",1)
assert(after==38)
print(string.format("[BulbQA] team used one stack before=%d after=%d",before,after))
"""

MARK = r"^\[[\d:]+\]: \[BulbQA\] "


def verify_trip(servers,logs,arrival,expected,initial):
    home_epoch=arrival+1
    final=wait_for(servers["Master"],logs["Master"],
        MARK+rf"settled epoch={home_epoch} fridge=(\d+) carried=(\d+) stacks=([\d,]*)",360)
    assert (int(final[1]),int(final[2]))==(78,2), final[0]
    assert list(map(int,final[3].split(",")))==[38,40], final[0]
    surface=logs["Master"].read_text(errors="replace")
    cave=logs["Caves"].read_text(errors="replace")
    assert re.search(MARK+rf"surface return actor=\d+ epoch={home_epoch} carried={initial+expected} alive=true",surface,re.M)
    assert re.search(MARK+rf"cave arrival actor=\d+ epoch={arrival} bulbs={initial}\b",cave,re.M)
    rows=re.findall(MARK+rf"PICK epoch={arrival} flower=(\d+) cluster=(-?\d+) picked=(\d+) gain=(\d+) total=(\d+) carried=(\d+)",cave,re.M)
    assert rows and len(set(row[0] for row in rows))==len(rows)
    actual=0
    for index,(_,_,picks,gain,total,carried) in enumerate(rows,1):
        actual+=int(gain)
        assert int(gain)>0 and (int(picks),int(total),int(carried))==(index,actual,initial+actual)
    assert actual==expected, (actual,expected)
    assert re.search(MARK+rf"cave exit epoch={arrival} target=cave_exit range=[\d.]+ picked={expected}\b",cave,re.M)
    marker=r" actor=[1-9]\d* marker=1 pickuses=(\d+)"
    packed=re.search(MARK+rf"ownership epoch={arrival}"+marker,cave,re.M)
    returned=re.search(MARK+rf"ownership epoch={home_epoch}"+marker,surface,re.M)
    assert packed and returned and packed[1]==returned[1]
    for name,epoch in (("Master",arrival),("Caves",home_epoch)):
        wait_for(servers[name],logs[name],MARK+rf"ownership epoch={epoch} actor=0",6)
    print(f"PASS native trip {arrival}: {len(rows)} PICK actions, {actual} new bulbs, 78 refrigerated, 2 carried",flush=True)


FROZEN_HOME = """
local ward=SpawnPrefab("deerclopseyeball_sentryward")
local side=Vector3(-dir.z,0,dir.x)
ward.Transform:SetPosition((home+side*7):Get())
ward.components.temperatureoverrider:Enable()
a.components.temperature:SetTemperature(45)
local plant=SpawnPrefab("lunarthrall_plant")
plant.Transform:SetPosition((home-side*5):Get())
local frozen=plant.components.freezable
local shade=require("wicker_brightshade")
local hazard=require("wicker_route_hazards")
local safe=require("wicker_field_safety").SafeAt
assert(hazard.At(home.x,home.z)=="brightshade" and not safe(a,home))
frozen:Freeze(360)
assert(frozen:IsFrozen() and not hazard.At(home.x,home.z) and safe(a,home))
frozen:Thaw(360)
assert(frozen:IsThawing() and not shade.Near(home) and safe(a,home))
local t=GetTemperatureAtXZ(home.x,home.z)
assert(t<0)
print("[BulbQA] frozen home ready ambient="..t)
local confirm
confirm=TheWorld:DoPeriodicTask(.25,function()
    if not w.actor or not w.lastPlayerOrder or w.playerOrder then return end
    confirm:Cancel()
    assert(frozen:IsFrozen() and not hazard.At(home.x,home.z))
    frozen:Unfreeze()
    assert(not frozen:IsFrozen() and shade.Near(home)==plant and hazard.At(home.x,home.z)=="brightshade")
    assert(not safe(w.actor,home))
    print("[BulbQA] danger restored after unfreeze")
end)
"""


def run(diagnose=False, order=False, frozen_home=False, cold_start=False):
    frozen_home = frozen_home or cold_start
    order = order or frozen_home
    root = Path(tempfile.mkdtemp(prefix="wicker-bulb-shards-"))
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    (app / "Contents/mods/autonomous_wickerbottom").symlink_to(PROJECT / "autonomous_wickerbottom")
    binary = app / "Contents/MacOS" / DEDICATED
    logs = {name: root / f"{name}.log" for name in ("Master", "Caves")}
    cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True, exist_ok=True)
    with ExitStack() as stack:
        master_port = free_port(locks=stack, cache=cache)
        cave_port = free_port(range(master_port, master_port + 3), stack, cache, use_requested=False)
        cluster_files(root, master_port, cave_port)
        servers = {}
        for name in logs:
            servers[name] = start(stack, [str(binary), "-offline", "-skip_update_server_mods",
                "-persistent_storage_root", str(root/"state"), "-conf_dir", "DoNotStarveTogether",
                "-cluster", "WickerBulbQA", "-shard", name, "-ugc_directory", str(root/f"ugc-{name}")],
                logs[name], dict(os.environ), binary.parent)
        master, caves = servers["Master"], servers["Caves"]
        try:
            for name, remote in (("Master","Caves"),("Caves","Master")):
                wait_for(servers[name],logs[name],rf"World .*\({remote}\) is now connected",210)
            send(caves,CAVE_SITES)
            exits=wait_for(caves,logs["Caves"],r"^\[[\d:]+\]: \[BulbQA\] safe paired exits=([0-9,]+)",35)
            ids="{"+",".join('["'+n+'"]=true' for n in exits[1].split(','))+"}"
            send(master,"local QA_EXITS="+ids+"\n"+CHOOSE)
            choice=wait_for(master,logs["Master"],r"^\[[\d:]+\]: \[BulbQA\] portal=(\d+) exit=(\d+) source=(\d+)",35)
            send(caves,CAVE.replace("QA_EXIT",choice[2]))
            wait_for(caves,logs["Caves"],r"^\[[\d:]+\]: \[BulbQA\] cave patch ready",30)
            wait_for(master,logs["Master"],r"Spawning player at:",45)
            setup=SURFACE
            if frozen_home:
                setup+=FROZEN_HOME
            if cold_start:
                setup+="""
local vest=SpawnPrefab("trunkvest_winter")
assert(inv:GiveItem(vest))
if pit.components.burnable:IsBurning() then pit.components.burnable:Extinguish() end
a.components.temperature:SetTemperature(18)
local gate=q.portal:GetPosition()
local probe
probe=TheWorld:DoPeriodicTask(1,function()
    if not a:IsValid() or w.actor~=a then probe:Cancel();return end
    if not a._wickerBrain then return end
    local body=a.components.temperature
    local check=require("wicker_climate").WorkTrip(a._wickerBrain.house,home,17,{point=gate})
    print(string.format("[BulbQA] body=%.1f local=%.1f insulation=%.1f forecast=%s",
        body:GetCurrent(),GetLocalTemperature(a),body:GetInsulation(),check and check.direction or "clear"))
end)
a:ListenForEvent("equip",function(_,data)
    if data.item==vest then print("[BulbQA] winter vest equipped") end
end)
"""
            if order:
                setup+="""
local issuer=SpawnPrefab("wilson")
issuer.userid="OU_bulborder"
issuer.Transform:SetPosition(TheWorld._wickerBulbQA.home:Get())
issuer.components.inventory:Open()
local guide=SpawnPrefab("wicker_command_quill")
issuer.components.inventory:GiveItem(guide)
local orders=require("wicker_player_orders")
local box=SpawnPrefab("treasurechest")
box.Transform:SetPosition((home-dir*2):Get())
-- This run starts after the mining tool has already been sorted at home.
local pick=assert(inv:FindItem(function(v) return v.prefab=="pickaxe" end))
inv:DropItem(pick,true,true,(home-dir*3))
assert(not pick.components.inventoryitem.owner)
for slot=1,inv:GetNumSlots() do
    if not inv:GetItemInSlot(slot) then
        local stack=SpawnPrefab("rocks")
        stack.components.stackable:SetStackSize(stack.components.stackable.maxsize)
        inv:GiveItem(stack,slot)
    end
end
local issue
issue=TheWorld:DoPeriodicTask(FRAMES,function()
    if not a._wickerBrain or not require("wicker_guide_inventory").HeldBy(guide,issuer) then return end
    issue:Cancel()
    a._wickerBrain.house:RefreshScene()
    assert(require("wicker_light_fuel").BulbPackRoom(a._wickerBrain.house)==0,"expected a full pack")
    local ok,message=orders.Issue(issuer,guide,"bulbs",{quantity=40})
    assert(ok,message)
    print("[BulbQA] accepted order for 40")
end)
local check
check=TheWorld:DoPeriodicTask(.25,function()
    local w=TheWorld.components.wicker_survivor
    if not w.playerOrder and w.lastPlayerOrder then
        assert(w.lastPlayerOrder:find("40/40",1,true),w.lastPlayerOrder)
        assert(box.components.container:Has("rocks",40),"must unload before leaving")
        print("[BulbQA] order completed 40/40")
        check:Cancel()
    end
end)
"""
            send(master,setup)
            wait_for(master,logs["Master"],r"^\[[\d:]+\]: \[BulbQA\] surface fixture",20)
            if order:
                if frozen_home:
                    wait_for(master,logs["Master"],MARK+r"frozen home ready ambient=-",15)
                wait_for(master,logs["Master"],MARK+r"accepted order for 40",15)
                if cold_start:
                    wait_for(master,logs["Master"],r"^\[[\d:]+\]: \[Wickerbot\] BULB_CLIMATE order=\d+ risk=cold",40)
                    wait_for(master,logs["Master"],MARK+r"winter vest equipped",35)
                wait_for(master,logs["Master"],MARK+r"order completed 40/40",240)
                trace=logs["Master"].read_text()
                assert re.search(r"^\[[\d:]+\]: \[Wickerbot\] PICKUP pickaxe \+1",trace,re.M)
                assert "product=pickaxe " not in trace
                receipt=wait_for(master,logs["Master"],MARK+r"settled epoch=2 fridge=40 carried=(\d+) stacks=40",15)
                kept=int(receipt[1])
                picks=re.findall(MARK+r"PICK epoch=1 flower=(\d+) .* gain=(\d+)",logs["Caves"].read_text(),re.M)
                # Wild singles and doubles may mix. Stop as soon as the last
                # whole flower covers the order and two lighting reserves.
                total=sum(int(n) for _,n in picks)
                assert picks and len({plant for plant,_ in picks})==len(picks)
                assert total-int(picks[-1][1])<42<=total and total==40+kept
                if frozen_home:
                    wait_for(master,logs["Master"],MARK+r"danger restored after unfreeze",10)
                    print("PASS cold home, storage and tool pickup during thaw, danger restored on unfreeze")
                print(f"PASS guide order, native cave harvest of {total}, 40 delivered to fridge and {kept} retained for light")
                return
            verify_trip(servers,logs,1,80,0)
            send(master,USE_TEAM_STOCK)
            wait_for(master,logs["Master"],MARK+r"team used one stack before=78 after=38",8)
            verify_trip(servers,logs,3,40,2)
        except (AssertionError, RuntimeError) as exc:
            if diagnose:
                print(f"{exc}\nThe two isolated consoles remain available. Use Master or Caves followed by Lua, or q.", flush=True)
                for line in sys.stdin:
                    if line.strip() == "q":
                        break
                    name, _, lua = line.strip().partition(" ")
                    if name in servers and lua:
                        send(servers[name], lua)
            raise



if __name__ == "__main__":
    options = argparse.ArgumentParser(description=__doc__)
    options.add_argument("--diagnose", action="store_true", help="keep the isolated consoles open after a failed check")
    options.add_argument("--order", action="store_true", help="test the player-issued order through both shards")
    options.add_argument("--frozen-home", action="store_true", help="issue the order in an Ice Crystaleyezer zone beside a frozen Brightshade")
    options.add_argument("--cold-start", action="store_true", help="also require native cold protection before departure")
    args=options.parse_args()
    run(args.diagnose,args.order,args.frozen_home,args.cold_start)
