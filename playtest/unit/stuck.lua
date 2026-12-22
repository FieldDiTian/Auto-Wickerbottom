-- When she counts as stuck, when a wait must stay silent, and how large a
-- report can get (robot/stuck, wicker_stuck, robot/brief).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
function GetTime() return now end
local Stuck=require("robot/stuck")
local function fail(s,at,target,extra)
    local a={task="farm",action="WATER_TO_BANK",target=target,result="failed",reason="native action failed",detail="dark_route"}
    for k,v in pairs(extra or {}) do a[k]=v end
    s:Attempt(a,at)
end
-- Look every 2 s, as the watcher does; return the first report.
local function look(s,from,to,state)
    for t=from,to,2 do
        local r=s:Look(t,state)
        if r then return r,t end
    end
end

-- Rule 1: the same action on the same target keeps failing.
local s=Stuck.New()
for i=1,3 do fail(s,i*10,"pond") end
assert(not s:Look(31,"work"))
fail(s,40,"pond")
local r=s:Look(41,"work")
assert(r.rule=="repeat_failure" and r.count==4 and r.task=="farm" and r.target=="pond" and r.detail=="dark_route" and r.seconds==31)
s=Stuck.New()
for i=1,8 do fail(s,i,"tree"..i) end
assert(not s:Look(9,"work"),"different targets are not one failure")
s=Stuck.New()
for i=1,3 do fail(s,i,"pond") end
fail(s,4,"pond",{result="confirmed"});fail(s,5,"pond")
assert(not s:Look(6,"work"),"a success starts the count again")
s=Stuck.New()
for i=1,4 do fail(s,i*150,"pond") end
assert(not s:Look(601,"work"),"rare failures are not a loop")
s=Stuck.New()
for i=1,9 do fail(s,i,"bee",{combat=true}) end
for i=10,19 do fail(s,i,"bee",{result="interrupted"}) end
assert(not s:Look(20,"work"),"re-aimed fight steps and interruptions do not count")
-- A walk that keeps failing is a fault even under orders to stand by.
s=Stuck.New()
for i=1,4 do fail(s,i,"post") end
assert(s:Look(5,"hold").rule=="repeat_failure")

-- Rule 2: two tasks take turns and nothing is confirmed.
local function swap(s,from,ids,step)
    for i,id in ipairs(ids) do s:Take(id,from+i*(step or 5)) end
end
s=Stuck.New()
swap(s,0,{"forage","prepare","forage","prepare"},15)
assert(not s:Look(61,"work"))
s:Take("forage",75)
r=s:Look(76,"work")
assert(r.rule=="alternating" and r.task=="forage" and r.other=="prepare" and r.count==4)
-- Seen in a live world: four quick looks in 6 s, then the work went on.
s=Stuck.New();swap(s,0,{"a","b","a","b","a"},1.5)
assert(not s:Look(8,"work"));s:Progress(12)
assert(not s:Look(90,"work"),"a quick comparison is not a loop")
-- Turning that fast without end is one.
s=Stuck.New()
for i=1,40 do s:Take(i%2==0 and "a" or "b",i*2) end
assert(s:Look(81,"work").rule=="alternating")
-- A third task in between starts the count of time again.
s=Stuck.New();swap(s,0,{"a","b","a","b","c","b","c","b","c"},8)
assert(not s:Look(73,"work"))
s=Stuck.New();swap(s,0,{"a","b","c","a","b","c","a"},15)
assert(not s:Look(110,"work"),"a round of three is not two alternating")
s=Stuck.New();swap(s,0,{"a","b","a","b","a"},90)
assert(not s:Look(451,"work"),"slow changes")
s=Stuck.New();swap(s,0,{"a","b","a"},20);s:Progress(61);swap(s,61,{"b","a"},20)
assert(not s:Look(110,"work"),"a confirmed step in between")
s=Stuck.New();swap(s,0,{"a","b","a","b","a"},15)
assert(not s:Look(76,"hold") and not s:Look(78,"work"),"told to wait")

-- Rule 3: a long time without a confirmed step.
s=Stuck.New();s:Look(0,"work")
r=look(s,2,400,"work")
assert(r.rule=="no_progress" and r.seconds>=Stuck.IDLE and r.at<=Stuck.IDLE+2)
s=Stuck.New();s:Look(0,"work")
assert(not look(s,2,170,"work"));s:Progress(171)
assert(not look(s,172,340,"work"))
-- Waiting that must stay silent.
for _,state in ipairs({"hold","idle","moving"}) do
    s=Stuck.New();s:Look(0,state)
    assert(not look(s,2,5000,state),state)
