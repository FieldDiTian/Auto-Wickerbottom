-- She breaks off a fight that is freezing her, whatever the calendar says, and
-- the torch for the night comes before getting out of the furnaces' heat (E05).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
for _,m in ipairs({"wicker_combat","wicker_retreat","wicker_wetcold","wicker_summer","wicker_provisions"}) do
    package.preload[m]=function() return {Reason=function() end,Work=function() return false end} end
end
local torch,hot,left
package.preload.wicker_survival=function() return {FurnaceNear=function() end} end
package.preload.wicker_climate=function() return {FurnaceHeat=function() return hot end,LeaveExposure=function() left=true;return true end} end
GetTime=function() return 100 end
TheWorld={state={iswinter=false}}
local Response=require("wicker_combat_response")
local t={now=15,rate=-.2}
t.GetCurrent=function(s) return s.now end
local actor,deer={components={temperature=t,health={currenthealth=53}}},{prefab="deerclops",components={health={currenthealth=2000}}}
assert(Response.ColdBreak(actor,deer),"a wet spring day freezes her too")
t.now,t.rate=30,.5
assert(Response.ColdBreak(actor,deer),"not back to it before 36")
deer.components.combat={}
assert(not Response.ColdBreak(actor,deer),"not hunting her at 30 degrees, it is no reason to run")
deer.components.combat.target=actor;t.now,t.rate=15,-.2
assert(Response.ColdBreak(actor,deer));t.now,t.rate=30,.5
assert(Response.ColdBreak(actor,deer),"on her heels it is")
t.now=37
assert(not Response.ColdBreak(actor,deer))
t.now=15
assert(not Response.ColdBreak(actor,deer),"warming up is no reason to run")
TheWorld.state.iswinter=true
assert(Response.ColdBreak(actor,deer))
assert(not Response.ColdBreak(actor,{prefab="bearger"}))
deer.components.health.currenthealth=54
assert(not Response.ColdBreak(actor,deer) and actor._wickerColdBreak==nil,"two blows from dead, she finishes it")
actor.components.health.currenthealth=12
assert(Response.ColdBreak(actor,deer),"unless the cold would finish her first")
actor.components.health.currenthealth,deer.components.health.currenthealth=53,2000
local Policy=require("wicker_survival_policy")
local survival={TorchStock=function() return torch end}
hot=true
assert(Policy.Reason(survival,{},{})=="wait out of the furnaces' heat")
assert(Policy.Prepare(survival,{},{}) and left)
torch,left="cutgrass",nil
assert(Policy.Reason(survival,{},{})==nil,"the grass comes first")
Policy.Prepare(survival,{},{})
assert(not left)
torch,left=nil,nil
local lit
survival.LeaveGlow=function(_,inspect) if not inspect then lit=true end return true end
assert(Policy.Reason(survival,{},{})=="light a torch to leave the furnace")
assert(Policy.Prepare(survival,{},{}) and lit and not left,"light first, then out of the heat")
-- Below the line again but still cooling, no errand takes her back to it.
do
    local errand
    package.loaded.wicker_summer.Plan=function() errand=true;return nil end
    survival.BaseEmergency=function() errand=true;return true end
    local heat={now=69,rate=-.6,IsOverheating=function(s) return s.now>70 end,GetCurrent=function(s) return s.now end}
    local house={actor={_wickerCoolOff=130,components={temperature=heat}}}
    local acted,_,_,signal=Policy.Emergency(survival,house,"hot")
    assert(not acted and signal=="temperature" and not errand,"wait where it falls")
    heat.rate=.2
    assert(Policy.Emergency(survival,house,"hot") and errand,"warming again, she acts")
    errand,heat.now,heat.rate=nil,72,-.6
    assert(Policy.Emergency(survival,house,"hot") and errand,"over the line she acts")
end
print("PASS cold break by falling heat, torch material before the furnaces' heat")
