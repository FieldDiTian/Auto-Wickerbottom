local Pond={}
local tags={"frog","mosquito"}
local exclude={"INLIMBO","FX","NOCLICK","playerghost"}
local ground={ignorewalls=false,ignorecreep=true,allowocean=false}
-- Mosquito physics collides with flyers and terrain, not fence posts.
local flying={ignorewalls=true,ignorecreep=true,allowocean=true}
local function mosquitoRange()
    return (SpringCombatMod and SpringCombatMod(20) or 20)+2
end

-- Frogs that fell with the rain (frograin spawns them homeless, persists
-- false); pond frogs carry their pond as home.
function Pond.RainFrog(v)
    if not v or v.prefab~="frog" and v.prefab~="lunarfrog" or v.persists~=false then return false end
    local seeker=v.components.homeseeker
    return not (seeker and seeker.home and seeker.home:IsValid())
end

function Pond.Kind(v)
    if not v then return end
    if v.prefab=="frog" or v.prefab=="lunarfrog" then return "frog" end
    if v.prefab=="mosquito" then return "mosquito" end
end

-- Shared with the farm-water planner. A childspawner describes its possible
-- radius here but triggering an evacuation always requires a live animal.
-- Killing a mosquito by overfeeding starts death -> splat. Its AoE fires
-- on frame 11 of splat, after health has already reached zero.
function Pond.Burst(v)
    if not v or v.prefab~="mosquito" or not v.toofat or not v:IsValid() then return false end
    local sg=v.sg
    local state=sg and sg.currentstate and sg.currentstate.name
    if state=="splat" then return sg:GetTimeInState()<=11*FRAMES end
    return v.components.health and v.components.health:IsDead() or false
end

function Pond.Range(v)
    local kind=Pond.Kind(v) or v and v.components and v.components.childspawner and v.components.childspawner.childname
    if kind=="mosquito" then return Pond.Burst(v) and (TUNING.MOSQUITO_BURST_RANGE+.75) or mosquitoRange() end
    if kind=="frog" then
        local aggro=v.islunar and TUNING.LUNARFROG_TARGET_DIST or TUNING.FROG_TARGET_DIST or 4
        -- A frog from a frog rain has no pond: it never joins a pond's alarm,
        -- and with 12 to 35 of them within 50 m (frograin) the pond margin
        -- would keep her fleeing all rain. Its own retarget range decides.
        if Pond.RainFrog(v) then return aggro+1.5 end
        return 5+aggro
    end
end

function Pond.MaxRange()
    return math.max(mosquitoRange(),5+math.max(TUNING.FROG_TARGET_DIST or 4,TUNING.LUNARFROG_TARGET_DIST or 4))
end

local function wakeIn(v,s)
    -- Both stock pond animals use DefaultWakeTest, including mosquitoes.
    -- The pond's existing childspawner phase describes emergence, not sleep.
    if s.hibernate or not s.testtask or not s.waketestfn then return math.huge end
    local default=s.waketestfn==DefaultWakeTest
    if not default and s.waketestfn~=NocturnalWakeTest then return math.huge end
    local check=math.max(0,GetTaskRemaining(s.testtask))
    if s.waketestfn(v) then return check end
    local clock=TheWorld.net and TheWorld.net.components.clock
    if clock and not TheWorld:HasTag("cave") then
        local phase=default and TheWorld.state.isnight and "day" or not default and TheWorld.state.isday and "dusk"
        if phase then return math.max(check,clock:GetTimeUntilPhase(phase)) end
    end
    return math.huge
end

local function readyIn(v,forecast)
    local c=v.components
    if Pond.Burst(v) then return 0 end
    if not v:IsValid() or not c.health or c.health:IsDead() or v:IsAsleep()
        or c.inventoryitem and c.inventoryitem:IsHeld() then return math.huge end
    local after=0
    local f,s=c.freezable,c.sleeper
    if f and f:IsFrozen() then
        if not forecast then return math.huge end
        after=math.max(0,f:GetTimeToWearOff() or math.huge)
        if not f:IsThawing() and after<math.huge then
            -- Thaw and StartWearingOff each apply the native resistance modifier.
            after=after+f:ResolveWearOffTime(f:ResolveWearOffTime(f.wearofftime))
        end
    end
    if s and s:IsAsleep() then
        if not forecast then return math.huge end
        after=math.max(after,wakeIn(v,s))
    end
    return after
end

local function clear(a,b,caps)
    return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,caps)
end

