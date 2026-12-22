-- Real order planner, Kitchen callbacks and Storage.Put against the meal fixtures.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
STRINGS={NAMES={C="Dish C"}}
local Cook=require("wicker_command_cook")
local Kitchen=require("wicker_kitchen")
local registry=require("cooking").recipes.cookpot
local function register(name,test,servings)
    f.recipe(name,test,25);registry[name].stacksize=servings or 1
end
register("a",function(_,n) return n.apple==1 and (n.egg==1 or n.veg==1) and n.filler==2 end)
register("b",function(_,n) return n.egg==1 and n.pepper==1 and n.filler==2 end,2)
register("c",function(_,n) return n.egg==1 and n.tomato==1 and n.filler==2 end)
register("ambiguous",function(_,n) return n.egg==1 and n.apple==1 and n.filler==2 end)
register("hers",function(_,n) return n.mushroom==4 end)
local cookingLog={}
function BufferedAction(_,pot,act)
    assert(act==ACTIONS.COOK)
    return {Do=function()
        local batch={}
        for k=1,4 do batch[k]=pot.components.container.slots[k].prefab end
        local outcomes=Kitchen.outcomes("cookpot",batch)
        assert(#outcomes==1,"order accepted unselected tied product")
        local st=pot.components.stewer
        st.product,st.phase=outcomes[1].name,"cooking"
        pot.components.container.slots={}
        cookingLog[#cookingLog+1]=st.product
        return true
    end}
end
-- Her own menu dish cannot be made from this stock, so nothing is held back
-- for her until the last section.
local owner={preferredDishes={"hers"}}
TheWorld={components={wicker_survivor=owner},state={cycles=1,time=.1}}
TUNING.TOTAL_DAY_TIME=480
Ents={}
local h=f.setup(100)
local o={id=1,dishes={"a","b","c"},kind="cook"}
owner.playerOrder,h.playerOrder=o,o
h.mealBase="kitchen/test"
h.stores={h.chest}
local function point() return {x=0,z=0,DistSq=function()return 0 end} end
h.materialHome=point()
h.chest.GetPosition=point
h.chest.components.container.CanTakeItemInSlot=function()return true end
local pantry,chill,firstHarvest=0,0,nil
local open=h.atContainer
function h:atContainer(target,operate,valid,label)
    if label=="CHILL_ORDERED_DISH" then chill=chill+1 end
    if label and label:match("^WITHDRAW_") then pantry=pantry+1 end
    return open(self,target,operate,valid,label)
end
function h:action(pot,act,_,allowed,settled)
    assert(act==ACTIONS.HARVEST)
    firstHarvest=firstHarvest or #cookingLog
    return allowed() and pot.components.stewer:Harvest(self.actor) and settled()
end
for _,pot in ipairs(h.nearby) do
    Ents[pot.GUID]=pot
    function pot.components.stewer:Harvest(doer)
        if not self:IsDone() then return false end
        local r=registry[self.product]
        doer.components.inventory:put(f.ingredient(self.product,r.stacksize,.95))
        self.product,self.phase=nil,nil
        return true
    end
end
local stock=h.chest.components.container
for id,n in pairs({egg=1,apple=1,veg=1,pepper=1,tomato=1,filler=5}) do stock:put(f.ingredient(id,n,.5)) end
h.reserves.filler=1
local function run()
    local result,msg
    for i=1,200 do
        f.nextFrame()
        result,msg=Cook.Work(h,{home=h.materialHome},o)
        for _,pot in ipairs(h.nearby) do
            if pot.components.stewer:IsCooking() then pot.components.stewer.phase="done" end
        end
        if result=="failed" or result=="done" then return result,msg end
    end
    error("order failed to settle")
end
-- One round plans every free pot against one shared stock. B and C both
-- need the only egg, and A would tie with an unlisted dish if it used the
-- egg, so A takes the vegetable and B the egg. The spare filler is a team
-- reserve and is never used. Dishes go to the fridge; then the order ends.
assert(#h.nearby>=2)
local first,_=Cook.Work(h,{home=h.materialHome},o)
assert(first==true and h.cookJob and #h.cookJob.pots==2,"both free pots are planned in one round")
assert(h.cookJob.total.filler==4 and h.cookJob.total.egg==1 and h.cookJob.total.veg==1)
local planned=h.cookJob
for i=1,40 do
    if #cookingLog>0 then break end
    f.nextFrame()
    Cook.Work(h,{home=h.materialHome},o)
end
assert(#cookingLog==1 and h.cookJob==planned and planned.total.filler==2,"a filled pot keeps the rest of the round")
-- The first dish is already done before the second pot can be started.
for _,pot in ipairs(h.nearby) do
    if pot.components.stewer:IsCooking() then pot.components.stewer.phase="done" end
end
local result,msg=run()
assert(firstHarvest==2 and pantry==1 and chill==1,"load both first, one pantry visit and one delivery")
assert(result=="done" and msg:find("2 pots made",1,true),msg)
assert(cookingLog[1]=="a" and cookingLog[2]=="b" and #cookingLog==2,"highest priority first")
assert(stock:Has("a",1) and stock:Has("b",2) and not stock:Has("c",1))
assert(stock:Has("filler",1) and not stock:Has("filler",2))
assert(o.made==2)
-- More stock: the order keeps cooking A until the apples run out.
cookingLog={}
o={id=2,dishes={"a","b"},kind="cook"}
owner.playerOrder,h.playerOrder=o,o
local inv=h.actor.components.inventory
inv:put(f.ingredient("a",1,.9))
chill=0
for id,n in pairs({apple=3,veg=3,filler=6}) do stock:put(f.ingredient(id,n,.5)) end
result,msg=run()
assert(result=="done" and #cookingLog==3 and cookingLog[3]=="a" and o.made==3,msg)
assert(chill==2 and select(2,inv:Has("a",1))==1 and select(2,stock:Has("a",1))==4,
    "same-dish receipts protect the original serving across two rounds")
-- A teammate collecting the pot takes that batch; the order still finishes.
cookingLog={}
o={id=3,dishes={"a"},kind="cook"}
owner.playerOrder,h.playerOrder=o,o
for id,n in pairs({apple=1,veg=1,filler=2}) do stock:put(f.ingredient(id,n,.5)) end
assert(Cook.Work(h,{home=h.materialHome},o))
for i=1,40 do
    if #cookingLog>0 then break end
    f.nextFrame()
    Cook.Work(h,{home=h.materialHome},o)
end
assert(#cookingLog==1)
local teammate={components={inventory=h.actor.components.inventory}}
for _,pot in ipairs(h.nearby) do
    if pot.components.stewer:IsCooking() then
        pot.components.stewer.phase="done"
        local r=require("cooking").recipes.cookpot[pot.components.stewer.product]
        require("wicker_cook_job").Harvested(owner.playerOrder,owner.meals.pending[tostring(pot.GUID)],false,0,1)
        pot.components.stewer.product,pot.components.stewer.phase=nil,nil
        owner.meals.pending[tostring(pot.GUID)]=nil
    end
end
assert(o.cook["1"].phase=="taken")
result=run()
assert(result=="done" and o.made==1)
-- Nothing on the list can be made: the order reports it and ends.
o={id=4,dishes={"c"},kind="cook"}
owner.playerOrder,h.playerOrder=o,o
result,msg=run()
assert(result=="failed" and not o.made and msg:find("Dish C",1,true),msg)
-- Two of her own meals are set aside before the player's order.
owner.preferredDishes={"a"}
for id,n in pairs({apple=2,veg=2,filler=4}) do stock:put(f.ingredient(id,n,.5)) end
o={id=5,dishes={"a"},kind="cook"}
owner.playerOrder,h.playerOrder=o,o
result,msg=run()
assert(result=="failed" and not o.made and msg:find("two of her meals",1,true),msg)
stock:put(f.ingredient("apple",1,.5));stock:put(f.ingredient("veg",1,.5));stock:put(f.ingredient("filler",2,.5))
cookingLog={}
o={id=6,dishes={"a"},kind="cook"}
owner.playerOrder,h.playerOrder=o,o
result,msg=run()
assert(result=="done" and o.made==1 and #cookingLog==1,msg)
assert(stock:Has("apple",2) and stock:Has("veg",2),"her two meals are still in the ice box")
print("PASS cook order: all pots per round, shared stock, priority until ingredients run out, source order, teammate pickup, her two meals kept")
