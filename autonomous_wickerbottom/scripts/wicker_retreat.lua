-- The saved episode describes why we left. Native actions, entity references
-- and incomplete travel times belong to the current server session only.
local Retreat = {}
local Movement=require("wicker_combat_movement")
local Nav=require("wicker_land_navigation")
local Raid = require("wicker_raid")
local Pond = require("wicker_pond_threat")
local Shade = require("wicker_brightshade")
local Pursuit=require("wicker_pursuit")
local Cold=require("wicker_wetcold")
local GRACE = 8
local shelterReachSq = 4
local EXCLUDE = {"INLIMBO","FX","NOCLICK","playerghost"}
local SCAN = {"_combat","fire","tentacle","trap","structure","player","beefalo"}

local function now()
    return (TheWorld.state.cycles+TheWorld.state.time)*TUNING.TOTAL_DAY_TIME
end

local function episode()
    local owner=TheWorld.components.wicker_survivor
    owner.retreat=owner.retreat or {}
    return owner.retreat
end

local Response=require("wicker_raid_response")
local wave=Response.Wave

local function cell(p,size)
    return math.floor(p.x/size)..","..math.floor(p.z/size)
end

local function key(mode,home,from,to,speed)
    return table.concat({"retreat",home and cell(home,4) or "no_home",mode,cell(from,6),cell(to,6),
        math.floor(speed/2),TheWorld.state.isnight and "night" or "day"},"/")
end

local function nearestToSegment(a,b,p)
    local dx,dz=b.x-a.x,b.z-a.z
    local t=((p.x-a.x)*dx+(p.z-a.z)*dz)/math.max(.001,dx*dx+dz*dz)
    t=math.max(0,math.min(1,t))
    local x,z=p.x-a.x-t*dx,p.z-a.z-t*dz
    return math.sqrt(x*x+z*z)
end

local function ground(p)
    local m=TheWorld.Map
    return m:IsPassableAtPoint(p:Get()) and not require("wicker_land_navigation").NearHole(m,p)
end

local function portable(actor)
    local vision=actor.components.playervision
    if vision and vision:HasNightVision() then return math.huge end
    return require("wicker_dark").WornLightSeconds(actor)
end

-- Entry and escape use the same radius, including spring's modifier.
function Retreat.FireRadius(prop)
    return math.min(prop.damagerange,prop.propagaterange)*(TheWorld.state.isspring and TUNING.SPRING_FIRE_RANGE_MOD or 1)
end

-- Test the remaining walk, not just the chosen fuel. A pinecone beside
-- another fire was in reach only from inside that fire's damage radius.
function Retreat.FireApproach(actor,target,action)
    local a,b=actor:GetPosition(),target:GetPosition()
    local dist=a:Dist(b)
    local stop
    for _,v in ipairs(TheSim:FindEntities((a.x+b.x)/2,0,(a.z+b.z)/2,dist/2+6,nil,{"INLIMBO"})) do
        local prop=v.components.propagator
        if v~=actor and prop and prop.spreading and prop.damages and prop.heatoutput>0 then
            if not stop then
                local reach=Nav.NativeReach(actor,{action=action},target)
                if dist<=reach then return true end
                local t=1-reach/dist
                stop={x=a.x+(b.x-a.x)*t,z=a.z+(b.z-a.z)*t}
            end
            if nearestToSegment(a,stop,v:GetPosition())<Retreat.FireRadius(prop)+.15 then return false end
        end
    end
    return true
end

