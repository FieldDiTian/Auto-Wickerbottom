-- Exercise the actual quill admission, handover and scheduler contract without
-- a network client. UI/SG integration is exercised in the private LAN fixture.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Orders=require("wicker_player_orders")
local Decision=require("wicker_decision")
local state={}
local now=0
GetTime=function() return now end
FOODTYPE={VEGGIE="VEGGIE",MEAT="MEAT"}
function Vector3(x,y,z) return {x=x,y=y,z=z} end
TheWorld={components={wicker_survivor=state},Map={CanCastAtPoint=function(_,p,always,water,radius)
    assert(not always and not water and radius==0)
    return p.x>=0 and p.z~=5
end}}
local function entity(prefab)
    return {prefab=prefab,components={},IsValid=function()return true end,HasTag=function()return false end}
end
local function item(name,n)
    local v=entity(name)
    v.components.inventoryitem={GetGrandOwner=function(ii)return ii.owner end}
    v.components.stackable={n=n,StackSize=function(t)return t.n end,
        Get=function(t,count) assert(count<t.n);t.n=t.n-count;return item(name,count) end}
    return v
end
local function inventory(p)
    local inv={slots={},GetNumSlots=function()return 6 end,
        GetItemInSlot=function(t,i)return t.slots[i] end,CanAcceptCount=function(_,_,n)return n end,
        GetOverflowContainer=function(t)return t.bag end,GetActiveItem=function()end,IsItemEquipped=function()return false end}
    function inv:Has(id)
        local n=0
        for _,v in pairs(self.slots) do if v.prefab==id then n=n+v.components.stackable.n end end
        return n>0,n
    end
    function inv:RemoveItem(v)
        for k,row in pairs(self.slots) do if v==row then
            self.slots[k]=nil;v.components.inventoryitem.owner=nil;return v
        end end
        if self.bag then return self.bag:RemoveItem(v) end
    end
    function inv:GiveItem(v)
        for i=1,6 do if not self.slots[i] then self.slots[i]=v;v.components.inventoryitem.owner=p;return true end end
        error("unexpected full pack")
    end
    return inv
end
local function player(name)
    local p=entity(name)
    p.userid=name;p.IsNear=function()return true end;p.PushEvent=function()end
    p.DoTaskInTime=function() return {Cancel=function()end} end
    p.components.inventory=inventory(p)
    p.components.health={IsDead=function()return false end}
    return p
end
local wilson=player("Wilson")
local quill=item("wicker_command_quill",1)
quill._wickerGuideActive=true
wilson.components.inventory:GiveItem(quill)
local other=player("Willow")
local second=item("wicker_command_quill",1)
other.components.inventory:GiveItem(second)
state.actor=player("Wickerbottom")
local function issue(kind,args)
    return Orders.Issue(wilson,quill,kind,args or {})
end
package.loaded.wicker_command_field={IsSeed=function(v)return v.prefab=="dragonfruit_seeds" end}
package.loaded.wicker_pig_village={Trip=function()return nil end}
local seeds=item("dragonfruit_seeds",12)
local bag=inventory(wilson);wilson.components.inventory.bag=bag
bag:GiveItem(seeds)
local randomSeeds=item("seeds",4)
local dish=item("ratatouille",2)
dish.HasTag=function(_,tag) return tag=="preparedfood" end
dish.components.edible={foodtype=FOODTYPE.VEGGIE}
local mixed=item("mixed_dish",2)
mixed.components.edible={foodtype=FOODTYPE.MEAT,secondaryfoodtype=FOODTYPE.VEGGIE}
local locked=item("petals",2)
locked.components.edible={foodtype=FOODTYPE.VEGGIE}
locked.components.inventoryitem.islockedinslot=true
for _,v in ipairs({randomSeeds,dish,mixed,locked}) do bag:GiveItem(v) end
assert(Orders.SupplyList(wilson,quill,"plant")=="2/1/dragonfruit_seeds")
assert(Orders.SupplyList(wilson,quill,"manure")=="2/3/ratatouille")
assert(not Orders.SupplyList(other,quill,"plant"))
local function prepare()
    return Orders.PrepareSeeds(wilson,quill,seeds,4)
