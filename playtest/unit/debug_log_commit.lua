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

do
    local tuning,summer,day=TUNING,TheWorld.state.issummer,TheWorld.state.isday
    TUNING={WARM_DEGREES_PER_SEC=1}
    TheWorld.state.issummer,TheWorld.state.isday=true,true
    local function at(x)
        return {IsValid=function() return true end,GetPosition=function() return {x=x,Dist=function(_,p) return math.abs(x-p.x) end} end}
    end
    local temp={rate=1,delta=22,overheattemp=70,GetCurrent=function() return 53.4 end,IsOverheating=function() return false end}
    local source=at(0)
    local fuel={currentfuel=60,rate=1,rate_modifiers={Get=function() return 1 end},IsEmpty=function() return false end}
    source.components={burnable={IsBurning=function() return true end},fueled=fuel}
    local h={actor=at(6),summerFire=source}
    h.actor.components={temperature=temp,locomotor={GetRunSpeed=function() return 6 end}}
    local s={preparation="cooling",thermalDeadline=true,untilDark=120}
    local action={action={id="ADDFUEL"},target=at(18)}
    local cur,heat={id="flingomatic",priority=4},{id="prepare_survival",priority=5}
    local function cut() return D.Preempt(cur,heat,"travel",action,s,h) end
    assert(not cut(),"finish one delivery with time to return")
    fuel.currentfuel=4
    assert(cut(),"no usable fire on return")
    fuel.currentfuel=60
    action.target=at(48)
    assert(cut(),"long return")
    action.target=at(18)
    s.hearthDeadline=true
    assert(cut(),"other emergencies still win")
    s.hearthDeadline=nil
    temp.GetCurrent=function() return 59 end
    assert(cut(),"live heat warning")
    TUNING,TheWorld.state.issummer,TheWorld.state.isday=tuning,summer,day
end
