-- The new-moon board is an explicit assignment, never nearby decorations.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local yes,no=function() return true end,function() return false end
local t=0
GetTime=function() return t end
ACTIONS={HAMMER={}}
TheWorld={state={isnight=true,isnewmoon=true},HasTag=no,components={wicker_survivor={}}}
local Chess=require("wicker_combat_chess")
local Live=require("wicker_commitment_live")
local function entity(name,x)
    local v={prefab=name,at=Vector3(x,0,0),IsValid=yes,IsInLimbo=no,HasTag=yes,
        components={},listeners={},GetPosition=function(self) return self.at end,
        IsNear=function(self,other,r) return self.at:Dist(other.at)<=r end}
    function v:ListenForEvent(k,fn) self.listeners[k]=fn end
    function v:RemoveEventCallback(k) self.listeners[k]=nil end
    return v
end
local actor=entity("wickerbottom",4)
local pieces,live={},{}
for i,name in ipairs({"knight","bishop","rook"}) do
    local p=entity("chesspiece_"..name,i)
    p.components.workable={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.HAMMER end}
    p.materialid,p._task=1,{}
    pieces[i]=p
    local v=entity("shadow_"..name,i)
    v.level,v.levelupsource=1,{}
    v.components.health={IsDead=no}
    v.WantsToLevelUp=no
    v.sg={HasStateTag=no}
    live[i]=v
end
local extra,active={},{}
TheSim={FindEntities=function(_,x,y,z,r,tags)
    return tags[1]=="chess_moonevent" and extra or active
end}
assert(not Chess.Layout(actor,{pieces[1],pieces[1],pieces[2]}))
TheWorld.state.isnewmoon=false
assert(not Chess.Layout(actor,pieces))
TheWorld.state.isnewmoon=true
pieces[2].materialid=3
assert(not Chess.Layout(actor,pieces))
pieces[2].materialid=2
pieces[3].at.x=14
assert(not Chess.Layout(actor,pieces))
pieces[3].at.x=3
extra={entity("chesspiece_knight",2)}
assert(not Chess.Layout(actor,pieces))
extra={}
local f=assert(Chess.Layout(actor,{pieces[3],pieces[2],pieces[1]}))
local c={}
TheWorld.components.wicker_survivor.commitment=c
Chess.Start(c,f,actor)
assert(Live.Bound(pieces[1]))
pieces[1].listeners.worked(nil,{worker={}})
assert(not f.struck)
pieces[1].listeners.worked(nil,{worker=actor})
for _,v in ipairs(pieces) do v.IsValid=no end
active={live[1],live[2]}
assert(not Chess.Observe(actor.at))
assert(not Chess.Update(c,actor) and not f.set)
active={live[1],live[2],live[3],live[1]}
assert(not Chess.Observe(actor.at))
active=live
assert(not Chess.Update(c,actor) and c.stage==1 and Live.Bound(live[1]))
for i,v in ipairs(live) do
    assert(Chess.Ready(live,i))
    v.components.health.IsDead=yes
    v.listeners.death()
    if i<3 then
        assert(not Chess.Ready(live,i+1) and Live.Bound(live[i+1]))
        for j=i+1,3 do
            live[j].level=i+1
            assert(not Chess.Observe(actor.at))
            table.insert(live[j].levelupsource,v.prefab)
        end
        assert(Chess.Observe(actor.at).stage==i+1)
    end
end
assert(c.finale and not Chess.Update(c,actor))
local heart=entity("shadowheart_infused",1)
local owner
heart.components.inventoryitem={GetGrandOwner=function() return owner end}
live[3].listeners.loot_prefab_spawned(nil,{loot=heart})
assert(not Live.Bound(heart))
heart.prefab="shadowheart"
live[3].listeners.loot_prefab_spawned(nil,{loot=heart})
assert(Live.Bound(heart) and not Chess.Update(c,actor))
owner={}
assert(Chess.Update(c,actor)=="heart taken")
owner=actor
assert(Chess.Update(c,actor)=="victory")
Live.Unbind(c)
assert(not live[3].listeners.death)
EQUIPSLOTS={BODY="body",HANDS="hands"}
local inv={GetEquippedItem=no,IsFull=no}
actor.components.inventory=inv
local items={}
local function suit()
    return {components={equippable={equipslot="body",IsRestricted=no},
        armor={GetAbsorption=function() return .95 end,condition=735}}}
end
for i=1,6 do items[i]=suit() end
local weapon={prefab="hambat",HasOneOfTags=no,components={equippable={equipslot="hands",IsRestricted=no},
    weapon={damage=59.5,onattack=yes}}}
items[7]=weapon
assert(select(2,Chess.Supplies(actor,pieces[1],items))=="body armor durability")
items[8]=suit()
assert(Chess.Supplies(actor,pieces[1],items))
inv.IsFull=yes
assert(select(2,Chess.Supplies(actor,pieces[1],items))=="heart slot")
inv.IsFull=no
weapon.components.weapon.damage=32
assert(select(2,Chess.Supplies(actor,pieces[1],items))=="weapon durability")
