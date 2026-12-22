-- One actor and one serialized expedition pass through a paired surface/cave
-- fixture. Model native stock transfers, not cross-process transport (tested separately).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local yes=function() return true end
local no=function() return false end
local pt={};pt.__index=pt
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},pt) end
function pt:Get() return self.x,self.y,self.z end
function pt:DistSq(other) return (self.x-other.x)^2+(self.z-other.z)^2 end
function pt:Dist(other) return math.sqrt(self:DistSq(other)) end
function pt:LengthSq() return self.x*self.x+self.z*self.z end
function pt.__add(a,b) return Vector3(a.x+b.x,a.y+b.y,a.z+b.z) end
function pt.__sub(a,b) return Vector3(a.x-b.x,a.y-b.y,a.z-b.z) end
function pt.__mul(a,n) return Vector3(a.x*n,a.y*n,a.z*n) end
local now=0
function GetTime() return now end
ACTIONS={PICK={},MIGRATE={},MINE={},WALKTO={},EQUIP={}}
TUNING={ROCKS_MINE=6,TOTAL_DAY_TIME=480,SEG_TIME=30,STACK_SIZE_SMALLITEM=40}
local function ent(name,x,z)
    local e={prefab=name,pt=Vector3(x,0,z or 0),tags={},IsValid=yes,components={}}
    function e:GetPosition() return self.pt end
    function e:HasTag(tag) return self.tags[tag] end
    return e
end
local room,gap,safe,localBulbs=true,3,true,false
local flowers={}
local batch,packRoom,coldRoom=40,80,80
local stock={bulbs=0}
local rations=true
local portals={}
local fridge=ent("icebox",0)
local light=ent("minerhat",0)
light.components.equippable={}
light.components.fueled={currentfuel=1000,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=no}
local doer=ent("wickerbottom",0)
function doer:GetCurrentPlatform() return self.platform end
function doer:GetPhysicsRadius() return .5 end
doer.components.inventory={FindItems=function(_,fn) return fn(light) and {light} or {} end,Has=function(_,id) return false,id=="lightbulb" and stock.bulbs or 0 end}
doer.components.hunger={GetPercent=function() return .9 end}
doer.components.health={GetPercentWithPenalty=function() return 1 end}
doer.components.locomotor={GetRunSpeed=function() return 6 end}
local active=false
package.loaded.wicker_equipped_light={Active=function(_,item) return active and (item==nil or item==light) end}
package.loaded.wicker_survey_routes={LocalRoute=function()return safe end}
package.loaded.wicker_rations={Plan=function() return {kind=rations and "ready" or "wait"} end,Work=function() return false end}
package.loaded.wicker_light_fuel={IsBulbPlant=function(v) return v.prefab=="flower_cave" or v.prefab=="flower_cave_double" or v.prefab=="flower_cave_triple" end,
    Remember=function()return flowers end,BulbReserve=function() return 2 end,NearbyBulbs=function() return localBulbs end,
    BulbGap=function()return math.max(0,gap-stock.bulbs) end,
    BulbPackRoom=function()return room and math.max(0,packRoom-stock.bulbs) or 0 end,
    ExpeditionBatch=function()return batch,packRoom,coldRoom end}
local bulb=ent("lightbulb",0)
local boxCount=0
package.loaded.wicker_inventory={PackSurplus=function()
    return stock.bulbs,{{id="lightbulb",item=bulb,n=stock.bulbs,keep=0,slot=1}}
end,Destination=function(_,_,n) return fridge,n end,Usable=yes,Put=function(_,src,slot,item,store,count)
    assert(item==bulb and store==fridge);stock.bulbs=stock.bulbs-count;boxCount=boxCount+count;return count
end}
local Exp=require("wicker_bulb_expedition")
local cave=false
local travel={connected=true,HasCave=function(self)return self.connected end,
    CanEnter=function(self,v)return self.connected and v:HasTag("migrator") end,CanOpen=function(self,v)return self.connected and v.prefab=="cave_entrance" end,
    Portal=function(self)return self.entry end}
TheWorld={state={cycles=1,time=.25,isday=true},HasTag=function(_,t)return cave and t=="cave" end,
    components={wicker_survivor={},wicker_shard_travel=travel}}
