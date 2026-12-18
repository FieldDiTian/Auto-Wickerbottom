package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local Bee=require("wicker_combat_beequeen")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(prefab)
    local v={prefab=prefab,components={},IsValid=yes,HasOneOfTags=no}
    function v:ListenForEvent(event,fn) self[event]=fn end
    function v:RemoveEventCallback(event) self[event]=nil end
    return v
end
local origin,here=Vector3(0,0,0),Vector3(7,0,0)
local actor,hive,base=entity("wickerbottom"),entity("beequeenhivegrown"),entity("beequeenhive")
local queen=entity("beequeen")
local active
base.components.entitytracker={GetEntity=function(_,key)
    if key=="hive" and not active then return hive end
    if key=="queen" then return active end
end}
hive.hivebase,queen.hivebase=base,base
hive.GetPosition=function() return origin end
hive.HasTag=no
hive.components.workable={CanBeWorked=yes,GetWorkLeft=function() return 16 end}
queen.components.combat={target=actor}
queen.components.commander={GetAllSoldiers=function() return {} end}
queen.sg={currentstate={name="emerge"}}
actor.IsNear=yes
actor.GetDistanceSqToInst=function() return 1 end
actor.GetPosition=function() return here end
local hammer,flute,lamp,body,cane,bat=entity("hammer"),entity("panflute"),entity("minerhat"),
    entity("armorruins"),entity("cane"),entity("hambat")
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
local function equip(i,slot) i.components.equippable={equipslot=slot,IsRestricted=no} end
equip(lamp,"head")
equip(body,"body")
equip(cane,"hands")
equip(bat,"hands")
bat.components.weapon={damage=59.5,onattack=yes}
body.components.armor={GetAbsorption=function() return .9 end,condition=3500}
local tools,notes=16,20
hammer.components.finiteuses={GetUses=function() return tools end}
flute.components.instrument={}
flute.components.finiteuses={GetUses=function() return notes end}
local crown,ammo,berries,pies=entity("ruinshat"),entity("voidcloth_boomerang"),entity("wormlight"),entity("dragonpie")
equip(crown,"head")
crown.components.armor={GetAbsorption=function() return .9 end,condition=7560}
ammo.components.finiteuses={GetUses=function() return 510 end}
berries.components.edible={}
pies.components.edible={}
berries.components.stackable={StackSize=function() return 4 end}
pies.components.stackable={StackSize=function() return 20 end}
actor.components.eater={CanEat=yes}
local jelly=2
actor.components.inventory={GetEquippedItem=no,FindItems=function() return {hammer,flute,lamp,body,cane,bat,crown,ammo,berries,pies} end,GetOverflowContainer=yes,
    Has=function(_,_,n) return jelly>=n,jelly end}
assert(not Bee.Check(actor,hive))
tools=15
assert(Bee.Check(actor,hive)=="hammer durability")
tools,notes=16,7
assert(Bee.Check(actor,hive)=="pan flute charges")
notes=20
crown.components.armor.condition=3360
assert(Bee.Check(actor,hive)=="pack and crown durability")
crown.components.armor.condition=7560
ammo.components.finiteuses.GetUses=function() return 424 end
assert(not Bee.Check(actor,hive),"no ranged durability requirement")
ammo.components.finiteuses.GetUses=function() return 510 end
berries.components.stackable.StackSize=function() return 0 end
assert(Bee.Check(actor,hive)=="glow berries")
local c={since=0,key="beequeen"}
TheWorld={components={wicker_survivor={commitment=c}}}
GetTime=function() return 10 end
Bee.Start(c,actor,hive)
active=queen
assert(Bee.Update(c,actor)=="unassigned queen")
hive:worked({worker=actor})
assert(not Bee.Update(c,actor) and Live.Bound(queen))
active=nil
assert(Bee.Update(c,actor)=="queen left")
active=queen
queen:death({afflicter={}})
assert(Bee.Update(c,actor)=="lost killing blow")
queen:death({afflicter=actor})
local survivor=entity("beeguard")
survivor.IsFriendly=no
survivor.IsNear=yes
survivor.components.health={IsDead=no}
survivor.components.sleeper={IsAsleep=yes}
survivor.sg={HasStateTag=no}
queen.components.commander.GetAllSoldiers=function() return {survivor} end
queen:soldierschanged()
assert(not Bee.Update(c,actor) and Live.Bound(survivor))
survivor.components.health.IsDead=yes
local head,plan,drop=entity("hivehat"),entity("blueprint"),entity("royal_jelly")
head.components.inventoryitem={GetGrandOwner=no}
plan.components.inventoryitem={GetGrandOwner=no}
drop.components.inventoryitem={GetGrandOwner=no}
drop.components.stackable={StackSize=function() return 6 end}
queen:loot_prefab_spawned({loot=head})
queen:loot_prefab_spawned({loot=drop})
queen:loot_prefab_spawned({loot=plan})
assert(not Bee.Update(c,actor) and not Live.Bound(plan))
plan.recipetouse="bundlewrap"
queen:loot_prefab_spawned({loot=plan})
assert(not Bee.Update(c,actor) and Live.Bound(head))
head.components.inventoryitem.GetGrandOwner=function() return actor end
assert(not Bee.Update(c,actor) and Live.Bound(plan))
plan.components.inventoryitem.GetGrandOwner=head.components.inventoryitem.GetGrandOwner
assert(not Bee.Update(c,actor) and Live.Bound(drop))
jelly=6
assert(not Bee.Update(c,actor))
jelly=8
assert(Bee.Update(c,actor)=="victory")
Live.Unbind(c)
assert(not Bee.Route(here,origin,origin,{},{},10,no))
local p=Bee.Route(Vector3(46,0,0),origin,Vector3(44,0,0),{Vector3(46,0,1)},{Vector3(45,0,3)},10,yes)
assert(p:Dist(origin)<46 and p.z<.01)
