-- Spots the Guide holder marked as home survive her logging out, being
-- dismissed and summoned again nearby; automatic destinations do not.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
dofile(os.getenv("DST_SCRIPTS").."/class.lua")
Vector3=function(x,y,z) return {x=x,y=y,z=z} end
package.loaded.wicker_giant_harvest={Save=function() return nil end,Restore=function() end}
local Hearth=require("components/wicker_hearth")
local h=Hearth()
h:SetHome({x=0,z=0})
assert(h:ToggleArea({x=20,z=0},4)==true)
h:IncludeDestination({x=-30,z=0})
assert(#h.areas==2)
-- Dismissed or logged out: the home point is cleared.
h:SetHome(nil)
assert(#h.areas==0 and #h.parkedAreas==1,"the marked spot is put aside, the destination dropped")
-- Saved and loaded while away.
local data=h:OnSave()
local h2=Hearth() h2:OnLoad(data)
assert(#h2.parkedAreas==1)
-- Summoned again at a nearby point: the mark is back.
h2:SetHome({x=5,z=5})
assert(#h2.areas==1 and h2.areas[1].marked and h2.areas[1].x==20,"the mark returns with a nearby home")
-- A home far away keeps it aside instead.
h2:SetHome({x=1000,z=0})
assert(#h2.areas==0 and #h2.parkedAreas==1)
h2:SetHome({x=0,z=0})
assert(#h2.areas==1,"and it returns when she is back home")
-- Marking it again clears it for good.
assert(h2:ToggleArea({x=21,z=1},4)==false and #h2.areas==0)
print("PASS marked home spots survive logout, reload and a nearby new home")
