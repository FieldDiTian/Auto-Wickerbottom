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
local top=clothes("tophat","head",.1,box)
card=observe(); assert(card.kind=="fetch" and card.entity==top)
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
vest.components.equippable.GetDapperness=function() return 0 end
assert(not sanity.CanStowDraining(house,vest),"dry armor stays on")
