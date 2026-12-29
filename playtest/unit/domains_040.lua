-- Exercise the domain compilers on scalar snapshots and ephemeral subjects.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
GetTime=function() return 10 end
TheWorld={state={cycles=1},components={}}
TUNING={TOTAL_DAY_TIME=480}
dofile(assert(os.getenv("DST_SCRIPTS")).."/class.lua")
local World=require("robot/world")
local w=World.New("local",10,{season="autumn",phase="day",x=0,z=0})
w.free=6
w.closed.bag,w.closed.store,w.closed.ground=true,true,true
local s={world=w,speed=5,provenance=require("robot/goals").For,home={x=0,z=0}}
local function entity(name,id,x)
    return {prefab=name,GUID=id,x=x or 0,components={inventoryitem={}},
        IsValid=function()return true end,GetIsWet=function()return false end,
        GetPosition=function(self)return {x=self.x,z=0} end}
end
local h={actor=entity("wickerbottom",1),origin={source="guide",reason="job",exit="receipt",order=27}}
h.actor.components.inventory={Has=function()return false,0 end}
function h.actor:GetDistanceSqToInst(v) return v.x^2 end
function h.actor:GetPosition()return {x=0,z=0,Dist=function(_,p)return math.abs(p.x) end} end
local enclosure=require("robot/husbandry")
h.openGate,h.exitPoint,s.pen=entity("fence_gate",42,9),{x=7,z=0},true
h.openGate._isopen={value=function() return true end}
TheWorld.state.isnight=true
enclosure.Close(h,s,function()return false end)
assert(not s.gateTarget and s.gatePlan.status=="unavailable" and s.pen)
enclosure.Close(h,s,function()return true end)
assert(s.gateTarget.distance==7 and s.gatePlan.path=="exit/42>close/42")
TheWorld.state.isnight=false
h.exitPoint.x=1
enclosure.Close(h,s)
assert(s.gatePlan.action=="ACTIVATE" and s.gateTarget.entity==h.openGate)
h.openGate,h.exitPoint,s.pen=nil,nil,nil
local wood=entity("log",2)
local stone=entity("rocks",3,20)
local box=entity("treasurechest",4,3)
wood.components.inventoryitem.owner=box
local function has(a) assert(h.proposal.path:find(a,1,true),h.proposal.path) end

-- A marked request competes only with eligible stock, even if another
-- loose item is closer. Withdrawing the request invalidates the choice.
local localJobs=require("robot/production")
s.targets,s.counts={rocks=1},{}
s.localSites={plant={},ripe={},litter={},loot={{entity=wood,sitePriority=1,distance=0},
    {entity=stone,sitePriority=1,distance=20}}}
localJobs.Local(h,s)
assert(s.loot.entity==stone and s.lootPlan.action=="PICKUP")
s.counts.rocks=1
localJobs.Local(h,s)
assert(not s.loot and not s.lootPlan)
local fabrication=require("robot/fabrication")
local line={recipe={name="boards",product="boards"},runs=1,cost={log=4},tools={},output=1}
local item={recipe={name="chest",product="chest"},runs=1,cost={boards=1},tools={},output=1}
w.capacity.log=20
local step=assert(fabrication.Choose(h,s,"chest",{{line,item}},{log=4},{}))
assert(step.kind=="fetch" and step.total==4 and step.prefab=="log" and h.proposal.order==27)
has("boards");has("chest")
assert(not fabrication.Choose(h,s,"chest",{{line,item}},{log=3},{}))
step=assert(fabrication.Choose(h,s,"chest",{{item}},{boards=1},{boards=1}))
assert(step.recipe==item.recipe and step.kind=="craft")
local kit=require("robot/equipment")
local helmet=entity("footballhat",5)
local axe=entity("axe",6)
local options={{name="footballhat",item=helmet,kind="pickup",role="armor"},
    {name="axe",item=axe,kind="equip",role="hand"}}
assert(kit.Choose(h,s,"kit",options))
has("apply/hand");has("get/armor");has("apply/armor")
local rec=require("robot/recovery")
local fire=entity("firepit",7,8)
local cap=entity("green_cap",8)
cap.components.inventoryitem.owner=box
assert(rec.Choose(h,s,"test",{{kind="fetch_cap",source="fetch",entity=cap,fire=fire,eta=10}}))
has("FETCH/");has("COOK/");has("EAT/")
assert(rec.Treatment(h,s,{{kind="fetch",name="bandage",entity=box,item=cap,distance=3,gain=15,waste=0}}))
has("prepare/");has("apply/")
local fuel=require("robot/preparation")
local twigs=entity("twigs",9)
local fuels={{item=twigs,value=8},{item=wood,value=40}}
assert(fuel.Fuel(h,s,fire,fuels,7).item==twigs)
assert(fuel.Fuel(h,s,fire,fuels,38).item==wood)
do
    local machine=entity("firesuppressor",310)
    local small,large=entity("spoiled_food",311),entity("spoiled_food",312)
    small.components.stackable={StackSize=function()return 2 end}
    large.components.stackable={StackSize=function()return 20 end}
    local rows={{item=small,value=75,store=entity("saltbox",313,3)},
        {item=large,value=75,store=entity("treasurechest",314,10)}}
    local inv=h.actor.components.inventory
    inv.CanAcceptCount=function(_,_,n)return n end
    assert(fuel.Fuel(h,s,machine,rows,780).item==large,"bring the refill in one trip")
    assert(fuel.Fuel(h,s,machine,rows,120).item==small,"the nearby stack already covers it")
    inv.CanAcceptCount=function()return 2 end
    assert(fuel.Fuel(h,s,machine,rows,780).item==small,"a full bag cancels the distant stack advantage")
    inv.CanAcceptCount=nil
