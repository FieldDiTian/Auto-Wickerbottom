-- The regular Resources.Work entry, including actual accepted-GIVE settlement.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local R=require("wicker_resources")
local Pasture=require("wicker_pasture")
local observePasture=Pasture.Observe
local mt={};mt.__index=mt
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},mt) end
function mt:Get() return self.x,self.y,self.z end
function mt:DistSq(p) return (self.x-p.x)^2+(self.z-p.z)^2 end
function mt:LengthSq() return self.x*self.x+self.z*self.z end
function mt:Dist(p) return math.sqrt(self:DistSq(p)) end
function mt.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function mt.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function mt.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function mt:GetNormalized() return self*(1/math.sqrt(self.x^2+self.z^2)) end
local tm=0;function GetTime() return tm end
function SpringCombatMod(x) return x end
ACTIONS={GIVE={}};FOODTYPE={VEGGIE="veg"}; TUNING={PIG_TARGET_DIST=6}
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
TheWorld={state={isday=true},components={wicker_survivor={pastures={sites={}}}},Map={IsPassableAtPoint=function() return true end,IsPointNearHole=function() return false end},
    Pathfinder={IsClear=function() return true end}}
TheSim={FindEntities=function() return {} end}
local function entity(x)
    local v={p=Vector3(x,0,0),components={},IsValid=function() return true end}
    v.Transform={GetWorldPosition=function() return v.p:Get() end}
    function v:GetPosition() return self.p end
    function v:IsNear(other,r) return self.p:DistSq(other.p)<=r*r end
    return v
end
local actor,pig=entity(51),entity(52)
pig.prefab,pig.GUID="pigman",52
local own=1
local veg={components={edible={foodtype=FOODTYPE.VEGGIE}}}
local meat={components={edible={GetHealth=function() return -1 end}}}
actor.components.inventory={Has=function() return own>0,own end}
actor.components.health={IsDead=function() return false end,GetPercent=function() return 1 end}
pig.components.health=actor.components.health
pig.components.combat={}
pig.components.werebeast={triggerlimit=4,IsInWereState=function() return pig.were end}
pig.components.trader={AbleToAccept=function() return true end,WantsToAccept=function() return true end}
pig.HasAnyTag=function() return false end
pig.IsAsleep=function() return pig.asleep end
pig.entity={SetCanSleep=function() error("a manure task must not change the pig's simulation policy") end}
local h={actor=actor,available=function() return true end,target=function() return 4 end,held=function() return meat end}
function h:action(v,action,item,valid,settled)
    assert(action==ACTIONS.GIVE and valid()); own=own-1
    if v.components.inventory then v.heldMeat=1 end
    if v.sleepAfterAccept then v.asleep=true end
    assert(settled());return true
end
local s={home=Vector3(0,0,0),counts={poop=0,monstermeat=4}}
function h:counts() return s.counts end
function h:reserved() return 0 end
local last={kind="pig_meat",entity=pig,item="monstermeat",count=1,remaining=4}
assert(R.Work(h,s,last) and own==0)
-- A sleeping trader can take meat without running EAT. Keep the payment;
-- an already accepted piece still belongs to the pig if it then hibernates.
pig.were=false;pig.asleep=true;own=1
pig.components.inventory={Has=function(_,name,need)
    local n=name=="monstermeat" and (pig.heldMeat or 0) or 0
    return n>=need,n
end,FindItem=function(_,fn)
    local item={prefab="monstermeat"}
    return (pig.heldMeat or 0)>0 and fn(item) and item or nil
end}
assert(not R.Work(h,s,last) and own==1 and not pig.heldMeat)
pig.asleep=false;pig.sleepAfterAccept=true
assert(R.Work(h,s,last) and pig:IsAsleep() and own==0)
pig.sleepAfterAccept=false
local acted,why=R.Work(h,s,{entity=pig,kind="wait_pig"})
assert(not acted and why=="waiting for pig to eat accepted meat" and own==0)
pig.heldMeat=0;pig.asleep=false

