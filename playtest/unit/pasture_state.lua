-- Lua 5.1. Exercise Resources.Observe/Work with native pickup and walking doubles.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p) return p.x,p.y,p.z end,DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt(p:DistSq(q)) end}
end
local t=0
function GetTime() return t end
TUNING={TOTAL_DAY_TIME=480,BEEFALO_TARGET_DIST=5,PIG_TARGET_DIST=16}
function SpringCombatMod(n) return n end
ACTIONS={WALKTO={id="WALKTO"},PICKUP={id="PICKUP"}}
EQUIPSLOTS={HANDS="hands"}
WORLD_TILES={SAVANNA=3}
TheWorld={state={cycles=0,time=0},components={wicker_survivor={}},Map={},Pathfinder={IsClear=function() return true end}}
function TheWorld.Map:GetTileAtPoint(x) return x>100 and WORLD_TILES.SAVANNA or 1 end
function TheWorld.Map:IsPassableAtPoint() return true end
function TheWorld.Map:IsPointNearHole() return false end
function BufferedAction(actor,target,action,item,pos)
    return {point=pos,action=action,AddFailAction=function(a,fn) a.failed=fn end}
end
local home=Vector3(0,0,0)
local serial=0
local function ent(name,x)
    serial=serial+1
    local v={prefab=name,GUID=serial,components={},tags={},p=Vector3(x,0,0)}
    function v:GetPosition() return self.p end
    function v:IsValid() return not self.removed end
    function v:IsInLimbo() return false end
    function v:HasTag(tag) return self.tags[tag]==true end
    function v:GetDistanceSqToInst(other) return self.p:DistSq(other.p) end
    return v
