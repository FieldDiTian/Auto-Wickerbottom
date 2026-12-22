-- She plays as a real player: entities within camera reach stay awake while
-- she is near, using only the stock sleep switch (re-parenting leaves the
-- physics body behind: the pig animates and attacks but never moves).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
PLAYER_CAMERA_SEE_DISTANCE=40
local now=0
function GetTime() return now end
local parented=0
local function entity(prefab)
    local e={prefab=prefab,asleep=true,components={}}
    e.entity={SetCanSleep=function(_,v) e.canSleep=v end,SetParent=function(_,p) if p then parented=parented+1;e.woken=e.prefab end end,GetParent=function() end}
    e.Transform={GetWorldPosition=function() return 1,0,1 end,GetRotation=function() return 0 end,SetPosition=function() end,SetRotation=function() end}
    function e:IsValid() return true end
    function e:IsAsleep() return self.asleep end
    return e
end
local pig,den,plow=entity("pigman"),entity("spiderden"),entity("farm_plow")
pig.Physics={GetMass=function() return 75 end}
den.Physics={GetMass=function() return 0 end}
plow._wickerAwake=true
local actor={Network={},Transform={GetWorldPosition=function() return 0,0,0 end},
    components={health={IsDead=function() return false end}},entity={WorldToLocalSpace=function(_,x,y,z) return x,y,z end}}
function actor:HasTag() return false end
function actor:ListenForEvent() end
local around={pig,den,plow}
TheSim={FindEntities=function() return around end}
local Presence=require("wicker_pig_presence")
Presence.Update(actor)
assert(pig.canSleep==false and den.canSleep==false,"everything in reach is kept awake")
assert(plow.canSleep==nil,"an entity held by its owner is left to it")
assert(den.woken=="spiderden","a sleeping static den is woken in place")
assert(pig.woken==nil,"a moving creature is never re-parented")
den.canSleep=true
now=now+.5;Presence.Update(actor)
assert(den.canSleep==true,"updates are throttled")
now=now+1;Presence.Update(actor)
assert(den.canSleep==false,"re-asserted when another module let it sleep beside her")
around={pig}
now=now+1;Presence.Update(actor)
assert(den.canSleep==true and pig.canSleep==false,"released once out of reach")
print("PASS entities within camera reach of her stay awake like a player's")
