-- Demand is evaluated using the same loaded cooking recipes as Meals.Work.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local Meals=require("wicker_meals")
local Stone=require("wicker_stone_fruit")
local t=0
function GetTime()return t end
local raw,whole,seed="rock_avocado_fruit_ripe","rock_avocado_fruit","rock_avocado_fruit_sprout"
local function decide(h,stat)
    for i=1,100 do
        t=t+.3
        local gap=Meals.StoneIngredientGap(h,stat)
        if not h.stoneMealSearch or h.stoneMealSearch.gap~=nil then return gap end
    end
    error("stone meal search did not settle")
end
local cooking=package.loaded.cooking
cooking.ingredients[raw]={tags={veggie=1}}
cooking.ingredients.twig={tags={inedible=1}}
local function vegetable(_,names) return (names[raw] or 0)>=2 and (names.meat or 0)>=1 end
f.recipe("stew",vegetable,37,5)
local h=f.setup(100)
local inv=h.actor.components.inventory
inv:put(f.ingredient("meat",1,1));inv:put(f.ingredient("twig",4,1))
assert(decide(h)==2,"four occupied pantry slots need not make any edible recipe")
inv:put(f.ingredient(raw,1,1))
assert(decide(h)==1,"existing edible stone fruit is an actual ingredient")
h.reserves[raw]=1
assert(decide(h)==2,"do not cook the team's reserved raw vegetable")
h.reserves[raw]=0
inv:put(f.ingredient(raw,1,1))
assert(decide(h)==0,"the available pantry can now supply the whole recipe")
f.recipe("danger",vegetable,25,-1)
h=f.setup(100);h.actor.components.inventory:put(f.ingredient("meat",2,1))
assert(decide(h)==0,"mixed possible products do not justify breaking stone fruit")
cooking.recipes.cookpot.danger=nil;require("wicker_recipe_oracle").Reset()
h=f.setup(100);h.actor.components.inventory:put(f.ingredient("meat",2,1))
for _,p in ipairs(h.nearby)do p.components.container.busy=true end
assert(decide(h)==0,"no speculative batch for unavailable pots")