local function testReach(v,p)
    local a=v:GetPosition()
    local kind=Pond.Kind(v)
    local caps=kind=="mosquito" and flying or ground
    if clear(a,p,caps) then return true end
    -- A bush or the end of one fence is not a complete enclosure.
    local dx,dz=p.x-a.x,p.z-a.z
    local d=math.max(.01,math.sqrt(dx*dx+dz*dz))
    for _,width in ipairs({3,-3,6,-6}) do
        local q=Vector3((p.x+a.x)/2-dz*width/d,0,(p.z+a.z)/2+dx*width/d)
        if clear(a,q,caps) and clear(q,p,caps) then return true end
    end
    return false
end

-- Routes revisit the same bank and field during a single observation.
-- Cache exact coordinate pairs only for this scene, so a moved animal,
-- opened fence or fresh wake state is read by the next buffered-action check.
local function reachable(v,p,points)
    if Pond.Burst(v) then return true end -- the stock AoE crosses fences
    if not points then return testReach(v,p) end
    local column=points[p.x]
    if not column then column={};points[p.x]=column end
    if column[p.z]==nil then column[p.z]=testReach(v,p) end
    return column[p.z]
end

function Pond.SegmentThreat(v,a,b,elapsed,speed,scene)
    if not v:IsValid() then return false end
    local p=v:GetPosition()
    local dx,dz=b.x-a.x,b.z-a.z
    local square=dx*dx+dz*dz
    local t=square>0 and ((p.x-a.x)*dx+(p.z-a.z)*dz)/square or 0
    local near=math.max(0,math.min(1,t))
    local x,z=a.x+near*dx,a.z+near*dz
    local limit=Pond.Range(v)^2
    if (x-p.x)^2+(z-p.z)^2>limit then return false end
    local points=scene[v]
    if not points then points={ready=readyIn(v,true)};scene[v]=points end
    local after=points.ready
    if after==math.huge then return false end
    if after>0 then
        local d=math.sqrt(square)
        local lateral=(p.x-a.x-t*dx)^2+(p.z-a.z-t*dz)^2
        local exit=math.max(0,math.min(d,t*d+math.sqrt(math.max(0,limit-lateral))))
        if after>elapsed+exit/speed+1 then return false end
    end
    if reachable(v,Vector3(x,0,z),points) then return true end
    -- A segment can approach the open end of a fence even though the
    -- perpendicular projection lies on its blocked side.
    if near>0 and p:DistSq(a)<=limit and reachable(v,a,points) then return true end
    return near<1 and p:DistSq(b)<=limit and reachable(v,b,points)
end

-- Attacking a stock frog recruits up to five nearby frogs. Mosquitoes
-- additionally apply the spring multiplier before Combat:ShareTarget does.
function Pond.Solo(actor,target)
    if not target or target.prefab~="frog" and target.prefab~="mosquito" or readyIn(target,false)~=0 then return false end
    local c=target.components
    if not c.combat or c.combat.target and c.combat.target~=actor or not actor.components.combat
        or actor.components.combat:IsAlly(target) or c.follower and c.follower:GetLeader()
        or target.toofat or target.maxdrinks and target.drinks>=target.maxdrinks then return false end
    local pos,here=target:GetPosition(),actor:GetPosition()
    local radius=SpringCombatMod(30)
    if target.prefab=="mosquito" then radius=SpringCombatMod(radius) end
    for _,v in ipairs(TheSim:FindEntities(pos.x,0,pos.z,math.max(radius,Pond.MaxRange()),nil,exclude,tags)) do
        if v~=target and Pond.Kind(v) and v:IsValid() and not v:IsAsleep() then
            local other=v.components
            if Pond.Burst(v) and (v:GetPosition():Dist(pos)<=Pond.Range(v)+3 or v:GetPosition():Dist(here)<=Pond.Range(v)) then return false end
            if other.health and not other.health:IsDead() and not (other.inventoryitem and other.inventoryitem:IsHeld()) then
                local group=Pond.Kind(v)==Pond.Kind(target)
                local limit=group and radius or Pond.Range(v)+3
                if v:GetPosition():Dist(pos)<=limit and (group or readyIn(v,true)<=8) and reachable(v,pos) then return false end
            end
        end
    end
    return TheWorld.Map:IsPassableAtPoint(pos:Get()) and not require("wicker_land_navigation").NearHole(TheWorld.Map,pos) and clear(here,pos,ground)
end

