-- lua playtest/unit/home_foraging.lua, from the project root. No server process.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Forage=require("wicker_foraging")
local function yes() return true end
local function no() return false end
local Vec={}
Vec.__index=Vec
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},Vec) end
function Vec:Get() return self.x,self.y,self.z end
function Vec.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function Vec.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function Vec.__mul(v,k) return Vector3(v.x*k,0,v.z*k) end
function Vec:DistSq(v) return (self.x-v.x)^2+(self.z-v.z)^2 end
function Vec:Dist(v) return math.sqrt(self:DistSq(v)) end
local function pos(x,z)return Vector3(x,0,z or 0) end
local clock,daylight,warning,base,here,food,world,space,blocked,illuminated,need,action,keep
function GetTime() return clock end
TUNING={TOTAL_DAY_TIME=480,CALORIES_SMALL=12.5}
DEGREES=math.pi/180
VEGGIES={berries={hunger=9,health=0,sanity=0},carrot={hunger=12.5,health=1,sanity=0}}
ACTIONS={PICK={id="PICK"},HARVEST={id="HARVEST"},PICKUP={id="PICKUP"},WALKTO={id="WALKTO"}}
function BufferedAction(a,_,id,__,where)
    return {action=id,point=where,AddSuccessAction=function(self,f) self.succeed=f end,
        AddFailAction=function(self,f) self.fail=f end}
end
local inv={}
function inv:FindItems()
    error("reserved carried food must not suppress emergency home foraging")
end
function inv:Has(id,n)return (food[id] or 0)>=n,food[id] or 0 end
function inv:CanAcceptCount() return space and 1 or 0 end
local health={currenthealth=100}
local hunger={current=40,max=100,hungerrate=.25,burnrate=1,burnratemodifiers={Get=function()return 1 end},
    GetPercent=function(self)return self.current/self.max end,hurtrate=1}
local actor={components={hunger=hunger,health=health,eater={hungerabsorption=1,PrefersToEat=yes},inventory=inv,
    combat={IsAlly=no},locomotor={GetRunSpeed=function()return 4 end,pathcaps={}}},GetPosition=function()return here end,
    Transform={GetRotation=function()return 0 end},IsInLight=function()return illuminated(here.x,here.z) end}
function actor:GetDistanceSqToInst(v)return here:DistSq(v:GetPosition()) end
local house={actor=actor,available=yes,reserved=function(_,id)return keep[id] or 0 end,counts=function()return food end,
    canReceive=function()return space end,submit=function(a)action=a end}
function house:action(v,id,item,valid,confirm)
    assert((id==ACTIONS.PICK or id==ACTIONS.HARVEST) and not item)
    if not valid() then return false end
    action={entity=v,id=id,valid=valid,confirm=confirm};return true
end
function house:pickup(v,valid)
    if not valid() then return false end
    action={entity=v,id=ACTIONS.PICKUP,valid=valid};return true
end
TheWorld={components={wicker_hearth={GetHome=function()return base end},hounded={GetWarning=function()return warning end,GetAttacking=no}},
    HasTag=no,Map={IsAboveGroundAtPoint=yes,IsPointNearHole=no,IsPassableAtPoint=yes},
    Pathfinder={IsClear=function(_,x,_,z,u,_,v)return not blocked(x,z,u,v) end}}
