package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local B=require("wicker_pig_bait")
local V=require("wicker_pig_village")
local Claims=require("wicker_pig_claims")
local o={}
TheWorld={components={wicker_survivor=o},state={cycles=0,time=.1,isday=true}}
TUNING={TOTAL_DAY_TIME=480,SEG_TIME=30}; FOODTYPE={VEGGIE="veggie"}
function GetTime() return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME end
function Vector3(x,y,z)
    local p={x=x,z=z}
    function p:DistSq(q) return (self.x-q.x)^2+(self.z-q.z)^2 end
    function p:Dist(q) return math.sqrt(self:DistSq(q)) end
    return p
end
local here=Vector3(0,0,0)
local h={actor={components={},GetPosition=function()return here end}}
local rows,counts={},{}
function h:counts()return counts end
function h:reserved(n)return n=="petals" and 1 or 0 end
function h:target(n,d)return d end
function h:eachStock(fn)for _,r in ipairs(rows) do fn(r.v,r.held) end end
h.actor.components.inventory={Has=function(_,name)
    local n=0;for _,r in ipairs(rows) do if r.held and r.v.prefab==name then n=n+r.v.qty end end;return n>0,n end}
local inv=h.actor.components.inventory
EQUIPSLOTS={BODY="body"}
function inv:GetEquippedItem()end
function h:canReceive()return false end
function inv:GetNumSlots() return 12 end
function inv:GetOverflowContainer() end
function inv:CanTakeItemInSlot() return true end
function inv:GetItemInSlot(i)
    local n=0
    for _,r in ipairs(rows) do if r.held then n=n+1;if n==i then return r.v end end end