end
local function plant(token,overrides)
    local args={item=seeds,quantity=4,x=10,z=0,seedToken=token}
    for key,value in pairs(overrides or {}) do args[key]=value end
    return issue("plant",args)
end
assert(not plant(nil))
assert(not Orders.PrepareSeeds(other,quill,seeds,4))
assert(not Orders.PrepareSeeds(wilson,quill,seeds,13))
assert(not Orders.PrepareSeeds(wilson,quill,randomSeeds,2))
assert(not Orders.PrepareSeeds(wilson,quill,"bad",1))
wilson.IsNear=function()return false end
assert(not prepare() and not issue("manure",{item=dish,quantity=2}))
wilson.IsNear=function()return true end
local token=assert(prepare())
assert(not plant(token,{x=-1}))
assert(not plant(token,{z=5}),"obstructed ground must not spend the selected seeds")
assert(not plant(token,{quantity=5}))
assert(not plant(token+1))
local backupGuide=item("wicker_command_quill",1)
wilson.components.inventory:GiveItem(backupGuide)
assert(not Orders.Issue(wilson,backupGuide,"plant",{item=seeds,quantity=4,x=10,z=0,seedToken=token}))
local replacement=item("dragonfruit_seeds",4)
wilson.components.inventory:GiveItem(replacement)
assert(not plant(token,{item=replacement}))
local original=state.actor
state.actor=player("replacement")
assert(not plant(token))
state.actor=original
quill._wickerAimGeneration=1
assert(not plant(token),"a dropped and reacquired Guide invalidates the handoff")
token=assert(prepare())
Orders.CancelSeeds(wilson,quill,token)
assert(not plant(token))
token=assert(prepare())
now=now+121
assert(not plant(token))
token=assert(prepare())
seeds.components.stackable.n=2
assert(not plant(token),"recheck the actual count after the plot was selected")
seeds.components.stackable.n=12
token=assert(prepare())
bag:RemoveItem(seeds)
assert(not plant(token),"taking a prepared stack out of the pack must invalidate the handoff")
bag:GiveItem(seeds)
local pack=state.actor.components.inventory
pack.CanAcceptCount=function()return 3 end
assert(not plant(assert(prepare())))
assert(seeds.components.stackable.n==12 and not state.playerOrder)
pack.CanAcceptCount=function(_,_,n)return n end
token=assert(prepare())
wilson.IsNear=function()return false end
assert(plant(token),"native ground cast can finish away from the initial handoff")
wilson.IsNear=function()return true end
assert(state.playerOrder.remaining==4 and state.playerOrder.x==10 and seeds.components.stackable.n==8)
assert(not issue("plant",{item=seeds,quantity=4,x=10,z=0}))
assert(select(2,pack:Has("dragonfruit_seeds"))==4)
assert(not Orders.Issue(other,second,"cancel",{}))
assert(not Orders.Issue(other,quill,"status",{}))
assert(issue("status"))
other.components.inventory:GiveItem(wilson.components.inventory:RemoveItem(quill))
assert(not issue("cancel") and not state.playerOrder.cancel)
assert(Orders.Issue(other,quill,"cancel",{}) and state.playerOrder.cancel)
wilson.components.inventory:GiveItem(other.components.inventory:RemoveItem(quill))
assert(Orders.Work({}, {},state.playerOrder)=="completed" and state.playerOrder==nil)
assert(not plant(token),"a completed handoff cannot be replayed")
assert(select(2,pack:Has("dragonfruit_seeds"))==4 and seeds.components.stackable.n==8)
for _,n in ipairs({0,1.5,1000,0/0,math.huge}) do assert(not issue("bulbs",{quantity=n})) end
assert(issue("bulbs",{quantity=57}))
assert(state.playerOrderSerial==2 and state.playerOrder.remaining==57)
local s={speed=6,home={},homeDistance=0,foodSeconds=80,field=true,need="hunger",playerOrder=state.playerOrder}
assert(Decision.Rank(s)[1].id=="player_order")
s.commandSurvival=true
assert(Decision.Rank(s)[1].id=="player_order")
s.commandSurvival=nil
for _,danger in ipairs({"hot","cold","pursuit","dark","ghost"}) do s.danger=danger
    local best=Decision.Rank(s)[1]
    assert(best.id==(danger=="ghost" and "survive_ghost" or "player_order"))
