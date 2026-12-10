-- Lua 5.1. Native farm pick and lootdropper events carry the actual entity.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p) return p.x,0,p.z end,DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt(p:DistSq(q)) end}
end
local home=Vector3(0,0,0)
local serial=0
Ents={}
ACTIONS={HAMMER={id="HAMMER"},PICKUP={id="PICKUP"},DROP={id="DROP"}}
EQUIPSLOTS={HANDS=1}
TUNING={TOTAL_DAY_TIME=480}
function GetTime() return 0 end
local def={seed="potato_seeds",product="potato",product_oversized="potato_oversized"}
FOODTYPE={GENERIC="generic"}
local dishes={meatballs={name="meatballs",foodtype="generic",hunger=62.5,health=3,sanity=5},
    beefalofeed={name="beefalofeed",foodtype="roughage",hunger=100,health=0,sanity=0}}
package.loaded.cooking={IsCookingIngredient=function(name) return name=="potato" end,recipes={cookpot=dishes},
    GetRecipe=function(cooker,name) return cooker=="cookpot" and dishes[name] end}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={potato=def}}
function Class(init)
    local c={}; c.__index=c
    return setmetatable(c,{__call=function(_,...) local t=setmetatable({},c); init(t,...); return t end})
end
local function entity(name)
    serial=serial+1
    local v={GUID=serial,prefab=name,pos=Vector3(2,0,0),components={},tags={},events={}}
    Ents[v.GUID]=v
    function v:IsValid() return not self.removed end
    function v:IsInLimbo() return self.components.inventoryitem and self.components.inventoryitem.owner~=nil end
    function v:HasTag(tag) return self.tags[tag] or false end
    function v:HasAnyTag(...) for _,name in ipairs({...}) do if self:HasTag(name) then return true end end; return false end
    function v:GetPosition() return self.pos end
    function v:GetDistanceSqToInst(o) return self.pos:DistSq(o.pos) end
    function v:ListenForEvent(event,fn,source)
        source=source or self
        source.events[event]=source.events[event] or {}
        table.insert(source.events[event],fn)
    end
    function v:RemoveEventCallback(event,fn,source)
        local list=(source or self).events[event] or {}
        for i=#list,1,-1 do if list[i]==fn then table.remove(list,i) end end
    end
    function v:PushEvent(event,data)
        local callbacks={unpack(self.events[event] or {})}
        for _,fn in ipairs(callbacks) do fn(self,data) end
    end
    function v:Remove() self:PushEvent("onremove"); self.removed=true; Ents[self.GUID]=nil end
    return v
end
local Stack={}
Stack.__index=Stack
function Stack:StackSize() return self.inst.count end
function Stack:Put(donor)
    local v=self.inst
    if donor.prefab~=v.prefab or self.refuse then return donor end
    local n=math.min(self.max-v.count,donor.count)
    if n<=0 then return donor end
    local before,other=v.count,donor.count
    v.count,donor.count=v.count+n,donor.count-n
    if donor.count==0 then donor:Remove()
    else donor:PushEvent("stacksizechange",{stacksize=donor.count,oldstacksize=other}) end
    v:PushEvent("stacksizechange",{stacksize=v.count,oldstacksize=before})
    return donor:IsValid() and donor or nil
end
local function item(name)
    local v=entity(name)
    local ii={}
    v.components.inventoryitem=ii
    function ii:IsHeld() return self.owner~=nil end
    function ii:GetGrandOwner() return self.owner end
    v.tags._inventoryitem=true
    v.count=1
    v.components.stackable=setmetatable({inst=v,max=40},Stack)
    if name=="potato_oversized" then
        v.components.stackable=nil
        v.tags.heavy=true
        v.tags.oversized_veggie=true
        v.components.workable={CanBeWorked=function() return v:IsValid() end,
            GetWorkAction=function() return ACTIONS.HAMMER end,GetWorkLeft=function() return 1 end}
        v.components.lootdropper={loot={"potato","potato","potato_seeds","potato_seeds","potato"}}
    end
    return v
