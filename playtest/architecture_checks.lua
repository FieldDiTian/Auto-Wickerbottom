-- Cross-module contracts exercised by run_unit.sh.
local f=assert(loadfile("playtest/unit/meals_state.lua"))("fixture")
local passed,failed=0,0
local function check(name,fn)
    local ok,err=pcall(fn)
    if ok then passed=passed+1; print("PASS "..name)
    else failed=failed+1; print("FAIL "..name.." | "..tostring(err)) end
end
local function eq(got,want)
    assert(got==want,"expected "..tostring(want)..", got "..tostring(got))
end
local function noop() end
local function no() return false end
local function yes() return true end
local now=0
GetTime=function() return now end
TUNING.TOTAL_DAY_TIME=480
TheNet={IsDedicatedOfflineCluster=yes}
TheWorld={state={time=0,cycles=1,season="autumn",phase="day"},components={}}
local world=TheWorld.components
local Orders=require("wicker_player_orders")
local Storage=require("wicker_storage")
local Job=require("wicker_cook_job")
local Machine=require("wicker_task_state")
local Learning=require("robot/learning")
local Decision=require("wicker_decision")

check("a real order fetches from the salt box first at equal freshness",function()
    local h=f.setup(100)
    local o={id=10,user="test",kind="cook",dishes={"ordinary"}}
    world.wicker_survivor={actor=h.actor,playerOrder=o,preferredDishes={"other"}}
    f.recipe("ordinary",function(_,n) return n.fruit==4 end,25)
    local salt=f.setup(100).chest
    salt.prefab="saltbox"
    salt.components.container:put(f.ingredient("fruit",4,.7))
    h.chest.components.container:put(f.ingredient("fruit",4,.7))
    local each=h.eachStock
    function h:eachStock(visit)
        each(self,visit)
        for _,v in pairs(salt.components.container.slots) do visit(v,false) end
    end
    eq(Orders.Work(h,{home={}},o),true)
    eq(h.lastTarget.prefab,"saltbox")
    eq(salt.components.container:IsEmpty(),true)
end)

check("cancelled cook releases stock before the next chore",function()
    local h=f.setup(100)
    local inv=h.actor.components.inventory
    inv.equipslots={}
    local o={id=1,user="test",kind="cook",dishes={"ordinary"}}
    local owner={actor=h.actor,playerOrder=o,preferredDishes={"other"}}
    world.wicker_survivor=owner
    h.actor.PushEvent=noop
    h.chest.components.container:put(f.ingredient("fruit",4,.7))
    f.recipe("ordinary",function(_,n) return n.fruit==4 end,25)
    eq(Orders.Work(h,{home={}},o),true) -- actual first withdrawal
    eq(inv:Has("fruit",4),true)
    eq(Job.Planned(h).fruit,4)
    eq(Storage.PackSurplus(h,"fruit"),0)
    eq(Orders.Control("cancel"),true)
    eq(Orders.Work(h,{home={}},o),"completed")
    eq(owner.playerOrder,nil)
    local surplus=Storage.PackSurplus(h,"fruit")
    print("  cancelled order, held=4 planned="..(Job.Planned(h).fruit or 0).." storable="..surplus)
    eq(surplus,4)
end)

check("fetch observes the same 60-second perish cutoff as the pantry",function()
    local h=f.setup(100)
    local o={id=2,user="test",kind="cook",dishes={"ordinary"}}
    world.wicker_survivor={actor=h.actor,playerOrder=o,preferredDishes={"other"}}
    f.recipe("ordinary",function(_,n) return n.fruit==4 end,25)
    local old,fresh=f.ingredient("fruit",4,.05),f.ingredient("fruit",4,.90)
    old.components.perishable.perishremainingtime=10
    h.chest.components.container:put(old)
    h.chest.components.container:put(fresh)
    local rows,left=require("wicker_cook_solver").Pantry(h)
    eq(left.fruit,4);eq(rows.fruit.sample,fresh)
    eq(Orders.Work(h,{home={}},o),true)
    local fetched=h.actor.components.inventory:GetItemInSlot(1)
    eq(fetched.components.perishable.perishremainingtime,400)
end)