TheSim={GetLightAtPoint=function(_,x,_,z)return illuminated(x,z) and .25 or 0 end}
function TheSim:FindEntities(x,y,z,r,must,omit,any)
    local found={}
    for _,v in ipairs(world) do
        local ok=v:IsValid() and v.p:DistSq(pos(x,z))<=r*r
        for _,tag in ipairs(must or {}) do ok=ok and v:HasTag(tag) end
        for _,tag in ipairs(omit or {}) do ok=ok and not v:HasTag(tag) end
        if any then
            local one=false;for _,tag in ipairs(any)do one=one or v:HasTag(tag) end
            ok=ok and one
        end
        if ok then found[#found+1]=v end
    end
    return found
end
package.loaded.wicker_light_budget={NightWindow=function()return daylight,30 end}
package.loaded.wicker_food_policy={NeedsFood=function()return need end}
local function reset()
    clock,daylight,warning,base,here,food,world,space,blocked,illuminated,need,action,keep=
        0,120,false,pos(0),pos(0),{berries=13},{},true,no,yes,"hunger",nil,{berries=13}
    house.searchCells,house.searchBearing=nil,nil
    hunger.current,hunger.burnrate,health.currenthealth=40,1,100
    TheWorld.state={isday=true,isnight=false,isdusk=false,israining=false}
end
local function observe()
    return Forage.Observe(house,{home=base,need=need,untilDark=daylight,hounds=warning,full=not space},true)
end
local function entity(name,x,z,tags)
    local v={prefab=name,GUID=#world+1,p=pos(x,z),tags=tags,components={},valid=true,IsInLimbo=no}
    function v:IsValid()return self.valid end
    function v:HasTag(k)return self.tags[k] end
    function v:GetPosition()return self.p end
    world[#world+1]=v;return v
end
local function bush(x,z)
    local v=entity("berrybush",x,z,{pickable=true})
    v.components.pickable={caninteractwith=true,product="berries",ripe=true,CanBePicked=function(c)return c.ripe end}
    return v
end
local function drop(x,z)
    local v=entity("carrot",x,z,{_inventoryitem=true})
    v.components.inventoryitem={}
    v.components.edible={GetHunger=function()return 12.5 end,GetHealth=function()return 1 end,GetSanity=function()return 0 end}
    return v
end

do
    reset()
    local find,work,climate=inv.FindItems,Forage.Work,package.loaded.wicker_climate
    inv.FindItems=function() return {} end
    Forage.Work=function() return true end
    package.loaded.wicker_climate={Trip=function() end}
    TheWorld.state.cycles,TheWorld.state.time=1,0
    PLAYER_CAMERA_SEE_DISTANCE=40
    here=pos(80)
    bush(112)
    local raid={center=base,warning=true,deadline=500}
    assert(not Forage.RaidRation(house,raid),"light lasts, but the giant will arrive during the trip")
    raid.deadline=540
    assert(Forage.RaidRation(house,raid),"time for the round trip")
    raid.deadline=500;hunger.current=4
    assert(Forage.RaidRation(house,raid),"critical hunger comes first")
    inv.FindItems,Forage.Work,package.loaded.wicker_climate=find,work,climate
end

reset()
local shrub=bush(6);local plan=assert(observe())
assert(plan.entity==shrub and plan.kind=="pick" and plan.home==base and plan.roundTrip>2,
    "despite a large reserved stack, select an unreserved serving in the field")
assert(Forage.Work(house,nil,plan) and action.valid())
house.currentHome=function() return nil end
assert(not action.valid(),"the active home disappeared while a previous firepit still exists")
house.currentHome=function() return plan.home end
assert(action.valid(),"the live home provider determines the operating centre")
house.currentHome=nil
need=nil;assert(not action.valid(),"stop once a teammate feeds her")
need="hunger";space=false;assert(not action.valid(),"space for the picked product changed")
space=true;shrub.components.pickable.ripe=false
assert(not action.valid() and not action.confirm(),"teammate already harvested the plant")
shrub.components.pickable.ripe=true;assert(action.valid())
food.berries=14
assert(action.confirm(),"PICK confirmed only after physical product arrives")
local old=base;base=pos(22)
assert(not action.valid(),"the old anchor was removed or replaced")
base=old

reset()
local owned=drop(1);owned.components.inventoryitem.owner={}
local loose=drop(2)
plan=assert(observe());assert(plan.kind=="pickup" and plan.entity==loose and Forage.Work(house,nil,plan))
loose.components.inventoryitem.owner={}
assert(not action.valid(),"teammate picked the exact drop up first")

reset()
here=pos(26);shrub=bush(29)
daylight=11
assert(not observe(),"outbound leg fits before night but the return journey does not")
daylight=100;blocked=function(x,z,u,v) return x>20 and u<5 end
local alternate=observe()
assert(not alternate or alternate.entity~=shrub,"unsafe or blocked return leg cannot be funded by a safe outward approach")
blocked=no
local threat=entity("hound",14,0,{hostile=true});threat.components.combat={}
alternate=observe()
assert(not alternate or alternate.entity~=shrub,"hostile on the way back, clear outward route")
threat.valid=false
warning=true;assert(not observe(),"hound warning pauses departures")
warning=false;plan=assert(observe());assert(plan.entity==shrub and Forage.Work(house,nil,plan))
warning=true;assert(not action.valid(),"warning arrived during the approach")
warning=false
TheWorld.state.isday=false;TheWorld.state.isnight=true
assert(not observe() and not action.valid(),"no long night walk, even when spare light exists")
here=pos(0);local close=bush(2)
illuminated=no;assert(not observe(),"no picking in darkness")
illuminated=yes;assert(observe().entity==close,"a nearby lit patch can still yield supper")

reset()
world={};hunger.current=1
assert(not observe(),"do not explore without hunger for the complete round trip")
shrub=bush(2);hunger.current=0;health.currenthealth=12
assert(observe().entity==shrub,"a reachable, edible serving can keep a starving actor alive on the way back")
keep.berries=20
assert(not observe(),"the only yield would still belong to the team reserve")
keep.berries=13;health.currenthealth=1
assert(not observe(),"starvation would kill her before the new food can be eaten")

do
    reset()
    local policy=package.loaded.wicker_food_policy
    local previous=policy.EmergencyFood
    local day=TUNING.TOTAL_DAY_TIME
    TUNING.TOTAL_DAY_TIME=480
    hunger.current=11
    local poor=drop(2)
    poor.prefab="poor"
    poor.components.edible.GetSanity=function() return -50 end
    policy.EmergencyFood=function(_,v,packing) return v==poor and packing=="night_reserve" end
    local supply=assert(observe())
    assert(supply.nightReserve and supply.entity==poor and Forage.Work(house,nil,supply) and action.valid())
    food.poor=8
    assert(not action.valid() and not observe().nightReserve,"stop after the overnight reserve")
    food.poor=0
    local good=drop(5)
    assert(observe().entity==good,"safe food before poor emergency portions")
    good.valid=false
    hunger.current=0
    local unsafe=observe()
    assert(not unsafe or not unsafe.nightReserve,"a future serving cannot pay for the current trip")
    policy.EmergencyFood=previous
    TUNING.TOTAL_DAY_TIME=day
end
reset()
here=pos(44)
house.searchCells,house.searchBearing={},0
for x=1,5 do for z=-2,2 do house.searchCells[x.."/"..z]=clock end end
plan=assert(observe(),"keep the search through a blocked frontier")
assert(plan.kind=="explore" and plan.point:Dist(base)<here:Dist(base))
assert(Forage.Work(house,nil,plan) and action.validfn())
warning=true
assert(not action.validfn() and not observe(),"a warning supersedes the return step")
warning=false
daylight=1
assert(not observe(),"a return step still needs a daylight budget")
reset()
here=pos(44)
plan=assert(observe())
assert(plan.kind=="explore" and plan.point:Dist(base)<=48 and plan.distance==16 and plan.roundTrip>12)
assert(Forage.Work(house,nil,plan) and action.validfn() and action.wickerStep=="SEARCH_HOME_FOOD")
here=plan.point;action.succeed()
assert(action.wickerEffect)
plan=assert(observe())
assert(plan.point:Dist(base)<=48 and plan.point:Dist(here)>1,"search remains local across steps")
assert(Forage.Work(house,nil,plan))
daylight=.1;assert(not action.validfn(),"weather and daylight rechecked at the native walk")
daylight=120;TheWorld.state.israining=true;assert(not observe(),"do not start a blind search during rain")
hunger.current=24
actor.components.temperature={GetCurrent=function() return 20 end,rate=-.3}
actor.components.moisture={GetWaterproofness=function() return .8 end}
plan=assert(observe());assert(plan.kind=="explore" and Forage.Work(house,nil,plan) and action.validfn(),
    "a hungry, adequately protected survivor can search in rain")
actor.components.moisture.GetWaterproofness=function() return 0 end
assert(not action.validfn(),"stop the search when rain exposure threatens the return")
actor.components.temperature,actor.components.moisture=nil,nil
reset();world={};need=nil;assert(not observe(),"an established home with no personal food deficit does not forage")
house.strategyAgenda={pantry=225,foodAlert=true}
house.eachStock=function() end
plan=assert(observe(),"a measured pantry deficit needs a safe local search after visible food is exhausted")
assert(plan.kind=="explore" and plan.tier==2 and plan.point:Dist(base)<=48)
assert(Forage.Work(house,nil,plan) and action.validfn())
house.strategyAgenda=nil
assert(not action.validfn(),"cancel the walk when the deficit is gone")
house.strategyAgenda={pantry=225,foodAlert=true}
local roomForStack=false
function inv:FindItem(fn)
    local stack={prefab="carrot",components={stackable={},inventoryitem={}}}
    if fn(stack) then return stack end
end
local accept=inv.CanAcceptCount
function inv:CanAcceptCount(item,n)
    return roomForStack and item.prefab=="carrot" and 1 or accept(self,item,n)
end
function house:freeSlots() return space and 1 or 0 end
space=false;assert(not observe(),"no blind search with a full pack and no stack space")
roomForStack=true
plan=assert(observe(),"a partial carrot stack can still accept a harvest with no free slots")
assert(plan.kind=="explore" and Forage.Work(house,nil,plan) and action.validfn())
roomForStack=false
assert(not action.validfn(),"cancel the search when the last usable stack fills")
inv.CanAcceptCount,inv.FindItem,house.freeSlots=accept,nil,nil
space=true;hunger.current=1;assert(not observe(),"never finance a return with unseen food")
house.strategyAgenda,house.eachStock,house.pantryMemo=nil,nil,nil
reset()
do
    local strategy=require("wicker_strategy")
    local stage={stage="scout"}
    TheWorld.components.wicker_survivor={atlas={settle=stage}}
    house.eachStock=function() end
    house.strategyAgenda={pantry=360}
    house.pantryMemo={at=clock,total=60}
    local budget=package.loaded.wicker_light_budget
    local light=0
    budget.LightSupply=function() return light end
    need=nil
    local near=bush(6)
    assert(not strategy.Stocking(house),"protect a scout's light before optional gathering")
    light=daylight
    local carried=assert(observe(),"with a night of light, bring in food passed while scouting")
    assert(carried.entity==near and Forage.Work(house,nil,carried) and action.valid())
    light=0
    assert(not action.valid(),"recheck night cover before a discretionary harvest")
    light=daylight
    near.valid=false
    assert(not observe(),"a provisioned scout must not search blindly for more food")
    budget.LightSupply=nil
    stage.stage="build"
    assert(strategy.Stocking(house),"a chosen site needs safe reserves")
    need=nil
    local search=assert(observe())
    local ripe=bush(6)
    local stock=assert(observe())
    need="hunger"
    local meal=assert(observe())
    assert(stock.entity==ripe and stock.tier==search.tier and stock.tier<meal.tier)
    assert(stock.pantryMeal and not search.pantryMeal,"only a visible net serving can pay down the deficit")
    house.pantryMemo.total=3*hunger.hungerrate*TUNING.TOTAL_DAY_TIME
    house.strategyAgenda.pantry=600
    need=nil
    assert(not observe().pantryMeal,"no preference above the ordinary reserve, even with winter ahead")
    house.pantryMemo.total,house.strategyAgenda.pantry=60,360
    assert(stock.urgency==meal.urgency and stock.urgency>search.urgency,
        "a safe harvest must not be demoted to a blind search")
    need=nil
    local better=drop(7)
    assert(observe().entity==better,"more hunger per second beats the closest single berry")
    better.valid=false
    ripe.valid=false
    local atlas=TheWorld.components.wicker_survivor.atlas
    TheWorld.meta={session_identifier="food"}
    atlas.session,atlas.version="food",1
    atlas.survey={cells={["3,0"]={berries=4},["2,0"]={carrot=3}}}
    local walk=assert(observe())
    assert(walk.patch=="2,0","same yield, shorter round trip")
    assert(Forage.Work(house,nil,walk))
    action.wickerCancelled=true
    action.fail()
    assert(observe().patch==walk.patch,"interruption does not mark an unvisited patch harvested")
    assert(Forage.Work(house,nil,walk))
    action.fail()
    assert(observe().patch=="3,0","actual route failure defers only the refused patch")
    clock=61
    house.pantryMemo.at=clock
    assert(observe().patch==walk.patch and Forage.Work(house,nil,walk))
    here=walk.point
    action.succeed()
    here=base
    assert(observe().patch=="3,0","confirmed arrival holds until regrowth")
    local ex=require("robot/explored")
    atlas.explored=ex.New()
    ex.See(atlas.explored,0,0,1)
    atlas.survey.cells={["5,0"]={berries=4}}
    local far=assert(observe())
    assert(far.patch=="5,0" and far.roundTrip<daylight and Forage.Work(house,nil,far))
    daylight=35
    assert(not action.validfn(),"do not finish a trip the night would cut short")
    daylight=120
    here=far.point
    local remote=bush(here.x+4,here.z)
    assert(observe().entity==remote,"pick an actual serving once the survey brings it into view")
    remote.valid=false
    here=base
    atlas.survey.cells={}
    local frontier=assert(observe())
    assert(frontier.frontier and not atlas.explored.cells[frontier.frontier])
    assert(Forage.Work(house,nil,frontier))
    TheWorld.components.wicker_hearth.noExploration=true
    assert(not action.validfn() and not observe(),"the Guide can stop surveying")
    TheWorld.components.wicker_hearth.noExploration=nil
    TheWorld.meta=nil
    house.patchVisits,house.patchRefused=nil,nil
    warning=true;need=nil
    assert(not observe(),"danger still bars pantry trips")
    stage.stage="scout"
    house.pantryMemo.total=0
    assert(strategy.Stocking(house),"a scout still needs portable food")
    house.eachStock,house.strategyAgenda,house.pantryMemo=nil,nil,nil
    TheWorld.components.wicker_survivor=nil
end
print("PASS home foraging: reserved inventory, native harvest evidence, alternate sources, bounded search, hunger, night, return route and interruption")

reset()
here=pos(112); hunger.current=8
local fieldBush=bush(119)
local fieldPlan=assert(observe())
assert(fieldPlan.entity==fieldBush and Forage.Work(house,nil,fieldPlan) and action.valid(),
    "a hungry resident far from camp can walk to real food within sight")
hunger.current=65
assert(not action.valid(),"once fed, ordinary return distance and safe camp rules apply again")
print("PASS emergency field serving beyond camp range and normal travel budget after eating")

reset()
hunger.current=8
local planter=entity("mushroom_farm",4,0,{harvestable=true})
local harvest={product="blue_cap",produce=2,CanBeHarvested=function(c) return c.produce>0 end}
planter.components.harvestable=harvest
local caps=assert(observe())
assert(caps.kind=="harvest" and Forage.Work(house,nil,caps) and action.id==ACTIONS.HARVEST)
assert(not action.confirm())
food.blue_cap=2
assert(action.confirm(),"the harvest must put real caps in the inventory or on the ground")
planter.p=pos(38)
blocked=function(_,_,x) return x>35 end
caps=assert(observe())
assert(caps.nativeHarvest and Forage.Work(house,nil,caps) and action.id==ACTIONS.HARVEST,
    "a ripe planter in a crowded base can be harvested from a native interaction side")
daylight=4
assert(not action.valid(),"leave enough daylight to return from the planter")
daylight=120;blocked=no
harvest.product="red_cap"
local nextFood=observe()
assert(not nextFood or nextFood.entity~=planter,"avoid health-damaging raw red caps")
print("PASS gather edible emergency mushrooms from a productive planter through HARVEST")

reset()
hunger.current=8
local planted=bush(30)
planted.components.pickable.transplanted=true
blocked=function(_,_,x) return x>26 end
local ripe=assert(observe())
assert(ripe.nativeHarvest and Forage.Work(house,nil,ripe) and action.id==ACTIONS.PICK)
planted.components.pickable.ripe=false
assert(not action.valid(),"a teammate picked this bush during the approach")

reset()
hunger.current=18
planted=bush(55)
planted.components.pickable.transplanted=true
ripe=assert(observe())
assert(ripe.entity==planted and ripe.nativeHarvest and Forage.Work(house,nil,ripe) and action.valid(),
    "a starving resident can reach a visible planted bush beyond the empty garden")
blocked=yes
assert(not action.valid(),"the longer orchard trip still requires a walkable approach")

reset()
local eye=entity("eyeplant",6,0,{hostile=true})
eye.components.combat={}
TUNING.EYEPLANT_STOPATTACK_DIST=4
TUNING.EYEPLANT_ATTACK_DIST=2.5
function actor:GetPhysicsRadius() return .5 end
assert(Forage.SafePoint(actor,pos(0)) and not Forage.SafePoint(actor,pos(3)),
    "a rooted eyeplant threatens the inner approach but cannot chase beyond its attack range")
assert(Forage.SafePoint(actor,pos(2.5)),"an unengaged plant cannot acquire a survivor at 3.5 units")
eye.components.combat.target=actor
assert(not Forage.SafePoint(actor,pos(2.5)),"an engaged eyeplant keeps the target at the same distance")

reset()
here=pos(70);hunger.current=8
local nightBush=bush(82)
TheWorld.state={isnight=true}
illuminated=function(x) return math.abs(x-here.x)<3 end
local dark=require("wicker_dark")
local usableSeconds=65
dark.WornLightSeconds=function() return usableSeconds end
local supper=assert(observe())
assert(supper.entity==nightBush and Forage.Work(house,nil,supper) and action.valid())
usableSeconds=8
assert(not action.valid(),"cancel the excursion when the worn lamp can no longer last until dawn")
print("PASS a worn lamp can fund a short emergency food trip and must last through the remaining night")

reset()
TheWorld.state={isdusk=true}
local shortGrass=bush(4)
local reachableGrass=bush(-7)
shortGrass.components.pickable.product="cutgrass"
reachableGrass.components.pickable.product="cutgrass"
function RoundBiasedUp(n) return math.ceil(n) end
function GetValidRecipe() return {ingredients={{type="cutgrass",amount=2}}} end
actor.components.builder={ingredientmod=1}
blocked=function(_,_,x) return x>2 end
local grass=assert(Forage.VisibleTorchMaterial(house,20,base))
assert(grass.entity==reachableGrass and Forage.Work(house,nil,grass) and action.valid(),
    "a closer blocked tuft must not hide reachable torch material during dusk")
daylight=4
assert(not action.valid() and not Forage.VisibleTorchMaterial(house,20,base),
    "return before the remaining daylight is exhausted")

reset()
here=pos(110)
house.materialHome=base
local farGrass=bush(250)
farGrass.components.pickable.product="cutgrass"
assert(not Forage.LocalTorchMaterial(house,false))
assert(assert(Forage.LocalTorchMaterial(house,true)).entity==farGrass,
    "a stranded survivor can reach distant grass with enough daylight for both legs")
daylight=20
assert(not Forage.LocalTorchMaterial(house,true),"do not start the distant trip as night falls")
house.materialHome=nil

reset()
hunger.current=8
TUNING.BEE_DAMAGE=10
TUNING.CALORIES_TINY=9.375
local hive=entity("beebox",25,0,{harvestable=true})
hive.components.childspawner={childreninside=2}
hive.components.harvestable={produce=5,product="honey",CanBeHarvested=yes}
local honey=assert(observe())
assert(honey.entity==hive and Forage.Work(house,nil,honey) and action.id==ACTIONS.HARVEST)
health.currenthealth=50
assert(not action.valid(),"cancel the occupied beebox harvest when the survivor cannot withstand the stings")
health.currenthealth=100
hive.components.harvestable.produce=1
hunger.current=hunger.max*.16
local nextMeal=observe()
assert(not nextMeal or nextMeal.entity~=hive,"leave a single honey while there is time to forage")
hunger.current=hunger.max*.06
assert(assert(observe()).entity==hive,"a healthy starving survivor can collect the last honey")

reset()
hunger.current=16
function inv:FindItems() return {} end
local shelterBush=bush(6)
assert(not Forage.ShelterRation(house,no),"stay at the shelter if the hound blocks the route")
assert(Forage.ShelterRation(house,yes) and action.entity==shelterBush and action.valid(),
    "pick reachable food during a lull at the shelter")
daylight=3
assert(not Forage.ShelterRation(house,yes),"avoid a food trip that would run past dusk")

-- E05: dusk is daylight for a hungry resident. Before, only a starving one
-- looked beyond 16 units at dusk, and nobody searched: she stood hungry
-- through nearly half of every dusk (trial 2026-12-18).
reset();world={}
TheWorld.state.isday=false;TheWorld.state.isdusk=true
local duskBush=bush(30)
plan=assert(observe(),"at dusk a hungry resident still walks to a bush she can return from before night")
assert(plan.entity==duskBush and plan.roundTrip<daylight)
world={}
plan=assert(observe());assert(plan.kind=="explore","and still searches around home at dusk")
assert(Forage.Work(house,nil,plan) and action.validfn() and action.wickerStep=="SEARCH_HOME_FOOD",
    "the search step itself is allowed at dusk")
daylight=5;assert(not action.validfn(),"and stops when the walk home no longer fits before night")
daylight=120
TheWorld.state.isdusk=false;TheWorld.state.isnight=true
assert(not action.validfn(),"never at night")
TheWorld.state.isdusk=true;TheWorld.state.isnight=false
daylight=Forage.DUSK_MARGIN-5
assert(not observe(),"with less dusk left than the margin a merely hungry resident stays in")
assert(house.forageBlocked=="no food in the lit range after dark","the refusal is named for the plan trace")
hunger.current=20
plan=assert(observe());assert(plan.kind=="explore","a starving one uses the dusk to the last safe step")
daylight=15;assert(not observe(),"and never a step she cannot walk back before night")
print("PASS dusk foraging: bushes and search by a hungry resident, the margin before night, and the named refusal")
