package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local scripts=assert(os.getenv("DST_SCRIPTS"))
dofile(scripts.."/class.lua")
package.loaded.class=true
dofile(scripts.."/vector3.lua")
local D=require("wicker_combat_deck")
local M=require("wicker_combat_malbatross")
local function yes() return true end
local function no() return false end
local origin=Vector3(0,0,0)
assert(not D.steering(origin,origin,0))
assert(not D.steering(Vector3(3,0,0),origin,4))
for n=0,7 do
    local u=Vector3(math.cos(n*math.pi/4),0,math.sin(n*math.pi/4))
    local across=Vector3(-u.z,0,u.x)
    local course=D.steering(u*20,across*2,4)
    assert(course:Dot(u)>0 and course:Dot(across)<0)
    assert(D.steering(u*7,u*3,4):Dot(u)<0)
    local q=Vector3(-80,0,17)
    assert(M.DodgeScore(q+across*3,q,u,true)>M.DodgeScore(q+u*6,q,u,true))
    assert(M.DodgeScore(q+across*3,q,u,false)<M.DodgeScore(q+u*6,q,u,false))
end
local leak={IsValid=yes,HasTag=yes}
local b={IsValid=yes,components={health={IsDead=no},boatphysics={},hullhealth={leak_indicators={leak}}}}
local a={GetCurrentPlatform=function() return b end}
assert(D.aboard(a,b) and not D.aboard(a,{IsValid=yes,components=b.components}))
assert(D.leak(b)==leak)
leak.HasTag=no
assert(not D.leak(b))
b.components.health.IsDead=yes
assert(not D.aboard(a,b))

-- A kill above water precedes the loot event. Keep the worker in pursuit
-- throughout this gap. An unrelated drop must not complete the commitment.
local Live=require("wicker_commitment_live")
local callbacks={}
local v={prefab="malbatross",ListenForEvent=function(_,name,cb) callbacks[name]=cb end}
local c={}
GetTime=function() return 10 end
b.components.health.IsDead=no
local spec={site={},deck=b}
M.Start(c,a,v,spec)
callbacks.healthdelta(v,{oldpercent=1,newpercent=0,afflicter=a})
callbacks.death(v,{afflicter=a})
assert(Live.Get(c)==b and not M.Update(c,a))
callbacks.loot_prefab_spawned(v,{loot={prefab="feather_robin"}})
assert(Live.Get(c)==b and not M.Update(c,a))
local owner
local bill={prefab="malbatross_beak",IsValid=yes,components={inventoryitem={GetGrandOwner=function() return owner end}}}
callbacks.loot_prefab_spawned(v,{loot=bill})
assert(Live.Get(c)==bill and not M.Update(c,a))
owner=a
leak.HasTag=yes
assert(not M.Update(c,a))
leak.HasTag=no
assert(M.Update(c,a)=="victory")

local now=0
GetTime=function() return now end
TUNING={TOTAL_DAY_TIME=480}
EQUIPSLOTS={HANDS="hands"}
TheSim={FindEntities=function() return {} end}
local line={target={},fisher=a}
a.components={inventory={GetEquippedItem=function() return {components={oceanfishingrod=line}} end}}
a.IsNear=yes
local site={IsValid=yes,GetPosition=function() return origin end,prefab="oceanfish_shoalspawner"}
local other={IsValid=yes}
spec.site=site
c={}
M.Start(c,a,site,spec)
now=209
assert(M.NextShoal({site,other})==site and not M.Update(c,a))
now=210
assert(not M.Update(c,a) and M.NextShoal({site,other})==other)
line.target=nil
assert(not M.Update(c,a))
line.fisher=nil
assert(M.Update(c,a)=="no arrival" and not M.NextShoal({site}))
now=690
assert(M.NextShoal({site})==site)

-- Night reef, boat radius 4. Her last WALKTO ended eight centimetres
-- short of the requested rail. PICKUP must be allowed to close the gap.
local pearl={GetPosition=function() return Vector3(4.99,0,0) end}
a.GetPosition=function() return Vector3(3.30,0,0) end
a.IsNear=function(self,v,d) return self:GetPosition():Dist(v:GetPosition())<=d end
b.GetPosition=function() return origin end
b.GetPhysicsRadius=function() return 4 end
ACTIONS={PICKUP={}}
BufferedAction=function(doer,i,action)
    assert(doer==a and i==pearl and action==ACTIONS.PICKUP)
    return {}
end
local submitted
assert(D.pick({submit=function(act) submitted=act.wickerStep end},{a=a,boat=b,c=c},pearl))
assert(submitted=="DECK_RECOVER")
