-- lua playtest/unit/campfire_meals.lua [unpacked DST scripts directory]
-- The optional directory runs the installed COOK action and both native
-- components on the fixture inventory as well as the planner and EAT checks.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
local function now() return 0 end
GetTime=now
local inv={items={}}
local h,actor,raw,fire,room,pending,lit,reach,spawned
local reserves={}
ACTIONS={COOK={id="COOK"},EAT={id="EAT"}}
FOODTYPE={VEGGIE="VEGGIE",MEAT="MEAT"}
TUNING={PERISH_FRESH=.5,PERISH_STALE=.2,HEALING_TINY=1,HEALING_SMALL=3,CALORIES_SMALL=12.5,CALORIES_MED=25,SANITY_MED=15,PERISH_MED=4800}
VEGGIES={berries={cooked_health=1,cooked_hunger=12.5,cooked_perishtime=120}}
TheWorld={state={isday=true}}
local queryCount=0
TheSim={FindEntities=function(_,x,_,z,r,tags)
    assert(tags[1]=="cooker");queryCount=queryCount+1;return {fire}
end}
local native=arg[1] or os.getenv("DST_SCRIPTS")
local Cooker,Cookable
if native then
    dofile(native.."/class.lua")
    Cooker=dofile(native.."/components/cooker.lua")
    Cookable=dofile(native.."/components/cookable.lua")
    local fp=assert(io.open(native.."/actions.lua","rb"));local src=fp:read("*a");fp:close()
    local body=assert(src:match("(ACTIONS%.COOK%.fn = function%(act%).-\nend)[\r\n]+ACTIONS%."))
    assert(loadstring(body))()
    ProfileStatsAdd=function() end
end
package.loaded.cooking={}
package.loaded.wicker_kitchen={fresh=function(v) return v.components.perishable:GetPercent() end,Eating=function() end}
package.loaded.wicker_dark={SafeApproach=function() return reach end}
package.loaded.wicker_perish={PerishRate=function()return 1 end}
local Meals=require("wicker_meals")
local Roast=require("wicker_roasting")
local Vec={}
Vec.__index=Vec
local function pos(x) return setmetatable({x=x,y=0,z=0},Vec) end
function Vec:Dist(q) return math.abs(self.x-q.x) end
function Vec:Get() return self.x,0,0 end
function Vec.__add(a,b) return pos(a.x+b.x) end
function Vec.__sub(a,b) return pos(a.x-b.x) end
function Vec.__mul(a,n) return pos(a.x*n) end
local seq=0
local function food(name,product,gain,sanity,fresh,n)
    seq=seq+1
    local v={GUID=seq,prefab=name,components={},pos=pos(0),IsValid=function(self)return not self.gone end,
        HasTag=no,AddTag=function() end,Remove=function(self)self.gone=true end}
    v.Transform={SetPosition=function() end}
    local c=v.components
    c.inventoryitem={owner=actor,GetGrandOwner=function(ii) return ii.owner end}
    c.edible={GetHunger=function() return gain end,GetHealth=now,GetSanity=function()return sanity end}
    c.perishable={fresh=fresh,GetPercent=function(p)return p.fresh end,SetPercent=function(p,f)p.fresh=f end}
    c.stackable={num=n or 1,StackSize=function(st)return st.num end}
    if product then c.cookable=Cookable and Cookable(v) or {};c.cookable.product=product end
    return v
end
function SpawnPrefab(id)
    spawned=food(id,nil,id=="cookedmeat" and 25 or 12.5,0,1)
    if id=="green_cap_cooked" then
        spawned.components.edible={GetHealth=function() return -1 end,GetHunger=now,GetSanity=function() return 15 end}
    end
    return spawned
end
function inv:Has(id,n)
    local count=0
    for _,item in ipairs(self.items) do if item:IsValid() and item.prefab==id then count=count+item.components.stackable.num end end
    return count>=n,count
end
function inv:FindItem(fn)
    for _,item in ipairs(self.items) do if item:IsValid() and fn(item) then return item end end
