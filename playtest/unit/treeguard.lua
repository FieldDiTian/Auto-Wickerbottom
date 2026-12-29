-- Lua 5.1. Treeguard: cones packed before felling, one planted within five of
-- it between blows, trees it would hear left alone, a sleeping one no raid.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local native=assert(os.getenv("DST_SCRIPTS"),"set DST_SCRIPTS")
dofile(native.."/class.lua");package.loaded.class=true
dofile(native.."/vector3.lua")
ACTIONS={DEPLOY={id="DEPLOY"}}
local G=require("wicker_treeguard")
local asleep,attack=false,false
local leif={prefab="leif",pos=Vector3(6,0,0),components={health={IsDead=function() return false end},sleeper={IsAsleep=function() return asleep end}},
    sg={HasStateTag=function(_,t) return attack and t=="attack" end}}
function leif:IsValid() return true end
function leif:GetPosition() return self.pos end
TheWorld={state={isday=true},Map={CanDeployPlantAtPoint=function() return true end}}
TheSim={FindEntities=function(_,x,y,z,r) return leif.pos:DistSq(Vector3(x,0,z))<=r*r and {leif} or {} end}
local cones,stored=0,9
local item={prefab="pinecone",IsValid=function() return true end,components={stackable={StackSize=function() return cones end}}}
local actor={pos=Vector3(0,0,0),components={inventory={FindItem=function(_,f) return cones>0 and f(item) and item or nil end,
    FindItems=function(_,f) return cones>0 and f(item) and {item} or {} end}}}
function actor:GetPosition() return self.pos end
function actor:IsNear(v,r) return self.pos:DistSq(v.pos)<=r*r end
local fetched,put
local h={actor=actor,counts=function() return {pinecone=cones+stored} end,fetch=function(_,n,k) fetched={n,k};return true end,
    point=function(_,q,i,a,valid) if valid() then put={q=q,i=i,a=a};return true end return false end}
assert(G.Pack(h) and fetched[1]=="pinecone" and fetched[2]==6)
cones=4;assert(not G.Pack(h),"enough with her")
cones,stored=0,0;assert(not G.Pack(h),"none at home: the axe goes without")
assert(not G.Calm(h),"no cone, no trick")
do
    local find,nav,field=TheSim.FindEntities,package.loaded.wicker_land_navigation,package.loaded.wicker_field_safety
    local log,safe,slots,picked=false,true,2
    local inv=actor.components.inventory
    local drop={prefab="pinecone",pos=Vector3(2,0,0),components={inventoryitem={}},GetPosition=actor.GetPosition}
    TheSim.FindEntities=function() return {drop} end
    package.loaded.wicker_land_navigation={Leg=function() return true end}
    package.loaded.wicker_field_safety={SafeLeg=function() return safe end}
    inv.Has=function() return log end
    inv.CanAcceptCount=function() return 1 end
    h.felling={tree=item}
    h.available=function() return true end
    h.freeSlots=function() return slots end
    h.pickup=function(_,v,check,_,label)
        assert(v==drop and label=="PACK_FELLING_CONE")
        picked=check
        return check()
    end
    assert(not G.Pack(h),"first wood before an optional pickup")
    log=true
    assert(G.Pack(h) and picked())
    safe=false
    assert(not picked() and not G.Pack(h),"unsafe ground")
    safe,slots=true,1
    assert(not G.Pack(h),"keep the slot when the log stack is full")
    TheSim.FindEntities,package.loaded.wicker_land_navigation,package.loaded.wicker_field_safety=find,nav,field
    h.felling=nil
end
cones=4;assert(G.Calm(h) and put.a==ACTIONS.DEPLOY and put.i==item and put.q:Dist(leif.pos)<5,"close beside it")
do
    local point=h.point
    local attempts=0
    h.context={raid={boss=leif,guardHome=false}}
    h.point=function(...) attempts=attempts+1;return point(...) end
    leif.pos=Vector3(7.6,0,0)
    assert(not G.Calm(h) and attempts==0,"no submission when the raid would block every planting point")
    leif.pos=Vector3(6.6,0,0)
    assert(G.Calm(h) and attempts==1 and put.q:Dist(actor.pos)<=2 and put.q:Dist(leif.pos)<5)
    h.context,h.point=nil,point
end
attack,leif.pos,put=true,Vector3(4,0,0),nil;assert(not G.Calm(h),"not under its arm")
attack,asleep=false,true;assert(not G.Calm(h) and G.Asleep(leif))
assert(G.Hears(Vector3(20,0,0)) and not G.Hears(Vector3(40,0,0)))
assert(not G.Is(nil) and not G.Is({prefab="bearger"}))
print("PASS treeguard cones, spacing, sleep and hearing")
