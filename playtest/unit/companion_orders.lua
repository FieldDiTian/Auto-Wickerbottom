package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local A=require("wicker_autonomy")
local Runtime=require("wicker_boss_commitment")
local C=require("robot/commitment")
local actor={components={health={IsDead=function() return false end}},HasTag=function() return false end}
local s={actor=actor,orderQueue={}}
TheWorld={components={wicker_survivor=s}}
function GetTime() return 10 end

-- Neither a mission stage nor proximity can start a campaign while disabled.
for _,node in ipairs({"shadow_S031","celestial_C071","celestial_C058","celestial_C098","celestial_C101"}) do
    s.missionStage={node=node,status="active"}
    Runtime.Update(actor)
    assert(not s.commitment and not package.loaded.wicker_boss_candidates)
end
local threat={prefab="malbatross",IsValid=function() return true end,components={combat={target={}}}}
local offered=false
Runtime.OpenMalbatross=function(a,t) assert(a==actor and t==threat); offered=true;return true end
Runtime.Offer(actor,threat)
assert(not offered)
threat.components.combat.target=actor
assert(Runtime.Offer(actor,threat) and offered)

-- Simulate an admitted candidate and the next boot with the option off.
package.loaded.wicker_boss_candidates={Update=function(owner)
    C.Begin(owner,{boss="alterguardian_phase1"},{x=1,z=2},1).moonStep="start"
end}
A.enabled=true
Runtime.Update(actor)
assert(s.commitment.origin=="autonomous")
A.Configure(false)
s.commitment=C.Load(s.commitment)
s.commitment.waiting={{kind="battle",id=41,x=3,z=4}}
Runtime.Update(actor)
assert(not s.commitment and s.lastCommitment.reason=="autonomous missions disabled")
assert(s.playerOrder.id==41)
for _,key in ipairs({"crabking","sharkboi","malbatross","wagboss_robot","worm_boss","worm_boss_shadow","legacy"}) do
    local c=C.Begin(s,{boss=key},nil,1)
    if key=="legacy" then c.atriumStep="open" end
    C.Load(c)
    Runtime.Update(actor)
    assert(not s.commitment and s.lastCommitment.reason=="autonomous missions disabled")
end
assert(not package.loaded.wicker_combat_champion and not package.loaded.wicker_combat_fuelweaver)
-- Hold must stay a tile order even with the optional missions disabled.
function Vector3(x,y,z) return {x=x,y=y,z=z} end
TheNet={IsDedicatedOfflineCluster=function() return true end}
TheWorld.Map={CanCastAtPoint=function() return true end,GetTileCenterPoint=function() return 2,0,6 end}
actor.PushEvent=function() end
actor.IsValid=function() return true end
local Orders=require("wicker_player_orders")
assert(Orders.Scripted("holder","hold",{x=3,z=5}))
assert(s.standby.defend and s.standby.x==2 and s.standby.z==6 and s.playerOrder.kind=="battle")
print("companion_orders ok")