check("59s rejected, 60s and 61s eligible with the older eligible stack first",function()
    local h=f.setup(100)
    local o={id=3,user="test",kind="cook",dishes={"ordinary"}}
    world.wicker_survivor={actor=h.actor,playerOrder=o,preferredDishes={"other"}}
    local stacks={}
    for _,ttl in ipairs({59,61,60}) do
        local v=f.ingredient("fruit",4,ttl/400)
        v.components.perishable.perishremainingtime=ttl
        h.chest.components.container:put(v)
        stacks[ttl]=v
    end
    local rows,left=require("wicker_cook_solver").Pantry(h)
    eq(left.fruit,8);eq(rows.fruit.sample,stacks[60])
    assert(Orders.Work(h,{home={}},o))
    eq(h.actor.components.inventory:GetItemInSlot(1),stacks[60])
end)
for _,event in ipairs({"expires","locked","taken","reserved","cancelled"}) do
    check("delayed transfer rechecks "..event,function()
        local h=f.setup(100)
        local o={id=4,user="test",kind="cook",dishes={"ordinary"}}
        world.wicker_survivor={actor=h.actor,playerOrder=o,preferredDishes={"other"}}
        local v=f.ingredient("fruit",4,.8)
        h.chest.components.container:put(v)
        h.delay=true
        assert(Orders.Work(h,{home={}},o))
        if event=="expires" then v.components.perishable.perishremainingtime=59
        elseif event=="locked" then v.components.inventoryitem.islockedinslot=true
        elseif event=="taken" then v.components.inventoryitem.owner=f.entity("wilson")
        elseif event=="reserved" then h.reserves.fruit=1
        else o.cancel=true end
        assert(not h.later())
        eq(h.actor.components.inventory:Has("fruit",1),false)
    end)