TheWorld.Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsVisualGroundAtPoint=yes,IsPointNearHole=no}
TheWorld.Pathfinder={IsClear=yes}
TheSim={FindEntities=function()return portals end}
local function ba(act,v,pos)
    return {action=act,target=v,pt=pos,AddFailAction=function(self,cb)self.fail=cb end,AddSuccessAction=function(self,cb)self.success=cb end}
end
function BufferedAction(actor,v,act,tool,pos)return ba(act,v,pos) end
doer.components.playeractionpicker={GetSceneActions=function(_,v) return v.tags.migrator and {ba(ACTIONS.MIGRATE,v)} or {} end}
local h={actor=doer,available=yes,canReceive=function()return room end,eachStock=function()end,reserved=function()return 0 end,counts=function()return {} end,
    findAction=function(list,act)for _,v in ipairs(list) do if v.action==act then return v end end end}
h.submit=function(a) h.pending=a end
function h:inventoryAction(v,action) assert(v==light and action==ACTIONS.EQUIP);active=true;return true end
function h:atContainer(store,op,valid) assert(valid());return op() end
function h:action(v,act,tool,valid,settled,label)
    assert(act==ACTIONS.PICK and valid() and label=="EXPEDITION_PICK_LIGHTBULB")
    self.pick={plant=v,valid=valid,settled=settled};return true
end
local home=Vector3(0,0,0)
local surf={home=home,counts={},speed=6}
local underground={counts={},speed=6}
local entrance=ent("cave_entrance_open",3)
entrance.components.worldmigrator={id=7};entrance.tags.migrator=true
portals={entrance}
travel.connected=false
Exp.Remember(h,home);assert(not Exp.Observe(h,surf))
assert(surf.bulbWait:find("no connected cave shard",1,true))
travel.connected=true;rations=false
do
    local saved=TheWorld.components.wicker_survivor
    local far=ent("cave_entrance",195)
    local issuer={userid="test",player_classified={MapExplorer={}},CanSeePointOnMiniMap=function()return true end}
    local near=ent("cave_entrance",245)
    AllPlayers={issuer}
    ShardPortals={far,near}
    portals={}
    h.playerOrder={kind="bulbs",id=9,user="test",remaining=40}
    issuer.CanSeePointOnMiniMap=function(_,x)return x==245 end
    Exp.Remember(h,home)
    local option=assert(Exp.Observe(h,surf))
    assert(option.draft.surfacePortal.x==245,"the issuer can share mapped entrances, including distant ones")
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase)
        assert(phase=="dusk");return 30
    end}}}
    surf.untilDark=240
    assert(not Exp.Observe(h,surf) and surf.bulbWait:find("daylight"),"a long twilight is not usable day travel")
    TheWorld.net=nil
    surf.untilDark=nil
    assert(not saved.bulbPortals["24/0"],"an unseen entrance stays unknown")
    ShardPortals={};AllPlayers={};saved.bulbPortals={};h.bulbPortalView=nil
    saved.lastBulbTrip={home=home,surfaceRadius=158,untilTime=0}
    local survey=assert(Exp.Observe(h,surf))
    assert(survey.draft.surfaceRadius>=190,"unsuccessful ordered surveys expand beyond the old 140-unit ceiling")
    saved.lastBulbTrip=nil;h.playerOrder=nil
    portals={entrance}
end
localBulbs=true;assert(not Exp.Observe(h,surf),"use a locally accessible flower even when a different routine chore was selected")
localBulbs=false
Exp.Remember(h,home);local p=Exp.Observe(h,surf);assert(p.stage=="rations" and not Exp.Work(h,surf,p) and not travel.trip)
rations=true
do
    local spare=require("wicker_spare_gear")
    local fire=require("wicker_fire_fuel")
    local oldFind,oldUse=spare.Find,fire.UseFuel
    local lantern=ent("lantern",1)
    lantern.components.equippable={}
    lantern.components.fueled={currentfuel=51,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=no}
    light.components.fueled.currentfuel=0
    spare.Find=function(_,score) assert(score(lantern)==51);return lantern end
    assert(Exp.Observe(h,surf).stage=="pick_lamp")
    spare.Find=oldFind
    light.components.fueled.accepting=true
    light.components.fueled.GetPercent=function() return .11 end
    fire.UseFuel=function(_,item,stores,_,need,inspect) return stores and inspect and item==light and need() end
    assert(Exp.Observe(h,surf).stage=="refill_lamp")
    light.components.fueled.accepting=nil
    fire.UseFuel=oldUse
