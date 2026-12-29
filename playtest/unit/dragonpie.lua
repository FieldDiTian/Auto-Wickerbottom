-- Uses the same slot movement and native-candidate stand-ins as Meals.Work.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
package.loaded.wicker_knowledge={FindTool=function()return {} end}
local Pie=require("wicker_dragonpie")
local Storage=require("wicker_inventory")
local fruit,flesh,shell,name="dragonfruit","rock_avocado_fruit_ripe","rock_avocado_fruit","dragonpie"
local h=f.setup(100)
local inv=h.actor.components.inventory
local box=h.chest.components.container
local base={x=0,z=0,DistSq=function()return 0 end}
local home=base
h.materialHome=base;h.currentHome=function()return home end
local drops={}
TheWorld={components={wicker_survivor={}},state={time=.1,cycles=1}}
TUNING.ROCK_FRUIT_MINES=1;TUNING.ROCK_FRUIT_LOOT={RIPE_CHANCE=.65};TUNING.TOTAL_DAY_TIME=480
ACTIONS.MINE,ACTIONS.DROP="MINE","DROP"
package.loaded.wicker_field_safety={SafeAt=function()return true end}
TheSim={FindEntities=function()return drops end}
local function item(id,n,q)
    local v=f.ingredient(id,n,q or 1)
    v.IsInLimbo=function()return false end;v.GetPosition=function()return base end
    return v
end
local function counts()
    local r={};h:eachStock(function(v)r[v.prefab]=(r[v.prefab] or 0)+v.count end);return r
end
h.counts=counts
local function observe() return Pie.Observe(h,{home=base,counts=counts()}) end
local function submit(p) return p and Pie.Work(h,{home=base,counts=counts()},p) end
local function stage(kind)
    local p=assert(observe(),kind);assert(p.kind==kind,p.kind.." expected "..kind);return p
