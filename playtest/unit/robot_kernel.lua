-- Robot layers: proprioception, homeostasis, governor and learning.
-- Run from the repository root with Lua 5.1. No DST client or world required.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=0
GetTime=function() return now end
SEASONS={WINTER="winter",SUMMER="summer"}
EQUIPSLOTS={HANDS="hands",BODY="body",HEAD="head"}
TUNING={TOTAL_DAY_TIME=480,OVERHEAT_TEMP=70}
TheWorld={state={cycles=0,time=0,phase="day",season="autumn",israining=false,temperature=20},components={}}

local Vitals=require("robot/vitals")
local Homeostasis=require("robot/homeostasis")
local Governor=require("robot/governor")
local Learning=require("robot/learning")
local Perception=require("robot/perception")

local Encounter=require("robot/encounter")
local seen={working=true,health=1,distance=7,reach=4,targeting=true}
assert(Encounter.Classify("pursuit",seen)=="nearby")
assert(Encounter.Classify("mutant_bird",seen)=="nearby")
seen.windup=true
assert(Encounter.Classify("pursuit",seen)=="engaged")
seen.windup,seen.hunting=false,true
assert(Encounter.Classify("pursuit",seen)=="engaged")
local hazard={x=6,z=0,radius=3}
assert(Encounter.Cost(hazard,{x=0,z=0},{x=10,z=0})>Encounter.Cost(hazard,{x=0,z=0},{x=0,z=10}))

local listeners={}
local function actor(stats)
    local a={tags={},components={},listeners={}}
    function a:HasTag(t) return self.tags[t]==true end
    function a:ListenForEvent(e,fn) self.listeners[e]=self.listeners[e] or {}; table.insert(self.listeners[e],fn) end
    function a:PushEvent(e,data) for _,fn in ipairs(self.listeners[e] or {}) do fn(self,data) end end
    a.Transform={GetWorldPosition=function() return stats.x or 0,0,stats.z or 0 end}
    local c=a.components
    c.health={currenthealth=stats.health or 150,maxhealth=150,GetMaxWithPenalty=function() return 150 end,
        GetPenaltyPercent=function() return 0 end}
    c.hunger={current=stats.hunger or 150,max=150}
    c.sanity={current=stats.sanity or 200,max=200}
    c.temperature={current=stats.temp or 30,overheattemp=70,GetCurrent=function(t) return t.current end,
        IsFreezing=function(t) return t.current<0 end,IsOverheating=function(t) return t.current>70 end,
        GetInsulation=function() return 0,0 end}
    c.moisture={m=stats.wet or 0,GetMoisture=function(t) return t.m end,GetMaxMoisture=function() return 100 end,
        GetWaterproofness=function() return 0 end,IsWet=function(t) return t.m>35 end}
    c.locomotor={runspeed=6,GetRunSpeed=function() return 6 end}
    return a,c
end

-- Proprioception: meters, smoothed rates and time-to-critical.
local a,c=actor({hunger=60})
local state={}
local v=Vitals.Read(a,state)
assert(math.abs(v.hunger.pct-.4)<1e-6 and v.hunger.rate==0 and Vitals.TimeTo(v.hunger,0)==math.huge)
now=10; c.hunger.current=59
v=Vitals.Read(a,state)
assert(v.hunger.rate<0 and Vitals.TimeTo(v.hunger,0)<10000,"a draining meter predicts when it empties")
now=11; c.hunger.current=140
v=Vitals.Read(a,state)
assert(v.hunger.rate<0,"a meal is a step change, not a trend")
print("PASS vitals meters, smoothed rates and meal step rejection")

-- Homeostasis: set points match the verified command-survival thresholds.
local function drives(stats,ctx)
    local x=actor(stats)
    return Homeostasis.Evaluate(Vitals.Read(x,{}),ctx)
end
assert(not drives({hunger=150}).commandSurvival)
assert(drives({hunger=.12*150-.5}).commandSurvival,"hunger under 12% admits survival during an order")
assert(drives({health=.4*150-.5}).commandSurvival,"health under 40% admits survival during an order")
local cold,coldWet=drives({temp=6}),drives({temp=6,wet=80})
assert(coldWet.drives.cold.urgency>cold.drives.cold.urgency,"wetness defeats insulation")
local hot,hotWet=drives({temp=66}),drives({temp=66,wet=80})
assert(hotWet.drives.heat.urgency<hot.drives.heat.urgency,"wetness helps in the heat")
assert(drives({hunger=0}).drives.health.urgency>=.8,"starvation raises the health drive")
assert(drives({health=40},{threat={}}).drives.health.urgency==1,"low health under attack must disengage")
-- Safety envelope: orders keep priority unless obeying is likely lethal.
assert(not drives({},{danger="pursuit"}).override,"healthy and attacked: keep following the order")
assert(drives({health=40},{danger="pursuit"}).override)
assert(not drives({},{danger="pond_animals",pressed=false}).override)
assert(drives({},{danger="pond_animals",pressed=true}).overrideKind=="close_pursuit")
for _,held in ipairs({"close_pursuit","health_drop"}) do
    local active,reason=Homeostasis.Hold(held,{override=false},"pond_animals")
    assert(active and reason==held,"a pause between hits must not release the queued order")
    assert(Homeostasis.Hold(reason,{override=false},"pursuit"))
    assert(not Homeostasis.Hold(reason,{override=false},nil),"resume once clear")
