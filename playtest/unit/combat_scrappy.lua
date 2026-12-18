package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Pig=require("wicker_combat_scrappy")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(prefab)
    local e={prefab=prefab,IsValid=yes,components={}}
    function e:ListenForEvent(event,fn) self[event]=fn end
    function e:RemoveEventCallback(event,fn) if self[event]==fn then self[event]=nil end end
    return e
end
local p=entity("junk_pile_big")
local v=entity("daywalker2")
local actor=entity("wickerbottom")
local other=entity("wickerbottom")
local c={since=0}
local s={CanSpawnFromJunk=no}
TheWorld={components={wagpunk_manager={GetBigJunk=function() return p end},forestdaywalkerspawner=s,wicker_survivor={commitment=c}}}
local n=7
local now=12
GetTime=function() return now end
actor.IsNear=yes
actor.components.inventory={Has=function() return true,n end}
v.components.entitytracker={GetEntity=function(_,name) assert(name=="junk") return p end}
assert(not Pig.Stage(p))
s.CanSpawnFromJunk=yes
assert(Pig.Stage(p)==0)
assert(not Pig.Stage(entity("junk_pile_big")))
Pig.Start(c,actor,p)
p:picked({picker=other})
assert(Pig.Update(c,actor)=="heap changed")
Live.Unbind(c)
Pig.Start(c,actor,p)
assert(Live.Bound(p))
p.daywalker_state,p.daywalker,s.daywalker,v.buried=1,v,v,true
p:picked({picker=actor})
assert(Pig.Stage(p)==1 and Live.Bound(v) and not Pig.Update(c,actor))
p.daywalker_state=2
p:picked({picker=actor})
assert(Pig.Stage(p)==2 and not Pig.Update(c,actor))
p:picked({picker=actor})
assert(Pig.Stage(p)==2 and not Pig.Update(c,actor))
p:picked({picker=actor})
p:picked({picker=actor})
assert(Pig.Update(c,actor)=="heap stopped advancing")
Live.Unbind(c)
Pig.Start(c,actor,p)
p.daywalker_state,p.daywalker,v.buried=nil,nil,nil
p:picked({picker=actor})
assert(Pig.Stage(p)==3 and not Pig.Update(c,actor))
v.defeated=true
v:minhealth({afflicter=other})
assert(Pig.Update(c,actor)=="lost finishing blow")
v:minhealth({afflicter=actor})
local function drop(name,recipe)
    local i=entity(name)
    i.recipetouse=recipe
    i.components.inventoryitem={GetGrandOwner=function() return actor end}
    i.components.stackable={StackSize=function() return 1 end}
    v:loot_prefab_spawned({loot=i})
    return i
end
v.looted=true
drop("scrap_monoclehat")
for k=1,4 do drop("wagpunk_bits") end
drop("blueprint","armordreadstone")
assert(not Pig.Update(c,actor))
local prize=drop("blueprint","wagpunkhat")
assert(not Pig.Update(c,actor))
n=11
assert(Pig.Update(c,actor)=="victory")
prize.IsValid=no
assert(not Pig.Update(c,actor))
drop("wagpunkbits_kit")
assert(Pig.Update(c,actor)=="victory")
Live.Unbind(c)
assert(not p.picked and not v.minhealth)
assert(Pig.Avoid("attack_swing",15)=="back" and not Pig.Avoid("attack_swing",16))
assert(Pig.Avoid("cannon_pre",3)=="side" and Pig.Avoid("tackle_loop",2)=="side")
assert(not Pig.Avoid("rummage",1))

-- The commitment checks the heap before the Werepig even exists.
-- It must count a fresh Ham Bat as a weapon for this encounter only.
local gear=require("wicker_combat_gear")
EQUIPSLOTS={HANDS="hands"}
local ham=entity("hambat")
ham.HasOneOfTags=no
ham.components={weapon={damage=59,onattack=yes},equippable={IsRestricted=no,equipslot="hands"},perishable={IsSpoiled=no}}
p.HasTag=no
assert(gear.BossWeapon(actor,ham,p))
local bush=entity("berrybush")
bush.HasTag=no
assert(not gear.BossWeapon(actor,ham,bush))
ham.components.perishable.IsSpoiled=yes
assert(not gear.BossWeapon(actor,ham,p))

local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local pos=Vector3(0,0,0)
local ring={pos, Vector3(3,0,0), Vector3(0,0,3)}
local exit=assert(Pig.FallExit(pos,pos,ring,yes))
assert(exit:Dist(pos)>3.9)
for _,fall in ipairs(ring) do
    assert(exit:Dist(fall)>2.3 and (exit*.6):Dist(fall)>2.3)
end
assert(not Pig.FallExit(pos,pos,ring,no))
assert(not Pig.FallExit(pos,pos,{Vector3(4,0,0)},yes))