end
function inv:RemoveItem(item)
    assert(item.components.stackable.num==1)
    item.components.inventoryitem.owner=nil
    return item
end
function inv:GiveItem(item)
    item.components.inventoryitem.owner=actor
    table.insert(self.items,item)
end
local function reset()
    h,actor,pending,room,lit,reach,spawned,reserves={},nil,nil,true,true,true,nil,{}
    inv.items={}
    actor={components={inventory=inv,locomotor={GetRunSpeed=function()return 5 end}},GetPosition=function()return pos(0) end,HasTag=no}
    actor.components.health={currenthealth=120,GetPercentWithPenalty=yes,GetMaxWithPenalty=function()return 120 end}
    actor.components.health.GetPercentWithPenalty=function()return 1 end
    actor.components.sanity={GetPercentWithPenalty=function()return 1 end}
    actor.components.hunger={current=35,max=100,GetPercent=function(s)return s.current/s.max end,
        burnrate=1,hungerrate=.2,burnratemodifiers={Get=function()return 1 end},hurtrate=1}
    actor.components.eater={preferseating={FOODTYPE.VEGGIE,FOODTYPE.MEAT},PrefersToEat=yes}
    actor.components.playeractionpicker={GetInventoryActions=function(_,v)return {{action=ACTIONS.EAT,item=v,AddFailAction=function()end,
        AddSuccessAction=function(a,fn) a.success=fn end}} end}
    fire={GUID=17,prefab="campfire",components={},IsValid=yes,GetPosition=function()return pos(7)end,
        HasTag=function(_,t)return t=="campfire" end,AddTag=function()end}
    fire.components.fueled={currentfuel=50,rate=1,consuming=true,IsEmpty=function(s)return s.currentfuel<=0 end,
        rate_modifiers={Get=function()return 1 end}}
    fire.components.burnable={IsBurning=function()return lit end}
    fire.components.cooker=Cooker and Cooker(fire) or {CanCook=yes}
    h.actor=actor
    h.available=yes
    function h:reserved(id)return reserves[id] or 0 end
    function h:canReceive()return room end
    function h:eachStock(fn)for _,x in ipairs(inv.items)do if x:IsValid() then fn(x,true)end end end
    function h:action(t,action,x,valid,confirm,step)
        assert(t==fire and action==ACTIONS.COOK and x)
        if not valid() then return false end
        pending={action=action,item=x,valid=valid,confirm=confirm,step=step}
        return true
    end
    h.findAction=function(list,id)assert(list[1].action==id);return list[1] end
    h.submit=function(a)pending=a end
end
reset()
assert(Roast.SourceSignal(h)=="" and queryCount==0)
local young=food("berries","berries_cooked",9,0,.9)
raw=food("berries","berries_cooked",6,0,.4)
inv.items={young,raw}
assert(Roast.SourceSignal(h)=="17")
assert(Meals.EatWithoutHome(h) and pending.item==raw and pending.step=="ROAST_FOOD")
lit=false
assert(not pending.valid() and Roast.SourceSignal(h)=="","fire extinguished en route")
lit=true;reach=false
assert(not pending.valid(),"route interrupted before cooking")
reach=true;reserves.berries=2
assert(not pending.valid(),"last raw ingredients now reserved")
reserves={}
assert(pending.valid())
if native then
    assert(ACTIONS.COOK.fn({target=fire,doer=actor,invobject=raw}))
    assert(math.abs(spawned.components.perishable:GetPercent()-.7)<.001,"native roasting refreshes this ingredient")
else
    raw:Remove();inv:GiveItem(SpawnPrefab("berries_cooked"))
end
assert(pending.confirm(),"raw debit and merged or received product must both be visible")
assert(Meals.EatWithoutHome(h) and pending.action==ACTIONS.EAT and pending.item==spawned and pending.validfn(),
    "cooked food is already available, do not roast a second piece")
actor.components.hunger.current=99
assert(not pending.validfn(),"do not eat if the deficit clears before the EAT frame")