end
assert(drives({},{danger="fire"}).override and drives({},{danger="dark"}).override)
assert(not drives({},{danger="cold"}).override and drives({health=60},{danger="cold"}).override)
assert(drives({health=115},{danger="hot"}).override,"temperature damage below 80% health stops the order")
print("PASS homeostasis drives, combination rules and safety envelope")

-- Governor: idle back-off, salient events, stock changes and retry timers.
now=0
local g,b=actor({})
local brain={actor=g,machine=require("wicker_task_state").new(GetTime,function() end)}
local gov=Governor.new(g)
local d=Homeostasis.Evaluate(Vitals.Read(g,{}),{})
assert(gov:ShouldDeliberate(brain,nil,d),"first pass always runs")
gov:Done(brain,true)
assert(gov.backoff==2)
now=1
assert(not gov:ShouldDeliberate(brain,nil,d),"idle and unchanged: skip the full pass")
now=2
assert(gov:ShouldDeliberate(brain,nil,d)); gov:Done(brain,true)
now=3; assert(not gov:ShouldDeliberate(brain,nil,d))
g:PushEvent("itemget",{})
assert(gov:ShouldDeliberate(brain,nil,d),"an inventory change wakes the planner"); gov:Done(brain,true)
for _=1,5 do now=now+gov.backoff; assert(gov:ShouldDeliberate(brain,nil,d)); gov:Done(brain,true) end
assert(gov.backoff==Governor.MaxBackoff)
now=now+1; assert(not gov:ShouldDeliberate(brain,nil,d))
Perception.Bump()
assert(gov:ShouldDeliberate(brain,nil,d),"a container change wakes the planner"); gov:Done(brain,true)
brain.machine:Defer("self_meal",nil,2,"waiting for a meal")
gov:Done(brain,true)
now=now+2; assert(gov:ShouldDeliberate(brain,nil,d),"a parked task's retry time wakes the planner")
assert(gov:ShouldDeliberate(brain,"pursuit",d),"danger always runs the pass")
gov:Done(brain,false); assert(gov.backoff==1,"work resets the back-off")
brain.flight={}; now=now+.1; assert(gov:ShouldDeliberate(brain,nil,d)); brain.flight=nil
-- An interrupted meal leaves no task but the native eat animation can
-- still own the busy tag. Smoke has about five seconds before ignition.
for _,kind in ipairs({"smother","douse"}) do
    brain.observation={flingomatic={kind=kind,urgent=true}}
    gov:Done(brain,true)
    now=now+1
    assert(gov:ShouldDeliberate(brain,nil,d),"recheck the fire on the next heartbeat")
    brain.observation={flingomatic={kind="fuel",urgent=true}}
    gov:Done(brain,true)
    assert(gov.backoff==2,"maintenance alone does not keep the fire alarm active")
end
print("PASS governor back-off, event wake, stock wake, retry timer and danger")

-- Learning: hazard map with decay and a bounded travel penalty.
TheWorld.components.wicker_experience={enabled=true}
assert(Learning.Hazard(10,10)==0 and Learning.TravelPenalty({target={x=10,z=10}})==0)
local h=actor({x=10,z=10})
Learning.Attach(h)
h:PushEvent("attacked",{damage=50,attacker={prefab="hound"}})
h:PushEvent("attacked",{damage=50,attacker={prefab="hound"}})
local fresh=Learning.Hazard(12,12)
assert(fresh>3 and Learning.TravelPenalty({target={x=12,z=12}})>0,"same cell carries the hazard")
assert(Learning.TravelPenalty({target={x=200,z=200}})==0,"other places stay neutral")
TheWorld.state.cycles=3
assert(math.abs(Learning.Hazard(12,12)-fresh/2)<1e-6,"three-day half-life")
for i=1,300 do Learning.MarkHazard(i*40,0,.1) end
local cells=0 for _ in pairs(Learning.Store().hazard) do cells=cells+1 end
assert(cells<=256,"hazard map is bounded")
-- Order durations become an ETA.
local o={kind="till"}
Learning.OrderStarted(o)
TheWorld.state.time=TheWorld.state.time+60/480
Learning.OrderFinished(o,true)
assert(math.abs(Learning.OrderETA("till")-60)<1e-6)
print("PASS learning hazard map, decay, bound and order ETA")

-- Perception: memo on (time, stock version) and terrain-versioned TTL cache.
local calls=0
local owner={}
local function read() return Perception.Memo("t",owner,function() calls=calls+1 return calls end) end
assert(read()==1 and read()==1)
Perception.Bump(); assert(read()==2)
now=now+1; assert(read()==3)
local cache=Perception.TTLCache(5,10)
cache:Set("k",true); assert(cache:Get("k")==true)
Perception.TerrainChanged(); assert(cache:Get("k")==nil)
print("PASS perception memo and terrain cache")

