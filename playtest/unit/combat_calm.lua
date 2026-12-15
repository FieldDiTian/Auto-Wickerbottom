-- Calming an enraged dragonfly: which cure she reaches for and how long the
-- dragonfly leaves her before its first damage (measured timings).
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
FRAMES=1/30
TUNING={PANFLUTE_SLEEPRANGE=15,SANITY_LARGE=33}
ACTIONS={PLAY={id="PLAY"},READ={id="READ"}}
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
local Gear=require("wicker_combat_gear")
local Profiles=require("wicker_combat_profiles")
local function item(prefab,uses,instrument)
    return {prefab=prefab,components={finiteuses={GetUses=function() return uses end},instrument=instrument and {} or nil,
        inventoryitem={}}}
end
local bag={}
local sanity={current=250,max=250}
local h={actor={components={sanity=sanity,inventory={equipslots={},
    FindItems=function(_,fn) local r={} for _,i in ipairs(bag) do if fn(i) then r[#r+1]=i end end return r end}}},
    reserved=function() return 0 end,eachStock=function() end}
local flute,book=item("panflute",10,true),item("book_sleep",5)

bag={flute,book}
local cure,busy,verb=Gear.Calmer(h,3)
assert(cure==flute and math.abs(busy-1)<1e-6 and verb==ACTIONS.PLAY,"the flute first in its range: 30 frames, no sanity")
cure,busy,verb=Gear.Calmer(h,20)
assert(cure==book and math.abs(busy-58/30)<1e-6 and verb==ACTIONS.READ,"past the flute's 15 the book (range 30, 58 frames)")
assert(Gear.Calmer(h,31)==nil,"nothing reaches past 30")
bag={book}
sanity.current=75
assert(Gear.Calmer(h,3)==book and Gear.SleepBook(h)==nil,"an emergency read may take her sanity down to 15%; a group fight keeps 45%")
sanity.current=33+250*.15
assert(Gear.Calmer(h,3)==nil,"never below 15% sanity")
bag={item("panflute",0,true)}
sanity.current=250
assert(Gear.Calmer(h,3)==nil,"a spent flute is no cure")

local p=Profiles.Get({prefab="dragonfly"})
local df={enraged=true,can_ground_pound=true,sg={currentstate={name="transform_fire"},GetTimeInState=function() return .3 end}}
assert(p.calm(df) and not p.calm({enraged=false}),"only an enraged dragonfly needs calming")
local w=p.calmWindow(df,3)
assert(w>1+.15 and w<58/30+.15,"the enrage leaves time for the flute, not the book ("..w..")")
df.sg.currentstate.name="pound_pre"; df.sg.GetTimeInState=function() return .1 end
assert(p.calmWindow(df,8)>58/30+.15,"standing in its pound past the rings: time for the book")
assert(p.calmWindow(df,4)<1,"inside the rings the pound comes first")
df.sg.currentstate.name="attack"
assert(p.calmWindow(df,3)==nil,"other states go by its cooldown")
print("PASS calming cure choice, sanity floor, and the enrage and pound windows")