reset()
raw=food("meat","cookedmeat",25,-10,.6)
inv.items={raw}
assert(Roast.CanGather(h,raw),"roastable ground meat with an existing safe cooker is a food source")
assert(Meals.EatWithoutHome(h) and pending.action==ACTIONS.COOK)
reach=false
assert(not Roast.CanGather(h,raw) and not Meals.EatWithoutHome(h),"no raw-meat meal or unsafe cooker detour")
reach=true
raw.components.perishable.perishremainingtime=.5
assert(not Meals.EatWithoutHome(h),"raw meat would already be rot when she arrives")
raw.components.perishable.perishremainingtime=80
fire.components.fueled.currentfuel=.2
assert(not Meals.EatWithoutHome(h),"fire burns out before a roast can finish")
fire.components.fueled.currentfuel=50
reserves.cookedmeat=1
assert(not Meals.EatWithoutHome(h),"would only produce a reserved portion")
reserves={}
raw.components.stackable.num=2
room=false
assert(not Meals.EatWithoutHome(h),"do not cook a multi-stack into a full pack")
room=true
assert(Meals.EatWithoutHome(h) and not pending.confirm(),"an action without observed inventory changes did not settle")
raw:Remove();inv:GiveItem(food("monstermeat","cookedmonstermeat",18,-15,.8))
assert(not Meals.EatWithoutHome(h),"cooked monster meat still harms Wickerbottom")

reset()
raw=food("berries","berries_cooked",9,0,.7)
inv.items={raw}
actor.components.hunger.current=.01
assert(Meals.EatWithoutHome(h) and pending.action==ACTIONS.EAT,"eat available safe food now when starving")

reset()
actor.components.hunger.current=99
local sanity={current=150,GetMaxWithPenalty=function() return 250 end,GetPercentWithPenalty=function(stat) return stat.current/250 end}
actor.components.sanity=sanity
h.bookSanityTarget=170.5
raw=food("green_cap","green_cap_cooked",12.5,-50,.75)
inv.items={raw}
assert(not Meals.SanityFood(actor,raw) and not Meals.SafeFood(actor,raw))
assert(Meals.NeedsFood(actor)==nil and Meals.NeedsFood(actor,h)=="sanity")
assert(Meals.EatWithoutHome(h) and pending.action==ACTIONS.COOK and pending.item==raw)
h.bookSanityTarget=nil;assert(not pending.valid(),"the book no longer helps any targets")
h.bookSanityTarget=170.5;reserves.green_cap=1;assert(not pending.valid())
reserves={};assert(pending.valid())
if native then assert(ACTIONS.COOK.fn({target=fire,doer=actor,invobject=raw}))
else raw:Remove();inv:GiveItem(SpawnPrefab("green_cap_cooked")) end
assert(pending.confirm() and not Meals.SafeFood(actor,spawned) and Meals.SanityFood(actor,spawned))
assert(Meals.EatWithoutHome(h) and pending.item==spawned and pending.wickerStep=="EAT_SANITY_FOOD")
actor.components.health.currenthealth=78;assert(not pending.validfn(),"one HP cost would cross recovery threshold")
actor.components.health.currenthealth=120;assert(pending.validfn())
pending.success();assert(not pending.wickerEffect,"a success callback alone gives no sanity receipt")
sanity.current=165;actor.components.health.currenthealth=119;spawned:Remove();pending.success()
assert(pending.wickerEffect and Meals.NeedsFood(actor,h)=="sanity","a book can need more than one real serving")
assert(Meals.PredictedGain(actor,{sanity=15,health=-3,hunger=25,foodtype=FOODTYPE.VEGGIE},"sanity",1)==15)
assert(not Meals.PredictedGain(actor,{sanity=15,health=-3,hunger=25,foodtype=FOODTYPE.VEGGIE},"hunger",1))
h.bookSanityTarget=nil;assert(not Meals.NeedsFood(actor,h))
do
    local meal=food("meatballs",nil,62.5,5,1)
    inv.items={meal}
    sanity.current=130
    local belly=actor.components.hunger
    belly.current=belly.max-49
    assert(Meals.SanityFood(actor,meal,h) and Meals.EatWithoutHome(h) and pending.validfn())
    belly.current=belly.max-.5
    assert(not pending.validfn() and not Meals.SanityFood(actor,meal,h),"full since planning the meal")
    assert(Meals.SanityFood(actor,meal),"safe for a raid snack")
    assert(Meals.SanityFood(actor,food("jerky",nil,25,15,1),h),"a substantial sanity recovery still counts")
    h.bookSanityTarget=135
    assert(Meals.SanityFood(actor,meal,h))
    sanity.current=135
    assert(not Meals.SanityFood(actor,meal,h),"book cost already covered")
    h.bookSanityTarget=nil
    sanity.current=50
    assert(Meals.SanityFood(actor,meal,h),"emergency")