-- The batched ground-hole test must agree with the game's Map:IsPointNearHole.
do
    Vector3=Vector3 or function(x,y,z) return {x=x,y=y,z=z} end
    local holes={}
    local function hole(x,z,outer,inner,override)
        local h={x=x,z=z,_groundhole_outerradius=outer,_groundhole_innerradius=inner,_groundhole_rangeoverride=override}
        h.Transform={GetWorldPosition=function() return h.x,0,h.z end}
        function h:IsValid() return true end
        function h:GetPhysicsRadius(d) return 1.5 end
        function h:GetDistanceSqToPoint(p) return (p.x-h.x)^2+(p.z-h.z)^2 end
        holes[#holes+1]=h
    end
    local queries=0
    TheSim={FindEntities=function(_,x,y,z,r,must)
        queries=queries+1
        local found={}
        for _,h in ipairs(holes) do
            local d=(h.x-x)^2+(h.z-z)^2
            if d<=r*r then found[#found+1]={h=h,d=d} end
        end
        table.sort(found,function(a,b) return a.d<b.d end)
        local out={}
        for i,row in ipairs(found) do out[i]=row.h end
        return out
    end}
    -- The stock implementation, compiled under the game's chunk name.
    local stock=assert(loadstring([[
        local DEPLOY_EXTRA_SPACING=0
        local HOLE_TAGS={"groundhole"}
        local function register(spacing) DEPLOY_EXTRA_SPACING=math.max(spacing,DEPLOY_EXTRA_SPACING) end
        return function(self,pt,range)
            range=range or .5
            for _,hole in ipairs(TheSim:FindEntities(pt.x,0,pt.z,DEPLOY_EXTRA_SPACING+range,HOLE_TAGS)) do
                local radius=(hole._groundhole_outerradius or hole:GetPhysicsRadius(0))+(hole._groundhole_rangeoverride or range)
                local distsq=hole:GetDistanceSqToPoint(pt)
                if distsq<radius*radius then
                    local inner=hole._groundhole_innerradius
                    return (inner==nil) or (distsq>=(inner*inner))
                end
            end
            return false
        end,register]],"@scripts/components/map.lua"))
    local stock,register=stock()
    register(2)
    -- DST runs scripts under strict.lua: reading an undeclared global errors.
    local strict=getmetatable(_G)
    setmetatable(_G,{__index=function(_,k) if k=="DEPLOY_EXTRA_SPACING" then error("undeclared "..k,2) end end})
    local map={IsPointNearHole=stock}
    local Nav=require("wicker_land_navigation")
    hole(0,0,nil,nil,nil)
    hole(3,1,2.5,1,nil)
    hole(-6,4,1,nil,.2)
    hole(20,-20,3,2,nil)
    math.randomseed(7)
    local mismatches,checked=0,0
    for i=1,2000 do
        now=now+(i%50==0 and .1 or 0)
        local p={x=math.random()*60-30,z=math.random()*60-30}
        local range=i%3==0 and 1 or nil
        local q0=queries
        local want=stock(map,p,range)
        queries=q0
        if Nav.NearHole(map,p,range)~=want then mismatches=mismatches+1 end
        checked=checked+1
        -- Prefabs raise the private spacing while the world runs.
        if i==1000 then register(3.5) end
    end
    assert(mismatches==0,"batched hole test disagrees with the stock test "..mismatches.." times")
    -- Route sampling within one frame: one area query covers a 40-unit walk.
    now=now+.1
    local before=queries
    for i=0,400 do
        local p={x=-20+i*.1,z=5+math.sin(i/20)}
        assert(Nav.NearHole(map,p)==stock(map,p))
        queries=queries-1
    end
    assert(queries-before<=1,"one area query serves a whole route ("..(queries-before).." queries)")
    local scripted={IsPointNearHole=function() return true end}
    assert(Nav.NearHole(scripted,{x=0,z=0})==true,"a replaced IsPointNearHole is still honoured")
    setmetatable(_G,strict)
end
print("PASS batched ground-hole test matches the stock test")

-- Safety hysteresis: once safety takes over for a danger, flicker in the
-- health trend must not hand her back to the order while the danger lasts.
do
    local H=require("robot/homeostasis")
    local on={override=true,overrideKind="cold"}
    local off={override=false}
    local o,held=H.Hold(nil,on,"cold")
    assert(o and held=="cold")
    o,held=H.Hold(held,off,"cold")
    assert(o and held=="cold","still freezing: keep safety in control")
    o,held=H.Hold(held,off,nil,true)
    assert(o and held=="cold","barely above freezing: keep control")
    o,held=H.Hold(held,off,nil)
    assert(not o and held==nil,"warm again: release to the order")
    o,held=H.Hold("injured_pursuit",off,"pursuit")
    assert(o and held=="injured_pursuit")
    o,held=H.Hold("cold",{override=true,overrideKind="dark"},"dark")
    assert(o and held=="dark","a new danger takes over with its own reason")
    print("PASS safety override holds until its danger clears")
end
