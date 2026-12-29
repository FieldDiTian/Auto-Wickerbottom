-- Run from the repository root. Use native action IDs and component transitions.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Water=require("wicker_farm_water")
-- The scenarios below change ponds, animals and phases without advancing the
-- clock. Give every planning call a fresh stock version so the per-frame trip
-- memo stays out of the way; the memo itself is tested at the end.
local Perception=require("robot/perception")
local stockVersion=Perception.Version
local memoOff=true
Perception.Version=function() if memoOff then Perception.Bump() end return stockVersion() end
local function yes() return true end
local function no() return false end
local point={};point.__index=point
function Vector3(x,y,z) return setmetatable({x=x,y=y,z=z},point) end
function point:Get() return self.x,self.y,self.z end
function point:DistSq(v) return (self.x-v.x)^2+(self.z-v.z)^2 end
function point:Dist(v) return math.sqrt(self:DistSq(v)) end
function point:LengthSq() return self.x^2+self.z^2 end
function point:GetNormalized() local n=math.sqrt(self:LengthSq());return Vector3(self.x/n,0,self.z/n) end
function point.__add(a,b) return Vector3(a.x+b.x,0,a.z+b.z) end
function point.__sub(a,b) return Vector3(a.x-b.x,0,a.z-b.z) end
function point.__mul(a,n) return Vector3(a.x*n,0,a.z*n) end
function SpringCombatMod(n) return n end
TUNING={FROG_TARGET_DIST=4,LUNARFROG_TARGET_DIST=4,TORCH_RADIUS={1,2},TOTAL_DAY_TIME=480}
EQUIPSLOTS={HANDS="hands",HEAD="head"}
ACTIONS={FILL={id="FILL"},POUR_WATER_GROUNDTILE={id="POUR_WATER_GROUNDTILE"},WALKTO={id="WALKTO"},EQUIP={id="EQUIP"}}
local time=0
function GetTime() return time end
local wet=false
local untilPhase={dusk=180,night=210,day=300}
local blockEast=false
TheWorld={HasTag=no,state={isday=true},components={farming_manager={IsSoilMoistAtPoint=function()return wet end}},
    net={components={clock={GetTimeUntilPhase=function(_,phase)return untilPhase[phase] end}}},
    Map={IsPassableAtPoint=yes,IsAboveGroundAtPoint=yes,IsPointNearHole=no},
    Pathfinder={IsClear=function(_,ax,ay,az,bx) return not blockEast or math.max(ax,bx)<15 end}}
