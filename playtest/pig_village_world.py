"""Observe a native manure run to the nearest active pig, its werepig fight and the loot deposited at home."""
import argparse
import os
import tempfile
from pathlib import Path
from contextlib import ExitStack
from core_world import start
from launch import PROJECT,dedicated_bundle,free_port,installed_game,wait_for
from farm_world import send

SETUP = """
local o=TheWorld.components.wicker_survivor
local a=o.actor
local h=TheWorld.components.wicker_hearth
local start=a:GetPosition()
local target=REQUESTED_BATCH
local function place(name,pt)
    local v=assert(SpawnPrefab(name)); v.Transform:SetPosition(pt:Get()); return v
end
local function safe(p)
    return TheWorld.Map:IsAboveGroundAtPoint(p:Get()) and TheWorld.Map:IsPassableAtPoint(p:Get()) and not TheWorld.Map:IsPointNearHole(p)
        and #TheSim:FindEntities(p.x,0,p.z,16,nil,{"INLIMBO"},{"hostile","beehive","pig","beefalo","pond","tentacle"})==0
end
local home,site,restingSite
local function test(c)
    if not safe(c) then return end
    for i=0,23 do
        local direction=Vector3(math.cos(i*math.pi/12),0,math.sin(i*math.pi/12))
        local good=true
        for d=8,110,8 do if not safe(c+direction*d) then good=false;break end end
        if good and TheWorld.Pathfinder:IsClear(c.x,0,c.z,(c+direction*PIG_DISTANCE).x,0,(c+direction*PIG_DISTANCE).z,{ignorewalls=false}) then
            home,site,restingSite=c,c+direction*PIG_DISTANCE,c+direction*86;return true
        end
    end
end
if not test(start) then
    for _,n in ipairs(TheWorld.topology.nodes) do if test(Vector3(n.x,0,n.y)) then break end end
end
assert(home and site,"no clear PIG_DISTANCE-unit pig fixture")
local pit=place("firepit",home); h:SetHome(pit:GetPosition())
local chest=place("treasurechest",home+Vector3(2,0,1))
-- Keep the idle control far away even when testing a pig beside the house.
local pig=place("pigman",restingSite+Vector3(0,0,2))
a.Physics:Teleport((home+Vector3(0,0,3)):Get())
for _,key in ipairs({"preparedfood","log","twigs","cutgrass","rocks","flint","charcoal","lightbulb","dug_grass","dug_sapling","dug_berrybush","dug_berrybush2","dug_berrybush_juicy","fig","glommerfuel","goldnugget","pigskin","meat","poop"}) do h:SetTarget(key,0) end
local function give(name,n,inv,fraction)
    local v=assert(SpawnPrefab(name)); if v.components.stackable then v.components.stackable:SetStackSize(n) end
    if fraction then v.components.perishable:SetPercent(fraction) end
    (inv or a.components.inventory):GiveItem(v);return v
end
give("pickaxe",1);give("meat_dried",12);give("rock_avocado_fruit",8,chest.components.container)
give("monstermeat",4,chest.components.container)
give("spear",1,chest.components.container);give("footballhat",1,chest.components.container)
local salt
local meals={petals=0,lightbulb=0,rock_avocado_fruit_ripe=0}
local combat={hits=0,eating=0,pulls=0,maxDist=0,minHp=a.components.health.currenthealth,loot={}}
h:SetTarget("meat",0);h:SetTarget("pigskin",0)
-- Listeners go on the pig that stays awake (see the watch below).
local function trackCombat()
pig:ListenForEvent("attacked",function(v,data)
    if data.attacker~=a or not v:HasTag("werepig") then return end
    local gear=a.components.combat:GetWeapon()
    assert(gear and gear.components.weapon,"bare-handed werepig attack")
    if combat.hits>0 and combat.maxDist>combat.lastDist+1 then combat.pulls=combat.pulls+1 end
    combat.lastDist=a:GetPosition():Dist(v:GetPosition())
    combat.maxDist=combat.lastDist
    combat.hits=combat.hits+1
    local sg=v.sg.currentstate and v.sg.currentstate.name
    local hp=v.components.health.currenthealth
    if hp>0 and hp<1 then combat.fractionalHit=combat.hits end
    print("[PigVillageQA] HIT",combat.hits,gear.prefab,sg,combat.lastDist,hp,combat.pulls)
end)
-- The target's attacked listener may have entered its hit/death state first.
-- onattackother records the target state just before the native hit resolves.
a:ListenForEvent("onattackother",function(_,data)
    if data.target==pig and pig.sg.currentstate.name=="eat" then combat.eating=combat.eating+1 end
end)
pig:ListenForEvent("death",function(_,data) combat.killer=data.afflicter==a end)
pig:ListenForEvent("loot_prefab_spawned",function(_,data)
    local v=data.loot
    combat.loot[v.prefab]=(combat.loot[v.prefab] or 0)+1
    print("[PigVillageQA] LOOT",v.prefab,combat.loot[v.prefab])
end)
pig:DoPeriodicTask(3*FRAMES,function()
    if combat.hits>0 and not pig.components.health:IsDead() then
        combat.maxDist=math.max(combat.maxDist,a:GetPosition():Dist(pig:GetPosition()))
    end
    combat.minHp=math.min(combat.minHp,a.components.health.currenthealth)
end)
end
h:SetTarget("rock_avocado_fruit_ripe",1)
TheWorld:PushEvent("ms_setclocksegs",{day=16,dusk=0,night=0})
TheWorld:PushEvent("ms_setphase","day")
local nMines,stage,last,idleUntil=0,0
a:ListenForEvent("working",function(_,d) if d.target and d.target.prefab=="rock_avocado_fruit" then nMines=nMines+1 end end)
local function trackMeals()
pig:ListenForEvent("oneat",function(v,data)
    local name=data.food.prefab
    if v:HasTag("werepig") and meals[name] then meals[name]=meals[name]+1 end
    print("[PigVillageQA] PIG_ATE",name,v:HasTag("werepig"))
end)
pig:ListenForEvent("transformwere",function(v)
    local distance=v:GetPosition():Dist(home)
    print("[PigVillageQA] TRANSFORM",v.GUID,distance)
    assert(distance>=44,"a pig must leave the home area before transformation")
end)
end
local watch=TheWorld:DoPeriodicTask(.5,function()
    if not o.pigVillage then return end
    local _,ripe=a.components.inventory:Has("rock_avocado_fruit_ripe",1)
    local _,stored=chest.components.container:Has("rock_avocado_fruit_ripe",1)
    if stage==0 and (ripe or 0)+(stored or 0)>=1 and nMines>0 then
        stage=1;h:SetTarget("rock_avocado_fruit_ripe",0)
        salt=place("saltbox",home+Vector3(-2,0,-1))
        give("rock_avocado_fruit_ripe",20,salt.components.container)
        local box=place("icebox",home+Vector3(0,0,-3))
        h:SetReserve("lightbulb",3)
        local batches=target/40
        give("lightbulb",7*batches+5,box.components.container,.22)
        give("rock_avocado_fruit_ripe",14*batches,chest.components.container,.19)
        give("petals",19*batches,chest.components.container)
        h:SetTarget("poop",target)
        print("[PigVillageQA] MINED",nMines,ripe,stored)
        idleUntil=GetTime()+20
    end
    -- Nobody is near the village, so the game hibernates its pig: she must
    -- not set out. Then a pig that stays awake, as one would with a player
    -- standing there, takes its place and the run goes ahead. SetCanSleep
    -- only keeps an awake entity awake, so the pig is spawned fresh.
    if idleUntil then
        if o.pigVillage.trip then
            stage=2;print("[PigVillageQA] FAIL","manure trip started without an active pig");return
        elseif GetTime()>=idleUntil then
            assert(pig:IsAsleep(),"idle control was awake")
            idleUntil=nil;print("[PigVillageQA] NO_TRIP_WHILE_IDLE",pig:IsAsleep())
            pig:Remove()
            pig=place("pigman",site+Vector3(0,0,2));pig.entity:SetCanSleep(false)
            trackCombat();trackMeals()
            PIGCASE.pig=pig
        end
        return
    end
    local t=o.pigVillage.trip
    if t then
        local progress=table.concat({t.given or 0,t.dropped,t.eaten,t.produced,t.picked,t.back or "-",t.departed and 1 or 0,t.startedPig and 1 or 0},",")
        if progress~=last then
            last=progress
            print("[PigVillageQA] ROUTE",progress,a:GetPosition():Dist(home))
            if not t.startedPig and pig:IsValid() and pig.components.sleeper then
                local target=o.pigVillage.sites[t.site]
                print("[PigVillageQA] TRACK",pig:GetPosition():Dist(home),pig:GetPosition():Dist(Vector3(target.x,0,target.z)),
                    pig:IsAsleep(),pig.components.sleeper:IsAsleep(),pig.components.combat.target,pig._wickerPigCustody)
            end
        end
    elseif stage==1 and o.pigVillage.last then
        local l=o.pigVillage.last;local _,held=a.components.inventory:Has("poop",1)
        print("[PigVillageQA] TRIP_END",l.given,l.meatEaten,l.transformed,l.dropped,l.wereEaten,l.wereProduced,l.picked,l.brought,held,a:GetPosition():Dist(home),l.reason)
        stage=2
        local passed,errorText=pcall(function()
            assert(l.transformed and l.given==4 and l.meatEaten==4 and l.dropped==target and l.wereEaten==target
            and l.wereProduced==target and l.picked==target and l.brought==target and a:GetPosition():Dist(home)<=8,"incomplete manure delivery")
            assert(meals.petals==19*target/40 and meals.lightbulb==7*target/40 and meals.rock_avocado_fruit_ripe==14*target/40)
            local ok,n=salt.components.container:Has("rock_avocado_fruit_ripe",20)
            assert(ok,"healthy saltbox fruit missing")
            assert(not combat.fractionalHit or combat.hits>combat.fractionalHit,"positive fractional HP still requires another native hit")
            assert(combat.killer and l.huntKilled and combat.loot.meat==2 and combat.loot.pigskin==1,"native werepig kill and drops required")
            assert(combat.hits>=2 and combat.pulls>=1 and combat.eating>=1,"expected an eating strike and distance between successive swings")
            assert(l.lootPicked and l.lootPicked.meat==2 and l.lootPicked.pigskin==1,"actual attributed pickups required")
            local meatStored,meatCount=salt.components.container:Has("meat",2)
            local skinStored,skinCount=chest.components.container:Has("pigskin",1)
            assert(meatStored and skinStored and l.stored and l.stored.meat==2 and l.stored.pigskin==1,"expected loot delivered to home stores")
            print("[PigVillageQA] HUNT",combat.hits,combat.eating,combat.pulls,"MIN_HP",combat.minHp,"SALT_MEAT",meatCount,"CHEST_SKIN",skinCount)
            print("[PigVillageQA] MIX",meals.petals,meals.lightbulb,meals.rock_avocado_fruit_ripe,"SALT",n)
        end)
        PIGCASE.verified=passed
        if passed then print("[PigVillageQA] PASS") else print("[PigVillageQA] FAIL",errorText) end
    end
end)
PIGCASE={a=a,h=h,home=home,site=site,pig=pig,o=o,chest=chest,give=give,watch=watch,combat=combat}
print("[PigVillageQA] SETUP",home,site)
TheSim:SetTimeScale(3)
"""

