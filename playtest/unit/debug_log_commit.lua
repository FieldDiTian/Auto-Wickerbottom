-- Debug log window, the stricter mid-walk interrupt rule, and storm goggles.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
_G=_G or _ENV
local saved={}
TheSim={SetPersistentString=function(_,name,text) saved[name]=text end}
TheWorld={state={cycles=4,phase="day",time=.25},HasTag=function() return false end,components={},
    DoPeriodicTask=function() end}
local Log=require("wicker_debug_log")
Log.MAX_LINES=3
Log.Install(TheWorld,"test",true)
print("[Wickerbot] one"); print("unrelated"); print("[Wickerbot] two","x")
print("[Wickerbot] three"); print("[Wickerbot] four")
local l=Log.Lines()
assert(#l==3 and l[1]=="D5 d25 two\tx" and l[3]=="D5 d25 four","the window keeps the newest Wickerbot lines")
Log.Flush()
assert(saved["wickerbot_debug.txt"]:find("SNAPSHOT no resident",1,true) and saved["wickerbot_debug.txt"]:find("four",1,true))
print("PASS the debug log keeps a rolling window and saves it")

local D=require("wicker_decision")
local walk={id="farm",tier=2,priority=2}
assert(not D.Preempt(walk,{id="storage",tier=3,priority=3}),"storing a haul waits for the step")
assert(not D.Preempt(walk,{id="fertilize_transplant",tier=3,priority=3}))
assert(D.Preempt(walk,{id="self_meal",tier=3,priority=3}),"hunger may still cut in")
assert(D.Preempt(walk,{id="season_gear",tier=4,priority=4}))
print("PASS routine work waits until the step under way settles")
assert(not D.Preempt(walk,{id="prepare_survival",tier=3,priority=3,preparation="provision",reason="备好口粮"}))
assert(D.Preempt(walk,{id="prepare_survival",tier=3,priority=3,preparation="exposure",reason="pack food for half a day before leaving the pantry"}))
print("PASS packing for later does not cut into work; a light emergency does")

-- Commitment: a task taken up keeps its turn at step boundaries for a minute.
local function opts()
    return {{id="farm",tier=2,score=50},{id="fertilize_transplant",tier=2,score=60,target={}},
        {id="store",tier=2,score=55,target={haulNow=true}},{id="harvest",tier=1,score=40,target={}}}
end
local field={home=true,field=true,chore={id="farm"}}
local o=opts(); D.Sequence(field,o,nil,nil,100,{id="farm",committedAt=90})
assert(o[1].id=="farm" and o[1].continues,"the field round keeps its turn inside the window")
for _,x in ipairs(o) do if x.id~="farm" then assert(x.priority==0 and x.deferred) end end
o=opts(); D.Sequence(field,o,nil,nil,200,{id="farm",committedAt=90})
assert(o[1].id~="farm" and o[1].priority==3,"after the window ripe work cuts in between steps again")
o=opts(); D.Sequence({home=true,field=true,need="hunger"},o,nil,nil,100,{id="farm",committedAt=90})
assert(not o[1].deferred,"a need lifts the commitment")
-- Store and fertilize no longer take turns cutting into each other.
o={{id="fertilize_transplant",tier=2,score=60,target={}},{id="store",tier=2,score=55,target={haulNow=true}}}
D.Sequence({home=true,field=true},o,nil,nil,100,{id="store",committedAt=95})
assert(o[1].id=="store","the haul under way is finished before fertilizing")
print("PASS a task taken up keeps its turn for the commitment window")
