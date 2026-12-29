-- SV1 spring days 266 and 276: what a low mind cooks, and a pot of rot.
local fixture=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Cooking=require("wicker_cooking")
local Recipes=require("cooking")
local Price=require("wicker_ingredient_price")
TheWorld={state={cycles=0,time=0,isday=true},components={wicker_survivor={}}}
local h=fixture.setup(40)
local actor=h.actor
actor.components.eater.hungerabsorption=1
function actor.components.eater:CanProcessSpoiledItem() return false end
local mind=1
actor.components.sanity={GetPercentWithPenalty=function() return mind end,GetMaxWithPenalty=function() return 100 end,current=40}
fixture.recipe("tornado",function() return true end,37)
fixture.recipe("stew",function() return true end,25)
fixture.recipe("stinger",function() return true end,25)
local R=Recipes.recipes.cookpot
R.tornado.sanity,R.stew.sanity,R.stinger.sanity=15,5,33
local function first(stat,deficit,dish)
    for i,r in ipairs(Cooking.SelfRequests(actor,stat,deficit)) do if r.accept({R[dish]},{},0,1) then return i end end
end
assert(first("sanity",150,"stinger")==1,"the best dish is tried first")
assert(first("sanity",150,"tornado")==2,"fifteen is taken when nothing better can be made")
assert(not first("sanity",150,"stew"),"five is not worth a pot")
assert(first("hunger",60,"stew")==1,"a calm mind eats what is cheapest")
mind=.4
assert(first("hunger",60,"tornado")==1 and first("hunger",60,"stew")==2,"a troubled mind eats the dish that calms, else any")
do
    local belly=actor.components.hunger
    local before=belly.current
    belly.current=belly.max
    local function accepts()
        return Cooking.SelfRequests(actor,"sanity",4,h)[1].accept({R.stew},{},0,1)
    end
    assert(not accepts(),"do not spend a pot for a small gain at full hunger")
    h.bookSanityTarget=45
    assert(accepts())
    h.bookSanityTarget=nil
    belly.current=before
end
local twigs={prefab="twigs",components={}}
assert(Price.Unit(twigs,1,3)>10 and Price.Unit(twigs,1,40)<6,"plentiful twigs are cheap filler, the last few are not")

local pot,other=h.nearby[1],h.nearby[2]
local function rot(p) p.components.stewer={product="spoiled_food",IsDone=function() return true end,IsCooking=function() return false end} end
rot(pot)
assert(Cooking.Leftover(h,nil)==pot and Cooking.Leftover(h,"sanity")==pot,"rot has no owner and waits for nobody's hunger")
TheWorld.state.isday=false;assert(not Cooking.Leftover(h,nil),"not in the dark");TheWorld.state.isday=true
rot(other)
local harvested
h.action=function(_,p,action,_,valid) assert(valid());harvested={p,action};return true end
assert(#Cooking.FreePots(h)==0 and Cooking.SelfMeal(h,"hunger",50)==true)
assert(harvested[1]==pot and harvested[2]==ACTIONS.HARVEST,"empty the pot the meal is waiting for")
print("PASS a low mind cooks what calms her and a rotten pot is emptied")
