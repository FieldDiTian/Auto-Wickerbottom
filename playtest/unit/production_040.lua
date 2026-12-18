-- Keep the native component boundaries here. Staging a resource job must
-- not count the future catch or honey as stock.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
dofile(assert(os.getenv("DST_SCRIPTS")).."/class.lua")
local function yes()return true end
local function no()return false end
local function noop()end
GetTime=function()return 10 end
TheWorld={components={wicker_survivor={}},state={cycles=1,isday=true}}
TheSim={FindEntities=function()return {} end}
TUNING={TOTAL_DAY_TIME=480,BEE_DAMAGE=10}
ACTIONS={EQUIP={},HARVEST={},CHECKTRAP={},STORE={}}
EQUIPSLOTS={HEAD="head"}
package.loaded.wicker_stone_fruit={Observe=noop}
package.loaded.wicker_field_safety={SafeAt=yes}
local World=require("robot/world")
local Executive=require("robot/executive")
local Honey=require("wicker_home_food")
local Birds=require("wicker_bird_harvest")
local Claims=require("wicker_fauna_claims")
local pos={x=2,z=0,DistSq=function()return 4 end}
local function entity(id,prefab)
    return {GUID=id,prefab=prefab,components={inventoryitem={}},IsValid=yes,IsInLimbo=no,
        GetPosition=function()return pos end,HasAnyTag=no,ListenForEvent=noop}
end
local actor=entity(1,"wickerbottom")
local w=World.New("local",10,{season="autumn",phase="day",x=0,z=0})
w.free=4
w.closed.bag,w.closed.store,w.closed.ground=true,true,true
local s={home={x=0,z=0},world=w,counts={beehat=1},speed=6}
local h={available=yes,canReceive=yes,actor=actor,counts=function()return s.counts end,
    target=function(_,_,n)return n end,reserved=function()return 0 end}
local function selectJob(row,action)
    s.resourceOptions,s.resources,s.resourcePlan={row},nil,nil
    Executive.Resources(h,s)
    assert(s.resources==row and s.resourcePlan.action==action and s.resourcePlan.source=="local")
end
local held,worn,valid,receipt,submitted
local hat=entity(2,"beehat")
hat.components.armor={condition=90,absorb_percent=.8}
hat.components.inventoryitem.owner=entity(3,"treasurechest")
local hive=entity(4,"beebox")
local crop={product="honey",CanBeHarvested=yes,produce=6,maxproduce=6}
hive.components.harvestable=crop
hive.components.childspawner={childreninside=1}
h.nearby={hive}
actor.components.health={currenthealth=125,GetMaxWithPenalty=function()return 125 end}
local inv={Has=function(_,name)return (s.counts[name] or 0)>0,s.counts[name] or 0 end,
    GetEquippedItem=function()return worn end}
actor.components.inventory=inv
function h:eachStock(fn)fn(hat,held) end
function h:fetch(name,n,check,match)
    assert(name=="beehat" and match(hat))
    valid=check
    return check()
end
function h:inventoryAction(item,action,check)
    assert(item==hat and action==ACTIONS.EQUIP)
    valid=check
    return check()
end
function h:action(v,action,item,check,verify)
    submitted,valid,receipt=action,check,verify
    return check()
end
local function harvest(action)
    local job
    Honey.Observe(h,s,function(v,kind,name,priority,seconds,why,p)
        p.entity,p.kind,p.item,p.reason=v,kind,name,why
        job=p
    end)
    if not action then assert(not job);return end
    selectJob(assert(job),action)
    assert(Honey.Work(h,s,job))
end
harvest("FETCH")
s.counts.honey=6
assert(not valid())
harvest(nil)
s.counts.honey,held,hat.components.inventoryitem.owner=0,true,actor
harvest("EQUIP")
worn=hat
assert(not valid())
harvest("HARVEST")
assert(submitted==ACTIONS.HARVEST and not receipt())
crop.produce=0
assert(not receipt())
s.counts.honey=6
assert(receipt())

local trap,bird,cage=entity(5,"birdtrap"),entity(6,"crow"),entity(7,"birdcage")
h.nearby={cage}
local caught,occupant=true,nil
trap.components.trap={HasLoot=function()return caught end,lootprefabs={"crow"},AcceptingBait=no}
cage.components.occupiable={IsOccupied=function()return occupant~=nil end,CanOccupy=yes,
    GetOccupant=function()return occupant end}
bird.components.inventoryitem.GetGrandOwner=function()return actor end
bird.components.occupier={}
function inv:FindItems(filter)return s.counts.crow and filter(bird) and {bird} or {} end
Claims.Mark(TheWorld.components.wicker_survivor,trap,"trap")
local function handle(action)
    local job=assert(Birds.Observe(h,s))
    selectJob(job,action)
    assert(Birds.Work(h,s,job) and submitted==ACTIONS[action])
end
handle("CHECKTRAP")
caught=false
assert(not valid() and not receipt() and not Claims.Items()[bird])
s.counts.crow=1
assert(receipt() and Claims.Items()[bird]=="bird")
handle("STORE")
occupant=entity(8,"crow")
assert(not receipt() and not valid() and Claims.Items()[bird]=="bird")
occupant=bird
assert(receipt() and not Claims.Items()[bird])
print("PASS honey collection and cage delivery through resource selection, invalidation and observed receipts")
