package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Movement=require("wicker_combat_movement")
FRAMES=1/30
EQUIPSLOTS={HANDS="hands"}
ACTIONS={EQUIP={}}
local spear,cane={prefab="spear"},{prefab="cane"}
local hand,speed,allowed=spear,6,false
local actor={components={
    inventory={GetEquippedItem=function(_,slot) assert(slot=="hands") return hand end},
    locomotor={GetRunSpeed=function() return speed end},
    playeractionpicker={GetInventoryActions=function(_,item) return {{invobject=item}} end}
}}
local h={actor=actor,findAction=function(list) return list[1] end}
function actor:PushBufferedAction(a)
    assert(a.invobject==cane)
    if allowed then hand,speed=cane,7.5 end
end
local function delay()
    return Movement.Delay(actor,1.7,13*FRAMES)
end
assert(not Movement.Equip(h,cane) and not Movement.HoldingCane(actor))
assert(delay()==0,"a failed swap must not delay the dodge")
allowed=true
assert(Movement.Equip(h,cane) and Movement.HoldingCane(actor))
assert(delay()==2*FRAMES,"a confirmed swap buys two frames")
assert(not Movement.Equip(h,cane) and delay()==2*FRAMES,"no double speedup")
speed=4.5
assert(delay()==0,"groggy with the cane still needs an immediate exit")
hand,speed={prefab="orangestaff"},7.5
assert(Movement.HoldingCane(actor) and delay()==2*FRAMES)
hand,speed=spear,8
assert(not Movement.HoldingCane(actor) and delay()==2*FRAMES,"terrain also changes the budget")
local cancelled,woke,recheck=false,false,nil
function actor:DoTaskInTime(delay,fn)
    assert(delay==FRAMES)
    recheck=fn
end
h.duel={wake={Cancel=function() cancelled=true end}}
h.reflex=function() woke=true end
Movement.Wait(h,h.duel,"duel",delay(),true)
assert(cancelled)
h.duel=nil
recheck()
assert(not woke,"a released duel cannot wake the next task")
-- Same unlit approach, changing only whether the defender is in reach.
local enemy={components={}}
local attack={stage="attack",target=enemy}
local group={{v=enemy,d=3.51,R=3.5,cheap=true}}
local profile={}
TheWorld={state={isnight=true}}
package.loaded.wicker_dark={StrikeAccess=function() return false end,Dip=function() return false end}
package.loaded.wicker_combat_profiles={ThreatRadius=function(a,v,p)
    assert(a==actor and v==enemy and p==profile)
    return group[1].R
end}
function actor:GetDistanceSqToInst(v) assert(v==enemy) return group[1].d^2 end
assert(Movement.LitPlan(actor,attack,enemy,profile).stage=="wait")
assert(Movement.LitPlan(actor,attack,nil,nil,group).stage=="wait")
group[1].d=3.5
assert(not Movement.LitPlan(actor,attack,enemy,profile))
assert(not Movement.LitPlan(actor,attack,nil,nil,group),"a cheap hit can still steal equipment")
group[1].d=5
group[2]={d=2,R=3}
assert(not Movement.LitPlan(actor,attack,nil,nil,group),"check the other attacker too")
local dodge={stage="dodge",target=enemy}
assert(Movement.LitPlan(actor,dodge,nil,nil,group)==dodge)
package.loaded.wicker_dark.StrikeAccess=function() return true end
assert(Movement.LitPlan(actor,attack,nil,nil,group)==attack,"a lit attack remains available")
print("PASS combat speed, swaps, slowing and released wakeups")

TheWorld.state.cycles=12
local dark=package.loaded.wicker_dark
dark.StrikeAccess=function() return false end
dark.Dip=function() return true end
assert(Movement.LitApproach(actor,attack))
Movement.RefusedDip(actor,enemy)
assert(Movement.LitPlan(actor,attack,enemy,profile).stage=="wait","returning to the same lamp cannot restart the failed chase")
assert(Movement.LitApproach(actor,{stage="attack",target={components={}}}),"another target has its own approach")
assert(Movement.LitApproach(actor,dodge))
dark.StrikeAccess=function() return true end
assert(Movement.LitApproach(actor,attack),"covered approach or native range")
dark.StrikeAccess=function() return false end
TheWorld.state.cycles=13
assert(Movement.LitApproach(actor,attack),"last night's approach is stale")
