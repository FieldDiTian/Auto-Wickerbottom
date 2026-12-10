-- Real order planner, Kitchen callbacks and Storage.Put against the meal fixtures.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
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
local owner={}
TheWorld={components={wicker_survivor=owner},state={cycles=1,time=.1}}
TUNING.TOTAL_DAY_TIME=480
Ents={}
local h=f.setup(100)
local o={id=1,dishes={"a","b","c"},kind="cook"}
owner.playerOrder=o
h.mealBase="kitchen/test"
h.stores={h.chest}
local function point() return {x=0,z=0,DistSq=function()return 0 end} end
h.materialHome=point()
h.chest.GetPosition=point
h.chest.components.container.CanTakeItemInSlot=function()return true end
function h:action(pot,act,_,allowed,settled)
    assert(act==ACTIONS.HARVEST)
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
        result,msg=Cook.Work(h,{home=h.materialHome},o)
        for _,pot in ipairs(h.nearby) do
            if pot.components.stewer:IsCooking() then pot.components.stewer.phase="done" end
        end
        if result=="failed" or result=="done" or msg and msg:find("Waiting for ingredients",1,true) then return result,msg end
    end
    error("order failed to settle")
end
-- B and C both require the same single egg. The best feasible selection
-- uses it for two servings of B and makes A from vegetables. The spare
-- filler is a team reserve and must survive every native four-slot check.
local result,msg=run()
assert(result==false and msg:match("2/3"),msg)
assert(stock:Has("a",1) and stock:Has("b",2) and not stock:Has("c",1))
assert(stock:Has("filler",1) and not stock:Has("filler",2))
assert(#cookingLog==2 and o.cook.b.delivered==2 and o.cook.a.delivered==1)
stock:put(f.ingredient("egg",1,.4));stock:put(f.ingredient("filler",2,.4))
assert(run()=="done" and #cookingLog==3 and cookingLog[3]=="c")
assert(o.cook.a.delivered==1 and o.cook.b.delivered==2 and o.cook.c.delivered==1)
-- No unselected result may be cooked when native top-priority recipes tie.
o={id=2,dishes={"a"},kind="cook"};owner.playerOrder=o
stock:put(f.ingredient("egg",1,.4));stock:put(f.ingredient("apple",1,.4));stock:put(f.ingredient("filler",2,.4))
assert(run()==false and #cookingLog==3)
-- A teammate collecting the pot takes that order batch, even if the resident
-- already owns an identical meal. It cannot become a fridge-delivery receipt.
o={id=3,dishes={"a"},kind="cook",cook={a={phase="cooking"}}};owner.playerOrder=o
Cook.Harvested({orderId=3,product="a"},false,0,1)
assert(o.cook.a.phase=="taken" and run()=="failed" and #cookingLog==3)
-- A full fridge cannot receive B: ingredients already in her pack must
-- stay untouched when there is no merge/empty slot. Then consuming one
-- whole ingredient stack from that exact fridge must unlock the batch.
o={id=4,dishes={"b"},kind="cook"};owner.playerOrder=o
stock.slots={}
for slot=1,24 do stock:put(f.ingredient("filler",40,.99)) end
local inv=h.actor.components.inventory
inv:put(f.ingredient("egg",1,.4));inv:put(f.ingredient("pepper",1,.4));inv:put(f.ingredient("filler",2,.4))
for _=1,15 do
    local took,reason=Cook.Work(h,{home=h.materialHome},o)
    assert(not took and reason and not o.cook.b and #cookingLog==3)
end
local egg=inv:GetItemInSlot(1)
assert(egg.prefab=="egg");inv.slots[inv:GetItemSlot(egg)]=nil
stock.slots[24]=nil;stock:put(egg)
assert(run()=="done" and stock:Has("b",2) and #cookingLog==4)
-- A full fridge with enough room in an existing stack can accept a batch
-- from carried ingredients without first needing to open an empty slot.
o={id=5,dishes={"b"},kind="cook"};owner.playerOrder=o
inv:put(f.ingredient("egg",1,.4));inv:put(f.ingredient("pepper",1,.4));inv:put(f.ingredient("filler",2,.4))
-- Native inventory fixture transfers whole stacks to distinct slots, so
-- verify that this occupied fridge still permits the cooking step.
for i=1,20 do
    Cook.Work(h,{home=h.materialHome},o)
    if o.cook.b then break end
end
assert(o.cook.b and o.cook.b.phase=="cooking" and #cookingLog==5)
print("Cook order: joint scarce stock, yield, reservations, selected-only ties, native harvest and fridge receipts passed.")
