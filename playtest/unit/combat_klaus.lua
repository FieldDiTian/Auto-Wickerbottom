-- Lock, double death and key provenance. Use vanilla vector math.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local Klaus=require("wicker_combat_klaus")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local here,there=Vector3(0,0,0),Vector3(-2,0,0)
local zones={{p=here,r=4},{p=Vector3(4,0,0),r=3.4}}
local p=Klaus.Escape(here,there,zones,nil,yes)
for _,z in ipairs(zones) do assert(p:Dist(z.p)>=z.r) end
assert(not Klaus.Escape(here,there,zones,nil,no))
assert(Klaus.Escape(here,there,{},"swipe",yes):Dist(there)>=5.1)
assert(math.abs(Klaus.Escape(here,there,{},"bite",yes).z)>5)
assert(Klaus.Escape(here,there,{},"cast",function(q) return q.z>0 end):Length()>6)

local now=0
GetTime=function() return now end
local function entity(prefab)
    local v={prefab=prefab,IsValid=yes,components={}}
    function v:ListenForEvent(event,fn) self[event]=fn end
    function v:RemoveEventCallback(event) self[event]=nil end
    return v
end
local actor=entity("wickerbottom")
actor.IsNear=yes
local antler=entity("deer_antler3")
antler.components.klaussackkey={}
actor.components.inventory={FindItem=function(_,fn) if fn(antler) then return antler end end}
local sack=entity("klaus_sack")
local tracker={GetEntity=function(self,id) return self[id] end}
sack.components.entitytracker=tracker
sack.components.klaussacklock={}
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
actor.components.eater={CanEat=yes}
local inv=actor.components.inventory
inv.GetEquippedItem=no
local items={}
inv.FindItems=function() return items end
assert(Klaus.Check(actor,sack)=="weapon durability")
local weapon={prefab="hambat",HasOneOfTags=no,components={equippable={equipslot="hands",IsRestricted=no},
    weapon={damage=59.5,onattack=yes}}}
items[1]=weapon
for i=2,7 do
    items[i]={components={equippable={equipslot="body",IsRestricted=no},
        armor={GetAbsorption=function() return .95 end,condition=735}}}
end
for i=8,11 do
    items[i]={components={equippable={equipslot="head",IsRestricted=no},
        armor={GetAbsorption=function() return .8 end,condition=315}}}
end
assert(Klaus.Check(actor,sack)=="armor durability")
items[#items+1]=items[2]
assert(Klaus.Check(actor,sack)=="healing meals")
items[#items+1]={components={edible={GetHealth=function() return 40 end,temperatureduration=20,temperaturedelta=15},
    stackable={StackSize=function() return 12 end}}}
assert(Klaus.Check(actor,sack)=="temperature meals")
items[#items+1]={components={edible={GetHealth=function() return 3 end,temperatureduration=20,temperaturedelta=-15}}}
assert(not Klaus.Check(actor,sack))
items[#items].components.perishable={IsSpoiled=yes}
assert(Klaus.Check(actor,sack)=="temperature meals")
items[#items].components.perishable=nil
antler.components.klaussackkey.truekey=true
assert(Klaus.Check(actor,sack)=="deer antler")
antler.components.klaussackkey.truekey=nil
local c={since=0}
TheWorld={components={wicker_survivor={commitment=c}}}
Klaus.Start(c,actor,sack)
assert(Live.Bound(sack) and not Klaus.Update(c,actor))
local boss=entity("klaus")
boss.components.commander={GetAllSoldiers=function() return {entity("deer_red"),entity("deer_blue")} end,
    GetNumSoldiers=function() return 2 end}
boss.components.health={IsDead=no}
boss.IsUnchained=no
tracker.klaus=boss
assert(Klaus.Check(actor,sack)=="occupied stash")
assert(not Klaus.Update(c,actor) and Live.Bound(boss))
boss.enraged=true
assert(Klaus.Update(c,actor)=="deer lost")
boss.enraged=false
boss.components.health.IsDead=yes
boss:death()
assert(not Klaus.Update(c,actor) and Live.Finale()==boss)
local key=entity("klaussackkey")
key.components.inventoryitem={GetGrandOwner=function() end}
boss:dropkey(key)
now=5
boss.IsUnchained=yes
boss.components.health.IsDead=no
assert(not Klaus.Update(c,actor) and not Live.Finale())
boss.components.health.IsDead=yes
boss:death()
assert(not Klaus.Update(c,actor) and Live.Bound(boss))
boss:dropkey(key)
tracker.key=entity("klaussackkey")
assert(Klaus.Update(c,actor)=="wrong key")
tracker.key=key
assert(not Klaus.Update(c,actor) and Live.Bound(key))
key.components.inventoryitem.GetGrandOwner=function() return {} end
assert(Klaus.Update(c,actor)=="key taken")
key.components.inventoryitem.GetGrandOwner=function() return actor end
assert(not Klaus.Update(c,actor) and Live.Bound(sack))
now=49
assert(Klaus.Update(c,actor)=="lost stash key")
assert(Klaus.Update({reobserve=true},actor)=="recheck stash")
Live.Unbind(c)
assert(not Live.Boss() and not boss.death)
