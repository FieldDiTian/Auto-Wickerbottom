-- A suit about to break does not count as a suit (E05, winter day 256).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local f=assert(io.open("autonomous_wickerbottom/scripts/wicker_village_gear.lua"))
local src=f:read("*a");f:close()
local body=assert(src:match("(Gear%.COAT_LEFT=.-\nend)\n"))
TUNING={HOUND_DAMAGE=20}
local Gear=assert(loadstring("local Kit={PreparationArmor=function(_,i) return i.components.armor and 16 end} local Gear={} "..body.." return Gear"))()
local function suit(left) return {components={armor={condition=left}}} end
assert(not Gear.Coat({},suit(59)),"make the next one before this one breaks")
assert(Gear.Coat({},suit(158))==16,"a fresh grass suit is enough")
assert(not Gear.Coat({},{components={}}))
print("coat wear ok")