end
batch=80;light.components.fueled.currentfuel=220
assert(Exp.Observe(h,surf).draft.goal==40,"a single safe stack fits this lamp's remaining time")
light.components.fueled.currentfuel=1000
surf.tripClimate=function(seconds,target)
    assert(target.point.x==3 and target.entity==entrance)
    assert(seconds>=6 and seconds<20,"allow an aborted entry and walk home")
    return seconds>25
end
local prepared=assert(Exp.Observe(h,surf))
assert(prepared.draft.goal==80 and prepared.budget>280,"underground time counts for supplies only")
h.playerOrder={kind="bulbs",id=42,remaining=40}
surf.commandSurvival=true
assert(not Exp.Observe(h,surf) and not surf.bulbClimate,"no departure during recovery")
for _,kind in ipairs({"cold","hot"}) do
    surf.tripClimate=function(seconds) return {direction=kind,seconds=seconds,projected=kind=="cold" and 1 or 70} end
    assert(not Exp.Observe(h,surf) and surf.bulbClimate.direction==kind)
    assert(surf.bulbWait:find(kind=="cold" and "Warm up" or "Cool down") and surf.bulbClimate.projected)
    surf.urgentRemedies={}
    assert(not Exp.Observe(h,surf) and not surf.bulbClimate,"urgent health and hunger remedies still take priority")
    surf.urgentRemedies=nil
end
h.playerOrder,surf.commandSurvival=nil,nil
batch=40;surf.tripClimate=nil
do
    -- The gate is within sight, but home will be outside the pickup scan
    -- after the first walk. Secure the tool before starting that walk.
    local gate=ent("cave_entrance",19)
    local pick=ent("goldenpickaxe",0)
    local old=package.loaded.wicker_knowledge
    local index,kit=package.loaded.wicker_material_index,package.loaded["robot/resource_kit"]
    package.loaded["robot/resource_kit"]=nil
    gate.components.workable={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.MINE end}
    pick.components.tool={}
    h.materialSources={}
    doer.components.inventory.CanAcceptCount=function() return 1 end
    package.loaded.wicker_material_index={EachGroundTool=function(_,action,visit)
        assert(action==ACTIONS.MINE)
        visit(pick)
    end}
    portals={gate}
    h.bulbPortalView=nil
    Exp.Remember(h,home)
    local plan=assert(Exp.Observe(h,surf))
    assert(h.bulbNeedsPick and plan.entity==gate)
    package.loaded.wicker_knowledge={ToolUsable=yes,ToolStats=function(_,item,action,where)
        assert(action==ACTIONS.MINE and where==gate)
        assert(item==pick)
        return {remaining=8,hits=6}
    end}
    local fetched
    h.pickup=function(_,item,needed,_,label)
        assert(item==pick and needed() and label=="PREPARE_TRIP_TOOL")
        travel.connected=false
        assert(not needed(),"a disconnected shard cancels the pickup")
        travel.connected=true
        fetched=true
        return true
    end
    assert(Exp.Work(h,surf,plan) and fetched and not h.pending)
    h.pickup,travel.trip=nil,nil
    package.loaded.wicker_knowledge=old
    package.loaded.wicker_material_index,package.loaded["robot/resource_kit"]=index,kit
    h.materialSources,doer.components.inventory.CanAcceptCount=nil,nil
    gate.IsValid=no
    portals={entrance}
    Exp.Remember(h,home)
    assert(Exp.Observe(h,surf).entity==entrance,"the replacement portal is visible before the view expires")
