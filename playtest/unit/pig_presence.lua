-- Waking a dormant pig near her uses only the stock sleep switch. Moving
-- its entity under another parent leaves the physics body behind: the pig
-- then animates and attacks but never moves.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
PLAYER_CAMERA_SEE_DISTANCE=40
local parented=0
local pig={prefab="pigman",asleep=true,components={health={IsDead=function() return false end}}}
pig.entity={SetCanSleep=function(_,v) pig.canSleep=v end,
    SetParent=function() parented=parented+1 end,GetParent=function() end}
function pig:IsValid() return true end
function pig:IsAsleep() return self.asleep end
local actor={Network={},Transform={GetWorldPosition=function() return 0,0,0 end},
    components={health={IsDead=function() return false end}},entity={}}
function actor:HasTag() return false end
function actor:IsAsleep() return false end
function actor:ListenForEvent() end
TheSim={FindEntities=function() return {pig} end}
local Presence=require("wicker_pig_presence")
Presence.Update(actor)
assert(pig.canSleep==false,"the pig is kept awake")
assert(parented==0,"the pig is never re-parented")
Presence.Update(actor)
assert(parented==0 and pig.canSleep==false)
print("PASS nearby pigs are woken with the stock sleep switch only")
