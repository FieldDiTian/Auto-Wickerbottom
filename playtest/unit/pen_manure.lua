-- Captured home/actor/gate/dropping positions from the isolated server.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
package.preload.cooking=function() return {} end
package.loaded.wicker_kitchen={}
local Pasture=require("wicker_pasture")
local Feed=require("wicker_beefalo_feed")
local Pen=require("wicker_beefalo_pen")
local Nutrients=require("wicker_farm_nutrients")
local function yes()return true end
local function no()return false end
local V={}; V.__index=V
function Vector3(x,y,z)return setmetatable({x=x,y=y,z=z},V) end
function V:Get()return self.x,self.y,self.z end
function V.__add(a,b)return Vector3(a.x+b.x,0,a.z+b.z) end
function V.__sub(a,b)return Vector3(a.x-b.x,0,a.z-b.z) end
function V.__mul(a,n)return Vector3(a.x*n,0,a.z*n) end
function V:DistSq(q)return (self.x-q.x)^2+(self.z-q.z)^2 end
function V:Dist(q)return math.sqrt(self:DistSq(q)) end
local tick=0
function GetTime()return tick end
TUNING={TOTAL_DAY_TIME=480,BEEFALO_TARGET_DIST=5}
ACTIONS={ACTIVATE={},PICKUP={}}
local receipt={}
TheWorld={state={cycles=1,time=0},Map={IsPassableAtPoint=yes,IsPointNearHole=no},
    components={wicker_survivor={},wicker_hearth={SetPen=function(_,gate,outside) receipt={gate,outside} end}}}
