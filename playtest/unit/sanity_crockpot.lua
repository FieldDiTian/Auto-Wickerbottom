-- lua playtest/unit/sanity_crockpot.lua [unpacked DST scripts directory]
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local native=arg[1] or os.getenv("DST_SCRIPTS")
local cooking=require("cooking")
local function noop() end
local function yes() return true end
TUNING.HEALING_SMALL,TUNING.CALORIES_SMALL,TUNING.SANITY_MED,TUNING.PERISH_SLOW=3,12.5,15,7200
FOODTYPE.GOODIES="goodies"
TheWorld={components={wicker_survivor={}},state={isday=true,cycles=0,time=0}}
TUNING.TOTAL_DAY_TIME=480
Ents={}
local t=0
GetTime=function() return t end
local recipe={name="taffy",test=function(_,_,tags) return (tags.sweetener or 0)>=3 and not tags.meat end,
    foodtype="goodies",priority=10,hunger=25,health=-3,sanity=15,cooktime=2,perishtime=7200}
local function sourceFile(file)
    local fd=assert(io.open(native.."/"..file,"rb"))
    local body=fd:read("*a");fd:close();return body
end
local Stewer,Eater
if native then
    dofile(native.."/class.lua")
    -- The other meal stats are irrelevant for this four-slot inventory; load
    -- every ordinary crock-pot predicate and use the installed native matcher.
    local env=setmetatable({STRINGS={UI={COOKBOOK={}},WET_PREFIX={}},
        TUNING=setmetatable({},{__index=function(_,k) return TUNING[k] or 0 end})},{__index=_G})
    for _,id in ipairs({"preparedfoods","preparednonfoods"}) do
        package.loaded[id]=setfenv(assert(loadfile(native.."/"..id..".lua")),env)()
    end
    package.loaded.tuning=TUNING
    package.loaded["prefabs/oceanfishdef"]={fish={}}
    package.loaded.preparedfoods_warly,package.loaded.spicedfoods={},{}
    cooking=dofile(native.."/cooking.lua")
    package.loaded.cooking=cooking
    recipe=cooking.GetRecipe("cookpot","taffy")
    local actions=sourceFile("actions.lua")
    for _,name in ipairs({"COOK","HARVEST","EAT"}) do
        ACTIONS[name]={id=name}
        assert(loadstring(assert(actions:match("(ACTIONS%."..name.."%.fn = function%(act%).-\nend)[\r\n]+ACTIONS%."))))()
    end
    Stewer=dofile(native.."/components/stewer.lua")
    Eater=dofile(native.."/components/eater.lua")
else
    cooking.recipes.cookpot.taffy=recipe
-- Lower priority filler is legal but gives no sanity. Do not spend the honey
-- held back for another player to produce a second helping.
    f.recipe("filler",yes,25)
end
local Meals=require("wicker_meals")
local Kitchen=require("wicker_kitchen")
local h=f.setup(95)
local actor=h.actor
local c=actor.components
local inv=c.inventory
local pot=h.nearby[1]
h.nearby={pot}
Ents[pot.GUID]=pot
-- The scheduler observes the kitchen (and its cooking receipts) first.
local function work(house)
    Meals.Observe(house,{x=1,z=1})
    return Meals.Work(house)
end
local box,st=pot.components.container,pot.components.stewer
local steps={}
c.sanity={current=160,GetPercentWithPenalty=function(s)return s.current/250 end,GetMaxWithPenalty=function()return 250 end,
    DoDelta=function(s,n)s.current=s.current+n end}