function Pond.Animals(actor)
    local here=actor:GetPosition()
    local t=GetTime()
    local cache=actor._wickerPondSight
    if cache and t-cache.at<.3 and (here.x-cache.x)^2+(here.z-cache.z)^2<1 then return cache.rows end
    local rows={}
    local frogs=0
    for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,Pond.MaxRange()+12,nil,exclude,tags)) do
        local combat=v.components.combat
        local bite=Pond.Kind(v) and (Pond.Burst(v) and Pond.Range(v) or combat and combat.CalcHitRangeSq and math.sqrt(combat:CalcHitRangeSq(actor))+1)
        -- A tongue needs range, not a path. Judged unreachable, one frog bit
        -- her from 125 health to nothing while she stood and waited for a
        -- Bearger (SV1, day 284). What has just bitten her counts as well.
        local near=bite and here:DistSq(v:GetPosition())<=bite^2
        local struck=bite and v==actor._wickerLastAttacker and t-(actor._wickerHitTime or -math.huge)<3 and v:IsValid()
            and v.components.health and not v.components.health:IsDead()
        if struck or Pond.Kind(v) and readyIn(v,false)==0 and (near or reachable(v,here)) then
            if Pond.Kind(v)=="frog" and here:DistSq(v:GetPosition())<=16^2 then frogs=frogs+1 end
            rows[#rows+1]={entity=v,pos=v:GetPosition(),radius=Pond.Range(v),bite=bite}
        end
    end
    -- After frog rain, overlapping precautionary zones can push her from
    -- one idle group into the next. Keep the full buffer for a pursuer.
    if frogs>=3 then
        for _,row in ipairs(rows) do
            local v=row.entity
            if Pond.Kind(v)=="frog" and row.bite and v.components.combat.target~=actor then
                row.radius=math.max(row.bite+.5,row.radius-3)
            end
        end
    end
    actor._wickerPondSight={at=t,x=here.x,z=here.z,rows=rows}
    return rows
end

function Pond.Why(actor,v)
    return string.format("ready=%s asleep=%s reach=%s rain=%s",tostring(readyIn(v,false)),tostring(v:IsAsleep()),
        tostring(testReach(v,actor:GetPosition())),tostring(Pond.RainFrog(v)))
end

function Pond.Observe(actor)
    local here=actor:GetPosition()
    local nearest,gap
    for _,row in ipairs(Pond.Animals(actor)) do
        local d=here:Dist(row.pos)-row.radius
        if d<=(actor._wickerAvoidingPond and 2 or 0) and (not nearest or d<gap) then nearest,gap=row.entity,d end
    end
    actor._wickerAvoidingPond=nearest~=nil
    return nearest
end

-- A quiet animal at the edge of the observation buffer need not interrupt
-- a Guide order. A different frog in the same group may already be attacking.
function Pond.Pressed(actor)
    local here=actor:GetPosition()
    for _,row in ipairs(Pond.Animals(actor)) do
        local combat=row.entity.components.combat
        local d=here:Dist(row.pos)
        if d<=row.radius+2 and (combat and combat.target==actor or d<=(row.bite or 0)+1) then
            return true
        end
    end
    return false
end

-- Unlike a simple closest-enemy score this never picks a move deeper into
-- another active animal's reach. For an approaching outsider, check the whole
-- short segment so a route cannot cut through the middle of its safety radius.
local function segmentGap(a,b,p)
    local dx,dz=b.x-a.x,b.z-a.z
    local t=math.max(0,math.min(1,((p.x-a.x)*dx+(p.z-a.z)*dz)/math.max(.01,dx*dx+dz*dz)))
    return math.sqrt((p.x-a.x-t*dx)^2+(p.z-a.z-t*dz)^2)
end

function Pond.Gain(rows,a,b,between)
    local score,nearest,exit=nil,math.huge,math.huge
    for _,row in ipairs(rows) do
        local start=a:Dist(row.pos)
        local stop=b:Dist(row.pos)
        local safe=between and start<=row.radius+2 and row.bite or row.radius+1
        if segmentGap(a,b,row.pos)<math.min(safe,start)-.15 then return end
        if start<=row.radius+2 then
            if between=="gap" then
                -- In a ring, the far side may get closer. Keep the entire
                -- segment out of reach and improve the worst hit margin.
                local reach=row.bite or row.radius
                if start<=reach and stop<start+.3 then return end
                nearest=math.min(nearest,start-reach)
                exit=math.min(exit,stop-reach)
            else
                if stop<start+.15 then return end
                local gain=math.min(stop-start,row.radius+2.5-start)
                score=math.min(score or gain,gain)
            end
        end
    end
    if between=="gap" then
        if nearest<math.huge and exit>=nearest+.3 then return exit-nearest end
        return
    end
    return score
end

function Pond.WorkRoute(actor,p,except)
    if not p then return true end
    local a=actor:GetPosition()
    local d=a:Dist(p)
    if d<2 then return true end
    local k=math.min(1,8/d)
    local b=Vector3(a.x+k*(p.x-a.x),0,a.z+k*(p.z-a.z))
    for _,row in ipairs(Pond.Animals(actor)) do
        if row.entity~=except and segmentGap(a,b,row.pos)<math.min(a:Dist(row.pos),row.radius)-.15 then return false,row.entity end
    end
    return true
end

return Pond
