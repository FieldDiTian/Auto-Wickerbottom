-- Lua 5.1, from the repository root. The game doubles only settle inputs that
-- came through the native action picker and playercontroller entry points.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local function yes() return true end
local function no() return false end
local function noop() end
AllRecipes={}  -- This isolated kitchen has no craftable tools.
function GetValidRecipe(id) return AllRecipes[id] end
EQUIPSLOTS={HANDS="hands",HEAD="head",BODY="body"}
function Class(init)
    local cls={}; cls.__index=cls
    return setmetatable(cls,{__call=function(_,...) local v=setmetatable({},cls); init(v,...); return v end})
end
function Vector3(x,y,z)
    return {x=x,y=y,z=z,Get=function(p) return p.x,0,p.z end,
        DistSq=function(p,q) return (p.x-q.x)^2+(p.z-q.z)^2 end,
        Dist=function(p,q) return math.sqrt(p:DistSq(q)) end}
end
local t=0
function GetTime() return t end
function GetTick() return math.floor(GetTime()/FRAMES+.5) end
TUNING.TOTAL_DAY_TIME,TUNING.HOUND_TARGET_DIST,TUNING.SEG_TIME=480,20,30
TUNING.DAY_SEGS_DEFAULT,TUNING.DUSK_SEGS_DEFAULT,TUNING.NIGHT_SEGS_DEFAULT=10,4,2
TheWorld={state={cycles=0,time=0,timeinphase=0,phase="day",isday=true,season="autumn"},HasTag=no,components={},
    Map={IsPassableAtPoint=yes,IsPointNearHole=no},Pathfinder={IsClear=yes}}
