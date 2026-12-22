package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local T=require("wicker_combat_towers")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function entity(name)
    local i={prefab=name,IsValid=yes,components={}}
    function i:ListenForEvent(k,fn) self[k]=fn end
    function i:RemoveEventCallback(k,fn) if self[k]==fn then self[k]=nil end end
    return i
end
local at=0
GetTime=function() return at end
EQUIPSLOTS={HANDS="hands"}
local blade=entity("sword_lunarplant")
local a,t=entity("wickerbottom"),entity("vault_key_trial")
local slots,counts,stacks={},{},{}
a.Transform={GetWorldPosition=function() return 0,0,0 end}
a.IsNear=yes
a.components.inventory={Has=function(_,id,n) return (counts[id] or 0)>=n end,
    FindItems=function(_,fn)
        local v=fn(blade) and {blade} or {}
        for _,i in ipairs(stacks) do if fn(i) then v[#v+1]=i end end
        return v
    end}
t.components.entitytracker={GetEntity=function(_,id) return slots[id] end}
TheWorld={Map={IsPointInVaultRoom=yes}}
for n=1,4 do
    slots["activator"..n]={GotSpark=function() return false end}
    slots["pillar"..n]={}
end
assert(not T.Plan(a,t))
counts.security_pulse_cage_full=4
counts.torch=1

counts.gunpowder=120
for n=1,3 do stacks[n]={prefab="gunpowder",components={stackable={StackSize=function() return 40 end}}} end
assert(not T.Plan(a,t))
stacks[4]=stacks[1]
counts.gunpowder=160
assert(not T.Plan(a,t,true),"powder cannot replace a melee weapon")
counts.blowdart_pipe=240
assert(not T.Plan(a,t,true),"darts do not satisfy the tower check")
for n=1,6 do stacks[n]={prefab="voidcloth_boomerang",components={finiteuses={GetUses=function() return 85 end}}} end
assert(not T.Plan(a,t,true),"ranged stock cannot stand in for a blade")
blade.HasOneOfTags=function() return false end
blade.components.weapon={damage=38}
blade.components.equippable={equipslot="hands",IsRestricted=function() return false end}
local spec=assert(T.Plan(a,t,true))
assert(not spec.powder and spec.puzzle)
assert(not T.DropIndex(1,"vault_pillar_guard_piece_2"))
assert(not T.DropIndex(1,"chesspiece_vault_pillar_guard_sketch",false))
for i=3,4 do assert(T.DropIndex(i,"vault_pillar_guard_piece_3")==i) end
local function open()
    local c={}
    T.Start(c,a,t,spec)
    for n=1,4 do
        local v=entity("vault_pillar_guard")
        v.trial=t
        v.components.health={IsDead=function() return false end}
        slots["guard"..n]=v
    end
    assert(not T.Update(c,a))
    return c
end
local c=open()
slots.guard2:healthdelta({oldpercent=1,newpercent=.5,afflicter={}})
assert(T.Update(c,a)=="outside damage")
Live.Unbind(c)
c=open()
local function drop(v,name)
    local i=entity(name)
    i.components.inventoryitem={GetGrandOwner=function() return a end}
    v:loot_prefab_spawned({loot=i})
    return i
end
for n=1,4 do
    local v=slots["guard"..n]
    v:death({afflicter=a})
    v:death({afflicter=a})
    drop(v,"vault_pillar_guard_piece_"..math.min(n,3))
    if n==3 then drop(v,"chesspiece_vault_pillar_guard_sketch") end
    assert(not T.Update(c,a))
end
drop(slots.guard4,"chesspiece_vault_pillar_guard_sketch")
assert(not T.Update(c,a))
at=61
assert(T.Update(c,a)=="trial stalled")
Live.Unbind(c)
spec.puzzle=false
c=open()
for n=1,4 do
    local v=slots["guard"..n]
    v:death({afflicter=a})
    drop(v,"vault_pillar_guard_piece_"..math.min(n,3))
end
assert(not T.Update(c,a))
local last=drop(slots.guard4,"chesspiece_vault_pillar_guard_sketch")
last.components.inventoryitem.GetGrandOwner=function() return nil end
assert(not T.Update(c,a))
last.components.inventoryitem.GetGrandOwner=function() return a end
assert(T.Update(c,a)=="victory")
Live.Unbind(c)
