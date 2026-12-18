package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Toad=require("wicker_combat_toad")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(name)
    local i={prefab=name,IsValid=yes,components={}}
    function i:ListenForEvent(k,fn) self[k]=fn end
    function i:RemoveEventCallback(k,fn) if self[k]==fn then self[k]=nil end end
    return i
end
ACTIONS={CHOP={}}
local cap,actor,v=entity("toadstool_cap"),entity("wickerbottom"),entity("toadstool_dark")
local c={since=0,key="toadstool_dark"}
local n,time=2,0
GetTime=function() return time end
local inv={Has=function() return true,n end, FindItem=function() return nil end}
actor.components.inventory=inv
actor.IsNear=yes
cap.components.workable={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.CHOP end}
cap._dark={value=no}
cap.HasToadstool=yes
local seen
v.components.health={currenthealth=99999}
cap.components.entitytracker={GetEntity=function() return seen end}
TheWorld={HasTag=yes,components={toadstoolspawner={},wicker_survivor={commitment=c},worldsettingstimer={ActiveTimerExists=no}}}
assert(Toad.Check(actor,cap,true)=="live poisoned canary")
cap._dark.value=yes
assert(Toad.Check(actor,cap,false)=="poisoned cap")
Toad.Start(c,actor,cap)
cap:worked({worker=v})
assert(Toad.Update(c,actor)=="cap changed")
Live.Unbind(c)
Toad.Start(c,actor,cap)
assert(Live.Bound(cap))
seen=entity("toadstool")
cap:toadstoolstatechanged(0)
assert(Toad.Update(c,actor)=="wrong toad")
Live.Unbind(c)
seen=v
Toad.Start(c,actor,cap)
assert(Live.Bound(v))
local bomb=entity("bomb_lunarplant")
bomb.components.explosive={attacker=actor}
v:healthdelta({afflicter=actor,oldpercent=1,newpercent=.9})
assert(not Toad.Update(c,actor))
bomb.components.explosive.attacker=cap
v:healthdelta({afflicter=bomb,oldpercent=.9,newpercent=.8})
assert(Toad.Update(c,actor)=="outside damage")
Live.Unbind(c)
Toad.Start(c,actor,cap)
cap:toadstoolkilled(v)
v:death({afflicter=actor})
local function drop(recipe)
    local item=entity("blueprint")
    item.recipetouse=recipe
    item.components.inventoryitem={GetGrandOwner=function() return actor end}
    v:loot_prefab_spawned({loot=item})
    return item