end
local function add(v) drops[#drops+1]=v;h.nearby[#h.nearby+1]=v;return v end
f.recipe(name,function(_,names,tags)return (names.dragonfruit or names.dragonfruit_cooked) and not tags.meat end,75,40)
local function nativeCook(a,pot,action)
    assert(action==ACTIONS.COOK)
    return {Do=function()
        local ingredients={}
        for i=1,4 do
            local v=assert(pot.components.container.slots[i])
            assert(Pie.Usable(v),"stale team stock entered the pot")
            ingredients[v.prefab]=(ingredients[v.prefab] or 0)+1
        end
        assert(ingredients[fruit]==1 and ingredients[flesh]==3)
        pot.components.stewer.product=name;pot.components.stewer.phase="cooking";pot.components.container.slots={}
        return true
    end}
end
BufferedAction=nativeCook
local pending
function h:work(target,act,tool,valid)
    assert(act==ACTIONS.MINE and tool=="pickaxe" and valid());pending=valid;return true
end
function h:pickup(v,valid)
    if not valid() then return false end
    local fresh=item(v.prefab,v.count,v.components.perishable:GetPercent())
    v.valid=false;inv:put(fresh);return true
end
function h:action(pot,act,_,valid,settled)
    assert(act==ACTIONS.HARVEST and valid())
    pot.components.stewer.product=nil;pot.components.stewer.phase=nil
    inv:put(item(name,1));return settled({})
end
local originalDestination,originalPut=Storage.Destination,Storage.Put
Storage.Destination=function(_,v,n,only)
    assert(v.prefab==name)
    return only=="icebox" and h.chest or nil,n
end
Storage.Put=function(_,src,i,v,dest,n)
    assert(dest==h.chest and n<=v.count)
    src:MoveItemFromCountOfSlot(i,dest,n);return n
end

local dragon=item(fruit,2,.4)
box:put(dragon);box:put(item(flesh,2,.42));inv:put(item(flesh,4,.1))
h.reserves[fruit]=2
local shells=add(item(shell,1))
assert(not observe(),"fruit reserved for the team is not allocated")
h.reserves[fruit]=1;h.reserves[shell]=1
assert(not observe(),"one reserved shell cannot be opened")
h.reserves[shell]=0
local planned=stage("crack");assert(planned.stone.stage=="mine" and planned.gap==1)
assert(submit(planned))
for _,pot in ipairs({h.nearby[1],h.nearby[2]}) do pot.components.container.busy=true end
assert(not pending() and not observe(),"all pots occupied cancels the native mine")
h.nearby[2].components.container.busy=false
f.recipe("competing",function()return true end,1)
assert(not observe(),"a tied possible product cannot justify opening shells")
package.loaded.cooking.recipes.cookpot.competing=nil;require("wicker_recipe_oracle").Reset()
planned=stage("crack");assert(submit(planned))
box:put(item(flesh,1))
assert(not pending(),"delivered raw flesh closes the gap before impact")
box.slots[3]=nil
assert(submit(stage("crack")) and pending())
h.actor:working({target=shells});shells.valid=false
local loose=add(item(flesh,1))
h.actor:finishedwork({target=shells,action=ACTIONS.MINE})
assert(TheWorld.components.wicker_survivor.meals.dragonCracking.opened==1)
assert(submit(stage("crack")),"actual loose flesh is collected")
h.delay=true
assert(submit(stage("fetch")))
home=nil;assert(not h.later(),"removed hearth invalidates a queued ingredient load");home=base
h.reserves[fruit]=2;assert(not h.later(),"a new fruit reserve cancels withdrawal")
h.reserves[fruit]=1;h.delay=false
assert(submit(stage("fetch")) and submit(stage("fetch")))
local cook=stage("cook")
assert(submit(cook),"one real four-slot batch")
assert(not observe() and TheWorld.components.wicker_survivor.meals.dragonCracking==nil)
assert(select(2,inv:Has(flesh,1))==4 and box:Has(fruit,1),"stale flesh and reserved dragonfruit remained")
local pot=cook.entity
pot.components.stewer.phase="done"
-- New House object: checkpoints rediscover the real pot and cargo by observing it.
h=setmetatable({actor=h.actor,nearby=h.nearby,reserves=h.reserves,chest=h.chest},{__index=h})
assert(submit(stage("harvest")))
do
    local queued=stage("deliver")
    local decision=require("wicker_decision")
    local s={speed=6,homeDistance=0,foodSeconds=500,home=base,bulbExpedition={stage="start",seconds=4,urgency=74,carried={[name]=1}}}
    local function refresh()
        decision.Rank(s,nil,function(_,_,_,eta) return eta,0 end)
        h.tripFood=s.tripFood
    end
    refresh()
    assert(not submit(queued) and inv:Has(name,1) and not observe(),"do not undo a ration withdrawal, even with an older delivery proposal")
    s.bulbExpedition=nil
    refresh()
end
assert(submit(stage("deliver")))
assert(box:Has(name,1) and not inv:Has(name,1) and not observe(),"restored bot puts the product in shared cold storage")
h.reserves[fruit]=0
assert(not observe(),"without three available flesh or enough spare shells, no new batch")
local extra=add(item(shell,2))
assert(not observe(),"two intact shells cannot cover three missing flesh")
extra.count=3
local j=TheWorld.components.wicker_survivor.meals
j.dragonCracking={x=base.x,z=base.z,fruit=1,opened=12}
assert(not observe(),"a saved string of misses cannot burn through further shells")
TheWorld.state.time=TheWorld.state.time+.13
assert(stage("crack").stone.stage=="mine","the same harvest gets another chance after the native time window")
j.dragonCracking={x=0,z=0,fruit=1,flesh=0,shells=3,opened=12,retryAt=99999}
assert(not observe())
extra.count=4
assert(stage("crack").stone.stage=="mine","new real shell stock reopens the same harvest before the timer, hit in place")
extra.count=3
add(item(flesh,3))
assert(stage("crack").stone.stage=="pickup","even after the random opening budget, already produced flesh can be used")
Storage.Destination,Storage.Put=originalDestination,originalPut
local perishable=dragon.components.perishable
perishable.perishtime,perishable.perishremainingtime=100,23
dragon.GetIsWet=function() return false end
perishable.GetLocalMultiplier=function() return 1 end
TUNING.PERISH_GLOBAL_MULT=1
local normal=h.actor.GetDistanceSqToInst
h.actor.GetDistanceSqToInst=function()return 120^2 end
assert(not observe(),"yellow dragonfruit would enter the red band during the actual trip to the cooker")
perishable.perishremainingtime=45
assert(stage("crack").stone.stage=="pickup","a usable yellow fruit with enough travel time is processed")
h.actor.GetDistanceSqToInst=normal
print("PASS dragonfruit + three usable flesh including yellow but timely inputs, native recipe ties, reserves, fresh supply and retry time after poor rolls, interrupted harvest and shared icebox")