end
s.danger=nil
assert(Decision.Rank(s)[1].target.remaining==57 and state.playerOrder.id==2)
assert(issue("cancel") and Orders.Work({}, {},state.playerOrder)=="completed")

local called={}
local workerResult="done"
for _,module in ipairs({"wicker_command_field","wicker_command_landwork","wicker_command_manure"}) do
    local impl=package.loaded[module] or {}
    package.loaded[module]=impl
    impl.Work=function(_,_,o)
        called[#called+1]={module=module,kind=o.kind,x=o.x,z=o.z,cancel=o.cancel,book=o.book}
        return workerResult,"observed"
    end
end
package.loaded.wicker_command_field.IsBook=function(id)return id=="book_silviculture" end
local aimed
package.loaded.wicker_command_fertilize={Mode=function(x,z) aimed={x,z};return "wild" end,
    ModeName=function(mode) return mode=="wild" and "Wild plants" or "Farm soil" end}
STRINGS={NAMES={BOOK_SILVICULTURE="Applied Silviculture"}}
for _,row in ipairs({
    {"fertilize","wicker_command_manure"},{"tend","wicker_command_field"},{"water","wicker_command_field"},
    {"till","wicker_command_landwork"},{"mine","wicker_command_landwork"},{"dig","wicker_command_landwork"},
    {"chop","wicker_command_landwork"},{"read","wicker_command_field"},
}) do
    local kind=row[1]
    assert(not issue(kind,{book="book_silviculture"}))
    assert(issue(kind,{x=8,z=0,book="book_silviculture"}))
    assert(Orders.Work({}, {},state.playerOrder)=="completed")
    local last=called[#called]
    assert(last.module==row[2] and last.kind==kind and last.x==8 and last.z==0)
    if kind=="read" then assert(last.book=="book_silviculture") end
    if kind=="fertilize" then
        assert(aimed[1]==8 and aimed[2]==0,"the mark decides the fertilize mode at issue")
        assert(state.lastPlayerOrder:find("Wild plants",1,true),"status names the fertilize mode: "..state.lastPlayerOrder)
    end
end
-- Finishing one helper or losing its inputs cannot release the whole order.
assert(issue("till",{x=8,z=0}))
local current=state.playerOrder
for _,result in ipairs({"completed",true,false,"done"}) do
    workerResult=result
    local step=Orders.Work({}, {},current)
    if result=="done" then assert(step=="completed" and not state.playerOrder)
    else
        assert(state.playerOrder==current and step==(result=="completed" and "continue" or result))
        if result==false then assert(select(2,issue("status")):find("observed",1,true)) end
    end
end
local waiting={playerOrder=current,need="sanity"}
for _,id in ipairs({"farm","gather","read_book","feed_beefalo","recover_sanity","self_meal","forage_supplies"}) do
    assert(not Decision.MayStart(waiting,{id=id,tier=3}),"unrelated job during Guide wait: "..id)
end
waiting.commandSurvival=true
assert(Decision.MayStart(waiting,{id="self_meal",tier=4}))
assert(issue("pasture_manure") and issue("cancel"))
assert(Orders.Work({}, {},state.playerOrder)=="completed" and called[#called].cancel)
assert(not issue("beefalo",{tendency="something_else"}))
local picked
require("wicker_beefalo_training").Assign=function(_,_,choice) picked=choice;return "done","assigned" end
for _,tendency in ipairs({"ornery","rider","pudgy","default"}) do
    assert(issue("beefalo",{tendency=tendency}) and state.playerOrder.tendency==tendency)
    assert(Orders.Work({}, {},state.playerOrder)=="completed" and picked==tendency)
end
print("PASS Guide leaf admission, ground coordinates, pasture recall, selected book and four saved training goals")
assert(issue("battle"))
local outgoing=state.playerOrder
other.components.inventory:GiveItem(wilson.components.inventory:RemoveItem(quill))
assert(not Orders.Issue(other,quill,"bulbs",{quantity=-1}) and not outgoing.cancel)
assert(Orders.Issue(other,quill,"bulbs",{quantity=60}))
assert(outgoing.cancel and state.orderQueue[1].remaining==60 and state.playerOrder==outgoing)
assert(Orders.Work({}, {},outgoing)=="completed" and state.playerOrder.user==other.userid)
assert(Orders.Issue(other,quill,"cancel",{}) and Orders.Work({}, {},state.playerOrder)=="completed")
state.moveOrder={user=wilson.userid,x=2,z=3}
assert(Orders.Issue(other,quill,"cancel",{}) and not state.moveOrder)
local recalled
TheWorld.components.wicker_shard_travel={trip={orderId=92,orderUser=wilson.userid},RecallOrder=function(_,id) recalled=id end}
assert(not issue("cancel") and not recalled)
assert(Orders.Issue(other,quill,"cancel",{}) and recalled==92)
print("PASS Guide handover, replacement, move cancellation, cave recall, quotas and interruption recovery")

-- FIFO queue: the holder's orders run one at a time in the order given.
TheWorld.components.wicker_shard_travel=nil
state.playerOrder,state.orderQueue,state.moveOrder=nil,{},nil
local holder=other
local function order(kind,args) return Orders.Issue(holder,quill,kind,args or {}) end
assert(order("battle") and state.playerOrder.kind=="battle" and #state.orderQueue==0)
local ok,message=order("till",{x=4,z=4})
assert(ok and message:find("Queued",1,true) and state.orderQueue[1].kind=="till")
assert(order("chop",{x=6,z=6}) and #state.orderQueue==2)
local _,shown=Orders.Issue(holder,quill,"status",{})
assert(shown:find("2 queued",1,true),"status lists the queue: "..tostring(shown))
local head=state.playerOrder
-- The head finishes: the next queued order becomes the head.
head.cancel=true
assert(Orders.Work({}, {},head)=="completed" and state.playerOrder.kind=="till" and #state.orderQueue==1)
-- First cancel finishes the head; a second cancel withdraws the newest queued order.
assert(order("cancel") and state.playerOrder.cancel and #state.orderQueue==1)
local _,withdrawn=order("cancel")
assert(withdrawn:find("Withdrew",1,true) and #state.orderQueue==0)
assert(Orders.Work({}, {},state.playerOrder)=="completed" and state.playerOrder==nil)
-- The queue is bounded per holder.
assert(order("battle"))
for i=1,Orders.QueueLimit do assert(order("dig",{x=i,z=1}),"queued "..i) end
local full,why=order("mine",{x=1,z=1})
assert(not full and why:find("full",1,true))
-- A move pre-empts without disturbing the queue.
assert(order("move",{x=3,z=3}) and state.moveOrder and #state.orderQueue==Orders.QueueLimit)
-- Saves made before the queue kept one follow-up on the head.
-- An order that cannot take a step for two minutes of active waiting gives
-- up with its reason; survival interludes between checks do not count.
do
    state.playerOrder,state.orderQueue,state.moveOrder=nil,{},nil
    assert(order("chop",{x=8,z=0}))
    assert(order("till",{x=9,z=0}))
    local stuck=state.playerOrder
    workerResult=false
    for i=1,23 do assert(Orders.Work({}, {},stuck)==false);now=now+5 end
    now=now+600 -- a long survival interlude
    assert(Orders.Work({}, {},stuck)==false and state.playerOrder==stuck,"time away from the order is not waiting")
    workerResult=true
    assert(Orders.Work({}, {},stuck)==true and not stuck.waited,"progress resets patience")
    workerResult=false
    for i=1,24 do Orders.Work({}, {},stuck);now=now+5 end
    local r=Orders.Work({}, {},stuck)
    assert(r=="failed" and state.playerOrder and state.playerOrder.kind=="till","give up and start the next order")
    assert(state.lastPlayerOrder:find("Gave up",1,true),tostring(state.lastPlayerOrder))
    workerResult="done"
    state.playerOrder,state.orderQueue=nil,{}
end

print("PASS FIFO order queue, status, two-step cancel, bound and move pre-emption")