end
local lamp=drop("mushroom_light2")
assert(c.finale==time)
lamp.components.inventoryitem.GetGrandOwner=function() end
assert(not Toad.Update(c,actor) and Live.Bound(lamp))
lamp.components.inventoryitem.GetGrandOwner=function() return actor end
drop("blue_mushroomhat")
drop("red_mushroomhat")
n=4
assert(not Toad.Update(c,actor))
drop("sleepbomb")
assert(not Toad.Update(c,actor))
TheWorld.components.worldsettingstimer.ActiveTimerExists=yes
assert(Toad.Update(c,actor)=="victory")
n=3
assert(not Toad.Update(c,actor))
Live.Unbind(c)
assert(not cap.worked and not v.death)
local path=assert(os.getenv("DST_SCRIPTS"))
dofile(path.."/class.lua")
package.loaded.class=true
dofile(path.."/vector3.lua")
math.clamp=math.clamp or function(x,l,u) return math.max(l,math.min(u,x)) end
local origin=Vector3(0,0,0)
local pos=Vector3(3,0,0)
local pt=assert(Toad.Exit(pos,origin,origin,{pos},false,true,yes))
assert(pt:Dist(origin)>10 and pt:Dist(pos)>4)
assert(not Toad.Exit(pos,origin,origin,{},true,false,no))
local edge=Vector3(16,0,0)
assert(Toad.Exit(edge,origin,origin,{},true,false,yes):Dist(origin)<21)
local store=Vector3(20,0,0)
local sporeExit=Toad.Exit(edge,origin,origin,{},true,false,yes,store)
assert(sporeExit:Dist(store)>8 and sporeExit:Dist(origin)<21)
-- Stock against actual vanilla IDs. A tool filename is not its prefab.
seen=nil
EQUIPSLOTS={HEAD="head",HANDS="hands",BODY="body"}
local native=assert(io.open(path.."/prefabs/axe_pickaxe.lua"))
local id=assert(native:read("*a"):match('return Prefab%("([^"]+)"'))
native:close()
local stock={}
for _,name in ipairs({id,"cane","lunarplanthat","armor_lunarplant","sword_lunarplant"}) do
    local i=entity(name)
    i.components.equippable={IsRestricted=no,equipslot="hands"}
    stock[#stock+1]=i
end
inv.GetEquippedItem=function() end
local fluteStock=entity("panflute")
fluteStock.components.instrument={}
stock[#stock+1]=fluteStock
inv.FindItems=function() return stock end
local glow=entity("wormlight")
glow.components.perishable={IsSpoiled=no}
inv.FindItem=function(_,fn) if fn(glow) then return glow end end
n=40
cap._dark.value=no
assert(not Toad.Check(actor,cap,false))
assert(Toad.Check(actor,cap,true)=="live poisoned canary")
cap._dark.value=yes
assert(not Toad.Check(actor,cap,true))
n=16
assert(not Toad.Check(actor,cap,true))
table.remove(stock,1)
assert(Toad.Check(actor,cap,true)=="axe pickaxe")

assert(Toad.Blocked(origin,Vector3(12,0,0),{Vector3(5,0,2)}))
assert(not Toad.Blocked(origin,Vector3(12,0,0),{Vector3(5,0,4)}))

-- Instruments are inventory actions. A pan flute cannot be equipped.
local items={}
local function add(name)
    local i=entity(name)
    items[#items+1]=i
    return i
end
local gear=require("wicker_combat_gear")
local swap=gear.Swappable
gear.Swappable=function(_,i) return i.prefab~="panflute" end
for _,name in ipairs({"multitool_axe_pickaxe","cane","armor_lunarplant","lunarplanthat","sword_lunarplant","torch"}) do add(name) end
add("wormlight").components.perishable={IsSpoiled=no}
function inv:FindItems() return items end
function inv:FindItem(fn)
    for _,i in ipairs(items) do if fn(i) then return i end end
end
seen=nil
n=40
assert(Toad.Check(actor,cap,true,true)=="pan flute for sprout waves")
local flute=add("panflute")
flute.components.instrument={}
assert(not Toad.Check(actor,cap,true,true))
local sack=entity("krampus_sack")
local function worn(_,slot) if slot==EQUIPSLOTS.BODY then return sack end end
inv.GetEquippedItem=worn
inv.GetOverflowContainer=function() return {inst=sack} end
local armor=table.remove(items,3)
assert(not Toad.Check(actor,cap,true,true))
add("icestaff")
n=480
assert(not Toad.Check(actor,cap,true,true))
sack.prefab="backpack"
assert(Toad.Check(actor,cap,true,true)=="cane and brightshade set")
sack.prefab="krampus_sack"
inv.GetEquippedItem=function() end
assert(Toad.Check(actor,cap,true,true)=="cane and brightshade set")
inv.GetOverflowContainer=nil
table.insert(items,3,armor)
n=40
flute.components.finiteuses={GetUses=function() return 0 end}
assert(Toad.Check(actor,cap,true,true)=="pan flute for sprout waves")
assert(Toad.Check(actor,cap,true,false)=="pan flute for sprout waves")
gear.Swappable=swap
seen=v
Toad.Start(c,actor,cap,true)
v:healthdelta({oldpercent=1,newpercent=.98,cause="fire"})
assert(Toad.Update(c,actor)=="outside damage")
Live.Unbind(c)
Toad.Start(c,actor,cap,true)
v:healthdelta({oldpercent=1,newpercent=.8,afflicter=entity("gunpowder")})
assert(Toad.Update(c,actor)=="outside damage")
Live.Unbind(c)
-- Stock FindItem skips equipment. FindItems includes worn gear.
seen=nil
cap._dark.value=no
flute.components.finiteuses=nil
gear.Swappable=function() return true end
inv.FindItem=function(_,fn) if fn(glow) then return glow end end
function inv:Has(name) return true,name=="lunarplant_kit" and 0 or 240 end
for k=3,5 do items[k].components.armor={condition=100,GetPercent=function() return 1 end} end
assert(Toad.Check(actor,cap,false,true)=="repair kits")
items[3].components.armor.GetPercent=function() return .8 end
assert(Toad.Check(actor,cap,false,true)=="repair kits")
gear.Swappable=swap

local bean=entity("jellybean")
bean.components.stackable={StackSize=function() return 6 end}
function inv:FindItems(fn) return fn(bean) and {bean} or {} end
actor.components.eater={CanEat=yes}
actor.components.hunger={GetPercent=function() return .8 end}
TUNING={JELLYBEAN_DURATION=120,JELLYBEAN_TICK_RATE=2,JELLYBEAN_TICK_VALUE=2}
assert(Toad.Regen(actor)==360)
actor.components.eater.CanEat=no
assert(Toad.Regen(actor)==0)
actor.components.eater.CanEat=yes
actor.components.hunger.GetPercent=function() return .2 end
assert(Toad.Regen(actor)==0)

-- A closed, shared or unassigned container cannot supply a transfer.
local Cache=require("wicker_combat_toad_cache")
local chest=entity("dragonflychest")
local box={infinitestacksize=true,IsOpenedBy=no,IsOpenedByOthers=no}
chest.components.container=box
chest.IsInLimbo=no
function chest:GetPosition() return Vector3(16,0,0) end
function cap:GetPosition() return Vector3(0,0,0) end
assert(Cache.Valid(chest,cap))
chest.IsInLimbo=yes
assert(not Cache.Valid(chest,cap))
chest.IsInLimbo=no
box.infinitestacksize=false
assert(not Cache.Valid(chest,cap))
box.infinitestacksize=true
local reserve=entity("gunpowder")
local have,left=0,400
reserve.components.stackable={originalmaxsize=40,StackSize=function() return left end}
function box:FindItem(fn) if fn(reserve) then return reserve end end
function box:Has() return true,left end
function box:GetItemSlot() return 1 end
function inv:Has() return true,have end
function inv:CanAcceptCount(_,amount) return amount end
function box:MoveItemFromCountOfSlot(slot,who,amount,by)
    assert(slot==1 and who==actor and by==actor)
    have,left=have+amount,left-amount
end
assert(Cache.Take(actor,chest,"gunpowder",160)==0)
box.IsOpenedBy=yes
box.IsOpenedByOthers=yes
assert(Cache.Take(actor,chest,"gunpowder",160)==0)
box.IsOpenedByOthers=no
assert(Cache.Take(actor,chest,"gunpowder",160)==40 and have==40 and left==360)
function box:MoveItemFromCountOfSlot() left=left-40 end
assert(Cache.Take(actor,chest,"gunpowder",40)==0)

-- A collapsed upgraded chest is still a valid entity, but is now a
-- hidden child of the rubble. Do not transfer from that stale handle.
chest.IsInLimbo=yes
local saved=left
assert(Cache.Take(actor,chest,"gunpowder",40)==0 and left==saved)
chest.IsInLimbo=no
local f={chest=chest,p=cap,v=v}
function actor:GetPosition() return origin end
actor.HasDebuff=yes
TheWorld.components.wicker_survivor.commitment=c
Live.Bind(c,v)
assert(not Cache.Fetch({actor=actor},f,yes,no))
actor.HasDebuff=no
v.sg={HasStateTag=yes}
assert(not Cache.Fetch({actor=actor},f,yes,no))
chest.IsInLimbo=yes
assert(not Cache.Fetch({actor=actor},f,yes,no) and f.chest==nil)
Live.Unbind(c)

-- Tree work extends a
-- no-damage interval only while it is recent, and never indefinitely.
assert(not Toad.Stalled(180,50,nil))
assert(Toad.Stalled(181,50,nil))
assert(not Toad.Stalled(181,50,179))
assert(Toad.Stalled(216,50,179))
assert(Toad.Stalled(301,50,300))
assert(Toad.CanHold(true,true,false,false))
assert(not Toad.CanHold(true,true,true,false))
assert(Toad.CanHold(true,true,true,true))
assert(not Toad.CanHold(true,false,true,true))
assert(Toad.CanHold(false,false,true,true))
local ownBomb={prefab="bomb_lunarplant",components={explosive={attacker=actor}}}
assert(not Toad.Own(actor,ownBomb) and Toad.Own(actor,actor))
assert(not Toad.Own(actor,{prefab="bomb_lunarplant",components={}}))

-- Finish useful work while the boss sleeps. Return to the fight at
-- four links on wake rather than chasing the remainder forever.
assert(not Toad.NeedTree(0,true,true,50000))
assert(Toad.NeedTree(8,false,false,300))
assert(Toad.NeedTree(5,false,false,6000))
assert(not Toad.NeedTree(4,false,false,6000))
assert(Toad.NeedTree(3,true,false,6000))
assert(Toad.NeedTree(2,false,true,6000))
assert(not Toad.NeedTree(2,false,true,300))
