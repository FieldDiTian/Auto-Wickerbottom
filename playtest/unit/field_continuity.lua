-- Use the real plot observer, decision ranking, Brain:Tick and task machine.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local function noop() end
local function yes() return true end
local function no() return false end
local function zero() return 0 end
local time,danger,wet=0,nil,true
function GetTime() return time end
function SpringCombatMod(n) return n end
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p)return p.x,0,p.z end,
        DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q)return math.sqrt(p:DistSq(q)) end}
end
TUNING={FARM_PLANT_DEFENDER_SEARCH_DIST=10,FARM_PANT_OVERCROWDING_MAX_PLANTS=10,NIGHT_SEGS_DEFAULT=2,TOTAL_DAY_TIME=480}
TILE_SCALE=4
package.loaded.wicker_dark={WorkAccess=yes}
WORLD_TILES={FARMING_SOIL=1}; EQUIPSLOTS={HANDS="hand"}
ACTIONS={INTERACT_WITH={id="INTERACT_WITH"},PICK={id="PICK"},POUR_WATER_GROUNDTILE={id="POUR_WATER_GROUNDTILE"}}
local home=Vector3(0,0,0)
local world={wicker_survivor={},wicker_experience={Predict=function(_,key,metric,default)return default end},
    wicker_hearth={farmPlans={active={}}},farming_manager={IsSoilMoistAtPoint=function()return wet end,GetTileNutrients=function()return 100,100,100 end}}
local plants,soil={},true
TheSim={FindEntities=function()return {} end}
TheWorld={HasTag=no,Pathfinder={IsClear=yes},state={phase="day",isday=true,time=0,season="autumn",remainingdaysinseason=20},components=world,
    Map={IsPassableAtPoint=yes,IsPointNearHole=no,GetTileCoordsAtPoint=function(_,x,y,z)return math.floor((x+2)/4),math.floor((z+2)/4) end,
        GetTile=function(_,x,z)return soil and z==0 and (x==0 or x==1) and WORLD_TILES.FARMING_SOIL or 0 end,
        GetTileAtPoint=function(map,x,y,z)return map:GetTile(map:GetTileCoordsAtPoint(x,y,z)) end,
        GetEntitiesOnTileAtPoint=function()return plants end}}
local function plant(id)
    local v={GUID=id,plant_def={nutrient_consumption={0,0,1}},components={growable={stage=2,targettime=200}},tend=true,
        prefab="farm_plant_carrot",IsValid=yes,GetPosition=function() return home end}
    function v:HasTag(tag)return tag=="farm_plant" or tag=="tendable_farmplant" and self.tend end
    return v
end
for i=1,3 do plants[i]=plant(i) end
local grass={GUID=91,prefab="grass",components={},GetPosition=function()return home end,IsValid=yes,HasTag=yes}
local inv={equipslots={},GetEquippedItem=noop}
local actor={GetPosition=function()return home end,Transform={GetWorldPosition=function()return 0,0,0 end},
    ListenForEvent=noop,HasTag=no,GetDistanceSqToInst=zero,GetBufferedAction=noop,ClearBufferedAction=noop,sg={HasStateTag=no},
    components={inventory=inv,health={IsDead=no},hunger={GetPercent=function()return 1 end},sanity={},temperature={GetCurrent=zero},
        moisture={GetMoisture=zero},playercontroller={IsEnabled=yes,IsBusy=no},locomotor={Stop=noop,Clear=noop,GetRunSpeed=function()return 6 end}}}
