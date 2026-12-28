-- Replays DST's NET -> workable completion -> inventory:GiveItem sequence.
-- An inventory delta by itself must not claim another player's catch.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
ACTIONS={NET={id="NET"},PICKUP={id="PICKUP"},PICK={id="PICK"},EQUIP={id="EQUIP"}}
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
FUELTYPE={CAVE="cave",BURNABLE="burnable"}
TUNING={TOTAL_DAY_TIME=480,SEG_TIME=30,DAY_SEGS_DEFAULT=10,DUSK_SEGS_DEFAULT=4,NIGHT_SEGS_DEFAULT=2}
local now=300
function GetTime() return now end
function Vector3(x,y,z)
    local p={x=x,y=y,z=z}
    function p:Get() return self.x,self.y,self.z end
    function p:DistSq(other) return (self.x-other.x)^2+(self.z-other.z)^2 end
    function p:Dist(other) return math.sqrt(self:DistSq(other)) end
    return p
end
local serial=0
local function ent(id,x)
    serial=serial+1
    local v={prefab=id,GUID=serial,components={},tags={},events={},pos=Vector3(x or 0,0,0)}
    v.Transform={GetWorldPosition=function() return v.pos:Get() end}
    function v:GetPosition() return self.pos end
    function v:GetDistanceSqToInst(other) return self.pos:DistSq(other.pos) end
    function v:IsValid() return not self.removed end
    function v:IsInLimbo() return self:HasTag("INLIMBO") end
    function v:IsNear(other,r) return self:GetDistanceSqToInst(other)<=r*r end
    function v:HasTag(t) return self.tags[t]==true end
    function v:HasAnyTag(...) for _,t in ipairs({...}) do if self:HasTag(t) then return true end end; return false end
    function v:ListenForEvent(event,fn) self.events[event]=self.events[event] or {}; table.insert(self.events[event],fn) end
    function v:PushEvent(event,data) for _,fn in ipairs(self.events[event] or {}) do fn(self,data) end end
    return v
