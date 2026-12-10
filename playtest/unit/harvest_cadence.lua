-- Two adjacent ripe plants. Drive the production decision loop from action
-- callbacks and state changes, without running its one-second periodic timer.
local f=assert(loadfile("playtest/unit/brain_meal_recovery.lua"))("fixture")
local actor,brain=f.actor,f.brain
local owner=TheWorld.components.wicker_survivor
local now,busy,timer=0,false,nil
GetTime=function() return now end
actor.sg.HasStateTag=function(_,tag) return busy and tag=="busy" end
actor.sg.currentstate={name="idle"}
actor.components.hunger.current=99
actor.RemoveEventCallback=function(a,event,fn) if a[event]==fn then a[event]=nil end end
function actor:DoTaskInTime(delay,fn)
    assert(delay==FRAMES and not timer,"only one decision wake per frame")
    timer=fn
    return {Cancel=function() timer=nil end}
end
local function nextFrame()
    local fn=assert(timer,"missing harvest wake")
    timer=nil
    now=now+FRAMES
    fn()
end
ACTIONS.PICK={id="PICK"}
owner.playerOrder={kind="harvest",x=0,z=0,id=1,user="issuer"}
local plants={f.pot,f.chest}
local issued=0
require("wicker_command_field").Work=function(h)
    issued=issued+1
    local v=assert(plants[issued])
    v.components.pickable={caninteractwith=true,CanBePicked=function() return true end,product="carrot"}
    h.submit(BufferedAction(actor,v,ACTIONS.PICK))
    return true
end
brain:Tick()
assert(issued==1 and actor.buffered.target==plants[1])
local first=actor.buffered
busy=true
actor:picksomething({object=plants[1]})
actor.buffered=nil
for _,done in ipairs(first.succ) do done() end
nextFrame()
assert(issued==1 and not actor.buffered,"pick animation must finish first")
busy=false
actor:newstate()
actor:newstate()
nextFrame()
assert(issued==2 and actor.buffered.target==plants[2] and now<.1)
print("PASS consecutive crop actions resume on the next available frame and respect a busy state")
