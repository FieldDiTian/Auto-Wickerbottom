-- In winter the torch material is due at dusk, ahead of the chores (E05).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.preload.wicker_climate=function() return {RememberSummerPit=function() end,SummerCover=function() end,WinterAxe=function() end,CampWood=function() end} end
package.preload.wicker_summer=function() return {Plan=function() end,Recipe=function() end,CoolingNow=function() end} end
package.preload.wicker_rations=function() return {HomePack=function() end} end
TheWorld={state={iswinter=true,isdusk=true}}
local Supplies=require("wicker_provisions")
local short="cutgrass"
local api=setmetatable({TorchStock=function() return short end,Scorching=function() return false end,BaseReason=function() return nil end},
    {__index=function() return function() end end})
local h={actor={components={}}}
local function due() return select(2,Supplies.Reason(api,h,nil)) end
assert(due()==true,"at winter dusk")
TheWorld.state.isdusk=false
assert(not due(),"by day it waits behind the chores")
TheWorld.state.isdusk,TheWorld.state.iswinter=true,false
assert(not due(),"not on a mild evening")
TheWorld.state.iswinter,short=true,nil
assert(not due(),"nothing to pack")
print("PASS winter dusk torch material")