-- Plan a mixed batch with one raw piece reserved for the team. The actor
-- carries the cooked piece, and the chest holds the rest of the batch.
require("wicker_light_fuel").Observe=function() end
require("wicker_drying").Observe=function() end
require("wicker_pasture").Remember=function() end
require("wicker_pasture").Observe=function() end
pig.prefab,pig.GUID="pigman",52
pig.IsInLimbo=function() return false end
pig.components.werebeast.triggerlimit=4
pig.components.eater={CanEat=function() return true end}
actor.GetDistanceSqToInst=function(_,v) return actor.p:DistSq(v.p) end
actor.components.inventory.itemslots,actor.components.inventory.equipslots={},{}
function actor.components.inventory:GetEquippedItem(slot) return self.equipslots[slot] end
function actor.components.inventory:FindItem(fn)
    for _,v in pairs(self.itemslots) do if fn(v) then return v end end
end
h.resourceScan,h.resourceOrigin,h.nextResourceScan={pig},s.home,tm+3
veg.prefab,veg.HasTag="petals",function() return false end
h.eachStock=function(_,visit) visit(veg) end
h.reserved=function(_,name) return name=="monstermeat" and 1 or 0 end
h.held=function(_,name) return name=="cookedmonstermeat" and meat or nil end
s.counts={poop=0,petals=4,monstermeat=4,cookedmonstermeat=1}
local p=assert(R.Observe(h,s))
assert(p.item=="cookedmonstermeat" and p.count==1 and p.remaining==4)
local inRange
actor.p=Vector3(6,0,0)
function h:action(target,action,item,valid) assert(target==pig and action==ACTIONS.GIVE and valid());inRange=valid;return true end
assert(R.Work(h,s,p) and inRange())
pig.asleep=true
assert(not inRange(),"stop the approach if the region stops simulating before arrival")
assert(not R.Observe(h,s),"skip the whole bait/meat preparation for an inactive unfed pig")
actor.p=Vector3(51,0,0)
pig.asleep=false
pig.components.sleeper={IsAsleep=function() return true end}
assert(not R.Observe(h,s),"let a naturally sleeping animal wake on its own")
pig.components.sleeper=nil
local buffered
h.action=function(_,_,_,_,valid) buffered=valid;return valid() end
assert(R.Work(h,s,p) and buffered())
pig.asleep=true
assert(not buffered(),"do not commit an already planned GIVE if the last nearby client leaves")
pig.asleep=false
s.counts.monstermeat=3
assert(R.Observe(h,s)==nil)
-- A teammate feeds the pig during the approach. Reject the old GIVE before
-- the stock trader receives a duplicate, and plan to observe consumption.
pig.heldMeat=1
pig.asleep=true
h.action=function(_,_,_,_,valid) assert(not valid());return false end
assert(not R.Work(h,s,p) and R.Observe(h,s).kind=="wait_pig")

-- A real remembered grazing site competes with the stuck pig through the
-- ordinary resource selection entry. Neither timeout nor reload issues GIVE.
Pasture.Observe=observePasture
local owner=TheWorld.components.wicker_survivor
owner.pastures={sites={{key="120/0",x=120,z=0,herd=true}}}
h.checkedPenOnLoad=true
h.pastureSight={from=actor.p,untilTime=math.huge,droppings={},cows={},dangers={}}
h.nextResourceScan=math.huge
s.speed=6
s.resourceSubject=R.Subject({kind="wait_pig",entity=pig})
local stale=R.Observe(h,s)
assert(stale.kind=="wait_pig")
tm=tm+2
function Class(init)
    local cls={}; cls.__index=cls
    return setmetatable(cls,{__call=function(_,...) local v=setmetatable({},cls); init(v,...); return v end})
