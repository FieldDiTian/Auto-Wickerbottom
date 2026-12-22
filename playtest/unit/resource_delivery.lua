package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local D=require("robot/resource_delivery")
local plan={total={ore=1,stone=3},due={ore=1},available={},requests={{id="job/5",needs={ore=1}}}}
local h={resourcePlanFacts=plan}
local world,worker={},{id="resources",run=5}
local trace={guid=11,x=2,z=3}
local function start(token,verb,name)
    return D.Start(h,world,worker,token,trace,verb,name)
end
local hit=start(1,"MINE","ore")
assert(not D.Finish(h,world,hit,true,false,nil,1))
assert(#h.resourceDelivery.sites==0)
local finish=start(2,"MINE","ore")
local function item(k,id,n)
    return {GUID=id,prefab=k,components={inventoryitem={},stackable={StackSize=function() return n end}},
        IsValid=function() return true end,IsInLimbo=function() return false end}
end
local drop,other,old=item("ore",11,1),item("stone",12,2),item("ore",13,1)
D.Drop(finish,drop)
D.Drop(finish,other)
local site=D.Finish(h,world,finish,true,true,nil,2)
assert(site.demand=="job/5" and not site.gained and #h.resourceDelivery.receipts==0)
local function scan() return {drop,other,old} end
local far={x=70,z=3}
assert(not next(D.Survey(h,world,far,11,plan,scan)))
local function price() return 40 end
local trip=D.Resume(h,world,far,11,plan,price)
assert(trip.item=="ore" and trip.site==site)
plan.available.ore=1
assert(not D.Resume(h,world,far,11,plan,price))
assert(not D.Needed(h,world,site,"ore",11))
plan.available.ore=nil
assert(D.Needed(h,world,site,"ore",11))
assert(not D.Resume(h,world,{x=17,z=3},11,plan,price),"visible site is not a new trip")
assert(not D.Arrive(h,world,far,site,"ore"))
assert(D.Needed(h,world,site,"ore",11))
assert(D.Arrive(h,world,trace,site,"ore"))
assert(not D.Resume(h,world,far,12,plan,price),"walking alone must not renew a trip")
assert(not D.Needed(h,world,site,"ore",12))
local found=D.Survey(h,world,trace,12,plan,scan)
assert(found[drop]==site and not found[old] and found[other]==site)
local first=start(3,"PICKUP","ore")
assert(not D.Finish(h,world,first,true,false,0,13))
local retry=start(4,"PICKUP","ore")
local receipt=D.Finish(h,world,retry,true,false,1,14)
assert(receipt.gained==1 and receipt.nearWork==2 and site.received.ore==1)
assert(not D.Finish(h,world,retry,true,false,1,14))
assert(#h.resourceDelivery.receipts==1 and D.HasCarried(h,world) and not D.HasCarried(h,{}))
local lost=start(5,"PICKUP","stone")
assert(not D.Finish(h,world,lost,false,false,2,15))
drop.components.inventoryitem.owner={}
assert(D.Survey(h,world,trace,16,plan,scan)[other]==site)
assert(not D.Resume(h,world,far,16,plan,price),"forecast must not trigger a trip")
other.components.inventoryitem.owner={}
assert(not next(D.Survey(h,world,trace,17,plan,scan)))
assert(#h.resourceDelivery.sites==0)
assert(D.Stored(h,world,"ore",7,42,17)==1)
assert(not D.Stored(h,world,"ore",1,42,17))
assert(receipt.carried==0 and receipt.gained==1 and not D.HasCarried(h,world))
trace.guid=12
local stone=D.Finish(h,world,start(8,"PICKUP","stone"),true,false,3,18)
D.Reconcile(h,world,{stone=1})
assert(stone.carried==1 and D.Stored(h,world,"stone",2,42,19)==1)
assert(stone.carried==0)
local cancelled=start(9,"PICKUP","stone")
D.Cancel(cancelled)
assert(not D.Finish(h,world,cancelled,true,false,5,20))
local events={}
local bag=1
h.actor={components={inventory={Has=function() return true,bag end}},
    ListenForEvent=function(_,k,fn) events[k]=fn end,
    RemoveEventCallback=function(_,k,fn) assert(events[k]==fn);events[k]=nil end}
local plant={components={},ListenForEvent=function() end}
local pick=start(10,"PICK","ore")
D.Watch(h,pick,plant)
events.picksomething(nil,{object=plant,loot={old}})
bag=2
local result=D.Finish(h,world,pick,true,false,nil,23)
assert(result.gains.ore==1 and not next(events))
local hit2=start(11,"MINE","stone")
D.Watch(h,hit2,plant)
events.worked(nil,{worker={}})
events.loot_prefab_spawned(nil,{loot=old})
assert(not next(hit2.lots))
events.worked(nil,{worker=h.actor})
events.loot_prefab_spawned(nil,{loot=old})
assert(hit2.lots[old.GUID].n==1)
D.Cancel(hit2)
assert(not next(events))
local kill=start(12,"ATTACK",nil)
local timer
h.actor.DoTaskInTime=function(_,_,fn) timer=fn end
plant.GetPosition=function() return trace end
D.Watch(h,kill,plant)
events.killed(nil,{victim=plant})
local killed=D.Finish(h,world,kill,true,false,nil,25)
assert(killed and not killed.gained)
events.loot_prefab_spawned(nil,{loot=old})
assert(killed.lots[old.GUID].n==1)
timer()
assert(not next(events))
-- Reaching a cluster of work sites must not start a walk/chop loop.
-- A different product and the remainder of a real partial pickup are independent.
local adjacent=start(13,"MINE","ore")
local stack=item("ore",71,2)
D.Drop(adjacent,stack)
D.Drop(adjacent,item("stone",72,1))
local cluster=D.Finish(h,world,adjacent,true,true,nil,26)
assert(not D.Arrive(h,{},trace,cluster,"ore"))
assert(D.Arrive(h,world,trace,cluster,"ore"))
assert(not D.Resume(h,world,far,27,plan,price))
plan.due.stone=1
assert(D.Resume(h,world,far,27,plan,price).item=="stone")
plan.due.stone=nil
trace.guid=71
local partial=D.Finish(h,world,start(14,"PICKUP","ore"),true,false,1,28)
assert(partial.attributed==1 and cluster.lots[71].n==1)
assert(D.Resume(h,world,far,29,plan,price).site==cluster)
local stale=start(6,"PICKUP","stone")
assert(not D.Finish(h,{},stale,true,false,2,17))
assert(not start(7,"PICKUP","unrequested"))
assert(plan.total.ore==1,"receipts must never modify demand or award stock")
print("PASS work site recovery, delivery receipts and stale callbacks")
