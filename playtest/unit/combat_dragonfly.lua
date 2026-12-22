package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local Fly=require("wicker_combat_dragonfly")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(prefab)
    local v={prefab=prefab,components={},IsValid=yes,HasOneOfTags=no}
    function v:ListenForEvent(event,fn) self[event]=fn end
    function v:RemoveEventCallback(event) self[event]=nil end
    return v
end
local center,here=Vector3(0,0,0),Vector3(34,0,0)
local threats={Vector3(34,0,2),Vector3(33,0,3)}
assert(not Fly.Route(here,center,{},threats,nil,no))
local p=assert(Fly.Route(here,center,{},threats,nil,yes))
assert(p.z<0 and p:Dist(center)<50)
p=assert(Fly.Route(Vector3(48,0,0),center,{Vector3(43,0,6)},{},nil,yes))
assert(p.x<48 and p:Dist(center)<50 and p.z<=0)
local a,v,home=entity("wickerbottom"),entity("dragonfly"),entity("dragonfly_spawner")
local pond=entity("lava_pond")
pond.GetPosition=function() return Vector3(10,0,0) end
home.ponds={[pond]=true}
v.HasTag=function(_,tag) return tag=="epic" end
v.components.homeseeker={home=home}
v.components.knownlocations={GetLocation=function() return center end}
v.components.health={currenthealth=27500}
a.GetPosition=function() return here end
local flute,weapon,lamp,armor,cane=entity("panflute"),entity("hambat"),entity("minerhat"),entity("armorruins"),entity("cane")
local items={flute,weapon,lamp,armor,cane}
local uses=3
flute.components.instrument={}
flute.components.finiteuses={GetUses=function() return uses end}
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
local function equip(item,slot) item.components.equippable={equipslot=slot,IsRestricted=no} end
equip(weapon,"hands")
equip(lamp,"head")
equip(armor,"body")
equip(cane,"hands")
weapon.components.weapon={damage=59.5,onattack=yes}
armor.components.armor={GetAbsorption=function() return .9 end,condition=3200}
a.components.inventory={GetNumSlots=function() return 15 end,GetItemInSlot=no,FindItems=function() return items end,GetEquippedItem=no}
assert(not Fly.Check(a,v))
a.components.inventory.GetItemInSlot=function(_,i) return i<=14 end
assert(Fly.Check(a,v)=="space for scale and blueprint")
a.components.inventory.GetItemInSlot=no
uses=2
assert(Fly.Check(a,v)=="pan flute charges")
uses=3
here=Vector3(51,0,0)
assert(Fly.Check(a,v)=="outside lava field")
here=Vector3(26,0,0)
local c={since=0,key="dragonfly"}
TheWorld={components={wicker_survivor={commitment=c}}}
GetTime=function() return 10 end
Fly.Start(c,a,v)
assert(not Fly.Update(c,a))
v:healthdelta({oldpercent=.6,newpercent=1})
assert(Fly.Update(c,a)=="dragonfly reset")
Live.Unbind(c)
Fly.Start(c,a,v)
v:death({afflicter={}})
assert(Fly.Update(c,a)=="lost killing blow")
Live.Unbind(c)
c.finale=nil
Fly.Start(c,a,v)
local scale,plan=entity("dragon_scales"),entity("blueprint")
scale.components.inventoryitem={GetGrandOwner=no}
plan.components.inventoryitem={GetGrandOwner=no}
v:loot_prefab_spawned({loot=scale}) -- extra scale from a stun cannot finish the hunt
v:death({afflicter=a})
assert(not Fly.Update(c,a) and not Live.Bound(scale))
v:loot_prefab_spawned({loot=scale})
assert(not Fly.Update(c,a) and Live.Bound(scale))
scale.components.inventoryitem.GetGrandOwner=function() return a end
v:loot_prefab_spawned({loot=plan})
assert(not Fly.Update(c,a) and not Live.Bound(plan))
plan.recipetouse="dragonflyfurnace"
v:loot_prefab_spawned({loot=plan})
assert(not Fly.Update(c,a) and Live.Bound(plan))
plan.components.inventoryitem.GetGrandOwner=function() return a end
assert(Fly.Update(c,a)=="victory")
Live.Unbind(c)

-- Opposite sides of the same pond ring are not a disengagement.
v.GetPosition=function() return Vector3(-38,0,0) end
assert(here:Dist(v:GetPosition())>60 and Fly.InField(a,v))
v.reset=true
assert(not Fly.InField(a,v))
v.reset=false
v.GetPosition=function() return Vector3(-60,0,0) end
assert(not Fly.InField(a,v))
local function larva(left)
    local kid=entity("lavae")
    kid.components.timer={GetTimeLeft=function(_,name) assert(name=="selfdestruct") return left end}
    kid.components.health={IsDead=no}
    return kid
end
local first,last=larva(10),larva(22)
local state={}
local wave={wave_num=1,spawns={[first]=true,[last]=true},GetCurrentWave=function() return 1 end}
assert(not Fly.Youngest(wave,state))
wave.GetCurrentWave=function() return 0 end
assert(Fly.Youngest(wave,state)==last)
last.components.health.IsDead=yes
assert(not Fly.Youngest(wave,state))
wave.spawns[last]=nil
assert(not Fly.Youngest(wave,state))
wave.wave_num=2
assert(Fly.Youngest(wave,state)==first)
wave.spawns={}
assert(not Fly.Youngest(wave,state))

local f={ponds={center}}
local warm,step=Fly.Thermal(f,Vector3(24,0,0),7)
assert(warm.warm and step=="LAVA_WARM")
assert(select(2,Fly.Thermal(f,Vector3(8,0,0),18))==nil)
assert(select(2,Fly.Thermal(f,Vector3(5,0,0),19))=="LAVA_COOL")
assert(select(2,Fly.Thermal(f,Vector3(8,0,0),51))=="LAVA_COOL")
assert(not Fly.Thermal(f,Vector3(12,0,0),55))
