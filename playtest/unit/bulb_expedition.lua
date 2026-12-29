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
local lampGoal=0
local portals={}
local fridge=ent("icebox",0)
local light=ent("minerhat",0)
light.components.equippable={}
light.components.fueled={currentfuel=1000,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=no}
local doer=ent("wickerbottom",0)
function doer:GetCurrentPlatform() return self.platform end
function doer:GetPhysicsRadius() return .5 end
doer.components.inventory={equipslots={},FindItems=function(_,fn) return fn(light) and {light} or {} end,Has=function(_,id) return false,id=="lightbulb" and stock.bulbs or 0 end}
doer.components.hunger={GetPercent=function() return .9 end}
doer.components.health={GetPercentWithPenalty=function() return 1 end}
doer.components.locomotor={GetRunSpeed=function() return 6 end}
local active=false
package.loaded.wicker_equipped_light={Active=function(_,item) return active and (item==nil or item==light) end}
package.loaded.wicker_survey_routes={LocalRoute=function()return safe end}
package.loaded.wicker_rations={Plan=function() return {kind=rations and "ready" or "wait",carried=rations and {dragonpie=1} or nil} end,Work=function() return false end}
package.loaded.wicker_light_fuel={IsBulbPlant=function(v) return v.prefab=="flower_cave" or v.prefab=="flower_cave_double" or v.prefab=="flower_cave_triple" end,
    Remember=function()return flowers end,BulbReserve=function() return 2 end,NearbyBulbs=function() return localBulbs end,
    BulbGap=function()return math.max(0,gap-stock.bulbs) end,
    BulbPackRoom=function()return room and math.max(0,packRoom-stock.bulbs) or 0 end,
    LightingBatch=function()return lampGoal,packRoom,coldRoom end,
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
-- A disabled expedition must not even start checking optional supplies.
local autonomy=require("wicker_autonomy")
assert(not Exp.Observe(h,surf) and not surf.bulbWait)
h.playerOrder={kind="bulbs",id=8}
assert(not Exp.Observe(h,surf) and surf.bulbWait:find("no connected cave shard",1,true))
h.playerOrder=nil
-- A lighting deficit is independent of the mission switch and never overrides orders.
travel.connected=true
lampGoal=40
Exp.Remember(h,home)
doer.IsInLight=yes
TheSim.GetLightAtPoint=function() return 0 end
assert(not Exp.Observe(h,surf),"day flag alone cannot light the walk to the ration chest")
TheSim.GetLightAtPoint=function() return 1 end
local auto=assert(Exp.Observe(h,surf))
assert(auto.draft.lighting and not auto.draft.mission and auto.draft.goal==40)
do
    local f=light.components.fueled
    local original=f.currentfuel
    local spare=require("wicker_spare_gear")
    local find=spare.Find
    spare.Find=function() end
    rations=false
    f.currentfuel=4
    assert(not Exp.Observe(h,surf) and surf.bulbWait:find("Insufficient lamp"),"do not pack for an impossible descent")
    local backup=ent("lantern",1)
    backup.components.equippable={}
    backup.components.fueled={currentfuel=51,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=no}
    spare.Find=function() return backup end
    assert(Exp.Observe(h,surf).stage=="pick_lamp","collect a real light before drawing food")
    spare.Find=find
    f.currentfuel=31
    assert(Exp.Observe(h,surf).stage=="rations","resume packing when lit")
    rations=true
    f.currentfuel=39.5
    assert(Exp.ProtectCharge(h,14),"a night outing must leave a viable descent")
    assert(Exp.ProtectCharge(h,8),"waiting for stable light before stowing uses the same charge")
    assert(not Exp.ProtectCharge(h,5),"the lamp has time for short work and stowing")
    travel.connected=false
    assert(not Exp.ProtectCharge(h,14))
    travel.connected=true
    lampGoal=0
    assert(not Exp.ProtectCharge(h,14),"a stocked base has no reason to delay")
    lampGoal=40
    travel.trip=auto.draft
    assert(not Exp.ProtectCharge(h,14),"the expedition may spend its own reserve")
    travel.trip=nil
    f.currentfuel=original
end
h.playerOrder={kind="follow"}
assert(not Exp.Observe(h,surf) and not Exp.Work(h,surf,auto))
h.playerOrder=nil
lampGoal=0
assert(not Exp.Work(h,surf,auto))
lampGoal=40
travel.trip=auto.draft
TheWorld.state.isday=false
active=true
assert(Exp.Observe(h,surf).stage=="descend","a full worn lamp covers travel across dusk")
light.components.fueled.currentfuel=20
assert(Exp.Observe(h,surf).stage=="turn_back","never rely on unpicked bulbs")
light.components.fueled.currentfuel=1000
TheWorld.state.isday=true
active=false
travel.trip=nil
light.prefab="torch"
assert(not Exp.Observe(h,surf) and surf.bulbWait)
light.prefab="minerhat"
h.bulbPortalView=nil
TheWorld.components.wicker_survivor.bulbPortals={}
local search=assert(Exp.Observe(h,surf))
assert(search.draft.surfaceRadius>140,"a full lamp and daylight should allow more than a local scan")
do
    TheWorld.meta={session_identifier="light-survey"}
    local atlas=require("robot/atlas")
    local grid=atlas.Explored(atlas.Local(TheWorld))
    local explored=require("robot/explored")
    for _,x in ipairs({16,48}) do
        for _,z in ipairs({-48,-16,16,48}) do explored.See(grid,x,z,1) end
    end
    travel.trip=search.draft
    travel.trip.heading=0
    local route=Exp.Observe(h,surf)
    assert(route.tripActive and route.lighting and route.stage=="survey" and route.point.x<0,"leave known ground for the unsurveyed side")
    assert(not travel.trip.surfacePortal,"coverage never reveals a gate")
    do
        local t,previous=travel.trip,h.pending
        assert(Exp.Work(h,surf,route))
        local attempt=h.pending
        attempt.fail()
        local new=Exp.Observe(h,surf)
        assert(new and new.stage=="survey" and new.point:DistSq(route.point)>1)
        assert(attempt.wickerReselect,"a failed survey cell must not defer the entire trip")
        attempt.fail()
        assert(t.blocks==1,"one failed leg is one refusal")
        assert(Exp.Work(h,surf,new))
        h.pending.wickerCancelled=true
        h.pending.fail()
        assert(not h.pending.wickerReselect and t.blocks==1)
        h.pending.wickerCancelled=nil
        travel.trip=nil
        h.pending.fail()
        assert(not h.pending.wickerReselect and t.blocks==1)
        t.blocks,t.visited=nil,{}
        travel.trip,h.pending=t,previous
    end
    local net=TheWorld.net
    TheWorld.net={components={clock={GetTimeUntilPhase=function(_,phase)
        return phase=="dusk" and 5 or 155
    end}}}
    surf.untilDark=155
    assert(Exp.Observe(h,surf).stage=="survey","do not displace warm gear merely because dusk is close")
    TheWorld.state.isday,TheWorld.state.isdusk=false,true
    assert(Exp.Observe(h,surf).stage=="survey","lighted dusk should not alternate climate gear and headlamp")
    surf.untilDark=3
    assert(Exp.Observe(h,surf).stage=="equip_lamp","secure light when night is actually near")
    TheWorld.net,surf.untilDark=net,nil
    TheWorld.state.isday,TheWorld.state.isdusk=true,nil
    light.components.fueled.currentfuel=15
    assert(Exp.Observe(h,surf).stage=="turn_back")
    travel.trip=nil
    TheWorld.components.wicker_survivor.atlas=nil
    TheWorld.meta=nil
end
-- A long search is not necessarily a long walk home. Fail closed without
-- a route and retain only positions, never live A* objects, across shards.
do
    local oldRoute,oldNav=package.loaded.wicker_long_route,package.loaded.wicker_land_navigation
    local status,clear="searching",true
    local path={Vector3(100,0,0),Vector3(89,0,0),Vector3(50,0,4),home}
    TheWorld.Map.GetTileCenterPoint=yes
    package.loaded.wicker_long_route={Status=function(actor,cache,goal)
        assert(goal.x==0)
        cache.longRoute={steps=path}
        return status
    end,Kill=no,Next=function(a,cache,leg) if leg(a,a:GetPosition(),path[2]) then return path[2] end end}
    package.loaded.wicker_land_navigation={Leg=function() return clear end}
    travel.trip=search.draft
    local t=travel.trip
    local trail={{x=0,z=0},{x=0,z=150},{x=100,z=150},{x=100,z=0}}
    t.surfacePath=trail
    doer.pt=path[1]
    active=true
    light.components.fueled.currentfuel=84
    TheWorld.state.isday=false
    local check=Exp.Observe(h,surf)
    assert(check.stage=="check_return","price a walking route before charging for the whole survey")
    assert(Exp.Work(h,surf,check)=="continue" and t.surfacePath==trail)
    status="found"
    assert(Exp.Work(h,surf,check)=="continue")
    assert(t.surfacePath~=trail and t.surfacePath[1].x==0 and not getmetatable(t.surfacePath[1]))
    assert(t.walked==trail,"shorter estimated route cannot erase the confirmed survey trail")
    assert(Exp.Observe(h,surf).stage=="survey","a 100 unit walk fits the existing lamp")
    for _,blocked in ipairs({"none","obstructed"}) do
        t.surfacePath=trail
        h.bulbRoute=nil
        status=blocked=="none" and "none" or "found"
        clear=blocked~="obstructed"
        Exp.Work(h,surf,check)
        assert(t.surfacePath==trail and Exp.Observe(h,surf).stage=="turn_back")
        t.surfaceSteps=(t.surfaceSteps or 0)+1
    end
    light.components.fueled.currentfuel=15
    assert(Exp.Observe(h,surf).stage=="turn_back")
    t.surfacePath={{x=0,z=0}}
    t.surfaceSteps=nil
    h.bulbRoute=nil
    travel.trip=nil
    doer.pt=home
    TheWorld.state.isday=true
    TheWorld.Map.GetTileCenterPoint=nil
    active=false
    light.components.fueled.currentfuel=1000
    package.loaded.wicker_long_route,package.loaded.wicker_land_navigation=oldRoute,oldNav
end
light.components.fueled.currentfuel=39
local short=assert(Exp.Observe(h,surf))
assert(short.draft.lighting and short.stage=="start" and short.budget>39)
light.components.fueled.currentfuel=15
assert(not Exp.Observe(h,surf),"do not plan a descent without the return reserve")
light.components.fueled.currentfuel=1000
lampGoal=0
travel.connected=false
autonomy.Configure(true,"expedition-test")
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
assert(Exp.Observe(h,surf).carried.dragonpie==1)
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
do
    local trip,previous=travel.trip,h.pending
    travel.trip={kind="bulbs",lighting=true,phase="collect"}
    assert(not Exp.ReturnExit(),"let an undisturbed trip finish")
    travel.trip.stop="pursuit"
    local oldNav=package.loaded.wicker_land_navigation
    package.loaded.wicker_land_navigation={Leg=yes}
    doer.pt=stairs.pt+Vector3(6.77,0,0)
    local clear=true
    assert(not Exp.AtExit(h,stairs) and not Exp.AtExit(h,stairs,no),"no teleport or step through the queen")
    assert(Exp.AtExit(h,stairs,function() return clear end) and h.pending.wickerStep=="BULB_RETURN_PATH"
        and h.pending.pt:Dist(stairs.pt)<5 and h.pending.validfn(),"finish the last safe step to the paired stairs")
    clear=false
    assert(not h.pending.validfn(),"a new chaser cancels the approach")
    doer.pt=stairs.pt
    package.loaded.wicker_land_navigation=oldNav
    assert(Exp.ReturnExit()==stairs and Exp.AtExit(h,stairs) and h.pending.validfn())
    travel.entry=nil
    assert(not h.pending.validfn(),"cancel migration when the original portal disappears")
    travel.entry,travel.trip,h.pending=stairs,trip,previous
end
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
autonomy.Configure(false)
for _,n in ipairs({40,80}) do
    lampGoal=n
    reenter(lampGoal)
    if n==40 then
        do
            local saved=copy(travel.trip)
            local c=doer.components
            local climate=package.loaded.wicker_climate
            local seconds
            package.loaded.wicker_climate={Trip=function(h,home,duration,target)
                assert(not home and target.point==stairs.pt)
                seconds=duration
                if duration>40 then return {direction="cold"} end
            end}
            doer.pt=Vector3(106,0,0)
            assert(Exp.Observe(h,underground).stage=="pick" and seconds and seconds<40)
            -- Same stairs and light, but a long, previously walked route.
            doer.pt=Vector3(150,0,0)
            travel.trip.path={{x=100,z=0},{x=125,z=0},{x=140,z=0}}
            local back=Exp.Observe(h,underground)
            assert(seconds>40 and back.stage=="return_path" and back.returning,
                "budget the cave return before waiting for a freeze")
            doer.pt=stairs.pt
            assert(Exp.Observe(h,underground).stage=="ascend","warming near the exit must not restart exploration")
            travel.trip=copy(saved)
            TheWorld.state.isacidraining=true
            c.acidlevel={}
            c.moisture={_GetMoistureRateAssumingRain=function() return 1 end}
            c.inventory.EquipHasTag=yes
            local pick=Exp.Observe(h,underground)
            assert(pick.stage=="pick" and Exp.Work(h,underground,pick),"acid immunity permits work")
            c.inventory.EquipHasTag=no
            assert(not h.pick.valid(),"loss of worn protection cancels the pending harvest")
            assert(Exp.Observe(h,underground).stage=="ascend","retreat before consuming the harvest for healing")
            TheWorld.state.isacidraining=false
            assert(Exp.Observe(h,underground).stage=="ascend","keep the return leg through an interruption")
            travel.trip=copy(saved)
            c.acidlevel,c.moisture,c.inventory.EquipHasTag=nil,nil,nil
            package.loaded.wicker_climate=climate
        end
        do
            -- A contact hazard between clear endpoints has no combat target.
            local search=package.loaded.wicker_survey_routes
            local localRoute=search.LocalRoute
            search.LocalRoute=assert(loadfile("autonomous_wickerbottom/scripts/wicker_survey_routes.lua"))().LocalRoute
            local owner=TheWorld.components.wicker_survivor
            owner.actor=doer
            local trap=ent("gelblob",104.5,.36)
            trap._contact_radius,trap._uncontact_radius,trap._suspend_radius=1.2,1.35,.5
            trap.components.combat={}
            trap.entity={IsVisible=yes}
            trap.tags.blocker=true
            portals={trap}
            now=now+1
            local pt=Vector3(111,0,0)
            assert(not search.LocalRoute(h,pt),"do not survey straight across a live contact area")
            patch({3,1})
            flowers[1].pt,flowers[2].pt=pt,Vector3(100,0,11)
            assert(Exp.Observe(h,underground).entity==flowers[2],"prefer the accessible flower")
            trap.pt=Vector3(104.5,0,3)
            now=now+1
            local pick=Exp.Observe(h,underground)
            assert(pick.entity==flowers[1] and Exp.Work(h,underground,pick))
            trap.pt=Vector3(104.5,0,.36)
            now=now+1
            assert(not h.pick.valid(),"a moving contact hazard cancels a pending pick")
            -- Held up long enough, she goes between the blobs: a rim only slows
            -- her. She still never crosses the middle, which swallows her.
            local Hazard=require("wicker_route_hazards")
            assert(Hazard.Crossing(100,1.5,111,1.5)=="contact hazard")
            Hazard.Press(doer,2)
            assert(not Hazard.Crossing(100,1.5,111,1.5),"held up, she passes the rim")
            assert(Hazard.Crossing(100,.36,111,.36)=="contact hazard","never through the middle")
            now=now+3
            assert(Hazard.Crossing(100,1.5,111,1.5)=="contact hazard","the leave runs out")
            local lamp={components={inventoryitem={GetGrandOwner=function() return doer end}}}
            assert(Hazard.InHand(doer,lamp) and not Hazard.InHand(doer,trap))
            doer._wickerPressUntil=nil
            portals,owner.actor,search.LocalRoute={},nil,localRoute
            now=now+1
        end
        travel.trip.goal=5
        patch({1,3})
        flowers[2].pt=Vector3(119,0,0)
        local selected=Exp.Observe(h,underground)
        assert(travel.trip.goal==40 and selected.entity==flowers[2],"resume the batch and prefer visible triples")
        flowers={}
        WORLD_TILES={MUD=7}
        TheWorld.Map.GetTileAtPoint=function(_,x) return x<100 and 7 or 0 end
        assert(Exp.Observe(h,underground).point.x<100,"explore a visible mud flat")
        TheWorld.Map.GetTileAtPoint=nil
        TheWorld.components.wicker_survivor.bulbPatches={{x=125,z=0,amount=1,ready=0},
            {x=60,z=0,amount=3,ready=0},{x=61,z=1,amount=3,ready=0}}
        assert(Exp.Observe(h,underground).point.x<100,"choose a known rich bed over a closer singleton")
        -- Last leg came from the west. A remembered rich bed behind
        -- that point must not bypass the same coverage check as exploration.
        travel.trip.visited["11/0"]=true
        travel.trip.path={{x=89,z=0},{x=100,z=0}}
        local nextLeg=Exp.Observe(h,underground)
        for _,r in ipairs(nextLeg.options) do
            assert(r.point:DistSq(Vector3(89,0,0))>4^2,"do not repeat the last approach")
        end
        TheWorld.components.wicker_survivor.bulbPatches=nil
        TheWorld.Map.GetTopologyIDAtPoint=function(_,x,y,z) return z>10 and "Mud:LightPlantField" or "Mud" end
        assert(Exp.Observe(h,underground).point.z>10,"favor the visible field on reachable ground")
        TheWorld.Map.GetTopologyIDAtPoint=nil
        safe=false
        assert(Exp.Observe(h,underground).stage=="turn_back")
        safe=true
        travel.trip.path={{x=100,z=0}}
        freshBatch(n)
        local f=light.components.fueled
        local fire=require("wicker_fire_fuel")
        local previous=fire.UseFuel
        stock.bulbs=1
        f.accepting=true
        f.currentfuel=65
        f.GetPercent=function()return .27 end
        fire.UseFuel=function(_,item,stores,_,need,inspect)
            assert(not stores and item==light and need())
            if not inspect then stock.bulbs=0; f.currentfuel=105 end
            return true
        end
        local refill=Exp.Observe(h,underground)
        assert(refill.stage=="refill_lamp" and Exp.Work(h,underground,refill))
        assert(stock.bulbs==0 and f.currentfuel==105 and travel.trip.picked==0)
        f.accepting=nil
        f.currentfuel=1000
        fire.UseFuel=previous
    end
    assert(travel.trip.lighting and not travel.trip.stop)
    pickToGoal(lampGoal)
    returnAndChill(lampGoal)
end
lampGoal=0
assert(not Exp.Observe(h,surf) and not autonomy.enabled)
autonomy.Configure(true,"expedition-test")
print("PASS independent 40/80-bulb supply trip with missions disabled, return and cold delivery")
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
    package.loaded.wicker_land_navigation={NoRoute=oldNav.NoRoute or "no route",Leg=function(_,from,to) return math.abs(to.z)>2 end}
    local p={stage="home",point=Vector3(-10,0,0)}
    local t=travel.trip
    t.surfacePath={{x=100,z=0},{x=9,z=3}}
    t.walked={{x=100,z=0},{x=16,z=0},{x=7,z=7},{x=-9,z=7}}
    h.pending=nil
    assert(Exp.Work(h,surf,p) and h.pending.pt.x==9,"follow the priced route while still safe")
    t.surfacePath[2].z=0
    h.pending=nil
    assert(Exp.Work(h,surf,p) and h.pending.pt.x==7,"use the first reachable point towards home while A* is pending")
    local a=h.pending
    assert(a.validfn() and #t.walked==4)
    safe=false
    assert(not a.validfn(),"a new threat must stop the walk")
    safe=true
    a.wickerCancelled=true
    a.success()
    assert(#t.walked==4,"interruption must not consume the return trail")
    assert(Exp.Work(h,surf,p))
    doer.pt=h.pending.pt
    h.pending.success()
    assert(not t.walked and #t.surfacePath==2,"on arrival the detour becomes the remaining priced route")
    doer.pt=Vector3(0,0,0)
    t.surfacePath={{x=100,z=0},{x=50,z=4},{x=3.5,z=0}}
    t.walked={{x=100,z=0},{x=-9,z=7}}
    local stores=h.stores
    h.stores={{IsValid=yes,GetPosition=function() return doer.pt end}}
    t.lighting,t.goal=true,40
    assert(Exp.Observe(h,{home=Vector3(16,0,0)}).stage=="finish","retreat already reached a home chest")
    t.orderId=1
    assert(Exp.Observe(h,{home=Vector3(16,0,0)}).stage=="home","preserve the ordered delivery")
    t.orderId=nil
    local before=Exp.Observe(h,{home=Vector3(100,0,0)})
    h.stores,t.lighting=stores,nil
    assert(before.stage=="home" and #t.surfacePath==3,"observing or preempting a route cannot consume it")
    t.surfacePath[3]={x=0,z=0}
    package.loaded.wicker_land_navigation.Leg=yes
    assert(Exp.Work(h,surf,before) and h.pending.pt.x>0 and h.pending.pt:Dist(doer.pt)<=11.01,
        "a sparse priced leg may still have a clear short step")
    doer.pt=h.pending.pt
    h.pending.success()
    assert(#t.surfacePath==2 and t.walked,"a partial leg cannot consume its distant endpoint")
    doer.pt=Vector3(0,0,0)
    t.walked,t.surfacePath=nil,{{x=0,z=0},{x=0,z=11},{x=18,z=11},{x=18,z=0}}
    local h0=Vector3(0,0,0)
    doer.pt=Vector3(18,0,0)
    safe=true
    local oldLocal=package.loaded.wicker_survey_routes.LocalRoute
    local function open(q) return q.x>=16 or q.z>=10 end
    package.loaded.wicker_survey_routes.LocalRoute=function(_,q) return open(q) end
    package.loaded.wicker_land_navigation.Leg=function(_,from,q) return open(q) end
    h.pending=nil
    assert(Exp.Work(h,surf,Exp.Observe(h,{home=h0})) and h.pending and h.pending.pt.z==11,
        "a nearby home across a gap still needs the bend in the return trail")
    package.loaded.wicker_survey_routes.LocalRoute=oldLocal
    doer.pt=Vector3(0,0,0)
    t.home={x=100,z=0}
    t.walked,t.surfacePath=nil,nil
    package.loaded.wicker_land_navigation.Leg=function(_,from,to) return math.abs(to.z)>2 end
    h.pending=nil
    assert(not Exp.Work(h,surf,p) and not h.pending and not travel.trip.stop)
    status="found"
    assert(Exp.Work(h,surf,p) and h.pending.wickerStep=="BULB_HOME")
    local step=h.pending.pt
    assert(step.x>0 and math.abs(step.z)>2 and step:Dist(doer.pt)<=11.01 and h.pending.validfn(),
        "sidestep along walkable land instead of returning to the same stale point")
    cave=true
    travel.trip={kind="bulbs",lighting=true,phase="returning",picked=2,home={x=0,z=0}}
    local back={stage="return_path",point=Vector3(15,0,0),reason="return fuel"}
    package.loaded.wicker_land_navigation.Leg=function(_,from,to)
        return from:Dist(to)<=7.01 and to.x>0
    end
    assert(Exp.Work(h,underground,back))
    assert(h.pending.wickerStep=="BULB_RETURN_PATH" and h.pending.pt:Dist(doer.pt)<=7.01,
        "an obstructed full stride must yield to a short walkable return leg")
    assert(h.pending.validfn() and travel.trip.picked==2)
    package.loaded.wicker_land_navigation.Leg=no
    assert(not h.pending.validfn(),"the route can close before movement")
    safe=false
    assert(not Exp.Work(h,underground,back) and travel.trip.picked==2)
    -- Live case love-lxx day 379: a pit cut the straight way to the next
    -- trail point and she paced between two sidesteps for 130 seconds.
    safe=true
    travel.trip={kind="bulbs",lighting=true,phase="returning",picked=2,home={x=0,z=0}}
    local nav=package.loaded.wicker_land_navigation
    nav.Leg=function(_,from,to) return math.abs(to.z-from.z)>5 end
    status,h.pending="none",nil
    for _=1,4 do
        Exp.Work(h,underground,back)
        assert(not h.pending or h.pending.pt:Dist(back.point)<doer.pt:Dist(back.point),
            "without a planned way round, never step away from the stairs")
        if h.pending then doer.pt,h.pending=h.pending.pt,nil end
    end
    doer.pt=Vector3(0,0,0)
    status,h.pending="searching",nil
    assert(not Exp.Work(h,underground,back) and not h.pending,"wait for the plan instead of pacing")
    local bend=Vector3(2,0,9)
    status,package.loaded.wicker_long_route.Next="found",function() return bend end
    assert(Exp.Work(h,underground,back) and h.pending.pt==bend and h.pending.validfn(),
        "walk the planned bend round the pit")
    do -- Love D380: a completed bend with a clipped next node.
        local route=package.loaded.wicker_long_route
        local prev,step=route.Status,route.Next
        local blocked={x=4,z=8}
        local calls=0
        route.MAX_MISSES=5
        route.Kill=no
        route.Status=function(_,holder,goal)
            calls=calls+1
            if calls==2 then
                assert(holder.avoid[1]==blocked and not holder.longRoute,"keep a refused node when replanning")
            elseif calls==3 then
                assert(not holder.avoid,"the exclusion belongs to just this destination")
            end
            holder.longRoute={}
            return "found"
        end
        route.Next=function(_,holder)
            if calls==1 then holder.avoid={blocked};return end
            return bend
        end
        h.pending=nil
        assert(not Exp.Work(h,underground,back) and not h.pending,"replan before a greedy step can undo the bend")
        assert(Exp.Work(h,underground,back) and h.pending.pt==bend)
        assert(Exp.Work(h,underground,{stage="return_path",point=Vector3(30,0,0)}) and calls==3)
        route.Status,route.Next=prev,step
        h.bulbRoute=nil
    end
    -- SV1 plant-demon day 237: a spider hole beside the only way back made
    -- every leg unsafe and she froze where she stood.
    local clock=GetTime()
    local oldTime,oldTemp=GetTime,h.actor.components.temperature
    GetTime=function() return clock end
    h.actor.components.temperature={IsFreezing=function() return false end,GetCurrent=function() return 10 end}
    -- A completed search with no usable next waypoint used to take an
    -- unchecked sidestep before the closer-only fallback was reached.
    travel.trip={kind="bulbs",lighting=true,phase="returning",picked=2,home={x=0,z=0}}
    status,h.pending="found",nil
    package.loaded.wicker_long_route.Next=function() end
    nav.Leg=function(_,from,to) return to.z>10 end
    assert(not Exp.Work(h,underground,back) and not h.pending,"no unplanned backwards step")
    -- Even successful walks can alternate between the same two points.
    nav.Leg=yes
    package.loaded.wicker_long_route.Next=function() return bend end
    assert(Exp.Work(h,underground,back))
    doer.pt=bend
    clock=clock+4
    package.loaded.wicker_long_route.Next=function() return Vector3(0,0,0) end
    assert(Exp.Work(h,underground,back))
    doer.pt=Vector3(0,0,0)
    clock=clock+5
    safe,status,h.pending=false,"none",nil
    assert(Exp.Work(h,underground,back) and h.pending.validfn(),"pacing cannot reset the obstruction timer")
    travel.trip={kind="bulbs",lighting=true,phase="returning",picked=2,home={x=0,z=0}}
    safe,status,h.pending=false,"none",nil
    nav.Leg=function() return true end
    assert(not Exp.Work(h,underground,back) and not h.pending,"first wait for the way to clear")
    clock=clock+4;assert(not Exp.Work(h,underground,back))
    clock=clock+5;Exp.Work(h,underground,back)
    assert(Exp.Work(h,underground,back) and h.pending and h.pending.validfn(),"held up, she runs past it")
    local oldDark,light=package.loaded.wicker_dark,60
    package.loaded.wicker_dark={WornLightSeconds=function()return light end}
    assert(h.pending.wickerReturnLit(),"a lit return past the hazard can proceed")
    light=1
    assert(not h.pending.wickerReturnLit(),"one second of light cannot cover the walk")
    light=60
    nav.Leg=no;assert(not h.pending.validfn() and not h.pending.wickerReturnLit(),"but never over an edge")
    package.loaded.wicker_dark=oldDark
    nav.Leg=function() return true end
    local raid,savedContext=package.loaded.wicker_raid,h.context
    package.loaded.wicker_raid={AllowsApproach=function(_,_,q) return q.z>2 end}
    h.context={raid={}}
    assert(not h.pending.validfn(),"a moving giant closes even a forced return step")
    h.pending=nil
    assert(Exp.Work(h,underground,back) and h.pending.pt.z>2 and h.pending.validfn(),
        "choose a permitted sidestep before asking the actuator")
    package.loaded.wicker_raid,h.context=raid,savedContext
    travel.trip={kind="bulbs",lighting=true,phase="returning",picked=2,home={x=0,z=0}}
    h.pending=nil;h.actor.components.temperature.IsFreezing=function() return true end
    assert(Exp.Work(h,underground,back) and h.pending,"freezing, she does not wait at all")
    GetTime,h.actor.components.temperature=oldTime,oldTemp
    safe=true
    package.loaded.wicker_long_route=oldRoute
    package.loaded.wicker_land_navigation=oldNav
end
print("PASS route search survives a tick and a clipped shore does not send her back to a stale waypoint")