world.wicker_survivor.actor=actor
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
package.loaded.wicker_giant_harvest={Observe=noop,Pending=no}
package.loaded.wicker_knowledge={Plan=noop}
local history=require("wicker_history")
history.Pack=function()return {} end
local nativeKey=history.Key
history.Key=function(o,now) return o.id=="farm" and nativeKey(o,now) or o.id end
package.loaded.wicker_meals={NeedsFood=noop,Estimate=function(_,id,default)return default end}
package.loaded.wicker_trade={Observe=noop,Remember=noop}
package.loaded.wicker_books={Observe=noop}
package.loaded.wicker_dragonpie={Observe=noop}
package.loaded.wicker_resources={Observe=noop,Withdrawal=noop,Remember=noop}
package.loaded.wicker_rations={Plan=function()return {kind="ready"} end}
package.loaded.wicker_retreat={Observe=noop,Result=noop}
package.loaded.wicker_survival={Danger=function()return danger end,LightSupply=zero,NightWindow=function()return 200,20 end,
    PreparationReason=noop,TripClimate=noop,HoldShelter=no,HoldNightLight=no,KeepDuskLight=no,ObserveSanity=noop,FieldWarmth=no,Emergency=no}
package.loaded.wicker_housework={}
package.loaded.wicker_emergency_observation={Signal=function()return "cold" end}
package.loaded.wicker_beefalo_feed={}
package.loaded.wicker_books.Emergency=noop
local Farm=require("wicker_farm")
-- The plot can be reached with a lantern, but the actual till point
-- needs the hand for the hoe. Changing light can invalidate a queued swap.
do
    local dark=package.loaded.wicker_dark
    local hoe={prefab="golden_farm_hoe",components={farmtiller={},inventoryitem={},equippable={IsRestricted=no}}}
    local hand,valid,lit=nil,nil,false
    local worker={actor={components={inventory={GetEquippedItem=function() return hand end}}},
        eachStock=function(_,visit) visit(hoe,true) end,available=yes,reserved=zero,
        inventoryAction=function(_,item,_,check)
            assert(item==hoe)
            valid=check
            return true
        end}
    dark.WorkAccess=function(_,_,p,slot)
        assert(p==home and slot==EQUIPSLOTS.HANDS)
        return lit
    end
    assert(not Farm.TillPoint(worker,home,yes,"TILL_SLOT") and not valid)
    lit=true
    assert(Farm.TillPoint(worker,home,yes,"TILL_SLOT") and valid())
    lit=false
    assert(not valid())
    dark.WorkAccess=yes
end
-- These scenarios swap observer results between one-second ticks; use the
-- short spread timings so each swap is seen on the next passes.
do local Spread=require("wicker_observe_spread") Spread.TTL,Spread.MAX_AGE,Spread.VERSION_AGE,Spread.FRESH_AGE=1,3,0,0 end
-- Each observation here is a separate moment for the pond, though the clock
-- does not move. The per-frame trip memo and the two-second planning hint
-- are exercised in farm_water.lua.
do
    local Water=require("wicker_farm_water")
    local hint=Water.RefillHint
    Water.RefillHint=function(house,...) house.refillHints=nil return hint(house,...) end
    local Perception=require("robot/perception")
    local version=Perception.Version
    Perception.Version=function() Perception.Bump() return version() end
