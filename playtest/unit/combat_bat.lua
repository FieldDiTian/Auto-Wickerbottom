package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Bat=require("wicker_combat_bat")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(name)
    local i={prefab=name,IsValid=yes,components={}}
    function i:ListenForEvent(k,fn) self[k]=fn end
    function i:RemoveEventCallback(k,fn) if self[k]==fn then self[k]=nil end end
    return i
end
FRAMES=1/30
local frame,t=4,0
GetTime=function() return t end
local a=entity("wickerbottom")
a.IsNear=yes
a.Transform={GetWorldPosition=function() return 0,0,0 end}
local blade,lamp=entity("sword_lunarplant"),entity("thurible")
lamp.components.fueled={IsEmpty=no}
a.components.inventory={Has=yes,FindItems=function(_,fn)
    local r={}
    for _,i in ipairs({blade,lamp}) do if fn(i) then r[#r+1]=i end end
    return r
end}
local tracker={NeedsRitualOrgan=no}
TheWorld={HasTag=yes,components={atriumritualorgantracker=tracker}}
local nearby={}
TheSim={FindEntities=function() return nearby end}
local den=entity("batbosscave")
local sp={childrenoutside={},childreninside=1}
den.components.childspawner=sp
assert(Bat.Plan(a,den,false).den==den)
sp.childreninside=0
assert(not Bat.Plan(a,den,false))
sp.childreninside=1
tracker.NeedsRitualOrgan=yes
assert(not Bat.Plan(a,den,false))
local npc=entity("stalker_npc")
npc.cancorrupt=true
nearby={npc}
assert(Bat.Plan(a,den,true).npc==npc)
lamp.components.fueled.IsEmpty=yes
assert(not Bat.Plan(a,den,true))
local function bat()
    local i=entity("bat_boss_shadow")
    i.components.health={IsDead=no}
    i.sg={currentstate={name="chomp_fail"},GetTimeInState=function() return frame*FRAMES end}
    i.components.entitytracker={GetEntity=function() return i.peer end}
    return i
end
local first,second=bat(),bat()
assert(Bat.Danger(first))
frame=5
assert(not Bat.Danger(first))
first.sg.currentstate.name="chomp_attack"
assert(Bat.Danger(first))
local c={key="bat_boss_shadow"}
TheWorld.components.wicker_survivor={commitment=c}
Bat.Start(c,a,first,{})
first.peer=second
assert(not Bat.Update(c,a) and not second.death)
second.peer=first
assert(not Bat.Update(c,a) and second.death)
first:healthdelta({newpercent=0,oldpercent=.3,afflicter=a})
first:death({afflicter=a})
first.peer,second.peer=nil,nil
assert(not Bat.Update(c,a) and Live.Get(c)==second)
local function drop(src,name)
    local i=entity(name)
    i.components.inventoryitem={GetGrandOwner=function() return i.owner end}
    src:loot_prefab_spawned({loot=i})
    return i
end
local organ=drop(first,"atrium_ritual_organ_bat")
organ.owner=a
second:death({afflicter=a})
assert(not Bat.Update(c,a))
second:healthdelta({newpercent=0,oldpercent=.003,afflicter=a})
local sketch=drop(second,"chesspiece_batboss_shadow_sketch")
sketch.owner=a
assert(not Bat.Update(c,a))
organ=drop(second,"atrium_ritual_organ_bat")
assert(not Bat.Update(c,a) and Live.Get(c)==organ)
organ.owner=a
assert(Bat.Update(c,a)=="victory")
Live.Unbind(c)
assert(not first.death and not second.death)
local foreign=bat()
Bat.Start(c,a,foreign,{})
foreign:healthdelta({newpercent=.3,oldpercent=.5,afflicter=a})
foreign:death({afflicter=npc})
assert(Bat.Update(c,a)=="unconfirmed bat death")
Live.Unbind(c)

-- A bat in the head slot must never be assigned a DROP coordinate.
-- Native UNEQUIP is instant and rejects a stale slot after a helmet swap.
EQUIPSLOTS={HEAD="head"}
ACTIONS={UNEQUIP={instant=true}}
local attached=bat()
local head=attached
a.components.inventory.GetEquippedItem=function(_,slot)
    assert(slot=="head")
    return head
end
BufferedAction=function(actor,target,action,item,pt)
    assert(actor==a and not target and action==ACTIONS.UNEQUIP and item==attached and not pt)
    return {action=action,invobject=item}
end
Bat.Start(c,a,attached,{})
local submitted
assert(Bat.Work({actor=a,submit=function(act) submitted=act end},c))
assert(submitted.wickerStep=="BAT_REMOVE" and submitted.validfn())
head=entity("lunarplanthat")
assert(not submitted.validfn())
Live.Unbind(c)

local vec={}
vec.__index=vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},vec) end
function vec.__add(p,q) return Vector3(p.x+q.x,0,p.z+q.z) end
function vec.__sub(p,q) return Vector3(p.x-q.x,0,p.z-q.z) end
function vec.__mul(p,n) return Vector3(p.x*n,0,p.z*n) end
function vec:Dot(q) return self.x*q.x+self.z*q.z end
function vec:LengthSq() return self:Dot(self) end
function vec:DistSq(q) return (self-q):LengthSq() end
local denPos=Vector3(0,0,0)
local from=Vector3(24,0,0)
local pt=Bat.DenExit(a,from,denPos,0,yes)
assert(pt and math.abs(pt:DistSq(from)-144)<.001 and pt:DistSq(denPos)>256)
assert(not Bat.DenExit(a,from,denPos,0,no))
assert(not Bat.DenExit(a,Vector3(16,0,0),denPos,0,yes))