end
local G=require("wicker_giant_harvest")
G.WatchStackable(Stack)
local function setup()
    local actor=entity("wickerbottom")
    actor.components.hunger={GetPercent=function() return 1 end}
    actor.components.eater={preferseating={{types={"generic"}}}}
    actor.components.inventory={CanAcceptCount=function(_,v,n) return n end,IsFull=function() return false end}
    local hearth={reserves={},targets={potato=2,preparedfood=2}}
    TheWorld=entity("world"); TheWorld.state={cycles=1,time=.1}; TheWorld.components.wicker_hearth=hearth
    local h={actor=actor,nearby={},stock={potato=2,preparedfood=4},hammered=0,picked={}}
    function h:available(v) return v:IsValid() end
    function h:target(name,default) return hearth.targets[name] or default end
    function h:reserved(name) return hearth.reserves[name] or 0 end
    function h:counts() return self.stock end
    function h:work(v,action,tool,valid)
        assert(v.components.workable and action==ACTIONS.HAMMER)
        self.hammered=self.hammered+1
        self.workTarget,self.eligible=v,valid or function() return true end
        return true
    end
    function h:pickup(v,valid,settle)
        if not v:IsValid() or v:IsInLimbo() or (valid and not valid()) then return false end
        self.picked[v]=true
        v.components.inventoryitem.owner=actor; v:PushEvent("onputininventory",actor)
        if settle then settle(v.count) end
        return true
    end
    function h:eachStock() end
    return h,hearth
end
local function plant(h,botPlanted)
    local v=entity("farm_plant_potato")
    v.is_oversized=true; v.plant_def=def; v.tags.farm_plant=true
    if botPlanted then G.Planted(h,v,def) end
    return v
