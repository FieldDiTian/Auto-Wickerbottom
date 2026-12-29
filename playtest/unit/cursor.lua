-- With a full pack the game leaves a pickup on the cursor and then rejects
-- every action with a held tool. Put it away first, junk makes the room.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local any
any=setmetatable({},{__index=function() return any end,__call=function() return any end})
table.insert(package.loaders,2,function(name)
    if name~="wicker_storage" and name~="robot/resource_spend" and name~="robot/resource_account" then
        return function() return any end
    end
end)
ACTIONS={DROP={id="DROP"}};TUNING=setmetatable({},{__index=function() return 1 end})
package.loaded.wicker_inventory=setmetatable({Units=function(v)return v.units or 1 end},{__index=any})
local Storage=require("wicker_storage")
local function item(name) return {prefab=name,HasTag=function() return false end,IsValid=function() return true end,components={inventoryitem={}}} end
local cursor,slots,full,dropped,returned
local inv={GetActiveItem=function() return cursor end,IsFull=function() return full end,
    DropItem=function(_,v,whole) assert(whole);dropped=v;full=false end,
    ReturnActiveItem=function() returned=cursor;cursor=nil end}
local actor={components={inventory=inv,hunger={GetPercent=function() return .3 end}},GetPosition=function() return {x=0,z=0} end}
local function set(c,s,f) cursor,slots,full,dropped,returned=c,s,f,nil,nil;inv.itemslots=s end

set(nil,{},false);assert(not Storage.ClearCursor(actor),"an empty cursor needs nothing")
local fruit,rot,dung,axe=item("rock_avocado_fruit"),item("spoiled_food"),item("poop"),item("axe")
set(fruit,{dung,rot,axe},true);assert(Storage.ClearCursor(actor))
assert(dropped==rot and returned==fruit and not cursor,"the worst junk makes room for the pickup")
set(fruit,{axe},true);assert(Storage.ClearCursor(actor))
assert(not dropped and returned==fruit,"without junk the game puts or drops the cursor item itself")
set(fruit,{rot},false);assert(Storage.ClearCursor(actor) and not dropped,"room in the pack drops nothing")
set(rot,{dung},true);assert(Storage.ClearCursor(actor) and not dropped,"junk is not traded for junk")
set(fruit,{rot},true);assert(not Storage.ClearCursor(actor,fruit) and cursor==fruit,"the action's own item stays")
set(fruit,{rot,dung},true);Storage.ClearCursor(actor,rot);assert(dropped==dung,"the action's own fuel or bait is not dropped")
do
    local rocks,seeds=item("rocks"),item("tomato_seeds")
    rocks.units=9
    local facts={due={rocks=20}}
    local house={resourcePlanFacts=facts,reserved=function()return 0 end,counts=function()return {rocks=12} end}
    set(seeds,{rocks},true);Storage.ClearCursor(actor,nil,house)
    assert(not dropped and not cursor,"keep the entire mineral delivery")
    facts.due.rocks=3
    set(seeds,{rocks},true);Storage.ClearCursor(actor,nil,house)
    assert(dropped==rocks,"all nine are surplus")
    inv.CanAcceptCount=function()return 1 end
    set(seeds,{rocks},true);Storage.ClearCursor(actor,nil,house)
    assert(not dropped,"existing stack can receive the item")
    inv.CanAcceptCount=nil
end
print("PASS a pickup left on the cursor is put away before the next action")

local ordered
local h={actor=actor,reserved=function() return 0 end,point=function(_,_,v,a) ordered=v;assert(a==ACTIONS.DROP);return true end}
set(nil,{axe,dung,rot},true);assert(Storage.Jettison(h) and ordered==rot)
do
    local stack=item("rocks")
    stack.units=2
    stack.components.stackable={StackSize=function() return 2 end}
    local held={poop=1,rocks=1}
    h.resourcePlanFacts={claims={held=held,byID={}}}
    function h:eachStock(fn) fn(dung,true);fn(stack,true) end
    set(nil,{dung,stack},true)
    assert(not Storage.Jettison(h),"neither stack releases a full slot")
    h.origin,h.context={source="survival"},{foodUrgent=true}
    h.resourcePlanFacts.pending={id="pending",needs={poop=1}}
    h.resourcePlanFacts.claims.byID.pending={units={poop=1}}
    local before=h.point
    h.point=function(_,_,v,_,_,_,label,whole)
        assert(v==stack and whole and label=="DROP_JUNK")
        return true
    end
    assert(Storage.Jettison(h),"urgent hunger can borrow soft claims only")
    h.origin,h.context,h.resourcePlanFacts,h.eachStock,h.point=nil,nil,nil,nil,before