end
check("the pot skips identical carried stacks below the freshness cutoff",function()
    local h=f.setup(100)
    local o={id=5,user="test",kind="cook",dishes={"ordinary"}}
    h.mealBase="kitchen/test"
    -- Use the fixture's slot transfer without persistent pot components.
    world.wicker_survivor={playerOrder=o,preferredDishes={"other"}}
    local inv=h.actor.components.inventory
    h.playerOrder=o
    local stale=f.ingredient("fruit",4,.01)
    stale.components.perishable.perishremainingtime=59
    inv:put(stale);inv:put(f.ingredient("fruit",4,.9))
    assert(Orders.Work(h,{home={}},o))
    eq(stale.count,4);eq(inv:GetItemInSlot(1),stale)
    eq(o.made,1)
end)
check("menu and pins use the same modded four-slot cooker",function()
    local h=f.setup(100)
    local registry=require("cooking").recipes
    local pot=h.nearby[1]
    pot.prefab="test_four_slot"
    registry[pot.prefab]={special={name="special",priority=3,weight=1,test=function(_,n) return n.fruit==4 end}}
    world.wicker_hearth={GetHome=function()return {x=0,z=0} end}
    world.wicker_survivor={actor=h.actor}
    local before=TheSim
    TheSim={FindEntities=function()return {pot} end}
    local recipes=require("wicker_command_recipes")
    local pins=require("wicker_dish_pins")
    local menu,types=recipes.Available()
    assert(menu.special);eq(types[2],pot.prefab)
    local four={"fruit","fruit","fruit","fruit"}
    assert(pins.Makes(four,"special",types))
    assert(pins.Validate({special=four},{"special"},types))
    pot.mastercookware=true
    menu,types=recipes.Available()
    eq(menu.special,nil);eq(#types,1)
    assert(not pins.Makes(four,"special",types))
    registry[pot.prefab]=nil
    TheSim,world.wicker_hearth=before,nil
end)

local function queueFixture()
    local actor=f.entity("wickerbottom")
    actor.components.health={IsDead=no}
    actor.PushEvent=noop
    local owner={actor=actor}
    world.wicker_survivor=owner
    return owner
end
-- Use the public admission path with the same active Guide, transferred
-- between test inventories. No worker is scheduled until submissions finish.
local guide=f.entity("wicker_command_quill")
guide._wickerGuideActive=true
guide.components.inventoryitem={GetGrandOwner=function(self) return self.owner end}
local function issue(user)
    local player=f.setup().actor
    player.userid=user
    player.components.inventory:put(guide)
    return Orders.Issue(player,guide,"battle",{})
end
check("one active order and six pending for a stable holder",function()
    local owner=queueFixture()
    for i=1,7 do eq(issue("a"),true) end
    eq(issue("a"),false)
    eq(#owner.orderQueue,6)
    eq(owner.orderQueue[1].id,2)
    eq(owner.orderQueue[2].id,3)
end)
check("holder handoff keeps the queue bounded during cleanup",function()
    local owner=queueFixture()
    assert(issue("a"))
    for i=1,9 do issue("b") end
    assert(owner.playerOrder.cancel)
    print("  old head cleaning up, new holder queued="..#owner.orderQueue)
    eq(#owner.orderQueue,Orders.QueueLimit)
end)
check("new holder orders remain FIFO while the previous head is cancelling",function()
    local owner=queueFixture()
    assert(issue("a")); assert(issue("b")); assert(issue("b"))
    eq(Orders.Work({},{},owner.playerOrder),"completed")
    eq(owner.playerOrder.id,2)
end)

check("handoff back to A retires B once and preserves new FIFO",function()
    local owner=queueFixture()
    assert(issue("a")); assert(issue("b")); assert(issue("a")); assert(issue("a"))
    eq(#owner.orderQueue,2)
    eq(Orders.Work({},{},owner.playerOrder),"completed")
    eq(owner.playerOrder.id,3)
    eq(owner.orderQueue[1].id,4)
end)
check("a legacy single successor migrates once",function()
    local q=require("wicker_order_queue")
    local owner={playerOrder={id=1,nextOrder={id=2}},orderQueue={{id=3}}}
    q.Restore(owner); q.Restore(owner)
    eq(#owner.orderQueue,2)
    eq(q.Advance(owner).id,2)
    eq(q.Advance(owner).id,3)
end)
check("movement saves intent only and never reuses a search",function()
    local move=require("wicker_move_state")
    local o={x=5,z=-9,user="issuer",logout=true,navCache={fn=noop},longRoute={walk=noop},boat={entity={}}}
    local owner={moveOrder=o}
    local old=move.Runtime(o)
    old.boat={entity={}}
    local intent=move.Intent(o)
    eq(intent.x,5);eq(intent.z,-9);eq(intent.user,"issuer");eq(intent.logout,true)
    local n=0
    for _,v in pairs(intent) do n=n+1;assert(type(v)~="table" and type(v)~="function") end
    eq(n,4)
    move.Replace(owner,intent)
    eq(next(move.Runtime(intent)),nil)
    assert(move.Runtime(o)~=old)
end)
check("ending a different order preserves reservations and pot receipts",function()
    local o={id=41,cook={}}
    local h={cookJob={intent="order",orderId=41,total={fruit=4}}}
    local receipt={}
    Job.Started(o,receipt,"ordinary")
    Job.EndOrder(h,40);assert(h.cookJob)
    Job.EndOrder(h,41);eq(h.cookJob,nil)
    eq(o.cook[receipt.orderBatch].phase,"cooking")
    Job.Harvested(o,receipt,true,1,2)
    eq(o.cook[receipt.orderBatch].phase,"carried")
end)
check("an old action callback cannot settle the replacement step",function()
    local m=Machine.new(GetTime,noop)
    m:Begin({id="farm",tier=2,priority=0},{})
    local a=m:BeginStep("PICK",nil,3)
    m:Finish("interrupted","new order",{})
    m:Begin({id="player_order",tier=4.5,priority=7},{})
    local b=m:BeginStep("TILL",nil,1)
    m:Result(a,true); eq(m.pending.ok,nil)
    m:Result(b,false);m:Result(b,true);eq(m.pending.ok,false)
end)
check("a replacement target does not inherit a retired target's stall",function()
    local m=Machine.new(GetTime,noop)
    for i=1,3 do
        m:Begin({id="harvest",tier=2,priority=0,subject=11},{})
        m:BeginStep("PICK","berrybush",4);m:Confirm(false,"blocked",{})
        now=now+1
    end
    eq(m:Available("harvest"),false)
    m:Reconcile({harvest={subject=12}},{})
    eq(m.paused.harvest,nil)
    assert(m:Available("harvest"))
end)

dofile(assert(os.getenv("DST_SCRIPTS"),"set DST_SCRIPTS").."/class.lua")
local Experience=require("components/wicker_experience")
check("loading a 0.3.5 replacement finishes cancellation once",function()
    local resident=require("components/wicker_survivor")(TheWorld)
    local a={id=1,user="a",kind="till",cancel=true,nextOrder={id=2,user="b",kind="battle"}}
    resident:OnLoad({playerOrder=a,moveOrder={x=12,z=-3,user="b",logout=true,longRoute={walk=noop}}})
    world.wicker_survivor=resident
    eq(resident.moveOrder.longRoute,nil);eq(resident.moveOrder.logout,true)
    eq(resident.playerOrder.nextOrder,nil);eq(#resident.orderQueue,1)
    eq(Orders.Work({},{},resident.playerOrder),"completed")
    eq(resident.playerOrder.id,2);eq(#resident.orderQueue,0)
end)
check("dismissal clears resident orders and checkpoints while keeping menu preferences",function()
    local resident=require("components/wicker_survivor")(TheWorld)
    resident.playerOrder={kind="till",id=42}
    resident.orderQueue={{id=43}}
    resident.moveOrder={x=0,z=0}
    resident.taskState={current={id="harvest"}}
    resident.meals={pending={}}
    resident.preferredDishes={"ordinary"}
    resident:ForgetResident()
    eq(resident.playerOrder,nil);eq(resident.orderQueue,nil)
    eq(resident.moveOrder,nil);eq(resident.taskState,nil);eq(resident.meals,nil)
    eq(resident.preferredDishes[1],"ordinary")
end)
local model=Experience(TheWorld)
world.wicker_experience=model
check("record-only mode keeps the ETA predictor at its default",function()
    model:SetLearning(false)
    model:RecordMetric("harvest","seconds",25)
    eq(model:Predict("harvest","seconds",3),3)
    model:SetLearning(true);eq(model:Predict("harvest","seconds",3),25)
    model:SetLearning(false)
end)
check("record-only mode leaves the ranking of close-scoring chores unchanged",function()
    model:SetLearning(false)
    local function best()
        local s={home={},speed=6,homeDistance=1,foodSeconds=500,
                 field={urgency=73,eta=3,x=3,z=2},plant={x=40,z=2}}
        local choices=Decision.Rank(s,nil,nil,Learning.TravelPenalty)
        Decision.Sequence(s,choices)
        return choices[1].id
    end
    local before=best()
    eq(before,"farm")
    Learning.MarkHazard(3,2,2,"attacked")
    local after=best()
    print("  learning=false before="..before.." after="..after)
    eq(after,before)
    model:SetLearning(true)
    assert(best()~=before,"enabled hazard must change the close ranking")
    model:SetLearning(false)
end)
check("seasonal failure prior only fills missing routine predictions",function()
    model:SetLearning(true)
    for i=1,2 do Learning.TaskOutcome("farm","failed") end
    eq(Learning.FailureRisk(model,"a","farm",2),0)
    Learning.TaskOutcome("farm","interrupted")
    eq(Learning.FailureRisk(model,"a","farm",2),0)
    Learning.TaskOutcome("farm","completed")
    eq(Learning.FailureRisk(model,"a","farm",2),.6)
    eq(Learning.FailureRisk(model,"a","farm",4),0)
    model:RecordMetric("a","failure",.2)
    eq(Learning.FailureRisk(model,"a","farm",2),.2)
    model:SetLearning(false)
    eq(Learning.FailureRisk(model,"a","farm",2),0)
end)

-- The real Brain:Step, kernel, ranking, sequencing and admission decide.
-- Substitute only the world-facing skill modules and intercept the first
-- admitted Machine:Consider before an action is sent to DST.
local danger
for name in ("approach land_navigation emergency_observation survival dark combat equipped_light retreat raid pond_threat rations beefalo_feed trade books book_harvest resources pig_presence bulb_expedition farm dragonpie farm_water gear_repair walking_cane season_gear housework flingomatic medicine"):gmatch("%S+") do
    package.loaded["wicker_"..name]=setmetatable({},{__index=function() return noop end})
end
package.loaded.wicker_survival.Danger=function() return danger end
package.loaded.wicker_survival.NightWindow=function() return 400,0 end
package.loaded.wicker_survival.LightSupply=function() return 100,1 end
local Brain=require("wicker_brain")
local function choose(event,mode,hp,hunger,previousHP)
    now=now+1
    danger=event
    local h=f.setup(hunger or 100)
    local a,c=h.actor,h.actor.components
    local owner={actor=a,playerOrder={kind="till",id=91}}
    if mode=="move" then owner.moveOrder={x=2,z=0}
    elseif mode=="standby" then owner.standby={x=4,z=1};owner.playerOrder=nil
    elseif mode=="auto" then owner.playerOrder=nil end
    world.wicker_survivor=owner
    c.health={currenthealth=hp,maxhealth=100,IsDead=no,GetPercentWithPenalty=function() return hp/100 end,
              GetMaxWithPenalty=function() return 100 end}
    c.temperature={GetCurrent=function() return event=="cold" and -1 or 30 end}
    c.sanity={current=100,max=100,GetPercentWithPenalty=function() return 1 end,IsLunacyMode=no}
    c.moisture={GetMoisture=function() return 0 end}
    c.inventory.ForEachItem=noop
    c.playercontroller={IsBusy=no,IsEnabled=yes}
    a.Transform={GetWorldPosition=function() return 0,0,0 end}
    a.GetBufferedAction=noop
    a.sg={HasStateTag=no}
    a.playerghost=event=="ghost"
    function h:observe() return {speed=6,homeDistance=0,foodSeconds=600,counts={}} end
    local machine=Machine.new(GetTime,noop)
    if mode=="blocked" then machine.stalls.player_order={hold=now+3} end
    local brain=setmetatable({actor=a,house=h,machine=machine,Home=noop},Brain)
    if mode=="walking" then
        machine:Begin({id="player_order",tier=4.5,priority=7,subject="quill/91",binding={site="quill/91"}},{})
        local token=machine:BeginStep("WALKTO","plot",8)
        brain.flight={token=token,action={IsValid=yes,GetActionPoint=noop}}
        brain.previousPhase=TheWorld.state.phase
        function brain:StopMovement() self.flight=nil;self.stopped=true end
    end
    if previousHP then
        brain.vitalState={last={t=now-1,health={value=previousHP,max=100,rate=0}}}
    end
    local selected,stop=nil,{}
    function machine:Consider(o) selected=o.id; error(stop) end
    local ok,err=pcall(Brain.Tick,brain)
    if not ok and err~=stop then error(err) end
    print("  "..mode.." danger="..tostring(event).." override="..tostring(brain.drives.override)
        .." selected="..tostring(selected))
    return selected,brain
end
for _,case in ipairs({
    {"fire interrupts an ordinary order","fire","order",100,"survive_fire"},
    {"moving while on fire","fire","move",100,"force_move"},
    {"a ghost cannot execute a move","ghost","move",100,"survive_ghost"},
    {"cold at 79 percent health","cold","order",79,"survive_cold"},
    {"cold at 80 percent health","cold","order",80,"player_order"},
    {"healthy pursuit during a Guide order","pursuit","order",90,"player_order"},
    {"low-health pursuit during a Guide order","pursuit","order",34,"survive_pursuit"},
    {"darkness interrupts standby","dark","standby",100,"survive_dark"},
    {"hunger without an order",nil,"auto",100,"self_meal",5},
    {"hunger during a blocked order",nil,"blocked",100,"self_meal",5},
    {"standby without danger",nil,"standby",100,"standby"},
    {"cold without orders", "cold","auto",100,"survive_cold"},
}) do
    check(case[1],function() eq(choose(case[2],case[3],case[4],case[6]),case[5]) end)
end
check("predicted death alone pauses a regular order",function()
    -- A 10-point drop over one second produces a smoothed rate of -3.5/s.
    local selected,b=choose(nil,"order",20,0,30)
    eq(b.drives.overrideReason,"health falling fast")
    eq(selected,"self_meal")
    eq(world.wicker_survivor.playerOrder.id,91)
end)
check("an active Guide walk yields to the veto and retains its checkpoint",function()
    local selected,b=choose(nil,"walking",20,0,30)
    eq(selected,"self_meal");eq(b.stopped,true)
    assert(b.machine.paused.player_order and not b.machine.pending)
    eq(world.wicker_survivor.playerOrder.id,91)
end)
check("danger veto also suppresses standby and does not cancel it",function()
    local selected,b=choose(nil,"standby",20,0,30)
    eq(selected,"self_meal");eq(b.observation.commandVeto,true)
    assert(world.wicker_survivor.standby)
end)
check("the living forced move remains an explicit override",function()
    eq(choose(nil,"move",20,0,30),"force_move")
end)
check("urgent hunger can interrupt a runnable Guide order",function()
    local selected,b=choose(nil,"order",100,5)
    eq(b.observation.commandSurvival,true)
    eq(selected,"self_meal")
end)
print(string.format("architecture checks: pass=%d fail=%d",passed,failed))
if failed>0 then os.exit(1) end
