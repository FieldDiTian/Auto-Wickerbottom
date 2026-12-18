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
print("PASS combat speed, swaps, slowing and released wakeups")