end
actor.components.hunger.GetPercent=function() return .9 end
ordered=nil;assert(not Storage.Jettison(h) and not ordered,"a fed resident keeps her fertilizer")
print("PASS a hungry resident with a full pack drops junk for food")

-- Eighty stone fruit and no free slot for the flesh (E05).
local twigs,axe2=item("twigs"),item("axe")
fruit=item("rock_avocado_fruit")
actor.components.hunger.GetPercent=function() return .5 end
ordered=nil;set(nil,{axe2,twigs,fruit},true)
assert(not Storage.Jettison(h) and not ordered,"merely peckish, she keeps her materials")
actor.components.hunger.GetPercent=function() return .2 end
assert(Storage.Jettison(h) and ordered==fruit,"the fruit goes down first: it is opened on the ground")
set(nil,{axe2,twigs},true);assert(Storage.Jettison(h) and ordered==twigs)
ordered=nil;set(nil,{axe2},true);assert(not Storage.Jettison(h) and not ordered,"tools stay")
set(nil,{twigs},false);assert(not Storage.Jettison(h),"a free slot is enough")
print("PASS a starving resident makes room for food with spare goods")
-- Charcoal, gold and suits: not one thing on either list, and she starved.
local coal,suit,pie,egg=item("charcoal"),item("armorruins"),item("dragonpie"),item("relic")
for _,v in ipairs({coal,suit,pie,egg}) do v.HasTag=function(_,t) return v==egg and t=="irreplaceable" end end
coal.components.stackable,pie.components.stackable,egg.components.stackable={},{},{}
pie.components.edible,suit.components.equippable={},{}
ordered=nil;set(nil,{suit,pie,egg,coal},true)
assert(Storage.Jettison(h) and ordered==coal,"any plain material goes down before she starves")
ordered=nil;set(nil,{suit,pie,egg},true);assert(not Storage.Jettison(h) and not ordered,"gear, food and relics stay")
print("PASS plain material makes room for food")

-- The parts of the pickaxe that opens her stone fruit are not junk.
do
    local flint,sticks,grass=item("flint"),item("twigs"),item("cutgrass")
    local counts,tool={flint=2,twigs=20},nil
    EQUIPSLOTS={HANDS="hands"};ACTIONS.MINE={id="MINE"}
    function RoundBiasedUp(n) return math.floor(n+.5) end
    function GetValidRecipe(name) return name=="pickaxe" and {ingredients={{type="twigs",amount=2},{type="flint",amount=2}}} end
    actor.components.builder={ingredientmod=1}
    inv.Has=function(_,name,n) return (counts[name] or 0)>=n end
    inv.GetEquippedItem=function() return tool end
    inv.FindItem=function() end
    ordered=nil;set(nil,{flint,sticks,grass},true)
    actor.components.hunger.GetPercent=function() return .5 end
    assert(not Storage.Jettison(h) and not ordered,"she makes the pickaxe, which frees the slot")
    actor.components.hunger.GetPercent=function() return .3 end
    assert(Storage.Jettison(h) and ordered==grass,"hungrier, something else goes down")
    counts.flint=1;ordered=nil
    assert(Storage.Jettison(h) and ordered==flint,"one flint makes nothing")
    -- With the rest at home, half a set stays, and each part to fetch gets a slot.
    h.counts=function() return {twigs=90,flint=111,rock_avocado_fruit=1717} end
    ordered=nil
    assert(Storage.Jettison(h) and ordered==grass,"the twigs wait for the flint in the chest")
    counts.flint,counts.twigs=0,0
    assert(Storage.PickRoom(h)==2)
    inv.IsFull=function() return false end
    local free=Storage.FreeSlots
    Storage.FreeSlots=function() return 1 end
    h.retry,ordered={},nil
    GetTime=function() return 5 end
    assert(not Storage.Jettison(h),"one free slot is room for a meal")
    assert(Storage.Jettison(h,2) and ordered==grass and h.retry[grass]>5,"two parts need two, and it stays down")
    Storage.FreeSlots,inv.IsFull,h.counts,h.retry=free,function() return full end,nil,nil
    counts.twigs=20
    counts.flint=2;ordered=nil
    tool=item("pickaxe");tool.components.tool={CanDoAction=function() return true end}
    assert(Storage.Jettison(h) and ordered==flint,"with a pickaxe the flint is spare")
