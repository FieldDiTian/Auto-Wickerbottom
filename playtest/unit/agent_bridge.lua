-- Adviser bridge, offline (wicker_agent): the mailbox, the agenda
-- overlay through wicker_strategy.Compose, the order gate and the brief,
-- with the game's own serializer and stubbed entities.
package.path="autonomous_wickerbottom/scripts/?.lua;"..assert(os.getenv("DST_SCRIPTS")).."/?.lua;"..package.path
local json=require("json")
local now,files,inbox,ticks=0,{},nil,{}
function GetTime() return now end
TUNING={TOTAL_DAY_TIME=480,MED_FUEL=45}
Prefabs={log=true,goldnugget=true,rocks=true}
function GetValidRecipe(name) return (name=="spear" or name=="armorwood" or name=="heatrock") and {name=name} or nil end
local chat={}
function Networking_Say(guid,userid,name,prefab,message) chat[#chat+1]=message end

local issued,scripted,wanted,notes,forgot={},{},{},{},0
package.loaded["wicker_player_orders"]={
    Issue=function(player,quill,kind,args) issued[#issued+1]={player=player,quill=quill,kind=kind,args=args} return true end,
    Scripted=function(user,kind,args) scripted[#scripted+1]={user=user,kind=kind} return true end}
package.loaded["wicker_explore"]={Want=function(reason,seconds)
    wanted[#wanted+1]={reason=reason,seconds=seconds}
    TheWorld.components.wicker_survivor.exploreWant={reason=reason,until_=seconds and GetTime()+seconds or nil}
end}
package.loaded["wicker_recorder"]={Note=function(kind,data) notes[#notes+1]={kind=kind,data=data} end}
package.loaded["wicker_craft_goal"]={Forget=function() forgot=forgot+1 end}

local said={}
local actor={prefab="wickerbottom",Transform={GetWorldPosition=function() return 12,0,-30 end},
    components={talker={Say=function(_,text) said[#said+1]=text end},
        inventory={equipslots={hands={prefab="axe"}}}}}
function actor:IsValid() return true end
function actor:HasTag(tag) return tag=="wicker_autonomous_survivor" end
local house={actor=actor,strategyBase={pantry=150,targets={log=12},craft={},goals={"heatrock"},items={},hunt=false},strategyBurn=75,
    strategyForecast={buffer={food=4},forecast={food=40},early={food=30}}}
function house:counts() return {log=5,cutgrass=9} end
local brain={actor=actor,house=house,vitals={ghost=false,hunger={value=90,max=150,pct=.6,rate=-.1}},drives={drives={}}}
local owner={actor=actor,robotBrain=brain,orderQueue={},missionStage={line="celestial",node="celestial_C001",status="active",skill="unassigned"}}
function owner:GetStatus() return {state="working",task="resources",reason="the agenda needs log"} end
local dedicatedOffline=false
TheNet={IsDedicatedOfflineCluster=function() return dedicatedOffline end}
TheWorld={state={cycles=9,time=.5,phase="day",season="autumn",remainingdaysinseason=6},meta={session_identifier="one"},
    components={wicker_survivor=owner,wicker_hearth={GetHome=function() return {x=0,z=0} end}}}
function TheWorld:HasTag(tag) return false end
function TheWorld:DoPeriodicTask(period,fn) ticks[#ticks+1]={period=period,fn=fn} end
TheSim={
    SetPersistentString=function(_,file,data,compress,done) files[file]=json.decode(data);done(true) end,
    GetPersistentString=function(_,file,done) done(inbox~=nil,inbox) end}
local guide={prefab="wicker_command_quill"}
local ann={userid="KU_ann",components={inventory={equipslots={},FindItem=function(_,fn) return fn(guide) and guide or nil end}}}
function ann:HasTag() return false end
local bob={userid="KU_bob",components={inventory={equipslots={},FindItem=function() return nil end}}}
function bob:HasTag() return false end
AllPlayers={actor,ann,bob}

local Strategy=require("wicker_strategy")
local Agent=require("wicker_agent")
local function tick() ticks[#ticks].fn() end
local function send(id,calls)
    inbox=json.encode({id=id,author="unit",calls=calls})
    now=now+Agent.POLL
    tick()
    return files[Agent.OUT]
end
local function reply(brief,id)
    for _,r in ipairs(brief.inbox.replies) do if r.id==id then return r.results end end
end

-- Off: nothing is installed and the core's agenda is the agenda.
Agent.Install(TheWorld,"test","off")
assert(#ticks==0 and Strategy.Overlay==nil and next(files)==nil)
assert(Strategy.Compose(house)==house.strategyBase and owner.strategyTargets.log==12)
assert(json.decode(Agent.Submit({id="x",calls={}})).ok==false)

-- Read only: the brief is published, calls are refused, the inbox is not read.
Agent.Install(TheWorld,"test","read")
assert(#ticks==1 and ticks[1].period==Agent.POLL and files[Agent.TOOLS].mode=="read" and #files[Agent.TOOLS].tools==10)
inbox=json.encode({id="r1",calls={{tool="say",args={text="hello"}}}})
tick()
local b=files[Agent.OUT]
assert(b.schema==1 and b.mode=="read" and b.seq==1 and b.self.position.x==12 and b.stock.counts.log==5)
assert(b.strategy.targets.log==12 and b.mission.node=="celestial_C001" and b.clock.day==10)
assert(#said==0 and json.decode(Agent.Submit({id="r2",calls={}})).error:find("read%-only"))
assert(Strategy.Compose(house)==house.strategyBase,"read-only never overlays")

-- Advise.
Agent.Install(TheWorld,"test","advise")
inbox=nil
assert(Strategy.Overlay~=nil and WickerAgentSubmit==Agent.Submit)
tick()
b=files[Agent.OUT]
assert(b.mode=="advise" and b.attention[1].id=="mission/celestial_C001/unassigned")

-- Stock advice reaches the planner's targets at once, through Compose.
b=send("m1",{{tool="set_stock_target",args={item="goldnugget",count=6,reason="for the science machine"}},
    {tool="add_craft_goal",args={item="spear",reason="spiders by the road"}},
    {tool="set_stock_target",args={item="unobtainium",count=6,reason="not a thing"}},
    {tool="set_stock_target",args={item="log",count=99,reason="too many"}}})
local r=reply(b,"m1")
assert(r[1].ok and r[1].id=="a1" and r[2].ok and not r[3].ok and r[3].error:find("not a known prefab") and not r[4].ok)
assert(owner.strategyTargets.goldnugget==6 and owner.strategyTargets.log==12 and house.strategyAgenda~=house.strategyBase)
assert(house.strategyAgenda.goals[2]=="spear" and house.strategyBase.goals[2]==nil and forgot==1)
assert(#b.advice==2 and b.advice[1].tool=="set_stock_target" and b.inbox.last=="m1")
assert(#notes==4 and notes[1].kind=="advice" and notes[1].data.ok==true and notes[3].data.ok==false,"every call is recorded")
-- The same message is answered once, however often the file is read.
tick();tick()
assert(#notes==4 and json.decode(Agent.Submit({id="m1",calls={}})).error=="already answered")
-- A daily re-plan keeps the advice on top of the new base.
house.strategyBase={pantry=150,targets={log=20},craft={},goals={},items={},hunt=false}
Strategy.Compose(house)
assert(owner.strategyTargets.log==20 and owner.strategyTargets.goldnugget==6)

-- Exploration and speech go through their own entries.
b=send("m2",{{tool="request_exploration",args={reason="find the pig king",seconds=120}},
    {tool="say",args={text="I shall look to the west."}},{tool="write_note",args={key="plan",text="west first"}}})
assert(wanted[1].reason=="adviser: find the pig king" and wanted[1].seconds==120 and said[1]=="I shall look to the west.")
assert(b.notes.plan=="west first" and b.exploring=="adviser: find the pig king")
-- Its own request may be renewed; the core's request is never replaced.
b=send("m2b",{{tool="request_exploration",args={reason="still looking"}}})
assert(reply(b,"m2b")[1].ok and #wanted==2 and wanted[2].seconds==Agent.EXPLORE)
owner.exploreWant={reason="find a home site"}
b=send("m2c",{{tool="request_exploration",args={reason="go west instead"}}})
assert(not reply(b,"m2c")[1].ok and reply(b,"m2c")[1].error:find("already exploring: find a home site") and #wanted==2)
assert(owner.exploreWant.reason=="find a home site")
owner.exploreWant=nil

-- Orders: only on behalf of a present player who holds the Guide and has just spoken.
local function order(id,user,kind,args)
    return reply(send(id,{{tool="issue_order",args={user=user,kind=kind,args=args}}}),id)[1]
end
r=order("o1","KU_ann","chop",{quantity=20})
assert(not r.ok and r.error:find("has not spoken") and #issued==0)
Networking_Say(1,"KU_ann","Ann","wilson","奶奶，帮我砍二十个木头",nil,false,false)
assert(chat[1]=="奶奶，帮我砍二十个木头","chat still reaches the game")
r=order("o2","KU_ann","chop",{quantity=20})
assert(r.ok and #issued==1 and issued[1].player==ann and issued[1].quill==guide and issued[1].kind=="chop" and issued[1].args.quantity==20)
b=files[Agent.OUT]
local heard
for _,e in ipairs(b.events) do if e.type=="utterance" then heard=e end end
assert(heard and heard.user=="KU_ann" and heard.holdsGuide==true and heard.text:find("木头"))
local raised
for _,a in ipairs(b.attention) do if a.kind=="utterance" then raised=a end end
assert(raised and raised.id=="utterance/"..heard.seq)
r=order("o3","KU_ann","summon_twins")
assert(not r.ok and r.error:find("not open to an adviser") and #issued==1,"boss summons stay with the Guide")
Networking_Say(2,"KU_bob","Bob","wilson","mine some rocks",nil,false,false)
r=order("o4","KU_bob","mine")
assert(not r.ok and r.error:find("does not hold") and #issued==1)
r=order("o5","KU_nobody","mine")
assert(not r.ok and r.error:find("not in this world") and #scripted==0)
Networking_Say(3,"KU_ann","Ann","wilson","psst",nil,true,false)
now=now+Agent.SPOKEN+1
r=order("o6","KU_ann","mine")
assert(not r.ok and r.error:find("has not spoken"),"a whisper does not count and the window closes")
-- A headless training world may use its script holder, and only there.
dedicatedOffline=true
r=order("o7","KU_script","chop")
assert(r.ok and #scripted==1 and scripted[1].user=="KU_script")
dedicatedOffline=false
-- Answering an utterance marks it handled.
b=send("m3",{{tool="say",args={text="At once, dear.",reply_to=raised.id}}})
for _,a in ipairs(b.attention) do assert(a.id~=raised.id) end

-- Advice lapses on its own; the agenda returns to the core's.
TheWorld.state.cycles=11
now=now+Agent.POLL
tick()
assert(house.strategyAgenda==house.strategyBase and owner.strategyTargets.goldnugget==nil and #files[Agent.OUT].advice==0)

-- Events: an order ending and a death are noticed without hooks.
owner.playerOrder={id=4,kind="chop"}
tick()
owner.playerOrder,owner.lastPlayerOrder=nil,"砍树完成 / Chop done"
brain.vitals.ghost=true
now=now+Agent.POLL
tick()
b=files[Agent.OUT]
local kinds={}
for _,e in ipairs(b.events) do kinds[e.type]=e end
assert(kinds.order_ended.order==4 and kinds.order_ended.result:find("Chop done") and kinds.died)
local ghost
for _,a in ipairs(b.attention) do if a.kind=="death" then ghost=true end end
assert(ghost)

-- Garbage never breaks the tick, and too many calls are cut off.
for _,bad in ipairs({"not json","[1,2]",'{"id":7,"calls":[]}','{"id":"g1"}',string.rep("x",Agent.MESSAGE+1)}) do
    inbox=bad
    now=now+Agent.POLL
    tick()
end
local many={}
for i=1,12 do many[i]={tool="acknowledge",args={id="x"..i}} end
r=reply(send("m9",many),"m9")
assert(#r==12 and r[8].ok and not r[9].ok and r[9].error:find("more than"))
-- The store rides in the atlas map, so it is saved with the world.
assert(owner.atlas.adviser.notes.plan=="west first" and owner.atlas.adviser.lastMessage=="m9")
-- She left the world: the brief says so and speech is refused.
owner.actor,owner.robotBrain=nil,nil
b=send("m10",{{tool="say",args={text="anyone?"}}})
assert(b.self.present==false and not reply(b,"m10")[1].ok)
print("agent bridge ok")
