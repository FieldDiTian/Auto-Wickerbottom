-- Run from the repository root with Lua 5.1. Shared hunger and health bands.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
local Homeostasis = require("robot/homeostasis")
local Arbitration = require("robot/arbitration")
local H, P = Homeostasis.Hunger, Homeostasis.Health
-- Bands only ever tighten from top-up to empty.
assert(H.EMPTY<H.REMEDY and H.REMEDY<H.CRISIS and H.CRISIS<H.CRITICAL and H.CRITICAL<H.LOW
    and H.LOW<H.NEED and H.NEED<H.URGENT and H.URGENT<H.TOPUP)
assert(P.INJURED<P.NEED)
-- The set points start the hunger drive where these bands say she is hungry.
assert(Homeostasis.SetPoints.hunger.start>H.URGENT)

local function vitals(hunger,health)
    return {hunger={pct=hunger},health={pct=health},temperature={value=30,freeze=0,overheat=70}}
end
local drives={drives={hunger={remedies={"eat"}},health={remedies={"heal"}}},commandSurvival=false}
local ctx={alive=true,order=true}
-- Arbitration admits a remedy just under each band and not at it.
assert(Arbitration.Resolve(vitals(H.REMEDY-.001,1),drives,ctx).remedies)
-- A hunt order leaves a pursuit to the danger task's fight directors; any
-- other order keeps command of her through it.
do
    local fight={}
    for k,v in pairs(ctx) do fight[k]=v end
    fight.danger="pursuit"
    fight.order={kind="hunt"}
    assert(Arbitration.Resolve(vitals(1,1),drives,fight).directed==false)
    fight.order={kind="sow"}
    assert(Arbitration.Resolve(vitals(1,1),drives,fight).directed==true)
    fight.order={kind="hunt",cancel=true}
    assert(Arbitration.Resolve(vitals(1,1),drives,fight).directed==true)
end
assert(not Arbitration.Resolve(vitals(H.REMEDY,1),drives,ctx).remedies)
assert(Arbitration.Resolve(vitals(1,P.INJURED-.001),drives,ctx).remedies)
assert(not Arbitration.Resolve(vitals(1,P.INJURED),drives,ctx).remedies)
print("hunger bands ok")
