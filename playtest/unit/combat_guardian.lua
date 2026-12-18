-- Guardian charge geometry and loot identity. No stock enemy is driven.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"))
dofile(native.."/class.lua")
package.loaded.class=true
dofile(native.."/vector3.lua")
local Guardian=require("wicker_combat_guardian")
local Live=require("wicker_commitment_live")
local function yes() return true end
local function no() return false end
local here,there=Vector3(0,0,0),Vector3(-11,0,0)
local line=Vector3(1,0,0)
local pillar=Vector3(-2,0,0)
assert(Guardian.Lure(here,there,{pillar},yes):Dist(Vector3(1.6,0,0))<.01)
assert(not Guardian.Lure(here,there,{Vector3(-7,0,0)},yes))
assert(not Guardian.Lure(here,there,{pillar},no))
-- The nearest point only grazes this pillar. Spend the extra three
-- units to stand directly behind it when the route is clear.
local post=Vector3(17,0,0)
local flank=Vector3(20.6,0,6)
assert(Guardian.Lure(flank,here,{post},yes):Dist(Vector3(20.6,0,0))<.01)
local p=Guardian.Escape(here,there,here,line,{Vector3(0,0,7)},yes)
assert(p.z < -6 and math.abs(p.x)<.01)
assert(not Guardian.Escape(here,there,here,line,{},no))
p=Guardian.Escape(here,Vector3(2,0,0),here,nil,{},function(q) return q.z>1 end)
assert(p.z>1 and p:Dist(Vector3(2,0,0))>=8)
local now=0
GetTime=function() return now end
local actor={GetPosition=function() return here end}
local c={}
TheWorld={components={wicker_survivor={commitment=c}}}
local function entity(name)
    local v={prefab=name,IsValid=yes,GetPosition=function() return here end,components={}}
    function v:ListenForEvent(event,fn) self[event]=fn end
    function v:RemoveEventCallback(event,fn) self[event]=nil end
    return v
end
local boss=entity("minotaur")
local old=entity("minotaurchest")
local scene={old}
TheSim={FindEntities=function() return scene end}
Live.Bind(c,boss)
Guardian.Watch(c,actor,boss)
Guardian.Died(c,boss)
local horn,key,other=entity("minotaurhorn"),entity("atrium_key"),{}
local function give(item,who)
    item.components.inventoryitem={GetGrandOwner=function() return who end}
end
give(horn,nil)
boss.loot_prefab_spawned(nil,{loot=horn})
local spawner=entity("minotaurchestspawner")
spawner.minotaur=other
scene={spawner}
assert(not Guardian.Update(c,actor) and Live.Bound(horn))
give(horn,other)
assert(Guardian.Update(c,actor)=="horn taken")
give(horn,actor)
local fresh=entity("minotaurchest")
scene={fresh}
assert(not Guardian.Update(c,actor) and not Live.Bound(fresh))
spawner.minotaur=boss
scene={spawner}
assert(not Guardian.Update(c,actor))
scene={old,fresh}
assert(not Guardian.Update(c,actor) and Live.Bound(fresh))
local box={GetItemSlot=function(_,i) assert(i==key) return 2 end,
    IsOpenedBy=function(_,who) return who==actor end,
    FindItem=function(_,test) assert(test(key)) return key end,
    MoveItemFromCountOfSlot=function(_,slot,to,n,by)
        assert(slot==2 and to==actor and by==actor and n==1)
        give(key,to)
    end}
fresh.components.container=box
actor.components={inventory={CanAcceptCount=function() return 1 end}}
local h={actor=actor}
function h:atContainer(v,transfer,valid,label)
    assert(v==fresh and valid() and label=="GUARDIAN_KEY")
    return transfer()
end
assert(Guardian.Work(h,c))
assert(Guardian.Update(c,actor)=="victory")
Live.Unbind(c)
assert(not boss.loot_prefab_spawned)
assert(Guardian.Update({finale=0},actor)=="lost guardian drops")