end
package.loaded.wicker_meals={Refs=function() return {} end,Restore=function() end}
local Survivor=require("components/wicker_survivor")
local original=Survivor(TheWorld); original.pigWaits,original.pastures=owner.pigWaits,owner.pastures
local saved,refs=original:OnSave()
assert(refs[1]==52 and saved.pigWaits[1].remaining==4)
local restored={}
for k,v in pairs(pig) do restored[k]=v end
restored.GUID=630
owner=Survivor(TheWorld)
owner:OnLoad(saved)
owner:LoadPostPass({[52]={entity=restored}})
TheWorld.components.wicker_survivor=owner
h.resourceScan,h.manurePig={restored},nil
tm=tm+3
assert(R.Observe(h,s).kind=="wait_pig")
tm=tm+1
assert(R.Observe(h,s).stage=="travel")
tm=tm+120
assert(R.Observe(h,s).kind=="pasture","an unchanged sleeping pig should not be offered again")
local exhausted=R.SavePigWaits(owner)
assert(exhausted[1].remaining==0 and exhausted[1].guid==630)
R.RestorePigWaits(owner,exhausted,{[630]={entity=restored}})
assert(R.Observe(h,s).kind=="pasture","reload must not renew an exhausted wait")
local oldWait={kind="wait_pig",entity=restored}
assert(not R.Work(h,s,oldWait))
actor.p=Vector3(4,0,0)
assert(R.Observe(h,s).kind=="pasture" and not R.Work(h,s,oldWait),"do not walk back to supervise a stalled handoff")
actor.p=Vector3(51,0,0)
pig.asleep=false
assert(R.Observe(h,s).kind=="wait_pig","a real engine wake reopens the local observation immediately")
pig.heldMeat=0;restored.components.werebeast.triggeramount=1
assert(R.Observe(h,s).kind=="pig_meat","consumed food and the original trigger now support the next feed")
assert(#R.SavePigWaits(owner)==0)
pig.asleep=true
assert(R.Observe(h,s).kind=="pasture","choose the discovered grazing site immediately, before spending any more meat on a sleeping pig")
pig.asleep=false
assert(R.Observe(h,s).kind=="pig_meat","naturally resumed simulation enables feeding without a timer or client-count check")
print("PASS native GIVE eligibility, no meat lost to dormant pigs, real wake, grazing fallback and remapped receipts")

-- A resting place near home and a nearby Wilson are fine for a normal meat
-- gift. The fourth monster meat and vegetable drop need an empty field.
Pasture.Observe=function() end
local wilson=entity(26)
wilson.prefab="wilson"
local fieldVeg=entity(55)
fieldVeg.prefab="foliage"
fieldVeg.IsInLimbo=function() return false end
fieldVeg.components={inventoryitem={},edible={foodtype=FOODTYPE.VEGGIE}}
local onGround=0
fieldVeg.components.stackable={StackSize=function() return onGround end}
TheSim.FindEntities=function(_,x,_,z,r,must,omit,one)
    local pos=Vector3(x,0,z)
    if one and one[1]=="player" and pos:DistSq(wilson.p)<=r^2 then return {wilson} end
    if must and must[1]=="_inventoryitem" and onGround>0 and pos:DistSq(fieldVeg.p)<=r^2 then return {fieldVeg} end
    return {}
end
local follower
pig.components.follower={GetLeader=function() return follower end}
pig.components.werebeast.triggeramount=0
h.manurePig=nil; h.resourceScan={pig}
actor.p,pig.p=Vector3(0,0,0),Vector3(27,0,0)
local carried={monstermeat=4,petals=4}
local keep=0
s.counts=carried
function h:held(name) return (carried[name] or 0)>0 and (name=="monstermeat" and meat or veg) or nil end
function h:reserved(name) return name=="monstermeat" and keep or 0 end
function actor.components.inventory:Has(name,n) local count=carried[name] or 0; return count>=n,count end
local valid,followPoint,checkWalk
function h:action(target,action,item,ok)
    assert(target==pig and action==ACTIONS.GIVE)
    valid=ok
    return ok()
end
function h:walkOut(target,pt,ok)
    assert(target==pig);followPoint,checkWalk=pt,ok
    return not ok or ok()
end
local recruit=assert(R.Observe(h,s))
assert(recruit.kind=="pig_meat" and R.Work(h,s,recruit) and valid())
pig.p=Vector3(30,0,0)
assert(valid(),"the moving pig remains the native GIVE target")
follower=wilson
local receipt={}
assert(not valid(receipt) and receipt.reason=="pig follows another player")
follower=nil
pig.components.werebeast.triggeramount=3
assert(not valid() and not R.Observe(h,s),"a teammate's third feed must not turn this into a transformation near home")
follower=actor; carried.monstermeat=1
local lead=assert(R.Observe(h,s))
assert(lead.kind=="lead_pig" and R.Work(h,s,lead) and followPoint:DistSq(s.home)>pig.p:DistSq(s.home))
follower=nil
assert(not checkWalk(),"no longer lead a pig whose vanilla follower relation ended")
follower=actor
-- The pig follows under its own AI. Its real position now qualifies, even
-- after it has left the cached home scan. Do not assume WALKTO moved the pig.
actor.p,pig.p=Vector3(80,0,0),Vector3(76,0,0); h.resourceScan={}
local bait=assert(R.Observe(h,s))
assert(bait.kind=="pig_bait")
local drop,dropAction
ACTIONS.DROP={}
actor.components.playeractionpicker={GetPointActions=function(_,pos,item)
    drop=pos
    return {{action=ACTIONS.DROP,options={},AddSuccessAction=function() end}}
end}
h.findAction=function(actions,which) return actions[1].action==which and actions[1] end
h.submit=function(a) dropAction=a end
assert(R.Work(h,s,bait) and dropAction.validfn(dropAction))
wilson.p=pig.p
assert(not dropAction.validfn(dropAction) and dropAction.reason=="near wilson")
wilson.p=Vector3(0,0,0)
fieldVeg.p=drop;onGround=4
local lastMeat=assert(R.Observe(h,s))
assert(lastMeat.remaining==1 and R.Work(h,s,lastMeat) and valid())
onGround=0
assert(not valid() and not R.Work(h,s,lastMeat),"a teammate removed the staged vegetables")
onGround=4;keep=1
assert(not valid(),"the newly reserved last piece stays in inventory")
keep=0
local willing=pig.components.trader.AbleToAccept
pig.components.trader.AbleToAccept=function() return false,"BUSY" end
assert(not R.Work(h,s,lastMeat) and h.pigDeferWhy=="native trader unavailable: BUSY")
pig.components.trader.AbleToAccept=willing
assert(R.Work(h,s,lastMeat) and valid())
pig.were=true
-- Leaving the range is its own task (werepig_withdraw), so no resource chore can hide it.
local find=TheSim.FindEntities
TheSim.FindEntities=function(sim,x,y,z,r,must,omit,one)
    if must and must[1]=="pig" and Vector3(x,0,z):DistSq(pig.p)<=r^2 then return {pig} end
    return find(sim,x,y,z,r,must,omit,one)
end
local exit=R.Withdrawal(h,s)
assert(exit and exit.kind=="withdraw" and exit.entity==pig,"even a bystander approaching a transformed pig must not prevent retreat")
local survey=R.Observe(h,s)
assert(not survey or survey.kind~="withdraw","the resource survey no longer offers the exit itself")
TheSim.FindEntities=find
print("PASS native mobile recruitment, actual follower leading, bystander and reserve changes at final feeding")

-- Only a real transfer opens the short, near-pig window. A stable native
-- follower can remain time-sensitive once the brief observation has expired.
pig.were=false;carried.monstermeat=2
pig.components.werebeast.triggeramount=2
function h:action(v,action,item,valid,settled)
    assert(v==pig and action==ACTIONS.GIVE and valid())
    carried.monstermeat=carried.monstermeat-1;pig.heldMeat=1
    assert(settled())
    return true
end
local again=assert(R.Observe(h,s))
assert(again.kind=="pig_meat" and not again.observeHere and R.Work(h,s,again))
local watched=assert(R.Observe(h,s))
assert(watched.kind=="wait_pig" and watched.observeHere and watched.following)
tm=tm+2
assert(not R.Observe(h,s).observeHere,"an unchanged pig must not retain the local observation window")
print("PASS only a witnessed stock GIVE opens a bounded local watch")

local Knowledge=require("wicker_knowledge")
local tree=entity(42);tree.prefab,tree.GUID="evergreen",900
tree.IsInLimbo=function() return false end
tree.HasTag=function(_,name) return name=="burnt" end
ACTIONS.CHOP={id="CHOP"}
local toolChecks,work=0,0
tree.components.workable={CanBeWorked=function() return true end,GetWorkAction=function()return ACTIONS.CHOP end}
function Knowledge.FindTool(house,action,target)
    assert(house==h and target==tree and action==ACTIONS.CHOP)
    toolChecks=toolChecks+1
    return {prefab="goldenaxe"}
end
function h:work(target,act,default)
    assert(target==tree and act==ACTIONS.CHOP and default=="axe")
    work=work+1
    return true
end
h.manurePig,h.resourceScan=nil,{tree}
local harvest=assert(R.Observe(h,s))
assert(harvest.kind=="CHOP" and toolChecks==1 and R.Work(h,s,harvest) and work==1)
print("PASS resource planning and native work select tools through shared Knowledge")