ACTIONS={}
for _,id in ipairs({"RUMMAGE","EAT","COOK","HARVEST","WALKTO"}) do ACTIONS[id]={id=id} end
function BufferedAction(actor,target,action,item,point)
    local a={doer=actor,target=target,action=action,invobject=item,succ={},fail={}}
    function a:GetActionPoint() return point end
    function a:AddSuccessAction(fn) self.succ[#self.succ+1]=fn end
    function a:AddFailAction(fn) self.fail[#self.fail+1]=fn end
    function a:IsValid() return (not target or target:IsValid()) and (not self.validfn or self.validfn(self)) end
    return a
end
local function selectAction(options,wanted)
    for _,a in ipairs(options) do if a.action==wanted then return a end end
end
-- These empty systems cannot propose work in a kitchen without fields,
-- livestock, traders, books or wild resources.
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
package.loaded.wicker_farm={Attach=noop,Observe=noop}
package.loaded.wicker_trade={Observe=noop,Remember=noop}
package.loaded.wicker_books={Observe=noop}
package.loaded.wicker_resources={Stock={},Observe=noop,Withdrawal=noop,Remember=noop}
local h=f.setup(12)
local actor,pot,chest=h.actor,h.nearby[1],h.chest
local hound=f.entity("hound")
local world=TheWorld.components
world.wicker_experience=require("components/wicker_experience")(TheWorld)
world.wicker_survivor=require("components/wicker_survivor")(TheWorld)
world.wicker_survivor.actor=actor
world.wicker_hearth={reserves={},targets={},WatchStructure=noop}
local home=Vector3(0,0,0)
local visible={pot,chest}
Ents={}
local function located(v,x,z)
    v.pos=Vector3(x,0,z)
    function v:GetPosition() return self.pos end
    v.Transform={GetWorldPosition=function() return v.pos:Get() end}
    Ents[v.GUID]=v
end
located(actor,0,0); located(pot,1,0); located(chest,4,0); located(hound,-2,0)
function actor:GetDistanceSqToInst(v) return self.pos:DistSq(v:GetPosition()) end
function actor:IsNear(v,d) return self:GetDistanceSqToInst(v)<=d*d end
function actor:GetBufferedAction() return self.buffered end
function actor:ClearBufferedAction() self.buffered=nil end
actor.sg={HasStateTag=no}
FRAMES=1/30
local wake,containerTimer,opening
function actor:DoTaskInTime(dt,fn)
    if opening or dt~=FRAMES then
        assert(dt>=2 and dt<=3 and not containerTimer,"one 2-3 second pause per opening")
        local timer={seconds=dt,callback=fn}
        function timer:Cancel() if containerTimer==self then containerTimer=nil end end
        containerTimer=timer
        return timer
    end
    assert(not wake)
    wake=fn
    return {}
end
TheSim={GetLightAtPoint=function() return 1 end}
function TheSim:FindEntities(x,y,z,radius,tags)
    local found={}
    for _,v in ipairs(visible) do
        if v:IsValid() and (not tags or v:HasTag(tags[1])) and v.pos:DistSq(Vector3(x,y,z))<=radius^2 then found[#found+1]=v end
    end
    return found
end
local c=actor.components
c.eater.CanEat=c.eater.PrefersToEat
c.eater.hungerabsorption=1
c.temperature={GetCurrent=function() return 25 end,IsFreezing=no,IsOverheating=no}
c.moisture={GetMoisture=function() return 0 end}
c.health.IsDead=no; c.health.currenthealth=100; c.sanity.current=100
c.sanity.GetMaxWithPenalty=function() return 100 end
c.sanity.IsLunacyMode=no
c.combat={IsAlly=no}
c.playercontroller={IsEnabled=yes,IsBusy=no,DoAction=function(_,a) actor.buffered=a end}
c.locomotor.GetRunSpeed=function() return 6 end
c.locomotor.Stop,c.locomotor.Clear=noop,noop
local inventory=c.inventory
inventory.equipslots,inventory.itemslots={},inventory.slots
function inventory:ForEachItem(fn) for _,v in pairs(self.slots) do fn(v) end end
function inventory:FindItems(fn) local a={}; self:ForEachItem(function(v) if fn(v) then a[#a+1]=v end end); return a end
function inventory:FindItem(fn) return self:FindItems(fn)[1] end
c.playeractionpicker={
    GetSceneActions=function(_,target) return {BufferedAction(actor,target,ACTIONS.RUMMAGE)} end,
    GetInventoryActions=function(_,item) return {BufferedAction(actor,nil,ACTIONS.EAT,item)} end,
}
for _,v in ipairs({chest,pot}) do
    local box=v.components.container
    function box:IsOpenedBy() return self.opened end
    function box:Close() self.opened=false end
end
f.recipe("ordinary",function(_,names) return names.ingredient==4 end,80)
local ice=chest.components.container
-- Native containers push itemget/itemlose when a slot changes; these mocks
-- do not. Emit the same stock-change signal the resident listens for.
local Perception=require("robot/perception")
for _,box in ipairs({ice,inventory}) do
    local put=box.put
    box.put=function(self,...) Perception.Bump() return put(self,...) end
end
ice:put(f.ingredient("ingredient",4,.4))
-- DST delivers equip to all subscribers, including light observation.
local listen=actor.ListenForEvent
function actor:ListenForEvent(name,fn,source)
    local prev=self[name]
    if name=="equip" and prev then
        return listen(self,name,function(inst,data) prev(inst,data);fn(inst,data) end,source)
    end
    return listen(self,name,fn,source)
end
local brain=require("wicker_brain").new(actor,home,selectAction)
do
    local coat={prefab="armorgrass",components={}}
    actor:equip({item=coat,eslot=EQUIPSLOTS.BODY})
    assert(coat._wickerEquippedAt==GetTime(),"combat gear shares the native equip receipt")
end
local function tick(dt)
    t=t+(dt or 1)
    TheWorld.state.time=t/TUNING.TOTAL_DAY_TIME
    brain:Tick()
end
local function settle(holdOpen)
    local a=assert(actor.buffered,"expected a native action")
    assert(a:IsValid(),"settling a stale action")
    actor.buffered=nil
    if a.action==ACTIONS.WALKTO then actor.pos=a:GetActionPoint()
    elseif a.action==ACTIONS.RUMMAGE then
        actor.pos=a.target:GetPosition()
        a.target.components.container.opened=true
    elseif a.action==ACTIONS.EAT then
        local slot=assert(inventory:GetItemSlot(a.invobject))
        c.hunger.current=c.hunger.current+a.invobject.components.edible:GetHunger(actor)
        actor:oneat({food=a.invobject,feeder=actor})
        inventory.slots[slot]=nil
    else error("unexpected action "..a.action.id) end
    opening=a.action==ACTIONS.RUMMAGE
    for _,fn in ipairs(a.succ) do fn() end
    opening=nil
    if a.action==ACTIONS.RUMMAGE and not holdOpen then
        local timer=assert(containerTimer)
        t=t+timer.seconds
        TheWorld.state.time=t/TUNING.TOTAL_DAY_TIME
        timer:Cancel()
        timer.callback()
    end
end
if ...=="fixture" then
    return {actor=actor,pot=pot,chest=chest,brain=brain,tick=tick,settle=settle,ingredient=f.ingredient,home=home}
end
-- A preempted task, a budget yield, then another choice before any native step.
-- Insert the incumbent at selection so observation cannot retire the test job.
local machine,dispatch=brain.machine,require("wicker_worker_dispatch")
local consider,run=machine.Consider,dispatch.Run
function machine:Consider(option,snapshot)
    assert(option.id=="self_meal" and not self.current)
    self.Consider=nil
    consider(self,{id="prepare_survival",tier=3,priority=5,reason="return light"},snapshot)
    consider(self,option,snapshot)
end
function dispatch.Run(_,option)
    assert(option.id=="self_meal" and machine.choice)
    dispatch.Run=run
    return "continue"
end
tick()
assert(not actor.buffered and not machine.pending and machine.current.confirmed==0)
machine:Consider({id="prepare_survival",tier=3,priority=5,reason="return light"},machine.current.start)
machine:Park("no supply",1,nil,nil,machine.current.start)
assert(machine.current.id=="self_meal" and not machine.choice)
tick()
local interrupted=assert(actor.buffered)
assert(interrupted.action==ACTIONS.RUMMAGE and interrupted.target==chest and brain.machine.current.id=="self_meal")
tick(.1)
assert(brain.machine.phase=="travel","an action queued by locomotion has not reached its target")
settle(true)
local staleTimer=assert(containerTimer)
assert(staleTimer.seconds>=2 and staleTimer.seconds<=3,"ingredient transfers keep the visible rummage delay")
tick(FRAMES/2)
assert(ice:IsOpenedBy(actor) and not inventory:Has("ingredient",1) and containerTimer==staleTimer)
hound._combat=true; hound.components.combat={target=actor}
visible[#visible+1]=hound
actor:attacked({attacker=hound})
tick()
local escape=assert(actor.buffered)
assert(escape.wickerRetreat and escape.action==ACTIONS.WALKTO and brain.machine.current.id=="survive_pursuit")
assert(escape:GetActionPoint():Dist(hound.pos)>actor.pos:Dist(hound.pos))
assert(interrupted.wickerCancelled and not interrupted:IsValid())
assert(not containerTimer and not ice:IsOpenedBy(actor),"danger closes the box without moving anything")
staleTimer.callback()
assert(not inventory:Has("ingredient",1),"cancelled opening must not commit the old transfer")
-- Both changes occur while the actor is fleeing. Even a late animation
-- callback must not debit the chest or settle an unrelated action.
ice.slots={}
pot.components.container.busy=true
for _,fn in ipairs(interrupted.succ) do fn() end
assert(not inventory:Has("ingredient",1) and brain.machine.pending.ok==nil)
settle()
visible={pot,chest}
hound.valid=false
assert(wake,"retreat completion must wake the brain on the next game frame")
local scheduled=wake
wake=nil
t=t+FRAMES
TheWorld.state.time=t/TUNING.TOTAL_DAY_TIME
scheduled()
assert(not actor.buffered and brain.machine:WaitingFor().self_meal=="no free crock pot")
assert(brain.machine.paused.self_meal.wait.signal=="meal_shortage")
local meals=require("wicker_meals")
local before=meals.Inputs(brain.house)
local wood=f.entity("log")
wood.components.inventoryitem={}
inventory:put(wood)
assert(meals.Inputs(brain.house)==before,"carrying firewood alone cannot make a blocked meal feasible")
local fruit=f.ingredient("berries",1,.7)
ice:put(fruit)
do
    local after,plan=meals.Inputs(brain.house),brain.house.resourcePlanFacts
    brain.house.resourcePlanFacts={pending={id="craft"},claims={held={berries=1},byID={craft={units={berries=1}}}}}
    assert(meals.Inputs(brain.house)==after,"temporarily claiming a cooking ingredient does not wake the kitchen")
    brain.house.resourcePlanFacts=plan
end
assert(meals.Inputs(brain.house)~=before,"new ingredients wake the kitchen")
ice.slots={}
Perception.Bump()
-- No game minute passes. The stock signature alone must wake the parked meal.
local dish=f.ingredient("ordinary",1,.7)
dish.preparedfood=true
dish.components.edible={GetHunger=function() return 80 end,GetHealth=function() return 0 end,GetSanity=function() return 0 end}
ice:put(dish)
tick(.1)
assert(actor.buffered and actor.buffered.target==chest)
settle(); tick()
assert(actor.buffered and actor.buffered.action==ACTIONS.EAT and actor.buffered.invobject==dish)
settle(); tick()
assert(c.hunger.current==92 and not inventory:Has("ordinary",1))
local interruptedCount,completed,transferred=0,0,0
for _,e in ipairs(world.wicker_survivor.history) do
    if e.task=="self_meal" and e.event=="interrupted" then
        assert(e.reason=="pursuit","rechecking a safe waiting spot must not interrupt eating")
        interruptedCount=interruptedCount+1
    end
    if e.event=="resumed" or e.event=="waiting" then assert(e.action==nil,"stale action in task log") end
    if e.task=="self_meal" and e.event=="completed" then completed=completed+1 end
    if e.task=="self_meal" and e.action=="WITHDRAW_ordinary" then transferred=transferred+1 end
end
assert(interruptedCount==1 and completed==1 and transferred==1)
assert(not pot.components.stewer.product and pot.components.container:IsEmpty())
print("PASS Brain:Tick near starvation, interrupted withdrawal, native retreat, taken stock, blocked pot, early wake and one confirmed meal")

-- A fridge can be farther from the hearth than the field-snack cutoff.
do
    local route=dispatch.Get("self_meal").run
    meals.UseHomeMenu=no
    meals.Work=function() return "kitchen" end
    require("wicker_rations").EatCarried=yes
    require("wicker_roasting").Work=no
    local job={intent="hunger",stat="hunger",pots={{pot=pot}},total={ice=3}}
    local state={home=home,homeDistance=16,need="hunger"}
    brain.house.cookJob=job
    assert(route(brain.house,{},state)=="kitchen","resume a batch at the second fridge")
    state.foodUrgent=true
    c.hunger.current=.35*c.hunger.max
    assert(route(brain.house,{},state)=="kitchen","urgent hunger still allows finishing the active meal")
    c.hunger.current=.15*c.hunger.max
    assert(route(brain.house,{},state)==true,"critical hunger permits an immediate bite")
    c.hunger.current=.65*c.hunger.max
    state.foodUrgent=nil
    state.holdShelter=true
    assert(route(brain.house,{},state)==true,"eat without leaving shelter")
    job.fetched={ice=true}
    local acted,why,wait=route(brain.house,{},state)
    assert(not acted and wait>0,"wait under cover with the ingredients")
    c.hunger.current=.15*c.hunger.max
    assert(route(brain.house,{},state)==true,"eat in shelter before starvation")
    c.hunger.current=.65*c.hunger.max
    job.pots[1].done=true
    assert(route(brain.house,{},state)==true,"a pot receipt no longer ties up the ingredients")
    job.pots[1].done=nil
    state.holdShelter=nil
    state.homeDistance=60
    assert(route(brain.house,{},state)==true,"eat away from home")
    state.homeDistance=16
    brain.house.cookJob=nil
    assert(route(brain.house,{},state)==true,"no batch pending")
end
