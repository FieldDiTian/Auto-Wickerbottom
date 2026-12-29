-- Run from the repository root with Lua 5.1. Use the production ration planner
-- and action handler. Teammate edits occur after selection and before transfer.
local fixture=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
ACTIONS.EAT={id="EAT"}
TUNING.TOTAL_DAY_TIME=480
TUNING.PERISH_GLOBAL_MULT=1
TUNING.PERISH_SUMMER_MULT=1.25
TUNING.PERISH_WINTER_MULT=.75
TheWorld={state={season="autumn",cycles=0,time=.1,isday=true},components={}}
local t=0
function GetTime() return t end
local function vector(x,z)
    return {x=x,y=0,z=z,Dist=function(self,other) return math.sqrt((self.x-other.x)^2+(self.z-other.z)^2) end}
end
local home=vector(0,0)
local Rations=require("wicker_rations")
local function food(id,n,gain,remaining)
    local item=fixture.ingredient(id,n,1)
    item.preparedfood=true
    function item:GetIsWet() return false end
    local p=item.components.perishable
    p.perishtime,p.perishremainingtime=100000,remaining or 90000
    function p:GetLocalMultiplier() return 1 end
    function p:GetPercent() return self.perishremainingtime/self.perishtime end
    function p:IsSpoiled() return self:GetPercent()<=TUNING.PERISH_STALE end
    function p:IsStale() return self:GetPercent()<TUNING.PERISH_FRESH and not self:IsSpoiled() end
    item.components.edible={GetHunger=function() return gain end,GetHealth=function() return 1 end,GetSanity=function() return 0 end}
    function item.components.inventoryitem:GetGrandOwner() return self.owner end
    return item
end

