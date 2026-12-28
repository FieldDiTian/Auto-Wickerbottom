-- Surplus food becomes dishes for the ice box before she is hungry.
local fixture=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Cooking=require("wicker_cooking")
local h=fixture.setup(100)
local inv=h.actor.components.inventory
TheWorld={state={cycles=0,time=0,isday=true},components={wicker_survivor={}}}
TUNING.TOTAL_DAY_TIME,TUNING.PERISH_GLOBAL_MULT=480,1
Ents={}
for _,pot in ipairs(h.nearby) do Ents[pot.GUID]=pot end
function h.actor:GetPosition() return {x=0,z=0} end
function h.actor.components.eater:CanProcessSpoiledItem() return false end
h.actor.components.eater.hungerabsorption=1
function h.actor.components.hunger:GetPercent() return self.current/self.max end
h.actor.components.hunger.max=h.actor.components.hunger.max or 150
h.actor.components.hunger.current=20
local function berry(n)
    local v=fixture.ingredient("fruit",n,.8)
    function v:GetIsWet() return false end
    v.components.edible={GetHunger=function()return 9 end,GetHealth=function()return 0 end,GetSanity=function()return 0 end}
    return v
end
fixture.recipe("stew",function(_,v) return v.fruit==4 end,50)
local s={home={x=0,z=0}}
local dishes=0
function h:counts() return {preparedfood=dishes} end
inv:put(berry(8))
assert(Cooking.AheadDue(h,s))
local acted,why=Cooking.WorkAhead(h,s)
assert(not acted and why=="nothing worth cooking ahead","50 is not enough over four nines")
assert(not Cooking.AheadDue(h,s),"wait before planning again")
h.cookAheadAt=nil
fixture.recipe("stew",function(_,v) return v.fruit==4 end,90)
require("wicker_recipe_oracle").Reset()
for _,k in ipairs({"need","danger","hounds","raid","playerOrder","moveOrder","hearthDeadline"}) do
    assert(not Cooking.AheadDue(h,{home=s.home,[k]=true}),k.." comes first")
end
assert(Cooking.AheadDue(h,{home=s.home,need="hunger"}) and not Cooking.AheadDue(h,{home=s.home,need="hunger",foodUrgent=true}))
TheWorld.state.isday=false; assert(not Cooking.AheadDue(h,s)); TheWorld.state.isday=true
h.cookJob={intent="ration"}; assert(not Cooking.AheadDue(h,s),"leave another job alone"); h.cookJob=nil
dishes=Cooking.AHEAD; assert(not Cooking.AheadDue(h,s),"enough dishes put by"); dishes=0
assert(Cooking.WorkAhead(h,s) and inv:Has("fruit",4) and not inv:Has("fruit",5),"one pot started")
print("PASS cook ahead: worth over raw parts, other needs first, stock limit, one pot at a time")
