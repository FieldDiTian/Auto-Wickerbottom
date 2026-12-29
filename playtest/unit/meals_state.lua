-- Run from the repository root with Lua 5.1. Exercises the normal Meals.Work entry.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
EQUIPSLOTS=EQUIPSLOTS or {HANDS="hands",HEAD="head",BODY="body"}
local Recipes={ingredients={},recipes={cookpot={}}}
function Recipes.IsCookingIngredient(id) return Recipes.ingredients[id]~=nil end
function Recipes.GetRecipe(cooker,id) return Recipes.recipes[cooker][id] end
package.loaded.cooking=Recipes
FOODTYPE={GENERIC="generic"}
TUNING={BASE_COOK_TIME=5,PERISH_GLOBAL_MULT=1,PERISH_FRIDGE_MULT=.5,PERISH_FRESH=.5,PERISH_STALE=.2,STALE_FOOD_HEALTH=.33,STALE_FOOD_HUNGER=.67}
ACTIONS={COOK="COOK",HARVEST="HARVEST",EAT="EAT"}
-- Game time; the recipe search spends a budget of new checks per frame.
local clock=0
GetTime=function() return clock end
local function nextFrame() clock=clock+1/30 end
local tested=0
function GetCandidateRecipes(cooker,data)
    tested=tested+1
    local list,priority={},-math.huge
    for _,r in pairs(Recipes.recipes[cooker]) do
        if r.test(cooker,data.names,data.tags) and r.priority>=priority then
            if r.priority>priority then list={}; priority=r.priority end
            list[#list+1]=r
        end
    end
    return list
end
local serial=0
local function entity(id)
    serial=serial+1
    local e={prefab=id,GUID=serial,components={}}
    function e:IsValid() return self.valid~=false end
    function e:HasTag(tag) return self[tag]==true end
    function e:ListenForEvent(name,fn) self[name]=fn end
    function e:RemoveEventCallback(name,fn) if self[name]==fn then self[name]=nil end end
    function e:GetDistanceSqToInst(target) return (target.GUID%4)^2 end
    function e:GetPosition() return {x=self.GUID%4,z=0} end
    return e
end
local function ingredient(id,count,fresh)
    Recipes.ingredients[id]={tags={fruit=1}}
    local item=entity(id)
    item.count=count
    item.components.inventoryitem={GetGrandOwner=function(ii)
        local parent=ii.owner and ii.owner.components.inventoryitem
        return parent and parent:GetGrandOwner() or ii.owner
    end}
    item.components.stackable={StackSize=function() return item.count end,RoomLeft=function()return 40-item.count end}
    function item:GetIsWet() return false end
    item.components.perishable={perishremainingtime=400,GetLocalMultiplier=function()return 1 end,GetPercent=function() return fresh end}
    return item
end
local function slots(owner,n)
    local c={slots={},owner=owner}
    function c:GetNumSlots() return n end
    function c:GetItemInSlot(i) return self.slots[i] end
    function c:GetItemSlot(v) for i=1,n do if self.slots[i]==v then return i end end end
    function c:IsEmpty() return next(self.slots)==nil end
    function c:IsOpenedBy() return true end
    function c:IsOpenedByOthers() return self.busy==true end
    function c:GetOverflowContainer() return nil end
    function c:IsFull() return false end
    function c:CanAcceptCount(v,amount) return amount end
    c.equipslots={}
    function c:GetEquippedItem(slot) return self.equipslots[slot] end
    function c:put(v)
        for i=1,n do
            if not self.slots[i] then self.slots[i]=v; v.components.inventoryitem.owner=self.owner; return end
        end
        error("fixture inventory full")
    end
    function c:MoveItemFromCountOfSlot(i,recipient,wanted)
        local item=assert(self.slots[i])
        local moved=math.min(wanted,item.count)
        local result=item
        if wanted>=item.count then self.slots[i]=nil
        else item.count=item.count-moved; result=ingredient(item.prefab,moved,item.components.perishable:GetPercent()) end
        local dest=recipient.components.inventory or recipient.components.container
        dest:put(result)
    end
    function c:Has(id,wanted)
        local found=0
        for _,v in pairs(self.slots) do if v.prefab==id then found=found+v.count end end
        return found>=wanted,found
    end
    return c
end
local function pot()
    local v=entity("cookpot")
    v.components.container=slots(v,4)
    local s={cooktimemult=1}
    function s:IsCooking() return self.phase=="cooking" end
    function s:IsDone() return self.phase=="done" end
    function s:GetTimeToCook() return 8 end
    v.components.stewer=s
    return v
end
local function setup(hunger)
    local actor=entity("wickerbottom")
    local c=actor.components
    c.eater={preferseating={{types={"generic"}}},PrefersToEat=function() return true end}
    c.hunger={current=hunger or 65,max=100,hungerrate=.1,burnratemodifiers={Get=function() return 1 end},GetPercent=function(self) return self.current/100 end}
    c.health={GetPercentWithPenalty=function() return 1 end}
    c.sanity={GetPercentWithPenalty=function() return 1 end}
    c.locomotor={runspeed=6,GetRunSpeed=function(self) return self.runspeed end}
    c.inventory=slots(actor,24)
    local h={actor=actor,chest=entity("icebox"),reserves={},nearby={pot(),pot()}}
    h.chest.components.container=slots(h.chest,24)
    function h:eachStock(visit)
        for _,v in pairs(c.inventory.slots) do visit(v,true) end
        for _,v in pairs(self.chest.components.container.slots) do visit(v,false) end
    end
    function h:available(v) return true end
    function h:canReceive(prefab) return true end
    function h:reserved(id) return self.reserves[id] or 0 end
    function h:target(_,default) return default end
    function h:atContainer(target,operate,valid)
        self.lastTarget=target
        if self.delay then self.later=function() return valid() and operate() end; return true end
        return valid() and operate()
    end
    return h
end
local function recipe(id,test,hunger,health)
    Recipes.recipes.cookpot[id]={name=id,test=test,health=health or 0,hunger=hunger,sanity=0,priority=1,weight=1,cooktime=1,perishtime=100}
    -- The oracle remembers answers for the session; a test that edits recipes clears it.
    require("wicker_recipe_oracle").Reset()
end
local cooked
function BufferedAction(actor,pot)
    return {Do=function()
        local names={}
        for _,v in pairs(pot.components.container.slots) do names[#names+1]=v.prefab end
        table.sort(names)
        cooked=table.concat(names,",")
        pot.components.stewer.product="ordinary"
        pot.components.stewer.phase="cooking"
        pot.components.container.slots={}
        return true
    end}
end
if ...=="fixture" then return {setup=setup,entity=entity,ingredient=ingredient,recipe=recipe,nextFrame=nextFrame} end
local Meals=require("wicker_meals")
local Kitchen=require("wicker_kitchen")
recipe("ordinary",function() return true end,25)
local h=setup()
local inv=h.actor.components.inventory
local ice=h.chest.components.container
inv:put(ingredient("fruit",4,.98))
ice:put(ingredient("fruit",4,.18))
h.delay=true
assert(Meals.Work(h) and h.lastTarget==h.chest)
-- A teammate removes two units before the chest opens. The remaining two stale
-- units are still useful alongside the two fresh units already carried.
ice.slots[1].count=2
assert(h.later() and select(2,inv:Has("fruit",1))==6)
h.delay=false
assert(Meals.Work(h) and cooked=="fruit,fruit,fruit,fruit")
assert(inv:Has("fruit",2) and not inv:Has("fruit",3))
assert(inv.slots[1].components.perishable:GetPercent()>.9)
-- A temporarily unlit pot must not turn a completed withdrawal into
-- surplus, or make the next attempt start the same shopping list again.
do
    local house=setup()
    house.chest.components.container:put(ingredient("fruit",4,.8))
    assert(Meals.Work(house) and house.actor.components.inventory:Has("fruit",4))
    local job=assert(house.cookJob)
    local access=house.atContainer
    house.atContainer=function() return false,"dark_route" end
    local acted,why,delay=Meals.Work(house)
    assert(not acted and delay>0 and house.cookJob==job and job.total.fruit==4,"preserve a live batch through a dark route")
    house.atContainer=access
    assert(Meals.Work(house) and not house.actor.components.inventory:Has("fruit",1))
end
-- A partial withdrawal merges into a fresher stack. The remaining box
-- contents are now older than the mixed fruit. The pot still needs four.
do
    local house=setup()
    local bag=house.actor.components.inventory
    local box=house.chest.components.container
    bag:put(ingredient("fruit",2,.98))
    box:put(ingredient("fruit",40,.35))
    function box:MoveItemFromCountOfSlot(i,actor,n)
        local moved=math.min(n,2)
        self.slots[i].count=self.slots[i].count-moved
        bag.slots[1]=ingredient("fruit",bag.slots[1].count+moved,.66)
        bag.slots[1].components.inventoryitem.owner=actor
    end
    assert(Meals.Work(house) and house.lastTarget==house.chest and bag:Has("fruit",4))
    assert(Meals.Work(house) and not bag:Has("fruit",1) and box:Has("fruit",38),
        "finish the pot after the actual transfer, without emptying the older stack")
end
-- Reservations are checked at transfer time, including after the approach.
h=setup()
ice=h.chest.components.container
ice:put(ingredient("fruit",4,.2))
h.delay=true
assert(Meals.Work(h))
h.reserves.fruit=3
assert(not h.later())
h.delay=false
assert(not Meals.Work(h))
-- Ice is worth 2 hunger and the walk to it as much: not until she starves.
do
    h=setup(60)
    local worth=2
    local cube=ingredient("ice",4,.9)
    Recipes.ingredients.ice=nil
    cube.components.edible={GetHunger=function() return worth end,GetHealth=function() return 0 end,GetSanity=function() return 0 end}
    h.chest.components.container:put(cube)
    h.lastTarget=nil
    Meals.Work(h);assert(h.lastTarget~=h.chest,"no trip for two hunger")
    worth=12
    Meals.Work(h);assert(h.lastTarget==h.chest,"a real bite is fetched")
end
-- A pot someone else is using is skipped.
h=setup()
inv=h.actor.components.inventory
inv:put(ingredient("fruit",8,.2))
h.nearby[1].components.stewer.phase="cooking"
h.nearby[1].components.stewer.product="ordinary"
assert(Meals.Work(h) and h.lastTarget==h.nearby[2])
-- With a full stomach she cooks nothing: dishes for the ice box come from a
-- player's order only.
h=setup(100)
inv=h.actor.components.inventory
inv:put(ingredient("fruit",8,.2))
local ok,why,_,signal=Meals.Work(h)
assert(not ok and why=="no meal needed" and signal=="meal_pot" and inv:Has("fruit",8))
-- At equal recipe priority a harmful product invalidates the whole combination.
recipe("danger",function() return true end,100,-8)
assert(#Kitchen.outcomes("cookpot",{"fruit","fruit","fruit","fruit"})==2)
h=setup()
h.actor.components.inventory:put(ingredient("fruit",4,.3))
assert(not Meals.Work(h) and h.actor.components.inventory:Has("fruit",4))
-- A rejected post-transfer batch returns only our own items. A foreign item
-- inserted into a replaced slot must remain with its owner.
local v=h.nearby[1]
local stranger=ingredient("foreign",1,1)
assert(not Kitchen.cook(h.actor,v,{"fruit","fruit","fruit","fruit"},function(_,items)
    assert(#items==4 and items[1].components.perishable:GetPercent()==.3)
    v.components.container.slots[1]=stranger
    return false
end))
assert(v.components.container.slots[1]==stranger and h.actor.components.inventory:Has("fruit",3))
-- A large pantry spreads new recipe checks over frames and still finds the
-- one set that works, even when it is the dearest.
Recipes.recipes.cookpot={}
recipe("ordinary",function(_,names) return names.last==4 end,25)
h=setup()
for i=1,9 do h.actor.components.inventory:put(ingredient("a"..i,4,.1)) end
h.actor.components.inventory:put(ingredient("last",4,.95))
local Solver=require("wicker_cook_solver")
local baseline=tested
ok,why=Meals.Work(h)
assert(not ok and why:find("Checking recipes",1,true) and tested-baseline<=Solver.BUDGET)
for i=1,40 do nextFrame(); if Meals.Work(h) then break end end
assert(cooked=="last,last,last,last")
-- The cheapest set (the oldest food) is checked first, so a working one there
-- ends the search at once.
Recipes.recipes.cookpot={}
recipe("ordinary",function(_,names) return names.wilting==4 end,25)
h=setup()
inv=h.actor.components.inventory
inv:put(ingredient("wilting",4,.4))
for i=1,9 do inv:put(ingredient("b"..i,4,.95)) end
nextFrame()
baseline=tested
assert(Meals.Work(h) and cooked=="wilting,wilting,wilting,wilting" and tested-baseline<10)
-- A personal meal only needs one workable bill for each pot and trade.
-- A stocked fridge with thousands of acceptable mixtures used to stall
-- the server before the first withdrawal (plant-demon day 161).
do
    Recipes.recipes.cookpot={}
    recipe("ordinary",function(_,names) return not names.bitter end,25)
    recipe("rejected",function(_,names) return names.bitter~=nil end,0)
    local full=setup()
    local fridge=full.chest.components.container
    fridge:put(ingredient("bitter",1,.1))
    fridge:put(ingredient("oldfruit",4,.3))
    for i=1,14 do fridge:put(ingredient("extra"..i,4,.98)) end
    nextFrame()
    local start=tested
    local acted,reason=Meals.Work(full)
    assert(acted,reason)
    assert(tested-start<Solver.BUDGET and full.lastMealSearch.methods==#full.nearby)
    assert(full.actor.components.inventory:Has("oldfruit",4))
    assert(not full.actor.components.inventory:Has("bitter",1))
    -- Price order cannot hide the next feasible bill when the cheapest
    -- dish would still be cooking at starvation.
    Recipes.recipes.cookpot={}
    recipe("slow",function(_,names) return names.slowfruit~=nil end,25)
    Recipes.recipes.cookpot.slow.cooktime=200
    recipe("ordinary",function(_,names) return names.quickfruit==4 end,25)
    local short=setup()
    local box=short.chest.components.container
    box:put(ingredient("slowfruit",4,.3))
    box:put(ingredient("quickfruit",4,.98))
    nextFrame()
    assert(Meals.Work(short))
    assert(short.actor.components.inventory:Has("quickfruit",4))
    assert(not short.actor.components.inventory:Has("slowfruit",1))
end
Recipes.recipes.cookpot={}
recipe("ordinary",function(_,names) return names.wilting==4 end,25)
nextFrame()
-- A custom cooker may retain ingredient spoilage. Recheck the actual slots
-- after movement and return the batch when it cannot feed Wickerbottom.
h=setup()
h.nearby={h.nearby[1]}
h.nearby[1].components.stewer.keepspoilage=true
inv=h.actor.components.inventory
local changes=ingredient("wilting",4,.8)
inv:put(changes)
h.delay=true
assert(Meals.Work(h))
changes.components.perishable.GetPercent=function() return .05 end
assert(not h.later() and inv:Has("wilting",4) and h.nearby[1].components.container:IsEmpty())
-- Planned at that freshness, the stale batch is not offered again.
h.delay=false
assert(not Meals.Work(h) and inv:Has("wilting",4))
print("PASS meal search, old-stock withdrawal, transfer-time reservations, busy pots, tied products, spoilage-keeping pots and owned rollback")

-- The learning component is the real saved rolling estimator. The small native
-- method doubles report actual inventory changes and a confirmed oneat event.
function Class(init)
    local c={}
    c.__index=c
    return setmetatable(c,{__call=function(_,...) local instance=setmetatable({},c); init(instance,...); return instance end})
end
local Experience=require("components/wicker_experience")
TheWorld={components={},state={cycles=0,time=0}}
TUNING.TOTAL_DAY_TIME=480
local function at(t) TheWorld.state.time=t/480 end
local owner={}
TheWorld.components.wicker_survivor=owner
local model=Experience(TheWorld)
TheWorld.components.wicker_experience=model
Ents={}
local home={x=4,z=9}
local base="kitchen/8.18"
local function located(obj,x)
    function obj:GetPosition() return {x=x,z=2} end
    Ents[obj.GUID]=obj
end
local function prepareHome()
    local house=setup()
    located(house.chest,4)
    for i,p in ipairs(house.nearby) do
        located(p,i*2)
        function p.components.stewer:Harvest(doer)
            if not self:IsDone() then return end
            local food=ingredient(self.product,1,1)
            food.components.inventoryitem.GetGrandOwner=function(self) return self.owner end
            food.preparedfood=true
            food.components.edible={GetHunger=function() return 25 end,GetHealth=function() return 0 end,GetSanity=function() return 0 end}
            doer.components.inventory:put(food)
            self.product,self.phase=nil,nil
            return true
        end
    end
    function house.actor.components.inventory:FindItem(test)
        for _,v in pairs(self.slots) do if test(v) then return v end end
    end
    return house
end
h=prepareHome()
Meals.Observe(h,home)
local store=h.chest
at(10)
local transferred=Kitchen.Withdrawal(h,store)
assert(transferred)
at(24); transferred("fruit",2,.22)
local busiest=h.nearby[1]
local function startBatch(house,pot,tag)
    local j={plan={"fruit","fruit","fruit","fruit"}}
    Kitchen.Preparing(house,j,tag)
    local st=pot.components.stewer
    st.phase,st.product="cooking","ordinary"
    Kitchen.Started(house,j,pot,{{name="fruit",freshness=.2}})
    return j.receipt
end
at(25)
local own=startBatch(h,busiest,"hunger")
assert(Meals.Refs(owner)[1]==busiest.GUID)
at(40)
busiest.components.stewer.phase="done"
Meals.Observe(h,home)
-- A teammate's native Harvest must be observed while the bot is on another job.
local teammate=entity("wilson")
teammate.player=true
teammate.components.inventory=slots(teammate,8)
assert(busiest.components.stewer:Harvest(teammate))
assert(not next(owner.meals.pending))
h.actor.components.inventory:put(ingredient("wilting",4,.4))
h.actor.components.hunger.hungerrate=6
assert(Meals.Work(h))
local used=h.lastTarget
h.actor.components.hunger.hungerrate=.1
local batch=owner.meals.pending[tostring(used.GUID)]
assert(batch and batch.product=="ordinary")
at(55); used.components.stewer.phase="done"
Meals.Observe(h,home)
assert(used.components.stewer:Harvest(h.actor))
local food=h.actor.components.inventory:FindItem(function(i) return i.prefab=="ordinary" end)
at(57); Kitchen.Eating(h,food)
at(59); h.actor:oneat({food=food,feeder=h.actor})
assert(not next(model.models or {}),"meals record no learned statistics")
Meals.Observe(h,home)
-- A missing product drops its receipt; a reloaded pot keeps it as disrupted.
at(65); startBatch(h,busiest,"hunger")
busiest.components.stewer.product=nil
Meals.Observe(h,home)
assert(not owner.meals.pending[tostring(busiest.GUID)])
at(70); local resumed=startBatch(h,busiest,"hunger")
local new=pot()
located(new,2)
new.components.stewer.product="ordinary"; new.components.stewer.phase="cooking"
Meals.Restore(owner,{[busiest.GUID]={entity=new}})
assert(owner.meals.pending[tostring(new.GUID)]==resumed and resumed.disrupted)
assert(not owner.meals.pending[tostring(busiest.GUID)])
print("PASS meal receipts, missing product, reload and native timings")
-- Auto Stack mixing another unit into our serving invalidates the specific
-- batch association. An emergency in another task also excludes its delay.
h=prepareHome()
Meals.Observe(h,home)
local p=h.nearby[1]
at(100); local mixed=startBatch(h,p,"hunger")
at(115); p.components.stewer.phase="done"; assert(p.components.stewer:Harvest(h.actor))
local serving=h.actor.components.inventory:FindItem(function(v) return v.prefab=="ordinary" end)
assert(h.mealReceipts[serving]==mixed)
serving:stacksizechange({oldstacksize=1,stacksize=2})
assert(not h.mealReceipts[serving] and not next(owner.meals.held))
at(120); h.actor:oneat({food=serving,feeder=h.actor})
h=prepareHome(); Meals.Observe(h,home); p=h.nearby[1]
at(125); local delayed=startBatch(h,p,"hunger")
Meals.Task(owner,"selected",{id="survive_pursuit",tier=5},"pursuit")
at(180); p.components.stewer.phase="done"; assert(p.components.stewer:Harvest(h.actor))
assert(delayed.disrupted)
print("PASS stack merging and emergency interruption")