local nearby={}
local function entity(name,x,z)
    local v={prefab=name,GUID=#nearby+1,pt=Vector3(x,0,z),alive=true,components={},IsInLimbo=no}
    function v:IsValid()return self.alive end
    function v:GetPosition()return self.pt end
    function v:GetDistanceSqToInst(other)return self.pt:DistSq(other.pt) end
    function v:HasTag(tag)return tag=="scarytoprey" and self.heat end
    nearby[#nearby+1]=v
    return v
end
local opened=false
local function post(x,z,gate)
    local v=entity(gate and "fence_gate" or "fence",x,z)
    if gate then v._isopen={value=function()return opened end} end
    return v
end
for x=98.5,106.5 do post(x,197.5);post(x,205.5) end
for z=198.5,204.5 do post(98.5,z,z==201.5 or z==202.5);post(106.5,z) end
local cow=entity("beefalo",102,201.5)
cow.components.combat={}
local pile=entity("poop",101,201.5)
pile.components.inventoryitem={}
local actor=entity("wickerbottom",95.14,201.61)
actor.components.inventory={CanAcceptCount=function()return 1 end}
local home=Vector3(82,0,194)
TheSim={FindEntities=function()return {cow,pile} end}
local count,actions=0,{}
local goal=4
local h={actor=actor,nearby=nearby,available=yes,counts=function()return {poop=count} end,
    target=function(_,name,default)return name=="poop" and goal or default end,reserved=function()return 0 end}
function h:walkOut(g,q,valid)
    assert(not valid or valid()); actions[#actions+1]=q.x<98.5 and "outside" or "inside"; actor.pt=q;return true
end
function h:action(v,id,_,valid,settled)
    assert(id==ACTIONS.ACTIVATE and valid());actions[#actions+1]=opened and "close" or "open";opened=not opened
    assert(settled()~=false);return true
end
function h:pickup(v,valid)
    assert(valid() and opened and Pen.Inside(h,Pen.Find(h,pile)));actions[#actions+1]="pickup"
    v.alive=false; count=count+1; return true
end
local function nextPlan()
    tick=tick+2
    local s={home=home,pen=h.openGate~=nil}
    return Pasture.Observe(h,s,Nutrients.ManureSupplyGap(h,h:counts())),s
end
local function reset(playerOpen)
    pile.alive,opened,h.openGate,h.exitPoint,h.penVisit,h.checkedPenOnLoad,cow.heat=true,playerOpen,nil,nil,nil,nil,false
    actor.pt=Vector3(95.14,0,201.61);actions={};receipt={};count=0
end
reset(false)
for i=1,4 do
    local p,s=nextPlan();assert(p and p.pen and not s.pen and Pasture.Collect(h,p))
end
local p,s=nextPlan(); assert(not p and s.pen and receipt[1]==h.openGate)
assert(Feed.CloseGate(h));assert(Feed.CloseGate(h))
assert(table.concat(actions,",")=="outside,open,inside,pickup,outside,close")
reset(true)
p=nextPlan();assert(Pasture.Collect(h,p))
p=nextPlan();assert(Pasture.Collect(h,p))
p=nextPlan();assert(p.kind=="pen_exit" and Pasture.LeavePen(h,p))
nextPlan();assert(opened and not receipt[1] and table.concat(actions,",")=="inside,pickup,outside")
reset(false)
p=nextPlan();Pasture.Collect(h,p);p=nextPlan();Pasture.Collect(h,p)
cow.heat=true
p,s=nextPlan();assert(not p and s.pen)
assert(Feed.CloseGate(h) and not opened and actions[#actions]=="close","heat detected before crossing")
reset(false)
cow.components.combat.target=actor;assert(not nextPlan());cow.components.combat.target=nil
reset(false)
p=nextPlan();Pasture.Collect(h,p);p=nextPlan();Pasture.Collect(h,p);p=nextPlan();Pasture.Collect(h,p)
pile.alive=false;h.penVisit=nil;h.checkedPenOnLoad=nil
p,s=nextPlan();assert(not p and s.pen and Feed.CloseGate(h) and Feed.CloseGate(h),"reload after target vanished")
reset(true); actor.pt=Vector3(101,0,201.5);pile.alive=false
p=nextPlan();assert(p.kind=="pen_exit" and Pasture.LeavePen(h,p) and opened,"reload in a borrowed pen")
reset(false);pile.pt=Vector3(96,0,201.5)
p=nextPlan();assert(p and not p.pen,"dropping outside the same closed gate is an ordinary pickup")
print("PASS observed double-gate layout, full round trip, borrowed gate, heat, aggression, missing target and reload")

-- With the pantry goal disabled, an unfertilized crop still needs a dropping.
-- A teammate fertilizing it while the gate is open cancels entry and pickup.
reset(false)
goal=0
pile.pt=Vector3(101,0,201.5)
local crop=entity("farm_plant_potato",home.x,home.z)
crop.plant_def={nutrient_consumption={0,0,8}}
local soilManure=0
h.farmTiles={home}
WORLD_TILES={FARMING_SOIL=1}
EQUIPSLOTS={HANDS="hands"}
h.eachStock=function()end
actor.components.inventory.GetEquippedItem=function()end
TheWorld.Map.GetTileAtPoint=function()return WORLD_TILES.FARMING_SOIL end
TheWorld.Map.GetTileCoordsAtPoint=function()return 10,20 end
TheWorld.Map.GetEntitiesOnTileAtPoint=function()return {crop} end
TheWorld.components.farming_manager={GetTileNutrients=function()return 0,0,soilManure end}
package.preload["prefabs/fertilizer_nutrient_defs"]=function()return {FERTILIZER_DEFS={poop={nutrients={0,0,8}}}} end
p=nextPlan();assert(p and Pasture.Collect(h,p))
p=nextPlan();assert(p and Pasture.Collect(h,p) and opened)
p=nextPlan();assert(p and p.entity==pile)
soilManure=8
assert(not Pasture.Collect(h,p),"the pending entry must not continue once the field is fertilized")
p,s=nextPlan();assert(not p and s.pen and Feed.CloseGate(h) and not opened and pile.alive)
print("PASS field-only manure demand admits collection and releases the gate after teammate fertilization")
goal=nil;h.farmTiles=nil
assert(Nutrients.VillageSupplyGap(h,{poop=0})==80 and Nutrients.VillageSupplyGap(h,{poop=40})==40)
assert(Nutrients.VillageSupplyGap(h,{poop=41})==0 and Nutrients.ManureSupplyGap(h,{poop=0})==0)
goal=3
assert(Nutrients.VillageSupplyGap(h,{poop=0})==3)
goal=0
assert(Nutrients.VillageSupplyGap(h,{poop=0})==0)
h.farmTiles={home};soilManure=0
assert(Nutrients.VillageSupplyGap(h,{poop=0})==1)

-- Two plants can share a native soil tile across the selection boundary. A
-- teammate removing the in-range plant must cancel a pending deployment.
TILE_SCALE=4
ACTIONS.DEPLOY_TILEARRIVE={id="DEPLOY_TILEARRIVE"}
package.loaded.wicker_command_field={LightAt=function()end,VisitForInspection=function()end}
package.loaded.wicker_field_safety={SafeAt=yes}
local Command=require("wicker_command_manure")
local marked=entity("farm_plant_potato",16,0)
local outside=entity("farm_plant_potato",16.01,0)
for _,v in ipairs({marked,outside}) do
    v.HasTag=function(_,tag)return tag=="farm_plant" end
    v.plant_def={nutrient_consumption={0,0,8}}
end
local fertilizer=entity("poop",0,0)
fertilizer.HasTag=function(_,tag)return tag=="tile_deploy" end
fertilizer.components.fertilizer={nutrients={0,0,8}}
fertilizer.components.deployable={}
TheWorld.Map.GetTileCenterPoint=function()return 16,0,0 end
TheWorld.Map.GetEntitiesOnTileAtPoint=function()return {marked,outside} end
TheSim.FindEntities=function()return marked.alive and {marked,outside} or {outside} end
h.eachStock=function(_,cb)cb(fertilizer,true) end
local attempt
h.point=function(_,tile,item,act,valid,settled)
    assert(act==ACTIONS.DEPLOY_TILEARRIVE and item==fertilizer and tile.x==16 and valid())
    attempt={valid=valid,settled=settled}
    return true
end
local order={kind="fertilize",id=1,x=0,z=0}
h.playerOrder=order
soilManure=0
do
    local best,short,uses=Nutrients.Best(h,marked:GetPosition(),{marked})
    assert(best.held and short and uses==1)
    soilManure=8
    assert(not Nutrients.Best(h,marked:GetPosition(),{marked}))
    soilManure=0
end
assert(Command.Work(h,{home=home},order))
marked.alive=false
assert(not attempt.valid() and Command.Work(h,{home=home},order)=="done","outside crop cannot hold a stale deployment")
marked.alive=true
assert(Command.Work(h,{home=home},order))
soilManure=8
assert(not attempt.valid(),"a teammate has supplied the missing nutrient")
assert(Command.Work(h,{home=home},order)=="done","an outside plant on the same native tile cannot justify a second dose")
print("PASS four-turf fertilizer boundary, shared tile, teammate fertilizer and mid-approach crop removal")

-- A base beside the savanna may see three piles at once: an enclosed pen,
-- a tethered trainee outside the pen, and a wild herd on the other side.
reset(false)
local owner=TheWorld.components.wicker_survivor
owner.pastures={sites={}}
WORLD_TILES.SAVANNA=42
TheWorld.Map.GetTileAtPoint=function()return WORLD_TILES.SAVANNA end
local stray=entity("beefalo",94,199);stray.components.follower={leader=actor}
local domesticPile=entity("poop",95,199);domesticPile.components.inventoryitem={}
local wildCow=entity("beefalo",97,204)
local wildPile=entity("poop",96,204);wildPile.components.inventoryitem={}
local inPen=pile;inPen.pt=Vector3(101,0,201.5)
cow.components.domesticatable={GetDomestication=function()return .2 end}
TheSim.FindEntities=function()return {cow,stray,wildCow,inPen,domesticPile,wildPile} end
local collected=0
actor.components.inventory.Has=function()return collected>0,collected end
h.pickup=function(_,v,valid,settled)
    assert(v==wildPile and valid())
    v.alive=false;collected=collected+3;settled(3)
    return true
end
order={kind="pasture_manure",id=11};h.playerOrder=order;tick=tick+2
s={home=home,speed=6}
Pasture.Remember(h,home)
p=Pasture.Observe(h,s,1,order)
assert(p.kind=="pasture" and p.stage=="pickup" and p.entity==wildPile)
assert(Pasture.Work(h,s,p,order) and owner.pastures.trip.picked==3)
h.stores={entity("treasurechest",home.x+2,home.z)};tick=tick+2
assert(actor.pt:Dist(home)>7,"pile is well outside the hearth arrival point")
p=Pasture.Observe(h,s,1,order)
assert(p.stage=="return" and Pasture.Work(h,s,p,order)=="completed")
assert(owner.pastures.last.orderId==order.id and owner.pastures.last.orderBrought==3 and inPen.alive and domesticPile.alive)
print("PASS wild manure near the hearth enters its delivery receipt immediately, leaving enclosed and tethered animals' piles")
