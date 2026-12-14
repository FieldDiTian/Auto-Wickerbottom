-- Offline recorder test with the game's serializer and asynchronous file acknowledgements.
package.path="autonomous_wickerbottom/scripts/?.lua;"..assert(os.getenv("DST_SCRIPTS")).."/?.lua;"..package.path
local recorder=require("wicker_recorder")
local json=require("json")
local now,files,acks,timers=0,{},{},{}
function GetTime() return now end
local owner={playerOrder={id=9,kind="collect"}}
local world={state={cycles=17,phase="day"},components={wicker_survivor=owner}}
function world:HasTag(t) return false end
function world:DoPeriodicTask(interval,fn) assert(interval==2) end
function world:DoTaskInTime(delay,fn) assert(delay==30);timers[#timers+1]=fn end
TheNet={IsDedicated=function() return true end,IsDedicatedOfflineCluster=function() return true end}
TheSim={SetPersistentString=function(_,file,data,compress,callback)
    assert(not compress and not acks[file])
    files[file]=json.decode(data)
    acks[file]=function() acks[file]=nil;callback(true) end
end}
recorder.Install(world,"test",false)
assert(not recorder.Report() and not recorder.Enabled())
recorder.Install(world,"test",true)
recorder.Note("expired",{})
now=61
local target={kind="pickup",entity={GUID=7,prefab="rocks"}}
local best={id="player_order",score=80,target=target}
local other={id="farm",score=math.huge}
recorder.Plan({danger="cold"},{x=22},{other,best},{{id="eat",reason="full"}},{[other]="backoff"},best)
target.entity.prefab="changed"
recorder.Task({event="selected",task="player_order",run=4,at={bag={rocks=2}}})
local ok,msg=recorder.Report()
local name="wicker_report_01.json"
local partial=files[name]
assert(ok and not partial.meta.complete and msg:find(partial.meta.id,1,true))
assert(#partial.events==3 and partial.events[1].type=="plan")
local candidates=partial.events[1].candidates
assert(candidates[1].status=="backoff" and not candidates[1].score)
assert(candidates[2].target.prefab=="rocks" and candidates[2].status=="dispatch")
assert(partial.events[1].rejected[1].reason=="full")
assert(select(2,recorder.Report())==msg and #timers==1)
owner.playerOrder=nil
recorder.Task({event="completed",task="player_order",run=4,at={bag={rocks=1}}})
now=65
for i=1,50 do recorder.Note("burst",{n=i}) end
now=91
timers[1]()
assert(files[name]==partial)
acks[name]()
local full=files[name]
assert(full.meta.complete and full.meta.id==partial.meta.id)
assert(full.events[4].order==9 and full.events[4].items.rocks==-1)
assert(#full.events==16 and full.events[16].n==50 and full.events[16].dropped==38)
acks[name]()
now=100
recorder.Death({cause="test"})
assert(files["wicker_report_02.json"].meta.reason=="death")
for i=1,6 do
    recorder.Task({task="climate",run=86,event="step",action="EQUIP_CLIMATE_GEAR",target=i%2==1 and "a" or "b"})
end
assert(files["wicker_report_03.json"].meta.reason=="gear_loop")
world.prefab="cave"
recorder.Install(world,"test",true)
timers[2]()
assert(not files["wicker_report_02.json"].meta.complete)
assert(not pcall(recorder.Fault,"control"))
recorder.Trial("batch","spring-02")
assert(recorder.Fault("control"):match("^batch%-spring%-02%-Caves%-"))
assert(files[name].meta.shard=="Caves" and #files[name].events==2)
recorder.Flush()
assert(files["wicker_decisions.json"].meta.replica=="spring-02")
