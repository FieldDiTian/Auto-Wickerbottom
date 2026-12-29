-- Every refusal leaves a specific reason beside the unchanged one. The real
-- actuator, task machine and native-action builders run here; navigation,
-- light, creatures and raids answer from switches.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function noop() end
local function yes() return true end
local function no() return false end
local now=0
function GetTime() return now end
FRAMES=1/30
EQUIPSLOTS={HANDS="hands"}
ACTIONS={}
for _,id in ipairs({"WALKTO","PICKUP","PICK","ATTACK","CHOP","MINE","DIG","RUMMAGE","HARVEST","UNEQUIP","EQUIP","INTERACT_WITH","GIVE"}) do ACTIONS[id]={id=id} end
local V={};V.__index=V
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function V:Get() return self.x,self.y,self.z end
function V:DistSq(q) return (self.x-q.x)^2+(self.z-q.z)^2 end
function V:Dist(q) return math.sqrt(self:DistSq(q)) end

local Reasons=require("robot/reasons")
-- Notes are bounded scalars; entities are named, other objects dropped.
local many={ent={prefab="frog",GUID=1},fn=noop,obj={},nan=0/0,big=math.huge,ok=1.23456}
for i=1,20 do many["k"..i]=i end
local row=Reasons.Values(many)
local n=0
for k,v in pairs(row) do n=n+1;assert(type(v)~="table" and type(v)~="function",k) end
assert(n==Reasons.VALUES)
assert(Reasons.Values({ent=many.ent,x=1.23456}).ent=="frog" and Reasons.Values({x=1.23456}).x==1.23)
assert(Reasons.Say("dark",{light=.02})==false and Reasons.Else("outer")==false)
assert(Reasons.Text(Reasons.Hear())=="dark light=0.02","the inner reason wins")
assert(Reasons.Hear()==nil and #Reasons.Text({check="x",values={a=string.rep("y",900)}})<=Reasons.TEXT*2)
Reasons.Block("outside","log")
assert(Reasons.Close()==nil,"nothing is collected outside a dispatch")
Reasons.Open()
for i=1,30 do Reasons.Block("retry_backoff","log"..i,{seconds=i}) end
Reasons.Block("retry_backoff","log1")
assert(#Reasons.Close()==Reasons.LIMIT and Reasons.Close()==nil)

local realNav=require("wicker_land_navigation")
local realHazards=require("wicker_route_hazards")
-- The world the actuator sees.
local root
local refusal,unsafe,workRoute,blocker,raidOK,hazard,lit,anchor,brightshade=nil,nil,true,nil,true,nil,true,nil,false
local function stub(name,t) package.loaded[name]=t end
stub("wicker_land_navigation",{NoRoute="no walkable land route",Searching="searching",ApproachHazard=function() return hazard,root end,Plan=function() return nil,refusal,unsafe end,Leg=yes})
local revision=0
stub("wicker_route_hazards",{Revision=function() return revision end,Crossing=function() return hazard end,At=noop,InHand=noop})
local checkedHouse,checkedSlot,keepCover
stub("wicker_dark",{WorkAccess=function(_,_,_,slot,_,house,reserve) checkedHouse,checkedSlot,keepCover=house,slot,reserve;return lit end})
stub("wicker_combat",{Awaiting=no,Replan=noop,Failed=noop,WatchHit=function() return noop end})
stub("wicker_combat_gear",{CanAttack=function(w) return not w or not w.useless end,CanSpend=yes})
stub("wicker_retreat",{Result=noop})
stub("wicker_raid",{AllowsApproach=function() return raidOK end})
stub("wicker_pond_threat",{Kind=noop,WorkRoute=function() return workRoute,blocker end})
stub("wicker_farm_water",{Intent=noop})
stub("wicker_walking_cane",{ForWalk=noop})
stub("wicker_work_travel",{Begin=noop,Finish=noop,Reset=noop})
stub("robot/perception",{Bump=noop})
stub("robot/task_inputs",function() return "same" end)
stub("wicker_worker_dispatch",{Achieved=no})
stub("robot/resource_delivery",{Start=noop,Watch=noop,Finish=noop,Cancel=noop})
stub("robot/resource_outcome",{Refused=noop,Result=noop,Note=noop})
stub("robot/resource_spend",{Prepare=noop})
stub("robot/resource_plan",{Release=noop})
stub("robot/proposal",{Submitted=noop,Result=noop})
stub("wicker_observe_spread",{Forget=noop})
stub("wicker_brightshade_access",{Blocked=function() return brightshade end})
local notes={}
stub("wicker_recorder",{Note=function(kind,r) notes[#notes+1]={kind=kind,row=r} end,Task=noop})
TheSim={GetLightAtPoint=function() return .02 end}
TheWorld={state={phase="day"},components={wicker_survivor={}},HasTag=no}
local dead=false
local hand={prefab="axe",IsValid=yes}
local position=Vector3(0,0,0)
local actor={prefab="wickerbottom",sg={currentstate={name="run"},HasStateTag=no,statemem={}},ListenForEvent=noop,
    GetPosition=function() return position end,ClearBufferedAction=noop,DoTaskInTime=noop,HasTag=no,IsValid=yes,
    components={health={IsDead=function() return dead end},locomotor={Stop=noop,Clear=noop},combat={GetWeapon=function() return hand end},
        inventory={GetEquippedItem=function() return hand end,Has=function() return false,0 end},playercontroller={}}}
function actor:GetDistanceSqToInst(v) return position:DistSq(v:GetPosition()) end
local issued
function actor.components.playercontroller:DoAction(a) issued=a end
local function entity(name,x)
    local v={prefab=name,GUID=x,here=Vector3(x,0,0),valid=true,components={},HasTag=no}
    function v:IsValid() return self.valid end
    function v:GetPosition() return self.here end
    function v:GetPhysicsRadius() return 0 end
    return v
end
-- The game's own contract: IsValid asks validfn, Fail gives no reason.
local BA={};BA.__index=BA
function BufferedAction(doer,target,act,item,pos)
    return setmetatable({doer=doer,target=target,action=act,invobject=item,pos=pos,fails={},wins={},options={}},BA)
end
function BA:GetActionPoint() return self.pos end
function BA:AddFailAction(f) self.fails[#self.fails+1]=f end
function BA:AddSuccessAction(f) self.wins[#self.wins+1]=f end
function BA:IsValid() return (not self.target or self.target:IsValid()) and (not self.validfn or self.validfn(self)==true) end
function BA:Fail() for _,f in ipairs(self.fails) do f() end end

local Machine=require("wicker_task_state")
local Actuator=require("robot/actuator")
local events
local brain,m
local function begin(tier,id)
    events,issued,refusal,unsafe,workRoute,blocker,raidOK,hazard,lit,anchor,brightshade,dead=
        {},nil,nil,nil,true,nil,true,nil,true,nil,false,false
    m=Machine.new(GetTime,function(event,task,reason)
        events[#events+1]={event=event,reason=reason,detail=m and m.detail}
        if m then m.detail=nil end
    end)
    brain=setmetatable({actor=actor,machine=m,house={retry={}},observation={home=nil},snapshot={bag={log=2},hunger=100},
        approaches={Detour=noop,Blocked=noop,Arrived=noop},Home=function() return anchor end,WakeForDecision=noop},{__index=Actuator})
    m:Begin({id=id or "farm",goal="care",tier=tier or 1,priority=1,reason="dry"},{bag={}})
end
local function walk(x,valid,step)
    local a=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,Vector3(x or 20,0,0))
    a.validfn,a.wickerStep=valid,step
    return a
end
-- PICKUP in an empty hand can turn the next run into a structure hit.
do
    local axe,stick=hand,entity("yoth_knightstick",29)
    function stick:HasTag(tag) return tag=="gallopstick" end
    stick.components.equippable={equipslot="hands",ShouldPreventUnequipping=no}
    stick.components.inventoryitem={GetGrandOwner=function() return actor end}
    for _,retreat in ipairs({false,true}) do
        begin()
        hand=stick
        actor.components.inventory.IsFull=retreat and yes or no
        local move=walk()
        move.wickerRetreat=retreat
        brain:Submit(move)
        assert(issued.action==ACTIONS.UNEQUIP and issued.invobject==stick and issued:IsValid())
        hand=axe
        assert(not issued:IsValid())
        begin()
        brain:Submit(walk())
        assert(issued.action==ACTIONS.WALKTO)
    end
    actor.components.inventory.IsFull=nil
end
-- Submit, then let the locomotor find it invalid and drop it without a word.
local function drop(a)
    brain:Submit(a)
    a=issued or a
    now=now+1
    if not a:IsValid() then a:Fail() end
    brain:UpdateStep({},{bag={log=1},hunger=99})
    return events[#events]
end
local function expect(e,reason,check)
    assert(e.event=="failed",tostring(e.event))
    assert(e.reason==reason,tostring(e.reason).." instead of "..reason)
    local a=assert(e.detail and e.detail.attempt,"no attempt for "..check)
    assert(a.check==check,tostring(a.check).." instead of "..check)
    assert(e.detail.text:find("^"..check),e.detail.text)
    return a,e.detail.text
end

local NATIVE="native action failed"
begin();brain:Submit(walk(20));lit=false;brain.observation.holdNightLight=true
issued:IsValid();issued:Fail();brain:UpdateStep({farm={id="farm"}},{})
assert(select(2,m:Blocked("farm"))=="work_light" and not m:AwaitingSignal("farm"))
local a,text=expect(events[#events],NATIVE,"night_light")
assert(text:find("light_here=0.02",1,true) and text:find("need=",1,true),text)

TheWorld.state.isnight=true
begin(1,"resources");lit=false
brain:Submit(walk(20))
assert(not issued,"a routine walk checks night coverage before shelter is selected")
brain:UpdateStep({resources={id="resources"}},{})
assert(select(2,m:Blocked("resources"))=="work_light" and m.blocked.resources.delay==30)
begin(4,"flingomatic");lit=false
brain:Submit(walk(20))
brain:UpdateStep({flingomatic={id="flingomatic"}},{})
assert(select(2,m:Blocked("flingomatic"))~="work_light","live alarms keep their own handling")
for _,override in ipairs({"priority","playerOrder"}) do
    begin(3,"flingomatic")
    brain.observation.needsCover=true
    if override=="priority" then m.current.priority=4 else brain.observation.playerOrder={} end
    brain:Submit(walk(17))
    assert(issued and not keepCover,"the reserve does not delay alarms or orders")
end
for _,tier in ipairs({1,4,4.5}) do
    begin(tier,tier==1 and "resources" or "flingomatic")
    brain.observation.needsCover=true
    brain:Submit(walk(17))
    assert(issued and (not not keepCover)==(tier==1),"do not reserve the whole night against a live alarm or order")
end
for _,open in ipairs({false,true}) do
    begin(1,"timber_cleanup");lit=open
    local stump=entity("evergreen",46)
    stump.components.workable={action=ACTIONS.DIG}
    brain:Submit(BufferedAction(actor,stump,ACTIONS.DIG))
    assert(checkedSlot=="hands" and (issued~=nil)==open,"a dig must cover its approach with the shovel equipped")
end
assert(checkedHouse==brain.house,"a routine survey leg must budget the charge reserved for resupply")
for _,open in ipairs({false,true}) do
    begin(3,"prepare_survival");lit=open
    brain.approaches.Detour=function() return walk(20,nil,"CHANGE_APPROACH"),{tries=1} end
    brain:Submit(walk(17))
    assert((issued~=nil)==open,"a retry must recheck the replacement leg before leaving light")
end
begin(1,"force_move");lit=false
brain:Submit(walk(20))
assert(issued,"do not veto a forced move")
begin(4.5,"force_move")
local crossing=walk(20)
brain:Submit(crossing)
root,hazard={},"contact hazard"
now=now+1
assert(not issued:IsValid() and not brain.house.lureBlock,"reroute the marked walk without starting a fight")
root=nil
begin(1,"resources");lit=false
local escape=walk(20)
escape.wickerRetreat=true
brain:Submit(escape)
assert(issued,"the retreat owns the escape route")
TheWorld.state.isnight=nil

begin();brain:Submit(walk(20))
actor._wickerPondSight={rows={1}};workRoute,blocker=false,entity("frog",3)
issued:IsValid();issued:Fail();brain:UpdateStep({},{})
a,text=expect(events[#events],NATIVE,"creature_on_route")
assert(text:find("creature=frog",1,true) and text:find("distance=3",1,true),text)
actor._wickerPondSight=nil

-- The locomotor drops the buffer without calling Fail. Changing jobs or
-- confirming a waypoint must not send her back to the same blocked box.
do
    begin(3,"flingomatic")
    local stock=require("wicker_stock")
    local box,other=entity("icebox",3),entity("icebox",10)
    box.components.container={IsOpenedByOthers=no}
    local open=BufferedAction(actor,box,ACTIONS.RUMMAGE)
    open.wickerStep="WITHDRAW_spoiled_food"
    brain:Submit(open)
    hazard="brightshade"
    now=now+1
    assert(not issued:IsValid())
    brain:UpdateStep({},{})
    now=now+6
    local h=brain.house
    assert(not stock.available(h,box) and stock.available(h,other))
    now=now+6
    assert(stock.available(h,box))
    stock.Guard(h,box,"route")
    now=now+20
    assert(not stock.available(h,box))
    revision=revision+1
    assert(stock.available(h,box),"a freeze may reopen the route")
    h.retry[box]=now+3
    assert(not stock.available(h,box),"ordinary failures still apply")
end

begin();hazard="a meteor shower"
a,text=expect(drop(walk(20)),"route blocked by a meteor shower","route_hazard")
begin();brain.observation.raid={reason="deerclops near home",boss=entity("deerclops",9)};raidOK=false
a,text=expect(drop(walk(20)),NATIVE,"raid_area")
assert(text:find("boss=deerclops",1,true))
begin();brain:Submit(walk(20));anchor=Vector3(5,0,5)
issued:IsValid();issued:Fail();m.HomeChanged=no;brain:UpdateStep({},{})
expect(events[#events],NATIVE,"home_changed")
begin();brightshade=true
expect(drop(BufferedAction(actor,entity("lunarthrall_plant",4),ACTIONS.ATTACK)),NATIVE,"protected_target")
begin();hand.useless=true
expect(drop(BufferedAction(actor,entity("ghost",4),ACTIONS.ATTACK)),NATIVE,"weapon_unfit")
hand.useless=nil

-- A worker's own check: its note, its second result, or at least the step.
begin();local open=true
brain:Submit(walk(20,function() return open or Reasons.Say("way_to_bank_blocked",{source="pond"}) end,"WATER_TO_BANK"));open=false
issued:IsValid();issued:Fail();position=Vector3(1,0,0);now=now+2;brain:UpdateStep({},{bag={log=5},hunger=99.8})
a=expect(events[#events],NATIVE,"way_to_bank_blocked")
-- The action record is complete.
assert(a.action=="WATER_TO_BANK" and a.native=="WALKTO" and a.x==20 and a.z==0 and a.fromX==0 and a.distance==20
    and a.held=="axe" and a.seconds==2 and a.task=="farm" and a.run==1 and a.result=="failed")
assert(a.changes.items.log==3 and a.changes.hunger==nil,"what changed, without the drift of a meter")
position=Vector3(0,0,0)
begin();a,text=expect(drop(walk(20,function() return false,"not now" end,"ODD")),NATIVE,"worker_check")
assert(text:find("said=not now",1,true) and text:find("step=ODD",1,true))

-- A fight step ends on a compound test: the facts of the foe go with it.
begin();do
    local step=walk(20,function() return false end,"DUEL_STRIKE")
    local foe=entity("deerclops",6);foe.sg={currentstate={name="attack_pre"},HasStateTag=function(_,t) return t=="attack" end}
    step.wickerDuelTarget=foe
    a,text=expect(drop(step),NATIVE,"worker_check")
    assert(text:find("foe=deerclops",1,true) and text:find("foe_state=attacking",1,true)
        and text:find("foe_distance=6",1,true) and text:find("age=",1,true),text)
    begin();step=walk(20,function() return false end,"DUEL_STRIKE")
    foe.IsValid=function() return false end;step.wickerDuelTarget=foe
    a,text=expect(drop(step),NATIVE,"worker_check")
    assert(text:find("foe_state=gone",1,true),text)
end

-- A worker that listed nothing: its last refused check speaks; what the
-- whole task lacks comes first, and the list stays bounded.
Reasons.Open();Reasons.Say("nothing_to_grow_here",{book="book_silviculture"})
local rows1=Reasons.Close()
assert(#rows1==1 and rows1[1].check=="nothing_to_grow_here" and rows1[1].values.book=="book_silviculture")
Reasons.Open();assert(Reasons.Close()==nil and Reasons.Hear()==nil)
Reasons.Open()
for i=1,20 do Reasons.Block("option_declined","o"..i) end
Reasons.Lead("no_light_supplies","torch",{twigs=0,grass=2})
rows1=Reasons.Close()
assert(#rows1==Reasons.LIMIT and rows1[1].check=="no_light_supplies" and rows1[1].values.grass==2 and rows1[2].target=="o1")
Reasons.Lead("late","torch");assert(Reasons.Close()==nil,"nothing is kept outside a dispatch")

-- A point selected by a live search has no entity. Its rejection can
-- remove that point before the next decision, leaving other points open.
for _,reselect in ipairs({true,false}) do
    begin(2,"bulb_expedition")
    refusal="no walkable land route"
    local leg=walk(18,nil,"BULB_SURVEY")
    brain:Submit(leg,function() leg.wickerReselect=reselect end)
    now=now+1
    brain:UpdateStep({bulb_expedition={id="bulb_expedition"}},{bag={}})
    assert((m.blocked.bulb_expedition==nil)==reselect,"only a rejected candidate frees the next search")
end
-- A search wait on the coast is not a walk into the water.
do
    local nav=package.loaded.wicker_land_navigation
    local plan,leg=nav.Plan,nav.Leg
    local wanted=true
    nav.Leg=no
    begin()
    refusal=nav.Searching
    brain:Submit(walk(120,function()return wanted end))
    assert(issued.wickerStep=="FIND_ROUTE" and issued:IsValid())
    wanted=false
    assert(not issued:IsValid(),"a cancelled trip must not wait on a search")
    wanted=true
    local here=position
    position=Vector3(1,0,0)
    assert(not issued:IsValid(),"displacement makes the wait a real route leg")
    position=here
    begin()
    nav.Plan=function()return Vector3(2,0,0) end
    brain:Submit(walk(120))
    assert(issued.wickerStep=="FOLLOW_COAST" and not issued:IsValid())
    nav.Plan,nav.Leg=plan,leg
end
-- A refused route is told apart from a check and from a silent stop.
begin();refusal="no walkable land route"
local rock=entity("rock1",30)
a,text=expect(drop(BufferedAction(actor,rock,ACTIONS.MINE)),"no walkable land route","pathfinding")
assert(a.target=="rock1" and a.guid==30 and brain.house.noRoute[rock]==1)
do
    local stock=require("wicker_stock")
    local source,other=entity("hotspring",31),entity("hotspring",32)
    begin()
    local trip=walk(60,yes,"WATER_TO_BANK")
    trip.wickerRouteSource=source
    refusal="no walkable land route"
    expect(drop(trip),refusal,"pathfinding")
    local h=brain.house
    assert(not stock.available(h,source) and stock.available(h,other))
    assert(h.guardedApproaches[source].bank.x==60 and not trip.target)
    now=now+12
    assert(stock.available(h,source))
    begin()
    trip=walk(60,no,"WATER_TO_BANK")
    trip.wickerRouteSource=source
    drop(trip)
    assert(stock.available(brain.house,source),"an interrupted walk is no proof the bank is blocked")
end
do
    for _,early in ipairs({false,true}) do
        for _,x in ipairs({20,-20}) do
            begin()
            anchor=Vector3(70,0,0)
            brain.observation.home=anchor
            root,hazard={},"contact hazard"
            if early then refusal="no walkable land route" end
            drop(walk(x))
            local block=brain.house.lureBlock
            assert((block and block.root==root or false)==(x>0),"only a blocked homeward leg")
        end
    end
    root=nil
end
begin();brain:Submit(walk(20));actor.sg.currentstate.name="hit";issued:Fail();actor.sg.currentstate.name="idle"
brain:UpdateStep({},{})
a,text=expect(events[#events],NATIVE,"interrupted")
assert(text:find("state=hit",1,true) and text:find("left=20",1,true),text)
begin();brain:Submit(walk(20));dead=true;issued:Fail();brain:UpdateStep({},{})
expect(events[#events],NATIVE,"actor_died")
begin();brain:Submit(walk(20));now=now+13;brain:UpdateStep({},{})
a,text=expect(events[#events],"timeout","walk_timeout")
assert(text:find("left=20",1,true) and text:find("since_closer=13",1,true),text)
-- The game's own words are kept.
begin();brain:Submit(walk(20));issued.reason="INUSE";m:Result(brain.flight.token,false,Actuator.Failure(issued,"INUSE"))
issued:Fail();brain:UpdateStep({},{})
a,text=expect(events[#events],"INUSE","game_refused")
assert(text:find("game_reason=INUSE",1,true))
-- A check that recovers leaves nothing behind.
begin();open=false;local w=walk(20,function() return open or Reasons.Say("dark") end)
brain:Submit(w);assert(not w:IsValid() and w.wickerDenied);open=true
assert(w:IsValid() and not w.wickerDenied)
-- Each step also reaches the recorder as one attempt row.
local rows=0
for _,x in ipairs(notes) do if x.kind=="attempt" then rows=rows+1 end end
assert(rows>=14,rows)

-- Native-action builders: what stopped each candidate, while one is sought.
local Actions=dofile("autonomous_wickerbottom/scripts/wicker_native_actions.lua")
local offered
local picker={GetSceneActions=function() return {} end,GetUseItemActions=function() return {} end}
actor.components.playeractionpicker=picker
local tree,berry=entity("evergreen",6),entity("berrybush",7)
local h=setmetatable({actor=actor,retry={[tree]=now+12},submit=function(x) offered=x end,findAction=function() return offered end},{__index=Actions})
function h:available(v) return (self.retry[v] or 0)<=now end
function h:failed() end
Reasons.Open()
assert(h:action(tree,ACTIONS.GIVE)==false)
assert(h:action(berry,ACTIONS.GIVE,nil,function() return false,"already taken" end)==false)
assert(h:action(entity("pigman",8),ACTIONS.GIVE)==false)
local found=Reasons.Close()
assert(found[1].check=="retry_backoff" and found[1].target=="evergreen" and found[1].values.seconds==12)
assert(found[2].check=="precondition" and found[2].values.said=="already taken")
assert(found[3].check=="game_offers_no_action" and found[3].target=="pigman")
-- The builder's guard keeps the worker's words for the actuator.
offered=BufferedAction(actor,berry,ACTIONS.GIVE)
local wanted=true
assert(h:action(berry,ACTIONS.GIVE,nil,function() return wanted,"demand changed" end)==true)
assert(offered.validfn(offered));wanted=false
assert(offered.validfn(offered)==false and Reasons.Text(Reasons.Hear())=="no_longer_wanted said=demand changed")
do
    local box=entity("icebox",16)
    box.components.container={IsOpenedByOthers=no}
    lit=false
    local acted,why=h:atContainer(box,noop,yes,"WITHDRAW_butter",true)
    assert(not acted and why=="dark_route")
    acted,why=h:atContainer(box,noop,yes,"GIVE")
    assert(not acted and why==nil,"do not change unrelated order messages")
    box.components.container.IsOpenedByOthers=yes
    acted,why=h:atContainer(box,noop,yes,"WITHDRAW_butter",true)
    assert(not acted and why==nil,"occupied is not a lighting problem")
end
print("failure reasons ok")
-- An errand that fails while she is hunted holds its target, not the fight.
do
    begin(5,"survive_pursuit");lit=true
    local held
    brain.house.failed=function(_,v) held=v end
    brain.selectedContext={survive_pursuit={id="survive_pursuit"}}
    local pit={prefab="firepit",components={},IsValid=function() return true end,GetPosition=function() return Vector3(4,0,0) end}
    local ok=true
    local a=walk(4,function() return ok end,"FEED")
    brain:Submit(a);a=issued or a
    if brain.flight then
        brain.flight.originalTarget=pit
        ok=false;now=now+1;a:Fail();brain:UpdateStep({survive_pursuit={id="survive_pursuit"}},{bag={log=1},hunger=99})
        assert(held==pit,"the pit rests")
        assert(not m.blocked.survive_pursuit,"the pursuit does not")
    else error("no flight") end
end
print("errand under attack ok")

-- Use live route checks for the last native step at a powered wire.
do
    for k,v in pairs(realNav) do package.loaded.wicker_land_navigation[k]=v end
    for k,v in pairs(realHazards) do package.loaded.wicker_route_hazards[k]=v end
    function V:__sub(p) return Vector3(self.x-p.x,0,self.z-p.z) end
    function V:__add(p) return Vector3(self.x+p.x,0,self.z+p.z) end
    function V:__mul(n) return Vector3(self.x*n,0,self.z*n) end
    TheWorld.ismastersim=true
    TheWorld.Pathfinder={IsClear=yes}
    TheWorld.Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes,IsPointNearHole=no,
        GetTileCenterPoint=function() return 2,0,2 end,GetPlatformAtPoint=noop}
    local hooks={}
    realHazards.Register(function(name,fn) hooks[name]=fn end)
    local function post(z)
        local v=entity("fence_electric",2.4)
        v.here.z,v.GUID=z,z+4
        v.components.electricconnector={fields={}}
        v.ListenForEvent,v.IsInLimbo=noop,no
        hooks.fence_electric(v)
        return v
    end
    local l,r,field=post(-3),post(3),{IsValid=yes}
    l.components.electricconnector.fields[r]=field
    r.components.electricconnector.fields[l]=field
    position=Vector3(0,0,0)
    now=now+1
    begin(4,"flingomatic")
    local bee=entity("killerbee",3.2)
    bee.components.locomotor={}
    bee.components.inventoryitem={GetGrandOwner=noop,IsHeldBy=no}
    actor.GetPhysicsRadius=function() return .5 end
    bee.GetPhysicsRadius=actor.GetPhysicsRadius
    ACTIONS.POUR_WATER={id="POUR_WATER",extra_arrive_dist=function() return 1.5 end}
    local pour=BufferedAction(actor,bee,ACTIONS.POUR_WATER,entity("wateringcan",0))
    pour.wickerStep="DOUSE_FIRE"
    assert(realHazards.Crossing(0,0,3.2,0,"box")=="electric fence")
    brain:Submit(pour)
    assert(issued==pour and issued:IsValid(),"safe stopping point on the near side")
    now=now+.3
    bee.here=Vector3(3.9,0,0)
    assert(not issued:IsValid(),"a small target move puts the stopping point on the wire")
end