def run(servings,stone_pantry=False,distance=86):
    root=Path(tempfile.mkdtemp(prefix="wicker-pig-trip-"))
    print(root,flush=True)
    app=dedicated_bundle(installed_game(),root)
    cache=Path.home() / "Library/Caches/WickerbottomPlaytest"
    cache.mkdir(parents=True,exist_ok=True)
    log=root/"test.log"
    with ExitStack() as ctx:
        port=free_port(locks=ctx,cache=cache)
        env=dict(os.environ,DST_APP=str(app),DST_TEST_MODE="forage",DST_TEST_PORT=str(port))
        srv=start(ctx,["bash","run-isolated.sh",str(root)],log,env,PROJECT)
        wait_for(srv,log,"Spawning player at:",110)
        send(srv,SETUP.replace("REQUESTED_BATCH",str(servings)).replace("PIG_DISTANCE",str(distance)))
        result=wait_for(srv,log,r"^\[[\d:]+\]: \[PigVillageQA\] (PASS|FAIL).*",330)
        if result.group(1)=="FAIL":
            raise RuntimeError(f"{result.group(0).strip()} ({log})")
        send(srv,f"""
local w=PIGCASE
local test
test=TheWorld:DoPeriodicTask(.5,function()
    local ok,n=w.chest.components.container:Has("poop",{servings})
    if ok then print("[PigVillageQA] VERIFIED_CHEST",n);test:Cancel() end
end)
""")
        wait_for(srv,log,r"^\[[\d:]+\]: \[PigVillageQA\] VERIFIED_CHEST",60)
        if stone_pantry:
            send(srv,(PROJECT/"playtest/fixtures/stone_pantry_world.lua").read_text())
            wait_for(srv,log,r"^\[[\d:]+\]: \[StonePantryQA\] PASS",180)
        print(f"PASS native mining, armed werepig kill, pigskin, meat and {servings} manure delivered",flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--servings",type=int,choices=(40,80),default=40)
    parser.add_argument("--distance",type=int,default=86,help="units from home to the pig; 14 puts it by the house")
    parser.add_argument("--stone-pantry",action="store_true",help="also replenish the salt box from empty to forty fruits in the same world")
    args=parser.parse_args()
    run(args.servings,args.stone_pantry,args.distance)