end
print(native and "PASS field meals with installed native COOK and cookable/cooker" or "PASS field meals and interrupted fire cooking")

reset()
actor.components.hunger.current=1
actor.components.sanity.current,actor.components.sanity.max=80,250
raw=food("green_cap","green_cap_cooked",12.5,-50,.9)
inv:GiveItem(raw)
package.loaded.wicker_rations={EatCarried=no,Saved=no}
assert(Meals.PackMeal(h,true) and not pending,"inspect the carried serving without submitting an action")
assert(Meals.EatCarriedInDanger(h) and pending.item==raw and pending.validfn(),
    "eat a carried green cap when starvation is imminent during a retreat")
actor.components.hunger.current=actor.components.hunger.max*.10
assert(not Meals.EmergencyFood(actor,raw) and not Meals.EmergencyFood(actor,raw,true)
    and Meals.EmergencyFood(actor,raw,"night_reserve"),"carry a last resort without eating it early")
actor.components.hunger.current=1
reserves.green_cap=1
assert(not Meals.PackMeal(h,true),"a reserved serving must not defer gathering")
assert(not pending.validfn(),"honor a newly reserved serving before the native bite")
-- E05: raw monster meat is cooked at a fire in reach before she is hungry
-- enough to eat it raw: 3 health instead of 20 for the same hunger.
reset()
local function monster(health)
    local v=food("monstermeat","cookedmonstermeat",18.75,-15,1)
    v.components.edible.GetHealth=function() return health end
    return v
end
local meat=monster(-20)
inv.items={meat}
assert(Roast.Lessen(h) and pending.item==meat and pending.step=="ROAST_HARSH_FOOD","raw monster meat goes to the fire first")
assert(pending.valid(),"the fire and the meat are rechecked at the fire")
local cooked=food("cookedmonstermeat",nil,18.75,-10,1)
assert(not pending.confirm(),"no receipt until the pack shows the cooked meat")
meat.gone=true;inv.items={cooked}
assert(pending.confirm(),"the receipt is the cooked meat in the pack")
pending=nil
assert(not Roast.Lessen(h) and not pending,"cooked meat is not cooked again")
inv.items={food("berries","berries_cooked",9,0,.9)}
assert(not Roast.Lessen(h),"harmless food is left to the ordinary roast")
inv.items={monster(-20)}
lit=false
assert(not Roast.Lessen(h),"no lit fire: nothing to do")
lit=true
actor.components.hunger.current=.5
assert(not Roast.Lessen(h),"starving within the walk to the fire: eat now, not later")
-- The meal worker tries it ahead of the emergency bite.
actor.components.hunger.current=20
pending=nil
assert(Meals.Work(h)==true and pending and pending.step=="ROAST_HARSH_FOOD","the meal worker cooks it before the emergency bite")
inv.items={monster(-20),food("berries","berries_cooked",9,0,.9)}
pending=nil
Meals.Work(h)
assert(not pending or pending.step~="ROAST_HARSH_FOOD","starving with harmless food in the pack, she eats first")
-- Not starving: the fire burns at night, so that is when it is cooked.
actor.components.hunger.current=.6*actor.components.hunger.max
pending=nil
assert(Meals.Work(h)==true and pending and pending.step=="ROAST_HARSH_FOOD",
    "by a burning fire the meat is cooked long before she must eat it")
