package.path="./autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
function GetTime() return now end
local function item(wet,awake)
    local m={moisture=wet,moistureupdatetask=awake and {} or nil,_entitysleeptime=0}
    function m:UpdateMoisture(dt) self.moisture=math.max(0,self.moisture-dt) end
    return {components={inventoryitemmoisture=m},IsValid=function() return true end},m
end
local hat,h=item(68)
local axe,a=item(68,true)
local bag,b=item(20)
local actor={components={inventory={equipslots={head=hat},itemslots={axe},GetOverflowContainer=function() return {slots={bag}} end}}}
local C=require("wicker_carried")
C.Update(actor)
assert(h.moisture==68,"nothing passes on the first look")
for _=1,20 do now=now+5 C.Update(actor) end
assert(h.moisture==0 and b.moisture==0,"a sleeping carried thing dries by the time that passed")
assert(a.moisture==68,"an awake one is left to the game")
assert(h._entitysleeptime==now,"waking does not count the time twice")
local late,l=item(50)
actor.components.inventory.itemslots[2]=late
now=now+5 C.Update(actor)
assert(l.moisture==50,"time before she had it is not hers to count")
print("carried ok")