end
print("PASS tool parts for the stone fruit are not dropped as junk")

-- Every slot holds gear she keeps: at dusk a piece waits on the ground.
do
    TheWorld={state={iswinter=true}};EQUIPSLOTS.HEAD,EQUIPSLOTS.BODY="head","body"
    local function gear(name,c) local v=item(name);for k,x in pairs(c or {}) do v.components[k]=x end;return v end
    local wet,hat=gear("wateringcan"),gear("deserthat",{equippable={equipslot="head"}})
    local sword=gear("nightsword",{weapon={damage=68},equippable={equipslot="hands"}})
    local spike=gear("tentaclespike",{weapon={damage=51},equippable={equipslot="hands"}})
    local suit2=gear("armorwood",{armor={condition=300},equippable={equipslot="body"}})
    local light=gear("minerhat",{fueled={},equippable={equipslot="head"}})
    local pick=gear("pickaxe",{tool={CanDoAction=function() return true end},weapon={damage=27},equippable={equipslot="hands"}})
    tool=nil;inv.GetEquippedItem=function() end;inv.FindItem=function(_,f) return f(pick) and pick end
    local need=true
    local function needed() return need end
    ordered=nil;set(nil,{wet,hat,sword,spike,suit2,light,pick},true)
    assert(Storage.ShedGear(h,needed) and ordered==hat,"a desert hat first in winter")
    TheWorld.state.issummer=true
    assert(Storage.ShedGear(h,needed) and ordered==wet)
    h.fireCan=wet
    assert(Storage.ShedGear(h,needed,"fuel") and ordered==spike,"retain the firefighting can while fetching fuel")
    h.fireCan=nil
    TheWorld.state.issummer=nil
    set(nil,{sword,spike,suit2,light,pick},true)
    assert(Storage.ShedGear(h,needed) and ordered==spike,"then the weaker weapon")
    do
        local previous=package.loaded.wicker_village_gear
        package.loaded.wicker_village_gear={Sidearm=function(_,v) if v==spike then return 51 end end}
        h.materialHome=true
        assert(Storage.ShedGear(h,needed) and ordered==sword,"keep the last usable sidearm")
        h.materialHome,package.loaded.wicker_village_gear=nil,previous
    end
    ordered=nil;set(nil,{sword,suit2,light,pick},true)
    assert(not Storage.ShedGear(h,needed) and not ordered,"her blade, coat, lamp and pickaxe stay")
    local staff=gear("icestaff",{weapon={damage=0},equippable={equipslot="hands"}})
    staff.HasTag=function(_,tag) return tag=="rangedweapon" end
    local cane=gear("cane",{weapon={damage=17},equippable={equipslot="hands",walkspeedmult=1.25}})
    set(nil,{sword,cane,staff},true)
    assert(not Storage.ShedGear(h,needed,"sanity"),"a staff and a cane are not spare melee weapons")
    set(nil,{sword,cane,staff,spike},true)
    assert(Storage.ShedGear(h,needed,"sanity") and ordered==spike,"release the weaker spare melee weapon")
    local function torch(n) return gear("torch",{fueled={currentfuel=n}}) end
    local dim,locked=torch(16),torch(8)
    locked.components.inventoryitem.islockedinslot=true
    set(nil,{sword,suit2,gear("cutgrass"),dim,torch(35),torch(50),locked},true)
    assert(Storage.ShedGear(h,needed,"the raid campfire",nil,true) and ordered==dim)
    local flint=gear("flint",{stackable={}})
    set(nil,{flint,wet,sword},true)
    assert(Storage.ShedGear(h,needed,"weapon",nil,{flint=true}) and ordered==wet,
        "the general junk list cannot discard the weapon's own ingredients")
    set(nil,{wet,sword},true);need=false
    assert(not Storage.ShedGear(h,needed),"not while there is room")
end
print("PASS kept gear makes room for the makings of a torch")