end
s=Stuck.New();s:Look(0,"await")
assert(not look(s,2,Stuck.AWAIT,"await"),"a pot may cook")
assert(look(s,Stuck.AWAIT+2,Stuck.AWAIT+Stuck.IDLE+10,"await").rule=="no_progress","but not forever")
-- A pause of the server or a sleep between looks is not lost time.
s=Stuck.New();s:Look(0,"work")
assert(not s:Look(9999,"work"))

-- A case under its silence does not hide the next rule.
s=Stuck.New()
local rules={}
for t=0,260,2 do
    if t%20==0 then s:Take(t%40==0 and "a" or "b",t) end
    local x=s:Look(t,"work")
    if x then rules[#rules+1]=x.rule..(x.rule=="no_progress" and x.at or "") end
end
assert(rules[1]=="alternating" and rules[2]=="no_progress180",table.concat(rules," "))
-- Lost time is not reported while a walk is getting closer.
s=Stuck.New();s:Look(0,"work");look(s,2,178,"work")
assert(not look(s,180,220,"moving") and not s:Look(221,"moving"))
assert(look(s,222,230,"work").rule=="no_progress")

-- Rate limit: the same case doubles its silence, two cases keep a distance.
s=Stuck.New()
local at={}
for t=0,6000,2 do
    if t%20==0 then fail(s,t,"pond") end
    if s:Look(t,"hold") then at[#at+1]=t end
end
assert(#at>=3 and #at<=6,#at)
for i=2,#at do assert(at[i]-at[i-1]>=Stuck.COOLDOWN and (i==2 or at[i]-at[i-1]>at[i-1]-at[i-2]*1)) end
s=Stuck.New()
for i=1,4 do fail(s,i,"pond");fail(s,i,"spring") end
assert(s:Look(5,"hold") and not s:Look(30,"hold") and s:Look(5+Stuck.SPACING,"hold"))
-- Bounded for a session of any length.
s=Stuck.New()
for i=1,2000 do fail(s,i,"t"..i);s:Take("k"..i,i);s:Look(i,"work") end
local function size(t) local n=0 for _ in pairs(t) do n=n+1 end return n end
assert(#s.attempts==Stuck.ATTEMPTS and s.attempts[10].n==2000)
assert(size(s.failures)<=Stuck.FAILURES and size(s.cases)<=Stuck.CASES and #s.takes<=Stuck.SWITCHES+1)

-- The live side: a crowded world, a ledger, and a brain standing still.
local printed={}
local real=print
print=function(line) printed[#printed+1]=line end
local reports,searches={},0
package.loaded.wicker_recorder={Note=function() end,Stuck=function(x) reports[#reports+1]=x end}
local Watch=require("wicker_stuck")
local function entity(name,x,tags,components)
    return {prefab=name,GUID=x,at=x,components=components or {},IsValid=function() return true end,
        HasTag=function(_,t) return (tags or {})[t] or false end}
end
local around={}
for i=1,600 do around[i]=entity("thing"..(i%40),i/40) end
for i=1,30 do table.insert(around,i,entity("frog",i/3,{hostile=true},{locomotor={},combat={},health={}})) end
for i=1,20 do
    local lamp=entity("lamp"..i,i/2)
    lamp.Light={IsEnabled=function() return true end,GetCalculatedRadius=function() return 4 end}
    table.insert(around,1,lamp)
end
TheSim={FindEntities=function(_,x,y,z,r,must,omit) searches=searches+1;assert(r==Watch.RADIUS and omit[1]=="INLIMBO") return around end,
    GetLightAtPoint=function() return .05 end}
local owner={}
TheWorld={state={cycles=6,isnight=false},components={wicker_survivor=owner}}
local ghost=false
local actor={Transform={GetWorldPosition=function() return 1,0,2 end},GetDistanceSqToInst=function(_,v) return v.at^2 end,
    HasTag=function(_,t) return t=="playerghost" and ghost end}
local farm={id="farm",tier=1,reason="dry",target={entity={prefab="farm_soil"}}}
local goal={id="craft_goal",tier=1,reason="wanted"}
local later={id="housework",tier=1,reason="mess"}
local ranked,checks={farm,goal,later},{[farm]="tried",[goal]="tried"}
for i=1,40 do ranked[#ranked+1]={id="extra"..i,tier=0} end
local m={blocked={farm={reason="way_to_bank_blocked",untilTime=20},craft_goal={reason="missing:goldnugget",untilTime=8}},
    paused={farm={id="farm",goal="care for the field",wait={reason="x"}}},stalls={},phase="observe"}
local h={retry={},noRoute={},resourcePlanFacts={requests={{id="j",source="craft_goal"}},claims={byID={j={short={rocks=4}}}}}}
local brain={actor=actor,machine=m,house=h,lastDecided="farm",lastPass={ranked=ranked,checks=checks,at=0},
    dispatchNotes={farm={at=0,reason="way_to_bank_blocked",blocked={{check="retry_backoff",target="pond",values={seconds=9}}}}}}
h.noRoute[around[21]]=2
local function run(seconds)
    local stop=now+seconds
    while now<stop do now=now+1;Watch.Tick(brain) end
end
Watch.Tick(brain)
brain.watch:Attempt({task="farm",action="WATER_TO_BANK",x=12,z=-30,result="interrupted",changes={items={log=1}}},now)
run(170)
assert(#reports==0 and searches==0 and #printed==0,"nothing is searched until a rule fires")
run(20)
real(printed[1])
assert(#reports==1 and searches==1 and #printed==1)
assert(printed[1]:find("^%[Wickerbot%] STUCK rule=no_progress task=farm") and #printed[1]<=Watch.LINE)
r=reports[1]
assert(#r.nearby.objects==Watch.OBJECTS and #r.nearby.creatures==Watch.CREATURES and #r.nearby.lights==Watch.LIGHTS)
assert(r.nearby.unseen==#around-Watch.SCAN and r.nearby.moreObjects>0)
for _,list in ipairs({r.nearby.objects,r.nearby.creatures,r.nearby.lights}) do
    for i=2,#list do assert(list[i].distance>=list[i-1].distance) end
end
assert(r.nearby.creatures[1].reach=="no_route" and r.nearby.creatures[2].reach=="unknown","never tested, so unknown")
assert(#r.options.rows==Watch.OPTIONS and r.options.more==#ranked-Watch.OPTIONS)
local o=r.options.rows
assert(o[1].state=="blocked" and o[1].blocked=="way_to_bank_blocked" and o[1].refused[1]=="pond: retry_backoff seconds=9")
assert(o[2].lacks.rocks==4 and o[2].lacks.goldnugget==1 and o[3].state=="untested")
assert(table.concat(r.chain," > ")=="care for the field > water the plot > fill the can > walk to the bank > WATER_TO_BANK @ 12,-30",table.concat(r.chain," > "))
assert(#r.attempts==1 and r.attempts[1].changes.items.log==1)

-- The brief carries the same, smaller, and raises it once.
local Brief=require("robot/brief")
for i=1,25 do brain.watch:Attempt({task="farm",action="A",target="t"..i,result="failed",detail=string.rep("d",900),secret={}},now) end
local src={clock={day=7},watch=Watch.View(brain),now=now+30}
local b=Brief.Build(src)
assert(#b.attempts==10 and b.attempts[10].target=="t25" and b.attempts[1].secret==nil and #b.attempts[1].detail==Brief.STRING)
assert(#b.options.rows==Brief.OPTIONS and b.options.rows[2].lacks.rocks==4 and #b.chain<=Watch.CHAIN)
assert(b.stuck.rule=="no_progress" and b.stuck.ago>=30 and #b.stuck.nearby.objects==Brief.NEARBY and #b.stuck.nearby.creatures==Brief.NEARBY)
local prompt
for _,x in ipairs(b.attention) do if x.kind=="stuck" then prompt=x end end
assert(prompt and prompt.data.task=="farm")
local function asks(x)
    local n=0
    for _,row in ipairs(Brief.Build(x).attention) do if row.kind=="stuck" then n=n+1 end end
    return n
end
src.handled={[prompt.id]=1}
assert(asks(src)==0)
src.handled,src.now=nil,now+Brief.STUCK_FRESH+60
assert(asks(src)==0,"an old report is history, not a question")
assert(Brief.Build({}).stuck==nil and #Brief.Build({}).attempts==0)

-- What the live classification treats as a legitimate wait.
local function state() return Watch.State(brain) end
assert(state()=="work")
owner.standby={kind="hold"};assert(state()=="hold");owner.standby=nil
owner.follow={};assert(state()=="hold");owner.follow=nil
ghost=true;assert(state()=="hold");ghost=false
actor._wickerPackViewers={};assert(state()=="hold");actor._wickerPackViewers=nil
brain.observation={holdNightLight=true};assert(state()=="work")
TheWorld.state.isnight=true;assert(state()=="hold");TheWorld.state.isnight=false;brain.observation=nil
m.blocked.cook={signal="meal_pot"};assert(state()=="await")
-- No torch material is a lack, not a due event; keeping to a light is a wait.
m.blocked={prepare={signal="dark_light"}};brain.dispatchNotes={prepare={reason="awaiting torch supplies or safe fuel"}}
assert(state()=="work")
brain.dispatchNotes.prepare.reason="staying in fixed light during rain";assert(state()=="await")
h.awaitCraft={};assert(state()=="work","an unanswered question is not a pot");h.awaitCraft=nil
m.blocked,m.paused={},{};assert(state()=="idle")
m.pending,brain.flight={progressTime=now-1},{};m.phase="travel";assert(state()=="moving")
m.pending.progressTime=now-9;assert(state()=="work")
brain.flight=nil
-- Hours on stand-by after the report above: silence.
owner.standby={kind="hold"};local before=#printed
run(3000);assert(#printed==before)
owner.standby=nil
-- Waking for a pot is not a change of mind; an unanswered craft question is.
local function ask(id,signal) Watch.Dispatched(brain,{id=id},false,"waiting",signal,nil) end
brain.watch=nil
for i=1,3 do ask("cook","meal_pot");ask("dry","rack") end
assert(not brain.watch)
h.awaitCraft={};for i=1,3 do ask("forage","craft_permission");ask("prepare","craft_permission") end
assert(brain.watch:Look(now+61,"work").rule=="alternating")
-- Without a torch she turned between the same two tasks until it was dark.
brain.watch,h.awaitCraft=nil,nil
for i=1,3 do
    Watch.Dispatched(brain,{id="prepare"},false,"awaiting torch supplies or safe fuel","dark_light",nil)
    Watch.Dispatched(brain,{id="forage"},false,"craft_not_allowed:torch",nil,nil)
end
assert(brain.watch:Look(now+61,"work").rule=="alternating")
-- The line says what those tasks answered.
brain.watch,brain.stuckLook=nil,nil
brain.dispatchNotes={}
m.blocked={forage={}}
for i=1,3 do
    Watch.Dispatched(brain,{id="prepare"},false,"awaiting torch supplies or safe fuel","dark_light",nil)
    Watch.Dispatched(brain,{id="forage"},false,"craft_not_allowed:torch",nil,nil)
end
now=now+61;Watch.Tick(brain)
assert(printed[#printed]:find("rule=alternating",1,true) and printed[#printed]:find("reason=craft_not_allowed:torch",1,true),printed[#printed])
before=#printed
-- What she waits for: a reason per paused task, the last chosen one first.
do
    local was={m.paused,m.blocked,m.current,brain.flight,brain.lastDecided,brain.dispatchNotes}
    m.paused={farm={wait={reason="field approach is no longer safe or lit"}},
        prepare={wait={reason="awaiting torch supplies or safe fuel",signal="dark_light"}},done={}}
    m.blocked={prepare={signal="dark_light",untilTime=now+3}}
    m.current,brain.flight,brain.lastDecided=nil,nil,"prepare"
    brain.dispatchNotes={prepare={blocked={{check="no_light_supplies",target="torch",values={twigs=0}}}}}
    local v=Watch.View(brain)
    assert(#v.waits==2 and v.waits[1].task=="prepare" and v.waits[1].retry==3)
    assert(v.waits[1].lacks=="torch: no_light_supplies twigs=0",v.waits[1].lacks)
    -- The machine reports a map of reasons, one per paused task.
    local status={waiting={prepare="awaiting torch supplies or safe fuel",farm="x"}}
    local b=Brief.Build({status=status,watch=v,now=now})
    assert(b.activity.waiting=="awaiting torch supplies or safe fuel" and b.activity.waitingTask=="prepare" and #b.activity.waits==2)
    local asked=0
    for _,x in ipairs(b.attention) do if x.kind=="waiting" then asked=asked+1;assert(x.data.task=="prepare") end end
    assert(asked==1)
    -- Busy with something: the others are listed, she is not waiting.
    m.current={id="housework"}
    v=Watch.View(brain);b=Brief.Build({status=status,watch=v,now=now})
    assert(#v.waits==2 and v.waiting==nil and b.activity.waiting==nil)
    for _,x in ipairs(b.attention) do assert(x.kind~="waiting") end
    m.current=nil
    for i=1,30 do m.paused["t"..i]={wait={reason="r"}} end
    assert(#Watch.View(brain).waits==Watch.WAITS and Watch.View(brain).waits[1].task=="prepare")
    m.paused,m.blocked,m.current,brain.flight,brain.lastDecided,brain.dispatchNotes=was[1],was[2],was[3],was[4],was[5],was[6]
end
-- A broken world is one log line, never an error for the brain.
TheSim=nil;brain.house=nil;brain.stuckLook=nil
Watch.Tick(brain);Watch.Tick(brain);brain.stuckLook=nil;Watch.Tick(brain)
assert(#printed==before+1 and printed[#printed]:find("RECORDER diagnostics error",1,true))
print=real
print("stuck ok")
