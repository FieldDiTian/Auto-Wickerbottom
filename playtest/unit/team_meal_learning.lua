-- lua playtest/unit/team_meal_learning.lua [unpacked DST scripts directory]
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Meals=require("wicker_meals")
local Kitchen=require("wicker_kitchen")
local recipes=require("cooking").recipes.cookpot
local function yes() return true end
function Class(init)
    local c={};c.__index=c
    return setmetatable(c,{__call=function(_,...) local o=setmetatable({},c);init(o,...);return o end})
end
local Experience=require("components/wicker_experience")
local source=arg[1] or os.getenv("DST_SCRIPTS")
local native=source and dofile(source.."/components/stewer.lua").Harvest
TheWorld={state={cycles=0,time=0},components={}}
TUNING.TOTAL_DAY_TIME=480
Ents={}
local owner,model,h,other,home,seconds,goal,received
local function forward(n)
    seconds=seconds+n
    TheWorld.state.cycles=math.floor(seconds/480);TheWorld.state.time=(seconds%480)/480
end
local function serving(id)
    local v=f.ingredient(id,1,1)
    v.preparedfood=true
    v.components.edible={GetHunger=function()return 25 end,GetHealth=function()return 0 end,GetSanity=function()return 0 end}
    v.components.stackable.SetStackSize=function(_,n)v.count=n end
    return v
end
SpawnPrefab=serving
local function put(inv,item)
    if received then item.count=received end
    if item.count>0 then inv:put(item) end
end
local function restore(t)
    if type(t)~="table" then return t end
    local n={}
    for k,v in pairs(t) do n[k]=restore(v) end
    return n
