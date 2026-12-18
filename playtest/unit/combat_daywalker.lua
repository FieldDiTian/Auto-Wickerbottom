package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local Pig=require("wicker_combat_daywalker")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local function entity(name,x)
    local e={prefab=name,components={},IsValid=yes}
    function e:ListenForEvent(event,fn) self[event]=fn end
    function e:RemoveEventCallback(event) self[event]=nil end
    function e:GetPosition() return Vector3(x,0,0) end
    return e
end
local v=entity("daywalker",0)
v.chained=true
v.components.health={IsDead=no}
local function post(x)
    local p=entity("daywalker_pillar",x)
    p.GetPrisoner=function() return v end
    p.IsResonating=no
    p.components.workable={CanBeWorked=yes,GetWorkLeft=function(self) return self.work end,work=10}
    return p
end
local a,b,d=post(1),post(6),post(-5)
local other=post(-3)
other.GetPrisoner=function() return {} end
TheSim={FindEntities=function() return {a,b,d,other} end}
local posts=Pig.Pillars(v)
assert(#posts==3)
local here=v:GetPosition()
assert(Pig.Next(here,posts)==a)
a.components.workable.work=1
assert(Pig.Next(here,posts)==d)
b.components.workable.work=1
d.components.workable.work=1
assert(Pig.Next(here,posts)==a)
a.IsResonating=yes
assert(Pig.Next(here,posts)==d)
d.IsResonating=yes
assert(Pig.Next(here,posts)==b)
b.IsResonating=yes
assert(not Pig.Next(here,posts))
a.IsResonating=no
assert(Pig.Next(here,posts)==a)
local actor=entity("wickerbottom",2)
local now=0
GetTime=function() return now end
local supplies={dreadstone=3,horrorfuel=1}
actor.components.inventory={Has=function(_,name) return true,supplies[name] end,FindItems=function() return {} end}
local c={since=0,key="daywalker"}
TheWorld={components={wicker_survivor={commitment=c}}}
assert(Pig.Update(c,actor)=="recheck prisoner")
Pig.Start(c,actor,v)
assert(Live.Bound(v))
now=81
assert(Pig.Update(c,actor)=="prison timeout")
v:daywalkerchainbreak()
v.chained=false
assert(not Pig.Update(c,actor))
v.defeated=true
v:minhealth({afflicter=other})
assert(Pig.Update(c,actor)=="lost finishing blow")
v:minhealth({afflicter=actor})
assert(not Pig.Update(c,actor))
local function item(name,n,plan)
    local i=entity(name,2)
    i.components.inventoryitem={GetGrandOwner=function() return actor end}
    i.components.stackable={StackSize=function() return n end}
    i.recipetouse=plan
    return {loot=i}
end
a:loot_prefab_spawned(item("dreadstone",3))
b:loot_prefab_spawned(item("dreadstone",4))
v:loot_prefab_spawned(item("horrorfuel",4))
v:loot_prefab_spawned(item("blueprint",1,"armordreadstone"))
v:loot_prefab_spawned(item("blueprint",1,"wall_dreadstone_item"))
v.looted=true
assert(not Pig.Update(c,actor))
v:loot_prefab_spawned(item("blueprint",1,"dreadstonehat"))
supplies.dreadstone,supplies.horrorfuel=7,4
assert(not Pig.Update(c,actor))
supplies.dreadstone,supplies.horrorfuel=10,5
assert(Pig.Update(c,actor)=="victory")
Live.Unbind(c)
local Combat=require("wicker_combat")
ACTIONS={MINE={},WALKTO={},ATTACK={}}
local strike={wickerStep="PRISON_MINE",wickerDuelTarget=v,target=b,action=ACTIONS.MINE}
local h={actor=actor}
b.components.workable.lastworker=other
assert(not Combat.Replan(h,strike,false,"native action failed"))
b.components.workable.lastworker=actor
assert(Combat.Replan(h,strike,false,"native action failed")=="pillar resonating")
b.IsResonating=no
assert(not Combat.Replan(h,strike,false,"native action failed"))
local origin=Vector3(0,0,0)
local dir=Vector3(1,0,0)
assert(Pig.Side(Vector3(0,0,9),origin,dir,yes).z==2)
assert(Pig.Side(origin,origin,dir,function(p) return p.z<0 end).z==-7)
assert(not Pig.Side(origin,origin,dir,no))
local off=Vector3(0,0,1)
assert(Pig.Slam(off,origin,origin,dir,yes).z==8)
assert(Pig.Slam(off,origin,origin,dir,function(p) return p.z<=4 end).z==4)
assert(Pig.Slam(off,origin,origin,dir,function(p) return p.z<0 end).z==-6)
assert(not Pig.Slam(off,origin,origin,dir,no))
local file=assert(io.open("autonomous_wickerbottom/scripts/wicker_combat_daywalker.lua"))
local source=file:read("*a")
file:close()
assert(not source:find("purpleamulet",1,true) and not source:find("yellowamulet",1,true))
local hound=entity("hound",0)
hound.components.health={IsDead=no}
hound.components.combat={target=actor}
actor.components.combat={CanTarget=yes}
assert(Pig.Attacker(actor,hound))
hound.components.combat.target=other
assert(not Pig.Attacker(actor,hound))
hound.components.combat.target=actor
hound.prefab="pigman"
assert(not Pig.Attacker(actor,hound))
hound.prefab="terrorbeak"
actor.components.combat.CanTarget=no
assert(not Pig.Attacker(actor,hound))