c.health.currenthealth=125;c.health.GetMaxWithPenalty=function() return 125 end
c.health.DoDelta=function(s,n)s.currenthealth=s.currenthealth+n end
c.hunger.DoDelta=function(s,n)s.current=math.min(s.max,s.current+n) end
c.eater.preferseating={{types={"generic","goodies"}}}
c.eater.inst=actor;c.eater.DoFoodEffects=yes
c.eater.healthabsorption,c.eater.hungerabsorption,c.eater.sanityabsorption=1,1,1
actor.PushEvent=noop
h.bookSanityTarget=170.5
assert(not Meals.NeedsFood(actor) and Meals.NeedsFood(actor,h)=="sanity")
h.reserves.honey=1
for i=1,4 do inv:put(f.ingredient("honey",1,1)) end
inv:put(f.ingredient("berries",1,.84))
if not native then
    cooking.ingredients.honey.tags={sweetener=1}
    cooking.ingredients.berries.tags={fruit=.5}
    function cooking.CalculateRecipe(id,names)
        assert(#names==4)
        local actual=Kitchen.outcomes(id,names)
        assert(#actual==1,"actual pot must have a unique highest-priority recipe")
        return actual[1].name,actual[1].cooktime
    end
end
function SpawnPrefab(id)
    assert(id=="taffy")
    local v=f.ingredient(id,1,1)
    v.preparedfood=true
    v.components.perishable.SetPercent=function(_,value) v.fresh=value end
    v.components.perishable.StartPerishing=noop
    v.components.edible={healthvalue=recipe.health,sanityvalue=recipe.sanity,
        GetHealth=function()return recipe.health end,GetHunger=function()return recipe.hunger end,
        GetSanity=function()return recipe.sanity end,OnEaten=noop,HandleEatRemove=function()
            inv.slots[assert(inv:GetItemSlot(v))]=nil;v.valid=false
        end}
    return v
end
function inv:GiveItem(v) self:put(v) end
function inv:FindItem(fn) for _,v in pairs(self.slots) do if fn(v) then return v end end end
box.IsFull=function(b) return b.slots[1] and b.slots[2] and b.slots[3] and b.slots[4] end
box.Close=noop;box.DestroyContents=function(b) b.slots={} end
pot.DoTaskInTime=function(_,dt,callback,arg)
    return {Cancel=noop,fire=function() t=t+dt;callback(pot,arg) end}
end
local function contents()
    local ids={}
    for i=1,4 do ids[i]=assert(box:GetItemInSlot(i)).prefab end
    table.sort(ids);assert(table.concat(ids,",")=="berries,honey,honey,honey")
    return ids
end
if native then
    st.inst=pot
    for _,name in ipairs({"StartCooking","IsCooking","IsDone","GetTimeToCook","GetTimeToSpoil","CanCook","Harvest"}) do st[name]=Stewer[name] end
    c.eater.Eat=Eater.Eat
else
    function st:StartCooking()
        self.product=cooking.CalculateRecipe(pot.prefab,contents());self.phase="cooking";box:DestroyContents()
        self.task=pot:DoTaskInTime(10,function() self.phase="done" end)
    end
    function st:Harvest(doer)
        assert(self:IsDone());doer.components.inventory:GiveItem(SpawnPrefab(self.product))
        self.product,self.phase=nil,nil;return true
    end
    function c.eater:Eat(v)
        local e=v.components.edible
        c.health:DoDelta(e:GetHealth(actor));c.hunger:DoDelta(e:GetHunger(actor));c.sanity:DoDelta(e:GetSanity(actor))
        e:HandleEatRemove();return true
    end
end
function BufferedAction(doer,target,a)
    assert(doer==actor and a==ACTIONS.COOK and target==pot)
    return {Do=function()
        contents()
        steps[#steps+1]="COOK"
        if native then return a.fn({doer=doer,target=target}) end
        st:StartCooking(doer);return true
    end}
end
function h:action(target,a,_,valid,settled)
    assert(a==ACTIONS.HARVEST and valid())
    steps[#steps+1]="HARVEST"
    local ok=native and a.fn({doer=actor,target=target}) or not native and st:Harvest(actor)
    return ok and settled()~=false
end
c.playeractionpicker={GetInventoryActions=function(_,v) return {{action=ACTIONS.EAT,invobject=v,
    AddFailAction=noop,AddSuccessAction=function(a,fn)a.success=fn end}} end}
h.findAction=function(rows,act) return rows[1].action==act and rows[1] end
local eat
h.submit=function(a) eat=a end

-- The human reserves another honey while Wickerbottom approaches the pot.
h.delay=true
assert(work(h));h.reserves.honey=2
assert(not h.later() and box:IsEmpty() and inv:Has("honey",4) and #steps==0)
h.reserves.honey=1;h.delay=false
assert(work(h) and st:IsCooking() and st.product=="taffy" and not inv:Has("taffy",1))
assert(select(2,inv:Has("honey",1))==1 and not inv:Has("berries",1))
local ok,why=work(h)
assert(not ok and why=="meal cooking" and #steps==1)
st.task.fire()
assert(st:IsDone() and work(h) and inv:Has("taffy",1))
assert(work(h) and eat and eat.wickerStep=="EAT_SANITY_FOOD" and eat.validfn())
h.bookSanityTarget=nil;assert(not eat.validfn(),"cancel the meal when this book becomes unnecessary")
h.bookSanityTarget=170.5
assert(eat.validfn())
steps[#steps+1]="EAT"
assert(native and ACTIONS.EAT.fn({doer=actor,invobject=eat.invobject}) or not native and c.eater:Eat(eat.invobject))
eat.success()
assert(eat.wickerEffect and c.sanity.current==175 and c.health.currenthealth==122 and not inv:Has("taffy",1))
assert(not Meals.NeedsFood(actor,h) and select(2,inv:Has("honey",1))==1)
assert(table.concat(steps,"/")=="COOK/HARVEST/EAT")
print("PASS 3 honey + 1 berry -> taffy -> sanity 160 to 175, health 125 to 122; one reserved honey retained"..
    (native and " (installed recipe, COOK/HARVEST/EAT, stewer, eater)" or ""))