end
local cow=ent("beefalo",120)
cow.components.combat={}; cow.tags.beefalo=true
function cow:GetIsInMood() return self.inHeat end
local pile=ent("poop",125)
pile.components.inventoryitem={}; pile.tags.fertilizer=true
local actor=ent("wickerbottom",0)
local seen={cow,pile}
TheSim={}
function TheSim:FindEntities(x,y,z,radius,must,omit,any)
    -- The general home resource scan is out of scope; the pasture scan may
    -- only query what the actor could actually see at their current position.
    if radius==72 then assert(x==home.x and z==home.z); return {} end
    assert(x==actor.p.x and z==actor.p.z and radius<=22,"remote or global pasture scan")
    local result={}
    for _,v in ipairs(seen) do
        if v:IsValid() and actor.p:DistSq(v.p)<=radius^2 then result[#result+1]=v end
    end
    return result
end
local bag=0
local manureTarget,teamReserve=2,0
actor.components.inventory={equipslots={},itemslots={},Has=function(_,id,n) return bag>=n,bag end,CanAcceptCount=function() return 1 end}
function actor.components.inventory:GetEquippedItem(slot) return self.equipslots[slot] end
function actor.components.inventory:FindItem(fn)
    for _,item in pairs(self.itemslots) do if fn(item) then return item end end
end
local house={actor=actor,stores={},nearby={},moves=0,picks=0,held=function() end,eachStock=function() end,available=function() return true end,
    reserved=function(_,id) return id=="poop" and teamReserve or 0 end,
    target=function(_,id) return id=="poop" and manureTarget or 0 end,counts=function() return {poop=bag} end}
function house:pickup(v,valid,settled)
    assert(v:IsValid() and valid())
    self.pending=function()
        if not v:IsValid() or not valid() then return false end
        bag=bag+2; v.removed=true; self.picks=self.picks+1
        if settled then settled(2) end
        return true
    end
    return true
end
house.submit=function(a,timeout) assert(a.action==ACTIONS.WALKTO and a.validfn()); house.walk,house.timeout=a,timeout end
local Resources=require("wicker_resources")
local function advance(x)
    t=t+2; TheWorld.state.time=t/480
    if x then actor.p=Vector3(x,0,0) end
end
local function decide()
    local s={home=home,speed=6,counts={poop=bag}}
    Resources.Remember(house,home)
    return Resources.Observe(house,s),s
end
local function step()
    local p,s=decide()
    assert(p,"wanted pasture work")
    house.walk,house.pending=nil,nil
    local outcome=Resources.Work(house,s,p)
    if house.walk then
        assert(house.walk.point:Dist(actor.p)<=10.01)
        actor.p=house.walk.point
        house.moves=house.moves+1
    end
    advance()
    return p,outcome
end
assert(not decide(),"unseen faraway manure cannot become a target")
advance(115); Resources.Remember(house,nil)
assert(#TheWorld.components.wicker_survivor.pastures.sites==1)
advance(0)
local p,s=decide()
assert(p and not p.entity and p.stage=="travel" and p.distance>100 and p.roundTrip>35)
local near=ent("poop",7); near.components.inventoryitem={}; near.tags.fertilizer=true
seen[#seen+1]=near; advance()
p=decide(); assert(p.kind=="pickup" and p.entity==near,"nearby visible manure wins")
near.removed=true; advance()
assert(step().stage=="travel")
near.removed=false; advance()
assert(decide().stage=="travel","an outbound pasture trip must not turn around for manure in the home pen")
near.removed=true; advance()
for i=1,20 do local plan=step(); if plan.stage=="pickup" then break end end
manureTarget=0
assert(house.pending and not house.pending(),"withdraw the goal before the pasture pickup settles")
teamReserve=2
assert(house.pending and house.pending())
manureTarget,teamReserve=2,0
local owner=TheWorld.components.wicker_survivor
assert(owner.pastures.trip.picked==2)
do
    local dark=require("wicker_dark")
    local check=dark.WorkAccess
    TheWorld.state.isnight=true
    local trip=owner.pastures.trip
    local p,s=decide()
    assert(p.stage=="return")
    local origin=actor.p
    dark.WorkAccess=function(a,_,pt,_,departure,h)
        assert(a==actor and departure and h==house)
        return origin:Dist(pt)<=4.01
    end
    assert(step().stage=="return" and house.walk.wickerStep=="PASTURE_RETURN")
    assert(actor.p:Dist(home)<origin:Dist(home) and math.abs(actor.p:Dist(origin)-4)<.01)
    dark.WorkAccess=function() return false end
    local plan,state=decide()
    house.walk=nil
    local sent,_,_,signal=Resources.Work(house,state,plan)
    assert(not sent and not house.walk and signal=="work_light" and owner.pastures.trip==trip)
    local light=require("wicker_light_control")
    local equip,lamp=light.Equip,{}
    dark.WorkAccess=function() return false,lamp end
    local recheck
    light.Equip=function(h,item,_,pt,valid,label)
        assert(h==house and lamp==item and valid() and label=="EQUIP_FOR_DARK_ROUTE")
        recheck=valid
        return true
    end
    assert(Resources.Work(house,state,plan) and recheck and not house.walk)
    dark.WorkAccess=function() return true end
    assert(not recheck(),"cancel the lamp change when the route becomes lit")
    dark.WorkAccess,light.Equip,TheWorld.state.isnight=check,equip,nil
end
for i=1,25 do local _,outcome=step(); if outcome=="completed" then break end end
assert(not owner.pastures.trip and owner.pastures.last.brought==2 and actor.p:Dist(home)<=7 and house.picks==1)
-- Simulate reload with a deserialized coordinate-only copy. A teammate has taken
-- the remembered pile and no entity can be looked up from the old sighting.
local function copy(t)
    if type(t)~="table" then assert(type(t)~="function" and type(t)~="userdata"); return t end
    local out={}; for k,v in pairs(t) do out[k]=copy(v) end; return out
end
local saved=copy(owner.pastures)
bag=0; owner.pastures=saved
do
    local site=saved.sites[1]
    local herd,pile=site.herd,site.droppings
    TheWorld.state.isnight=true
    site.herd,site.droppings=false,false
    assert(not decide(),"grassland alone is not a reason to spend a torch")
    site.herd=true
    assert(decide().stage=="travel","known herds remain eligible")
    site.herd,site.droppings,TheWorld.state.isnight=herd,pile,nil
end
local missed=false
for i=1,35 do local plan,ok=step(); if ok=="failed" then assert(plan.stage=="return"); missed=true; break end end
assert(missed and not owner.pastures.trip and owner.pastures.last.reason=="empty" and house.picks==1 and not decide())
-- A seasonally aggressive animal invalidates an already selected native pickup.
advance(115); pile.removed=false; cow.inHeat=false; actor.p=Vector3(120,0,0)
p,s=decide(); assert(p and p.stage=="pickup" and Resources.Work(house,s,p))
cow.inHeat=true
assert(not house.pending(),"the cow entered heat before PICKUP")
advance(); p,s=decide(); assert(p.stage=="return" and p.reason=="unsafe")
cow.inHeat=false; cow.components.combat.target=ent("wilson",122)
local P=require("wicker_pasture")
assert(not P.SafePickup(house,pile),"aggression against another player must also block pickup")
Resources.Remember(house,home,"pursuit")
assert(owner.pastures.trip.returning and owner.pastures.trip.interrupted)
assert(house.picks==1)
print("PASS remembered pasture only, nearby pickup, native return, vanished manure, heat and hostile herd")

-- Saved hearth and pasture coordinates from the same-save comparison. Three
-- different subjects all head south through the same locally blocked leg.
home=Vector3(-254,0,98)
seen={}
bag=0
owner.pastures={sites={}}
local goals={{-248.73,38.20},{-250.03,7.66},{-242.05,-34.73}}
TheWorld.Map.GetTileAtPoint=function() return WORLD_TILES.SAVANNA end
for _,goal in ipairs(goals) do
    actor.p=Vector3(goal[1],0,goal[2]); advance()
    Resources.Remember(house,home)
end
assert(#owner.pastures.sites==3)
TheWorld.Map.GetTileAtPoint=function() return 1 end
actor.p=home; advance()
local wall=true
TheWorld.Pathfinder.IsClear=function(_,fx,fy,fz,tx,ty,tz)
    return not (wall and fz>=55 and tz<55)
end
for i=1,8 do
    p,s=decide()
    assert(p and p.stage=="travel")
    house.walk=nil
    local ok,why=Resources.Work(house,s,p)
    if not ok then assert(why=="no clear or safe approach"); break end
    actor.p=house.walk.point; advance()
end
local blockedAt=actor.p
assert(blockedAt:Dist(home)>35 and blockedAt:Dist(home)<45)
local record=assert(owner.pastures.blockedApproaches[1])
assert(record.x==blockedAt.x and record.z==blockedAt.z and record.count==1)
-- The normal return-home task may get her home before the pasture task resumes.
actor.p=home; advance()
assert(step().stage=="return" and not owner.pastures.trip)
assert(not decide(),"do not set off for the second or third grazing site")

-- The component's public save/load contains only serializable route evidence.
package.preload.cooking=function() return {} end
Class=function() return {} end
local Survivor=require("components/wicker_survivor")
local savedWorld=copy(Survivor.OnSave(owner))
owner={}
Survivor.OnLoad(owner,copy(savedWorld))
TheWorld.components.wicker_survivor=owner
assert(not decide(),"a reload must not erase the failed common approach")
record=assert(owner.pastures.blockedApproaches[1])

-- Other normal resource work can take over immediately.
local sapling=ent("sapling",home.x+32); sapling.p.z=home.z
sapling.components.pickable={product="twigs",CanBePicked=function() return true end}
house.resourceScan,house.resourceOrigin,house.nextResourceScan={sapling},home,GetTime()+20
local originalTarget=house.target
local scan=TheSim.FindEntities
function TheSim:FindEntities(x,y,z,r,must,...) if must and must[1]=="_combat" then return {} end return scan(self,x,y,z,r,must,...) end
house.target=function(self,id) return id=="twigs" and 5 or originalTarget(self,id) end
assert(decide().entity==sapling,"a blocked route must release the resources job")
sapling.p.x=home.x+60
assert(decide().entity==sapling,"wanted, wild growth is picked as far as the survey looks")
TheSim.FindEntities=scan
house.target=originalTarget
house.resourceScan=nil

-- A different pasture can be visited from the same hearth.
local elsewhere=Vector3(home.x+90,0,home.z)
actor.p=elsewhere; advance()
TheWorld.Map.GetTileAtPoint=function() return WORLD_TILES.SAVANNA end
Resources.Remember(house,home)
TheWorld.Map.GetTileAtPoint=function() return 1 end
actor.p=home; advance()
p=decide(); assert(p and p.destination:DistSq(elsewhere)<.01)
table.remove(owner.pastures.sites) -- retire this independent fixture target

-- Sighting a pile beyond the obstruction on the return side does not bypass
-- the route delay. A nearer pile and a pile reached from the far side do.
actor.p=Vector3(blockedAt.x,0,blockedAt.z+5); advance()
local beyond=ent("poop",blockedAt.x); beyond.p.z=blockedAt.z-8
beyond.components.inventoryitem={}
seen={beyond}
advance(); assert(not decide(),"a sighting across the obstruction is not a route")
local before=ent("poop",blockedAt.x); before.p.z=blockedAt.z+3
before.components.inventoryitem={}; seen={beyond,before}
advance(); p=decide(); assert(p and p.entity==before)
seen={beyond}; actor.p=Vector3(blockedAt.x,0,blockedAt.z-5); advance()
p=decide(); assert(p and p.entity==beyond,"can collect if already on the other side")
seen={}
Survivor.OnLoad(owner,copy(savedWorld)) -- reset independent, newly seen piles

-- A route with a different hearth is not held back. Returning to the old
-- anchor leaves its evidence intact until clearance or retry time.
local oldHome=home
home=Vector3(oldHome.x+15,0,oldHome.z); actor.p=home; advance()
assert(decide().stage=="travel")
home=oldHome; actor.p=home; advance()
assert(not decide())
local oldRetry=record.retry
t=oldRetry+.25; advance()
assert(decide().stage=="travel","ordinary world time reopens the route")
-- A genuine second failure at the same leg increases the retry interval.
for i=1,10 do local _,ok=step(); if not ok then break end end
assert(#owner.pastures.blockedApproaches==1 and owner.pastures.blockedApproaches[1].count==2)
actor.p=home; advance(); step()
assert(not decide())
-- A verified clear leg at the last failing position reopens the route early.
actor.p=Vector3(owner.pastures.blockedApproaches[1].x,0,owner.pastures.blockedApproaches[1].z)
wall=false; advance(); Resources.Remember(house,home)
assert(#owner.pastures.blockedApproaches==0)
actor.p=home; advance()
p,s=decide(); assert(Resources.Work(house,s,p))
house.walk.wickerCancelled=true; house.walk.failed()
assert(#owner.pastures.blockedApproaches==0 and not owner.pastures.trip.returning,
    "cancelled walks do not poison nearby pasture routes")
house.walk.wickerCancelled=false; house.walk.failed(); house.walk.failed()
assert(#owner.pastures.blockedApproaches==1 and owner.pastures.blockedApproaches[1].count==1)
step(); advance(); assert(not decide(),"a rejected native WALKTO must not reopen on geometry alone")
actor.p=Vector3(home.x,0,home.z-4); advance()
assert(not decide(),"moving within the hearth is not evidence an outbound step now works")
actor.p=home
owner.pastures.blockedApproaches=nil; advance()
p,s=decide(); assert(Resources.Work(house,s,p))
house.timeout()
assert(owner.pastures.blockedApproaches[1].reason=="pasture path timed out")
actor.p=blockedAt; advance()
p,s=decide(); assert(p.stage=="return" and Resources.Work(house,s,p))
house.walk.failed(); house.timeout()
assert(#owner.pastures.blockedApproaches==1 and owner.pastures.blockedApproaches[1].count==1,
    "a failed return leg is not another outbound failure")
print("PASS shared pasture approach, native path failure, alternate work and sites, save/reload, local clearance and timed retry")

-- Guide scouting starts from local sight, even when pantry demand is zero and
-- no mapped grazing area is known. Confirm queued ownership and post-order units.
owner.pastures={sites={}}
home=Vector3(0,0,0);actor.p=home;seen={};bag=0;manureTarget=0;teamReserve=0;advance()
TheWorld.Map.GetTileAtPoint=function(_,x)return x>34 and WORLD_TILES.SAVANNA or 1 end
TheWorld.Pathfinder.IsClear=function()return true end
package.loaded.wicker_survey_routes={LocalRoute=function(_,pos)return pos.z==0 and pos.x>actor.p.x end}
local order={kind="pasture_manure",id=9}
house.playerOrder=order
s={home=home,speed=6}
p=P.Observe(house,s,1,order);assert(p and p.survey and p.destination.x==16)
assert(not P.Work(house,s,p),"routine work cannot open a trip for an active Guide order")
assert(P.Work(house,s,p,order))
assert(not P.Observe(house,s,99),"routine work cannot claim the ordered trip while the Guide waits")
for i=1,8 do
    actor.p=house.walk.point;advance()
    P.Remember(house,home)
    p=P.Observe(house,s,1,order)
    assert(p.stage=="travel" and P.Work(house,s,p,order))
    if actor.p.x>22 then break end
end
local wild=ent("poop",42);wild.tags.fertilizer=true;wild.components.inventoryitem={}
seen={wild};advance()
p=P.Observe(house,s,1,order)
assert(p.stage=="pickup" and P.Work(house,s,p,order))
order.cancel=true;assert(not house.pending(),"recall during the approach cancels collection")
order.cancel=false;assert(house.pending() and bag==2)
-- The next command joins a routine unfinished trip with two pre-existing picks.
owner.pastures.trip.orderId=nil;house.playerOrder={kind="pasture_manure",id=10}
local new=house.playerOrder
owner.pastures.trip.surveySite.herd=true
wild.removed=false;advance()
p=P.Observe(house,s,1,new)
assert(p.stage=="pickup" and owner.pastures.trip.orderStartPicked==2)
assert(P.Work(house,s,p,new) and house.pending())
assert(owner.pastures.trip.picked==4)
owner.pastures.trip.returning=true
advance(0)
p=P.Observe(house,s,0,new);assert(p.stage=="return")
assert(P.Work(house,s,p,new)=="completed" and owner.pastures.last.orderBrought==2)
print("PASS unknown-pasture scouting, full-pantry pickup, recall and exclusive post-order delivery accounting")