ACTIONS.MINE={id="MINE"};ACTIONS.DROP={id="DROP"}
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p)return p.x,0,p.z end,DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end}
end
TUNING.ROCK_FRUIT_MINES=1;TUNING.ROCK_FRUIT_LOOT={RIPE_CHANCE=.65}
local ground={}
TheWorld={state={},Map={IsPassableAtPoint=function()return true end,IsPointNearHole=function()return false end}}
TheSim={FindEntities=function(_,x,y,z,r)
    local rows={};local p=Vector3(x,y,z)
    for _,v in ipairs(ground)do if v:IsValid() and v:GetPosition():DistSq(p)<=r*r then rows[#rows+1]=v end end
    return rows
end}
package.loaded.wicker_field_safety={SafeAt=function()return true end}
package.loaded.wicker_knowledge.FindTool=function()return true end
local want=0
local homesite=Vector3(0,0,0)
h=f.setup(100);inv=h.actor.components.inventory
h.nearby=ground;h.target=function(_,id,default)return id==raw and want or default end
h.actor.GetPosition=function()return homesite end
h.actor.components.playeractionpicker={GetPointActions=function()return {{options={},AddSuccessAction=function(a,fn) a.success=fn end}}end}
h.findAction=function(actions)return actions[1] end
function h:counts()
    local result={};h:eachStock(function(v)result[v.prefab]=(result[v.prefab] or 0)+v.count end);return result
end
local function item(name,n,loc)
    local v=f.ingredient(name,n,1)
    v.IsInLimbo=function()return false end
    v.GetPosition=function()return loc or homesite end
    return v
end
local pigDemand=0
local function baitNeeded()return pigDemand end
local function plan()
    local result
    local s={home=homesite,counts=h:counts(),pigStoneBait=pigDemand,refreshStoneBait=baitNeeded}
    Stone.Observe(h,s,function(v,kind,name,priority,seconds,reason,p) p.kind=kind;result=p end)
    return result,s
end
local valid,dropped
function h:work(v,action,tool,fn) assert(action==ACTIONS.MINE and tool=="pickaxe" and fn());valid=fn;return true end
function h:fetch(name,n,fn,qualify)
    assert(name==whole and n==1 and fn());valid=fn
    assert(qualify(h.chest.components.container.slots[1]));return true
end
function h:pickup(v,fn) assert(fn());valid=fn;return true end
h.submit=function(a)dropped=a end
local stack=item(whole,11);h.chest.components.container:put(stack)
assert(not plan(),"whole pantry remains intact without a real use for the raw vegetable")
want=1
local p,s=plan(); assert(p.stage=="fetch" and Stone.Work(h,s,p))
do
    local gear=require("wicker_equipped_light")
    local control=require("wicker_light_control")
    local k=package.loaded.wicker_knowledge
    local find,craft,active,walking=k.FindTool,k.Plan,gear.Active,control.Walking
    local torch={prefab="torch",components={}}
    local miner={prefab="minerhat",components={}}
    local pick={prefab="pickaxe",components={}}
    k.FindTool=function() return pick end
    control.Walking=function()return true end
    gear.Active=function(_,v)return v==miner and miner.lit end
    inv.equipslots.hands=torch
    assert(not plan() and not valid(),"do not dispatch or continue a withdrawal when mining costs the only light")
    inv.equipslots.head=miner
    local hunger=h.actor.components.hunger
    local current=hunger.current
    hunger.current=1
    assert(not Stone.Openable(h,homesite),"a dark headlamp cannot keep a starving worker from seeking food")
    miner.lit=true
    assert(Stone.Openable(h,homesite) and plan().stage=="fetch","an active headlamp frees the hand")
    miner.lit=false
    k.FindTool=function()end
    k.Plan=function()return {kind="craft"} end
    assert(not Stone.Openable(h,homesite) and not plan(),"a craftable pickaxe still needs the hand")
    hunger.current=current
    k.FindTool,k.Plan=find,craft
    inv.equipslots.head=nil
    local loose=item(raw,1)
    ground[#ground+1]=loose
    local pickup=plan()
    assert(pickup and pickup.stage=="pickup","opened fruit needs no hand tool")
    ground[#ground]=nil
    gear.Active,control.Walking=active,walking
    inv.equipslots.hands=nil
    assert(valid(),"once the light conflict clears the same request is feasible")
end
h.reserves[whole]=11;assert(not valid(),"a new whole fruit reservation cancels withdrawal")
h.reserves[whole]=0
local portion=item(whole,1);stack.count=10;inv:put(portion)
-- A withdrawal occupying the last slot only needs it back after DROP.
local receiveBefore=h.canReceive
h.canReceive=function()return false end
portion.count=3
assert(not plan(),"splitting one shell would leave a full pack")
want=3
p,s=plan();assert(p and p.stage=="drop" and p.count==3 and Stone.Work(h,s,p) and dropped.options.wholestack)
portion.count=4
assert(not dropped.validfn(dropped),"a merge must not turn the release into a partial drop")
portion.count=1;want=1
p,s=plan();assert(p and p.stage=="drop" and Stone.Work(h,s,p),"one last shell also releases a slot")
h.canReceive=receiveBefore
p,s=plan();assert(p.stage=="drop" and Stone.Work(h,s,p) and dropped.options.wholestack==false)
want=0;assert(not dropped.validfn(dropped))
want=1;assert(dropped.validfn(dropped));inv.slots[1]=nil;portion.components.inventoryitem.owner=nil
ground[#ground+1]=portion;dropped.success();assert(dropped.wickerEffect)
p,s=plan();assert(p.stage=="mine" and Stone.Work(h,s,p))
portion.count=4
-- A hit opens only its work amount from a stack (ROCK_FRUIT_MINES each).
local strong={prefab="multitool_axe_pickaxe",components={tool={GetEffectiveness=function() return 2 end}}}
local findTool=package.loaded.wicker_knowledge.FindTool
package.loaded.wicker_knowledge.FindTool=function() return strong end
inv.equipslots.hands=strong
assert(not valid() and plan().stage=="take","Auto Stack merged the single with another pile; a pick that opens two is not swung when one is needed")
package.loaded.wicker_knowledge.FindTool=findTool;inv.equipslots.hands=nil
assert(valid(),"a plain pick opens one fruit from the merged pile and leaves the rest")
portion.count=1
p,s=plan();assert(Stone.Work(h,s,p))
local newRaw=item(raw,1);inv:put(newRaw);assert(not valid(),"teammate brought the missing raw fruit before impact")
inv.slots[1]=nil
local function finish(v,name)
    assert(valid())
    h.actor:working({target=v})
    local out=item(name,1);ground[#ground+1]=out;v.valid=false
    h.actor:finishedwork({target=v,action=ACTIONS.MINE})
    return out
end
local rock=finish(portion,"rocks")
p,s=plan();assert(p.stage=="pickup" and p.entity==rock and Stone.Work(h,s,p),"rock byproduct is never recorded as food")
rock.valid=false
local nextWhole=item(whole,1);ground[#ground+1]=nextWhole
p,s=plan();assert(p.stage=="mine" and Stone.Work(h,s,p))
local sprout=finish(nextWhole,seed)
p,s=plan();assert(p.stage=="pickup" and p.entity==sprout and Stone.Work(h,s,p),"sprout stored, not consumed as a vegetable")
sprout.valid=false
nextWhole=item(whole,1);ground[#ground+1]=nextWhole
p,s=plan();assert(p.stage=="mine" and Stone.Work(h,s,p))
local flesh=finish(nextWhole,raw)
local spare=item(whole,1);ground[#ground+1]=spare
p,s=plan();assert(p.entity==flesh and p.stage=="pickup")
flesh.valid=false;inv:put(item(raw,1))
assert(plan().stage=="store","one actual fresh fruit satisfies demand, surplus shells go to storage")
want=0;pigDemand=1
if ...=="bait_fixture" then return h,homesite,baitNeeded,function(clock) t=clock end end
p,s=plan();assert(p.stage=="mine" and Stone.Work(h,s,p))
pigDemand=0;assert(not valid(),"a new cheaper bait cancels mining")
local planted=item(raw,1);ground[#ground+1]=planted
TheWorld.components={wicker_survivor={pigVillage={trip={bait={[planted]=1},poop={}}}}}
assert(require("wicker_pig_claims").IsFieldStock(planted))
assert(plan().entity~=planted,"never recover the actual bait dropped for an animal")
print("PASS real four-slot demand, tied unsafe products, strong pick on one fruit only, reservations, real flesh/rock/sprout, pantry and bait changes")

-- Carrying six whole fruit and needing three flesh: one drop of the whole
-- stack, then hit after hit on the same pile, never drop one, open one.
for i=#ground,1,-1 do ground[i]=nil end
inv.slots={};h.chest.components.container.slots={}
pigDemand=0;want=3
local carried=item(whole,6);inv:put(carried)
p,s=plan();assert(p.stage=="drop" and p.count==6 and Stone.Work(h,s,p) and dropped.options.wholestack==true,
    "the whole stack goes down in one drop")
assert(dropped.validfn(dropped))
inv.slots={};carried.components.inventoryitem.owner=nil;ground[#ground+1]=carried
dropped.success();assert(dropped.wickerEffect)
for n=1,3 do
    p,s=plan()
    assert(p.stage=="mine" and p.entity==carried and p.limit==4-n and Stone.Work(h,s,p),"hit "..n.." lands on the same pile")
    h.actor:working({target=carried});carried.count=carried.count-1
    ground[#ground+1]=item(raw,1)
end
for n=1,3 do
    p,s=plan();assert(p.stage=="pickup" and p.entity.prefab==raw and Stone.Work(h,s,p))
    p.entity.valid=false;inv:put(item(raw,1))
end
p=plan();assert(p.stage=="store" and p.entity==carried,"the three left over go back in one pickup")
want=0
print("PASS one drop of a carried stack, three hits in place, leftovers stored")

-- Salt-box batch with native count-based work, including a partial hit on a stack.
local Pantry=require("wicker_stone_pantry")
local Storage=require("wicker_storage")
local salt=f.setup(100).chest
salt.prefab="saltbox"
salt.GetPosition=function() return homesite end
h.chest.GetPosition=salt.GetPosition
local c=salt.components.container
c.CanTakeItemInSlot=function(_,v) return v.prefab==raw end
inv.equipslots={}
h.stores,h.materialHome={salt,h.chest},homesite
local oldStock=h.eachStock
function h:eachStock(visit)
    oldStock(self,visit)
    for _,v in pairs(c.slots) do visit(v,false) end
end
local function fruit(n,quality)
    local v=f.ingredient(raw,n,quality)
    local stack=v.components.stackable
    stack.maxsize=40
    function stack:CanStackWith(other)return other.prefab==raw end
    function stack:RoomLeft()return self.maxsize-v.count end
    return v
end
TheWorld.components={wicker_survivor={}}
TheWorld.state={cycles=1,time=.1}
TUNING.TOTAL_DAY_TIME,TUNING.SEG_TIME,TUNING.STACK_SIZE_SMALLITEM=480,30,40
for i=#ground,1,-1 do ground[i]=nil end
inv.slots={}
h.chest.components.container.slots={}
want=20;pigDemand=0
local stored=fruit(11,.95)
local red=fruit(7,.16)
c:put(red);c:put(stored)
assert(Stone.BaitAvailable(red) and not Stone.BaitAvailable(stored) and not Stone.BaitAvailable(fruit(6,.35)))
local shells=item(whole,8)
ground[#ground+1]=shells
local spare=item(whole,8);h.chest.components.container:put(spare)
local function info() return Stone.Pantry(h,homesite) end
assert(info().usable==11 and info().fresh==11 and info().missing==0 and plan().stage=="store")
stored.count=10
p,s=plan();assert(p.stage=="mine" and p.limit==8 and p.batch and Stone.Work(h,s,p),"16 whole fruit: open half, 8, in one go")
local job=assert(TheWorld.components.wicker_survivor.stonePantry)
assert(job.maxShells==8 and job.sized)
local action={target=shells,action=ACTIONS.MINE,AddSuccessAction=function(self,fn) self.done=fn end}
h.actor.GetBufferedAction=function()return action end
h.actor:working({target=shells})
shells.count=4
local flesh=item(raw,2)
local stone=item("rocks",1)
local bud=item(seed,1)
ground[#ground+1]=flesh;ground[#ground+1]=stone;ground[#ground+1]=bud
action.done();action.done()
assert(job.opened==4 and job.produced==2 and job.rocks==1 and job.sprouts==1,"one settled partial hit, mixed actual outputs")
assert(plan().stage=="mine","finish the remaining four shells before picking up flesh, rocks or sprouts")
for _,v in ipairs({flesh,stone,bud}) do v.valid=false end
stored.count=12
local saved={}
for k,v in pairs(job) do assert(type(v)~="table");saved[k]=v end
TheWorld.components.wicker_survivor.stonePantry=saved
assert(info().active and info().missing==4,"restored active batch continues above its start threshold with four shells left")
inv:put(fruit(2,.94))
assert(plan().stage=="mine","collect a few results from the same prepared pile before opening the salt box")
inv.slots[1].count=6
assert(plan().stage=="mine","the batch opens its remaining four shells before the salt trip")
inv.slots[1].count=8
assert(plan().stage=="salt","deposit the entire remaining shortfall even when smaller than one stack")
inv.slots={}
c.busy=true
assert(info().missing==0 and plan().stage=="store","another player's open salt box prevents further mining")
c.busy=false
p,s=plan();assert(Stone.Work(h,s,p))
stored.count=20
assert(info().active and info().missing==4,"a salt box filled by a teammate does not cut the half-stock batch short")
TheWorld.components.wicker_survivor.stonePantry.opened=8
assert(not valid() and not info().active and info().missing==0,"the batch closes once its eight shells are open")
stored.count=10
assert(info().missing==0,"no immediate reopen after a finished batch")
TheWorld.state.time=.2
stored.count=10;local elsewhere=fruit(6,.91);h.chest.components.container:put(elsewhere)
p=plan();assert(p.stage=="move_raw" and p.count==6,"existing opened fruit goes into salt first, got "..tostring(p.stage).." "..tostring(p.count))
h.reserves[raw]=5;p=plan();assert(p.stage=="move_raw" and p.count==1,"new shared reservation protects existing stock")
h.reserves[raw]=0;h.chest.components.container.slots={}
local _,_,_,mixed=Pantry.Slot(c,fruit(1,.99));assert(mixed)
assert(Pantry.Slot(c,fruit(2,.99))==2,"fresh stack skips compatible red fruit in slot one")
local held=fruit(6,.91)
inv:put(held)
local actualTarget
function inv:GetActiveItem()return self.active end
function inv:TakeActiveItemFromCountOfSlot(slot,n)
    local v=assert(self.slots[slot])
    if n==v.count then self.slots[slot]=nil;self.active=v
    else v.count=v.count-n;self.active=fruit(n,v.components.perishable:GetPercent()) end
end
function c:AddAllOfActiveItemToSlot(slot)
    actualTarget=slot
    local dst=assert(self.slots[slot]);dst.count=dst.count+assert(inv.active).count;inv.active=nil
end
shells.valid=false -- the prepared whole pile disappeared during the interruption
p,s=plan();assert(p.stage=="salt" and Stone.Work(h,s,p) and stored.count==16 and actualTarget==2 and red.count==7)
shells.valid=true
assert(info().missing==0 and plan().stage=="store","naturally settled inventory above low-water mark stays intact")
c.slots={};c.GetNumSlots=function()return 1 end;c:put(red)
assert(info().room==0 and plan().stage=="store","red stack alone cannot take fresh fruit")
c.slots={};c:put(fruit(9,.93))
pigDemand=8;want=0
assert(plan().stage=="store","healthy salted food is never replenished to manufacture pig bait")
print("PASS salt-box 20/10 batch, native partial mixed hit, restart and stock races, available slots, protected ripe/stale stacks and pig-only demand")

-- Starting empty, existing supply joins the same load until the actual stack,
-- salt capacity or requested target is reached. A smaller partial is salvaged
-- if the next input becomes inaccessible or is reserved on the way.
h.target=function(_,id,default) return default end
pigDemand=0
TheWorld.components.wicker_survivor.stonePantry=nil
c.GetNumSlots=function()return 2 end
c.slots={};h.chest.components.container.slots={};inv.slots={}
shells.count=40
assert(info().target==40 and info().missing==40)
p=plan();assert(p.stage=="mine" and p.entity==shells and p.limit==20,"forty whole fruit: open half, twenty, hit where they lie")
h.chest.components.container:put(item(whole,60))
p,s=plan();assert(p.stage=="mine" and p.limit==40 and Stone.Work(h,s,p),"a hundred whole fruit: open at most forty")
assert(TheWorld.components.wicker_survivor.stonePantry.maxShells==40)
assert(Pantry.Budget(7)==4 and Pantry.Budget(30)==15 and Pantry.Budget(100)==40 and Pantry.Budget(100,5)==45 and Pantry.Budget(60,12)==30,
    "half the whole fruit, at most 40 plus flesh set aside for meals and werepig trades")
h.chest.components.container.slots={}
local large=fruit(21,.9);inv:put(large)
shells.count=8
assert(plan().stage=="mine","keep harvesting beyond six; twenty-one is below the native stack")
local resumed={}
for k,v in pairs(TheWorld.components.wicker_survivor.stonePantry) do resumed[k]=v end
TheWorld.components.wicker_survivor.stonePantry=resumed
assert(plan().stage=="mine","reload does not flush partly collected flesh")
shells.valid=false
local second=item(whole,16);h.chest.components.container:put(second)
assert(plan().stage=="fetch" and plan().count==16,"do not visit the salt box between source piles")
local canReceive=inv.CanAcceptCount
inv.CanAcceptCount=function(self,v,n) return v.prefab==whole and 0 or canReceive(self,v,n) end
assert(plan().stage=="salt","a full pack which fits flesh but cannot receive another whole stack delivers the partial")
inv.CanAcceptCount=canReceive
h.reserves[whole]=16
p,s=plan();assert(p.stage=="salt" and p.count==21,"reserve or disappearance of the last accessible shells sends a partial load home")
h.reserves[whole]=0
h.chest.components.container.slots={}
h.chest.components.container:put(fruit(30,.9))
p=plan();assert(p.stage=="move_raw" and p.count==19,"fill directly from existing stock using only remaining carrying capacity")
h.chest.components.container.slots={}
large.count=40;shells.valid=true
p=plan();assert(p.stage=="salt" and p.count==40 and not p.batch,"one real full stack goes to salt in a single transfer")
large.count=12;large.components.stackable.maxsize=12
assert(plan().stage=="salt" and plan().count==12,"a modded smaller native stack controls the trip")
large.components.stackable.maxsize=40;large.count=7;shells.count=1
local limited=fruit(33,.95)
c.slots={};c:put(limited);c.GetNumSlots=function()return 1 end
assert(plan().stage=="salt" and plan().count==7,"only seven units fit; do not open extra shells")
large.count=6
assert(plan().stage=="mine","one remaining achievable unit is mined before one final deposit")
c.slots={}
h.chest.components.container.slots={}
inv.slots={};shells.count=40
TheWorld.components.wicker_survivor.stonePantry={active=true,x=0,z=0,produced=12,opened=18,rocks=6,sprouts=0,allowance=22,maxShells=68}
assert(info().missing==40 and TheWorld.components.wicker_survivor.stonePantry.target==40,"a save from the old twenty-unit default takes its remaining budget from live stock")
local restored=TheWorld.components.wicker_survivor.stonePantry
assert(restored.produced==12 and restored.opened==18 and restored.allowance>=52)
inv:put(fruit(40,.97))
p,s=plan();assert(p.stage=="salt" and p.count==40 and Stone.Work(h,s,p))
assert(Storage.CountIn(c,raw)==40 and not inv:Has(raw,1) and not info().active,"one native transfer settled the full 40-unit target")
print("PASS default 40 flesh, one-stack native carrying, successive sources, fewer shell and salt-box trips, interruption, low source/capacity and restored legacy batches")


-- Normal storage has higher priority on a full pack even when an existing
-- stack accepts the next fruit. Exercise that actual planner and final RUMMAGE guard.
local Decision=require("wicker_decision")
inv.slots={};inv.GetNumSlots=function()return 2 end
inv.CanTakeItemInSlot=function()return true end
h.chest.components.container.CanTakeItemInSlot=function()return true end
c.slots={};shells.valid=false
local carry=fruit(9,.97)
local nextLoad=item(whole,15)
inv:put(carry);inv:put(nextLoad)
local known={[raw]=true,[whole]=true}
local function rankFull()
    local work=plan()
    local store=Storage.Plan(h,known)
    local result=Decision.Rank({home=homesite,speed=6,homeDistance=0,foodSeconds=900,
        resources=work,surplus=store~=nil,storage=store,full=true,capacityBlocked=true})
    return result[1].id,store
end
TheWorld.components.wicker_survivor.stonePantry=nil
h.delay=true
assert(Storage.Deposit(h,known) and h.later,"a real generic delivery is on its way")
local batch=Pantry.Start(h,homesite,info(),15)
assert(batch.active and plan().stage=="drop")
local choice,store=rankFull()
assert(choice=="resources" and not store,"a full pack neither returns freshly fetched shells nor unloads its nine flesh")
assert(not h.later() and carry.count==9 and inv:Has(whole,15),"a generic transfer already in flight must recheck the active source")
h.delay=false
inv.GetNumSlots=function()return 3 end
local spareRocks=item("rocks",2)
inv:put(spareRocks);known.rocks=true
choice,store=rankFull()
assert(choice=="resources" and store and store.item==spareRocks and store.stoneStaging,
    "an otherwise full pack postpones the rock-only detour while further flesh fits")
local incoming=item("healing_salve",1)
h.spaceFor=incoming
inv.CanAcceptCount=function(self,v,n)return v==incoming and 0 or canReceive(self,v,n) end
choice,store=rankFull()
assert(choice=="store" and store and store.makesRoom,"a particular missing slot releases cargo for genuine urgent stock")
h.spaceFor=nil;inv.CanAcceptCount=canReceive
h.reserves[whole]=15
assert(plan().stage=="salt" and Storage.Plan(h,known),"unavailable next input releases the partial load immediately")
h.reserves[whole]=0
print("PASS real full-pack scheduler, source shells, reserved next inputs, late RUMMAGE and actual blocked incoming slot")

local other=f.setup(100).chest
other.prefab="treasurechest";other.GetPosition=function()return homesite end
local currentStock=h.eachStock
h.stores[#h.stores+1]=other
function h:eachStock(visit)
    currentStock(self,visit)
    for _,v in pairs(other.components.container.slots) do visit(v,false) end
end
inv.slots={};inv:put(carry)
h.chest.components.container:put(item(whole,30))
local tiny=item(whole,1);local enough=item(whole,22)
other.components.container:put(tiny);other.components.container:put(enough)
local available=h.available
h.available=function(self,v) return v~=h.chest and available(self,v) end
TheWorld.components.wicker_survivor.stonePantry=nil -- a fresh batch sized from the 53 whole fruit
p,s=plan();assert(p.stage=="fetch" and p.entity==other and p.count==22)
h.fetch=function(self,id,n,valid,eligible)
    return id==whole and n==22 and valid() and eligible(enough) and not eligible(tiny)
end
assert(Stone.Work(h,s,p),"a temporarily unavailable first box or its tiny first slot cannot force a partial deposit or repeated small trips")
print("PASS alternate chest and counted withdrawal from a full-sized source slot")

-- Reproduce the real run in which both 33-use pickaxes were spent and there
-- was no flint for a new one. The productive batch stays open after a partial
-- delivery so newly available tool ingredients can resume the remaining work.
carry.count=37
local know=package.loaded.wicker_knowledge
know.FindTool=function()return nil end
know.Plan=function(_,name)assert(name=="pickaxe");return nil,"missing:flint" end
local job=TheWorld.components.wicker_survivor.stonePantry
job.opened,job.produced,job.rocks,job.sprouts=65,37,27,1
job.allowance,job.maxShells=42,68 -- three shells of the batch remain
p=plan();assert(p.stage=="salt" and p.count==37 and job.active,"salvage actual fruit when the last pick broke and no replacement exists")
know.Plan=function(_,name)assert(name=="pickaxe");return {kind="fetch",prefab="flint"} end
p=plan();assert(p.stage=="fetch" and p.count==3 and job.active,"a feasible native replacement keeps the batch working toward forty")
print("PASS actual 65 strikes and 37 flesh: exhausted tools release the partial; replacement recipe retains the load")

-- An unfinished salt-box batch with no shells left picks the ripe home bush
-- (a real stone-fruit product only) and goes on to open what it yielded.
ACTIONS.PICK={id="PICK"}
inv.slots={}
for _,v in ipairs(ground) do v.valid=false end
h.chest.components.container.slots={};other.components.container.slots={}
c.slots={};c.GetNumSlots=function()return 2 end
know.FindTool=function()return true end
TheWorld.components.wicker_survivor.stonePantry={active=true,target=40,x=0,z=0,produced=4,opened=6,rocks=2,sprouts=0,allowance=42,maxShells=130}
local bush=item("rock_avocado_bush",1)
bush.components.pickable={product=whole,ripe=true,CanBePicked=function(self)return self.ripe end}
ground[#ground+1]=bush
assert(info().active and info().missing>0)
p,s=plan();assert(p.stage=="pick" and p.entity==bush and p.batch,"ripe bush feeds the remaining batch")
local picking
function h:action(v,act,_,valid,settle,label)
    assert(v==bush and act==ACTIONS.PICK and label=="PICK_STONE_FRUIT_BUSH" and valid())
    picking={valid=valid,settle=settle};return true
end
assert(Stone.Work(h,s,p))
bush.components.pickable.ripe=false;inv:put(item(whole,3))
assert(picking.settle() and not picking.valid(),"three shells arrived and the bush is no longer pickable")
local follow=plan()
assert(follow.stage=="drop" and follow.batch and follow.count==3,"the picked shells are opened in the same batch")
assert(Stone.SessionContinues({site=p.stockSite},{subject=follow.stockSite}),"same stock site keeps the session")
assert(not Stone.SessionContinues({site=p.stockSite},nil),"no further stone step ends the session")
inv.slots={}
bush.components.pickable.ripe=true;bush.components.pickable.product=nil
assert(not plan() or plan().stage~="pick","a crumbled bush with no product is not a stone-fruit source")
bush.components.pickable.product=whole
TheWorld.components.wicker_survivor.stonePantry=nil
assert(not plan() or plan().stage~="pick","without an open batch the bush is left to ordinary harvesting")
print("PASS ripe bushes feed an open salt-box batch; a session continues while its stock site offers another step")

-- A winter pantry may run out of shells without a salt-box job.
TheWorld.state.isday=true
TUNING.CALORIES_SMALL=12.5
p,s=plan()
assert(p and p.stage=="pick" and p.larder and not p.batch,"pick the ripe bush for a depleted larder")
local litter=item(seed,1)
ground[#ground+1]=litter
bush.GetPosition=function()return Vector3(22,0,0) end
assert(plan().stage=="pick","a nearby sprout cannot displace food on the bush")
litter.valid=false
assert(Stone.Work(h,s,p) and picking.valid())
bush.components.pickable.product=nil
assert(not picking.valid() and (not plan() or plan().stage~="pick"),"the bush crumbled before the pick")
bush.components.pickable.product=whole
know.FindTool=function()return nil end
know.Plan=function()return nil end
assert(not plan() or plan().stage~="pick","do not count fruit she cannot crack")
