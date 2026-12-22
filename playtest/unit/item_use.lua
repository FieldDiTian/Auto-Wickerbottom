-- Her item ledger: the tool or gear a finished step used is "in use"; one
-- used across several chores is a regular; others go home. Sewable clothing
-- below 3% durability is worn out and never put on.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local clock=0
GetTime=function() return clock end
TUNING={TOTAL_DAY_TIME=480}
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
FUELTYPE={USAGE="USAGE"}
local Use=require("wicker_item_use")
local WornOut=require("wicker_worn_out")
local actor={components={}}
local hand
actor.components.inventory={GetEquippedItem=function(_,slot) return slot=="hands" and hand or nil end}
local function item(prefab,c)
    local v={prefab=prefab,components=c or {},tags={}}
    v.components.inventoryitem=v.components.inventoryitem or {GetGrandOwner=function() return actor end}
    function v:HasTag(t) return self.tags[t]==true end
    return v
end
local h={actor=actor,materialHome={x=0,z=0},stores={{}},reserved=function() return 0 end}
local axe=item("axe",{tool={}})
local seeds=item("carrot_seeds")
hand=axe
local chop={action={id="CHOP"}}
local runA,runB,runC={}, {}, {}
Use.Note(h,chop,runA); Use.Note(h,chop,runA)
assert(Use.InUse(h,"axe") and not Use.Regular(h,"axe"),"the hand tool doing the work is in use")
Use.Note(h,{action={id="PLANT"},invobject=seeds},runA)
assert(Use.InUse(h,"carrot_seeds"),"the item in the action is in use")
assert(Use.Keep(h,axe),"the tool of the job at hand stays with her")
clock=200
assert(not Use.InUse(h,"axe") and not Use.Keep(h,axe),"a tool she is done with goes home")
h.stores={}
assert(Use.Keep(h,axe),"a new home without a chest has nowhere to keep the axe")
h.stores={{}}
Use.Note(h,chop,runB); clock=300; Use.Note(h,chop,runC)
assert(Use.Regular(h,"axe"),"a tool used across three chores is a regular")
clock=300+480*3
assert(not Use.Regular(h,"axe"),"regular use fades over days")
assert(Use.Keep(h,item("spear",{weapon={}})),"a weapon stays")
assert(not Use.Keep(h,item("beehat",{equippable={},armor={tags={"bee"}}})),"a bee veil goes home")
h.materialHome=nil
assert(Use.Keep(h,item("beehat",{equippable={}})),"away from home she keeps what she has")
print("PASS item ledger: in use, regulars, fading, weapons, away from home")

local function fueled(p,extra)
    local f={maxfuel=100,fueltype="USAGE",GetPercent=function() return p end}
    for k,v in pairs(extra or {}) do f[k]=v end
    return f
end
local hat=item("winterhat",{fueled=fueled(.02),equippable={equipslot="head"},insulator={}})
assert(WornOut.Is(hat),"a sewable hat at 2% is worn out")
hat.components.fueled=fueled(.5)
assert(not WornOut.Is(hat))
local umbrella=item("umbrella",{fueled=fueled(.01),equippable={equipslot="hands"},waterproofer={}})
assert(WornOut.Is(umbrella),"an umbrella counts")
local stone=item("heatrock",{fueled=fueled(.01)})
assert(WornOut.Is(stone),"a thermal stone counts")
local unsewable=item("beehat",{fueled=fueled(.01,{no_sewing=true}),equippable={equipslot="head"}})
assert(not WornOut.Is(unsewable),"no_sewing items are not mended, so the rule skips them")
assert(not WornOut.Is(item("axe",{tool={},finiteuses={}})),"tools are used up as usual")
print("PASS worn-out sewables below 3%")
