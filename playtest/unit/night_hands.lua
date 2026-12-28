-- One torch, one spear, a dark night: who holds what, and when.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now,lit,glow=100,false,false
function GetTime() return now end
FRAMES=1/30
EQUIPSLOTS={HANDS="hands",BODY="body"}
ACTIONS={EQUIP={id="EQUIP"},ATTACK={id="ATTACK"}}
TheWorld={state={isnight=true}}
local mt={}
mt.__index=mt
function mt.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function mt.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function mt.__mul(a,k) return Vector3(a.x*k,0,a.z*k) end
function mt:Dist(b) return math.sqrt((self.x-b.x)^2+(self.z-b.z)^2) end
function mt:GetNormalized() local n=self:Dist(Vector3(0,0,0)); return Vector3(self.x/n,0,self.z/n) end
function Vector3(x,_,z) return setmetatable({x=x,z=z},mt) end
package.loaded.wicker_dark={LitHere=function() return lit end}
package.loaded.wicker_combat_profiles={Get=function(v) return v.known and {} or nil end}
local Movement=require("wicker_combat_movement")

local torch={prefab="torch",components={fueled={currentfuel=60},equippable={equipslot="hands"}}}
local spear={prefab="spear",components={equippable={equipslot="hands"}}}
local hand=torch
local actor
actor={components={
    inventory={GetEquippedItem=function() return hand end,FindItems=function(_,f) return f(torch) and {torch} or {} end},
    combat={GetWeapon=function() return hand end},
    grue={nextHitTime=5},
    playeractionpicker={GetInventoryActions=function(_,item) return {item} end}},
    GetPosition=function() return Vector3(0,0,0) end,
    IsInLight=function() return glow end,
    PushBufferedAction=function(_,item) hand=item end}
local h={actor=actor,findAction=function(list) return list[1] end}
local function foe(prefab,x,tags,target,known)
    return {prefab=prefab,known=known,components={combat={target=target}},HasTag=function(_,t) return tags[t] or false end,
        GetPosition=function() return Vector3(x,0,0) end}
end
local kit={weapon=spear,reach=3}
local run={}

local hound=foe("hound",2,{hound=true},actor,true)
assert(Movement.NightFoe(actor,hound),"a hound on her may be fought by torchlight")
assert(not Movement.NightFoe(actor,foe("hound",2,{},nil,true)),"one that is not after her is left for the day")
assert(not Movement.NightFoe(actor,foe("thing",2,{},actor,false)),"nor one whose moves she does not know")
assert(Movement.Ready(actor,hound,kit),"the spear can wait in the pack")
assert(not Movement.ByTorch(actor,foe("deerclops",2,{epic=true},actor,true)),"the Deerclops keeps its own order")

local how,point=Movement.Draw(h,run,foe("hound",8,{},actor,true),kit)
assert(how=="walk" and math.abs(point.x-5.25)<.01 and hand==torch,"she walks up by the light of the torch")
run.torchAt=now-.1
assert(Movement.Draw(h,run,hound,kit)=="wait" and hand==torch,"it has only just been lit")
glow=true
assert(Movement.Draw(h,run,hound,kit)==nil and hand==spear,"it shines: now the blow")
assert(Movement.Arming(actor),"and the dark does not call the torch back")
now=now+3
assert(not Movement.Arming(actor),"not for longer than a blow takes")
now=now-3; actor.components.grue.nextHitTime=1.5
assert(not Movement.Arming(actor),"nor with Charlie about to strike")
actor.components.grue.nextHitTime=5

lit,hand=true,torch
assert(not Movement.Ready(actor,hound,kit),"beside a fire the spear stays in hand")
TheWorld.state.isnight=false; lit=false
assert(not Movement.Ready(actor,hound,kit),"and by day")
print("PASS the torch changes hands with the weapon only for a blow")
