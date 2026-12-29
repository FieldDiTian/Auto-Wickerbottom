-- After a harvest round the carried haul goes home: food by the salt/ice
-- rules, materials onto matching stacks, then into a chest holding the same
-- kind of thing. With nothing else to carry, tidy ordinary items at home.
TheSim={GetLightAtPoint=function() return 1 end}
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.loaded.wicker_meals={NeedsFood=function() end,Observe=function() end,IsReady=function() return false end}
package.loaded.wicker_resources={Stock={log=true,rocks=true,flint=true}}
package.loaded.wicker_farm={}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={potato={product="potato",seed="potato_seeds"}}}
local House=require("wicker_housework")
-- The larder is full here: she is not about to open any stone fruit.
require("wicker_stone_fruit").Opening=function() return 0 end
local Storage=require("wicker_storage")
local Decision=require("wicker_decision")
TUNING={PERISH_FRESH=.5,PERISH_STALE=.2,STACK_SIZE_SMALLITEM=20}
ACTIONS={RUMMAGE={id="RUMMAGE"}}
local now=0
function GetTime() return now end
TheWorld={state={isday=true},HasTag=function() return false end,
    components={wicker_hearth={reserves={},targets={}},wicker_survivor={}}}
local guid=0
local function point(x,z)
    return {x=x,z=z,DistSq=function(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end,
        Dist=function(a,b) return math.sqrt(a:DistSq(b)) end}
end
local function obj(id)
    guid=guid+1
    return {prefab=id,GUID=guid,components={},tags={},pos=point(0,0),GetPosition=function(self) return self.pos end,
        HasTag=function(self,t) return self.tags[t] end,
        IsValid=function(self) return not self.removed end}
end
local function item(id,n,options)
    local i=obj(id); i.count=n or 1
    i.components.inventoryitem={}
    if n then
        i.components.stackable={StackSize=function() return i.count end,RoomLeft=function() return 20-i.count end}
    end
    for k,v in pairs(options or {}) do i.components[k]=v end
    return i
end
local function box(owner,n,accept)
    local b={slots={},numslots=n,inst=owner,itemtestfn=accept,canbeopened=true}
    function b:GetNumSlots() return self.numslots end
    function b:GetItemInSlot(slot) return self.slots[slot] end
    function b:CanTakeItemInSlot(v) return not self.itemtestfn or self.itemtestfn(v) end
    function b:CanAcceptCount(v,wanted)
        if not self:CanTakeItemInSlot(v) then return 0 end
        local space=0
        for i=1,self.numslots do
            local x=self.slots[i]
            if not x then space=space+20
            elseif x.prefab==v.prefab and x.components.stackable then space=space+x.components.stackable:RoomLeft() end
        end
        return math.min(wanted,space)
    end
    function b:IsOpenedByOthers() return false end
    function b:IsOpenedBy(who) return self.open==who end
    function b:Close() self.open=nil end
    function b:put(v)
        for i=1,self.numslots do
            if not self.slots[i] then self.slots[i]=v; v.components.inventoryitem.owner=owner; return end
        end
        error("no slot")
    end
    function b:MoveItemFromCountOfSlot(slot,to,wanted)
        local src=self.slots[slot]
        local dst=to.components.container
        assert(src and dst:IsOpenedBy(self.inst),"native move needs an opened container")
        local amount=math.min(src.count,dst:CanAcceptCount(src,wanted))
        local left=amount
        for i=1,dst.numslots do
            local d=dst.slots[i]
            if left>0 and d and d.prefab==src.prefab and d.components.stackable then
                local part=math.min(left,d.components.stackable:RoomLeft())
                d.count=d.count+part; left=left-part
            end
        end
        if left>0 then
            local part=item(src.prefab,left)
            for k,v in pairs(src.components) do if k~="stackable" and k~="inventoryitem" then part.components[k]=v end end
            for t,v in pairs(src.tags) do part.tags[t]=v end
            dst:put(part)
        end
        src.count=src.count-amount
        if src.count==0 then self.slots[slot]=nil; src.removed=true end
    end
    return b
end
local function store(id,n,accept)
    local s=obj(id)
    s.components.container=box(s,n,accept)
    return s
end
local function setup(slots)
    local actor=obj("wickerbottom")
    actor.IsNear=function() return true end
    actor.GetDistanceSqToInst=function(_,v) return v.pos:DistSq(point(0,0)) end
    actor.components.eater={PrefersToEat=function(_,v) return v.components.edible end}
    actor.components.locomotor={GetRunSpeed=function() return 6 end}
    local inv=box(actor,slots)
    actor.components.inventory=inv; inv.itemslots=inv.slots; inv.equipslots={}
    function inv:GetOverflowContainer() return nil end
    function inv:Has(id,need)
        local n=0
        for _,v in pairs(self.slots) do if v.prefab==id then n=n+v.count end end
        return n>=need,n
    end
    local h
    h=House.new(actor,function(a) h.actionInFlight=a end,function(list,wanted)
        for _,a in ipairs(list) do if a.action==wanted then return a end end
    end)
    actor.components.playeractionpicker={GetSceneActions=function(_,target)
        local a={target=target,action=ACTIONS.RUMMAGE,success={},failed={}}
        function a:AddSuccessAction(f) self.success[#self.success+1]=f end
        function a:AddFailAction(f) self.failed[#self.failed+1]=f end
        return {a}
    end}
    h.stores,h.nearby,h.materialHome={},{},point(0,0)
    return h,inv
end
local function finish(h)
    local a=assert(h.actionInFlight); h.actionInFlight=nil
    if not a.validfn() then return false end
    a.target.components.container.open=h.actor
    for _,fn in ipairs(a.success) do fn() end
    assert(a.wickerContainerTransfer)()
    return a.wickerEffect
end
local function n(inv,id) return select(2,inv:Has(id,1)) end
local function stored(s,id) return Storage.CountIn(s.components.container,id) end
local edible={GetHunger=function() return 9 end,GetHealth=function() return 1 end,GetSanity=function() return 0 end}
local function crop(id,count)
    local v=item(id,count,{cookable={},edible=edible,perishable={GetPercent=function() return .8 end}})
    v.tags.weighable_OVERSIZEDVEGGIES=true
    return v
end

-- Cut grass joins the chest that already holds grass, stone goes beside
-- the flint, even though an emptier chest is nearer.
local h,inv=setup(6)
local empty,grassChest,stoneChest=store("treasurechest",4),store("treasurechest",4),store("treasurechest",4)
grassChest.pos,stoneChest.pos=point(5,0),point(6,0)
grassChest.components.container:put(item("cutgrass",6))
stoneChest.components.container:put(item("flint",3))
h.stores={empty,grassChest,stoneChest}
inv:put(item("cutgrass",9)); inv:put(item("rocks",4)); inv:put(item("log",5,{fuel={}}))
grassChest.components.container.slots[1].components.fuel={}
do
    local batch={intent="team",total={cutgrass=2,rocks=1}}
    h.cookJob=batch
    local candidate=assert(h:storagePlan(batch))
    assert(candidate.item.prefab=="log" and candidate.freesSlot,"protect ingredients even with a partial pack")
    batch.intent="sanity"
    assert(h:storagePlan(batch).item.prefab=="log","a personal recovery meal protects its bill as well")
    batch.total.log=1
    assert(not h:storagePlan(batch),"do not unload a batch to make room for itself")
    batch.total.log=nil
    h.cookJob=nil
    assert(not h:storagePlan(batch),"an interrupted job cannot keep clearing slots")
end
local plan=assert(h:storagePlan())
assert(plan.haul.units==18 and plan.haul.slots==3,"the haul counts every carried surplus unit")
-- One opening also stores the rest that belongs in the same chest.
local visits=0
for _=1,3 do if not h:deposit() then break end assert(finish(h)) visits=visits+1 end
assert(visits>=1 and visits<3,"chests holding several matches are filled in one visit")
local grassSlots=0
for _,v in pairs(grassChest.components.container.slots) do if v.prefab=="cutgrass" then grassSlots=grassSlots+1 end end
assert(n(inv,"cutgrass")==0 and stored(grassChest,"cutgrass")==15 and grassSlots==1,"grass stacks onto the existing stack")
assert(stored(stoneChest,"rocks")==4 and stored(empty,"rocks")==0,"stone joins the mineral chest")
assert(stored(grassChest,"log")==5,"logs join the fuel chest")
assert(h.unloadUntil and h.unloadUntil>now)
-- With no open stack, the chest holding the most of the same item wins,
-- then the one holding the most of the same category.
h,inv=setup(6)
local fewGrass,manyGrass,mixed=store("treasurechest",6),store("treasurechest",6),store("treasurechest",6)
fewGrass.components.container:put(item("cutgrass",20))
manyGrass.components.container:put(item("cutgrass",20)); manyGrass.components.container:put(item("cutgrass",20))
mixed.components.container:put(item("twigs",3)); mixed.components.container:put(item("rocks",4)); mixed.components.container:put(item("flint",2))
fewGrass.pos,manyGrass.pos,mixed.pos=point(1,0),point(9,0),point(1,0)
h.stores={fewGrass,mixed,manyGrass}
inv:put(item("cutgrass",7))
assert(h:storagePlan().entity==manyGrass,"grass joins the chest with the most grass")
print("PASS harvest materials stack onto matching stacks and join same-category chests")

-- Perishable crops keep the salt box ahead of a chest that already holds
-- the same crop; whole stone fruit has no spoil clock and goes to a chest.
h,inv=setup(4)
local chest=store("treasurechest",4)
chest.components.container:put(crop("potato",2))
local salt=store("saltbox",4,function(v) return v.components.perishable~=nil and v.components.cookable~=nil end)
local cold=store("icebox",4,function(v) return v.components.perishable~=nil end)
h.stores={cold,salt,chest}
inv:put(crop("potato",6)); inv:put(item("rock_avocado_fruit",3))
assert(h:deposit() and h.actionInFlight.target==salt and finish(h) and stored(salt,"potato")==6)
assert(h:deposit() and h.actionInFlight.target==chest and finish(h) and stored(chest,"rock_avocado_fruit")==3)
assert(not h:storagePlan())
print("PASS harvested crops to salt storage and whole stone fruit to a chest")

-- Ranking: keep harvesting while ripe plants remain, carry the haul home
-- once the round is over, and keep unloading at the stores.
local function rank(extra)
    local s={home=point(0,0),speed=5,homeDistance=0,foodSeconds=500,packSlots=10}
    for k,v in pairs(extra) do s[k]=v end
    s.surplus=s.storage~=nil
    local options=Decision.Rank(s)
    local byId={}
    for _,o in ipairs(options) do byId[o.id]=o end
    return options[1].id,byId.store
end
h,inv=setup(6)
chest=store("treasurechest",6); h.stores={chest}
inv:put(item("cutgrass",8)); inv:put(item("twigs",5))
plan=assert(h:storagePlan())
local ripe={entity=obj("grass"),distance=3,food=false,crop=false,staple=true,product="cutgrass"}
local first,option=rank({storage=plan,ripe=ripe})
assert(first=="harvest" and option.tier==1,"a small haul waits while the patch is still ripe")
first,option=rank({storage=plan,kitchen=true})
assert(first=="store" and option.tier==2 and option.reason=="put the harvest away at home","harvest round over")
first,option=rank({storage=plan,chore={id="resources"},resources={kind="CHOP",entity=obj("evergreen"),distance=10,urgency=45,seconds=8,reason="chop"}})
assert(first=="resources" and option.tier==1,"a supply round keeps chopping before the trip home")
first,option=rank({storage=plan,loot={entity=obj("seeds"),distance=4},field={action="sow",continuing=true,urgency=81,reason="sow"}})
assert(option.target.haulNow,"a stray seed on the ground does not keep the harvest in the pack")
first,option=rank({storage=plan,ripe=ripe,unloading=true})
assert(first=="store" and option.tier==2,"keep unloading while standing at the stores")
for i=1,3 do inv:put(item("flint",i)) end
plan=assert(h:storagePlan())
first,option=rank({storage=plan,ripe=ripe})
assert(plan.haul.slots>=4 and first=="harvest","a large haul still keeps picking while plants around are ripe")
first,option=rank({storage=plan,ripe=ripe,packSlots=0,full=true,capacityBlocked=true,spaceNeeded=false})
assert(first=="store" and option.tier==3,"a full pack must unload even if one crop still stacks")
first,option=rank({storage=plan,packSlots=1})
assert(first=="store" and option.urgency>=74,"once nothing is ripe the haul goes home")
first,option=rank({storage=plan,packSlots=0,full=true,capacityBlocked=true,spaceNeeded=false,ripeBlocked=true,
    field={action="sow",continuing=true,urgency=81,reason="sow"},chore={id="farm"}})
assert(first=="store" and option.target.haulNow and option.reason=="unload the harvest to keep picking",
    "ripe plants waiting for a slot send the harvest home before more field work")
-- Loose materials around home are tidied only when nothing else is due.
local litter={entity=obj("twigs"),distance=5}
first=rank({litter=litter})
assert(first=="tidy_ground","loose materials are picked up when the day is free")
first=rank({litter=litter,ripe=ripe})
assert(first=="harvest","ripe plants come before tidying")
first=rank({litter=litter,field={action="sow",continuing=true,urgency=81,reason="sow"}})
assert(first=="farm","field work comes before tidying")
local _,_,tidy=(function()
    local s={home=point(0,0),speed=5,homeDistance=0,foodSeconds=500,packSlots=10,litter=litter}
    for _,o in ipairs(Decision.Rank(s)) do if o.id=="tidy_ground" then return nil,nil,o end end
end)()
assert(tidy and tidy.tier==1 and tidy.urgency<=20,"tidying is the lowest chore")
do
    local s={home=point(0,0),speed=5,homeDistance=0,foodSeconds=500,packSlots=10,
        resources={kind="stone_fruit",entity=obj("rock_avocado_bush"),distance=3,urgency=68,seconds=4,reason="store the stone-fruit byproduct"},
        transplantFeed={kind="feed_transplant",entity=obj("bananabush"),distance=4,item="poop",urgency=60,seconds=4,reason="fertilize barren home bananabush"}}
    local found
    for _,o in ipairs(Decision.Rank(s)) do if o.id=="fertilize_transplant" then found=o end end
    assert(found and found.target.item=="poop","another resource chore does not hide feeding barren plants")
end
do
    -- Fertilizer in hand: feed the barren plants before the trip home, and
    -- the fertilizer is not unloaded as part of the harvest.
    h,inv=setup(6)
    chest=store("treasurechest",6); h.stores={chest}
    inv:put(item("cutgrass",8)); inv:put(item("spoiled_food",2))
    h.fertilizerNeed=2
    plan=assert(h:storagePlan())
    assert(plan.item.prefab=="cutgrass","fertilizer for barren plants stays in the pack")
    h.fertilizerNeed=0
    local feed={kind="feed_transplant",entity=obj("bananabush"),distance=4,item="spoiled_food",urgency=60,seconds=4,
        reason="fertilize barren home bananabush",held=true}
    local first=rank({storage=plan,transplantFeed=feed})
    assert(first=="fertilize_transplant","feed the plants on the spot before carrying the harvest home")
    feed.held=nil
    first=rank({storage=plan,transplantFeed=feed})
    assert(first=="store","without fertilizer in hand the harvest goes home first")
end
print("PASS a full pack unloads the harvest to keep picking; loose materials are tidied last")

-- A full pack frees room with the harvest, never the seeds carried for sowing.
h,inv=setup(2)
chest=store("treasurechest",6); h.stores={chest}
local sowing=crop("potato_seeds",3); sowing.tags.deployedfarmplant=true
inv:put(sowing); inv:put(item("cutgrass",4))
h.spaceFor=item("rock_avocado_fruit",1)
plan=assert(h:storagePlan())
assert(plan.item.prefab=="cutgrass","room is made with the harvest, not the sowing seeds")
h.spaceFor=nil
h.farmStatus="work"
inv.slots[2]=nil
h.chore={id="farm"}
plan=h:storagePlan()
assert(not plan or plan.item.prefab~="potato_seeds","during a field round her sowing seeds are not put away")
h.chore=nil
plan=h:storagePlan()
assert(plan and plan.item.prefab=="potato_seeds","outside a farm chore the seeds go back to storage")
h.farmStatus=nil
print("PASS a full pack frees room with the harvest, never the sowing seeds")
print("PASS haul ranking waits for the round, then carries the harvest home")

-- Fresh harvest: once the field's picking is done, the crops go into the
-- salt box or fridge ahead of the rest of the haul and of further field care.
h,inv=setup(6)
chest=store("treasurechest",6)
salt=store("saltbox",4,function(v) return v.components.perishable~=nil and v.components.cookable~=nil end)
h.stores={chest,salt}
inv:put(item("cutgrass",8)); inv:put(crop("potato",4))
plan=assert(h:storagePlan())
assert(plan.preserve and plan.item.prefab=="potato" and plan.entity==salt,"fresh food goes to cold storage first")
local function sequenced(field)
    local s={home=point(0,0),speed=5,homeDistance=0,foodSeconds=500,packSlots=10,storage=plan,surplus=true,field=field}
    local options=Decision.Rank(s,"farm")
    Decision.Sequence(s,options,{id="farm"})
    local byId={}
    for _,o in ipairs(options) do byId[o.id]=o end
    return options[1].id,byId.store
end
local tending={action="tend",continuing=true,urgency=82,reason="tend"}
first,option=sequenced(tending)
assert(first=="store" and option.priority>0 and option.reason=="keep the fresh harvest in cold storage","store the harvest before tending")
first,option=sequenced({action="harvest",continuing=true,urgency=87,reason="pick"})
assert(first=="farm" and option.priority==0,"keep picking while the field still has ripe crops")
-- Seeds she carries for sowing are not harvest to put back in the fridge.
h,inv=setup(6)
local fridge=store("icebox",4,function(v) return v.components.perishable~=nil end)
h.stores={fridge}
local seeds=crop("potato_seeds",3); seeds.tags.deployedfarmplant=true
inv:put(seeds)
local seedPlan=h:storagePlan()
assert(not (seedPlan and seedPlan.preserve),"seeds carried for sowing never get cold-storage priority")
first=select(1,(function() plan=seedPlan; return sequenced(tending) end)())
assert(first=="farm","sowing is not interrupted to put its seeds back")
h,inv=setup(6)
h.stores={chest,salt}
inv:put(item("cutgrass",8)); inv:put(crop("potato",4))
salt.components.container.numslots=0
plan=assert(h:storagePlan())
assert(not plan.preserve and plan.harvest,"a full salt box gives no cold-storage priority")
first,option=sequenced(tending)
assert(first=="store" and option.reason=="put the harvest away at home","the rest of the harvest still goes home between field steps")
h,inv=setup(6)
h.stores={store("treasurechest",4)}
inv:put(item("flint",3))
plan=assert(h:storagePlan())
first=sequenced(tending)
assert(first=="farm","carried materials that were not harvested wait for the field round")
print("PASS fresh harvest goes to cold storage between field steps")

-- Ripe plants at home go between routine field steps; a growth deadline
-- about to pass on the field goes first, and cooking is never interrupted.
local function homeFirst(field,chore)
    local s={home=point(0,0),speed=5,homeDistance=0,foodSeconds=500,packSlots=10,field=field,
        ripe={entity=obj("bananabush"),distance=6,food=true,crop=false,product="cave_banana"},chore=chore}
    local options=Decision.Rank(s,chore and chore.id)
    Decision.Sequence(s,options,chore)
    return options[1].id
end
assert(homeFirst({action="sow",continuing=true,urgency=81,reason="sow"},{id="farm"})=="harvest","ripe bushes before routine sowing")
assert(homeFirst({action="tend",continuing=true,urgency=94,deadlineDue=true,reason="tend"},{id="farm"})=="farm","a due growth stage goes first")
assert(homeFirst({action="sow",continuing=true,urgency=81,reason="sow"},{id="collect_dishes"})~="harvest","cooking is not interrupted for picking")
local s2={home=point(0,0),speed=5,homeDistance=0,foodSeconds=500,packSlots=10,chore={id="farm"},
    field={action="sow",continuing=true,urgency=81,reason="sow"},
    resources={kind="feed_transplant",entity=obj("grass"),item="poop",urgency=60,seconds=4,reason="fertilize barren home grass"}}
local o2=Decision.Rank(s2,"farm"); Decision.Sequence(s2,o2,s2.chore)
assert(o2[1].id=="fertilize_transplant","barren home plants are fed between routine field steps")
print("PASS ripe home plants are picked between routine field steps")

-- Tidy: with no home stock left to carry, put ordinary stackables and a
-- copy of something already stored away. Gear, books and a unique item stay.
h,inv=setup(8)
chest=store("treasurechest",6)
chest.components.container:put(item("beefalo_horn"))
h.stores={chest}
inv:put(item("silk",3)); inv:put(item("beefalo_horn")); inv:put(item("brush"))
inv:put(item("book_gardening",nil,{book={}})); inv:put(item("axe",nil,{tool={},equippable={}}))
inv:put(item("blue_cap_relic",nil)); inv.slots[6].tags.irreplaceable=true
-- The axe is the tool of the chore she just did.
require("wicker_item_use").Mark(h,inv.slots[5],"chop")
assert(not h:storagePlan(),"ordinary items are not part of a harvest haul")
plan=assert(h:storagePlan("tidy"))
option=select(2,rank({storage=plan}))
assert(plan.tidy and option.tier==1 and option.reason=="tidy the pack into home storage")
assert(h:deposit("tidy") and finish(h))
local loose=assert(h:storagePlan("tidy"))
assert(loose.ground and loose.item.prefab=="beefalo_horn")
assert(stored(chest,"beefalo_horn")==1,"no non-stackable bycatch on a chest visit")
assert(n(inv,"silk")==0 and n(inv,"beefalo_horn")==1)
assert(n(inv,"brush")==1 and n(inv,"book_gardening")==1 and n(inv,"axe")==1 and n(inv,"blue_cap_relic")==1)
assert(stored(chest,"silk")==3 and stored(chest,"beefalo_horn")==1)
print("PASS tidy puts away stackables and stored copies, keeps gear, books and unique items")

-- Largest compatible stack wins even when a smaller one can fit more.
do
    local home,bag=setup(6)
    local a,b,c=store("treasurechest",2),store("treasurechest",1),store("treasurechest",2)
    a.components.container:put(item("cutgrass",3))
    b.components.container:put(item("cutgrass",18))
    c.components.container:put(item("cutgrass",20))
    home.stores={a,b}
    bag:put(item("cutgrass",7))
    assert(home:storagePlan().entity==b)
    assert(home:deposit() and finish(home))
    assert(stored(b,"cutgrass")==20 and n(bag,"cutgrass")==5)
    assert(home:storagePlan().entity==a)
    home.stores[3]=c
    assert(home:storagePlan().entity==c)
    assert(home:deposit() and finish(home))
    assert(stored(c,"cutgrass")==25 and stored(a,"cutgrass")==3)
end