local function setup()
    local h=fixture.setup(62)
    local actor,store=h.actor,h.chest
    local inv,box=actor.components.inventory,store.components.container
    actor.components.hunger.hungerrate=1
    actor.components.hunger.burnrate=1
    actor.components.eater.hungerabsorption=1
    function actor.components.eater:CanProcessSpoiledItem() return false end
    actor.components.eater.PrefersToEat=function(_,v)
        return v.components.edible~=nil and not v.components.perishable:IsSpoiled()
    end
    function actor:GetPosition() return home end
    function store:GetPosition() return vector(3,0) end
    function actor:IsNear() return true end
    function actor.components.locomotor:GetRunSpeed() return 6 end
    function inv:FindItems(fn)
        local out={}; for _,v in pairs(self.slots) do if fn(v) then out[#out+1]=v end end; return out
    end
    function inv:ForEachItem(fn) for _,v in pairs(self.slots) do fn(v) end end
    inv.itemslots,inv.equipslots=inv.slots,{}
    h.stores={store}
    h.nearby={}
    h.moves=0
    function h:held(name) return inv:FindItems(function(v) return v.prefab==name end)[1] end
    function box:MoveItemFromCountOfSlot(i,recipient,count)
        assert(recipient==actor and count>0)
        local item=assert(self.slots[i],"planner tried to take a vanished stack")
        assert(not item.components.perishable:IsSpoiled(),"planner tried to take spoiled food")
        assert(count<=item.count and count==math.floor(count))
        if count==item.count then self.slots[i]=nil; inv:put(item)
        else
            item.count=item.count-count
            inv:put(food(item.prefab,count,item.components.edible:GetHunger(actor),item.components.perishable.perishremainingtime))
        end
        h.moves=h.moves+1
    end
    function h:inventoryAction(item,wanted)
        assert(wanted==ACTIONS.EAT and inv:GetItemSlot(item))
        self.eatTarget=item
        return true
    end
    actor.components.playeractionpicker={GetInventoryActions=function(_,item)
        return {{invobject=item,action=ACTIONS.EAT,AddFailAction=function() end,AddSuccessAction=function() end}}
    end}
    h.findAction=function(actions,wanted) if actions[1].action==wanted then return actions[1] end end
    h.submit=function(action)
        assert(not action.validfn or action.validfn(action))
        h.eatAction=action
        h:inventoryAction(action.invobject,action.action)
    end
    h.delay=true
    return h,inv,box
end
local egg=food("bird_egg",1,9)
local trip={id="gold_trade",target={item=egg},home=home}
local function prepare(h,seconds)
    local plan=Rations.Plan(h,seconds,trip)
    assert(plan and plan.kind=="fetch","expected a concrete withdrawal for this trip")
    assert(Rations.Work(h,plan) and h.later,"expected a native chest interaction")
    return plan
end

local h,inv,chest=setup()
chest:put(food("meatballs",12,20))
-- Locate the exact point at which this version's survival margin calls for
-- three 20-hunger servings, without baking in an arbitrary safety margin.
local seconds
for eta=1,420 do
    local plan=Rations.Plan(h,eta,trip)
    if plan.kind=="fetch" and plan.quantity==3 then seconds=eta; break end
end
assert(seconds,"a sufficiently long trip should require three servings")
assert(Rations.Plan(h,1,trip).kind=="ready","a short trip needs no extra food")
local charged=true
local job={id="bulb_expedition"}
h.materialHome=home
TheWorld.components.wicker_survivor={machine={current=job}}
local plan=Rations.Plan(h,seconds,trip)
assert(plan.quantity==3 and Rations.Work(h,plan,function() return charged end))
charged=false
assert(not h.later() and h.moves==0 and not h.fetched,"charge lost before opening the chest")
charged=true
assert(Rations.Work(h,plan,function() return charged end))
inv:put(food("jerky",1,20))
assert(h.later() and select(2,inv:Has("meatballs",1))==2)
assert(h.moves==1 and Rations.Plan(h,seconds,trip).kind=="ready")
assert(h.fetched.meatballs.task==job and h.fetched.meatballs.count==2,"retain only the amount actually taken")
TheWorld.components.wicker_survivor=nil
assert(h.later()~=true and h.moves==1,"a repeated completion must not withdraw more food")

h,inv,chest=setup()
chest:put(food("meatballs",8,20))
prepare(h,seconds)
inv:put(food("dragonpie",1,100))
h.later()
assert(h.moves==0 and Rations.Plan(h,seconds,trip).kind=="ready","alternate carried food covers the whole shortfall")

h,inv,chest=setup()
chest:put(food("meatballs",3,20))
prepare(h,seconds)
h.reserves.meatballs=3
h.later()
assert(h.moves==0 and select(2,chest:Has("meatballs",1))==3,"new team reserve must survive the transfer")
assert(Rations.Plan(h,seconds,trip).kind~="ready")

h,inv,chest=setup()
local moved=food("meatballs",6,20)
chest:put(moved)
prepare(h,seconds)
chest.slots[1]=nil
chest.slots[5]=food("meatballs",5,20)
chest.slots[5].components.inventoryitem.owner=h.chest
-- Auto Stack can replace the selected entity; it has not put any units in our pack.
assert(h.later() and select(2,inv:Has("meatballs",1))==3 and h.moves==1)
assert(select(2,chest:Has("meatballs",1))==2)

h,inv,chest=setup()
local cold=food("meatballs",4,20,seconds*.8)
cold.components.perishable.perishtime=seconds
h.chest.components.preserver={GetPerishRateMultiplier=function() return .1 end}
chest:put(cold)
assert(Rations.Plan(h,seconds,trip).kind~="fetch","the icebox's preservation stops on withdrawal")
chest.slots[1]=nil
chest:put(food("meatballs",4,20))
h.reserves.preparedfood=3
assert(prepare(h,seconds).quantity==1 and h.later())
assert(select(2,chest:Has("meatballs",1))==3 and Rations.Plan(h,seconds,trip).kind~="ready")

h,inv,chest=setup()
local original=food("meatballs",3,20)
chest:put(original)
prepare(h,seconds)
chest.slots[1]=nil
h.later()
assert(h.moves==0 and Rations.Plan(h,seconds,trip).kind~="ready","a missing stack cannot provide calories")
chest:put(original)
prepare(h,seconds)
original.components.perishable.perishremainingtime=0
h.later()
assert(h.moves==0 and Rations.Plan(h,seconds,trip).kind~="ready","a spoiled stack cannot complete a ration")
local payment=food("bird_egg",1,100)
local paymentTrip={id="gold_trade",target={item=payment},home=home}
inv:put(payment)
assert(Rations.Plan(h,seconds,paymentTrip).kind~="ready","the single egg needed for exchange is committed")
inv.slots[inv:GetItemSlot(payment)]=nil
local shortlived=food("berries",4,20,8)
shortlived.components.perishable.perishtime=10
chest:put(shortlived)
local shortPlan=Rations.Plan(h,seconds,trip)
assert(shortPlan.kind~="ready" and shortPlan.prefab~="berries","currently fresh food must last the trip")
inv:put(egg)
-- A meal just roasted can be fresher than its remaining ingredients.
do
    local cook,bag=setup()
    local raw,done=food("corn",3,8.3,40000),food("corn_cooked",1,12.5,90000)
    raw.preparedfood,done.preparedfood=false,false
    bag:put(raw)
    bag:put(done)
    cook.actor.components.hunger.current=8
    cook.mealToEat=done.prefab
    assert(Rations.EatCarried(cook) and cook.eatTarget==done)
    cook.reserves[done.prefab]=1
    assert(not cook.eatAction.validfn())
    assert(Rations.EatCarried(cook) and cook.eatTarget==raw,"a new reservation still protects the serving")
end
-- Once on the road an urgent meal can only consume food actually in the pack.
local serving=food("jerky",1,30)
inv:put(serving)
chest:put(food("dragonpie",1,100))
h.actor.components.hunger.current=8
assert(Rations.EatCarried(h) and h.eatTarget==serving,"must submit EAT for the carried ration")
h.reserves.jerky=1
h.reserves.bird_egg=1
assert(not h.eatAction.validfn(),"a reservation added before the bite must invalidate EAT")
h.reserves.jerky=0
assert(h.eatAction.validfn())
local slot=inv:GetItemSlot(serving)
inv.slots[slot]=nil
h.eatTarget=nil
h.reserves.bird_egg=1
assert(not Rations.EatCarried(h) and not h.eatTarget and h.moves==0)
h,inv,chest=setup()
local scouting={id="scout_pig_king",home=home}
chest:put(food("jerky",1,20))
local spare=Rations.Plan(h,1,scouting)
assert(spare.kind=="fetch" and spare.quantity==1,"unknown country needs one actual emergency serving")
assert(Rations.Work(h,spare) and h.later() and Rations.Plan(h,1,scouting).kind=="ready")
print("PASS trip rations: current shortfall, alternate carried food, reserves, missing and spoiled stacks, single withdrawal and eating on the road")
h,inv,chest=setup()
local cargo=food("rock_avocado_fruit_ripe",40,10)
inv:put(cargo)
local pigTrip={pack={rock_avocado_fruit_ripe=40}}
TheWorld.components.wicker_survivor={pigVillage={trip=pigTrip}}
local outbound={id="resources",target={kind="pig_village",stage="depart"},home=home}
assert(Rations.Plan(h,1,outbound).kind~="ready","the forty village vegetables cannot also cover the journey's meal")
local ration=food("jerky",1,30)
chest:put(ration)
local pack=Rations.Plan(h,1,outbound)
assert(pack.kind=="fetch" and pack.item==ration)
h.actor.components.hunger.current=5
assert(Rations.EatCarried(h,outbound) and h.eatTarget==cargo,"survival can use a carried vegetable if no other food is available")
pigTrip.back="returned"
assert(Rations.Plan(h,5,outbound).carried.rock_avocado_fruit_ripe>0,"return releases remaining village provisions")

-- home_perishable_pack: identical travel coverage, but one stack needs
-- fifteen bites and keeps indefinitely in its box. Raw percentages alone
-- make the stable stack look older. Recheck both trip safety and reserves.
do
    TheWorld.components.wicker_survivor={}
    local house,bag,box=setup()
    local actor=house.actor
    actor.components.hunger.hungerrate=75/TUNING.TOTAL_DAY_TIME
    local world=require("robot/world").New("local",GetTime(),{season="winter",x=0,z=0})
    world.closed.bag,world.closed.store,world.closed.ground=true,true,true
    world.free=12
    local s={world=world,home=home,speed=6}
    local ice=food("ice",40,2.5,60000)
    local fruit=food("berries_juicy",40,12.5,85000)
    ice.frozen,house.chest.fridge=true,true
    function house.chest:HasAnyTag() return false end
    TUNING.PERISH_COLD_FROZEN_MULT=0
    for _,v in ipairs({ice,fruit}) do
        v.preparedfood=false
        world.capacity[v.prefab],world.store[v.prefab]=40,40
        box:put(v)
    end
    local function choose()
        local options={}
        local p=Rations.Plan(house,240,{id="home_rations",home=home},options)
        return assert(require("robot/provisions").Pack(house,s,options,p.missing))
    end
    assert(choose().item==fruit,"use the edible harvest before consuming a refrigerated staple")
    house.reserves.berries_juicy=40
    assert(choose().item==ice,"never take reserved produce")
    house.reserves.berries_juicy=0
    fruit.components.perishable.perishremainingtime=20100
    assert(choose().item==ice,"fruit that will spoil on the road cannot cover the trip")
end

-- Equal energy per bite: a fresher-looking, short-lived stack in the
-- same box expires before a low-percentage but long-keeping stack.
do
    local house,_,box=setup()
    local world=require("robot/world").New("local",GetTime(),{season="winter",x=0,z=0})
    world.free=12
    local stable,short=food("roots",4,20,60000),food("fruit",4,20,900)
    short.components.perishable.perishtime=1000
    for _,v in ipairs({stable,short}) do
        world.capacity[v.prefab],world.store[v.prefab]=40,4
        box:put(v)
    end
    local rows={}
    local plan=Rations.Plan(house,40,{id="home_rations",home=home},rows)
    local selected=require("robot/provisions").Pack(house,{world=world,home=home,speed=6},rows,plan.missing)
    assert(selected.item==short,"compare remaining time in storage rather than percentage")
end