end
local manure=require("robot/manure")
local lots={meat={{held=true,units=4}},bait={{name="cutgrass",item=wood,units=3}}}
assert(manure.Pack(h,s,{batch=3},lots).units==3)
lots.meat[1].units=3
assert(not manure.Pack(h,s,{batch=3},lots))
local trip=require("robot/expedition")
local flower=entity("flower_cave",13,5)
local exit=entity("cave_exit",14)
local sites={{entity=flower,point={x=5,z=0},count=2}}
local job={goal=5,picked=0,orderId=27}
assert(trip.Leg(h,s,job,exit,sites,30,10,100,3)==sites[1])
has("leg/");has("escape/")
assert(not trip.Leg(h,s,job,exit,sites,10,10,100,3))
assert(not trip.Leg(h,s,job,exit,sites,30,10,100,1))
local knowledge=require("wicker_knowledge")
local tool=knowledge.FindTool
knowledge.FindTool=function() end
ACTIONS={DIG={id="DIG"},CHOP={id="CHOP"}}
TheWorld.components.wicker_survivor={actor=h.actor,_craftChat=true,_craftQuestion={item="torch"},craftPermissions={axe=1}}
local observe=require("robot/worksite").Observe
local function bill(_,_,name)return name,{flint=1} end
local decision,status=fabrication.Choose(h,s,"chest",{{line,item}},{log=4},{})
assert(not decision and status=="waiting" and h.awaitCraft.item=="torch")
h.awaitCraft=nil
TheWorld.components.wicker_survivor.craftPermissions.chest=1
decision=fabrication.Choose(h,s,"chest",{{line,item},{item}},{log=4,boards=1},{})
assert(decision.prefab=="boards" and not h.awaitCraft)
assert(not observe(h,"DIG",stone,{},"shovel",bill))
assert(observe(h,"CHOP",stone,{},"axe",bill))
TheWorld.components.wicker_survivor._craftQuestion=nil
assert(observe(h,"DIG",stone,{},"shovel",bill))
knowledge.FindTool=tool
local enc=require("robot/encounter")
local alert={targeting=true,health=1,distance=10,reach=3,working=true}
assert(enc.Classify("pursuit",alert)=="nearby")
alert.distance=2
assert(enc.Classify("pursuit",alert)=="engaged")
alert.distance=10;alert.hit=true
assert(enc.Classify("pursuit",alert)=="engaged")
print("PASS 0.4.0 domain methods, changed goals, physical prerequisites, route and return constraints")

do
    local tasks=require("robot/tasks")
    local heat={localExposure=true,thermalDeadline=true,treatment={atHand=true}}
    local prep,care={id="prepare_survival"},{id="treat_injury"}
    assert(tasks.Precedence(heat,prep)<=tasks.Precedence(heat,care))
    assert(tasks.Precedence(heat,{id="survive_hot"})>tasks.Precedence(heat,care))
    heat.hearthDeadline=true
    assert(tasks.Precedence(heat,prep)>tasks.Precedence(heat,care))
    heat.hearthDeadline=nil
    heat.treatment.atHand=nil
    assert(tasks.Precedence(heat,prep)>tasks.Precedence(heat,care))
end

do
    local tasks=require("robot/tasks")
    local s={home={},homeDistance=40,field={},foodAtRisk=true}
    local cook={id="cook_ahead"}
    local store={id="store",target={haulNow=true}}
    for _,kind in ipairs({"trip","mine","pickup"}) do
        s.settlePlan={kind=kind,material="rocks"}
        local ore={id="settle_base",target=s.settlePlan}
        local priority=tasks.Precedence(s,ore)
        assert(priority>tasks.Precedence(s,cook) and priority>tasks.Precedence(s,store))
        assert(priority<tasks.Precedence(s,{id="self_meal"}))
        s.full=true;assert(priority<tasks.Precedence(s,store));s.full=nil
    end
    s.homeDistance=5;assert(tasks.Precedence(s,cook)==3)
    s.homeDistance=40;s.settlePlan=nil;assert(tasks.Precedence(s,store)==3)
    s.explore={trip=true,material="rocks"}
    local scout={id="explore_frontier",target=s.explore}
    assert(tasks.Precedence(s,scout)>tasks.Precedence(s,cook))
    assert(tasks.Precedence(s,scout)>tasks.Precedence(s,{id="resources",target={woodShort=true}}))
    s.full=true;store.target={item={prefab="rocks"},clearPack=true,makesRoom=true}
    assert(tasks.Precedence(s,store)<tasks.Precedence(s,scout))
    s.spaceNeeded=true;assert(tasks.Precedence(s,store)==3)
    s.spaceNeeded=nil;s.explore.material="silk";assert(tasks.Precedence(s,store)==3)
end