end
local Fuel=require("wicker_light_fuel")
local area={}
TheSim={FindEntities=function(_,x,y,z,r,required,omit,any)
    local list={}
    for _,v in ipairs(area) do
        local match=v:IsValid() and (v.pos.x-x)^2+(v.pos.z-z)^2<=r*r
        for _,tag in ipairs(required or {}) do match=match and v:HasTag(tag) end
        for _,tag in ipairs(omit or {}) do match=match and not v:HasTag(tag) end
        if any then
            local found=false; for _,tag in ipairs(any) do found=found or v:HasTag(tag) end
            match=match and found
        end
        if match then list[#list+1]=v end
    end
    return list
end}
local function world(saved)
    POPULATING=true
    TheWorld=ent("forest")
    TheWorld.ismastersim=true
    TheWorld.state={isnight=true,isday=false,isdusk=false,isfullmoon=false,isnewmoon=false,time=.9,timeinphase=.2}
    TheWorld.Map={IsPassableAtPoint=function() return true end,IsPointNearHole=function() return false end,
        IsAboveGroundAtPoint=function() return true end}
    TheWorld.Pathfinder={IsClear=function() return true end}
    TheWorld.components.wicker_hearth={targets={},reserves={}}
    TheWorld.components.wicker_survivor={}
    TheWorld.net={components={clock={untilNight=180,untilDay=48,GetTimeUntilPhase=function(c,phase)
        return phase=="day" and c.untilDay or c.untilNight
    end}}}
    Fuel.TrackWorld(TheWorld)
    if saved then TheWorld:OnPreLoad({}) end
end
local function inventoryItem(id,x,n)
    local v=ent(id,x)
    v.tags._inventoryitem=true
    v.components.inventoryitem={canbepickedup=true,cangoincontainer=true}
    function v.components.inventoryitem:IsHeldBy(actor) return self.owner==actor end
    v.units=n or 1
    v.components.stackable={StackSize=function() return v.units end}
    return v
end
local function flies(x)
    local v=inventoryItem("fireflies",x)
    v.tags.NET_workable=true
    v.components.workable={CanBeWorked=function() return not v.hidden and not v.components.inventoryitem.owner and v:IsValid() end,
        GetWorkAction=function() return ACTIONS.NET end,GetWorkLeft=function() return 1 end}
    v.components.inventoryitem.canbepickedup=false
    v.components.inventoryitem.canbepickedupalive=true
    v.components.fuel={fueltype=FUELTYPE.CAVE,fuelvalue=180}
    Fuel.TrackFireflies(v)
    return v
end
local function loose(id,x,n)
    local v=inventoryItem(id,x,n)
    v.components.fuel={fueltype=id=="log" and FUELTYPE.BURNABLE or FUELTYPE.CAVE,fuelvalue=90}
    return v
end
local function lamp(id,slot,seconds,max)
    local v=inventoryItem(id)
    v.components.equippable={equipslot=slot,IsRestricted=function() return false end}
    -- Stock miner hats and lanterns accept fuel; a torch does not.
    v.components.fueled={currentfuel=seconds,maxfuel=max,rate=1,rate_modifiers={Get=function() return 1 end},fueltype=FUELTYPE.CAVE,
        accepting=id~="torch",
        GetPercent=function(f) return f.currentfuel/f.maxfuel end,IsEmpty=function(f) return f.currentfuel<=0 end,
        CanAcceptFuelItem=function(_,item) return item.components.fuel and item.components.fuel.fueltype==FUELTYPE.CAVE end}
    return v
end
local reserved,stored={},{}
local home=Vector3(0,0,0)
local actor=ent("wickerbottom",35)
local teammate=ent("wilson",35)
actor.tags.player,teammate.tags.player=true,true
actor.IsInLight=function() return true end
actor.components.combat={IsAlly=function() return false end}
actor.components.locomotor={GetRunSpeed=function() return 6 end}
local inv={equipslots={},pockets={},capacity=1}
actor.components.inventory=inv
function inv:GetEquippedItem(slot) return self.equipslots[slot] end
function inv:FindItems(fn)
    local result={}
    for _,slots in ipairs({self.equipslots,self.pockets}) do
        for _,v in pairs(slots) do if fn(v) then result[#result+1]=v end end
    end
    return result
end
function inv:FindItem(fn) return self:FindItems(fn)[1] end
function inv:Has(id,need)
    local n=0
    for _,v in ipairs(self:FindItems(function(i) return i.prefab==id end)) do n=n+v.units end
    return n>=need,n
end
function inv:CanAcceptCount(v,n) return math.min(n or v.units,self.capacity) end
local h={actor=actor,available=function(_,v) return v:IsValid() end}
function h:eachStock(fn)
    for _,v in pairs(inv.pockets) do fn(v,true) end
    for _,v in pairs(stored) do fn(v,false) end
end
function h:counts()
    local c={}
    self:eachStock(function(v) c[v.prefab]=(c[v.prefab] or 0)+v.units end)
    return c
end
function h:target(id,default) return TheWorld.components.wicker_hearth.targets[id] or default end
function h:reserved(id) return reserved[id] or 0 end
function h:held(id) return inv:FindItem(function(v) return v.prefab==id end) end
function h:canReceive() return inv.capacity>0 end
function h:action(v,action,tool,valid,settled,label)
    if valid and not valid() then return false end
    self.pending={target=v,action=action,tool=tool,valid=valid,settled=settled,label=label}
    return true
end
function h:inventoryAction(v,action) self.pending={target=v,action=action}; return true end
local bulb=loose("lightbulb",51)
local plant=ent("flower_cave",47)
plant.tags.pickable=true
plant.components.pickable={product="lightbulb",caninteractwith=true,CanBePicked=function() return true end}
local hat=lamp("minerhat",EQUIPSLOTS.HEAD,65,480)
local torch=lamp("torch",EQUIPSLOTS.HANDS,110,110)
torch.components.burnable={IsBurning=function() return true end}
local net=inventoryItem("bugnet")
net.tags.NET_tool=true
net.components.tool={CanDoAction=function(_,act) return act==ACTIONS.NET end}
net.components.equippable={equipslot=EQUIPSLOTS.HANDS,IsRestricted=function() return false end}
local s={home=home,speed=6}
local function observe(...)
    area={...}; h.nearby=area; h.pending=nil;h.bulbSight=nil;s.counts=h:counts()
    return Fuel.Observe(h,s,area)
end
local function decision(method,...)
    local p=assert(observe(...),"missing fuel task: "..method)
    assert(p.kind=="light_fuel" and p.method==method and p.reason and p.seconds>0 and p.urgency>0,"unexpected fuel plan")
    return p
end
world(false)
inv.equipslots={head=hat,hands=net}
-- The resource scan is cached across several actions. A native farm PICK or
-- stone-fruit MINE may remove its entity before the next lighting observation.
do
    local crop,shell=ent("farm_plant_potato"),ent("rock_avocado_fruit")
    local removedBulb=loose("lightbulb",36)
    for _,v in ipairs({crop,shell,removedBulb}) do
        v.removed=true
        v.GetPosition=function() error("attempted to read a removed native Transform") end
    end
    assert(not observe(crop,shell))
    assert(not Fuel.Observe(h,s,{crop,shell}),"a second observer tick ignores the same consumed shell")
    h.bulbSight={origin=actor:GetPosition(),untilTime=GetTime()+2,items={removedBulb}}
    assert(not Fuel.NearbyBulbs(h,s),"no local route to a bulb already merged into a stack")
    h.bulbSight=nil
end
local wild=flies(42)
local initialSave={}; wild:OnSave(initialSave)
assert(initialSave.wickerWildFireflies==true)
assert(Fuel.IsSupply(hat,bulb) and Fuel.IsSupply(hat,loose("slurtleslime")))
assert(not Fuel.IsSupply(hat,loose("log")) and not Fuel.IsSupply(hat,loose("winter_ornament_light1")))
local blocked=loose("lightbulb")
blocked.components.inventoryitem.islockedinslot=true
assert(not Fuel.IsSupply(hat,blocked))
local plan=decision("catch",wild)
assert(plan.entity==wild and plan.item=="fireflies" and plan.roundTrip>plan.seconds)
assert(decision("pick",wild,plant).entity==plant)
assert(decision("pickup",wild,bulb).entity==bulb)
AllRecipes={}; GetValidRecipe=function(name) return AllRecipes[name] end
inv.equipslots.hands=nil
assert(not observe(wild),"cannot net fireflies without a net or obtainable recipe")
inv.equipslots.hands=net
stored[1]=loose("slurtleslime")
assert(not observe(wild),"an accessible alternative charge avoids netting a swarm")
assert(observe(plant,bulb),"collect bulbs for the home pantry while other lighting fuel exists")
reserved.slurtleslime=1
assert(decision("pick",wild,plant).entity==plant,"preserve the team's last reserved charge")
stored,reserved={},{}
-- If holding the only light, equipping the net would darken the trip.
inv.equipslots={hands=torch}; inv.pockets={hat,net}
hat.components.fueled.currentfuel=1
assert(not observe(wild),"the net displaces the only usable hand light")
assert(decision("pickup",bulb).entity==bulb,"the torch can stay equipped for ground pickup")
hat.components.fueled.currentfuel=65
plan=decision("catch",wild)
assert(Fuel.Work(h,s,plan) and h.pending.action==ACTIONS.EQUIP and h.pending.target==hat)
inv.equipslots.head=hat; inv.pockets={net}
plan=decision("catch",wild)
assert(Fuel.Work(h,s,plan) and h.pending.action==ACTIONS.EQUIP and h.pending.target==net)
inv.equipslots.hands=net; inv.pockets={}
-- Enough head light for the approach alone does not cover the journey home.
hat.components.fueled.currentfuel=10
assert(not observe(wild))
hat.components.fueled.currentfuel=65
local clock=TheWorld.net.components.clock
clock.untilDay=1
assert(not observe(wild),"the swarm fades before arrival")
clock.untilDay=48
local fence=ent("wall_stone",43); fence.tags.structure=true
assert(not observe(flies(10)) and not observe(wild,fence),"leave settlement lighting in place")
local wolf=ent("hound",18); wolf.tags.hostile=true
assert(not observe(wild,wolf),"the route home is occupied")
s.hounds=true; assert(not observe(wild)); s.hounds=false
-- Original saves have no proof of wild provenance. Restore only an explicit
-- saved wild instance; a player-picked or re-dropped swarm remains protected.
world(true)
local unknown=flies(45); unknown:OnLoad({})
assert(not observe(unknown))
local saved=flies(45); saved:OnLoad(initialSave)
assert(decision("catch",saved).entity==saved)
saved:PushEvent("onpickup",{owner=teammate}); saved:PushEvent("onputininventory",teammate)
saved:PushEvent("ondropped")
local savedAgain={}; saved:OnSave(savedAgain)
assert(savedAgain.wickerWildFireflies==false and not observe(saved))
local returned=flies(45); returned:OnLoad(savedAgain); assert(not observe(returned))
POPULATING=false
local function act(swarm)
    local p=decision("catch",swarm)
    assert(Fuel.Work(h,s,p))
    local a=h.pending
    assert(a.action==ACTIONS.NET and a.tool==net and a.target==swarm and a.valid())
    return a
end
local function give(v,owner)
    v:PushEvent("onpickup",{owner=owner})
    v.components.inventoryitem.owner=owner
    if owner==actor then inv.pockets[#inv.pockets+1]=v end
    v:PushEvent("onputininventory",owner)
end
wild=flies(42); local action=act(wild)
TheWorld.components.hounded={GetWarning=function() return true end,GetAttacking=function() return false end}
assert(not action.valid(),"cancel queued NET on a new native hound warning")
TheWorld.components.hounded=nil
action=act(wild); wild.hidden=true
assert(not action.valid() and not action.settled(),"faded swarm did not add fuel")
wild.hidden=false; action=act(wild)
give(wild,actor)
assert(action.settled(),"native capture into free pocket")
inv.pockets={}
-- GiveItem invokes OnPickup before stack merging, then the donor is removed.
-- A prior reserved stack allows checking a new capture despite stored fuel.
local pile=flies(0); give(pile,actor); reserved.fireflies=1
wild=flies(42); action=act(wild)
wild:PushEvent("onpickup",{owner=actor}); wild.removed=true
pile.units=2; pile:PushEvent("stacksizechange",{stacksize=2})
assert(action.settled(),"native capture merged into the reserved carried stack")
inv.pockets={}; reserved={}
wild=flies(42); action=act(wild); give(wild,teammate); give(flies(0),actor)
assert(not action.settled(),"unrelated stock increase cannot confirm another player's catch")
inv.pockets={}
-- OnPickup runs before GiveItem knows a target fits. An unrelated stack can
-- arrive in the same tick even though this exact swarm landed back on ground.
wild=flies(42); action=act(wild)
wild:PushEvent("onpickup",{owner=actor}); wild:PushEvent("ondropped")
give(flies(0),actor)
assert(not action.settled(),"refused, re-dropped target counted as a successful catch")
print("PASS native lighting-fuel sourcing, night return, net hand occupancy, settlement protection, save provenance and exact capture")
-- An abundance of other fuel does not fill the separate bulb pantry.
world(false);area={};h.bulbSight=nil;inv.pockets={};inv.equipslots={}
TheWorld.state.isnight=false;TheWorld.state.isday=true
stored={};reserved={}
local stock=loose("lightbulb",0,6)
stored={stock}
assert(Fuel.BulbReserve(h)==2 and Fuel.BulbGap(h)==0 and not observe(plant))
reserved.lightbulb=5
assert(Fuel.BulbReserve(h)==7 and decision("pick",plant),"five team bulbs and two lighting charges are protected separately")
reserved={};stored={}
assert(decision("pick",plant),"harvested even with no miner hat, ready for the future lamp")
actor.pos=Vector3(80,0,0);h.bulbSight=nil
assert(not observe(),"one previously observed plant does not justify a dedicated return trip")
assert(not observe(plant),"remote flower is only a remembered location")
actor.pos=plant.pos;h.bulbSight=nil
assert(not observe(),"an absent flower is removed when revisited")
TUNING.PERISH_GLOBAL_MULT=1
stock.GetIsWet=function() return false end
stock.components.perishable={perishremainingtime=5,GetLocalMultiplier=function()return 1 end}
stored={stock}
assert(Fuel.BulbGap(h)==2,"replace the two lighting charges when the existing stock will soon rot")
stored[2]=loose("lightbulb",0,2)
assert(Fuel.BulbGap(h)==0,"replacement stops once usable charges are present")
stored={}
local harvest=decision("pick",plant)
assert(Fuel.NearbyBulbs(h,s) and Fuel.Work(h,s,harvest))
plant.components.pickable.CanBePicked=function() return false end
inv.pockets={loose("lightbulb")}
assert(not h.pending.settled({wickerPicked=false}) and h.pending.settled({wickerPicked=true}),
    "a teammate's harvest and unrelated bag increase cannot count as this actor's action")
print("PASS home stockpile, protected replacement charges, remembered plants and native pick receipt")

-- A full-size cave trip consumes scarce fridge and pocket space. Native
-- CanAcceptCount on an empty slot would accept an already-formed stack of
-- any caller-specified size, so the plan must count the individual slots.
local function batchContainer(slots,accept,contents)
    local c={slots=contents or {},acceptsstacks=true,itemtestfn=accept}
    function c:GetNumSlots() return slots end
    function c:GetItemInSlot(i) return self.slots[i] end
    function c:CanTakeItemInSlot(item,i) return not self.itemtestfn or self:itemtestfn(item,i) end
    function c:IsOpenedByOthers() return self.occupied end
    return c
end
local function group(n)
    local v=loose("lightbulb",0,n)
    local stack=v.components.stackable
    stack.maxsize=40
    function stack:CanStackWith(item) return item.prefab==v.prefab and item.skinname==v.skinname end
    function stack:RoomLeft() return 40-v.units end
    return v
end
local function acceptsBulbs(_,item) return item.prefab=="lightbulb" end
package.loaded.containers={params={icebox={itemtestfn=acceptsBulbs}}}
local targets=TheWorld.components.wicker_hearth.targets
local main=batchContainer(1)
local bag=batchContainer(1)
local refrigerator=ent("icebox",0)
local cold=batchContainer(3,acceptsBulbs)
refrigerator.components.container=cold
function main:GetOverflowContainer() return bag end
actor.components.inventory=main
h.stores={refrigerator};h.materialHome=home
function h:eachStock(fn)
    for _,c in ipairs({main,bag,cold}) do
        for _,v in pairs(c.slots) do fn(v,c~=cold) end
    end
end
function h:held(id)
    for _,c in ipairs({main,bag}) do for _,v in pairs(c.slots) do if v.prefab==id then return v end end end
end
local function batch(n,p,c)
    local amount,pack,fridge=Fuel.ExpeditionBatch(h,h:counts())
    assert(amount==n and pack==p and fridge==c,
        ("wrong batch/dry bag/fridge: %d/%d/%d expected %d/%d/%d"):format(amount,pack,fridge,n,p,c))
end
assert(Fuel.BulbGoal(h)==80)
do
    assert(Fuel.LightingBatch(h,{})==0)
    local f=hat.components.fueled
    local old=f.currentfuel
    main.equipslots={head=hat}
    TUNING.MED_LARGE_FUEL=60
    f.currentfuel=f.maxfuel
    local refill=Fuel.LightingBatch(h,{})
    assert(refill==80,"plan two stacks before draining a full lamp")
    bag.slots[1]=loose("twigs",0,40)
    assert(Fuel.LightingBatch(h,{lightbulb=1})==40,"reserve is not new harvest")
    bag.slots={}
    cold.slots={group(36),group(40)}
    assert(Fuel.LightingBatch(h,{})==40)
    cold.slots={}
    assert(Fuel.LightingBatch(h,{lightbulb=refill})==0)
    cold.slots={group(39),group(40),group(40)}
    assert(Fuel.LightingBatch(h,{})==0,"no tiny outing for one empty space")
    cold.slots={}
    targets.lightbulb=0
    assert(Fuel.LightingBatch(h,{})==0)
    targets.lightbulb=nil
    f.currentfuel=old
    TUNING.MED_LARGE_FUEL=nil
    main.equipslots={}
end
batch(80,80,120)
bag.slots[1]=loose("twigs",0,40)
batch(40,40,120)
main.slots[1]=group(1)
batch(0,39,120)
main.slots={};bag.slots={}
cold.slots={loose("carrot",0,40),loose("corn",0,40),group(1)}
batch(0,80,39)
cold.slots={group(39),group(40)}
batch(0,80,41)
cold.slots={group(40)}
batch(40,80,80)
cold.slots={group(40),group(1)}
batch(0,80,79)
cold.slots={}
cold.occupied=true;batch(0,80,0);cold.occupied=nil
cold.itemtestfn=function()return false end
batch(0,80,0)
cold.itemtestfn=acceptsBulbs
bag.itemtestfn=function()return false end
batch(40,40,120)
bag.itemtestfn=nil
targets.lightbulb=0;assert(Fuel.ExpeditionBatch(h)==0 and Fuel.BulbGap(h,h:counts())==2,
    "an explicit zero disables outings and preserves only nearby emergency lighting supplies")
targets.lightbulb=12;batch(40,80,120)
cold.slots={group(11)};batch(0,80,109)
print("PASS 40/80 bulb expeditions, stock trigger, protected and filtered storage, packed slots and explicit disable")

targets.lightbulb=nil
cold.slots={};bag.slots={};main.slots={};main.equipslots={head=hat}
actor.pos=home
function main:Has(name,n)
    local total=0
    for _,c in ipairs({main,bag}) do for _,v in pairs(c.slots) do if v.prefab==name then total=total+v.units end end end
    return total>=n,total
end
function main:CanAcceptCount(_,n) return n end
function cold:CanAcceptCount(_,n) return n end
function h:atContainer(_,transfer,valid)
    assert(valid());self.depositedAction={}
    return transfer(self.depositedAction)
end
function main:MoveItemFromCountOfSlot(i,_,n)
    local v=self.slots[i];if not v or n>v.units then return end
    v.units=v.units-n;if v.units==0 then self.slots[i]=nil end
    for j=1,3 do
        local pile=cold.slots[j]
        if not pile or pile.prefab=="lightbulb" and pile.units<40 then
            pile=pile or group(0);cold.slots[j]=pile
            local add=math.min(40-pile.units,n);pile.units=pile.units+add;n=n-add
            if n==0 then return end
        end
    end
end
bag.MoveItemFromCountOfSlot=main.MoveItemFromCountOfSlot
local bed={}
for i=1,41 do
    local flower=ent("flower_cave_double",3+i%8)
    flower.pos.z=math.floor(i/8)
    flower.tags.pickable=true;flower.ripe=true
    flower.components.pickable={product="lightbulb",numtoharvest=2,caninteractwith=true,
        CanBePicked=function() return flower.ripe end}
    bed[#bed+1]=flower
end
local function seeBed() return observe(unpack(bed)) end
local current=assert(seeBed())
assert(current.method=="pick" and current.surfaceBatch.goal==80 and current.urgency>72)
local decisions=require("wicker_decision")
local scene={home=home,speed=6,homeDistance=7,foodSeconds=400,resources=current,ripe={distance=1},surplus=true,
    full=true,storage={makesRoom=true}}
assert(decisions.Rank(scene)[1].id=="resources","grass, twigs and optional storage do not split the full group")
scene.plant={stageLeft=10}
assert(decisions.Rank(scene)[1].id=="tend","an actual crop deadline still wins")
scene.danger="pursuit"
assert(decisions.Rank(scene)[1].id=="survive_pursuit")
local roundID=current.stockSite
local received=0
for i=1,40 do
    current=assert(seeBed())
    assert(current.stockSite==roundID and current.method=="pick" and Fuel.Work(h,s,current))
    local action=h.pending
    assert(action.label=="PICK_SURFACE_LIGHTBULBS" and action.valid())
    if i==2 then
        s.hounds=true;assert(not action.valid() and not seeBed());s.hounds=false
        assert(TheWorld.components.wicker_survivor.surfaceBulbs.picked==2)
    end
    action.target.ripe=false
    local c=received<40 and main or bag
    local pile=c.slots[1] or group(0);c.slots[1]=pile
    pile.units=pile.units+2;received=received+2
    assert(not action.settled({wickerPicked=false}) and action.settled({wickerPicked=true}))
    assert(not action.settled({wickerPicked=true}),"a repeated observation cannot count one pick twice")
    if i==3 then
        local old=TheWorld.components.wicker_survivor.surfaceBulbs
        local reloaded={}
        for k,v in pairs(old) do assert(type(v)=="number");reloaded[k]=v end
        TheWorld.components.wicker_survivor.surfaceBulbs=reloaded
        h.bulbSight=nil
    end
end
for i=1,2 do
    local delivery=assert(seeBed());assert(delivery.method=="chill" and delivery.stockSite==roundID)
    assert(Fuel.Work(h,s,delivery))
end
local _,remaining=main:Has("lightbulb",1)
assert(cold.slots[1].units+cold.slots[2].units==78 and remaining==2)
assert(h.depositedAction.wickerBulbBatchDone and not TheWorld.components.wicker_survivor.surfaceBulbs)
local sparse=bed[#bed];sparse.ripe=true;sparse.pos=Vector3(16,0,0)
cold.slots[1].units=cold.slots[1].units-1
assert(not observe(sparse),"79 stored and a distant single flower do not launch a trip")
sparse.pos=Vector3(4,0,0)
assert(observe(sparse).surfaceBatch==nil,"a convenient ripe flower stays available without starting a trip")
print("PASS continuous surface flower bed harvest, reload and pursuit interruption, grouped native picks and refrigerated delivery")

-- A player's exact request bypasses the autonomous threshold and counts
-- units physically transferred to a home ice box. Existing stock earns no credit.
h.playerOrder={id=7,kind="bulbs",quantity=17,remaining=17}
TheWorld.components.wicker_survivor.playerOrder=h.playerOrder
cold.slots={group(40),group(40)}
-- No lamp on her either: worn gear counts as carried, as in Stock:held.
main.slots={};bag.slots={};main.equipslots={}
targets.lightbulb=0
batch(17,80,40)
assert(h.playerOrder.remaining==17)
main.slots[1]=group(25)
local amt=require("wicker_storage").Put(h,main,1,main.slots[1],refrigerator,25)
assert(amt==17 and cold.slots[3].units==17 and h.playerOrder.remaining==0)
local done=require("wicker_command_chores").Work(h,s,h.playerOrder)
assert(done=="done" and main.slots[1].units==8)
h.playerOrder={id=8,kind="bulbs",quantity=130,remaining=130}
TheWorld.components.wicker_survivor.playerOrder=h.playerOrder
main.slots={};cold.slots={}
batch(80,80,120)
h.playerOrder.remaining=13;batch(13,80,120)
print("PASS arbitrary requested bulb counts, explicit restock with a full target, actual cold delivery, multiple trips")

-- A requested refrigerated unit and two trail charges share the same trip,
-- even with just one free unit in the home box. Native Storage.Put credits
-- only what leaves the bag and arrives in that ice box.
local findHeld=h.held
function h:held(name)
    for _,v in pairs(main.equipslots) do if v.prefab==name then return v end end
    return findHeld(self,name)
end
main.equipslots={head=hat};main.slots={};bag.slots={}
cold.slots={group(40),group(40),group(39)}
h.playerOrder={id=9,kind="bulbs",quantity=1,remaining=1}
TheWorld.components.wicker_survivor.playerOrder=h.playerOrder
batch(3,80,1)
main.slots[1]=group(1);batch(2,79,1)
main.slots[1].units=2;batch(1,78,1)
main.slots[1].units=3;batch(0,77,1)
assert(require("wicker_command_chores").Work(h,s,h.playerOrder))
assert(h.playerOrder.remaining==0 and cold.slots[3].units==40 and main.slots[1].units==2)
print("PASS one-unit order uses one supply trip and returns with two protected lighting charges")