lit=false;pending=nil
Meals.Work(h)
assert(not pending or pending.step~="ROAST_HARSH_FOOD","no fire, no cooking")
lit=true
print("PASS raw monster meat is cooked before it is eaten")

-- Raw game can remain in a full resident's pack through several nights.
reset()
raw=food("meat","cookedmeat",25,-10,.9)
inv.items={raw}
actor.components.hunger.current=100
assert(not Roast.Reserve(h),"a full pantry cannot source a processing action")
h.strategyAgenda={pantry=225}
h.pantryMemo={at=0,total=0}
local plan=assert(Roast.Reserve(h),"use the fire while available, before the next meal")
assert(plan.item==raw and Roast.Lessen(h,plan) and pending.item==raw and pending.valid())
lit=false
assert(not pending.valid() and not Roast.Reserve(h))
lit=true;reserves.meat=1
assert(not pending.valid() and not Roast.Reserve(h))
reserves.meat=0;h.pantryMemo.total=225
assert(not pending.valid())
h.pantryMemo.total=0
assert(pending.valid() and not pending.confirm())
if native then assert(ACTIONS.COOK.fn({target=fire,doer=actor,invobject=raw}))
else raw:Remove();inv:GiveItem(SpawnPrefab("cookedmeat")) end
assert(pending.confirm() and Meals.SafeFood(actor,spawned))
assert(not Roast.Reserve(h),"do not cook the same serving twice")

-- home_chilled_roast. A vegetable that cannot be eaten raw is in a salt box.
reset()
VEGGIES.potato={cooked_health=20,cooked_hunger=25,cooked_perishtime=600}
raw=food("potato","potato_cooked",12.5,0,.8)
raw.components.edible.GetHealth=function()return -3 end
local box={GUID=53,prefab="saltbox",IsValid=yes,GetPosition=function()return pos(3) end,components={}}
local store={GetItemSlot=function(_,v)return v==raw and v.components.inventoryitem.owner==box and 1 end,
    IsOpenedBy=yes,IsOpenedByOthers=no}
box.components.container=store
raw.components.inventoryitem.owner=box
function store:MoveItemFromCountOfSlot(slot,who,n)
    assert(slot==1 and who==actor and n==1)
    inv:GiveItem(raw)
end
function inv:CanAcceptCount(_,n)return room and n or 0 end
local each=h.eachStock
function h:eachStock(fn)
    each(self,fn)
    if store:GetItemSlot(raw) then fn(raw,false) end
end
package.loaded.wicker_kitchen.Withdrawal=function() end
function h:atContainer(src,move,valid,label)
    assert(src==box and label=="WITHDRAW_potato" and valid())
    pending={valid=valid,move=move}
    return true
end
h.context={world={},speed=5}
local function options()
    local choices={}
    Roast.Work(h,"hunger",40,nil,choices)
    return choices
end
assert(not Meals.SafeFood(actor,raw))
local choice=assert(options()[1],"stored potato must compete as a cooked serving")
assert(choice.item==raw and choice.fire==fire and choice.source=="fetch" and choice.gain==25)
room=false;assert(#options()==0);room=true
reach=false;assert(#options()==0);reach=true
fire.components.fueled.currentfuel=.1;assert(#options()==0);fire.components.fueled.currentfuel=50
assert(Roast.Work(h,"hunger",40,choice))
reserves.potato=1;assert(not pending.valid() and not pending.move());reserves.potato=0
lit=false;assert(not pending.valid());lit=true
actor.components.hunger.current=99;assert(not pending.valid());actor.components.hunger.current=35
assert(pending.valid() and pending.move() and not pending.valid())
assert(not Roast.Work(h,"hunger",40,choice),"a stale fetch cannot debit the box twice")
local held=assert(options()[1])
assert(not held.source and Roast.Work(h,"hunger",40,held) and pending.valid())
if native then assert(ACTIONS.COOK.fn({target=fire,doer=actor,invobject=raw}))
else raw:Remove();inv:GiveItem(SpawnPrefab("potato_cooked")) end
assert(pending.confirm())
print("PASS home_chilled_roast checks slot, reservations, light, heat, hunger and actual cooked yield")