end
package.loaded.wicker_light_fuel={BulbReserve=function()return 3 end}
package.loaded.wicker_perish={PerishRate=function()return 1 end}
local demand=3
package.loaded.wicker_farm_nutrients={VillageSupplyGap=function()return demand end,ManureSupplyGap=function()return demand end}
local function add(name,qty,life,grade,carry)
    local v={GUID=#rows+1,prefab=name,qty=qty,HasTag=function()return false end,IsValid=function()return true end}
    v.components={edible={foodtype=name=="monstermeat" and "meat" or "veggie"},inventoryitem={},
        stackable={maxsize=40,StackSize=function()return v.qty end,CanStackWith=function(_,other)return v.prefab==other.prefab end},
        perishable={perishremainingtime=life,GetPercent=function()return grade end}}
    rows[#rows+1]={v=v,held=carry};counts[name]=(counts[name] or 0)+qty
    return v
end
add("petals",3,200,.8,true);add("lightbulb",4,130,.22,true);add("lightbulb",5,200,.7,false)
add("rock_avocado_fruit_ripe",1,300,.9,false);add("monstermeat",1,2,.01,true)
local meat=add("monstermeat",4,300,.8,false)
local _,n,pack=B.Stock(h,counts,50);assert(n==7 and pack==6,"mixed vegetables are capped by the actual item reserve")
local s={counts=counts,home=here,speed=6,untilDark=400,foodSeconds=400}
add("foliage",33,500,.75,false)
-- Manure runs go to the active pig nearest home, wherever it stands. The
-- game hibernates pigs nobody is near, and those never count.
local function idlePig(x,asleep)
    return {prefab="pigman",x=x,asleep=asleep,IsValid=function()return true end,HasAnyTag=function()return false end,
        IsAsleep=function(v)return v.asleep end,GetPosition=function(v)return Vector3(v.x,0,0) end,
        components={health={IsDead=function()return false end},combat={},
            werebeast={triggeramount=0,IsInWereState=function()return false end}}}
end
local villagers={}
TheSim={FindEntities=function(_,x,y,z,r)
    local near={}
    for _,v in ipairs(villagers) do if math.abs(v.x-x)<=r then near[#near+1]=v end end
    return near
end}
local function plan() return V.Observe(h,s,demand,function()end,function()return false end) end
o.pigVillage={sites={z={key="z",x=80,z=0,vx=76,vz=0}}}
local homePig,nearPig,farPig,outPig=idlePig(30,true),idlePig(50,true),idlePig(80,true),idlePig(130,false)
villagers={homePig,nearPig,farPig,outPig}
assert(plan()==nil,"no run while every pig in reach hibernates; one beyond range never counts")
assert(s.sleepingPigs==3,"distinguish a sleeping herd from missing supplies")
farPig.asleep=false
local first=assert(plan());assert(first.site.x==80 and first.site.vx==80,"an active pig is chosen over a nearer hibernating one")
assert(not s.sleepingPigs,"clear the wait reason when a pig wakes up")
nearPig.asleep=false
assert(plan().site.x==50,"the active pig nearest home wins")
o.pigVillage.sites["3,0"]={key="3,0",x=50,z=0,retry=1e9}
assert(plan().site.x==80,"a spot where a run just failed waits for its retry")
o.pigVillage.sites["3,0"]=nil
homePig.asleep=false
assert(plan().site.x==30,"a pig by the house counts too")
villagers={farPig}
s.untilDark=30;assert(plan()==nil,"withhold travel when daylight will expire");s.untilDark=400
local p=assert(plan());assert(p.stage=="prepare" and p.batch==40)
h.actor.components.health={GetPercent=function() return 67/125 end}
assert(not plan() and not V.Work(h,s,p,5) and not V.Trip(),"avoid an unpaid round trip below the pig feeding health threshold")
h.actor.components.health.GetPercent=function() return 93.75/125 end
assert(plan().stage=="prepare","the post-resurrection health cap still allows a trip")
h.actor.components.health=nil
farPig.asleep=true
assert(not V.Work(h,s,p,5) and not V.Trip(),"stale offers cannot reserve a trip")
farPig.asleep=false
V.Work(h,s,p,5)
p=assert(plan());assert(p.stage=="pack_meat" and p.row.item==meat and p.count==5,"pack four sound pieces beyond the rotten carried piece")
local trip=V.Trip()
assert(trip.batch==40 and trip.pack.monstermeat==4 and trip.pack.foliage==33)
-- The pig went idle while she packed: she stays home.
farPig.asleep=true
local back=assert(plan());assert(back.stage=="return" and trip.back=="no active pig nearby")
farPig.asleep,trip.back=false,nil
-- Otherwise the trip's goal follows the pig as it wanders.
farPig.x=95
assert(plan() and o.pigVillage.sites[trip.site].x==95,"the goal moves with its pig")
farPig.x=121
assert(plan().stage=="return" and trip.back,"packing must respect the same home range")
farPig.x,trip.back=95,nil
assert(plan())
trip.departed=true
farPig.x=99
o.pigVillage.sites["6,0"]={retry=1e9}
assert(plan().stage=="return","an outbound trip cannot take a pig on cooldown")
trip.back=nil
o.pigVillage.sites["6,0"]=nil
farPig.x=80;assert(plan().stage=="outbound")
farPig.x=48;assert(plan().stage=="outbound")
farPig.x=12
local selected=assert(plan())
assert(selected.stage=="select_pig" and selected.entity==farPig)
assert(require("wicker_pig_field").Unsafe(h,s,farPig)=="pig too close to home")
o.pigVillage.sites["0,0"]={retry=1e9}
assert(not V.Work(h,s,selected,5) and not trip.pig,"the final selection rechecks eligibility")
o.pigVillage.sites["0,0"]=nil
trip.departed=nil
farPig.x=45;assert(plan())
assert(require("wicker_pig_field").Unsafe(h,s,farPig,nil,true)=="pig too close to home",
    "before dropping bait allow for the pig following it back towards home")
farPig.x=80;assert(plan())
trip.bait[rows[1].v]=3;trip.dropped=3
local data,refs=V.Save(o);assert(#refs==1)
V.Restore(o,data,{[1]={entity=rows[1].v}})
assert(V.Trip().bait[rows[1].v]==3 and V.Trip().dropped==3)
local o2={}; local d2=V.Save(o); V.Restore(o2,d2,{})
assert(o2.pigVillage.trip.dropped==3 and not next(o2.pigVillage.trip.bait),"lost feed stays paid")
print("PASS pig expedition reserves, mixed bait, perishability, daylight and saved payment")

local t=V.Trip()
local pile=add("poop",1,300,1,false)
pile.GetPosition=function()return Vector3(85,0,1) end
h.actor.components.inventory.CanAcceptCount=function()return 1 end
t.bait={};t.poop={[pile]=1};t.picked=0;t.produced=1;t.transformed=true;t.startedPig=true;t.departed=true
t.parked=true;t.back="insufficient safe daylight";demand=0
s.untilDark=20;assert(plan()==nil and V.Trip()==t,"a night retreat retains attributable manure")
s.untilDark=400
local recover=assert(plan());assert(recover.resume and recover.stage=="revisit" and recover.entity==pile,
    "next day reapproach the credited ground manure without paying or recruiting again")
local d=V.Save(o);V.Restore(o,d,{[pile.GUID]={entity=pile}})
assert(V.Trip().parked and plan().resume)
V.Trip().poop[pile]=nil
assert(plan()==nil and not V.Trip(),"let other jobs proceed after teammates remove the credited pile")
print("PASS next-day manure collection after standing down or reloading, no second gift")

-- A complete two-stack event stream. The pig's native meal callback creates
-- each manure entity, then DST removes one food unit from the donor pile.
demand=3
add("foliage",40,800,.8,false)
add("petals",5,700,.8,false)
local new=assert(plan())
assert(new.stage=="prepare" and new.batch==80,"three missing fertilizer do not limit a funded two-stack outing")
V.Work(h,s,new,demand)
t=V.Trip()
o.actor=h.actor
local function events(v)
    v.listeners={}
    function v:ListenForEvent(event,fn) self.listeners[event]=self.listeners[event] or {};table.insert(self.listeners[event],fn) end
    function v:PushEvent(event,data) for _,fn in ipairs(self.listeners[event] or {}) do fn(self,data) end end
end
events(h.actor)
local field=Vector3(80,0,0)
local pig={GUID=1900,prefab="pigman",components={},GetPosition=function()return field end,
    HasAnyTag=function()return false end,IsAsleep=function()return false end,IsValid=function()return true end}
events(pig)
pig.components.health={IsDead=function()return false end}
pig.components.werebeast={triggeramount=0,IsInWereState=function(w)return w.were==true end}
pig.components.combat={}
TheSim={FindEntities=function(_,x,y,z,r,tags)
    assert(tags and tags[1]=="pig","native meal and output attribution should not scan surrounding items")
    return {pig}
end}
TUNING.PIG_TARGET_DIST=16
function SpringCombatMod(n)return n end
local serial,live=2000,{}
local Stack={StackSize=function(c)return c.inst.qty end}
function Stack:Put(source)
    local max=self.inst.prefab=="poop" and 20 or 40
    local n=math.min(max-self.inst.qty,source.qty)
    self.inst.qty=self.inst.qty+n
    source.qty=source.qty-n
    if source.qty==0 then source.removed=true end
    return source.removed and nil or source
end
Claims.WatchStackable(Stack)
local function loose(name,n)
    serial=serial+1
    local v={GUID=serial,prefab=name,qty=n,components={inventoryitem={}},GetPosition=function()return field end}
    function v:IsValid()return not self.removed end
    v.components.stackable=setmetatable({inst=v},{__index=Stack})
    if name~="poop" then v.components.edible={foodtype=name=="monstermeat" and "meat" or "veggie"} end
    events(v);live[serial]={entity=v};return v
end
local spawned={}
pig.components.eater={
    CanEat=function()return true end,
    SetOnEatFn=function(c,fn)c.oneatfn=fn end,
    oneatfn=function(p,food)
        if food.prefab=="monstermeat" then
            local w=p.components.werebeast;w.triggeramount=w.triggeramount+1
            if w.triggeramount>=4 then w.were,w.triggeramount=true,0 end
        else
            local real=loose("poop",1);V.SpawnedManure(real);spawned[#spawned+1]=real
        end
    end}
live[pig.GUID]={entity=pig}
V.Work(h,s,{stage="select_pig",site=new.site,entity=pig},demand)
assert(t.pig==pig)
assert(Claims.OwnRecruit(pig,h.actor) and not Claims.OwnRecruit(pig,{}) and not Claims.OwnRecruit({},h.actor))
local function meatMeal()
    local food=loose("monstermeat",1);pig:PushEvent("trade",{giver=h.actor,item=food})
    pig.components.eater.oneatfn(pig,food)
    assert(not t.meatItem)
end
for i=1,3 do meatMeal();assert(t.given==i and t.meatEaten==i) end
demand=0
local function drop(name,qty)
    local v=loose(name,qty)
    local a={AddSuccessAction=function(self,fn)self.ok=fn end}
    h.actor.GetBufferedAction=function()return a end
    V.ArmDrop(h,pig,v,a)
    h.actor:PushEvent("dropitem",{item=v})
    a.ok();return v
end
local f1,f2=drop("foliage",40),drop("petals",40)
assert(t.dropped==80 and t.eaten==0)
local hunt=require("wicker_werepig_hunt")
local fieldRules=require("wicker_pig_field")
local previousStrike,previousField=hunt.FeedingStrike,fieldRules.Unsafe
local arms=0
fieldRules.Unsafe=function()end
hunt.FeedingStrike=function(h,p,ctx)
    assert(ctx.allowed() and ctx.hasBait() and not ctx.readyToStrike() and not ctx.canFinish())
    arms=arms+1;h.feedingHunt={pig=p,context=ctx};return {stage="dodge"}
end
V.ArmEncounter(h,s.home,nil,function()return false end,function()return here end)
assert(arms==0,"preparing a trip may not authorize a fight against a normal pig")
meatMeal()
assert(t.given==4 and t.meatEaten==4 and t.transformed and t.ownedWere)
assert(arms==1,"the actor can safely stage at the native transformation before the first hostile decision")
h.feedingHunt=nil
V.ArmEncounter(h,s.home,"pursuit",function()return false end,function()return here end)
assert(arms==2,"a resumed paid form can rearm even when the ordinary resource planner was preempted")
hunt.FeedingStrike,fieldRules.Unsafe,h.feedingHunt=previousStrike,previousField,nil
-- A foreign meal and an independently spawned ground item cannot be attributed.
pig.components.eater.oneatfn(pig,loose("petals",1))
assert(t.produced==0)
local fieldStacks={}
local function huntPlan()
    return V.Observe(h,s,demand,function()end,function()return false end,function()return here end)
end
local checkpoint
for i=1,80 do
    local f=i<=40 and f1 or f2
    pig.components.eater.oneatfn(pig,f)
    f.qty=f.qty-1
    if f.qty==0 then f.removed=true end
    local output=spawned[#spawned]
    local n=math.ceil(i/20)
    if fieldStacks[n] then fieldStacks[n].components.stackable:Put(output) else fieldStacks[n]=output end
    if i==17 then
        local saved=V.Save(o);V.Restore(o,saved,live);t=V.Trip()
        assert(t.wereEaten==17 and t.ownedWere and V.Ground(t,pig)==63 and t.poop[fieldStacks[1]]==17)
    elseif i==1 or i==72 or i==80 then
        -- Isolate the encounter policy from the independently tested combat SG.
        local old,oldUnsafe=hunt.FeedingStrike,fieldRules.Unsafe
        local observed=false
        hunt.FeedingStrike=function(_,target,ctx)
            assert(target==pig and ctx.allowed() and ctx.readyToStrike())
            assert(ctx.hasBait()==(i<80) and ctx.canFinish()==(i==80))
            observed=true
            return {stage="strike"}
        end
        fieldRules.Unsafe=function() end
        t.departed=true
        local nextStep=huntPlan()
        assert(observed and nextStep.stage=="hunt")
        if i==80 then checkpoint=V.Save(o) end
        hunt.FeedingStrike,fieldRules.Unsafe=old,oldUnsafe
    end
end
assert(t.eaten==80 and t.wereEaten==80 and t.produced==80 and t.wereProduced==80 and t.picked==0)
for _,pile in ipairs(fieldStacks) do assert(t.poop[pile]==20) end
t.departed=true;here=Vector3(105,0,3)
assert(plan().stage=="watch","standing in the werepig's target radius is not a safe pickup")
pig.components.werebeast.were=false
local packDung=0
function h:pickup(v,valid,collected)
    assert(valid())
    v:PushEvent("onputininventory",self.actor);v.components.inventoryitem.owner=self.actor
    packDung=packDung+v.qty;collected(v.qty);return true
end
local has=inv.Has
function inv:Has(id,...)
    if id=="poop" then return packDung>0,packDung end
    return has(self,id,...)
end
for i=1,4 do
    here=field
    local collect=assert(plan())
    assert(collect.stage=="collect" and V.Work(h,s,collect,demand,function()return false end))
end
assert(t.picked==80 and packDung==80 and t.meatEaten==4)
here=s.home
local returning=assert(plan())
assert(returning.stage=="return" and V.Work(h,s,returning,demand)=="completed")
assert(o.pigVillage.last.brought==80 and o.pigVillage.last.batch==80)
print("PASS four attributable native meat meals, 80 mixed ground portions, 80 real births, exact auto-stack and recovery after reload")

local known,foreign=loose("poop",10),loose("poop",16)
local bait,other=loose("foliage",20),loose("foliage",3)
V.Restore(o,{sites=o.pigVillage.sites,trip={site="z",batch=40,batchVersion=1,
    bait={{bait.GUID,20}},poop={{known.GUID,10}}}},live)
foreign.components.stackable:Put(known)
assert(not Claims.IsFieldStock(foreign) and V.Trip().poop[known]==6,"a mixed auto-stack is not claimed, the genuine donor remainder survives")
bait.components.stackable:Put(other)
assert(not Claims.IsFieldStock(bait),"foreign units entering an owned bait pile retire its claim")
known:PushEvent("onputininventory",{})
assert(not Claims.IsFieldStock(known),"a teammate's pickup relinquishes the claim even if dropped again")
print("PASS mixed native stacks in both directions, partial remainder and teammate pickup")

-- Resume the paid encounter just after the last bite. Its receipts travel
-- with the village trip; unrelated drops and a different killer stay out.
for _,m in ipairs(fieldStacks) do m.components.inventoryitem.owner=nil end
V.Restore(o,checkpoint,live)
t=V.Trip();pig.components.werebeast.were=true;t.poop={};here=field
local raw,skin,foreignMeat=loose("meat",2),loose("pigskin",1),loose("meat",1)
o.huntResult={id=9,produced={meat=2,pigskin=1},collected={}}
Claims.Killed({},3);assert(not t.huntKilled)
Claims.Killed(pig,9)
o.fauna={[raw]="werepig_loot/9/2",[skin]="werepig_loot/9/1",[foreignMeat]="werepig_loot/8/1"}
assert(Claims.IsFieldStock(raw) and not Claims.IsFieldStock(foreignMeat))
pig.components.health.IsDead=function()return true end
local cargo={meat=0,pigskin=0}
local natives=inv.Has
function inv:Has(name,...)
    if cargo[name]~=nil then return cargo[name]>0,cargo[name] end
    return natives(self,name,...)
end
function h:pickup(v,valid,collected,label)
    assert(valid() and label=="COLLECT_WEREPIG_LOOT" and v~=foreignMeat)
    cargo[v.prefab]=cargo[v.prefab]+v.qty
    v.components.inventoryitem.owner=self.actor;o.fauna[v]=nil
    collected(v.qty);return true
end
for i=1,2 do
    local collect=plan()
    assert(collect.claimKind=="loot" and V.Work(h,s,collect,0,function()return false end))
end
assert(t.lootPicked.meat==2 and t.lootPicked.pigskin==1 and o.huntResult.collected.meat==2)
here=s.home
local storage=require("wicker_inventory")
local oldRows=storage.PackSurplus
local citems={}
local function chest(name)
    local v={prefab=name,GetPosition=function()return here end,IsValid=function()return true end,HasTag=function()return false end}
    local inv={contents={},CanTakeItemInSlot=function(_,v)return name~="saltbox" or v.prefab=="meat" end,
        GetNumSlots=function()return 1 end,CanAcceptCount=function(_,item,n)return n end}
    function inv:IsOpenedByOthers()return self.busy end
    function inv:GetItemInSlot(i)return self.contents[i] end
    v.components={container=inv}
    return v
end
local salt,box=chest("saltbox"),chest("treasurechest")
h.stores={salt,box};h.materialHome=here
function h:available()return true end
function h.actor:GetDistanceSqToInst()return 1 end
function h:atContainer(_,op,valid) return valid() and op() end
local defaultSlot=inv.GetItemInSlot
function inv:GetItemInSlot(slot) if citems[slot] then return citems[slot] end;return defaultSlot(self,slot) end
for i,v in ipairs({raw,skin}) do
    citems[50+i]=v
    v.HasTag=function(_,tag)return tag=="saltbox_valid" and v==raw end
end
storage.PackSurplus=function(_,id)
    local out={}
    for slot,v in pairs(citems) do if v.prefab==id and cargo[id]>0 then
        out[#out+1]={id=id,src=inv,slot=slot,item=v,n=cargo[id],keep=0}
    end end
    return cargo[id] or 0,out
end
local disrupt=true
function inv:MoveItemFromCountOfSlot(slot,to,n)
    if disrupt then disrupt=false;return end
    local v=citems[slot];cargo[v.prefab]=cargo[v.prefab]-n;citems[slot]=nil
    to.components.container.contents[1]=v
end
local ret=plan()
assert(ret.stage=="return" and not V.Work(h,s,ret,0))
local unload=plan()
assert(unload.stage=="unload" and unload.entity==salt)
Claims.Stored({actor={}},"meat",2)
Claims.Stored(h,"pigskin",0)
Claims.Stored(h,"monstermeat",4)
assert(t.unload.meat==2 and t.unload.pigskin==1 and not next(t.stored),
    "only this actor's confirmed transfers of checked-in cargo count")
assert(not V.Work(h,s,unload,0) and not t.stored.meat,"a rejected native transfer does not count as delivery")
salt.components.container.busy=true
assert(not V.Work(h,s,unload,0),"a teammate opening the box cancels an already selected deposit")
salt.components.container.busy=nil
assert(V.Work(h,s,plan(),0) and t.stored.meat==2)
local delivered=V.Save(o);V.Restore(o,delivered,live);t=V.Trip()
assert(t.huntKilled==9 and t.homeLoot.meat==2 and t.stored.meat==2 and not t.unload.meat)
unload=plan();assert(unload.entity==box and unload.row.id=="pigskin")
-- A higher priority chore can interrupt the trip and ordinary storage can
-- put the skin away before the village worker resumes.
local row=unload.row
assert(storage.Put(h,row.src,row.slot,row.item,row.store,row.n)==1)
assert(t.stored.pigskin==1 and not t.unload.pigskin,"all confirmed home deposits settle the same cargo")
assert(not V.Work(h,s,unload,0) and t.stored.pigskin==1,"a stale unload cannot claim it twice")
assert(V.Work(h,s,plan(),0)=="completed")
local last=o.pigVillage.last
assert(last.huntKilled==9 and last.huntLoot.meat==2 and last.lootPicked.pigskin==1 and last.stored.pigskin==1
    and last.stored.meat==2 and not V.Trip())
storage.PackSurplus=oldRows
print("PASS paid feeding windows, owned-form kill, loot provenance, native chest transfer, failure and reload between deposits")
