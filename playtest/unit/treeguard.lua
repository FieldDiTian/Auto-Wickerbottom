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
cones=4;assert(G.Calm(h) and put.a==ACTIONS.DEPLOY and put.i==item and put.q:Dist(leif.pos)<5,"close beside it")
attack,leif.pos,put=true,Vector3(4,0,0),nil;assert(not G.Calm(h),"not under its arm")
attack,asleep=false,true;assert(not G.Calm(h) and G.Asleep(leif))
assert(G.Hears(Vector3(20,0,0)) and not G.Hears(Vector3(40,0,0)))
assert(not G.Is(nil) and not G.Is({prefab="bearger"}))
print("PASS treeguard cones, spacing, sleep and hearing")