end
local Machine=require("wicker_task_state")
local Brain=require("wicker_brain")
local events={}
local m=Machine.new(GetTime,function(event,task,reason)events[#events+1]={e=event,id=task.id,reason=reason} end)
local units=5
local can={GUID=25,prefab="wateringcan",components={fillable={},finiteuses={GetUses=function()return units end},wateryprotection={addwetness=10}},
    IsValid=yes,HasTag=function(_,k)return k=="wateringcan" end}
local h={actor=actor,farmTiles={home},farmOrigin=home,nextFarmScan=math.huge,nearby={},
    available=yes,reserved=zero,target=function(_,_,n)return n end,counts=function()return {} end,
    held=function(_,name)return name=="wateringcan" and can end,
    eachStock=function(_,fn)fn(can,true) end}
local brain=setmetatable({actor=actor,house=h,fixture=home,machine=m,approaches={Arrived=noop}},Brain)
local ripeGrass=true
function h:observe()
    return {home=home,speed=6,homeDistance=0,foodSeconds=300,counts={},ripe=ripeGrass and {entity=grass,distance=2,food=false} or nil,
        surplus=true,storage={distance=12},field=Farm.Observe(self,home,{})}
end
local queued
function actor:ClearBufferedAction() queued=nil end
local function submit(target,id,valid,settle)
    assert(not queued and (not valid or valid()))
    local token=m:BeginStep(id,nil,target and math.sqrt(actor:GetDistanceSqToInst(target)) or 0)
    local a={action={id=id},target=target,IsValid=function()return not valid or valid() end,GetActionPoint=noop}
    queued={target=target,id=id,settle=settle,token=token}
    brain.flight={action=a,token=token,observe=yes}
    return true
end
function h:action(v,action,item,valid,settle)return submit(v,action.id,valid,settle) end
function h:point(pos,item,action,valid,settle)return submit(nil,action.id,valid,settle) end
local storeWhileWaiting=false
function h:deposit()
    if not storeWhileWaiting then error("storage must not interrupt plot care") end
    return false,"stores are full",8,"storage"
end
local function tick(n)
    time=time+(n or 1)
    TheWorld.state.cycles,TheWorld.state.time=0,time/TUNING.TOTAL_DAY_TIME
    brain:Tick()
end
local function resolved()
    local step=assert(queued)
    if step.id=="INTERACT_WITH" then step.target.tend=false
    elseif step.id=="POUR_WATER_GROUNDTILE" then units=units-1;wet=true end
    if step.settle then assert(step.settle()) end
    m:Result(step.token,true,"native action completed")
    queued=nil
end
local function count(id,event)
    local n=0;for _,row in ipairs(events) do if row.id==id and row.e==event then n=n+1 end end;return n
end
assert(Farm.ManagedPlant(home,plants[1]))
-- A ripe plant at home is picked before routine field care starts.
tick()
assert(queued and queued.target==grass,"ripe home plants are picked between routine field steps")
resolved();ripeGrass=false
tick()
assert(queued and queued.id=="INTERACT_WITH" and queued.target==plants[1])
local initial=m.current
resolved()
plants[2].tend=false -- another player has already talked to this plant
wet=false
tick()
assert(m.current==initial and initial.confirmed==1 and queued.id=="POUR_WATER_GROUNDTILE")
assert(m:Save().current.binding.site=="0,0")
resolved();tick()
assert(m.current==initial and queued.target==plants[3] and initial.confirmed==2)
ripeGrass=true;resolved();tick()
assert(count("farm","selected")==1 and count("farm","completed")==1 and initial.confirmed==3 and queued.target==grass)
ripeGrass=false;resolved();plants[1].tend=true;tick()
assert(queued.target==plants[1] and count("farm","selected")==2)
danger="cold";queued=nil;tick()
assert(count("farm","interrupted")==1,"a native survival emergency must interrupt plot work")
ripeGrass=true;danger=nil;soil=false;tick()
assert(count("farm","retired")==1 and queued.target==grass,"removed soil retires the old plot")
print("PASS same farm checkpoint across tending and irrigation, teammate skips, emergency and plot removal")

-- A short local wait does not start the long depot/grass trip. Still keep
-- ordinary jobs in the ranking so their saved checkpoints remain valid.
resolved()
local pig=plant(80);pig.prefab="pigman";pig.IsAsleep=no
pig.components.werebeast={triggeramount=1,IsInWereState=no}
local plan={kind="wait_pig",urgency=80,seconds=1,reason="wait for the accepted meat",entity=pig,distance=1,
    stayAtSite=true,following=true,observeHere=true}
local resources=package.loaded.wicker_resources
resources.Observe=function()return plan end
resources.Subject=function()return "werepig/80" end
resources.Work=function()
    if plan.kind=="wait_pig" then return false,"pending native meat",1,"pig_activity" end
    return submit(pig,"GIVE")
end
local beforeWaiting=count("harvest","selected")
tick()
assert(not queued and m.paused.resources.wait and count("harvest","selected")==beforeWaiting)
tick(.2)
assert(not queued,"the short watch persists across scheduler ticks")
plan.kind="pig_meat";pig.components.werebeast.triggeramount=2
tick(.2)
assert(queued and queued.id=="GIVE","native progress wakes the same pig immediately")
resolved()
plan.kind="wait_pig";plan.observeHere=nil
tick()
assert(not queued,"keep the committed animal job while its native result is pending")
plan=nil
tick()
assert(queued and queued.target==grass,"ordinary work resumes when the animal job is no longer applicable")
print("PASS short pig handoff holds ordinary departures and wakes on native change")

-- A deadline on another tilled tile can beat the current plot's next plant.
soil=true;wet=true
local other=Vector3(4,0,0)
local nearPlant,farPlant=plant(6),plant(7)
farPlant.GetPosition=function()return other end
function TheWorld.Map:GetEntitiesOnTileAtPoint(x)
    return x>=2 and {farPlant} or {nearPlant}
end
h.farmTiles,h.farmSubject={home,other},"0,0"
local function offer()return Farm.Observe(h,home,{}) end
assert(offer().entity==nearPlant and offer().continuing)
farPlant.components.growable.targettime=time+2
assert(offer().entity==farPlant,"an imminent growth-stage change may interrupt routine care on the current plot")
print("PASS an earlier native growth deadline can change plots")


-- The next step can use the new field observation once the current trip settles.
resolved()
resources.Observe=noop
local actorPos=Vector3(-16,0,0)
function actor:GetPosition() return actorPos end
function actor:GetDistanceSqToInst(v) return actorPos:DistSq(v:GetPosition()) end
nearPlant.components.growable.targettime=time+200
farPlant.components.growable.targettime=time+16
-- The grass was picked earlier; with ripe grass still in reach the
-- one-trip rule would correctly pick it before walking to the field.
ripeGrass=false
tick()
assert(queued.target==nearPlant and m.phase=="travel")
local walking=m.pending.token
tick(6)
assert(m.pending.token==walking and queued.target==nearPlant,
    "a new farm deadline cannot cancel an already issued trip to the first plant")
print("PASS native approach finishes before another plant can claim the actor")

-- The live run tended four carrots on each of two adjacent tiles. Moving
-- to the fifth carrot must keep the first four native results and run ID.
events={}
local function record(event,task,reason) events[#events+1]={e=event,id=task.id,reason=reason,run=task.run,n=task.confirmed} end
m=Machine.new(GetTime,record)
brain.machine,brain.flight,queued=m,nil,nil
actorPos=home
local first,second={},{}
for i=1,4 do
    first[i],second[i]=plant(100+i),plant(200+i)
    second[i].GetPosition=function() return other end
end
function TheWorld.Map:GetEntitiesOnTileAtPoint(x) return x>=2 and second or first end
ripeGrass=false
tick()
local run=m.current.run
for i=1,4 do assert(queued.target==first[i]); resolved(); tick() end
assert(queued.target==second[1] and m.current.run==run and m.current.confirmed==4)
local state=m:Save()
assert(state.current.binding.round=="0,0" and state.current.binding.site=="1,0")
assert(state.current.estimateKey:match("/field/0,0$"))
m=Machine.new(GetTime,record,state)
brain.machine,brain.flight,queued=m,nil,nil
tick()
assert(m.current.run==run and m.current.confirmed==4 and queued.target==second[1])
for i=1,3 do assert(queued.target==second[i]); resolved(); tick() end
-- Water is missing only on the first tile. Unrelated clear soil and the
-- newly tended fourth carrot on the second tile cannot certify completion.
units=0
local dry=true
world.farming_manager.IsSoilMoistAtPoint=function(_,x) return x>=2 or not dry end
assert(queued.target==second[4]); ripeGrass=true; resolved();tick()
assert(m.paused.farm and m.paused.farm.run==run and m.paused.farm.confirmed==8)
assert(count("farm","selected")==1 and count("farm","retired")==0 and count("farm","completed")==0)
dry=false
local manure=0
world.farming_manager.GetTileNutrients=function(_,x) return 100,100,x==0 and manure or 100 end
local rot=plant(304);rot.HasTag=function(_,tag) return tag=="farm_plant" or tag=="farm_plant_killjoy" end
table.insert(first,rot)
-- The plot is waiting for its inputs: ripe crops elsewhere at home are
-- picked meanwhile, and the field keeps its paused checkpoint.
assert(queued and queued.target==grass,"a waiting plot does not hold back a ripe harvest elsewhere")
assert(m.paused.farm and m.paused.farm.run==run and count("farm","retired")==0)
ripeGrass,storeWhileWaiting=false,true;resolved();tick()
assert(h.farmStatus=="blocked" and m.paused.farm and count("farm","completed")==0,"rotten crop has no usable shovel")
table.remove(first)
assert(not queued);danger="cold";tick()
assert(count("farm","completed")==0 and m.paused.farm,"danger must not certify field completion")
danger=nil;tick()
assert(count("farm","selected")==1 and count("farm","retired")==0 and count("farm","completed")==1,
    "a nutrient shortage alone must release the round for other work")
manure=100
for _,row in ipairs(events) do
    if row.id=="farm" and row.e=="completed" then assert(row.run==run and row.n==8) end
end
ripeGrass,storeWhileWaiting=false,false
print("PASS eight confirmed native actions on one connected field through reload, water, fertilizer, rotten crop and danger")

-- An undisturbed round supplies exactly one elapsed-time learning sample.
local learned={}
function world.wicker_experience:RecordMetric(key,metric,value)
    if metric=="seconds" then learned[#learned+1]={key=key,seconds=value} end
end
m=Machine.new(GetTime,function(event,task,reason,at)
    if task.id=="farm" then history.Task(world.wicker_experience,event,task,reason,at) end
end)
brain.machine,brain.flight,queued=m,nil,nil
for i=1,4 do first[i].tend=true;second[i].tend=true end
tick()
local key=m.current.estimateKey
for i=1,8 do assert(queued.id=="INTERACT_WITH"); ripeGrass=i==8; resolved();tick() end
assert(key:match("/field/0,0$") and #learned==1 and learned[1].key==key and math.abs(learned[1].seconds-8)<.001)
print("PASS one measured duration for an uninterrupted eight-action field round")

-- An animal appears before a pending native farm step settles. A teammate
-- completes that plant during evasion. Resume from the same plot checkpoint.
brain:StopMovement()
m=Machine.new(GetTime,record)
brain.machine,queued=m,nil
ripeGrass=false
first[1].tend=true; first[2].tend=true; first[3].tend=true
package.loaded.wicker_survival.RaidLight=no
package.loaded.wicker_retreat.PondEscape=function() return submit(nil,"RETREAT_POND") end
tick()
assert(queued.target==first[1]);resolved();tick()
local original=m.current.run
assert(queued.target==first[2] and m.current.confirmed==1)
danger="pond_animals"; tick()
assert(m.current.id=="survive_pond_animals" and queued.id=="RETREAT_POND")
assert(m.paused.farm.run==original and m.paused.farm.confirmed==1)
first[2].tend=false
resolved();danger=nil;tick()
assert(m.current.id=="farm" and m.current.run==original and queued.target==first[3] and m.current.confirmed==1)
print("PASS active errand interrupted for pond animals, retreat dispatched, teammate work reobserved and original farm round resumed")

-- The next safe frog-pond phase is 45s away. A dry field still has an
-- immediately actionable native tending step; keep that step executable.
dry=true;units=0;actorPos=home
for i=1,4 do
    first[i].tend=i==1;second[i].tend=false
    first[i].components.growable.targettime=time+180
    second[i].components.growable.targettime=time+180
end
TUNING.SEG_TIME=30
actor.GetPhysicsRadius=function()return .5 end
local pond={GUID=455,prefab="pond",IsValid=yes,HasTag=function(_,tag)return tag=="watersource" or tag=="pond" end,
    GetPosition=function()return Vector3(30,0,0) end,GetPhysicsRadius=function()return 1.9 end,
    components={watersource={available=true},childspawner={childname="frog",maxchildren=3,childreninside=1,spawning=true,timetonextspawn=0}}}
TheWorld.net={components={clock={
    GetTimeUntilPhase=function(_,phase)return phase=="night" and 180 or phase=="dusk" and 45 or 300 end,
    OnSave=function()return {segs={day=9,dusk=3,night=4}} end}}}
TheWorld.state.isday,TheWorld.state.isdusk=true,false
h.nearby={pond}
TheSim.FindEntities=function(_,x,y,z,r,must,omit,any)
    if pond:GetPosition():DistSq(Vector3(x,0,z))>r*r then return {} end
    if must and must[1]=="watersource" then return {pond} end
    for _,tag in ipairs(any or {}) do if tag=="pond" then return {pond} end end
    return {}
end
local nextPlant=Farm.Observe(h,home,{})
assert(nextPlant and nextPlant.action=="tend" and nextPlant.entity==first[1],
    "waiting for the actual pond window does not outrank available tending")
assert(h.nextCropDeadline<=time+15,"schedule a fresh pond and stage check alongside other work")
first[1].tend=false
assert(not Farm.Observe(h,home,{}),"defer only currently unavailable irrigation so the brain can assign other chores")
units=2
assert(Farm.Observe(h,home,{}).action=="water","water now when a teammate supplies a filled can before dusk")
units=0;TheWorld.state.isday,TheWorld.state.isdusk=false,true;pond.components.childspawner.spawning=false
assert(Farm.Observe(h,home,{}).action=="water","a confirmed quiet pond makes the same dry plot actionable")
print("PASS deferred pond refill yields to same-field tending and other chores, wakes on full can and actual safe period")

-- A route to the spring has already been accepted. At the bank a new
-- round-trip estimate is unavailable and a rotten watermelon can be dug.
do
    local Water=require("wicker_farm_water")
    local supplies,subject,focus=Water.Supplies,h.farmSubject,h.farmFocus
    local bank=Vector3(40,0,0)
    local spring={prefab="hermithotspring",IsValid=yes,GetPosition=function() return bank end,
        HasTag=function(_,tag) return tag=="watersource" end,components={watersource={available=true}}}
    actorPos=bank
    h.farmSubject,h.farmFocus="0,0","0,0"
    local lookups=0
    Water.Supplies=function() lookups=lookups+1;return {water=0,can=true} end
    ACTIONS.DIG={id="DIG"}
    rot.prefab="farm_plant_watermelon"
    rot.components.workable={CanBeWorked=yes,GetWorkAction=function() return ACTIONS.DIG end}
    table.insert(first,rot)
    local function observe() return Farm.Observe(h,home,{shovel=1}) end
    assert(observe().action=="clean","a shovel and the new rotten crop are actionable")
    lookups=0
    h.waterGoal={home=home,tile=home,spring=spring,needed=function()return dry end}
    h.waterOutbound={tile=home,can=can,source=spring}
    local fill=observe()
    assert(fill.action=="water" and fill.waterTrip and fill.continuing and fill.tile==home and lookups==0)
    units,h.waterOutbound,h.waterReturn=40,nil,{item=can,pond=spring,tile=home}
    spring.components.watersource.available=false
    assert(observe().waterTrip and lookups==0,"once filled, the return does not require a second refill")
    dry=false
    assert(observe().action=="clean" and not h.waterGoal and not h.waterReturn,"release the trip when the soil is wet")
    Water.Supplies,h.farmSubject,h.farmFocus=supplies,subject,focus
    units,dry,actorPos=0,true,home
    table.remove(first)
    print("PASS spring waypoint, fill and return precede digging rotten watermelon during a route search")
end

-- Beds separated by a single-tile walkway belong to the local visit. A far
-- crop about to change stage, and a lucrative unrelated chore, cannot steal
-- the next native pick from this field. A chain of beds stays bounded.
local centers={}; local contents={}
for _,x in ipairs({0,8,16,24}) do centers[#centers+1]=Vector3(x,0,0); contents[x]={} end
function TheWorld.Map:GetTile(x,z) return z==0 and contents[x*4] and WORLD_TILES.FARMING_SOIL or 0 end
function TheWorld.Map:GetEntitiesOnTileAtPoint(x) return contents[math.floor((x+2)/4)*4] or {} end
h.farmTiles,h.farmFocus,h.farmSubject=centers,"0,0","0,0"
actorPos=Vector3(8,0,0)
world.farming_manager.IsSoilMoistAtPoint=yes
world.farming_manager.GetTileNutrients=function()return 100,100,100 end
local room=true
h.canReceive=function()return room end
local function ripe(id,x)
    local v=plant(id)
    v.plant_def.product="carrot"
    v.plant_def.seed="carrot_seeds"
    v.GetPosition=function()return Vector3(x,0,0) end
    v.components.pickable={CanBePicked=yes,caninteractwith=true}
    v.HasTag=function(_,tag)return tag=="farm_plant" or tag=="pickable" end
    contents[math.floor((x+2)/4)*4][#contents[math.floor((x+2)/4)*4]+1]=v
    return v
end
local firstRipe=ripe(410,8.9)
local nearestRipe=ripe(411,8.1)
local remoteDeadline=plant(412)
remoteDeadline.GetPosition=function()return centers[4] end
remoteDeadline.components.growable.targettime=time+1
contents[24]={remoteDeadline}
local f=offer()
assert(f.continuing and f.entity==nearestRipe and f.action=="harvest" and f.round=="0,0" and f.plot=="2,0")
-- The existing decision rank must preserve an active field above an
-- ordinary high-scoring tier-2 chore, and still allow immediate survival.
local snapshot={home=home,field=f,pen=true,speed=6,homeDistance=0,foodSeconds=400}
local rank=require("wicker_decision").Rank
local offered=rank(snapshot,"farm")
assert(offered[1].id=="farm" and offered[2].id=="close_pen" and offered[2].score>offered[1].score)
do
    local function offers(id)
        for _,row in ipairs(rank(snapshot,"farm")) do
            if row.id==id then return true end
        end
        return false
    end
    snapshot.field={action="sow",distance=2,urgency=76,continuing=true}
    snapshot.bulbExpedition={tripActive=true,lighting=true,seconds=4,stage="equip_lamp"}
    assert(offers("bulb_expedition") and not offers("farm"),"the hoe must not interrupt a lighting trip")
    snapshot.bulbExpedition.stage="survey"
    assert(not offers("farm"))
    snapshot.danger="cold"
    assert(rank(snapshot,"bulb_expedition")[1].id=="survive_cold")
    snapshot.danger=nil
    snapshot.field=f
    assert(offers("farm"),"still allow harvesting")
    snapshot.field={action="sow",distance=2}
    snapshot.bulbExpedition=nil
    assert(offers("farm"),"resume after the trip")
    snapshot.field=f
end
snapshot.danger="cold"
assert(rank(snapshot,"farm")[1].id=="survive_cold")
local captured,claimed
local baseAction=h.action
h.action=function(_,target,id,_,needed,settled,label)
    assert(target==nearestRipe and id==ACTIONS.PICK and needed() and label=="HARVEST_FIELD_CROP")
    captured={ready=needed,settled=settled};return true
end
package.loaded.wicker_giant_harvest.FieldPicked=function(_,def,item,plot)
    assert(def.product=="carrot" and plot=="2,0"); claimed=item
end
assert(Farm.Work(h,home,f))
local nativeLoot={prefab="carrot_seeds"}
assert(not captured.settled({wickerDropped={nativeLoot}}) and not claimed,"an interrupted PICK has no claim")
assert(captured.settled({wickerPicked=true,wickerDropped={nativeLoot}}) and claimed==nativeLoot)
nearestRipe.components.pickable.CanBePicked=no
assert(not captured.ready() and offer().entity==firstRipe)
room=false
h.storagePlan=function()return nil end
assert(not offer() and h.farmStatus=="blocked","a full pack cannot certify completion or drift to the far deadline")
h.storagePlan=function()return {entity=grass,makesRoom=true} end
assert(offer().action=="unload" and offer().continuing)
room=true;contents[8]={}
assert(offer().entity==remoteDeadline and not offer().continuing and h.farmStatus=="clear")
-- A blocked round (a teammate holds the plant it must tend) keeps its field
-- against routine care elsewhere, but never against a ripe crop.
local held=plant(420);held.GetPosition=function()return centers[1] end
contents[0]={held}
local baseAvailable=h.available
h.available=function(_,v)return v~=held end
local farTend=plant(421);farTend.GetPosition=function()return centers[4] end
contents[24]={farTend}
assert(not offer() and h.farmStatus=="blocked","routine care elsewhere waits for the blocked round")
contents[24]={}
local farRipe=ripe(422,24)
local f2=offer()
assert(f2 and f2.entity==farRipe and f2.action=="harvest" and not f2.continuing,"ripe crops elsewhere never wait on a blocked round")
h.available,contents[0],contents[24]=baseAvailable,{},{remoteDeadline}
print("PASS one-tile paths, bounded farm visit, nearest ripe plant, confirmed field loot and full-pack unloading")

-- Dispatch a normal book order while an unrelated harvest is active. An order
-- waiting for its supplies owns the actor until it finishes or is withdrawn.
brain:StopMovement()
h.action=baseAction
local mayWork
local order={kind="till",id=742}
local nativeObserve=h.observe
function h:observe(...)
    local result=nativeObserve(self,...)
    result.field=nil
    return result
end
world.wicker_survivor.playerOrder=nil
ripeGrass=true
actor.components.health.GetPercentWithPenalty=function()return 1 end
package.loaded.wicker_player_orders={Work=function()
    if mayWork then return submit(nil,"TILL") end
    return false,"assigned field has no usable hoe",2,"order_inputs"
end}
m=Machine.new(GetTime,record)
brain.machine,queued=m,nil
tick()
assert(queued and queued.target==grass and m:Chore()==m.current)
local picking=m.current.run
world.wicker_survivor.playerOrder=order
brain.orderChanged=true
tick()
assert(not queued and m.paused.player_order and m:Chore().run==picking)
tick(3)
assert(not queued and m:Chore().run==picking,"a waiting Guide order must not release the interrupted harvest")
mayWork=true; tick(3)
assert(queued.id=="TILL" and m.current.id=="player_order")
resolved()
world.wicker_survivor.playerOrder=nil
tick()
assert(queued.target==grass and m.current.run==picking)
print("PASS held Guide interrupts a normal action, waits for tools, performs tilling and releases the original harvest")

-- A step that fails is deferred. The held chore then no longer keeps other
-- work waiting until its retry is due.
local deposited=false
storeWhileWaiting=true
local baseDeposit=h.deposit
function h:deposit() deposited=true; return false,"stores are full",8,"storage" end
brain.approaches.Blocked=noop
m:Result(queued.token,false,"pick blocked"); queued=nil; tick()
local failedHarvest=m.paused.harvest
assert(failedHarvest and failedHarvest.chore,"the failed harvest keeps its checkpoint")
if m:Available("harvest",nil) then tick() end
assert(deposited,"a deferred chore does not hold the worker")
h.deposit,storeWhileWaiting=baseDeposit,false
print("PASS a failed, deferred chore releases the worker until its retry")