end
local function init()
    goal,seconds,received=2,0,nil
    forward(0)
    owner={};model=Experience(TheWorld);model:SetLearning(true)
    TheWorld.components.wicker_survivor,TheWorld.components.wicker_experience=owner,model
    h=f.setup(100)
    home={x=1,z=2}
    h.target=function()return goal end
    local extra=f.setup(100)
    for _,p in ipairs(extra.nearby) do h.nearby[#h.nearby+1]=p end
    for i,p in ipairs(h.nearby) do
        p.GetPosition=function()return {x=i*3,z=0}end;Ents[p.GUID]=p
        local st=p.components.stewer
        st.inst=p
        function st:IsDone()return self.phase=="done" and self.product~=nil end
        st.Harvest=native or function(self,doer)
            if not self:IsDone() then return end
            doer.components.inventory:GiveItem(serving(self.product))
            self.product=nil
            return true
        end
    end
    h.chest.GetPosition=function()return {x=2,z=2} end
    h.stores={h.chest}
    other=f.setup(100).actor
    other.player=true
    other.components.inventory.GiveItem=put
    h.actor.components.inventory.GiveItem=put
    h.actor.components.inventory:put(f.ingredient("fruit",64,.30))
    f.recipe("ordinary",yes,25)
    Meals.Observe(h,home)
end
local function cook()
    local ok,why=Meals.Work(h)
    assert(ok,why or "expected a real COOK")
    local pot=h.lastTarget
    local row=assert(owner.meals.pending[tostring(pot.GUID)])
    return pot,row
end
local function take(p,doer,delay)
    forward(delay or 9)
    local st=p.components.stewer
    st.phase,st.done="done",true
    Meals.Observe(h,home)
    assert(st:Harvest(doer))
end
local function demand()
    local d=owner.meals.teamDemand
    return d and d.count or 0
end
init()
local first=cook()
take(first,other)
assert(demand()==1)
local second=cook()
take(second,other)
assert(demand()==2 and model:Predict(h.mealBase,"prompt_team_pickup",0)==1)

-- Reload the actual saved model and the kitchen component's serializable data.
local data,meals=restore(model:OnSave()),restore(owner.meals)
model=Experience(TheWorld);model:OnLoad(data);owner={meals=meals}
TheWorld.components.wicker_experience,TheWorld.components.wicker_survivor=model,owner
Meals.Restore(owner,{})
Meals.Observe(h,home)
assert(demand()==2)
local p1=cook()
local p2=cook()
assert(p1~=p2)
local inv=h.actor.components.inventory
local _,remaining=inv:Has("fruit",1)
model:SetLearning(false)
assert(not Meals.Work(h) and inv:Has("fruit",remaining),"recording-only mode stops at the team's ordinary stock goal")
model:SetLearning(true)
f.recipe("large",yes,25);recipes.large.stacksize=3
assert(not Meals.Work(h) and inv:Has("fruit",remaining),"all tied outcomes must fit the one extra serving")
recipes.large=nil;h.mealSearch=nil
h.delay=true
assert(Meals.Work(h))
h.reserves.fruit=remaining
assert(not h.later() and inv:Has("fruit",remaining),"a reservation before loading the third pot cancels the replacement")
h.reserves.fruit=0
h.delay=false
local bonus,row=cook()
assert(row.advance and bonus~=p1 and bonus~=p2 and demand()==0,"actually start a single replacement pot")
assert(not Meals.Work(h) and inv:Has("fruit",remaining-4),"no fourth pot for the same demand")
take(bonus,other)
assert(demand()==0 and not Meals.Work(h),"the speculative serving cannot renew its own authorization")

init()
first=cook()
Kitchen.Task(owner,"selected",{id="survive_pursuit",tier=5},"hound")
take(first,other)
assert(demand()==0 and not model.models[h.mealBase],"interrupted cook must not teach delivery demand")
second=cook()
take(second,other,70)
assert(demand()==0,"an unhurried pickup does not imply a shortage before the next cook would finish")
first=cook();received=0;take(first,other);received=nil
assert(demand()==0,"an empty pot without verified inventory gain cannot train the policy")
first=cook();take(first,other);assert(demand()==1)
second=cook();take(second,other);assert(demand()==2)
forward(TUNING.TOTAL_DAY_TIME)
Meals.Observe(h,home)
assert(demand()==0,"old consumption at this base cannot trigger unbounded future cooking")
first=cook();take(first,other);assert(demand()==1)
Meals.Observe(h,{x=25,z=25})
assert(demand()==0,"a relocated kitchen does not inherit an active shortage")

init()
first=cook();take(first,other);second=cook();take(second,other)
cook();cook();h.delay=true
assert(Meals.Work(h))
local dinner=serving("other_dinner");dinner.count=goal
h.chest.components.container:put(dinner)
assert(not h.later() and demand()==0,"restocking the fridge cancels a queued COOK and ends this shortage")

init()
local z=f.ingredient("zuc",20,.30)
h.actor.components.inventory:put(z)
f.recipe("ordinary",function(_,names)return names.fruit==4 end,25)
first=cook();z.count=z.count-1;take(first,other)
assert(not model.models[h.mealBase.."/ingredient/zuc"],"a changing stack cannot be attributed as leftover after the cook")
first=cook();take(first,other)
assert(Kitchen.TeamIngredientBias(h,"zuc")==0,"a single observed leftover does not decide the next recipe")
second=cook();take(second,other)
assert(Kitchen.TeamIngredientBias(h,"zuc")>0 and Kitchen.TeamIngredientBias(h,"fruit")==0)
local saved=model:OnSave();model=Experience(TheWorld);model:OnLoad(restore(saved))
TheWorld.components.wicker_experience=model
f.recipe("ordinary",function(_,names)return names.zuc==4 or names.fruit==4 end,25)
local function ingredientUsed()
    local e=owner.meals.journal[#owner.meals.journal]
    assert(e.phase=="cooking" and #e.ingredients==4)
    return e.ingredients[1].name
end
model:SetLearning(false);cook();assert(ingredientUsed()=="fruit")
model:SetLearning(true);cook();assert(ingredientUsed()=="zuc","use the measured surplus when two equivalent team dishes compete")
h.actor.components.hunger.current=60
for _,p in ipairs(h.nearby) do p.components.stewer.phase=nil;p.components.stewer.product=nil end
h.actor.components.inventory:put(f.ingredient("fruit",4,.15))
cook()
assert(ingredientUsed()=="fruit","personal meals still consume suitable older food first")
print(native and "PASS learned team replacements with native Stewer:Harvest, save/load, reservations, deadlines and hard cap"
    or "PASS learned team replacements, attributed receipts, save/load and hard cap")
