-- Run from the repository root with Lua 5.1. Leaving a werepig's range is its
-- own safety task: no committed chore or Guide order can hide it.
package.path = "autonomous_wickerbottom/scripts/?.lua;" .. package.path
local Decision = require("wicker_decision")
local Tasks = require("robot/tasks")

local pig={GUID=41,prefab="pigman"}
local function state()
    return {home=true,homeDistance=2,speed=6,foodSeconds=300,
        field={action="sow",distance=3,urgency=80},
        resources={kind="pickup",distance=6,urgency=64},
        werepigWithdraw={kind="withdraw",entity=pig,distance=4,urgency=92,seconds=5,reason="leave werepig feeding range"}}
end
local function choose(s,chore,incumbent)
    local ranked=Decision.Rank(s)
    Decision.Sequence(s,ranked,chore,nil,10,incumbent)
    for _,o in ipairs(ranked) do if Decision.MayStart(s,o) then return o end end
end

-- Ahead of the field round and of every resource chore.
local s=state()
assert(choose(s).id=="werepig_withdraw")
-- A committed farm chore still yields.
s=state()
local farm={id="farm",committedAt=0}
assert(choose(s,farm,farm).id=="werepig_withdraw")
-- During a Guide order it may start and goes first after the order itself.
s=state()
s.playerOrder={kind="till",id=3}
local ranked=Decision.Rank(s)
Decision.Sequence(s,ranked)
local seen
for _,o in ipairs(ranked) do if o.id=="werepig_withdraw" then seen=o end end
assert(seen and Decision.MayStart(s,seen),"admitted during a Guide order")
assert(Decision.Precedence(s,seen)==5)
-- It may stop a step in progress, like hound shelter.
assert(Decision.Preempt({id="farm",priority=0},seen))
assert(Tasks.StallExempt("werepig_withdraw") and Tasks.Individual("werepig_withdraw"))
-- Shelter-holding drops work below tier 4 but keeps this.
s=state(); s.holdShelter=true
assert(choose(s).id=="werepig_withdraw")
-- R64: two successful walks put her right back in withdrawal range.
do
    local V={};V.__index=V
    local function pt(x,z)return setmetatable({x=x,z=z},V)end
    function V:DistSq(q)return (self.x-q.x)^2+(self.z-q.z)^2 end
    function V:LengthSq()return self.x^2+self.z^2 end
    function V:Get()return self.x,0,self.z end
    function V.__add(a,b)return pt(a.x+b.x,a.z+b.z) end
    function V.__sub(a,b)return pt(a.x-b.x,a.z-b.z) end
    function V.__mul(a,n)return pt(a.x*n,a.z*n) end
    local function yes()return true end
    local function no()return false end
    local here,at,were=pt(-56.3,255.4),pt(-68.4,275.9),true
    local actor={components={combat={IsAlly=no},locomotor={}},GetPosition=function()return here end}
    pig.components={}
    function pig:HasTag(tag)return tag=="werepig" and were end
    function pig:GetPosition()return at end
    TheWorld={components={},Map={IsAboveGroundAtPoint=yes,IsPassableAtPoint=yes},Pathfinder={IsClear=yes}}
    TheSim={FindEntities=function(_,x,y,z,r)return pt(x,z):DistSq(at)<=r*r and {pig} or {} end}
    TUNING={PIG_TARGET_DIST=16}
    local scale=1
    function SpringCombatMod(n)return n*scale end
    package.loaded.wicker_land_navigation={NearHole=no}
    local routes=require("wicker_survey_routes")
    local function safe(q)return routes.LocalRoute({actor=actor},q) end
    local last=pt(-64,264)
    assert(not safe(last) and safe(pt(-70,251)))
    were=false
    assert(safe(last),"an ordinary pig must release the saved path")
    were=true
    here=last
    assert(safe(pt(-50,264)) and not safe(pt(-68,270)),"allow withdrawal, reject deeper entry")
    here,at=pt(0,0),pt(39,0)
    assert(safe(pt(22,0)),"an unseen pig cannot change the route")
    here=pt(18,0)
    assert(not safe(pt(22,0)),"recheck the endpoint when the pig comes into sight")
    at=pt(42,0)
    assert(safe(pt(22,0)))
    scale=1.25
    assert(not safe(pt(22,0)),"spring changes both decisions")
end
print("werepig withdraw ok")
