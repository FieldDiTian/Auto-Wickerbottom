package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Worm=require("wicker_combat_worm")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(name)
    local i={prefab=name,IsValid=yes,IsInLimbo=no,components={}}
    function i:ListenForEvent(k,fn) self[k]=fn end
    function i:RemoveEventCallback(k,fn) if self[k]==fn then self[k]=nil end end
    return i
end
local a=entity("wickerbottom")
local v=entity("worm_boss")
local dirt=entity("worm_boss_dirt")
local chunk={dirt_start=dirt}
dirt.worm,dirt.chunk=v,chunk
assert(Worm.Linked(dirt,v))
assert(not Worm.Linked(dirt,entity("worm_boss")))
chunk.dirt_start=entity(dirt.prefab)
assert(not Worm.Linked(dirt,v))
chunk.dirt_end=dirt
assert(Worm.Linked(dirt,v))
dirt.IsInLimbo=yes
assert(not Worm.Linked(dirt,v))
dirt.IsInLimbo=no
local t=0
GetTime=function() return t end
local c={key="worm_boss"}
v.components.combat={redirected_from=dirt}
Worm.Start(c,a,v)
v:healthdelta({oldpercent=1,newpercent=.98,afflicter=a})
v:death({afflicter=a})
local wrong=entity("chesspiece_wormboss_shadow_sketch")
v:loot_prefab_spawned({loot=wrong})
assert(Live.Get(c)==v)
local sketch=entity("sketch")
local owner
sketch.GetSpecificSketchPrefab=function() return "chesspiece_wormboss_sketch" end
sketch.components.inventoryitem={GetGrandOwner=function() return owner end}
v:loot_prefab_spawned({loot=sketch})
assert(Live.Get(c)==sketch)
assert(not Worm.Update(c,a))
owner=a
assert(Worm.Update(c,a)=="victory")
Live.Unbind(c)
assert(not v.death and not v.healthdelta)
-- Only the split projectile redirected by this dirt may confirm the action.
local Combat=require("wicker_combat")
local stack=entity("blowdart_pipe")
local shot=entity("blowdart_pipe")
shot.components.projectile={speed=50}
a.GetDistanceSqToInst=function() return 36 end
local act={wickerCombat={target=dirt,weapon=stack,dart=true,worm=v},wickerEffect=false}
local stop=Combat.WatchHit(a,act)
a:onattackother({target=dirt,weapon=stack})
a:dropitem({item=shot})
v.components.combat={redirected_from=chunk.dirt_start}
local event={target=v,weapon=shot,from_doattack=true,damageresolved=100}
a:onhitother(event)
assert(not act.wickerEffect)
v.components.combat.redirected_from=dirt
event.weapon=stack
a:onhitother(event)
assert(not act.wickerEffect)
event.weapon=shot
a:onhitother(event)
assert(act.wickerEffect)
stop()

-- A ritual needs the shadow worm. Don't consume the ordinary wave while
-- the NPC or censer is still missing, or while carrying reflective armor.
local dunes={dirt}
local creatures={}
TheSim={FindEntities=function(_,x,y,z,r) return r==30 and dunes or creatures end}
TheWorld={components={atriumritualorgantracker={NeedsRitualOrgan=yes}}}
EQUIPSLOTS={BODY="body",HANDS="hands"}
a.Transform={GetWorldPosition=function() return 0,0,0 end}
v.components.combat.target=a
v.components.health={IsDead=no}
local chest=entity("armor_lunarplant")
local kit={wormlight=1,uses=310}
local spare=entity("sword_lunarplant")
spare.HasOneOfTags=function() return false end
spare.components.weapon={damage=38}
spare.components.equippable={equipslot="hands",IsRestricted=function() return false end}

spare.components.finiteuses={GetUses=function() return kit.uses end}
local censer=entity("thurible")
censer.components.fueled={IsEmpty=yes}
a.components.inventory={
    Has=function(_,name,n) return (kit[name] or 0)>=n end,
    FindItems=function(_,test) return test(censer) and {censer} or test(spare) and {spare} or {} end,
    GetEquippedItem=function() return chest end,
}
assert(not Worm.Discover(a))
local npc=entity("stalker_npc")
npc.cancorrupt=true
creatures={npc}
assert(not Worm.Discover(a))
censer.components.fueled.IsEmpty=no
assert(not Worm.Discover(a))
chest.prefab="armor_voidcloth"
local live,spec=Worm.Discover(a)
assert(live==v and spec.npc==npc and spec.key=="worm_boss_shadow")
kit.uses=0
assert(not Worm.Discover(a))
kit.uses=200
creatures={}
TheWorld.components.atriumritualorgantracker.NeedsRitualOrgan=no
local normal,plan=Worm.Discover(a)
assert(normal==v and not plan.npc and plan.key=="worm_boss")
v.components.combat.target=npc
assert(not Worm.Discover(a))

-- One-chunk conversions recreate only a mound. Neither another worm that
-- was already present nor an unrelated new mound can inherit the order.
local function newShadow(distance)
    local other=entity("worm_boss_shadow")
    local i=entity("worm_boss_shadow_dirt")
    i.worm,i.chunk=other,{dirt_start=i}
    i.GetPosition=function() return {Dist=function() return distance end} end
    return i
end
local old,far,nextMound=newShadow(0),newShadow(12),newShadow(0)
v.head=entity("worm_boss_head")
v.head.sg={currentstate={name="stalker_corruption_pre"}}
v.head.GetPosition=function() return {} end
c={key="worm_boss_shadow"}
dunes={dirt,old}
Worm.Start(c,a,v,npc)
assert(not Worm.Update(c,a))
v.IsValid=no
dunes={old,far}
assert(not Worm.Update(c,a) and Live.Get(c)==v)
dunes={old,far,nextMound}
assert(not Worm.Update(c,a) and Live.Get(c)==nextMound.worm)
Live.Unbind(c)
