-- The trade and decision modules are real. Native sight, the player action
-- picker, the clock and a delayed Pig King payout are the fixture boundaries.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local points={}
points.__index=points
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},points) end
function points.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function points.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function points.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function points:LengthSq() return self.x^2+self.z^2 end
function points:DistSq(p) return (self-p):LengthSq() end
function points:Dist(p) return math.sqrt(self:DistSq(p)) end
function points:GetNormalized() return self*(1/math.sqrt(self:LengthSq())) end
local function yes() return true end
local function no() return false end
function Class(init)
    local c={};c.__index=c
    return setmetatable(c,{__call=function(_,...) local x=setmetatable({},c);init(x,...);return x end})
end
local now=15
function GetTime() return now end
function BufferedAction(actor,v,action,item,pt) return {action=action,target=v,point=pt} end
ACTIONS={WALKTO={},GIVE={}}
TUNING={TOTAL_DAY_TIME=480}
package.loaded.cooking={}
local Trade=require("wicker_trade")
local Decision=require("wicker_decision")
local Saver=require("components/wicker_survivor")
local ready=true
require("wicker_rations").PerishRate=function() return 1 end
require("wicker_rations").Plan=function(_,seconds,trip)
    assert(seconds>0 and trip.id=="gold_trade")
    return {kind=ready and "ready" or "wait",trip=trip,seconds=seconds}
end

local home=Vector3(0,0,0)
local actor={p=home,components={locomotor={GetRunSpeed=function() return 6 end}}}
function actor:GetPosition() return self.p end
function actor:IsNear(v,dist) return self.p:DistSq(v:GetPosition())<dist^2 end
local model={Predict=function(_,_,metric,estimate) return estimate end,observed={}}
function model:RecordMetric(key,metric,value) self.observed[metric]=value end
local clock={daylight=200,GetTimeUntilPhase=function(c) return c.daylight end}
TheWorld={state={isday=true,cycles=0},net={components={clock=clock}},components={wicker_experience=model}}
local state=Saver(TheWorld)
TheWorld.components.wicker_survivor=state
local kingPos=Vector3(130,0,0)
local king={prefab="pigking",valid=true,GUID=11,components={},GetPosition=function() return kingPos end}
function king:IsValid() return self.valid end
local eggCount,goldCount,goldGoal,eggReserve=3,0,1,2
local egg={prefab="bird_egg",IsValid=yes,components={
    tradable={goldvalue=1},perishable={perishremainingtime=100, GetPercent=function(c) return c.perishremainingtime/200 end},
    inventoryitem={owner=actor,GetGrandOwner=function(c) return c.owner end}}}
king.components.trader={AbleToAccept=function(_,v,g)
    assert(g==actor and actor:IsNear(king,25),"remote trader inspected")
    return v==egg
end,WantsToAccept=yes}
actor.components.inventory={Has=function(_,name,n)
    local count=name=="bird_egg" and eggCount or name=="goldnugget" and goldCount or 0
    return count>=n,count
end}
local gold={prefab="goldnugget",components={inventoryitem={}},IsValid=yes}
local drop
TheSim={FindEntities=function(_,x,y,z,radius,tags)
    local at=Vector3(x,0,z)
    if tags[1]=="king" then
        assert(at:DistSq(actor.p)==0 and radius<=24,"observation must be actor-local")
        return king.valid and at:DistSq(kingPos)<=radius^2 and {king} or {}
    end
    assert(tags[1]=="_inventoryitem" and at:DistSq(actor.p)<=24^2,"remote payout observation")
    return drop and {drop} or {}
end}
local queued,gives,homeward=nil,0,0
local h={actor=actor,nearby={},available=yes,submit=function(action) queued=action end}
function h:target(name,fallback) return name=="goldnugget" and goldGoal or name=="bird_egg" and eggReserve or fallback end
function h:reserved(name) return name=="bird_egg" and eggReserve or 0 end
function h:counts() return {bird_egg=eggCount,goldnugget=goldCount} end
function h:eachStock(visit) if eggCount>0 then visit(egg,true) end end
function h:action(v,wanted,item,valid,settled)
    assert(v==king and wanted==ACTIONS.GIVE and item==egg and valid())
    queued={commit=function()
        if not valid() then return false end
        eggCount,gives=eggCount-1,gives+1
        assert(settled());drop=gold
        return true
    end}
    return true
end
function h:pickup(v,valid,settled) assert(v==drop);drop=nil;goldCount=goldCount+1;settled(1);return true end
function h:homeward(p) assert(p==home);homeward=homeward+1;actor.p=p;return true end
local function tick(t)
    now=now+(t or 1)
    TheWorld.state.time=now/TUNING.TOTAL_DAY_TIME
    return {home=home,homeDistance=actor.p:Dist(home),counts=h:counts(),speed=6,foodSeconds=200,
        rationPlan=function(s,trip) return require("wicker_rations").Plan(h,s,trip) end}
end
local function reload()
    local data=state:OnSave()
    state=Saver(TheWorld);state:OnLoad(data);state:LoadPostPass({})
    TheWorld.components.wicker_survivor=state
    h.kingSight=nil
