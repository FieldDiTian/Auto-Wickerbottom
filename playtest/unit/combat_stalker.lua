-- Admission and terminal provenance. A daylight death still drops the heart.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local Stalker=require("wicker_combat_stalker")
local Profiles=require("wicker_combat_profiles")
local Live=require("wicker_commitment_live")
local function no() return false end
local function yes() return true end
local function entity(prefab)
    local v={prefab=prefab,components={},IsValid=yes,GetPosition=function() return Vector3(0,0,0) end}
    function v:ListenForEvent(event,fn) self[event]=fn end
    function v:RemoveEventCallback(event) self[event]=nil end
    return v
end
local actor,forest,cave=entity("wickerbottom"),entity("stalker_forest"),entity("stalker")
assert(Profiles.Get(forest)~=Profiles.Get(cave) and Profiles.Get(forest).forest)
assert(not Stalker.Slain(actor,forest,{afflicter=actor},false))
assert(not Stalker.Slain(actor,forest,{},true))
assert(not Stalker.Slain(actor,forest,{afflicter={}},true))
assert(Stalker.Slain(actor,forest,{afflicter=actor},true))
assert(Stalker.Slain(actor,cave,{afflicter=actor},true))
cave.cavedecay=true
assert(not Stalker.Slain(actor,cave,{afflicter=actor},true))

local now,left,qty=0,100,4
GetTime=function() return now end
local manager={StalkerExists=no,GetStalker=no}
TheWorld={HasTag=no,components={stalkermanager=manager},state={isnight=true},
    net={components={clock={GetTimeUntilPhase=function() return left end}}}}
actor.IsNear=yes
actor.components.areaaware={CurrentlyInTag=no}
local heart=entity("shadowheart")
heart.components.inventoryitem={GetGrandOwner=function() return actor end}
local mound=entity("fossil_stalker")
mound.moundsize,mound.form=4,1
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
local weapon={prefab="hambat",HasOneOfTags=no,components={weapon={damage=59.5,onattack=yes},
    equippable={equipslot="hands",IsRestricted=no}}}
local lamp={prefab="minerhat",components={equippable={equipslot="head",IsRestricted=no}}}
local inv={FindItem=function(_,fn) if fn(heart) then return heart end end,
    Has=function(_,name,n) assert(name=="fossil_piece") return qty>=n,qty end,
    FindItems=function() return {weapon,lamp} end,GetEquippedItem=no}
actor.components.inventory=inv
local function refusal() return select(2,Stalker.Plan(actor,mound)) end
manager.StalkerExists=yes
assert(refusal()=="another stalker")
manager.StalkerExists=no
actor.components.areaaware.CurrentlyInTag=yes
assert(refusal()=="Atrium reserved")
actor.components.areaaware.CurrentlyInTag=no
left=30
assert(refusal()=="short night")
left=100
mound.form=2
assert(refusal()=="wrong mound")
mound.form=1
heart.prefab="shadowheart_infused"
assert(refusal()=="ordinary shadow heart")
heart.prefab="shadowheart"
qty=3
assert(refusal()=="missing fossils")
qty=4
weapon.components.weapon.damage=48
assert(refusal()=="weapon durability")
weapon.components.weapon.damage=59.5
lamp.components.fueled={IsEmpty=no,rate=1,currentfuel=69}
assert(refusal()=="hands-free light")
lamp.components.fueled.currentfuel=70
assert(Stalker.Plan(actor,mound))
TheWorld.HasTag=yes
lamp.components.fueled.currentfuel=144
assert(refusal()=="hands-free light")
lamp.components.fueled.currentfuel=145
assert(refusal()=="body armor")
TheWorld.HasTag=no
local plan=assert(Stalker.Plan(actor,mound))
assert(plan.key=="stalker_forest" and plan.fossil.initial==8)
local c={key=plan.key,since=0}
TheWorld.components.wicker_survivor={commitment=c}
Stalker.Start(c,plan.fossil)
assert(not Stalker.Update(c,actor) and Live.Bound(mound))
manager.GetStalker=function() return forest end
assert(Stalker.Update(c,actor)=="unexpected stalker")
plan.fossil.given=1
mound.IsValid=no
assert(not Stalker.Update(c,actor) and Live.Bound(forest))
now=10
forest:death({afflicter=actor})
assert(not Stalker.Update(c,actor))
local reward=entity("shadowheart")
reward.components.inventoryitem={GetGrandOwner=no}
forest:loot_prefab_spawned({loot=reward})
assert(not Stalker.Update(c,actor) and Live.Bound(reward))
reward.components.inventoryitem.GetGrandOwner=function() return actor end
qty=8
assert(not Stalker.Update(c,actor)) -- carried replacements alone are insufficient
-- Reproduce the last two pieces of the winter recovery. A rejected
-- approach must leave the other piece eligible, then retry the first one.
local drops={}
for i=1,8 do
    local d=entity("fossil_piece")
    drops[i]=d
    d.distance=i
    d.components.inventoryitem={GetGrandOwner=function() return d.picked and actor end}
    d.picked=i<=6
    forest:loot_prefab_spawned({loot=d})
end
qty=6
actor.GetDistanceSqToInst=function(_,drop) return drop.distance end
inv.GetEquippedItem=function() return lamp end
ACTIONS={PICKUP={}}
BufferedAction=function(who,drop,action)
    assert(who==actor and action==ACTIONS.PICKUP)
    return {target=drop,AddFailAction=function(self,callback) self.onfail=callback end}
end
local action,timeout
local h={actor=actor,submit=function(a,onTimeout) action,timeout=a,onTimeout end}
assert(not Stalker.Update(c,actor) and Live.Bound(drops[7]))
assert(Stalker.Work(h,c) and action.target==drops[7] and action.validfn())
assert(action.wickerStep=="FOSSIL_RECOVER" and not action.wickerDuelTarget)
assert(action.onfail==timeout)
action.onfail()
assert(not Stalker.Update(c,actor) and Live.Bound(drops[8]) and not action.validfn())
drops[8].picked,qty=true,7
assert(not Stalker.Update(c,actor) and not Live.Bound(drops[7]))
now=now+2.1
assert(not Stalker.Update(c,actor) and Live.Bound(drops[7]))
assert(Stalker.Work(h,c) and action.validfn())
timeout()
assert(not Stalker.Update(c,actor) and not Live.Bound(drops[7]))
now=now+2.1
assert(not Stalker.Update(c,actor) and Live.Bound(drops[7]))
drops[7].picked,qty=true,8
assert(Stalker.Update(c,actor)=="victory")
reward.components.inventoryitem.GetGrandOwner=function() return {} end
assert(Stalker.Update(c,actor)=="heart taken")
Live.Unbind(c)
assert(not Live.Boss() and not forest.death)
