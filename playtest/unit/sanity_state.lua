-- lua playtest/unit/sanity_state.lua (no DST process).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function yes() return true end
local function no() return false end
TUNING={SEG_TIME=30,SANITY_DAPPERNESS=1,DAPPERNESS_TINY=.015,DAPPERNESS_MED=.1,HEALING_TINY=1,HEALING_SMALL=3}
ACTIONS={PICK={},EQUIP={}}
EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"}
local point={}; point.__index=point
local function p(x,z) return setmetatable({x=x,y=0,z=z or 0},point) end
function point:Get() return self.x,0,self.z end
function point.__sub(a,b) return p(a.x-b.x,a.z-b.z) end
function point.__add(a,b) return p(a.x+b.x,a.z+b.z) end
function point.__mul(a,n) return p(a.x*n,a.z*n) end
function point:Dist(b) return math.sqrt((self.x-b.x)^2+(self.z-b.z)^2) end
local warned=false
TheWorld={components={hounded={GetWarning=function() return warned end,GetAttacking=no}},
    state={isday=true},Map={IsAboveGroundAtPoint=yes,IsPointNearHole=no},Pathfinder={IsClear=yes}}
local entities,items={},{}
local function entity(name,x,tags)
    local v={prefab=name,pt=p(x),tags=tags or {},components={},live=true}
    function v:IsValid() return self.live end
    function v:GetPosition() return self.pt end
    function v:HasTag(tag) return self.tags[tag] end
    function v:GetDistanceSqToInst(other) return self.pt:Dist(other.pt)^2 end
    entities[#entities+1]=v
    return v
end
TheSim={GetLightAtPoint=function() return 1 end,FindEntities=function(_,x,_,z,r,tags,omit,one)
    local found={}
    for _,v in ipairs(entities) do
        local accept=v.live and v.pt:Dist(p(x,z))<=r
        for _,tag in ipairs(tags or {}) do if not v:HasTag(tag) then accept=false end end
        for _,tag in ipairs(omit or {}) do if v:HasTag(tag) then accept=false end end
        if one then
            local any=false
            for _,tag in ipairs(one) do any=any or v:HasTag(tag) end
            accept=accept and any
        end
        if accept then found[#found+1]=v end
    end
    return found
end}
local actor=entity("wickerbottom",0,{})
local inv={equipslots={},CanAcceptCount=function() return 1 end,IsFull=no}
function inv:GetEquippedItem(slot) return self.equipslots[slot] end
function inv:GetOverflowContainer() end
function inv:FindItem(predicate)
    for _,v in ipairs(items) do if v.held and predicate(v) then return v end end
end
function inv:Has(name,n)
    local count=0
    for _,v in ipairs(items) do if v.held and v.prefab==name then count=count+(v.units or 1) end end
    return count>=n,count
end
local stat={current=50,max=100,rate=0,rate_modifier=1,dapperness_mult=1,IsLunacyMode=no}
function stat:GetMaxWithPenalty() return self.max end
function stat:GetPercentWithPenalty() return self.current/self.max end
actor.components={sanity=stat,inventory=inv,locomotor={},hunger={GetPercent=function() return .9 end},
    health={currenthealth=125,GetMaxWithPenalty=function() return 125 end,GetPercentWithPenalty=function() return 1 end},eater={},
    builder={HasIngredients=function() return inv:Has("petals",12) end},
    combat={IsAlly=no}}
local action
actor.components.playeractionpicker={GetInventoryActions=function(_,item)
    local a={item=item,AddSuccessAction=function(self,fn) self.succeed=fn end}
    return {a}
end}
local house={actor=actor,keep={},available=yes,findAction=function(list) return list[1] end,submit=function(a) action=a end}
function house:eachStock(fn) for _,v in ipairs(items) do fn(v,v.held) end end
function house:counts()
    local counts={}
    self:eachStock(function(v) counts[v.prefab]=(counts[v.prefab] or 0)+(v.units or 1) end)
    return counts
end
function house:held(name) return inv:FindItem(function(v) return v.prefab==name end) end
function house:reserved(name) return self.keep[name] or 0 end
function house:action(v,wanted,_,valid,settled,label)
    assert(valid())
    action={item=v,action=wanted,validfn=valid,settled=settled,label=label}
    return true
end
local function flower(name,x,thorny)
    local v=entity(name,x,{flower=true,thorny=thorny})
    v.components.pickable={product="petals",caninteractwith=true,CanBePicked=yes}
    return v
end
local function supply(name,owner)
    local v=entity(name,0)
    v.held=owner==actor
    v.components.inventoryitem={owner=owner,GetGrandOwner=function(self) return self.owner end}
    items[#items+1]=v
    return v
end
local function clothes(name,slot,amount,owner)
    local v=supply(name,owner)
    v.components.equippable={equipslot=slot,IsRestricted=no,GetDapperness=function() return amount end}
    return v
end
function GetValidRecipe(name) return name=="flowerhat" and {name=name} end
local craftGuard
package.loaded.wicker_knowledge={Plan=function(h,name,hand,stored)
    assert(stored)
    if name=="flowerhat" and (h:counts().petals or 0)-h:reserved("petals")>=12 then return {kind="craft"} end
    if name=="tophat" and not hand and (h:counts().silk or 0)-h:reserved("silk")>=6 then return {kind="fetch"} end
end,Craft=function(h,name,hand,valid,stored)
    assert(stored and valid())
    craftGuard=valid
    return true
end}
package.loaded.wicker_food_policy={SanityFood=function(_,v) return v.components.edible and v.components.edible:GetSanity(actor)>0 end}
local S=require("wicker_survival")
local function observe() return S.ObserveSanity(house,{}) end
local garden=flower("flower",1); garden.planted=true
flower("flower",2,true)
flower("flower_evil",3)
flower("flower",-5)
entity("beebox",-31,{beebox=true})
local blossom=flower("flower",6)
do
    local fire=require("wicker_flingomatic")
    local original=fire.WildfireReturn
    fire.WildfireReturn=function(h,home,goal,from)
        return from and goal.x==blossom:GetPosition().x
    end
    assert(not S.ObserveSanity(house,{home=p(0)}),"skip a wildflower beyond an exposed animal")
    fire.WildfireReturn=original
end
local card=observe()
assert(card.kind=="pick" and card.entity==blossom and card.preferred)
assert(S.RecoverSanity(house,{},card) and action.label=="PICK_SANITY_FLOWER" and action.validfn())
warned=true
assert(not action.validfn() and not observe())
warned=false
-- A teammate picked the flower during approach. No personal gain to confirm.
blossom.live=false; assert(not action.settled())
blossom.live=true; stat.current=48
assert(action.validfn()); blossom.live=false; stat.current=53
assert(action.settled(),"confirm actual sanity relative to the instant of picking")
-- Fifteen planted flowers in reach, and she died to the shadows.
assert(not observe(),"a planted flower is left alone")
local calm=stat.current;stat.current=(stat.max or 250)*.1
card=observe();assert(card and card.entity==garden,"until her mind is about to go")
assert(S.RecoverSanity(house,{},card) and action.validfn())
TheWorld.state.israining=true
assert(observe() and action.validfn(),"and then in the rain as well")
stat.current=calm;assert(not observe(),"otherwise she waits for the sun")
TheWorld.state.israining=false
blossom.live=true
TheWorld.Pathfinder.IsClear=no; assert(not observe()); TheWorld.Pathfinder.IsClear=yes
TheWorld.state.isday=false; assert(not observe()); TheWorld.state.isday=true
inv.IsFull=yes; assert(not observe()); inv.IsFull=no
local petals=supply("petals",actor); petals.units=12
house.keep.petals=1; assert(observe().kind=="pick")
house.keep.petals=0
function house:craft(name) return name=="flowerhat" end
card=observe(); assert(card.kind=="craft" and S.RecoverSanity(house,{},card))
local box=entity("treasurechest",2); box.components.container={IsOpenedByOthers=no}
do
    local state,season,t,moist=TheWorld.state,SEASONS,actor.components.temperature,actor.components.moisture
    SEASONS={WINTER="winter"}
    TheWorld.state={isspring=true,seasonprogress=.8,isday=true,temperature=30}
    actor.components.temperature={GetCurrent=function() return 23 end,rate=-.2}
    actor.components.moisture={GetMoisturePercent=function() return 1 end}
    local worn=clothes("winterhat","head",-.05,actor)
    worn.components.insulator={IsType=yes,GetInsulation=function() return 120 end}
    inv.equipslots.head=worn
    local flowers=clothes("flowerhat","head",.015,actor)
    local plan=observe()
    assert(not plan or plan.entity~=flowers,"soaked and cold, keep insulation even after the loss rate slows")
    actor.components.moisture.GetMoisturePercent=function() return .29 end
    assert(observe().entity==flowers,"once dry the garland can replace a draining hat")
    inv.equipslots.head=nil
    table.remove(items);table.remove(items)
    TheWorld.state,SEASONS,actor.components.temperature,actor.components.moisture=state,season,t,moist
end
do
    local state,season,t=TheWorld.state,SEASONS,actor.components.temperature
    SEASONS={WINTER="winter"}
    TheWorld.state={isspring=true,seasonprogress=.1,isday=true}
    actor.components.temperature={GetCurrent=function() return 39 end,rate=0}
    local worn=clothes("sweatervest","body",-.05,actor)
    worn.components.insulator={IsType=yes}
    inv.equipslots.body=worn
    local dry=clothes("sweatervest","body",.1,box)
    local plan=observe()
    assert(not plan or plan.entity~=dry,"do not fetch a vest that cannot be worn or kept")
    TheWorld.state.isday,TheWorld.state.isdusk=false,true
    assert(observe().entity==dry,"swap a wet vest once warm by the fire")
    inv.equipslots.body=nil
    table.remove(items);table.remove(items)
    TheWorld.state,SEASONS,actor.components.temperature=state,season,t
end
do
    local calm=require("wicker_sanity")
    local saved=stat.current
    stat.current=72
    local suit=clothes("armorwood","body",0,actor)
    suit.components.armor={}
    inv.equipslots.body=suit
    local vest=clothes("sweatervest","body",.1,actor)
    local wet=clothes("sweatervest","body",-.05,actor)
    assert(not calm.KeepGarment(house,vest),"keep armor on the road")
    house.materialHome=actor:GetPosition()
    assert(calm.KeepGarment(house,vest) and not calm.KeepGarment(house,wet),"save the dry vest after a fight")
    local swap=observe()
    assert(swap and swap.entity==vest and S.RecoverSanity(house,{},swap) and action.validfn())
    warned=true
    assert(not action.validfn(),"hound alarm cancels before taking off armor")
    warned=false
    house.context={raid=true}
    assert(not action.validfn(),"keep fighting gear against a giant")
    house.context=nil
    assert(action.validfn(),"swap after the all clear")
    inv.equipslots.body=nil
    house.materialHome=nil
    stat.current=saved
    table.remove(items);table.remove(items);table.remove(items)
end
local top=clothes("tophat","head",.1,box)
card=observe(); assert(card.kind=="fetch" and card.entity==top)
do
    local batch={done=false}
    local job={intent="sanity",pots={batch}}
    house.cookJob=job
    local alternate=observe()
    assert(alternate.kind=="fetch" and not alternate.preferred,"the active meal owns its ingredient slots")
    job.waitingLight=true;assert(observe().preferred)
    job.waitingLight=nil;batch.done=true;assert(observe().preferred)
    batch.done=false;job.intent="order";assert(observe().preferred)
    house.cookJob=nil
end
local validate
function house:fetch(name,total,valid,eligible)
    assert(name=="tophat" and total==1 and eligible(top) and valid()); validate=valid
    return true
end
assert(S.RecoverSanity(house,{},card)); top.components.inventoryitem.owner=nil
assert(not validate(),"a dropped chest item no longer qualifies")
top.held=true; top.components.inventoryitem.owner=actor
local candy=supply("taffy",actor); candy.components.edible={GetSanity=function() return 15 end}
card=observe(); assert(card.kind=="equip" and not card.preferred)
house.keep.taffy=1; assert(observe().preferred)
house.cookJob={intent="sanity",pots={{}}}
assert(observe().preferred,"dressing from the pack still works")
house.cookJob=nil
assert(S.RecoverSanity(house,{},card) and action.validfn())
local lamp=clothes("minerhat","head",0,actor)
inv.equipslots.head=lamp
assert(not action.validfn(),"do not displace a working light")
inv.equipslots.head=nil; assert(action.validfn())
inv.equipslots.head=top; action.succeed(); assert(action.wickerEffect)
stat.rate=.09; stat.current=60
local passive
card,passive=observe(); assert(not card and passive,"do household work while the equipped hat restores sanity")
stat.current=65; card,passive=observe(); assert(not card and not passive and S.SanityRecovered(actor))
stat.current=60; assert(not observe(),"hysteresis after recovery")
inv.equipslots.head=nil;stat.rate=-.04
card=observe();assert(card.kind=="equip" and card.entity==top and card.mild,"the calming hat goes back on before her sanity is low")
stat.current=90;assert(not observe(),"nearly full, no need to dress for it")
stat.current=60;inv.equipslots.head=top
stat.current=30; stat.rate=-.04; assert(observe().kind=="pick","wet/cold drain outweighs the outfit")
stat.IsLunacyMode=yes; assert(not observe())
stat.IsLunacyMode=no

-- A real opportunity to read can put the target above the normal 55% trigger.
stat.current=72;house.recoveringSanity=nil;house.bookSanityTarget=78
items={};inv.equipslots={};stat.rate=0
house.materialHome=p(0)
function GetValidRecipe(name) return (name=="tophat" or name=="flowerhat") and {name=name} end
local silk=supply("silk",box);silk.units=6
house.keep.silk=1;assert(observe().kind=="pick","respect the team's last silk")
house.keep.silk=0
card=observe();assert(card.kind=="craft" and card.name=="tophat" and S.RecoverSanity(house,{},card) and craftGuard())
local donated=clothes("tophat","head",.1,actor)
assert(not craftGuard() and observe().entity==donated,"new gift cancels the material withdrawal or BUILD")
card=observe();assert(S.RecoverSanity(house,{},card))
local rain=clothes("rainhat","head",0,actor)
rain.components.waterproofer={}
inv.equipslots.head=rain;TheWorld.state.israining=true
assert(not action.validfn(),"a shower and newly equipped rain hat cancel the slot change")
TheWorld.state.israining=false;inv.equipslots={};items={};blossom.live=false
assert(not S.SanityRecovered(actor,house))
stat.current=78;assert(S.SanityRecovered(actor,house) and not observe())
stat.current=72;house.bookSanityTarget=nil;assert(not observe(),"no restoration errand after the reading opportunity disappears")

-- Green mushrooms are visibly open around dusk. The pick is useful only
-- while the actor can still get to a lit cooker and keep the resulting cap.
house.bookSanityTarget=78
TheWorld.state.isday=false;TheWorld.state.isdusk=true
TheWorld.HasTag=no;TheWorld.Map.IsPassableAtPoint=yes;actor.IsInLight=yes
TheWorld.net={components={clock={GetTimeUntilPhase=function() return 100 end}}}
TheWorld.state.time=0;TUNING.TOTAL_DAY_TIME=480
actor.components.locomotor.GetRunSpeed=function() return 6 end
actor.components.hunger={current=110,hungerrate=.2,burnrate=1,burnratemodifiers={Get=function() return 1 end},hurtrate=1}
function actor.components.hunger:GetPercent() return self.current/150 end
house.canReceive=yes
local source=entity("green_mushroom",4,{pickable=true})
source.components.pickable={product="green_cap",CanBePicked=yes,caninteractwith=true}
local fire=entity("firepit",1,{campfire=true,cooker=true})
fire.components.cooker={CanCook=yes}
fire.components.burnable={IsBurning=yes}
fire.components.fueled={consuming=true,rate=1,currentfuel=200,rate_modifiers={Get=function() return 1 end}}
fire.components.fueled.CanAcceptFuelItem=function(_,v) return v.components.fuel~=nil end
FUELTYPE={BURNABLE="burnable"};fire.components.fueled.fueltype=FUELTYPE.BURNABLE
function inv:FindItems(check)
    local found={}
    for _,v in ipairs(items) do if v.held and v.live and check(v) then found[#found+1]=v end end
    return found
end
actor.Transform={GetWorldPosition=function() return actor.pt:Get() end}
local seen=observe();assert(seen and seen.kind=="pick_cap")
assert(S.RecoverSanity(house,{},seen) and action.label=="PICK_SANITY_MUSHROOM")
source.components.pickable.caninteractwith=false;assert(not action.validfn() and not action.settled(),"teammate picked it")
source.components.pickable.caninteractwith=true
fire.components.fueled.currentfuel=.5;assert(not observe() and not action.validfn(),"no return before the fire goes out")
local log=supply("log",actor);log.components.fuel={fuelvalue=90};log.GetIsWet=no
house.keep.log=1;assert(not observe(),"the last reserved log cannot turn a cold hearth into a cooking opportunity")
house.keep.log=0
local ignite=observe();assert(ignite.kind=="fuel_cap" and ignite.fire==fire)
ACTIONS.ADDFUEL={id="ADDFUEL"}
assert(S.RecoverSanity(house,{},ignite) and action.action==ACTIONS.ADDFUEL and action.validfn())
source.components.pickable.caninteractwith=false;assert(not action.validfn(),"do not light an empty hearth after the harvest is lost")
source.components.pickable.caninteractwith=true;assert(action.validfn())
fire.components.fueled.currentfuel=90;assert(action.settled() and observe().kind=="pick_cap")
assert(S.RecoverSanity(house,{},observe()))
fire.components.fueled.currentfuel=200;house.keep.green_cap=1
assert(not action.validfn(),"do not plan to eat the team's only cap")
house.keep.green_cap=0;assert(action.validfn())
source.components.pickable.caninteractwith=false;local cap=supply("green_cap",actor)
assert(action.settled())
cap.components.cookable={product="green_cap_cooked"}
assert(observe().kind=="roast_cap","the settled pick leads to real cooker work")
warned=true;assert(not observe(),"hound warning stops the mushroom trip")
print("sanity state passed")
local sanity=require("wicker_sanity")
local vest={components={equippable={GetDapperness=function() return -.1 end}}}
assert(not sanity.CanStowDraining(house,vest),"keep protection during a hound warning")
warned=false
house.context={danger="pursuit"}
assert(not sanity.CanStowDraining(house,vest))
house.context={}
entities={}
assert(sanity.CanStowDraining(house,vest),"negative native rate on safe ground")
vest.components.armor={}
stat.IsInsane=function() return true end
assert(not sanity.CanStowDraining(house,vest),"keep armor between shadow attacks")
stat.IsInsane=function() return false end
assert(sanity.CanStowDraining(house,vest),"wet armor can come off after recovery")
vest.components.equippable.GetDapperness=function() return 0 end
assert(not sanity.CanStowDraining(house,vest),"dry armor stays on")
-- The crown calms whether it shines or not; a miner hat is only a lamp (E05).
do
    warned=false;items={};stat.current=50
    TheWorld.state.isday=true
    local crown=clothes("alterguardianhat","head",.2,actor)
    crown.components.equippable.IsEquipped=no
    local seen=observe()
    assert(seen and seen.kind=="equip" and seen.entity==crown,"wear the crown from the pack by day")
    assert(sanity.Calms(house,crown))
    items={};clothes("minerhat","head",.2,actor).components.equippable.IsEquipped=no
    seen=observe()
    assert(not (seen and seen.kind=="equip"),"a lamp is not worn for her mind")
end
print("crown for sanity ok")
-- The one pigskin her goggles lacked lay 39 from the hearth (E05).
do
    items={};entities={actor};stat.current=40
    TheWorld.state.isday=true
    local old,home,rounded=GetValidRecipe,house.materialHome,RoundBiasedUp
    GetValidRecipe=function(name)
        if name=="goggleshat" then return {name=name,ingredients={{type="goldnugget",amount=1},{type="pigskin",amount=1}}} end
        return old(name)
    end
    RoundBiasedUp=math.ceil
    actor.components.builder.ingredientmod=1
    actor.components.builder.KnowsRecipe=yes
    actor.Transform={}
    house.materialHome=p(0)
    local trip=package.loaded.wicker_field_trip
    package.loaded.wicker_field_trip={Home=function() return 20 end}
    local gold=supply("goldnugget",actor)
    local skin=entity("pigskin",39,{_inventoryitem=true})
    skin.HasOneOfTags=no
    skin.components.inventoryitem={canbepickedup=true}
    local seen=observe()
    assert(seen and seen.kind=="material" and seen.entity==skin,"walk for the last piece")
    gold.held=false;items={}
    seen=observe()
    assert(not (seen and seen.kind=="material"),"no trip for a hat she still could not make")
    items={gold};gold.held=true;stat.current=52
    seen=observe()
    assert(not (seen and seen.kind=="material"),"a mind above half stays home")
    GetValidRecipe,house.materialHome,RoundBiasedUp=old,home,rounded
    package.loaded.wicker_field_trip=trip
end
print("loose calm material ok")

-- Tomatoes and potatoes at home, ice 19 away, and four wet days took her mind
-- to nothing (E05).
do
    items={};entities={actor};stat.current=40
    TheWorld.state.isday=true
    local home,trip,cook,counts=house.materialHome,package.loaded.wicker_field_trip,package.loaded.wicker_cooking,house.counts
    house.materialHome=p(0)
    actor.Transform={}
    package.loaded.wicker_field_trip={Home=function() return 20 end}
    local pots={{}}
    package.loaded.wicker_cooking={FreePots=function() return pots end}
    local stock={tomato=1,potato=2}
    house.counts=function() return stock end
    local rock=entity("rock_ice",19,{frozen=true})
    rock.components.workable={CanBeWorked=yes}
    local seen=observe()
    assert(seen and seen.kind=="mine_ice" and seen.entity==rock,"go and break some ice for the pot")
    local piece=entity("ice",22,{frozen=true})
    piece.components.inventoryitem={canbepickedup=true}
    seen=observe()
    assert(seen and seen.kind=="ice" and seen.entity==piece,"what lies broken comes first")
    stock.ice=1;seen=observe()
    assert(not (seen and seen.kind:find("ice")),"one piece is enough")
    stock.ice=nil;stock.potato=1;seen=observe()
    assert(not (seen and seen.kind:find("ice")),"two greens make no pot")
    stock.potato=4;pots={};seen=observe()
    assert(not (seen and seen.kind:find("ice")),"no pot, no errand")
    house.materialHome,house.counts=home,counts
    package.loaded.wicker_field_trip,package.loaded.wicker_cooking=trip,cook
end
print("ice for a calming dish ok")

-- A rabbit is a beardling to a troubled mind, and sat at her feet (E05).
do
    items={};entities={actor};stat.current=20;stat.rate=-.6
    ACTIONS.ATTACK={}
    actor.components.combat={CanTarget=yes,CanAttack=yes}
    local rabbit=entity("rabbit",1,{rabbit=true,sanityaura=true})
    rabbit.components.sanityaura={GetAura=function() return -.6 end}
    rabbit.components.health={IsDead=no}
    local hand={prefab="torch",components={lighter={}}}
    actor.components.combat.GetWeapon=function() return hand end
    local skipped=observe()
    assert(not skipped or skipped.kind~="beardling","leave the torch lit and do not interrupt another errand")
    hand={prefab="spear",components={weapon={}}}
    local seen=observe()
    assert(seen and seen.kind=="beardling" and seen.entity==rabbit,"kill what drains her at her feet")
    actor.IsNear=actor.IsNear or yes
    local oldAction,oldSubmit,blow=BufferedAction,house.submit,nil
    function BufferedAction(_,target,act) return {target=target,action=act,AddSuccessAction=function() end} end
    house.submit=function(x) blow=x end
    rabbit.components.combat=rabbit.components.combat or {}
    hand={prefab="torch",components={lighter={}}}
    S.RecoverSanity(house,{},seen)
    assert(not blow,"a stale target must not turn a newly equipped light into a weapon")
    hand=nil
    assert(S.RecoverSanity(house,{},seen) and blow.wickerStep=="KILL_BEARDLING")
    BufferedAction,house.submit=oldAction,oldSubmit
    actor.components.combat.CanAttack=no
    assert(blow.validfn(),"busy with the swing, the blow still stands")
    actor.components.combat.CanAttack=yes
    rabbit.components.sanityaura.GetAura=function() return 0 end
    seen=observe()
    assert(not (seen and seen.kind=="beardling"),"a plain rabbit is let be")
    stat.rate=0;actor.components.combat=nil
end
print("beardling ok")
