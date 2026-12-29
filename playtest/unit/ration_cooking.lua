-- One continuous household, full character, and an already stocked team pantry.
local fixture=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Meals=require("wicker_meals")
local h=fixture.setup(100)
local inv=h.actor.components.inventory
local current=true
local function needed() return current end
TheWorld={state={cycles=0,time=0},components={wicker_survivor={}}}
TUNING.TOTAL_DAY_TIME=480
Ents={}
for _,pot in ipairs(h.nearby) do Ents[pot.GUID]=pot end
-- The scheduler observes the kitchen (and its cooking receipts) first.
local function cookRation(...)
    Meals.Observe(h,{x=1,z=1})
    return Meals.CookRation(...)
end
TUNING.PERISH_GLOBAL_MULT=1
function h.actor:GetPosition() return {x=0,z=0} end
function h.actor.components.eater:CanProcessSpoiledItem() return false end
h.actor.components.eater.hungerabsorption=1
local function item(id,n,hunger,life)
    local v=fixture.ingredient(id,n,.8)
    function v:GetIsWet() return false end
    local p=v.components.perishable
    p.perishtime,p.perishremainingtime=life,.8*life
    function p:GetLocalMultiplier() return 1 end
    if hunger then
        v.preparedfood=true
        v.components.edible={GetHunger=function()return hunger end,GetHealth=function()return 0 end,GetSanity=function()return 0 end}
    end
    return v
end
local recipes=package.loaded.cooking.recipes.cookpot
fixture.recipe("ordinary",function(_,v) return v.fruit==4 end,25)
recipes.ordinary.perishtime=100
inv:put(item("fruit",12,nil,300))
h.chest.components.container:put(item("old_team_meal",2,30,10)) -- enough servings on hand, too short-lived for this trip
assert(Meals.SafeFood(h.actor,h.chest.components.container.slots[1]))
assert(not cookRation(h,20,110,needed) and inv:Has("fruit",12),"batches that spoil on the road cannot start")
-- A second possible product can invalidate even an otherwise suitable recipe.
fixture.recipe("beefalofeed",function(_,v)return v.fruit==4 end,90)
assert(not cookRation(h,20,12,needed) and inv:Has("fruit",12),"cattle feed cannot enter the ration plan")
recipes.beefalofeed=nil;require("wicker_recipe_oracle").Reset()
assert(not cookRation(h,20,12,needed,{prefab="fruit",keep=10}) and inv:Has("fruit",12),"preserve exchange cargo")
h.delay=true
local preview=require("wicker_cooking").Ration(h,{preview=true,missing=20,seconds=12})
assert(preview and not preview.start(function() return false end) and not h.cookJob)
local solver=require("wicker_cook_solver")
local original=solver.Round
solver.Round=function() error("the winning ration was already planned this frame") end
assert(preview.start(needed) and h.lastTarget==preview.pot)
solver.Round=original
current=false
assert(not h.later() and inv:Has("fruit",12),"another serving met the need on the way to the pot")
current=true
assert(cookRation(h,20,12,needed))
local chosen=h.lastTarget
local other=h.nearby[1]==chosen and h.nearby[2] or h.nearby[1]
-- A teammate's dish in another pot is theirs; she still fills her own.
other.components.stewer.phase,other.components.stewer.product="cooking","ordinary"
assert(h.later() and not inv:Has("fruit",9),"another player's pot is not her ration")
other.components.stewer.phase,other.components.stewer.product=nil,nil
h.delay=false
local ok,why,_,signal=cookRation(h,20,12,needed)
assert(not ok and signal=="meal_pot" and why:find("ration") and inv:Has("fruit",8),"wait for the actual pot")
local pot=h.lastTarget
pot.components.stewer.phase="done"
function inv:FindItem(fn) for _,v in pairs(self.slots) do if fn(v) then return v end end end
function h:action(target,action,_,valid,settled)
    assert(action==ACTIONS.HARVEST and target==pot and valid())
    inv:put(item("ordinary",1,25,100))
    target.components.stewer.phase,target.components.stewer.product=nil,nil
    assert(settled()); return true
end
assert(cookRation(h,20,12,needed) and inv:Has("ordinary",1))
current=false
assert(not cookRation(h,0,12,needed) and inv:Has("ordinary",1),"keep the collected ration in the pack")
current=true
-- Four safe 20-hunger raw ingredients must not become only 25 hunger for the trip.
inv.slots={}
inv:put(item("fruit",4,20,400))
assert(not cookRation(h,30,12,needed) and inv:Has("fruit",4),"require positive net portable hunger")
inv.slots={}
local payment=item("fruit",1,nil,300)
inv:put(payment); inv:put(item("fruit",4,nil,300))
assert(cookRation(h,20,12,needed,{prefab="fruit",keep=1,item=payment}))
assert(inv:GetItemSlot(payment) and select(2,inv:Has("fruit",1))==1,"preserve the promised item and cook with its alternatives")
print("PASS packed-ration cooking: full actor, safe yield, ties, expiry, reserved cargo, ingredient custody, her own pot only, single harvest")