local entities,stock,seq={},{},0
local function ent(name,x,z,tags)
    seq=seq+1
    local v={prefab=name,GUID=seq,components={},pos=Vector3(x,0,z),tags=tags or {}}
    function v:IsValid() return not self.removed end
    function v:GetPosition() return self.pos end
    function v:IsAsleep() return self.dormant or false end
    function v:HasTag(tag)return self.tags[tag] or false end
    function v:GetPhysicsRadius()return self.tags.pond and 1.95 or .5 end
    if name=="frog" or name=="lunarfrog" or name=="mosquito" then
        v.components.health={IsDead=function()return v.dead end}
        v.components.sleeper={IsAsleep=function()return v.asleep end}
        v.components.freezable={IsFrozen=function()return v.frozen end,IsThawing=function()return v.thawing end,
            GetTimeToWearOff=function()return v.wear end,ResolveWearOffTime=function(_,n)return n end,wearofftime=10}
        if name=="mosquito" then v.components.inventoryitem={IsHeld=function() return v.held end} end
    end
    entities[#entities+1]=v
    return v
end
TheSim={FindEntities=function(_,x,y,z,r,all,exclude,any)
    local result={}
    for _,v in ipairs(entities) do
        local matches=not all or v:HasTag(all[1])
        if matches and any then
            matches=false
            for _,tag in ipairs(any) do if v:HasTag(tag) then matches=true;break end end
        end
        if v:IsValid() and matches and v:GetPosition():Dist(Vector3(x,0,z))<=r then result[#result+1]=v end
    end
    return result
end}
local function pond(name,x,child)
    local v=ent(name,x,0,{pond=true,watersource=true})
    v.components.watersource={available=true}
    v.components.childspawner={childname=child,maxchildren=3,childreninside=1,spawning=false}
    return v
end
local actor=ent("wickerbottom",0,0)
actor.IsInLight=no
TheSim.GetLightAtPoint=function()return 0 end
local inv={equipslots={},CanAcceptCount=function()return 1 end,GetEquippedItem=function(i,slot)return i.equipslots[slot] end}
actor.components={inventory=inv,locomotor={GetRunSpeed=function()return 6 end}}
function inv:Has(name)
    local n=0
    for _,e in ipairs(stock) do if e[2] and e[1].prefab==name then n=n+1 end end
    return n>0,n
end
local reserve={}
local tile=Vector3(0,0,2)
local h={actor=actor,materialHome=actor.pos,nearby={},available=yes,reserved=function(_,n)return reserve[n] or 0 end}
function h:eachStock(fn) for _,row in ipairs(stock) do fn(row[1],row[2]) end end
local pending
function BufferedAction(doer,target,action,item,pos)
    return {doer=doer,target=target,action=action,invobject=item,pos=pos,
        GetActionPoint=function(a)return a.pos end}
end
function h.submit(action)
    assert(action.doer==actor and not action.target and action.action==ACTIONS.WALKTO)
    pending={kind=action.action,step=action.wickerStep,point=action:GetActionPoint(),source=action.wickerRouteSource,
        valid=function()return not action.validfn or action.validfn(action) end}
end
function h:fetch(n,count,valid,exact)
    if not valid() then return false end
    pending={kind="take",name=n,count=count,valid=valid,exact=exact};return true
end
function h:craft(n,valid)
    if not valid() then return false end
    pending={kind="build",name=n,valid=valid};return true
end
function h:action(target,kind,can,valid,settled)
    if not valid() then return false end
    pending={target=target,kind=kind,can=can,valid=valid,settled=settled};return true
end
function h:point(pt,can,kind,valid,settled) return self:action(pt,kind,can,valid,settled) end
function h:inventoryAction(v,kind,valid,label)
    if not valid() then return false end
    pending={can=v,kind=kind,step=label,valid=valid};return true
end
local function can(n,name)
    local v=ent(name or "wateringcan",0,0,{wateringcan=true,usesdepleted=n==0})
    v.components.fillable={acceptsoceanwater=false}
    v.components.wateryprotection={addwetness=20}
    v.components.finiteuses={n=n,total=40,GetUses=function(f)return f.n end}
    return v
end
local crop=true
local spent=0
local function work() return Water.Work(h,tile,function() return crop and not wet end,function(n) spent=spent+n end) end
local frogPond=pond("pond",34,"frog")
local swamp=pond("pond_mos",-38,"mosquito")
local empty=can(0)
stock={{empty,true}}
local s=Water.Supplies(h)
assert(s.can and s.water==0 and s.refill)
assert(work() and pending.kind==ACTIONS.FILL and pending.can==empty and pending.target==swamp,"day excludes spawning frogs")
assert(not pending.settled(),"the action alone did not add water")
-- Returning mosquitoes retain a native search radius of 20, even off the path.
local insect=ent("mosquito",-38,15,{mosquito=true})
assert(not pending.valid() and not work(),"reject the trip before the returning mosquito enters melee range")
insect.removed=true
untilPhase.dusk=4
assert(not work(),"avoid a swamp pond when mosquitoes will emerge during the trip")
untilPhase.dusk=180
TheWorld.state.isday=false
TheWorld.state.isdusk=true
assert(work() and pending.target==frogPond,"dusk makes the frog pond the viable source")
local frog=ent("frog",34,5,{frog=true})
assert(not pending.valid() and not work(),"a frog which has not returned can still block the route")
frog.removed=true
blockEast=true
assert(not work(),"no traversable path to the bank")
blockEast=false
frogPond.components.watersource.available=false
assert(not work(),"a frozen pond cannot be used")
frogPond.components.watersource.available=true
assert(work())
wet=true
assert(not pending.valid() and not work(),"teammate watering during the outward trip cancels the fill")
wet=false
assert(work())
empty.components.finiteuses.n=8
assert(pending.settled() and not pending.valid())
assert(work() and pending.target==tile and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE)
do
    local function auto() return Water.Work(h,tile,yes,nil,true) end
    local level=empty.components.finiteuses
    TheWorld.state.issummer,h.fireCan=true,empty
    level.n=6
    assert(auto() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and pending.valid())
    level.n=5
    assert(not pending.valid(),"recheck the reserve before pouring")
    assert(auto() and pending.kind==ACTIONS.FILL and pending.valid() and not pending.settled())
    level.n=6
    assert(pending.settled(),"confirm a partial refill by the real water level")
    level.n=5
    local other=can(3,"premiumwateringcan")
    stock={{empty,true},{other,false}}
    assert(auto() and pending.kind=="take" and pending.exact(other))
    stock={{empty,true}}
    assert(work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and pending.valid())
    TheWorld.state.issummer=nil
    assert(auto() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE)
    h.fireCan,level.n=nil,8
    assert(work())
end
assert(not pending.settled(),"no credited water without a charge spent and actually moist soil")
empty.components.finiteuses.n=7
assert(not pending.settled())
wet=true
assert(pending.settled() and spent==1 and not work(),"one settled pour, no second pour")
wet=false
crop=false
assert(not work())
crop=true
empty.components.finiteuses.n=0
local full=can(6,"premiumwateringcan")
stock={{empty,true},{full,false}}
assert(work() and pending.kind=="take" and pending.exact(full),"use filled storage before walking to a pond")
reserve.premiumwateringcan=1
assert(not pending.valid() and work() and pending.kind==ACTIONS.FILL and pending.can==empty)
reserve.premiumwateringcan=0
stock={}
assert(work() and pending.kind=="build","only craft a can for an actually reachable source and dry plot")
stock={{empty,true}}
assert(not pending.valid(),"a newly available empty can avoids a duplicate build")
TheWorld.state.isnight=true
assert(not work(),"without return light a night-time pond trip is deferred")
TheWorld.state.isnight=false
-- Two legal wells: after the selected bank is blocked, the other is chosen.
frogPond.components.childspawner.maxchildren=0
swamp.components.childspawner.maxchildren=0
assert(work() and pending.target==frogPond)
blockEast=true
assert(not pending.valid() and work() and pending.target==swamp)
stock={{full,false}}
inv.CanAcceptCount=function()return 0 end
h.needRoom=function(_,v) assert(v==full); pending="room" end
assert(not work() and pending=="room","make room for a stored can before crafting")
-- Winter ice can top up a native can by one use when neither bank works.
frogPond.frozen,swamp.frozen=true,true
inv.CanAcceptCount=function()return 1 end
local ice=ent("ice",0,0,{watersource=true})
ice.components.inventoryitem={}
ice.components.watersource={available=true,override_fill_uses=1}
stock={{empty,true},{ice,false}}
TheWorld.state.iswinter=false
assert(not work() and not Water.Supplies(h).ice,"no ice for the can outside winter")
TheWorld.state.iswinter=true
do
    assert(not Water.NearbySpring(h),"ice and frozen ponds do not qualify")
    local home=h.materialHome
    for _,name in ipairs({"hermithotspring","hotspring"}) do
        local spring=ent(name,-48,0,{watersource=true})
        spring.components.watersource={available=true}
        h.nearby={spring}
        assert(Water.NearbySpring(h) and work() and pending.kind==ACTIONS.FILL and pending.target==spring,name)
        spring.components.watersource.available=false
        assert(not Water.NearbySpring(h) and not pending.valid(),"empty spring cancels refill")
        spring.components.watersource.available=true
        spring.pos=Vector3(-49,0,0)
        actor.pos=spring.pos
        assert(not Water.NearbySpring(h),"range is measured from home even while at the spring")
        actor.pos=home
        spring.removed=true
        h.waterOutbound=nil
    end
    h.nearby={}
end
do
    -- A spring in a distant work plot the player added: winter watering
    -- uses it, planning the trip with her long-range A* and walking it.
    local Route=require("wicker_long_route")
    local saved=stock
    local full=can(0)
    stock={{full,true}}
    local spring=ent("hotspring",-160,0,{watersource=true})
    spring.components.watersource={available=true}
    h.nearby={}
    assert(not Water.NearbySpring(h),"a far spring outside any work plot does not count")
    TheWorld.components.wicker_hearth={areas={{x=-160,z=0,r=16}}}
    h.nearby={}
    assert(Water.NearbySpring(h),"a spring inside a work plot counts however far")
    local function autonomous() return Water.Work(h,tile,function() return crop and not wet end,nil,true) end
    pending=nil
    for _=1,200 do
        if autonomous() and pending and pending.kind==ACTIONS.FILL then break end
        Route.Pump()
    end
    assert(pending and pending.kind==ACTIONS.FILL and pending.target==spring and pending.valid(),"fill at the far spring")
    assert(h.waterOutbound.far and h.waterOutbound.seconds>160/6,"the trip uses the walking length")
    -- The actuator completed only the waypoint. A new route might take
    -- several ticks and the plant may be about to change stage.
    actor.pos=Vector3(-158,0,0)
    local lookup=Water.Source
    Water.Source=function() error("must not rediscover the spring at the bank") end
    TheWorld.Map.GetEntitiesOnTileAtPoint=function()
        local v={IsValid=yes,HasTag=no,plant_def={},components={growable={targettime=time+.2}}}
        return {v}
    end
    assert(Water.SpringTrip(h,h.materialHome)==tile and autonomous())
    assert(pending.kind==ACTIONS.FILL and pending.target==spring and pending.valid())
    assert(not pending.settled() and h.waterOutbound,"a walk or an empty can is not a fill receipt")
    full.components.finiteuses.n=40
    assert(pending.settled() and h.waterReturn.far)
    assert(Water.SpringTrip(h,h.materialHome)==tile and autonomous() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and pending.valid(),"carry the water back along her long route")
    Water.Source=lookup
    TheWorld.Map.GetEntitiesOnTileAtPoint=nil
    actor.pos=h.materialHome
    full.components.finiteuses.n=39
    wet=true
    assert(pending.settled() and not h.waterGoal and not h.waterReturn)
    wet=false
    full.components.finiteuses.n=0
    assert(autonomous() and h.waterOutbound)
    spring.components.watersource.available=false
    assert(not pending.valid() and not Water.SpringTrip(h,h.materialHome) and not h.waterOutbound)
    spring.components.watersource.available=true
    assert(autonomous())
    wet=true
    assert(not Water.SpringTrip(h,h.materialHome) and not h.waterGoal,"another player watered the crop")
    wet=false
    assert(work() and not Water.SpringTrip(h,h.materialHome),"a Guide order does not bind autonomous farming")
    spring.removed=true
    TheWorld.components.wicker_hearth=nil
    h.waterOutbound,h.waterReturn,h.nearby=nil,nil,{}
    stock=saved
end
assert(work() and pending.kind=="take" and pending.count==1 and pending.exact(ice))
reserve.ice=1
assert(not pending.valid() and not work(),"a teammate's last reserved ice is kept")
reserve.ice=0
stock[2][2]=true
assert(work() and pending.kind==ACTIONS.FILL and pending.target==empty and pending.can==ice)
empty.components.finiteuses.n=1
assert(not pending.settled(),"the consumable input must also have left the pack")
stock[2]=nil
assert(pending.settled() and work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE)
empty.components.finiteuses.n=0; wet=true
assert(pending.settled() and not work(),"one piece of ice waters one dry tile")
-- A stack of ice is fetched in one trip and poured in until the can is full
-- or the spare ice runs out, not one piece per trip.
wet=false
local pile=ent("ice",0,0,{watersource=true})
pile.components.inventoryitem={}
pile.components.watersource={available=true,override_fill_uses=1}
pile.components.stackable={StackSize=function() return pile.size end}
pile.size=5
empty.components.finiteuses.n=0
stock={{empty,true},{pile,false}}
assert(work() and pending.kind=="take" and pending.count==5 and pending.exact(pile),"fetch the whole spare stack at once")
stock[2][2]=true
local before=inv.Has
inv.Has=function(_,name)
    if name=="ice" then return pile.size>0,pile.size end
    return before(inv,name)
end
for i=1,5 do
    assert(work() and pending.kind==ACTIONS.FILL and pending.can==pile,"fill "..i)
    empty.components.finiteuses.n=empty.components.finiteuses.n+1
    pile.size=pile.size-1
    if pile.size==0 then stock[2]=nil end
    assert(pending.settled(),"fill "..i.." settled")
end
assert(work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and empty.components.finiteuses.n==5,"pour once the spare ice is used up")
inv.Has=before
empty.components.finiteuses.n=0;wet=true;h.iceTopUp=nil
TheWorld.state.iswinter=false
print("PASS water: native fill/pour, spawn phases, route changes, interrupted care, reserves and no duplicate can")

-- Geometry is implemented by the fixture independently of the planner. The
-- wall crosses both direct legs. Rocks block the pond's west-facing shore.
frogPond.removed,swamp.removed=true,true
local bank=pond("pond",30,"frog");bank.components.childspawner.maxchildren=0
h.nearby={bank}
actor.pos,tile=Vector3(0,0,0),Vector3(0,0,2)
wet=false;stock={{empty,true}};empty.components.finiteuses.n=0
local startSpent=spent
local function blocked(x,z)
    return x>=11 and x<=13 and math.abs(z)<=4 or
        x<30 and x>=27 and math.abs(z)<1.05 or (x-30)^2+z*z<1.9^2
end
local function clear(a,b)
    local steps=math.max(1,math.ceil(a:Dist(b)/.12))
    for i=0,steps do
        local r=i/steps
        if blocked(a.x+(b.x-a.x)*r,a.z+(b.z-a.z)*r) then return false end
    end
    return true
end
function TheWorld.Map:IsPassableAtPoint(x,_,z) return not blocked(x,z) end
function TheWorld.Pathfinder:IsClear(ax,ay,az,bx,by,bz,caps)
    if caps.ignorewalls and caps.allowocean then return true end
    return clear(Vector3(ax,0,az),Vector3(bx,0,bz))
end
assert(not clear(actor.pos,Vector3(27.25,0,0)) and not clear(Vector3(30,0,2.7),tile))
local function nativeBank()
    local from,q=actor:GetPosition(),bank:GetPosition()
    local radius=bank:GetPhysicsRadius()+actor:GetPhysicsRadius()+.25
    if from:Dist(q)<=radius+.01 then return from end
    return q+(from-q):GetNormalized()*radius
end
local function legDistance(a,b,q)
    local d=b-a
    local t=d:LengthSq()>0 and math.max(0,math.min(1,((q.x-a.x)*d.x+(q.z-a.z)*d.z)/d:LengthSq())) or 0
    return (a+d*t):Dist(q)
end
local interrupted={};local legs={bank=0,field=0};local fills,pours=0,0
local function threat(label,name,pos,range)
    local original=pending
    local v=ent(name,pos.x,pos.z,{[name]=true})
    assert(not original.valid(),label.." must cancel when a new "..name.." reaches it")
    -- A different safe approach, if available now, may be issued. It cannot
    -- simply reissue a leg inside the animal's search radius.
    if work() then
        local dest=pending.kind==ACTIONS.WALKTO and pending.point or pending.kind==ACTIONS.FILL and nativeBank() or tile
        assert(legDistance(actor.pos,dest,pos)>range,label.." retried the hazardous segment")
    end
    assert(empty.components.finiteuses.n==(fills==1 and 8 or 0) and not wet and spent==startSpent)
    v.removed=true;interrupted[label]=true
    assert(work() and pending.valid(),"did not replan "..label.." after the danger cleared")
end
for step=1,20 do
    assert(work() and pending.valid(),"dry crop must remain reachable around the fence")
    local kind=pending.kind
    if kind==ACTIONS.WALKTO then
        local outbound=fills==0
        local label=outbound and "WATER_TO_BANK" or "WATER_TO_FIELD"
        assert(pending.step==label)
        assert(pending.source==(outbound and h.waterOutbound.source or nil),"only a bank approach owns the water source")
        if not interrupted[label] then threat(label,"frog",pending.point,9) end
        if pending.kind==ACTIONS.WALKTO then
            assert(pending.step==label and clear(actor.pos,pending.point),label.." cannot cross a wall or rock")
            legs[outbound and "bank" or "field"]=legs[outbound and "bank" or "field"]+1
            actor.pos=pending.point
        end
    elseif kind==ACTIONS.FILL then
        assert(fills==0 and legs.bank>0 and pending.target==bank and pending.can==empty)
        if not interrupted.fill then threat("fill","mosquito",bank.pos,22) end
        if pending.kind==ACTIONS.FILL then
            local shore=nativeBank()
            assert(clear(actor.pos,shore) and math.abs(shore.z)>=1.05,"vanilla FILL must reach an open side of the pond")
            actor.pos=shore
            assert(not pending.settled())
            empty.components.finiteuses.n=8;assert(pending.settled())
            fills=fills+1
        end
    else
        assert(kind==ACTIONS.POUR_WATER_GROUNDTILE and fills==1 and legs.field>0 and pending.target==tile)
        if not interrupted.pour then threat("pour","mosquito",tile,22) end
        if pending.kind==ACTIONS.POUR_WATER_GROUNDTILE then
            assert(clear(actor.pos,tile),"native POUR cannot cross the wall on its final approach")
            actor.pos=tile;empty.components.finiteuses.n=7
            assert(not pending.settled(),"charge loss alone must not finish the task")
            wet=true;assert(pending.settled())
            pours=pours+1;break
        end
    end
    time=time+1
end
assert(interrupted.fill and interrupted.pour and interrupted.WATER_TO_BANK and interrupted.WATER_TO_FIELD)
assert(fills==1 and pours==1 and spent==startSpent+1 and not work())
print("PASS physical waypoints around a fence, side shore, cancellable fill and return legs, one confirmed pour")

-- Forest ponds use the world-settings component for both child timers. The
-- local ChildSpawner countdowns are still present but no longer tick. Model
-- both forms without resolving the countdown from the world's phase.
local spawnTimer,regenTimer="ChildSpawner_SpawnPeriod","ChildSpawner_RegenPeriod"
local function timedPond(name,x,child,external)
    local v=pond(name,x,child)
    local c=v.components.childspawner
    c.childreninside,c.childrenoutside,c.numchildrenoutside=0,{},0
    c.regening,c.queued_spawn,c.useexternaltimer=true,false,external
    c.timetonextspawn,c.timetonextregen=0,0
    if external then
        local timer={left={[spawnTimer]=0,[regenTimer]=0}}
        function timer:TimerExists(key)return self.left[key]~=nil end
        function timer:ActiveTimerExists(key)return self.left[key]~=nil end
        function timer:TimerEnabled(key)return self:TimerExists(key) end
        function timer:IsPaused(key)
            return key==spawnTimer and not (c.spawning and c.childreninside>0 and not c.queued_spawn)
        end
        function timer:GetTimeLeft(key)return self.left[key] end
        v.components.worldsettingstimer=timer
    end
    return v
end
local function timerState(v,inside,spawnLeft,regenLeft)
    local c=v.components.childspawner
    c.childreninside,c.queued_spawn=inside,false
    if c.useexternaltimer then
        local times=v.components.worldsettingstimer.left
        times[spawnTimer],times[regenTimer]=spawnLeft,regenLeft
        -- The unused local fields intentionally disagree with the running timers.
        c.timetonextspawn=spawnLeft>5 and 0 or 80
        c.timetonextregen=regenLeft>5 and 0 or 80
    else c.timetonextspawn,c.timetonextregen=spawnLeft,regenLeft end
end
bank.removed=true
wet=false;actor.pos=Vector3(0,0,0);tile=actor.pos;empty.components.finiteuses.n=0
TheWorld.Pathfinder.IsClear=yes;TheWorld.Map.IsPassableAtPoint=yes
for _,day in ipairs({true,false}) do
    TheWorld.state.isday,TheWorld.state.isdusk=day,not day
    local id,child=day and "pond" or "pond_mos",day and "frog" or "mosquito"
    local active=timedPond(id,27,child,true)
    local c=active.components.childspawner
    c.spawning=true
    h.nearby={active}
    for _,external in ipairs({true,false}) do
        c.useexternaltimer=external
        for _,inside in ipairs({0,1}) do
            timerState(active,inside,inside==0 and 0 or 60,inside==0 and 60 or 0)
            h.waterOutbound=nil
            assert(Water.Source(h,tile)==active and work() and pending.target==active and pending.valid(),
                "safe active-phase pond with observed growth/spawn time: "..child.." inside="..inside)
            if inside==1 then
                c.queued_spawn=true
                assert(not pending.valid() and not Water.Source(h,tile),"queued child can emerge on approach")
                c.queued_spawn=false
                assert(pending.valid())
            end
            timerState(active,inside,.3,.3)
            assert(not pending.valid() and not work(),"the shortened native timer cancels the buffered trip")
        end
    end
    c.useexternaltimer=true;timerState(active,1,60,60)
    assert(work() and pending.target==active)
    local enemy=ent(child,active.pos.x,4,{[child]=true});c.childrenoutside[enemy.GUID]=enemy;c.numchildrenoutside=1
    assert(not pending.valid() and not Water.Source(h,tile),"a living child at the bank overrides long timers")
    enemy.removed=true;c.childrenoutside={};c.numchildrenoutside=0
    local other=timedPond(day and "pond_mos" or "pond",-27,day and "mosquito" or "frog",true)
    other.components.childspawner.spawning=false;timerState(other,1,60,60)
    h.nearby={active,other}
    assert(Water.Source(h,tile)==other,"comparable round trips prefer the pond outside its active phase")
    active.pos,other.pos=Vector3(6,0,0),Vector3(-43,0,0)
    assert(Water.Source(h,tile)==active,"a short visibly safe trip may win during the pond's usual spawn phase")
    active.removed,other.removed=true,true
end
print("PASS native spawn/regen timing, external vs local timers, queued and visible animals, phase preference versus distance")

-- A genuinely short wait can preserve ice. Only the targeted pond's spawn
-- schedule changes; a living frog or blocked geometry still invalidates it.
TheWorld.state.isday,TheWorld.state.isdusk=true,false
untilPhase.dusk=3
TheWorld.state.iswinter=true
local soon=timedPond("pond",12,"frog",true)
soon.components.childspawner.spawning=true
timerState(soon,1,.3,30)
h.waterOutbound,h.nearby=nil,{soon}
stock={{empty,true},{ice,true}}
local growth=ent("farm_plant_potato",tile.x,tile.z,{farm_plant=true})
growth.plant_def={}
growth.components.growable={targettime=GetTime()+80}
TheWorld.Map.GetEntitiesOnTileAtPoint=function() return {growth} end
local ok,reason,delay,signal=work()
assert(not ok and signal=="farm_water" and delay>0 and reason:find("spawning"),"wait for the imminent safe bank rather than spend ice")
growth.components.growable.targettime=GetTime()+4
assert(work() and pending.can==ice and pending.kind==ACTIONS.FILL and pending.valid(),"urgent growth checkpoint justifies unreserved ice")
growth.components.growable.targettime=GetTime()+80
assert(not pending.valid(),"new growth stage removes the need to spend ice")
growth.components.growable.targettime=GetTime()+4
reserve.ice=1
assert(not work(),"a deadline cannot spend the team's last reserved ice")
reserve.ice=0
TheWorld.state.isday,TheWorld.state.isdusk=false,true
soon.components.childspawner.spawning=false
growth.components.growable.targettime=GetTime()+80
assert(work() and pending.target==soon,"re-observe the actual pond when the safe phase arrives")
growth.components.growable.targettime=GetTime()+4
assert(work() and pending.target==soon and pending.can~=ice,"an open pond fills the whole can: go there even with a growth stage due")
print("PASS brief phase wait versus unreserved ice, growth deadline and final-action recheck")

-- Night departures evaluate what actually lights the whole trip. A lamp in
-- the pack is an EQUIP step, never evidence that the actor is already lit.
TheWorld.state.isday,TheWorld.state.isdusk,TheWorld.state.isnight=false,false,true
actor.IsInLight=yes
local lamp=ent("minerhat",0,0)
lamp.components.inventoryitem={}
lamp.components.fueled={currentfuel=90,rate=1,rate_modifiers={Get=function()return 1 end},
    IsEmpty=function(f)return f.currentfuel<=0 end}
lamp.components.equippable={equipslot="head",IsRestricted=no,IsEquipped=function()return inv.equipslots.head==lamp end}
local shining=true
lamp._light={entity={GetParent=function()return actor end},IsValid=yes,IsAsleep=no,
    Light={IsEnabled=function()return shining end,GetRadius=function()return 3 end,GetCalculatedRadius=function()return 4 end}}
stock={{empty,true},{lamp,true}}
assert(work() and pending.kind==ACTIONS.EQUIP and pending.can==lamp and pending.step=="EQUIP_POND_LIGHT")
lamp.components.fueled.currentfuel=2
assert(not pending.valid() and not work(),"an almost empty hat cannot cover both directions")
lamp.components.fueled.currentfuel=90
local rainHat=ent("eyebrellahat",0,0)
rainHat.components.equippable={equipslot="head"}
rainHat.components.waterproofer={GetEffectiveness=function()return 1 end}
inv.equipslots.head=rainHat;TheWorld.state.israining=true
assert(not work(),"night watering cannot take off needed rain gear")
inv.equipslots.head=nil;TheWorld.state.israining=false
assert(work() and pending.kind==ACTIONS.EQUIP)
inv.equipslots.head=lamp
assert(not pending.valid() and work() and pending.kind==ACTIONS.FILL and pending.target==soon)
shining=false
assert(not pending.valid(),"an equipped but extinguished native emitter cannot guard the trip")
shining=true
actor.pos=Vector3(soon.pos.x-2.7,0,0);empty.components.finiteuses.n=8
assert(pending.settled())
-- A hand lantern goes dark when the can takes the hand: it cannot light a pour.
inv.equipslots.head=nil
local lantern=ent("lantern",0,0)
lantern.components.inventoryitem={}
lantern.components.fueled=lamp.components.fueled
lantern.components.equippable={equipslot="hands",IsRestricted=no,IsEquipped=function()return inv.equipslots.hands==lantern end}
lantern._light=lamp._light
empty.components.equippable={equipslot="hands"}
stock={{empty,true},{lantern,true}}
assert(not (work() and pending.step=="EQUIP_FIELD_LIGHT"),"never light a pour with a lamp in the can's hand")
inv.equipslots.hands=lantern
assert(not (work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE),"a lit hand lantern cannot cover the pour")
inv.equipslots.hands=nil;empty.components.equippable=nil;stock={{empty,true},{lamp,true}}
assert(work() and pending.step=="EQUIP_FIELD_LIGHT" and pending.can==lamp,"recover an interrupted return in darkness")
inv.equipslots.head=lamp
assert(work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and pending.valid())
empty.components.finiteuses.n=7;wet=true
assert(pending.settled())
actor.pos=tile;wet=false;empty.components.finiteuses.n=0;inv.equipslots.head=nil
stock={{empty,true}}
TheWorld.state.isfullmoon=true
TheSim.GetLightAtPoint=function()return .5 end
assert(work() and pending.target==soon,"independently observed full moon needs no head or hand light")
TheSim.GetLightAtPoint=function()return 0 end
assert(not pending.valid() and not work(),"the moon phase alone is insufficient")
TheWorld.state.isfullmoon=false
actor.components.playervision={HasNightVision=yes}
assert(work() and pending.target==soon,"native night vision can cover the route")
actor.components.playervision=nil
local star=ent("stafflight",6,0,{staffstar=true})
local lifetime=25
star.components.timer={GetTimeLeft=function()return lifetime end}
star.Light={IsEnabled=yes,GetCalculatedRadius=function()return 50 end}
star.IsAsleep=no
TheSim.GetLightAtPoint=function()return .5 end
assert(work() and pending.target==soon,"one native fixed emitter covers both legs for long enough")
lifetime=2
assert(not pending.valid() and not work(),"reject a star that will expire before returning")
lifetime=25
TheSim.GetLightAtPoint=function(_,x)return x>4 and x<7 and 0 or .5 end
assert(not work(),"a dark gap makes the otherwise lit direct corridor unsafe")
print("PASS actual equip before leaving and returning, fuel budget, rain gear, moonlight, native night vision and fixed-light corridor")

TheWorld.state.isday,TheWorld.state.isdusk,TheWorld.state.isnight=true,false,false
TheWorld.state.time=.1
untilPhase.dusk=120
timerState(soon,1,60,60);soon.components.childspawner.spawning=true
local quiet=timedPond("pond_mos",-15,"mosquito",true)
quiet.components.childspawner.spawning=false
h.waterOutbound,h.nearby=nil,{soon,quiet}
stock={{empty,true},{ice,true}}
local _,direct=Water.Source(h,tile)
assert(direct.source==quiet,"with time to spare favor a nearly equally close dormant pond")
growth.components.growable.targettime=GetTime()+8.6
assert(work() and pending.target==soon and pending.valid(),"prefer safe pond that meets the stage even when another is quieter")
assert(pending.can~=ice,"a faster safe pond can replace finite ice")

soon.removed,quiet.removed,star.removed=true,true,true
local far=pond("pond",42,"frog");far.components.childspawner.maxchildren=0
h.nearby={far};h.waterOutbound=nil;stock={{empty,true},{lamp,true}}
TheWorld.state.isday,TheWorld.state.isdusk=false,true
TheSim.GetLightAtPoint=function()return .5 end
untilPhase.night=12
growth.components.growable.targettime=GetTime()+120
assert(work() and pending.target==far and pending.kind==ACTIONS.FILL,"start a long dusk trip with the charged lamp packed in daylight")
untilPhase.night=6
assert(not pending.valid() and work() and pending.kind==ACTIONS.EQUIP and pending.can==lamp,
    "buffered travel rechecks dusk and equips before the dark part of the trip")
print("PASS deadline-aware choice among ponds and fuel-saving dusk departure with observed light and a lamp in the pack")

-- The frog is near the shore, inside a separate fenced pen. Only a flyer
-- can cross its walls. The actor can walk from the pond to the farm outside.
local Pond=require("wicker_pond_threat")
local penned=ent("frog",39,3,{frog=true,hostile=true})
penned.components.combat={}
actor.components.combat={IsAlly=no}
actor.pos=Vector3(38,0,0)
local closed=true
local groundChecks,flightChecks=0,0
local function pen(x,z) return x>=38 and x<=40 and z>=2 and z<=4 end
function TheWorld.Pathfinder:IsClear(ax,ay,az,bx,by,bz,caps)
    if caps.allowocean and caps.ignorewalls then flightChecks=flightChecks+1;return true end
    groundChecks=groundChecks+1
    if not closed then return true end
    local first=pen(ax,az)
    local n=math.max(1,math.ceil((math.abs(ax-bx)+math.abs(az-bz))*5))
    for i=1,n do
        local t=i/n
        if pen(ax+(bx-ax)*t,az+(bz-az)*t)~=first then return false end
    end
    return true
end
stock={{empty,true}}
TheWorld.state.isnight,TheWorld.state.isday,TheWorld.state.isdusk=true,false,false
star.removed=false;star.pos=Vector3(20,0,0);lifetime=80
h.waterOutbound=nil
assert(not Pond.Observe(actor) and work() and pending.kind==ACTIONS.FILL and pending.valid(),
    "a reachable lit round trip remains available beside a fenced hostile frog")
closed=false;time=time+1
assert(Pond.Observe(actor)==penned and not pending.valid() and not work(),"an opened pen invalidates the queued fill")
closed=true
assert(work() and pending.valid())
local flyer=ent("mosquito",39,3,{mosquito=true})
assert(not pending.valid() and not work() and flightChecks>0,"a fence that holds a frog does not stop a mosquito")
flyer.held=true
assert(work() and pending.valid(),"a caught mosquito cannot block water collection")
flyer.held=false;assert(not pending.valid(),"a mosquito released at the bank interrupts the trip")
flyer.dead=true;assert(work() and pending.valid())
flyer.dead=false;flyer.dormant=true
assert(pending.valid(),"a simulation-sleeping creature cannot attack")
flyer.dormant=false;assert(not pending.valid(),"recheck after the actual simulation wake")
flyer.removed=true;closed=false
penned.frozen,penned.thawing,penned.wear=true,true,60
assert(work() and pending.valid(),"an actual long remaining freeze can cover the trip")
penned.wear=.3
assert(not pending.valid(),"native final thaw reaches the bank while the actor is still there")
penned.frozen=false;penned.asleep=true
function GetTaskRemaining(task) return task.left end
function DefaultWakeTest() return not TheWorld.state.isnight end
penned.components.sleeper.testtask={left=1}
penned.components.sleeper.waketestfn=DefaultWakeTest
untilPhase.day=90
assert(work() and pending.valid(),"a naturally sleeping frog before a distant dawn leaves the bank available")
untilPhase.day=1
assert(not pending.valid() and not work(),"a native wake check at dawn falls inside the return exposure")
closed=true
assert(work() and pending.valid() and groundChecks>0,"the same imminent wake cannot open the closed pen")
local scratch={}
local checks=groundChecks
assert(not Pond.SegmentThreat(penned,actor.pos,actor.pos,4,6,scratch))
local once=groundChecks
assert(once>checks and not Pond.SegmentThreat(penned,actor.pos,actor.pos,4,6,scratch) and groundChecks==once,
    "duplicate projections share reachability within a single scene")
print("PASS fenced bank and fixed light, actual gate opening, flying/held/dead/sleeping mosquito, dawn wake and thaw before return")

-- The clock's real day/dusk lengths are consulted before valuing a future
-- departure. The star can cover waiting at home but cannot light this route.
penned.removed,far.removed=true,true
actor.pos=tile;closed=false;h.waterOutbound=nil
stock={{empty,true},{ice,true}}
TUNING.SEG_TIME=30
local segs={day=9,dusk=3,night=4}
TheWorld.net.components.clock.OnSave=function() return {segs=segs} end
star.pos=actor.pos;star.Light.GetCalculatedRadius=function()return 10 end;lifetime=90
local swampHome=timedPond("pond_mos",36,"mosquito",true)
h.nearby={swampHome}
local brood=swampHome.components.childspawner
brood.spawning=true;timerState(swampHome,1,.3,30)
local resident=ent("mosquito",35,0,{mosquito=true})
resident.components.homeseeker={home=swampHome}
resident.components.combat={}
brood.childrenoutside[resident]=resident;brood.numchildrenoutside=1
growth.components.growable.targettime=GetTime()+130
for _,dawn in ipairs({18,55}) do
    untilPhase.day=dawn
    local ready,waiting=Water.RefillWindow(h,tile,130)
    local source,route,future=Water.Source(h,tile,130)
    assert(not ready and waiting and not source and not route and future and future.seconds>dawn and future.seconds<130,
        "a known quiet daylight window is only a forecast, "..dawn.."s away")
    local acted,_,delay,signal=work()
    assert(not acted and delay>3 and delay<=dawn+1 and signal=="farm_water","free the farm for available chores while keeping the ice")
end
growth.components.growable.targettime=GetTime()+6
assert(work() and pending.can==ice and pending.valid(),"urgent crop uses unreserved ice rather than awaiting dawn")
growth.components.growable.targettime=GetTime()+130
assert(not pending.valid(),"re-forecast the daylight trip at the actual ice call")
lifetime=3
assert(work() and pending.can==ice,"no confidence in waiting 55 seconds at an expiring light")
lifetime=90
segs.day=0
assert(work() and pending.can==ice,"an all-dark clock cannot supply a forecast daylight trip")
segs.day=9
resident.components.combat.target=actor
assert(not select(3,Water.Source(h,tile,130)),"do not rely on an aggro resident returning home")
resident.components.combat.target=nil
local stray=ent("mosquito",35,1,{mosquito=true})
assert(not select(3,Water.Source(h,tile,130)),"unaffiliated mosquitoes are not recalled by the phase change")
stray.removed=true
TheWorld.state.isnight,TheWorld.state.isday=false,true
untilPhase.night=250;untilPhase.dusk=180
brood.spawning=false
assert(not Water.Source(h,tile,130),"do not leave at dawn while the known mosquito still occupies the bank")
resident.removed=true;brood.childrenoutside={};brood.numchildrenoutside=0
assert(work() and pending.kind==ACTIONS.FILL and pending.target==swampHome,
    "depart by native FILL in actual daylight after observing the bank clear")
print("PASS 18 and 55 second phase waits, real day segments, waiting light versus trip light, urgent ice, resident and stray at departure")

-- The farm requests an encounter only if an otherwise valid round trip is
-- obstructed by this one animal. Combat timing and gear have their own suites.
for _,v in ipairs(entities) do
    if Pond.Kind(v) or v:HasTag("watersource") and not v.components.inventoryitem then v.removed=true end
end
actor.pos=Vector3(0,0,0)
actor.components.combat={IsAlly=no}
h.materialHome=actor.pos
TheWorld.Map.IsPointNearHole=no
TheWorld.Pathfinder.IsClear=yes
TheWorld.state.isday,TheWorld.state.isnight,TheWorld.state.isdusk=true,false,false
untilPhase.night=280;untilPhase.dusk=200
wet=false;crop=true;time=time+1;h.waterOutbound=nil;h.waterReturn=nil;h.waterGoal=nil
local mine=pond("pond",28,"frog")
mine.components.childspawner.maxchildren=0
local solitary=ent("frog",27,3,{frog=true})
solitary.components.combat={}
local myCan=can(0);stock={{myCan,true}}
h.nearby={mine,solitary}
local combat=require("wicker_combat")
local gear=require("wicker_village_gear")
local armed,storedWeapon=false,false
combat.Assess=function(_,v,intent)
    if armed and intent.kind=="clear_pond" and intent.allowed() then return {target=v} end
end
local intended
combat.Encounter=function(h,v,intent)
    if not combat.Assess(h,v,intent) then return false end
    intended=intent
    pending={kind="encounter",target=v,valid=intent.allowed}
    return true
end
gear.Anticipate=function(_,intent)
    if storedWeapon and not armed and intent.threat then return {kind="fetch"} end
end
gear.Prepare=function(h,intent,check)
    if gear.Anticipate(h,intent) and check() then
        pending={kind="fetch_weapon",valid=check};return true
    end
    return false
end
assert(not Water.RefillWindow(h,tile,120) and not work(),"unarmed with no preparation path leaves the blocked pond alone")
storedWeapon=true
assert(Water.Supplies(h).refill and Water.RefillWindow(h,tile,120) and work() and pending.kind=="fetch_weapon")
assert(pending.valid(),"a safe home equipment step checks that the same animal still blocks the crop")
armed=true
assert(work() and pending.kind=="encounter" and pending.target==solitary and intended.allowed())
local safer=pond("pond_mos",-32,"mosquito");safer.components.childspawner.maxchildren=0
h.nearby={mine,solitary,safer}
assert(not intended.allowed() and work() and pending.kind==ACTIONS.FILL and pending.target==safer,
    "an available alternate pond cancels the attack even while the brain has paused the farm")
safer.removed=true;h.waterOutbound=nil;h.nearby={mine,solitary}
assert(work() and pending.kind=="encounter")
local helper=ent("frog",50,4,{frog=true});helper.components.combat={}
assert(not intended.allowed() and not work(),"a second frog within the native shared-aggro range revokes the duel")
helper.removed=true
assert(work() and pending.kind=="encounter")
crop=false;assert(not intended.allowed(),"a teammate watered or harvested the original crop")
crop=true
stock={{myCan,true},{ice,true}};reserve.ice=0
assert(not intended.allowed() and work() and pending.can==ice,"spare ice is an immediately safe alternative")
stock={{myCan,true}}
assert(work() and pending.kind=="encounter")
solitary.dead=true
assert(not intended.allowed() and work() and pending.kind==ACTIONS.FILL and pending.target==mine and pending.valid(),
    "the dead animal's absence unblocks the original native fill")
myCan.components.finiteuses.n=10;assert(pending.settled())
actor.pos=Vector3(25,0,0)
local onField=ent("mosquito",tile.x,tile.z,{mosquito=true});onField.components.combat={};onField.drinks,onField.maxdrinks=1,3
assert(work() and pending.kind=="encounter" and pending.target==onField,"a freshly occupied return route is reconsidered with the full can")
onField.drinks=3;assert(not pending.valid() and not work(),"a mosquito on its final drink makes this clearance unsafe")
onField.drinks=1;assert(work() and pending.kind=="encounter")
onField.dead=true
assert(work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and pending.valid())
local prior=spent
wet=true;myCan.components.finiteuses.n=9
assert(pending.settled() and spent==prior+1 and not h.waterGoal,"only actual wet soil and one spent can use settle the interrupted irrigation")
print("PASS genuinely blocked pond, gear, safer alternate, live social aggro/ice, teammate intervention, cleared FILL and POUR")

-- Inject the stock ground-equipment scanner's observed result. Its owner and
-- route filtering receive their own coverage in the spare gear suite.
do
    local Spare=require("wicker_spare_gear")
    local each,ground=Spare.Each,Spare.Ground
    local spare=can(6)
    local inChest=can(10)
    local gift=can(2)
    local visible=true
    Spare.Each=function(_,score,visit) if visible and score(spare) then visit(spare,score(spare)) end end
    Spare.Ground=function(_,v) return visible and v==spare end
    function h:pickup(v,valid,_,step)
        if not valid() then return false end
        pending={kind=step,target=v,valid=valid};return true
    end
    wet=false;crop=true;actor.pos=Vector3(0,0,0);h.nearby={mine}
    stock={{inChest,false}}
    assert(work() and pending.kind=="PICK_UP_WATERING_CAN" and pending.target==spare)
    stock[#stock+1]={gift,true}
    assert(not pending.valid(),"an unsolicited usable can cancels the pending ground pickup")
    assert(work() and pending.kind==ACTIONS.POUR_WATER_GROUNDTILE and pending.can==gift)
    stock={{inChest,false}}
    assert(work() and pending.kind=="PICK_UP_WATERING_CAN")
    visible=false
    assert(not pending.valid() and work() and pending.kind=="take","a claimed spare falls back to the chest")
    visible=true
    assert(not pending.valid(),"a newly accessible spare cancels the pending withdrawal")
    spare.components.finiteuses.n=0;stock={}
    assert(work() and pending.kind=="PICK_UP_WATERING_CAN","a safe pond makes an empty loose can useful")
    crop=false
    assert(not pending.valid(),"a teammate completing irrigation cancels acquisition")
    Spare.Each,Spare.Ground=each,ground
end
print("PASS direct can gift, safe ground before storage, late pickup/withdrawal cancellation, empty refillable spare")

-- One trip plan per goal, frame and stock version; a two-second planning hint.
do
    memoOff=false
    local queries=0
    local find=TheSim.FindEntities
    TheSim.FindEntities=function(...) queries=queries+1 return find(...) end
    local pondNow=pond("pond",30,nil)
    local function plan() return Water.Source(h,tile) end
    local first=select(2,plan())
    local cost=queries
    assert(cost>0,"the first request plans the trip")
    local again=select(2,plan())
    assert(queries==cost,"the same frame reuses the trip plan")
    assert(first and again and first~=again and first.seconds==again.seconds,"callers receive their own copy")
    again.tile="annotated"
    assert(select(2,plan()).tile~="annotated","a caller's annotation does not leak into the memo")
    Perception.Bump()
    plan()
    assert(queries==2*cost,"a stock change plans again")
    time=time+.1
    plan()
    assert(queries==3*cost,"the next frame plans again")
    h.refillHints=nil
    local ready=Water.RefillHint(h,tile)
    local hinted=queries
    time=time+1
    assert(Water.RefillHint(h,tile)==ready and queries==hinted,"the farm ranker reuses its refill hint")
    time=time+1
    Water.RefillHint(h,tile)
    assert(queries>hinted,"the hint expires after two seconds")
    TheSim.FindEntities=find
    pondNow.removed=true
    memoOff=true
end
print("PASS per-frame trip memo, private plan copies, stock and frame invalidation, two-second refill hint")
