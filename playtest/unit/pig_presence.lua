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
    function e:IsInLimbo() return false end
    function e:HasTag(t) return self.tag==t end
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
local far=false
function actor:IsNear() return not far end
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
-- A sleeping giant is woken with its body off, then put back where it stood.
local giant,steps=entity("deerclops"),{}
giant.tag="epic"
giant.Physics={GetMass=function() return 1000 end,SetActive=function(_,v) steps[#steps+1]=v and "on" or "off" end,
    Teleport=function(_,x,y,z) assert(x==1 and y==0 and z==1);steps[#steps+1]="teleport" end}
giant.entity.SetParent=function(_,p) steps[#steps+1]=p and "attach" or "detach" end
around={giant,pig}
now=now+1;Presence.Update(actor)
assert(table.concat(steps," ")=="off attach detach on teleport" and pig.woken==nil,table.concat(steps," "))
giant.asleep=false
now=now+1;Presence.Update(actor)
assert(#steps==5,"an awake giant is left alone")
-- Asleep, the gestalt of a burning corpse never flew off and the giant rose.
local ghost=entity("corpse_gestalt")
ghost.Physics={GetMass=function() return 1 end,SetActive=function() end,Teleport=function() end}
around={ghost,pig}
now=now+1;Presence.Update(actor)
assert(ghost.woken=="corpse_gestalt" and pig.woken==nil)
-- Same camera and physics rules for hostile creatures on outlying plots.
do
    local world=TheWorld
    TheWorld={components={wicker_hearth={origin={x=0,z=0},areas={{x=38,z=0,r=4}}}}}
    local function intruder(x)
        local mob=entity("hound")
        mob.tag="hostile"
        mob.Transform.GetWorldPosition=function() return x,0,0 end
        mob.Physics={GetMass=function() return 50 end,
            SetActive=function(_,active) mob.active=active end,
            Teleport=function(_,px,_,pz) assert(mob.active and px==x and pz==0);mob.restored=true end}
        return mob
    end
    local yard,road,plot=intruder(28),intruder(31),intruder(35)
    around={yard,road,plot,pig}
    now=now+1;Presence.Update(actor)
    assert(yard.restored and plot.restored and not road.woken and not pig.woken)
    plot.asleep,plot.restored=false,false
    now=now+1;Presence.Update(actor)
    assert(not plot.restored,"do not disturb an already active intruder")
    around={}
    now=now+1;Presence.Update(actor)
    assert(plot.canSleep,"leaving camera range releases the plot")
    TheWorld=world
end
-- Left behind beyond a client's radius, a giant sleeps like the ground it
-- stands on, and in spring its own rule then takes it away (E05).
steps={}
giant.entity.SetParent=function(_,p)
    if p then giant.asleep=p==den.entity and den.asleep;steps[#steps+1]="attach" else steps[#steps+1]="detach" end
end
den.entity.WorldToLocalSpace=function(_,x,y,z) return x,y,z end
around={giant}
now=now+1;Presence.Update(actor)
around={den}
now=now+1;Presence.Update(actor)
assert(#steps==0,"within the radius it stays awake")
far,den.asleep=true,true
now=now+1;Presence.Update(actor)
assert(giant.asleep and giant.canSleep==true and #steps>0,"asleep beyond it")
giant.asleep,far=false,false
around={giant}
now=now+1;Presence.Update(actor)
far,around=true,{}
local event
giant.WantsToLeave=function() return true end
giant.PushEvent=function(_,name) event=name end
now=now+1;Presence.Update(actor)
assert(event=="entitysleep","with nothing asleep around it, its rule for leaving still runs")
print("PASS entities within camera reach of her stay awake like a player's")