local function sight(house,threat,pondEscape)
    local actor=house.actor
    local p=actor:GetPosition()
    local scene={actor=actor,here=p,chasers={},hazards={},giants={},cracks={},fires={},protected={},inhabitants={},traps={},light=portable(actor),speed=Movement.Speed(actor)}
    local retreat=TheWorld.components.wicker_survivor.retreat
    local travel=TheWorld.components.wicker_shard_travel
    if travel and travel.trip then
        scene.exit=require("wicker_bulb_expedition").ReturnExit()
        scene.stairs=scene.exit and scene.exit:GetPosition()
    end
    -- Some sources (lava pools, Deerclops/deer fire-circle FX) have no 'fire' tag.
    local watchFire=retreat and retreat.watchFire
    scene.pondAnimals=Pond.Animals(actor)
    for _,row in ipairs(scene.pondAnimals) do
        scene.hazards[#scene.hazards+1]={pos=row.pos,radius=pondEscape and row.bite or row.radius}
    end
    if retreat and retreat.raid then
        Raid.FissureHazards(scene)
        scene.raidCenter=Vector3(retreat.raid.originX,0,retreat.raid.originZ)
        scene.encounter=retreat.raid.guardHome==false and retreat.raid.bossX~=nil
            and not Raid.Timed(retreat.raid.kind)
    end
    scene.light=math.max(scene.light,Response.Glow(actor) or 0)
    local function hazard(entity,radius)
        scene.hazards[#scene.hazards+1]={pos=entity:GetPosition(),radius=radius}
    end
    -- Burrowing vine segments can have NOCLICK and are absent from SCAN.
    local shadeThreat
    local hounds={}
    Shade.VisitNearby(p,48,function(v,r)
        hazard(v,r)
        if v==threat then
            shadeThreat=v
            scene.chasers[#scene.chasers+1]=v:GetPosition()
        end
    end)
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,48,nil,EXCLUDE,SCAN)) do
        if v~=actor and v:IsValid() then
            local c=v.components
            local alive=not (c.health and c.health:IsDead()) and not Shade.Frozen(v)
            local mine=c.mine
            if (scene.raidCenter or pondEscape) and v.Physics and v.Physics:IsActive() and
                (v:HasTag("structure") or v:HasTag("player") or v:HasTag("beefalo")) then
                local r=v.Physics:GetRadius()
                if r and r>0 then hazard(v,r+actor:GetPhysicsRadius(.5)) end
            end
            if Raid.Destructive(v) then
                scene.giants[#scene.giants+1]=v:GetPosition()
                hazard(v,18)
                if watchFire and v.prefab=="antlion" and c.combat and c.combat.target==actor then
                    -- A sand ring may only permit lateral steps. Keep the usual
                    -- evacuation radius unless actively escaping flames.
                    scene.hazards[#scene.hazards].sandRing=true
                    scene.sandRing=true
                end
            end
            if alive and v~=shadeThreat and not v:HasTag("brightmare_gestalt") and (v==threat or Pursuit.Active(actor,v))
                and not (c.sleeper and c.sleeper:IsAsleep()) and not (c.freezable and c.freezable:IsFrozen()) then
                scene.chasers[#scene.chasers+1]=v:GetPosition()
                if v:HasTag("hound") then
                    local profile=require("wicker_combat_profiles").Get(v)
                    if profile and profile.deathFire then scene.firePack=true end
                end
                if Pursuit.Knight(v) then scene.horsemen=true end
            elseif alive and Pursuit.Knight(v) then
                hazard(v,TUNING.YOTH_KNIGHT_TARGET_DIST+1)
            elseif alive and v:HasTag("hound") and not v:HasTag("pet_hound") then
                hounds[#hounds+1]=v
            -- Nav.Leg already checks a rooted attack over the whole leg.
            -- Neither a passive eye nor its parent can pursue her.
            elseif alive and v.prefab~="eyeplant" and v.prefab~="lureplant"
                and not Pond.Kind(v) and not Pursuit.Bird(v) and (v:HasTag("hostile") or v:HasTag("tentacle")
                or c.combat and c.combat.target==actor and not v:HasTag("brightmare_gestalt")) then
                hazard(v,6)
            end
            if not watchFire and v:HasTag("fire") and c.propagator and c.propagator.damages and c.propagator.spreading then
                hazard(v,Retreat.FireRadius(c.propagator))
            end
            if mine and not mine.inactive and not mine.issprung then
                if v.prefab=="trap_teeth" and mine.alignment=="player" then scene.traps[#scene.traps+1]=v:GetPosition()
                else hazard(v,4) end
            end
            if v:HasTag("player") or v:HasTag("beefalo") then
                scene.inhabitants[#scene.inhabitants+1]=v:GetPosition()
            elseif v:HasTag("structure") and (c.burnable or retreat and retreat.raid) then
                scene.protected[#scene.protected+1]=v:GetPosition()
            end
        end
    end
    -- Hounds that lost her stand for days outside the player's walls, a dozen
    -- by winter, and each closed 20 round it. Every road out ended at one: she
    -- turned back for a hundred seconds and was in the yard when the Deerclops
    -- landed there (SV1). With a giant due, one or two together, or any asleep,
    -- are only a fight. A pack still bars the way.
    for _,v in ipairs(hounds) do
        local reach=TUNING.HOUND_TARGET_DIST
        if scene.raidCenter then
            local pack=0
            for _,w in ipairs(hounds) do if v:IsNear(w,12) then pack=pack+1 end end
            local sleeper=v.components.sleeper
            if pack<=2 or sleeper and sleeper:IsAsleep() then reach=6 end
        end
        hazard(v,reach)
    end
    if watchFire then
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,34,nil,{"INLIMBO"})) do
            local prop=v.components.propagator
            if v~=actor and prop and prop.spreading and prop.damages and prop.heatoutput>0 then
                local fire={pos=v:GetPosition(),radius=Retreat.FireRadius(prop),fire=true}
                scene.hazards[#scene.hazards+1]=fire
                scene.fires[#scene.fires+1]=fire
            end
        end
    end
    if #scene.chasers==0 and threat and threat:IsValid() then scene.chasers[1]=threat:GetPosition() end
    return scene
end

local function lit(scene,p)
    local seconds=scene.here:Dist(p)/scene.speed
    return scene.light>seconds+1 or TheSim:GetLightAtPoint(p.x,0,p.z,.075)>=.075
        or scene.fireSprint and scene.fireSprint>seconds+2
end

-- A clear native path and safe samples are required even for a familiar route.
-- When starting in danger, progress may leave the current hazard radius.
local function corridor(scene,p,from)
    local a=from or scene.here
    if not ground(p) or not lit(scene,p) or not Nav.Leg(scene.actor,a,p,true) then return false end
    if scene.falling then
        for _,q in ipairs(scene.falling) do
            if p:DistSq(q)<=(scene.landing or 2.5)^2 then return false end
        end
    end
    local intervals=math.ceil(a:Dist(p)/2)
    for i=1,intervals-1 do
        local t=i/intervals
        local v=Vector3(a.x+(p.x-a.x)*t,0,a.z+(p.z-a.z)*t)
        if not ground(v) or not lit(scene,v) then return false end
    end
    for _,v in ipairs(scene.hazards) do
        local at=a:Dist(v.pos)
        -- In a spreading base fire, escaping one burning structure may mean
        -- passing closer to another already touching the survivor.
        if not (scene.leavingFlames and v.fire and at<=v.radius+.1) then
            local radius=scene.leavingFlames and v.sandRing and 3.5 or v.radius
            if nearestToSegment(a,p,v.pos)<math.min(radius,at)-.15 or p:Dist(v.pos)<math.min(radius,at+.3) then return false end
        end
    end
    for _,v in ipairs(scene.chasers) do
        if nearestToSegment(a,p,v)<math.min(5,a:Dist(v))-.25 then return false end
    end
    return true
end

local function nearby(points,p,r)
    local n=0
    for _,x in ipairs(points) do if x:DistSq(p)<r*r then n=n+1 end end
    return n
end

local function clearance(points,p)
    local d=math.huge
    for _,x in ipairs(points) do d=math.min(d,x:Dist(p)) end
    return d
end

local function fireClearance(scene,p)
    local gap=math.huge
    for _,fire in ipairs(scene.fires) do gap=math.min(gap,p:Dist(fire.pos)-fire.radius) end
    return gap
end

local function fireExits(scene,p,needed,step)
    step=step or 3
    local exits=0
    for i=0,7 do
        local a=i*math.pi/4
        local q=Vector3(p.x+step*math.cos(a),0,p.z+step*math.sin(a))
        if corridor(scene,q,p) then
            exits=exits+1
            if exits==needed then break end
        end
    end
    return exits
end

local function homeClearance(home,p)
    if TheWorld.state.issummer or TheWorld.state.isautumn then
        return require("wicker_home_range").Clearance(home,p)-require("wicker_combat_tinder").CLEAR
    end
    return home:Dist(p)-15
end
-- Hounds spawn 30 away in any direction. AttackWall runs before chase.
-- Leave room for the bite, the two-unit arrival tolerance and rounding.
-- Only the warning planner needs this wider scan. Include a saved post up
-- to 45 away, and reuse the result for every candidate in this decision.
local wallRoom=35
local function wallExposure(scene,p)
    if not scene.walls then
        local here=scene.here
        scene.walls={}
        for _,v in ipairs(TheSim:FindEntities(here.x,0,here.z,45+wallRoom,{"wall"},EXCLUDE)) do
            local health=v.components.health
            if v:HasTag("wall") and not (health and health:IsDead()) then
                scene.walls[#scene.walls+1]=v:GetPosition()
            end
        end
    end
    local d=wallRoom^2
    for _,q in ipairs(scene.walls) do d=math.min(d,p:DistSq(q)) end
    return math.sqrt(d)-wallRoom
end
local function exposure(scene,p,home)
    local d=math.min(0,clearance(scene.inhabitants,p)-TUNING.HOUND_TARGET_DIST-2)
    d=d+math.min(0,clearance(scene.protected,p)-9)
    if home then d=d+math.min(0,homeClearance(home,p)) end
    return d+wallExposure(scene,p)
end

local function shelterScore(scene,p,home)
    if exposure(scene,p,home)<0 or nearby(scene.chasers,p,12)>0 then return end
    for _,h in ipairs(scene.hazards) do if h.pos:Dist(p)<h.radius+2 then return end end
    if scene.fixedUntil and not require("wicker_dark").RefugeAt(scene.actor,p,scene.fixedUntil) then return end
    -- Sufficient open exits to move again when the hounds arrive.
    local exits=0
    for i=0,7 do
        local angle=i*math.pi/4
        local q=Vector3(p.x+4*math.cos(angle),0,p.z+4*math.sin(angle))
        if ground(q) and lit(scene,q) and Nav.Leg(scene.actor,p,q,true) then exits=exits+1 end
    end
    if exits<3 then return end
    for _,v in ipairs(scene.protected) do
        if nearestToSegment(scene.here,p,v)<math.min(6,scene.here:Dist(v))-.3 then return end
    end
    for _,v in ipairs(scene.inhabitants) do
        if nearestToSegment(scene.here,p,v)<math.min(TUNING.HOUND_TARGET_DIST,scene.here:Dist(v))-.3 then return end
    end
    -- Give the pack room to arrive outside the whole compound, including
    -- secondary plots. A short first leg is only a departure, not a post.
    if TheWorld.state.issummer or TheWorld.state.isautumn then
        local tinder=require("wicker_combat_tinder")
        if tinder.InHome(p,tinder.CLEAR,home) then return end
    end
    return exits + math.min(4,nearby(scene.traps,p,5))*12
end

local function blockedRoute(house,k)
    local untilTime=house.retreatBlocked and house.retreatBlocked[k]
    return untilTime and untilTime>GetTime()
end

-- Prefer a short, continuous exit. Once there is room to run, extra
-- distance is less useful than keeping the same heading near the refuge.
local YARD=34
local function exitScore(house,here,p,d,gain,home,scene)
    local score=2.5*math.min(gain,6)-.35*d
    local last=house.escapeHeading
    if last and GetTime()-last.at<2 and here:DistSq(last.from)<14^2 then
        local heading=((p.x-here.x)*last.x+(p.z-here.z)*last.z)/d
        score=score+1.6*heading-6*math.max(0,-heading)
    end
    if home and scene and (scene.wrecker or scene.firePack) then
        -- The pull towards camp below led a Bearger through the kitchen on her
        -- heels: seventeen buildings gone in one pass, and she starved ten
        -- days later (E05). A giant that breaks things is led away instead.
        local before,after=here:Dist(home),p:Dist(home)
        local radius=YARD
        if scene.firePack then
            -- The nearest pursuer may be an ordinary hound. Keep the entire
            -- pack outside the yard, but never veto the only lit escape.
            local tinder=require("wicker_combat_tinder")
            radius=require("wicker_home_range").StorageRadius+tinder.CLEAR
            if tinder.InHome(p,tinder.CLEAR,home) then score=score-12 end
        end
        score=score-1.6*(math.max(0,radius-after)-math.max(0,radius-before))
            -1.25*(math.max(0,after-70)-math.max(0,before-70))
        local broken=0
        for _,v in ipairs(scene.protected) do
            if nearestToSegment(here,p,v)<5 then broken=broken+1 end
        end
        score=score-2*math.min(5,broken)
    elseif home then
        -- Penalize cumulative drift too. Curve around camp when a fast
        -- pursuer keeps closing, without crossing its approach to get home.
        local before,after=here:Dist(home),p:Dist(home)
        local drift=math.max(0,after-22)-math.max(0,before-22)
        score=score-(drift>0 and 2.4 or 1.25)*drift
    end
    return score
end

-- A straight sprint into a shore can leave no next move. Check the
-- forward arc before committing a long chase to the last strip of land.
local function hasExit(scene,p,d)
    local x,z=(p.x-scene.here.x)/d,(p.z-scene.here.z)/d
    local gap=clearance(scene.chasers,p)
    for _,angle in ipairs({0,math.pi/3,-math.pi/3,math.pi/2,-math.pi/2}) do
        local c,s=math.cos(angle),math.sin(angle)
        local q=Vector3(p.x+6*(x*c-z*s),0,p.z+6*(z*c+x*s))
        if clearance(scene.chasers,q)>gap+.5 and corridor(scene,q,p) then return true end
    end
    return false
end

-- With a giant behind her a pocket of land is a death trap: its swing covers
-- 10 all round, and from the end of a short strip no dodge clears it. Count the
-- long ways on from p, leaving out the way she came.
local function roomy(scene,p)
    local dx,dz=p.x-scene.here.x,p.z-scene.here.z
    local d=math.max(.01,math.sqrt(dx*dx+dz*dz))
    local ways=0
    for i=0,7 do
        local x,z=math.cos(i*math.pi/4),math.sin(i*math.pi/4)
        if (x*dx+z*dz)/d>-.5 and corridor(scene,Vector3(p.x+12*x,0,p.z+12*z),p) then
            ways=ways+1
            if ways>=2 then return true end
        end
    end
    return false
end

local function choose(house,mode,home,scene,state)
    local here=scene.here
    local model=TheWorld.components.wicker_experience
    local speed=scene.speed
    local best,bestScore
    local candidates=mode=="raid" and {} or nil
    local function consider(p)
        local d=here:Dist(p)
        if d<2 and mode~="shelter" then return end
        if scene.raidCenter and not scene.encounter and mode~="raid"
            and not Raid.AllowsApproach({center=scene.raidCenter},here,p) then return end
        local k=key(mode,home,here,p,speed)
        if blockedRoute(house,k) or not corridor(scene,p) then return end
        local eta=d/speed
        local risk=0
        if model then eta=model:Predict(k,"seconds",eta); risk=model:Predict(k,"failure",0) end
        local score
        if mode=="debris" then
            score=clearance(scene.falling,p)
        elseif mode=="pond" then
            local gain=Pond.Gain(scene.pondAnimals,here,p,state.between)
            if not gain then return end
            score=exitScore(house,here,p,d,gain,home)
        elseif mode=="raid" then
            local gain=Raid.Exposure(scene,p,home)-Raid.Exposure(scene,here,home)
            if gain<.5 then return end
            for _,v in ipairs(scene.inhabitants) do
                if nearestToSegment(here,p,v)<math.min(12,here:Dist(v))-.3 then return end
            end
            for _,v in ipairs(scene.protected) do
                if nearestToSegment(here,p,v)<math.min(4,here:Dist(v))-.3 then return end
            end
            score=2*gain
        elseif mode=="fire" then
            local gap=fireClearance(scene,p)
            if gap<fireClearance(scene,here)+.5 then return end
            local exits=fireExits(scene,p)
            if exits==0 and scene.leavingFlames and scene.sandRing and gap>0 then
                exits=fireExits(scene,p,1,2)
            end
            if exits<(scene.leavingFlames and 1 or 2) then return end
            score=4*math.min(3,gap)+.3*exits+math.min(6,clearance(scene.chasers,p))
        elseif mode=="escape" then
            local gain=clearance(scene.chasers,p)-clearance(scene.chasers,here)
            if scene.escapeToLight then
                if d/speed+1>=scene.fireSprint or TheSim:GetLightAtPoint(p.x,0,p.z,.09)<.09
                    or clearance(scene.chasers,p)<math.min(5,clearance(scene.chasers,here)) then return end
            elseif gain<.6 and (not scene.flank or clearance(scene.chasers,p)<7 or gain< -3) then return end
            local limit=scene.horsemen and TUNING.YOTH_KNIGHT_FLEE_RADIUS or 11
            local room=math.max(1.5,limit-clearance(scene.chasers,here))
            -- A tight loop keeps the whole group engaged. Open a gap
            -- first, then return around their retargeting radius.
            local hearth=home
            if scene.stairs then hearth=scene.stairs
            elseif scene.encounter or scene.cooling then hearth=nil end
            score=exitScore(house,here,p,d,math.min(room,gain),hearth,scene)-math.min(3,nearby(scene.protected,p,8))*3+math.min(2,nearby(scene.traps,p,5))*2
            if scene.horsemen then score=score+2*math.min(room,gain) end
            if not scene.escapeToLight and (scene.horsemen or #scene.chasers>1)
                and not hasExit(scene,p,d) then score=score-25 end
            if #scene.giants>0 and not scene.escapeToLight and not roomy(scene,p) then score=score-8 end
            if scene.refuge then
                -- Once outside striking distance, steer the escape toward
                -- lasting firelight while the portable lamp still works.
                local center=scene.refuge:GetPosition()
                score=score-2*math.max(0,clearance(scene.chasers,p)-10)
                    +1.6*(here:Dist(center)-p:Dist(center))
            end
            for _,v in ipairs(scene.inhabitants) do
                if nearestToSegment(here,p,v)<math.min(TUNING.HOUND_TARGET_DIST,here:Dist(v))-.3 then score=score-18 end
            end
        elseif mode=="depart" then
            -- A large compound may require several clear legs to leave the herd.
            -- Exposure saturates at zero. The final fraction of a unit
            -- used to strand her inside the boundary for the whole warning.
            local after=exposure(scene,p,home)
            local gain=after-exposure(scene,here,home)
            if gain<=0 or gain<1 and after<0 then return end
            score=2*gain
        elseif mode=="shelter" then
            score=shelterScore(scene,p,home)
            if not score then return end
            local h=TheWorld.components.hounded
            if h and h:GetWarning() and eta+1>math.max(0,h:GetTimeToAttack()) then score=score-18-eta end
            if state.shelterX and state.shelterZ and (p.x-state.shelterX)^2+(p.z-state.shelterZ)^2<shelterReachSq then score=score+4 end
        else
            if #scene.chasers>0 then return end
            score=2*(here:Dist(home)-p:Dist(home))
            if state.trail then for _,c in ipairs(state.trail) do if c==cell(p,3) then score=score-12 end end end
        end
        score=score-.6*eta-14*risk
        if candidates then
            candidates[#candidates+1]={point=p,key=k,mode=mode,score=score}
            return
        end
        if bestScore==nil or score>bestScore then best,bestScore={point=p,key=k,mode=mode,flank=scene.flank},score end
    end
    if mode=="shelter" then
        consider(here)
        if state.shelterX and state.shelterZ then
            local old=Vector3(state.shelterX,0,state.shelterZ)
            if here:DistSq(old)<45^2 then consider(old) end
        end
        for _,p in ipairs(scene.traps) do consider(p) end
    elseif mode=="return" and here:DistSq(home)<=16*16 then
        -- The anchor is a solid firepit. Approach its perimeter.
        local d=math.max(1,here:Dist(home))
        consider(Vector3(home.x+2*(here.x-home.x)/d,0,home.z+2*(here.z-home.z)/d))
    end
    -- Reassess after at most two seconds of ordinary running. A giant
    -- evacuation or a sprint to actual light can require a longer leg.
    local radii=mode=="debris" and {3.5}
        or mode=="shelter" and {8,17,25}
        or (mode=="raid" or scene.escapeToLight) and {24,14,8,4}
        or (mode=="escape" or mode=="pond") and {4,7,10}
        or mode=="fire" and scene.sandRing and scene.leavingFlames and {12,7,3.5,2.25}
        or {12,7,3.5}
    if mode=="escape" then
        local fire=scene.refuge or scene.escapeToLight and house.nightHearth
        if fire and fire:IsValid() and (scene.escapeToLight or here:DistSq(fire:GetPosition())<=8^2) then
            local q=fire:GetPosition()
            for i=0,7 do
                local angle=i*math.pi/4
                consider(Vector3(q.x+2*math.cos(angle),0,q.z+2*math.sin(angle)))
            end
        end
        local closest,dist
        for _,p in ipairs(scene.chasers) do
            local d=here:Dist(p)
            if d>.01 and (not dist or d<dist) then closest,dist=p,d end
        end
        if closest then
            for _,r in ipairs(radii) do
                consider(Vector3(here.x+(here.x-closest.x)*r/dist,0,here.z+(here.z-closest.z)*r/dist))
            end
        end
    end
    for _,r in ipairs(radii) do
        for i=0,11 do
            local angle=i*math.pi/6
            consider(Vector3(here.x+r*math.cos(angle),0,here.z+r*math.sin(angle)))
        end
    end
    if candidates then
        table.sort(candidates,function(a,b) return a.score>b.score end)
        if #scene.giants>0 and #scene.chasers>0 then
            for _,leg in ipairs(candidates) do if roomy(scene,leg.point) then return leg end end
        end
        for _,leg in ipairs(candidates) do
            if fireExits(scene,leg.point,2)>=2 then return leg end
        end
    end
    return best
end

function Retreat.BackAtCamp(house,home)
    if not home then return false end
    local pos=house.actor:GetPosition()
    if pos:DistSq(home)<=5^2 then return true end
    local range=require("wicker_home_range").StorageRadius
    if pos:DistSq(home)>range^2 then return false end
    for _,store in ipairs(house.stores or {}) do
        if store:IsValid() and pos:DistSq(store:GetPosition())<=4^2 and store:GetPosition():DistSq(home)<=range^2 then return true end
    end
    local fire=house.nightHearth
    return fire and fire:IsValid() and pos:DistSq(fire:GetPosition())<=3^2 and fire:GetPosition():DistSq(home)<=range^2
end

Retreat.RETURN_GAIN=4    -- units closer to home that count as progress
Retreat.DRESS_TIME=12     -- seconds before the hounds that still allow arming
Retreat.TORCH_TIME=6
Retreat.RETURN_STALL=20  -- seconds without that progress before letting go

function Retreat.HoundArmorDue(actor)
    local wave=TheWorld.components and TheWorld.components.hounded
    if not wave then return false end
    local heat=actor.components.temperature
    return wave:GetAttacking() or wave:GetWarning() and wave:GetTimeToAttack()<=Retreat.DRESS_TIME
        and (not heat or heat:GetCurrent()>0)
end

function Retreat.Observe(house,s)
    local owner=TheWorld.components.wicker_survivor
    local warning=wave()
    local st=owner.retreat
    if warning then
        st=episode()
        st.lastDanger=now()
        local q=Response.Hounds(owner)
        return {kind="hound",choice=q and q.choice,event=q and q.id,id="hound_shelter",tier=4,urgency=93,eta=2,reason="hound warning",home=s.home}
    end
    if not st or st.raid or Response.IgnoreHound(owner) then return end
    if type(st.lastDanger)~="number" or st.lastDanger>now() then st.lastDanger=now() end
    if now()<st.lastDanger+GRACE then
        st.returnBest,st.returnAt=nil,nil -- a fresh escape restarts the return
        return {id="retreat_recover",tier=4,urgency=88,eta=2,reason="check the area after danger",home=s.home,hold=true}
    end
    if s.home and not Retreat.BackAtCamp(house,s.home) then
        -- Once the warning and its grace period have ended, a hungry resident
        -- must be able to look for food along the return route.
        if s.foodUrgent then return end
        -- The return walks short threat-checked legs and has no long route.
        -- When it stops closing on home (a bay or a far camp in the way),
        -- the episode ends and the ordinary trip home takes over (fresh
        -- trial 2026-12-18: most of a day pacing 90 units from camp).
        -- Only time spent on the return counts: a gap in these observations
        -- (an order, an urgent meal) starts the measure again.
        local d,t=house.actor:GetPosition():Dist(s.home),now()
        if type(st.returnBest)~="number" or type(st.returnAt)~="number" or type(st.returnSeen)~="number"
            or st.returnAt>t or t-st.returnSeen>5 or d<st.returnBest-Retreat.RETURN_GAIN then
            st.returnBest,st.returnAt=d,t
        end
        st.returnSeen=t
        if t-st.returnAt>Retreat.RETURN_STALL then
            print(string.format("[Wickerbot] RETREAT return released | no progress for %ds at %.0f from home",Retreat.RETURN_STALL,d))
            owner.retreat=nil
            return
        end
        return {id="retreat_recover",tier=3,urgency=80,eta=2,reason="return to the current hearth after escaping",home=s.home}
    end
    owner.retreat=nil
end

-- Inside a compound the remaining aisle may initially lead sideways or even
-- toward the hearth. Find a short chain with a safer end; only submit its
-- first leg, then recheck the real position and next leg on arrival.
local function detour(house,scene,home,state,mode,measure)
    local origin=scene.here
    local baseline=measure(scene,origin,home)
    local function usable(a,b)
        return corridor(scene,b,a) and not blockedRoute(house,key(mode,home,a,b,scene.speed))
    end
    local path=state.detour
    if path then
        while path[1] and (origin.x-path[1].x)^2+(origin.z-path[1].z)^2<1.5^2 do table.remove(path,1) end
        if path[1] then
            local p=Vector3(path[1].x,0,path[1].z)
            if origin:DistSq(p)<=6^2 and usable(origin,p) then
                return {mode=mode,point=p,key=key(mode,home,origin,p,scene.speed)}
            end
        end
        state.detour=nil
    end
    local root={p=origin,x=0,z=0,depth=0}
    local queue,seen={root},{["0,0"]=true}
    local best,score=nil,.35
    local index=1
    while queue[index] and index<=90 do
        local node=queue[index]
        index=index+1
        if node.depth<5 then
            for dx=-1,1 do for dz=-1,1 do
                local x,z=node.x+dx,node.z+dz
                local k=x..","..z
                if not seen[k] then
                    local p=Vector3(origin.x+x*3,0,origin.z+z*3)
                    if usable(node.p,p) then
                        seen[k]=true
                        local nextNode={p=p,x=x,z=z,parent=node,depth=node.depth+1}
                        queue[#queue+1]=nextNode
                        local gain=measure(scene,p,home)-baseline-.3*nextNode.depth
                        if gain>score then best,score=nextNode,gain end
                    end
                end
            end end
        end
    end
    if not best then return end
    path={}
    while best.parent do
        table.insert(path,1,{x=best.p.x,z=best.p.z})
        best=best.parent
    end
    state.detour=path
    local p=Vector3(path[1].x,0,path[1].z)
    return {mode=mode,point=p,key=key(mode,home,origin,p,scene.speed)}
end

local function twins(house)
    return TheWorld.state.isday and require("wicker_commitment_live").twinEncounters[house.actor]
end

-- While the warning lasts she has a road out, not only a slope to climb.
-- She keeps to the road she took. Drawn afresh every twelve seconds from where
-- she stood, it found the gap in the player's wall from one spot and missed it
-- from the next: north, south and north again until the giant landed (SV1).
Retreat.YARD=Raid.YARD
local function raidExit(house,scene,center)
    local held=house.raidExit
    local function plan()
        held={at=GetTime(),x=center.x,z=center.z,path=Raid.Exit(scene.here,center,function(a,b) return corridor(scene,b,a) end) or {}}
        house.raidExit=held
        print(string.format("[Wickerbot] RAID_EXIT steps=%d",#held.path))
        if #held.path==0 then
            local why={}
            local p=scene.here
            for i=0,7 do
                local q=Vector3(p.x+3*math.cos(i*math.pi/4),0,p.z+3*math.sin(i*math.pi/4))
                why[#why+1]=corridor(scene,q) and "ok" or not ground(q) and "ground" or not lit(scene,q) and "dark"
                    or not Nav.Leg(scene.actor,p,q,true) and "leg" or "hazard"
            end
            print(string.format("[Wickerbot] RAID_EXIT closed at=%.0f,%.0f marked=%s sides=%s",p.x,p.z,
                tostring((require("wicker_route_hazards").At(p.x,p.z))),table.concat(why,",")))
        end
    end
    local function step()
        local path=held.path
        for i=math.min(#path,7),1,-1 do
            if scene.here:Dist(path[i])<2 then
                for _=1,i do table.remove(path,1) end
                break
            end
        end
        for i=math.min(#path,6),1,-1 do
            local p=path[i]
            local k=key("raid_detour",center,scene.here,p,scene.speed)
            if scene.here:Dist(p)<=26 and Raid.ExitLeg(scene.here,p,center) and corridor(scene,p) and not blockedRoute(house,k) then
                return {mode="raid_detour",point=p,key=k}
            end
        end
    end
    if not held or held.x~=center.x or held.z~=center.z or GetTime()-held.at>120 then plan() end
    local leg=step()
    if not leg and GetTime()-held.at>(#held.path>0 and 2 or 12) then
        plan()
        leg=step()
    end
    return leg
end

local function walk(house,leg,home,threat)
    -- If ExitStep found no clear side lane, keep the fallback escape.
    local checkTwins=(leg.mode=="escape" or leg.mode=="raid" or leg.mode=="raid_detour")
        and not (twins(house) and require("wicker_combat_twins").Departing(house.actor))
    if leg.mode=="escape" or leg.mode=="breakout" or leg.mode=="pond" or leg.mode=="raid" or leg.mode=="raid_detour" then
        Movement.Equip(house,require("wicker_combat_gear").Cane(house))
    end
    local a=BufferedAction(house.actor,nil,ACTIONS.WALKTO,nil,leg.point)
    leg.start=GetTime()
    if leg.mode=="pond" or leg.mode=="escape" then
        local from=house.actor:GetPosition()
        local d=math.max(.01,from:Dist(leg.point))
        house.escapeHeading={from=from,at=leg.start,x=(leg.point.x-from.x)/d,z=(leg.point.z-from.z)/d}
    end
    a.wickerStep="RETREAT_"..string.upper(leg.mode)
    a.wickerRetreat=leg
    if leg.mode=="breakout" then
        a.wickerShadeFight=true
        a.validfn=function()
            return GetTime()-leg.start<2 or require("robot/reasons").Say("retreat_leg_unsafe",{mode=leg.mode,threat=threat})
        end
        house.submit(a)
        return true
    end
    local nextCheck=0
    a.validfn=function()
        if checkTwins and twins(house) and require("wicker_combat_twins").Departing(house.actor) then
            leg.changed=true
            return false
        end
        if leg.changed or (leg.mode=="raid" or leg.mode=="raid_detour" or leg.gate) and not (TheWorld.components.wicker_survivor.retreat or {}).raid then return false end
        if leg.gate and (not leg.gate:IsValid() or leg.crossing and not leg.gate._isopen:value()) then
            leg.changed=true
            return false
        end
        -- A swing that begins after this leg did ends it, so the next decision
        -- can dodge. A 4 s detour once walked straight through one.
        if (leg.mode=="raid" or leg.mode=="raid_detour") and require("wicker_combat_duel").SwingSince(house,leg.start) then
            leg.changed=true
            return require("robot/reasons").Say("retreat_leg_unsafe",{mode=leg.mode,threat="windup"})
        end
        if GetTime()<nextCheck then return true end
        nextCheck=GetTime()+.4
        local scene=sight(house,threat,leg.mode=="pond")
        if leg.mode=="debris" then
            local Hazard=require("wicker_route_hazards")
            if leg.pressed then Hazard.Press(house.actor,1) end
            scene.falling,scene.landing=Hazard.StepClear(house.actor),leg.landing
        end
        if leg.darkUntil then scene.fireSprint=leg.darkUntil-GetTime() end
        scene.leavingFlames=leg.leavingFlames
        if leg.lightGoal and TheSim:GetLightAtPoint(leg.point.x,0,leg.point.z,.09)<.09 then
            return require("robot/reasons").Say("light_went_out",{x=leg.point.x,z=leg.point.z})
        end
        if (leg.watch and #scene.chasers==0 and not require("wicker_survival").PostAccess(house.actor,leg.point))
            or (leg.mode=="shelter" and exposure(scene,leg.point,home)<0)
            or (leg.mode=="pond" and scene.here:DistSq(leg.point)>2^2 and Pond.Observe(house.actor)
                and not Pond.Gain(scene.pondAnimals,scene.here,leg.point,leg.between))
            or (leg.mode=="raid" and Raid.Exposure(scene,leg.point,home)<Raid.Exposure(scene,scene.here,home)-.3)
            or (leg.mode=="return" and (wave() or #scene.chasers>0))
            or (leg.mode=="escape" and not leg.lightGoal and #scene.chasers>0 and
                clearance(scene.chasers,leg.point)<(leg.flank and 7 or clearance(scene.chasers,scene.here)-.5))
            or (leg.mode=="fire" and fireClearance(scene,leg.point)<0 and fireClearance(scene,leg.point)<fireClearance(scene,scene.here))
            or not corridor(scene,leg.point) then
            leg.changed=true
            return require("robot/reasons").Say("retreat_leg_unsafe",{mode=leg.mode,threat=threat})
        end
        return true
    end
    house.submit(a)
    return true
end

-- A gate can face the hearth: the first few steps to the only physical exit
-- may move inward. Retain the gate crossing across an interruption/load, not
-- the right to close it. That receipt still belongs to the normal pen logic.
local function exitEnclosure(house,plan,scene,st)
    local here=scene.here
    local raid=st.raid
    local fences=TheSim:FindEntities(here.x,0,here.z,32,{"fence"},EXCLUDE)
    if #fences==0 then return end
    local Pen=require("wicker_beefalo_pen")
    local function legKey(mode,point,gate)
        -- The two leaves of a stock double gate can be in the same route cell.
        local p=gate:GetPosition()
        return key(mode,plan.center,here,point,scene.speed).."/"..cell(p,1)
    end
    local function accessible(g,entry,exit)
        if not house:available(g) then return false end
        if blockedRoute(house,legKey("raid_gate",entry,g)) or blockedRoute(house,legKey("raid_exit",exit,g)) then return false end
        if not corridor(scene,entry) then return false end
        return not g._isopen:value() or corridor(scene,exit,entry)
    end
    local pen,blocked=Pen.Find({actor=house.actor,nearby=fences},house.actor,accessible)
    if not pen then
        -- The gate tile lies on the boundary rather than inside the flood.
        -- If interrupted on that tile, finish the already observed crossing.
        local pass=raid.exit
        if pass then
            for _,g in ipairs(fences) do
                local p=g:GetPosition()
                if g.prefab=="fence_gate" and math.floor(here.x)==math.floor(p.x) and math.floor(here.z)==math.floor(p.z)
                    and p.x==pass.gx and p.z==pass.gz and g._isopen:value() then
                    pen={gate=g,entry=Vector3(pass.ix,0,pass.iz),exit=Vector3(pass.x,0,pass.z)}
                    break
                end
            end
        end
        if not pen then
            raid.exit=nil
            if blocked then return false,"no open or usable exit from this enclosure",1,"retreat" end
            return
        end
    end
    local g,entry,out=pen.gate,pen.entry,pen.exit
    local gp=g:GetPosition()
    raid.exit={gx=gp.x,gz=gp.z,ix=entry.x,iz=entry.z,x=out.x,z=out.z}
    local open=g._isopen:value()
    local crossing=open and (not pen.inside or here:DistSq(entry)<=1.3^2)
    if not open and here:DistSq(entry)<=1.3^2 then
        local function valid()
            return (TheWorld.components.wicker_survivor.retreat or {}).raid==raid
                and Pen.Inside(house,pen) and corridor(sight(house),entry)
        end
        if Pen.OpenExit(house,pen,valid) then return true end
        return false,"waiting for the native gate interaction",1,"retreat"
    end
    local dest=crossing and out or entry
    if not corridor(scene,dest) then return false,"raid exit is obstructed or unlit",1,"retreat" end
    local mode=crossing and "raid_exit" or "raid_gate"
    return walk(house,{mode=mode,key=legKey(mode,dest,g),point=dest,
        gate=g,crossing=crossing},plan.center)
end

-- In the flames with no clear way out she waited for one: 19 health a second,
-- from 125 to nothing, on one spot (E05). Any ground farther from the fire is
-- better. Least time in the flames first, then distance from what hunts her.
-- FireEscape calls more than 1 clear, so everything up to there is still hers
-- to leave. A line clear to the pathfinder can still cross a shoreline
-- or a live fence. Screen it with the same checks as the breakout WALKTO.
local FLAME_CLEAR=1
local function flameBreak(scene,house)
    local here=scene.here
    local now=fireClearance(scene,here)
    if now>FLAME_CLEAR then return end
    local grue=scene.actor.components.grue
    local dark=scene.actor:IsInLight() and 5 or grue and grue.nextHitTime or 0
    local keep=require("wicker_keepout")
    local best,score
    local shut={ground=0,dark=0,near=0,path=0}
    for _,r in ipairs({2.25,5,8,12,1.5}) do
        if r==1.5 and best then break end
        for i=0,15 do
            local x,z=math.cos(i*math.pi/8),math.sin(i*math.pi/8)
            local p=Vector3(here.x+r*x,0,here.z+r*z)
            local gap=fireClearance(scene,p)
            if gap<=now+.5 then shut.near=shut.near+1
            elseif not ground(p) then shut.ground=shut.ground+1
            elseif not (dark>r/scene.speed+1 or lit(scene,p)) then shut.dark=shut.dark+1
            else
                local burning=0
                for d=1,math.ceil(r) do
                    local t=math.min(1,d/r)
                    if fireClearance(scene,Vector3(here.x+r*x*t,0,here.z+r*z*t))<=0 then burning=burning+1 end
                end
                local s=4*math.min(1.5,gap)-2*burning+.5*math.min(8,clearance(scene.chasers,p))
                    +(lit(scene,p) and 0 or -6)
                if not score or s>score then
                    if not keep.Contains(p) and not blockedRoute(house,"flames/"..cell(p,1))
                        and Nav.Leg(scene.actor,here,p,true,nil,true) then
                        best,score=p,s
                    else
                        shut.path=shut.path+1
                    end
                end
            end
        end
    end
    if not best then
        print(string.format("[Wickerbot] FLAME_BREAK none at=%.1f,%.1f clear=%.2f fires=%d near=%d ground=%d dark=%d path=%d",
            here.x,here.z,now,#scene.fires,shut.near,shut.ground,shut.dark,shut.path))
    end
    return best and {mode="breakout",point=best,key="flames/"..cell(best,1)}
end

function Retreat.FlameBreak(house,home)
    local leg=flameBreak(sight(house),house)
    return leg and walk(house,leg,home) or false
end

function Retreat.FireEscape(house,home,allowDarkSprint)
    local st=episode()
    st.watchFire,st.lastDanger=true,now()
    local scene=sight(house)
    if fireClearance(scene,scene.here)>1 then
        return false,"clear of external flames, waiting for native fire damage to end",1,"retreat"
    end
    if allowDarkSprint then
        local actor=house.actor
        local grue=actor.components.grue
        -- Vanilla Grue starts its first hit countdown at 5–10 s when leaving
        -- light. While already in darkness, use its actual remaining countdown.
        scene.fireSprint=actor:IsInLight() and 5 or grue and grue.nextHitTime
    end
    local leg=choose(house,"fire",home,scene,st)
    if not leg and fireClearance(scene,scene.here)<=0 then
        scene.leavingFlames=true
        leg=choose(house,"fire",home,scene,st)
        if leg then leg.leavingFlames=true end
    end
    if leg then
        if scene.fireSprint then leg.darkUntil=GetTime()+scene.fireSprint end
        return walk(house,leg,home)
    end
    return false,"no open fire escape route",1,"retreat",true
end

-- Keep the working hand lamp equipped. Take one short lit step and
-- re-evaluate the trip, including any new impacts, at the next decision.
function Retreat.Debris(house)
    local Hazard=require("wicker_route_hazards")
    local points=Hazard.StepClear(house.actor)
    if #points==0 then return false end
    -- Other blobs' rims only slow her. The one under her kills.
    local pressed=Hazard.Underfoot(house.actor)
    if pressed then Hazard.Press(house.actor,1) end
    local scene=sight(house)
    scene.falling=points
    local leg=choose(house,"debris",nil,scene,{})
    if not leg and pressed then
        -- They come up three paces apart: between them is far enough.
        scene.landing=1.3
        leg=choose(house,"debris",nil,scene,{})
    end
    if leg then
        leg.pressed,leg.landing=pressed,scene.landing
        if pressed then print("[Wickerbot] BLOB_STEP off a gel blob underfoot, blobs="..#points) end
        return walk(house,leg)
    end
    return false,"waiting for a clear landing outside falling debris",FRAMES,"retreat"
end

function Retreat.PondEscape(house,home)
    local scene=sight(house,nil,true)
    local leg=choose(house,"pond",home,scene,{})
    if not leg and #scene.pondAnimals>1 then
        -- Surrounded: use the safest gap without crossing a native hit range.
        leg=choose(house,"pond",home,scene,{between=true})
        if leg then
            leg.between=true
        elseif Pond.Pressed(house.actor) then
            leg=choose(house,"pond",home,scene,{between="gap"})
            if leg then leg.between="gap" end
        end
    end
    if leg then return walk(house,leg,home) end
    return false,"watching for a lit escape lane away from pond animals",1,"retreat"
end

-- No leg keeps clear of everything. Standing still is worse: two Brightshades
-- and a terrorbeak each killed her at full health on one spot (E05). Take the
-- run that gets deepest out of the reach of whatever is on her, across a
-- vine's ground if need be, and look again from there.
local CHASER_REACH=8
-- Out of the dark a moment ago, she does not step back into it: seven times in
-- a row she went four paces out and four back, bitten from 125 health to 69
-- without a blow struck (SV1).
local function darkStep(actor)
    return actor:IsInLight() and GetTime()-(actor._wickerLightSought or -math.huge)>8
end
local function breakout(scene)
    local function depth(p)
        local worst=math.huge
        for _,v in ipairs(scene.chasers) do worst=math.min(worst,p:Dist(v)-CHASER_REACH) end
        for _,v in ipairs(scene.hazards) do worst=math.min(worst,p:Dist(v.pos)-v.radius) end
        return worst
    end
    local here=scene.here
    local now=depth(here)
    if now>=0 then return end
    local best,score
    for _,r in ipairs({4,7,10}) do
        for i=0,15 do
            local x,z=math.cos(i*math.pi/8),math.sin(i*math.pi/8)
            local p=Vector3(here.x+r*x,0,here.z+r*z)
            -- A dark step stays short: the next one looks for light again.
            if ground(p) and (lit(scene,p) or r<=4 and darkStep(scene.actor))
                and Nav.Leg(scene.actor,here,p,true,nil,true) then
                local n=depth(p)-.15*r
                if n>now+.5 and (not score or n>score) then best,score=p,n end
            end
        end
    end
    return best and {mode="breakout",point=best,key="breakout"}
end

-- Straight legs see no way round a bend. In a cave passage she went to one end,
-- waited there for a spider queen that walks at a third of her pace, and ran
-- past her to the other end, a blow each time, until her stone suit was gone
-- (E05). Before running through a chaser, look for a walkable way round to
-- open ground well away from it.
local WAY_OUT={32,22}
local function wayOut(house,scene)
    local here,actor=scene.here,scene.actor
    local now=clearance(scene.chasers,here)
    local keep=math.min(6.5,now-.5)
    if keep<=0 then return end
    local function open(from,to)
        local d=from:Dist(to)
        for i=1,math.max(1,math.ceil(d/2)) do
            if clearance(scene.chasers,from+(to-from)*math.min(1,i*2/math.max(.01,d)))<keep then return false end
        end
        return true
    end
    local function first(goal)
        -- In a passage with no home to defend a sideways exit is useful
        -- before a slow giant closes. Keep checking the entire first leg.
        local gap=scene.encounter and math.max(CHASER_REACH,now) or now+CHASER_REACH
        if clearance(scene.chasers,goal)<gap then return end
        local leg=goal
        if not Nav.Leg(actor,here,goal,true) then
            local path=Nav.Itinerary(actor,here,goal,true)
            leg=path and path[1]
        end
        if not leg then return end
        local d=here:Dist(leg)
        if d<1 then return end
        -- The walker tests the very step she takes. Cut to 12, a sound leg ended
        -- where she cannot stand, and it was refused every tick till she died.
        if d>12 then leg=here+(leg-here)*(12/d) end
        if not Nav.Leg(actor,here,leg,true,nil,true) then
            leg=here+(leg-here)*(4/math.max(4,here:Dist(leg)))
            if not Nav.Leg(actor,here,leg,true,nil,true) then return end
        end
        if open(here,leg) and (lit(scene,leg) or here:Dist(leg)<=4 and darkStep(actor)) then return leg end
    end
    local held=house.wayOut
    if held and GetTime()<held.expires then
        local leg=here:Dist(held.goal)>3 and first(held.goal)
        if leg then return {mode="breakout",point=leg,key="way_out"} end
    end
    house.wayOut=nil
    local goals={}
    for _,r in ipairs(WAY_OUT) do
        for i=0,11 do
            local p=Vector3(here.x+r*math.cos(i*math.pi/6),0,here.z+r*math.sin(i*math.pi/6))
            if ground(p) then goals[#goals+1]={p=p,n=clearance(scene.chasers,p)} end
        end
    end
    table.sort(goals,function(x,y) return x.n>y.n end)
    -- The router answers two new searches at a time and remembers them, so
    -- the next decision looks at the next two.
    for _,g in ipairs(goals) do
        local leg=first(g.p)
        if leg then
            house.wayOut={goal=g.p,expires=GetTime()+8}
            print(string.format("[Wickerbot] WAY_OUT goal=%.0f,%.0f gap=%.1f",g.p.x,g.p.z,now))
            return {mode="breakout",point=leg,key="way_out"}
        end
    end
end

-- A torch burns for 75 seconds. Led away from camp by a nightmare she watched
-- for danger, torch in hand, until it went out 100 from any fire (E05).
local function turnForRefuge(house,scene)
    local state=TheWorld.state
    -- A safe dodge can still take her farther from the only cooling she
    -- has. Use the same refuge steering as a fading lamp, never at the
    -- cost of leading a destructive pack home or losing an exit.
    local hot=state.issummer and state.isday and #scene.chasers>0 and #scene.giants==0
        and not (scene.wrecker or scene.firePack or scene.stairs or scene.encounter)
        and require("wicker_summer").Risk(house.actor)
    if not hot and (not state.isnight or scene.light<=0 or scene.light==math.huge) then return end
    local clock=TheWorld.net and TheWorld.net.components.clock
    local toDawn=clock and clock:GetTimeUntilPhase("day")
    if not hot then
        if not toDawn or scene.light>=toDawn+3 then return end
        local Dark=require("wicker_dark")
        scene.refuge=Dark.NearestLastingLight(house.actor,110,toDawn)
            or Dark.NearestLastingLight(house.actor,110,45)
    end
    if not scene.refuge then
        -- Far off, a fire's glow is asleep and measures as nothing. It burns
        -- on all the same.
        local p,gap=scene.here,nil
        for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,110,{"campfire"},{"INLIMBO","burnt"})) do
            local c=v.components
            local d=p:Dist(v:GetPosition())
            if (not hot or v.prefab=="coldfire" or v.prefab=="coldfirepit")
                and c.burnable and c.burnable:IsBurning() and c.fueled
                and c.fueled.currentfuel/math.max(.01,c.fueled.rate*c.fueled.rate_modifiers:Get())>d/scene.speed+20
                and (not gap or d<gap) then scene.refuge,gap=v,d end
        end
        if hot then scene.cooling=scene.refuge~=nil;return end
        -- Nothing burns: a cold hearth she can still light beats open country.
        local cold=house.nightHearth or house.summerPit
        if not scene.refuge and cold and cold:IsValid() and not cold:HasTag("burnt")
            and p:DistSq(cold:GetPosition())<110^2 then scene.refuge=cold end
    end
    local name=scene.refuge and scene.refuge.prefab or "none"
    if house.torchRefuge~=name then
        house.torchRefuge=name
        print(string.format("[Wickerbot] TORCH refuge=%s distance=%.0f light=%.0fs",name,
            scene.refuge and scene.here:Dist(scene.refuge:GetPosition()) or -1,scene.light))
    end
end

-- Armor used to go on only once a fight was accepted. Running from a spider
-- queen she took two blows of 80 and died with a stone suit in her pack (E05).
-- Any giant close on her heels is met in the best suit she carries. So is
-- whatever bites for 15 or more: two warglets took 40 a bite from her on the
-- run, twice in one spring, with a grass suit in the pack (E05).
Retreat.BRACE_AT=15
local braceRange=16
local function incoming(actor,boss)
    local combat=boss and boss:IsValid() and boss.components.combat
    if not combat or combat.target~=actor or actor:GetPosition():DistSq(boss:GetPosition())>braceRange^2 then return end
    local raw=(combat.defaultdamage or 0)*(combat.playerdamagepercent or 1)
    if raw>0 and (boss:HasTag("epic") or raw>=Retreat.BRACE_AT) then return raw end
end

-- Only checked when a warmer garment would remove working armor. A raid
-- can own the attacker even when the ordinary pursuit sensor is clear.
function Retreat.Bracing(actor)
    local p=actor:GetPosition()
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,braceRange,{"_combat"},{"INLIMBO"})) do
        if incoming(actor,v) then return true end
    end
    return false
end

local function brace(house,boss)
    local actor=house.actor
    local raw=incoming(actor,boss)
    if not raw then return false end
    local inv=actor.components.inventory
    if not inv.FindItems then return false end
    local Gear=require("wicker_combat_gear")
    local pieces=inv:FindItems(function(i) return i.components.armor~=nil end)
    local best,gain
    for slot,row in pairs(Gear.ArmorBySlot(actor,boss,pieces,raw)) do
        local worn=inv:GetEquippedItem(slot)
        if worn~=row.item and not row.item.components.inventoryitem.islockedinslot
            and not require("wicker_combat_movement").Snaps(house,boss,row.item) then
            local now=worn and Gear.ArmorBySlot(actor,boss,{worn},raw)[slot]
            local n=row.n-(now and now.n or 0)
            if n>=raw*.2 and (not gain or n>gain) then best,gain=row.item,n end
        end
    end
    return best and house:inventoryAction(best,ACTIONS.EQUIP,function()
        return best:IsValid() and boss:IsValid() and best.components.inventoryitem:GetGrandOwner()==actor
    end,"BRACE_FOR_BITE") or false
end

-- Both dangers can already be covered by the same escape. Keep only a
-- live straight leg moving away from the newly reported enemy. Recheck
-- its corridor and all chasers through the native leg validator.
function Retreat.Covers(actor,action,threat)
    local leg=action and action.wickerRetreat
    if not leg or leg.mode~="escape" or leg.changed or not threat or not threat:IsValid() then return false end
    local p,q,v=actor:GetPosition(),leg.point,threat:GetPosition()
    if (q.x-p.x)*(p.x-v.x)+(q.z-p.z)*(p.z-v.z)<=0 then return false end
    return action.validfn and action.validfn(action) or false
end

function Retreat.Escape(house,threat,home)
    if twins(house) and require("wicker_combat_twins").ExitStep(house) then return true end
    if brace(house,threat) then return true end
    local st=episode()
    st.lastDanger=now()
    local scene=sight(house,threat)
    if scene.exit and require("wicker_bulb_expedition").AtExit(house,scene.exit) then return true end
    scene.wrecker=Raid.Wrecks(threat)
    if #scene.chasers>0 then turnForRefuge(house,scene) end
    if #scene.chasers>0 and TheWorld.state.isnight and scene.light<=0 and not house.actor:IsInLight() then
        local grue=house.actor.components.grue
        scene.fireSprint=grue and grue.nextHitTime
        if scene.fireSprint and scene.fireSprint>2 then
            scene.escapeToLight=true
            local litLeg=choose(house,"escape",home,scene,st)
            if litLeg then
                litLeg.lightGoal,litLeg.darkUntil=true,GetTime()+scene.fireSprint
                return walk(house,litLeg,home,threat)
            end
            scene.escapeToLight,scene.fireSprint=nil,nil
        end
    end
    local leg=#scene.chasers>0 and choose(house,"escape",home,scene,st)
    if not leg and #scene.chasers>0 and clearance(scene.chasers,scene.here)>7 then
        -- At a dead end move sideways while there is still room. The
        -- regular collision, lighting and strike checks remain in force.
        scene.flank=true
        leg=choose(house,"escape",home,scene,st)
    end
    leg=leg or #scene.chasers>0 and wayOut(house,scene) or breakout(scene)
    if leg then return walk(house,leg,home,threat) end
    return false,"no clear escape corridor",1,"retreat"
end

-- A blocked exit may be the last stop before dark, even if we never
-- reached a formal post. Use the same light check before parking.
local function waitHere(house,plan,reason,seconds)
    if (plan.hold or plan.choice=="solo") and require("wicker_survival").GuardLight(house,false,false,plan) then
        return true
    end
    return false,reason,seconds,"retreat"
end

function Retreat.Work(house,plan,raidSupplies,returnGear)
    if not plan then return false end
    if twins(house) and require("wicker_combat_twins").ExitStep(house) then return true end
    local st=episode()
    local scene=sight(house)
    if plan.id=="giant_raid" then
        st.lastDanger=now()
        -- A declined duel closes its windup listener. While the retreat
        -- waits on a route, keep dodging even without an offensive kit.
        local attacker=plan.boss
        local watching=attacker and attacker:IsValid() and attacker.components.combat
            and attacker.components.combat.target==house.actor and house.actor:IsNear(attacker,Pursuit.range)
        if watching and require("wicker_combat_duel").Guard(house,attacker) then return true end
        local waitSignal=watching and "combat_route" or "retreat"
        if brace(house,plan.boss) then return true end
        if scene.exit and require("wicker_bulb_expedition").AtExit(house,scene.exit,function(q)
            local live=sight(house)
            return #live.chasers==0 and corridor(live,q)
        end) then return true end
        if plan.boss and plan.boss:IsValid() then
            local left,because,pause,wake=require("wicker_combat_response").Shake(house,plan.boss)
            if left or wake then return left,because,pause,wake end
        end
        local leaving,why,delay,signal=exitEnclosure(house,plan,scene,st)
        if leaving~=nil then return leaving,why,delay,signal end
        local bossDistance=plan.boss and plan.boss:IsValid() and scene.here:DistSq(plan.boss:GetPosition()) or math.huge
        local clearOfBoss=#scene.chasers==0 and scene.here:DistSq(plan.center)>65^2 and bossDistance>50^2
        -- A passive giant may stand between the survivor and camp for hours.
        -- Each food route still checks its entire approach against the boss.
        local hungry=#scene.chasers==0 and bossDistance>20^2 and house.actor.components.hunger:GetPercent()<.35
        -- One she means to meet is on its way to the house. She went for two
        -- carrots 90 the other way and was back as it stood at the machine,
        -- which its first pound broke (SV1, winter day 285).
        local boss=plan.boss
        local inbound=plan.choice=="solo" and (plan.kind=="bearger" or plan.kind=="deerclops") and boss and boss:IsValid() and not boss:IsAsleep()
        if (clearOfBoss and not inbound or hungry) and require("wicker_foraging").RaidRation(house,plan) then return true end
        if Raid.Exposure(scene,scene.here,plan.center)>=0 and #scene.chasers==0 then
            local survival=require("wicker_survival")
            local solo=plan.choice=="solo"
            if solo and plan.kind=="deerclops" and survival.StageFire(house,plan) then return true end
            -- A retreat can outlast the daylight even without a combat order.
            if survival.GuardLight(house,false,false,plan) then return true end
            if (not solo or not survival.WatchLit(house.actor,scene.here)) and raidSupplies(house,plan,solo) then return true end
            return false,solo and "guarding the outdoor raid site" or "holding clear of the giant and base",1,waitSignal
        end
        if plan.choice~="solo" and #scene.chasers==0 and bossDistance>20^2 and raidSupplies(house,plan,true) then return true end
        local coming=plan.warning and not plan.boss and #scene.chasers==0 and Raid.Timed(plan.kind)
        -- By night the road is dark beyond the hearth: the lamp goes on first.
        if coming and TheWorld.state.isnight and scene.light<12 and require("wicker_survival").TravelLight(house) then return true end
        local leg=coming and raidExit(house,scene,plan.center) or choose(house,"raid",plan.center,scene,st)
        if leg then st.raid.detour=nil else leg=detour(house,scene,plan.center,st.raid,"raid_detour",Raid.Exposure) end
        if leg and #scene.chasers==0 and (TheWorld.state.isnight or TheWorld.state.isdusk
            or plan.warning and plan.choice=="solo" and not plan.boss) then
            -- Check the duration of the light even on a detour away from a
            -- live giant. A bright sample alone expires during the walk.
            local survival=require("wicker_survival")
            if survival.PostAccess(house.actor,leg.point) then
                leg.watch=true
            else
                if survival.LeaveGlow(house,false,leg.point) or survival.GuardLight(house,true) then return true end
                leg=nil
            end
        end
        if leg then return walk(house,leg,plan.center) end
        -- The edge of a lit corridor can be the last accessible site.
        -- A paid fire there is safer than waiting for the light to fade.
        if #scene.chasers==0 then
            -- Not where she cannot stay: a step refused on the way out, she lit
            -- two fires 60 from home, went on, and stood at her post without a
            -- log until she was at zero degrees (SV1).
            if plan.choice=="solo" and plan.kind=="deerclops" and (not coming or Raid.PostFits(plan,scene.here))
                and require("wicker_survival").StageFire(house,plan) then return true end
            if raidSupplies(house,plan) then return true end
        end
        if plan.boss and plan.boss:IsValid() and require("wicker_combat_duel").BreakOut(house,plan.boss,
            function(point) return TheWorld.state.isday or require("wicker_survival").WatchLit(house.actor,point) end) then return true end
        -- Waiting beside a giant that follows her is a free hit for it. Fight
        -- from here if the kit allows, otherwise just gain distance.
        if #scene.chasers>0 and plan.boss and plan.boss:IsValid() and plan.boss.components.combat.target==house.actor then
            local acted,why,delay,signal=Response.Engage(house,plan)
            if acted or signal=="combat_cooldown" then return acted,why,delay,signal end
            local away=choose(house,"escape",plan.center,scene,st)
            if away then return walk(house,away,plan.center) end
            if require("wicker_combat_duel").Space(house,plan.boss) then return true end
            -- Backed into a corner she stood twenty seconds under a spider
            -- queen that walks at a third of her pace (E05).
            away=wayOut(house,scene) or breakout(scene)
            if away then return walk(house,away,plan.center) end
            local pinned=house.pinned
            if not pinned or now()-pinned.seen>3 then pinned={since=now()};house.pinned=pinned end
            pinned.seen=now()
            if now()-pinned.since>=1 then
                local struck,because,pause,wake=require("wicker_combat").Cornered(house,plan.boss)
                if struck or wake then return struck,because,pause,wake end
            end
            return false,"waiting for an open and lit giant escape route",.25,"combat_route"
        end
        return false,"waiting for an open and lit giant escape route",1,waitSignal
    end
    if #scene.chasers>0 then
        st.lastDanger=now()
        turnForRefuge(house,scene)
        local escape=choose(house,"escape",plan.home,scene,st)
        if escape then return walk(house,escape,plan.home) end
        return false,"pursuers block the escape routes",1,"retreat"
    end
    local hunger=house.actor.components.hunger
    if hunger and hunger:GetPercent()<.35 and (plan.id=="hound_shelter" or plan.id=="retreat_recover") then
        if require("wicker_meals").CampRation(house) then return true end
        if require("wicker_foraging").ShelterRation(house,function(point) return corridor(scene,point) end) then return true end
    end
    if plan.id=="retreat_recover" and returnGear and returnGear(house) then return true end
    if plan.hold then
        turnForRefuge(house,scene)
        local goal=scene.refuge and scene.refuge:GetPosition()
        if goal and scene.here:DistSq(goal)>4^2 then
            local back=choose(house,"return",goal,scene,st)
            if back then return walk(house,back,plan.home) end
        end
        return waitHere(house,plan,"watching for renewed pursuit",1)
    end
    local mode=plan.id=="hound_shelter" and "shelter" or "return"
    if mode=="return" and (not plan.home or Retreat.BackAtCamp(house,plan.home)) then
        TheWorld.components.wicker_survivor.retreat=nil
        return "completed","reached home after retreat"
    end
    -- At a safe fire the first leg can fit the remaining torch while the
    -- walk home cannot. Once pursuit ends, budget the whole trip or dawn.
    if mode=="return" and TheWorld.state.isnight and scene.light<math.huge then
        local clock=TheWorld.net and TheWorld.net.components.clock
        local dawn=clock and clock:GetTimeUntilPhase("day")
        local dark=require("wicker_dark")
        if dawn and scene.light<dawn+3 and not dark.BrightNightForecast()
            and dark.FixedLightAt(house.actor,scene.here,dawn)
            and not dark.OneWay(house.actor,plan.home,true) then
            return false,"waiting in lasting light for a safe return",1,"retreat"
        end
    end
    if mode=="shelter" then
        -- Ahead of every wait below: with no lit post to be had she waited in
        -- her shirt to the last (E05).
        local wave=TheWorld.components.hounded
        if Retreat.HoundArmorDue(house.actor) and Retreat.Dress(house) then return true end
        -- She waited twenty seconds by the fire with grass and twigs in the
        -- pack, fought her way out of its light and had no torch (E05).
        if wave and wave:GetWarning() and not wave:GetAttacking() and wave:GetTimeToAttack()>Retreat.TORCH_TIME
            and require("wicker_survival").PackRaidTorch(house,{warning=true,kind="hound",home=plan.home}) then return true end
    end
    if mode=="shelter" and plan.home and TheWorld.state.issummer then
        -- The post lies away from the cold fire. Called back and forth between
        -- them she met the pack at 77 degrees with half her health gone (E05).
        -- While the heat bears on her the wave is awaited beside the fire.
        local Summer=require("wicker_summer")
        local cooling=Summer.CoolingNow(house,plan.home)
        local wave=TheWorld.components.hounded
        local heat=house.actor.components.temperature
        -- Reserve the departure window for the trip away from home. A
        -- fridge visit must still fit when the lid finishes opening.
        local function warned() return wave and wave:GetWarning() and not wave:GetAttacking() and not house.actor:HasTag("playerghost") end
        local function canCool()
            if not warned() then return false end
            if wave:GetTimeToAttack()>=20 then return true end
            return heat and heat:GetCurrent()>=58 and not cooling.box
        end
        if cooling and canCool() then
            if require("wicker_village_gear").Prepare(house,{kind="hound",shelter=scene.here},warned) then return true end
            if Summer.Work(house,plan.home,cooling,nil,canCool)==true then return true end
            return false,"awaiting the hounds beside the cold fire",1,"temperature"
        end
    end
    -- The same in the cold. Called from the pit to the post and back every four
    -- seconds, she fell from 7 degrees to 0 and met the pack freezing (SV1).
    local heat=house.actor.components.temperature
    local wave=TheWorld.components.hounded
    local field=plan.home and scene.here:DistSq(plan.home)>30^2
    local function warned() return wave and wave:GetWarning() and not wave:GetAttacking() and not house.actor:HasTag("playerghost") end
    house.waveHeat=mode=="shelter" and plan.home and heat and not TheWorld.state.issummer and warned()
        and heat:GetCurrent()<(house.waveHeat and now()<house.waveHeat and Cold.WAVE_HEAT or Cold.WAVE_START) and now()+3 or nil
    if house.waveHeat and field then
        -- The giant's fire can still warm her for the next wave. Stay on
        -- this side of camp and use only an already lit, reachable fire.
        local function post(point)
            return warned() and #scene.chasers==0 and corridor(scene,point,house.actor:GetPosition())
        end
        local step=#scene.chasers==0 and heat:GetCurrent()<Cold.Goal(house)
            and require("wicker_survival").FieldWarmth(house,plan.home,nil,post)
        if step=="continue" then return waitHere(house,plan,"warming at the field post",1) end
        if step then return step end
        house.waveHeat=nil
    elseif house.waveHeat then
        if wave:GetTimeToAttack()>Retreat.DRESS_TIME then
            local step,run=Response.Sidearm(house,plan.home)
            if step and run()==true then return true end
            step,run=Response.WaveSuit(house,plan.home,warned)
            if step and run()==true then return true end
        end
        local acted,why,delay,signal,phase=Cold.Work(house,plan.home,require("wicker_survival").UseFuel)
        if acted then return acted end
        if phase=="warming" then return false,"awaiting the hounds beside the fire",1,"temperature" end
    end
    if mode=="shelter" and plan.choice=="solo" and TheWorld.state.isnight then
        -- A dying light may already fail every candidate route, including
        -- the post we occupy. Defend or tend it before selecting a new one.
        local acted,why,delay,signal=Response.Intercept(house,plan,true)
        if acted or signal then return acted,why,delay,signal end
    end
    local leg=choose(house,mode,plan.home,scene,st)
    if mode=="shelter" then
        leg=leg or choose(house,"depart",plan.home,scene,st)
        -- Overlapping plots may require a side step before the next
        -- safe exit. Reuse the bounded search, only during a warning.
        if not leg and warned() and #scene.chasers==0 and exposure(scene,scene.here,plan.home)<0 then
            leg=detour(house,scene,plan.home,st,"depart",exposure)
        else
            st.detour=nil
        end
    end
    if leg and mode=="shelter" and plan.choice=="solo" then
        local supplied,acted,horizon=Response.PostLight(house,plan,leg.point,true)
        if acted then return acted end
        if supplied==false then
            -- Dusk brightness cannot carry the watch. Look for a real
            -- refuge before committing to a new leg away from the hearth.
            scene.fixedUntil=horizon
            leg=choose(house,mode,plan.home,scene,st)
            if not leg or not require("wicker_survival").PostAccess(house.actor,leg.point) then
                return waitHere(house,plan,"no sustained light at the hound post",1)
            end
        end
        leg.watch=true
    end
    if not leg then return waitHere(house,plan,"waiting for a clear and lit route",2) end
    if leg.mode=="shelter" then
        st.shelterX,st.shelterZ=leg.point.x,leg.point.z
        local wave=TheWorld.components.hounded
        if plan.home and wave:GetWarning() and not wave:GetAttacking() then
            local intent={kind="hound",shelter=leg.point}
            local function warningStillActive()
                return wave:GetWarning() and not wave:GetAttacking()
                    and not house.actor:HasTag("playerghost")
            end
            -- A tree guard had worn out her grass suit. Told of the hounds 48 s
            -- ahead, with grass at home, she stood at the post in nothing and
            -- took 40 a bite (E05).
            if wave:GetTimeToAttack()>Retreat.DRESS_TIME then
                local step,run=Response.Sidearm(house,plan.home)
                if step and run()==true then return true end
                step,run=Response.WaveSuit(house,plan.home,warningStillActive)
                if step and run()==true then return true end
            end
            if require("wicker_village_gear").Prepare(house,intent,warningStillActive) then return true end
        end
        if scene.here:DistSq(leg.point)<=shelterReachSq then
            if plan.choice=="solo" then
                local acted,why,delay,signal=Response.Intercept(house,plan)
                if acted or signal then return acted,why,delay,signal end
            end
            return false,"holding at the hound staging point",2,"retreat"
        end
    end
    return walk(house,leg,plan.home)
end

-- Between two bites the pack never left her the quiet moment to put it on:
-- she died in her shirt with a grass suit in the pack (E05).
function Retreat.Dress(house,guard)
    local actor=house.actor
    local inv=actor.components.inventory
    local worn=inv.equipslots and inv.equipslots[EQUIPSLOTS.BODY]
    if worn and (guard or worn.components.armor or worn.components.container) then return false end
    local function wearable(i)
        local eq,armor=i.components.equippable,i.components.armor
        return eq and armor and eq.equipslot==EQUIPSLOTS.BODY and (armor.condition or 0)>0 and (armor.absorb_percent or 0)>=.5
            and not (eq.IsRestricted and eq:IsRestricted(actor))
    end
    local best
    for _,i in ipairs(inv:FindItems(wearable)) do
        if not best or i.components.armor.absorb_percent>best.components.armor.absorb_percent then best=i end
    end
    if not best then return false end
    return house:inventoryAction(best,ACTIONS.EQUIP,function()
        return wearable(best) and best.components.inventoryitem:GetGrandOwner()==actor
            and (not guard or not inv:GetEquippedItem(EQUIPSLOTS.BODY) and guard())
    end,guard and "DRESS_FOR_VINES" or "DRESS_FOR_HOUNDS")
end

local failed={[Nav.NoRoute]=true,timeout=true,NO_PATH=true,NO_PATH_FOUND=true,["native action failed"]=true}
function Retreat.Result(house,action,ok,why)
    local leg=action and action.wickerRetreat
    if not leg or leg.settled or action.wickerCancelled then return end
    leg.settled=true
    local model=TheWorld.components.wicker_experience
    if ok and house.actor:GetPosition():DistSq(leg.point)<=4 then
        if model then
            model:RecordMetric(leg.key,"seconds",math.max(0,GetTime()-leg.start))
            model:RecordMetric(leg.key,"failure",0)
        end
        local st=TheWorld.components.wicker_survivor.retreat
        if st and leg.mode=="return" then
            st.trail=st.trail or {}
            st.trail[#st.trail+1]=cell(house.actor:GetPosition(),3)
            if #st.trail>6 then table.remove(st.trail,1) end
        end
    elseif not ok and not leg.changed and failed[why] then
        local blocked=house.retreatBlocked or {}
        house.retreatBlocked=blocked
        for k,t in pairs(blocked) do if t<=GetTime() then blocked[k]=nil end end
        blocked[leg.key]=GetTime()+20
        if model then model:RecordMetric(leg.key,"failure",1) end
    end
end

return Retreat
