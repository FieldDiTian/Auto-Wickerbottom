-- Exercise the same self_meal entry point used by the autonomous scheduler.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Meals=require("wicker_meals")
local Kitchen=require("wicker_kitchen")
-- The scheduler observes the kitchen (and its cooking receipts) before each
-- meal decision.
local function work(h)
    Meals.Observe(h,{x=1,z=1})
    return Meals.Work(h)
end
local recipes=package.loaded.cooking
local owner={preferredDishes={"dragonpie"}}
TheWorld={components={wicker_survivor=owner},state={cycles=0,time=0}}
TUNING.TOTAL_DAY_TIME=480
Ents={}
f.recipe("dragonpie",function(_,names) return names.dragonfruit==1 and names.twigs==3 end,35,20)
f.recipe("meatballs",function(_,names) return names.meat==4 end,60)

local function serving(name,hunger)
    local item=f.ingredient(name,1,1)
    recipes.ingredients[name]=nil
    item.preparedfood=true
    item.components.edible={GetHealth=function()return 5 end,GetHunger=function()return hunger end,GetSanity=function()return 0 end}
    return item
end
local function home(food)
    local h=f.setup(food)
    for _,pot in ipairs(h.nearby) do Ents[pot.GUID]=pot end
    local actor=h.actor
    actor.components.playeractionpicker={GetInventoryActions=function(_,v)
        return {{action=ACTIONS.EAT,invobject=v,AddFailAction=function()end}}
    end}
    h.findAction=function(actions,act) return actions[1].action==act and actions[1] end
    h.submit=function(action)
        assert(action.action==ACTIONS.EAT and action.validfn(action))
        local item=action.invobject
        h.ate=item.prefab
        local inv=actor.components.inventory
        inv.slots[inv:GetItemSlot(item)]=nil
        actor.components.hunger.current=actor.components.hunger.current+item.components.edible:GetHunger(actor)
    end
    function h:action(pot,act,_,valid,settled)
        assert(act==ACTIONS.HARVEST and valid())
        local st=pot.components.stewer
        actor.components.inventory:put(serving(st.product,35))
        st.phase,st.product=nil,nil
        assert(settled())
        return true
    end
    return h,actor.components.inventory
end
function BufferedAction(_,pot,act)
    assert(act==ACTIONS.COOK)
    return {Do=function()
        local c,st=pot.components.container,pot.components.stewer
        local batch={}
        for _,i in pairs(c.slots) do batch[#batch+1]=i.prefab end
        local candidates=Kitchen.outcomes(pot.prefab,batch)
        assert(#candidates==1)
        st.phase,st.product="cooking",candidates[1].name
        c.slots={}
        return true
    end}
end
local h,inv=home(50)
inv:put(serving("meatballs",60))
inv:put(f.ingredient("dragonfruit",1,.8))
inv:put(f.ingredient("twigs",3,1))
assert(work(h) and not h.ate)
local pot=h.lastTarget
assert(pot.components.stewer.product=="dragonpie" and inv:Has("meatballs",1))
assert(not work(h) and not h.ate,"wait for a safe personal meal already cooking")
pot.components.stewer.phase="done"
assert(work(h) and inv:Has("dragonpie",1))
assert(work(h) and h.ate=="dragonpie" and inv:Has("meatballs",1))

h,inv=home(50)
inv:put(serving("meatballs",60))
h.chest.components.container:put(serving("dragonpie",10))
assert(work(h) and inv:Has("dragonpie",1) and not h.ate)
assert(work(h) and h.ate=="dragonpie","prefer an already cooked and safely accessible dish")
h,inv=home(50)
inv:put(serving("meatballs",60))
inv:put(f.ingredient("dragonfruit",1,.8)); inv:put(f.ingredient("twigs",3,.8))
h.reserves.dragonfruit=1
assert(work(h) and h.ate=="meatballs" and inv:Has("dragonfruit",1),"respect reserved ingredient and take feasible fallback")
h,inv=home(10)
inv:put(serving("meatballs",60))
inv:put(f.ingredient("dragonfruit",1,.8)); inv:put(f.ingredient("twigs",3,.8))
assert(work(h) and h.ate=="meatballs","hunger emergency cannot be postponed to cook a preferred dish")
h,inv=home(50)
inv:put(serving("meatballs",60));inv:put(serving("dragonpie",35))
owner.playerOrder={id=9,kind="cook",cook={dragonpie={phase="carried",due=1}}}
assert(work(h) and h.ate=="meatballs" and inv:Has("dragonpie",1),"a fridge delivery is not a free serving")
h,inv=home(50)
inv:put(serving("meatballs",60))
pot=h.nearby[1]
pot.components.stewer.phase,pot.components.stewer.product="done","dragonpie"
owner.playerOrder.cook.dragonpie={phase="cooking"}
owner.meals={pending={[tostring(pot.GUID)]={orderId=9,intent="order",guid=pot.GUID,product="dragonpie"}},journal={}}
assert(work(h) and h.ate=="meatballs" and pot.components.stewer:IsDone(),"respect the team's paid pot")
owner.playerOrder,owner.meals=nil,nil
h,inv=home(50)
inv:put(f.ingredient("dragonfruit",1,.8)); inv:put(f.ingredient("twigs",3,.8))
h.delay=true
assert(work(h) and h.later)
owner.preferredDishes={}
assert(not h.later() and inv:Has("dragonfruit",1),"cleared preference invalidates an uncommitted trip to the pot")
function Class(init)
    local class={}
    class.__index=class
    return setmetatable(class,{__call=function(_,inst)
        local object=setmetatable({},class)
        init(object,inst)
        return object
    end})
end
local Survivor=require("components/wicker_survivor")
local original=Survivor(TheWorld)
original.preferredDishes={"dragonpie","meatballs"}
local nextSession=Survivor(TheWorld)
nextSession:OnLoad(original:OnSave())
assert(table.concat(nextSession.preferredDishes,",")=="dragonpie,meatballs")
nextSession:OnLoad({})
assert(#nextSession.preferredDishes==0,"old saves start without a prescribed diet")
print("PASS personal menu: four-slot cook/harvest/eat, reservations, default and emergency feeding, mid-action edits, save/load")
