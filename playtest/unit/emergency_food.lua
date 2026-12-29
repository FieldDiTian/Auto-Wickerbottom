-- Emergency food may cost sanity, but not at a ruinous rate unless she is
-- truly starving. Glommer's Goop: 9.4 hunger for -50 sanity.
-- Run with Lua 5.1 from the project root.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.cooking={}
package.loaded.wicker_kitchen={}
package.loaded.wicker_sanity_need={}
local Meals=require("wicker_meals")
local hunger=.2
local actor={components={
    eater={PrefersToEat=function() return true end},
    hunger={GetPercent=function() return hunger end,current=30,max=150,hungerrate=1,burnratemodifiers={Get=function() return 1 end}},
    health={currenthealth=125,GetMaxWithPenalty=function() return 125 end},
    sanity={current=240,max=250},
}}
local function food(h,s,hp)
    return {components={edible={GetHunger=function() return h end,GetSanity=function() return s end,GetHealth=function() return hp or 0 end}}}
end
local goop=food(9.375,-50,40)
assert(not Meals.EmergencyFood(actor,goop,false),"goop is a poor trade while she has 20% hunger")
assert(not Meals.EmergencyFood(actor,goop,true),"and is never packed as a ration")
hunger=.04
assert(Meals.EmergencyFood(actor,goop,false),"at real starvation any calories help")
hunger=.2
assert(Meals.EmergencyFood(actor,food(20,-10),false),"a fair trade stays allowed")
assert(Meals.EmergencyFood(actor,food(12.5,0),false),"safe food stays allowed")
print("PASS emergency food rejects ruinous sanity trades unless starving")

do
    local raw=food(18.75,-15,-20)
    local h,hp=actor.components.hunger,actor.components.health
    h.hungerrate=75/480
    for _,remaining in ipairs({16.375,13.56,7.5}) do
        h.current,hunger=remaining,remaining/h.max
        assert(not Meals.EmergencyFood(actor,raw),"leave time for the harvest before picking harmful food")
    end
    h.current,hunger=6,.04
    assert(Meals.EmergencyFood(actor,raw) and not Meals.EmergencyFood(actor,raw,true))
    assert(not Meals.EmergencyFood(actor,food(2,-15,-20)),"less benefit than the damage")
    hp.currenthealth=40
    assert(not Meals.EmergencyFood(actor,raw),"leave room for another hit")
    hp.currenthealth,h.current,hunger,h.hungerrate=125,30,.2,1
end

-- Crop seed is kept for replanting until she is truly starving.
do
    local seed=food(4.6875,0,0);seed.prefab="corn_seeds"
    local roasted=food(4.6875,1,1);roasted.prefab="seeds_cooked"
    hunger=.3
    assert(not Meals.SafeFood(actor,seed),"seed is not a snack")
    assert(Meals.SafeFood(actor,roasted),"roasted seed is ordinary food")
    hunger=.1
    assert(not Meals.EmergencyFood(actor,seed,false),"keep seed while hunger lasts")
    assert(not Meals.EmergencyFood(actor,seed,true),"never pack seed as a ration")
    hunger=.04
    assert(Meals.SafeFood(actor,seed) and Meals.EmergencyFood(actor,seed,false),"starving: any calories help")
    hunger=.3
    actor._wickerHasFarmland=false
    assert(Meals.SafeFood(actor,seed),"a home without farmland treats seed as food")
    local oldWorld=TheWorld
    TheWorld={components={wicker_survivor={fieldExpansion={have=0,want=2}}}}
    assert(not Meals.SafeFood(actor,seed),"a home about to open a field keeps its seed")
    TheWorld=oldWorld
    actor._wickerHasFarmland=nil
    print("PASS crop seed is kept for planting unless starving")
end