end
local function observe(t) local s=tick(t);s.exchange=Trade.Observe(h,s);return s,s.exchange end
local s,p=observe()
assert(not p and not state.pigKing,"home gold demand cannot reveal an unexplored village")
actor.p=Vector3(120,0,0);Trade.Remember(h)
assert(state.pigKing.x==130)
actor.p=home;reload()
assert(state.pigKing.x==130 and not h.kingSight)
clock.daylight=12
assert(not select(2,observe()),"daylight must cover the return leg")
clock.daylight=200
egg.components.perishable.perishremainingtime=15
assert(not select(2,observe()),"not enough shelf life for the outbound leg")
egg.components.perishable.perishremainingtime=100
s,p=observe()
assert(p.stage=="outbound" and not p.entity and p.roundTrip>p.eta and p.tile.x==130)
ready=false
for _,o in ipairs(Decision.Rank(s)) do assert(o.id~="gold_trade","coordinate-only outbound travel still needs rations") end
assert(not Trade.Work(h,s,p) and not state.exchange)
ready=true
assert(Decision.Rank(s)[1].id=="gold_trade" and Trade.Work(h,s,p))
assert(queued.action==ACTIONS.WALKTO and not queued.target and queued.validfn())
local destination=queued.point
actor.p=Vector3(70,0,0);reload()
s,p=observe(8)
assert(p.stage=="outbound" and state.exchange.spent==0 and gives==0 and Trade.Work(h,s,p))
actor.p=destination
s,p=observe(16)
assert(p.entity==king and Trade.Work(h,s,p))
eggReserve=3
assert(not queued.commit(),"last-minute team reservation must stop native GIVE")
eggReserve=2
assert(queued.commit() and state.exchange.phase=="await_reward" and gives==1)
reload()
s,p=observe()
assert(Trade.Work(h,s,p) and goldCount==1 and gives==1)
s,p=observe()
assert(Trade.Work(h,s,p) and homeward==1)
s,p=observe(23)
assert(Trade.Work(h,s,p)=="completed" and not model.observed.roundtrip and state.lastExchange.received==1)

-- An uninterrupted sample includes the remembered walk from home (not just
-- the visible GIVE) and the whole return. Interrupted samples cannot train it.
goldGoal=2;eggCount=3
s,p=observe(2)
assert(Trade.Work(h,s,p));actor.p=queued.point
s,p=observe(25)
assert(Trade.Work(h,s,p) and queued.commit())
s,p=observe()
assert(Trade.Work(h,s,p) and goldCount==2)
s,p=observe()
assert(Trade.Work(h,s,p) and homeward==2)
s,p=observe(26)
assert(Trade.Work(h,s,p)=="completed" and model.observed.outbound>=25 and model.observed.roundtrip>model.observed.outbound)

-- The known site can disappear while the robot is away. Clear it on local
-- inspection, keep the egg and return; no further retries to the empty site.
goldGoal=3;eggCount=3
s,p=observe(2)
assert(Trade.Work(h,s,p) and p.stage=="outbound")
king.valid=false
actor.p=queued.point
s,p=observe(20)
assert(not state.pigKing and p.reason=="return" and Trade.Work(h,s,p))
s,p=observe(20)
assert(Trade.Work(h,s,p)=="failed" and eggCount==3 and gives==2 and homeward==3)
assert(not select(2,observe(90)),"do not repeat a trip to a disproved location")
print("PASS discovered-only Pig King route, reloaded outbound and receipt, actual GIVE, reserves, lost village and return")

-- Day 258: a cage with an ordinary bird can be lit but inside a zone
-- rejected by native travel. Do not count a future egg from that cage.
do
    actor.p=home
    local unsafe={[4]="brightshade"}
    local dark={}
    require("wicker_route_hazards").At=function(x,z) return unsafe[x] end
    require("wicker_dark").WorkAccess=function(_,v) return not dark[v] end
    TheSim.FindEntities=function() return {} end
    local function cage(x)
        return {prefab="birdcage",GUID=x,IsValid=yes,GetPosition=function() return Vector3(x,0,0) end,
            components={occupiable={GetOccupant=function() return {HasTag=no} end},
                trader={AbleToAccept=yes,WantsToAccept=yes}}}
    end
    local near,far=cage(4),cage(8)
    local meat={prefab="monstermeat",GUID=71,IsValid=yes,components=egg.components}
    function h:counts() return {monstermeat=1} end
    function h:eachStock(fn) fn(meat,true) end
    h.nearby={near,far}
    local choice=assert(Trade.FoodExchange(h,tick()))
    assert(choice.entity==far and #choice.variants==1,"a hazardous cage must not be offered")
    unsafe[8]="electric fence"
    assert(not Trade.Work(h,tick(),choice) and not state.exchange)
    assert(not Trade.FoodInput(h,home,meat) and not Trade.FoodExchange(h,tick()))
    unsafe[4]=nil
    dark[near]=true
    assert(not Trade.FoodCage(h,home))
    dark[near]=nil
    assert(Trade.FoodExchange(h,tick()).entity==near)
end
print("PASS meal exchange checks changing hazards and light before offering or giving meat")