end
local function harvest(h,v,who,drop)
    h.nearby[#h.nearby+1]=drop
    G.Picked(h,v,{picker=who,loot={drop},plant=v})
    v:Remove()
end
local function plan(h) return G.Observe(h,home,h.stock) end
local function hasId(refs,id) for _,v in ipairs(refs or {}) do if v==id then return true end end end
local h,hearth=setup()
G.Restore(hearth,nil,{}) -- Old worlds carry no proof of a plant or fruit owner.
local stranger=entity("wilson")
local foreign=item("potato_oversized")
harvest(h,plant(h,false),h.actor,foreign)
harvest(h,plant(h,true),stranger,item("potato_oversized"))
h.stock.potato=0
assert(not plan(h),"foreign crops cannot be claimed by standing near them or picking the plant")
local giant=item("potato_oversized")
harvest(h,plant(h,true),h.actor,giant)
h.stock.potato=2
assert(not plan(h),"adequate food and crop stock do not justify hammering a giant")
h.stock.potato=0
hearth.reserves.potato_oversized=1
assert(not plan(h),"preserve the team's last reserved giant")
hearth.reserves.potato_oversized=nil
local p=assert(plan(h))
assert(p.action=="open_giant" and p.entity==giant)
assert(G.Work(h,home,p) and h.workTarget==giant and h.eligible())
-- Teammate picks the giant up, then drops that same original entity at the same tile.
giant.components.inventoryitem.owner=stranger; giant:PushEvent("onputininventory",stranger)
giant.components.inventoryitem.owner=nil; giant:PushEvent("ondropped")
assert(not h.eligible() and not plan(h),"a player's returned display fruit stays untouched")

local own=item("potato_oversized")
harvest(h,plant(h,true),h.actor,own)
local pendingPlant=plant(h,true)
local saved,refs=G.Save(hearth)
assert(hasId(refs,own.GUID) and hasId(refs,pendingPlant.GUID) and not hasId(refs,foreign.GUID))
-- Preserve only refs remapped by the stock save loader. Reused coordinates and
-- a giant with the same prefab in a new world are insufficient proof.
h,hearth=setup()
local remapped=item("potato_oversized")
local remappedPlant=plant(h,false)
G.Restore(hearth,saved,{[own.GUID]={entity=remapped},[pendingPlant.GUID]={entity=remappedPlant}})
h.nearby={foreign,remapped}
h.stock.potato=0
p=assert(plan(h)); assert(p.entity==remapped and p.action=="open_giant")
assert(G.Work(h,home,p) and h.workTarget==remapped)
-- Revalidate when a teammate fills the team's outstanding crop request.
h.stock.potato=8
assert(not h.eligible())
h.stock.potato=0
assert(h.eligible())
local ownedA,ownedB,mixed,unrelated=item("potato"),item("potato_seeds"),item("potato"),item("potato")
h.nearby={foreign,remapped,ownedA,ownedB,mixed,unrelated}
remapped.components.workable.lastworker=h.actor
h.actor:PushEvent("working",{target=remapped})
remapped:PushEvent("worked",{worker=h.actor,workleft=0})
for _,drop in ipairs({ownedA,ownedB,mixed}) do
    drop:PushEvent("on_loot_dropped",{dropper=remapped})
    remapped:PushEvent("loot_prefab_spawned",{loot=drop})
end
remapped:Remove(); remapped:PushEvent("workfinished",{worker=h.actor})
h.actor:PushEvent("finishedwork",{target=remapped,action=ACTIONS.HAMMER})
-- Auto Stack adds someone else's unit into an otherwise proven ground stack.
mixed.count=2; mixed:PushEvent("stacksizechange",{stacksize=2,oldstacksize=1})
assert(G.LeaveMixed(hearth,mixed) and not G.LeaveMixed(hearth,unrelated),"ordinary gathering must also leave the mixed stack")
for i=1,4 do
    p=plan(h)
    if not p then break end
    assert(p.action=="collect_giant" and (p.entity==ownedA or p.entity==ownedB))
    assert(G.Work(h,home,p))
end
assert(h.picked[ownedA] and h.picked[ownedB] and not h.picked[mixed] and not h.picked[unrelated])
assert(not plan(h),"duplicate bookkeeping must not offer another pickup")
local final=item("potato_oversized")
harvest(h,remappedPlant,h.actor,final)
p=assert(plan(h)); assert(p.entity==final)
assert(G.Work(h,home,p))
local otherLoot=item("potato")
final.components.workable.lastworker=stranger
final:PushEvent("worked",{worker=stranger,workleft=0})
final:PushEvent("loot_prefab_spawned",{loot=otherLoot})
final:Remove()
h.nearby={otherLoot,unrelated}
assert(not plan(h),"another player's hammering did not produce our loot")
local unworked=item("potato_oversized")
harvest(h,plant(h,true),h.actor,unworked)
local finalSaved=G.Save(hearth)
local restoredMixed=item("potato"); restoredMixed.count=2
local _,mixedHearth=setup()
G.Restore(mixedHearth,finalSaved,{[mixed.GUID]={entity=restoredMixed}})
assert(G.LeaveMixed(mixedHearth,restoredMixed),"save/load must preserve the excluded stack")
local lostH,lost=setup()
G.Restore(lost,finalSaved,{})
lostH.nearby={item("potato_oversized")}
lostH.stock.potato=0
assert(not plan(lostH),"dangling save refs must not claim replacement entities")
-- An empty kitchen can request raw ingredients without configuring a potato
-- quota. A complete meal already cooking fills that one outstanding serving.
h,hearth=setup()
hearth.targets.potato=0; hearth.targets.preparedfood=1
h.stock={preparedfood=0,potato=0}
local kitchen=entity("cookpot")
kitchen.components.container={GetNumSlots=function() return 4 end}
kitchen.components.stewer={IsCooking=function(self) return self.busy end,IsDone=function() return false end}
h.nearby={kitchen}
local display=item("potato_oversized")
display.components.inventoryitem.owner=h.actor
harvest(h,plant(h,true),h.actor,display)
kitchen.components.stewer.busy=true
kitchen.components.stewer.product="meatballs"
assert(not plan(h))
kitchen.components.stewer.product="beefalofeed"
assert(plan(h),"steamed twigs cannot fill a human meal request")
kitchen.components.stewer.busy=false
kitchen.components.stewer.product=nil
p=assert(plan(h)); assert(p.entity==display)
function h:point(_,v,action,valid,settled)
    assert(v==display and action==ACTIONS.DROP and valid())
    v.components.inventoryitem.owner=nil
    v:PushEvent("ondropped")
    return settled()
end
assert(G.Work(h,home,p) and not display.components.inventoryitem.owner)
assert(G.Work(h,home,assert(plan(h))) and h.workTarget==display)
display:PushEvent("worked",{worker=h.actor,workleft=0})
local a,b=item("potato"),item("potato")
for _,loot in ipairs({a,b}) do display:PushEvent("loot_prefab_spawned",{loot=loot}) end
display:Remove()
a.components.stackable:Put(b)
p=assert(plan(h)); assert(p.entity==a and a.count==2,"two attributed drops can merge")
local drops,dropRefs=G.Save(hearth)
assert(hasId(dropRefs,a.GUID) and not hasId(dropRefs,b.GUID))
local stack=item("potato")
stack.count=2
h,hearth=setup()
G.Restore(hearth,drops,{[a.GUID]={entity=stack}})
p=assert(plan(h)); assert(p.entity==stack and G.Work(h,home,p) and h.picked[stack])
-- A previously untracked ground stack may be the native receiver. Follow
-- actual transfers through partial merges and a third recipient.
h,hearth=setup(); h.stock.potato=0
local crop=item("potato_oversized")
harvest(h,plant(h,true),h.actor,crop)
assert(G.Work(h,home,assert(plan(h))))
crop:PushEvent("worked",{worker=h.actor,workleft=0})
local own1,own2,own3=item("potato"),item("potato"),item("potato")
for _,v in ipairs({own1,own2,own3}) do crop:PushEvent("loot_prefab_spawned",{loot=v}) end
crop:Remove()
local first,second,third=item("potato"),item("potato"),item("potato")
first.components.stackable.refuse=true
assert(first.components.stackable:Put(own1)==own1 and not G.LeaveMixed(hearth,first))
first.components.stackable.refuse=nil; first.components.stackable.max=first.count
assert(first.components.stackable:Put(own1)==own1 and not G.LeaveMixed(hearth,first))
assert(not second.components.stackable:Put(third) and not G.LeaveMixed(hearth,second))
first.components.stackable.max=40
assert(not first.components.stackable:Put(own1) and G.LeaveMixed(hearth,first))
assert(not own2.components.stackable:Put(own3))
local partial=item("potato")
partial.components.stackable.max=2
assert(partial.components.stackable:Put(own2)==own2 and own2.count==1 and G.LeaveMixed(hearth,partial))
assert(not G.LeaveMixed(hearth,own2))
local last=item("potato")
assert(not last.components.stackable:Put(partial) and G.LeaveMixed(hearth,last))
p=assert(plan(h)); assert(p.entity==own2 and G.Work(h,home,p))
assert(not plan(h) and not h.picked[first] and not h.picked[last])
print("PASS own planting and harvest, player custody, explicit demand, reservations, attributed loot, mixed stacks and remapped GUIDs")

-- The claimant that actually picked a standing crop may recover its loose
-- output. Keep its original field even when the drop landed across the path.
h,hearth=setup();h.stock.potato=0
local distant,whole,spilled=item("potato"),item("potato_oversized"),item("potato_seeds")
G.FieldPicked(h,def,distant,"6,0")
G.FieldPicked(h,def,whole,"2,0")
G.FieldPicked(h,def,spilled,"2,0")
local current={["0,0"]=true,["2,0"]=true}
local function localOffer()return G.Observe(h,home,h.stock,current) end
p=assert(localOffer())
assert(p.plot=="2,0" and p.continuing and not h.picked[spilled])
assert(p.entity==whole and p.continuing and G.Work(h,home,p))
whole:PushEvent("worked",{worker=h.actor,workleft=0})
local veg=item("potato")
whole:PushEvent("loot_prefab_spawned",{loot=veg})
whole:Remove()
local rows=G.Save(hearth)
local observed=false
for _,row in ipairs(rows) do if row.guid==veg.GUID then observed=row.plot=="2,0" end end
assert(observed and localOffer().entity==veg)
assert(not G.Work(h,home,localOffer(),function()return false end),"lost light cancels pickup")
assert(G.Work(h,home,localOffer()))
assert(localOffer().entity==spilled and G.Work(h,home,localOffer()))
assert(localOffer().entity==distant and not localOffer().continuing)
print("PASS farm plot survives loose and oversized harvest, native hammer loot, saved provenance, and loss of route lighting")

h,hearth=setup()
local inside,far=item("potato_oversized"),item("potato_oversized")
inside.GetPosition=function() return Vector3(12,0,0) end
far.GetPosition=function() return Vector3(25,0,0) end
G.CommandPicked(h,def,inside,100)
G.CommandPicked(h,def,far,100)
G.ClaimMarked(hearth,101,home,16)
assert(hearth._giantCrops[inside].order==101 and hearth._giantCrops[far].order==100)
assert(G.Observe(h,home,h.stock,nil,nil,nil,nil,101).entity==inside)