end
p=assert(Exp.Observe(h,surf));assert(p.stage=="start" and Exp.Work(h,surf,p) and active and travel.trip)
assert(not h.bulbNeedsPick,"an open entrance releases the reserved tool")
assert(p.urgency>75,"an empty lighting reserve should beat optional grass harvesting")
p=assert(Exp.Observe(h,surf));assert(p.stage=="descend" and Exp.Work(h,surf,p))
local native=h.pending
assert(native.action==ACTIONS.MIGRATE and native.wickerExpedition==travel.trip and native.validfn(native))
travel.connected=false;assert(not native.validfn(native));travel.connected=true
-- The actual transport saves and rehydrates the table and same player's inventory.
local function copy(t)local c={};for k,v in pairs(t) do c[k]=type(v)=="table" and copy(v) or v end;return c end
travel.trip=copy(travel.trip)
cave=true;local stairs=ent("cave_exit",100);stairs.tags.migrator=true;stairs.components.worldmigrator={id=7}
doer.pt=stairs.pt;travel.entry=stairs;portals={}
-- Each plant can be picked once, like a distinct native ripe flower.
local flowerID=0
local function patch(servings)
    local list={}
    for _,n in ipairs(servings) do
        flowerID=flowerID+1
        local f=ent(({"flower_cave","flower_cave_double","flower_cave_triple"})[n],104)
        f.GUID=flowerID;f.ripe=true
        f.components.pickable={CanBePicked=function()return f.ripe end,numtoharvest=n}
        list[#list+1]=f
    end
    flowers=list
end
local function freshBatch(n)
    -- At the final threshold the one-bulb flower makes the boundary exact.
    local servings={}
    for i=1,math.floor((n-1)/3) do servings[#servings+1]=3 end
    local remainder=n-1-#servings*3
    if remainder>0 then servings[#servings+1]=remainder end
    servings[#servings+1]=1
    patch(servings)
end
local function moveTime(by)
    now=now+by
    local elapsed=TheWorld.state.time*480+by
    TheWorld.state.cycles=TheWorld.state.cycles+math.floor(elapsed/480)
    TheWorld.state.time=elapsed%480/480
end
local function harvest(amount)
    local plant=assert(h.pick.plant)
    assert(plant.ripe and h.pick.valid())
    plant.ripe=false;stock.bulbs=stock.bulbs+amount
    local native={wickerPicked=true,target=plant}
    local before=travel.trip.picked
    assert(h.pick.settled(native),"actual bulbs added by the actor's own completed PICK")
    assert(travel.trip.picked==before+amount)
    h.pick.settled(native)
    assert(travel.trip.picked==before+amount,"repeated observation of one completed PICK must not pay twice")
end
local function pickToGoal(goal)
    while travel.trip.picked<goal do
        local option=assert(Exp.Observe(h,underground))
        assert(option.stage=="pick","left cave before the batch was complete with safe bulbs in reach")
        assert(Exp.Work(h,underground,option))
        harvest(option.entity.components.pickable.numtoharvest)
        moveTime(5)
    end
    assert(travel.trip.picked==goal)
    -- A further ripe plant is present. Reaching the quota alone should turn the bot homeward.
    patch({3})
    assert(Exp.Observe(h,underground).stage=="ascend")
end
local function returnAndChill(expected)
    local option=assert(Exp.Observe(h,underground))
    assert((option.stage=="ascend" or option.stage=="turn_back") and Exp.Work(h,underground,option))
    assert(h.pending.action==ACTIONS.MIGRATE and h.pending.validfn(h.pending))
    local saved=copy(travel.trip)
    travel.trip=copy(saved);cave=false;doer.pt=home;travel.entry=entrance;portals={entrance}
    local before=boxCount
    option=assert(Exp.Observe(h,surf))
    assert(option.stage=="chill" and Exp.Work(h,surf,option))
    assert(boxCount-before==expected)
    assert(Exp.Work(h,surf,Exp.Observe(h,surf))=="completed" and not travel.trip)
    assert(TheWorld.components.wicker_survivor.lastBulbTrip.chilled==expected)
    return saved
end
local function reenter(request)
    batch=request; gap=request;stock.bulbs=0;active=true;now=now+1
    cave=false;doer.pt=home;travel.entry=entrance;portals={entrance}
    TheWorld.components.wicker_survivor.lastBulbTrip=nil
    Exp.Remember(h,home)
    local start=assert(Exp.Observe(h,surf))
    assert(start.stage=="start" and start.draft.goal==request and start.draft.batchVersion==1)
    assert(Exp.Work(h,surf,start))
    travel.trip=copy(travel.trip)
    cave=true;doer.pt=stairs.pt;travel.entry=stairs;portals={}
    freshBatch(request)
    local arrival=assert(Exp.Observe(h,underground))
    assert(arrival.stage=="arrived" and Exp.Work(h,underground,arrival))
end
assert(travel.trip.goal==40 and travel.trip.batchVersion==1,"a low surface gap still requires one whole cave batch")
freshBatch(40)
Exp.Remember(h,nil,"dark")
assert(not travel.trip.stop,"let Survival equip the restored lamp next to the paired arrival stairs")
now=now+6;Exp.Remember(h,nil,"dark")
assert(travel.trip.stop=="dark","persistent darkness after equipping requires return")
travel.trip=copy(travel.trip);travel.trip.stop=nil
Exp.Remember(h,nil,"dark");assert(not travel.trip.stop)
Exp.Remember(h,nil,"pursuit");assert(travel.trip.stop=="pursuit","arrival never suppresses pursuit")
travel.trip.stop=nil
p=assert(Exp.Observe(h,underground));assert(p.stage=="arrived" and Exp.Work(h,underground,p))
local a=h.pick
room=false;assert(not a.valid());room=true
local missing=a.plant;missing.ripe=false;stock.bulbs=3
assert(not a.settled({wickerPicked=false,target=missing}) and travel.trip.picked==0,"teammate's flower and unrelated pack gain")
-- Reselect another real plant after a failed action. A pre-existing stack in the pack is not part of this trip's harvest.
freshBatch(40)
pickToGoal(40)
local old=returnAndChill(40)
assert(stock.bulbs==3,"chilling the batch must leave the three unrelated carried bulbs")
assert(not Exp.Observe(h,surf),"avoid immediately reopening the same round trip")
reenter(80)
pickToGoal(80)
returnAndChill(80)
-- With 79 collected and more room than one slot, a three-bulb native
-- yield would still overshoot the requested two-stack limit. Prefer a single
-- flower if there is one, otherwise take home the 79 already collected.
reenter(80)
travel.trip.picked=79;stock.bulbs=79;packRoom=120
patch({3,1})
local last=assert(Exp.Observe(h,underground))
assert(last.stage=="pick" and last.entity.components.pickable.numtoharvest==1)
patch({3})
assert(Exp.Observe(h,underground).stage=="turn_back","do not report a hypothetical partial stock PICK")
returnAndChill(79);packRoom=80
-- At the lower target a whole three-bulb yield fits: count all 42 native
-- bulbs, instead of dropping the extra two from the expedition receipt.
reenter(40)
travel.trip.picked=39;stock.bulbs=39;patch({3})
local triple=assert(Exp.Observe(h,underground))
assert(triple.stage=="pick" and Exp.Work(h,underground,triple))
harvest(3);assert(travel.trip.picked==42)
returnAndChill(42)
-- A safe, partially harvested old save resumes toward the one-stack minimum.
-- An older trip already stopped or returning keeps its homebound direction.
reenter(40)
travel.trip.goal=6;travel.trip.batchVersion=nil;travel.trip.picked=6;stock.bulbs=6
travel.trip=copy(travel.trip)
assert(Exp.Observe(h,underground).stage=="pick" and travel.trip.goal==40 and travel.trip.picked==6)
local legacy=copy(travel.trip); legacy.goal=6;legacy.batchVersion=nil;legacy.phase="returning"
travel.trip=legacy;assert(Exp.Observe(h,underground).stage=="ascend")
legacy.phase="collect";legacy.stop="pursuit"
assert(Exp.Observe(h,underground).stage=="ascend")
returnAndChill(6)
-- A depleted torch can be replaced by a carried light without throwing away
-- a safe batch. Persistent darkness still sends it home after the native swap.
reenter(80)
harvest(3)
active=false
Exp.Remember(h,nil,"dark")
assert(not travel.trip.stop)
now=now+1;active=true
Exp.Remember(h,nil,nil)
assert(Exp.Observe(h,underground).stage=="pick")
now=now+9;Exp.Remember(h,nil,nil)
active=false;Exp.Remember(h,nil,"dark")
now=now+4;Exp.Remember(h,nil,"dark")
assert(travel.trip.stop=="dark")
active=true;returnAndChill(3)
-- An attack after the first genuine harvest interrupts an eighty-bulb route.
reenter(80)
harvest(3);Exp.Remember(h,nil,"pursuit")
assert(travel.trip.picked==3 and travel.trip.goal==80)
returnAndChill(3)
cave=true;doer.pt=stairs.pt;travel.entry=stairs
travel.trip=copy(old);travel.trip.phase="collect";travel.trip.picked=0
active=true;light.components.fueled.currentfuel=22
p=assert(Exp.Observe(h,underground));assert(p.stage=="ascend")
light.components.fueled.currentfuel=1000;Exp.Remember(h,nil,"pursuit")
assert(Exp.Observe(h,underground).stage=="ascend")
doer.tags.playerghost=true
assert(Exp.GhostReturn(h,no) and h.pending.action==ACTIONS.MIGRATE and h.pending.wickerExpedition==travel.trip)
assert(h.pending.validfn(h.pending) and travel.trip.phase=="returning")
local actualPicker=doer.components.playeractionpicker
doer.components.playeractionpicker={GetSceneActions=function()return {} end}
assert(Exp.GhostReturn(h,no)==false,"a ghost cannot bypass the engine's missing action")
doer.components.playeractionpicker=actualPicker
doer.pt=Vector3(stairs.pt.x+12,0,0)
TheWorld.Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsPointNearHole=no}
TheWorld.Pathfinder={IsClear=yes}
local localReviver=false
assert(Exp.GhostReturn(h,function()return localReviver end) and h.pending.action==ACTIONS.WALKTO and h.pending.validfn())
localReviver=true;now=now+2;assert(not h.pending.validfn(),"abandon the exit approach for a nearby usable reviver")
cave=false
assert(Exp.GhostReturn(h,no)==nil,"ordinary surface haunt recovery resumes on arrival")
print("PASS 40/80-bulb cave batches, attributable single PICK, cold storage, early safe return, legacy trips and ghost recovery")

-- The native Caves case had IsAboveGround=false, IsPassable=true,
-- IsVisualGround=true and no platform at the actor's actual feet.
do
    doer.tags.playerghost=nil
    travel.trip=nil
    reenter(40)
    harvest(h.pick.plant.components.pickable.numtoharvest)
    local counted=travel.trip.picked
    local origin=Vector3(102.77,0,-10.37)
    doer.pt=origin
    patch({2,2})
    local alongBank=(stairs.pt-origin)*(1/stairs.pt:Dist(origin))
    for i,f in ipairs(flowers) do f.pt=origin+alongBank*(3+i*.4) end
    local mode="ledge"
    local obstructed=false
    local function radius(x,z) return math.sqrt((x-origin.x)^2+(z-origin.z)^2) end
    local map={}
    function map:IsAboveGroundAtPoint(x,y,z) return radius(x,z)>=1.2 end
    function map:IsVisualGroundAtPoint(x,y,z)
        local d=radius(x,z)
        if mode=="void" and d<1.2 then return false end
        if mode=="gap" and d>.12 and d<1.12 then return false end
        return true
    end
    function map:IsPassableAtPoint(x,y,z) return self:IsAboveGroundAtPoint(x,y,z) or self:IsVisualGroundAtPoint(x,y,z) end
    map.IsOceanAtPoint=no;map.IsPointNearHole=no
    function map:IsGroundTargetBlocked(p) return obstructed and radius(p.x,p.z)>.1 end
    function map:GetPlatformAtPoint() return doer.platform end
    TheWorld.Map=map
    -- Stock pathfinding rejects every start in the false land tile, even
    -- when collision and visual ground extend continuously onto the bank.
    TheWorld.Pathfinder={IsClear=function(_,x,y,z) return not obstructed and map:IsAboveGroundAtPoint(x,y,z) end}
    local search=package.loaded.wicker_survey_routes
    local oldRoute=search.LocalRoute
    local nativeChecks=assert(loadfile("autonomous_wickerbottom/scripts/wicker_survey_routes.lua"))()
    search.LocalRoute=nativeChecks.LocalRoute

    local function rejectsEdge(why)
        local p=Exp.Observe(h,cave and underground or surf)
        assert(not p or p.stage~="edge_step",why)
        assert(travel.trip.picked==counted and stock.bulbs==counted)
    end
    mode="void";rejectsEdge("a true impassable origin has no visual lip to walk on")
    mode="gap";rejectsEdge("visual origin and valid endpoint cannot bridge an intervening void")
    mode="ledge";doer.platform={};rejectsEdge("a platform requires its own movement rules");doer.platform=nil
    cave=false;rejectsEdge("ordinary surface travel does not invoke cave ledge recovery");cave=true
    obstructed=true;rejectsEdge("a blocking native structure forbids the short step");obstructed=false
    travel.trip.phase,travel.trip.stop="returning","no safe unexplored passage"
    assert(not map:IsAboveGroundAtPoint(origin:Get()) and map:IsPassableAtPoint(origin:Get()) and map:IsVisualGroundAtPoint(origin:Get()))
    local p=assert(Exp.Observe(h,underground))
    assert(p.stage=="edge_step","recover locally before abandoning this harvest")
    h.pending=nil;assert(Exp.Work(h,underground,p))
    local a=assert(h.pending)
    assert(a.action==ACTIONS.WALKTO and a.wickerStep=="BULB_STEP_ONTO_GROUND")
    assert(a.pt and a.pt:Dist(origin)<=3.01 and map:IsAboveGroundAtPoint(a.pt:Get()) and a.validfn(a))
    mode="gap";assert(not a.validfn(a),"cancel an unexecuted short step if the intervening footing disappears")
    mode="ledge";assert(a.validfn(a))
    a.success(a);assert(not a.wickerEffect and travel.trip.stop,"reporting arrival while still on the lip cannot clear a failed route")
    local retry=assert(Exp.Observe(h,underground));assert(retry.stage=="edge_step" and Exp.Work(h,underground,retry))
    a=h.pending
    doer.pt=a.pt
    a.success(a);assert(a.wickerEffect and travel.trip.phase=="collect" and not travel.trip.stop)
    assert(travel.trip.picked==counted and stock.bulbs==counted,"walking onto rock must not book a flower")
    local nextPlant=assert(Exp.Observe(h,underground))
    assert(nextPlant.stage=="pick" and nextPlant.entity.ripe and Exp.Work(h,underground,nextPlant))
    harvest(nextPlant.entity.components.pickable.numtoharvest)
    doer.pt=origin
    travel.trip.stop="no safe unexplored passage"
    Exp.Remember(h,nil,"pursuit")
    local flee=Exp.Observe(h,underground)
    assert(flee.stage=="edge_step" and Exp.Work(h,underground,flee))
    doer.pt=h.pending.pt;h.pending.success()
    assert(travel.trip.stop=="pursuit" and Exp.Observe(h,underground).stage=="return_path",
        "a real threat supersedes the old route failure and still returns after landing on rock")
    search.LocalRoute=oldRoute
end
print("PASS cave rim native WALKTO, continuous visual footing, no void or platform crossing, quota preserved and native PICK resumed")

-- A replayed home leg had a walkable grid node on either side of a
-- clipped shoreline. The old breadcrumb was ten units behind her.
do
    cave=false
    safe=true
    doer.pt=Vector3(0,0,0)
    TheWorld.Map.GetTileCenterPoint=yes
    travel.trip={kind="bulbs",phase="returning",home={x=100,z=0}}
    local oldRoute=package.loaded.wicker_long_route
    local oldNav=package.loaded.wicker_land_navigation
    local status="searching"
    package.loaded.wicker_long_route={Status=function() return status end,Next=function() end}
    package.loaded.wicker_land_navigation={Leg=function(_,from,to) return math.abs(to.z)>2 end}
    local p={stage="home",point=Vector3(-10,0,0)}
    h.pending=nil
    assert(not Exp.Work(h,surf,p) and not h.pending and not travel.trip.stop)
    status="found"
    assert(Exp.Work(h,surf,p) and h.pending.wickerStep=="BULB_HOME")
    local step=h.pending.pt
    assert(step.x>0 and math.abs(step.z)>2 and step:Dist(doer.pt)<=11.01 and h.pending.validfn(),
        "sidestep along walkable land instead of returning to the same stale point")
    package.loaded.wicker_long_route=oldRoute
    package.loaded.wicker_land_navigation=oldNav
end
print("PASS route search survives a tick and a clipped shore does not send her back to a stale waypoint")
