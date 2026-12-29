-- IsPassableAtPoint includes visual shore overhangs. Walk on physical land
-- tiles (including docks), or on the actor's own platform.
local Nav={}
local TILE=4
local LIMIT=400
local NO_ROUTE="no walkable land route"
local SEARCHING="finding a long land route"
local Keep=require("wicker_keepout")
local Hazard=require("wicker_route_hazards")

local function platform(actor)
    return actor.GetCurrentPlatform and actor:GetCurrentPlatform()
end

local function onLand(map,x,z,deck)
    return map:IsAboveGroundAtPoint(x,0,z) or deck and map:GetPlatformAtPoint(x,0,z)==deck
end

-- Map:IsPointNearHole runs one FindEntities per point. Route and reading-site
-- checks sample hundreds of points per pass, nearly always with no hole in
-- sight. Fetch the "groundhole" entities once per frame for a 48-unit area
-- and apply the game's own test to that list: the same answer, one query.
-- Only the stock implementation is replaced; scripted maps keep their own.
local HOLE_TAGS={"groundhole"}
local HOLE_AREA=48
local holeArea
-- For the stock function, the index of its private DEPLOY_EXTRA_SPACING
-- upvalue (raised at run time as prefabs register spacing); false otherwise.
local stockHole={}
local function spacingSlot(fn)
    local slot=stockHole[fn]
    if slot==nil then
        slot=false
        local info=debug and debug.getinfo and debug.getinfo(fn,"S")
        if info and type(info.source)=="string" and info.source:find("components/map",1,true) and debug.getupvalue then
            for i=1,16 do
                local name=debug.getupvalue(fn,i)
                if name==nil then break end
                if name=="DEPLOY_EXTRA_SPACING" then slot=i break end
            end
        end
        stockHole[fn]=slot
    end
    return slot
end

local function holesAround(x,z,reach)
    local now=GetTime()
    local a=holeArea
    if a and a.time==now then
        local dx,dz=x-a.x,z-a.z
        if dx*dx+dz*dz<=(HOLE_AREA-reach)^2 then return a.list end
    end
    local found=TheSim:FindEntities(x,0,z,HOLE_AREA,HOLE_TAGS)
    holeArea={time=now,x=x,z=z,list=found}
    return found
end

function Nav.NearHole(map,pt,range)
    range=range or .5
    local fn=map.IsPointNearHole
    local slot=spacingSlot(fn)
    local spacing=slot and select(2,debug.getupvalue(fn,slot))
    local reach=type(spacing)=="number" and spacing+range
    if not reach or reach>HOLE_AREA*.25 or not TheSim or not TheSim.FindEntities then
        return map:IsPointNearHole(pt,range)
    end
    local x,z=pt.x,pt.z
    local list=holesAround(x,z,reach)
    if #list==0 then return false end
    -- The stock loop visits the query result nearest first.
    local near={}
    for _,hole in ipairs(list) do
        if hole:IsValid() then
            local hx,_,hz=hole.Transform:GetWorldPosition()
            local d=(hx-x)^2+(hz-z)^2
            if d<=reach*reach then near[#near+1]={hole=hole,d=d} end
        end
    end
    table.sort(near,function(a,b) return a.d<b.d end)
    for _,row in ipairs(near) do
        local hole=row.hole
        local radius=(hole._groundhole_outerradius or hole:GetPhysicsRadius(0))+(hole._groundhole_rangeoverride or range)
        if row.d<radius*radius then
            local inner=hole._groundhole_innerradius
            return inner==nil or row.d>=inner*inner
        end
    end
    return false
end

-- Passable ground that is not at a sinkhole or similar ground hole.
function Nav.Ground(pt)
    local map=TheWorld.Map
    return map:IsPassableAtPoint(pt.x,0,pt.z) and not Nav.NearHole(map,pt)
end

local function probe(map,x,z,r,deck)
    return onLand(map,x,z,deck) and onLand(map,x-r,z,deck) and onLand(map,x+r,z,deck)
        and onLand(map,x,z-r,deck) and onLand(map,x,z+r,deck)
        and map:IsPassableAtPoint(x,0,z) and not Nav.NearHole(map,Vector3(x,0,z))
end

-- Route checks re-test the same land points many times per second (each
-- decision pass and each frame's action validation). Terrain is static and
-- sinkholes come and go over minutes, so a 5 s cache keyed at 1/16 unit is
-- exact for repeated points. Platform (boat) footing is never cached.
local footingCache=require("robot/perception").TTLCache(5,20000)
local function footing(map,x,z,r,deck)
    if deck or map~=TheWorld.Map then return probe(map,x,z,r,deck) end
    local key=math.floor(x*16+.5)..":"..math.floor(z*16+.5)..":"..math.floor(r*100+.5)
    local hit=footingCache:Get(key)
    if hit==nil then
        hit=probe(map,x,z,r,deck) and true or false
        footingCache:Set(key,hit)
    end
    return hit
end

-- The drawn shore reaches past the last land tile. She can be knocked onto
-- it, and from there the pathfinder, which reads tiles, calls every line
-- blocked: no strike, no way off, and a moose pecked her to death in 25 s
-- (E05). Lines are read from where they first touch land.
local LIP=3
function Nav.Inland(a,b)
    local map=TheWorld.Map
    if not map or not map.IsAboveGroundAtPoint or map:IsAboveGroundAtPoint(a.x,0,a.z) then return a end
    if map.GetPlatformAtPoint and map:GetPlatformAtPoint(a.x,0,a.z) then return a end
    local dx,dz=b.x-a.x,b.z-a.z
    local length=math.sqrt(dx*dx+dz*dz)
    for d=.25,math.min(LIP,length),.25 do
        local x,z=a.x+dx*d/length,a.z+dz*d/length
        if not map:IsPassableAtPoint(x,0,z) then return a end
        if map:IsAboveGroundAtPoint(x,0,z) then return Vector3(x,0,z) end
    end
    return a
end

-- A den stands on its own web and web closed every road, so the third-stage den
-- she was sent to break had "no walkable land route": two queens came out of it
-- (SV1). Round the den she is breaking web is ground, and so is a way that
-- starts on it.
Nav.WEB=20
function Nav.OpenWeb(p,seconds) Nav.web={x=p.x,z=p.z,till=GetTime()+seconds} end
function Nav.WebOpened(x,z)
    local w=Nav.web
    return w~=nil and GetTime()<w.till and (x-w.x)^2+(z-w.z)^2<=Nav.WEB^2
end
local function webOpen(a,b)
    if Nav.WebOpened(a.x,a.z) or Nav.WebOpened(b.x,b.z) then return true end
    local creep=TheWorld.GroundCreep
    return creep and creep.OnCreep and creep:OnCreep(a.x,0,a.z) or false
end

function Nav.Clear(a,b,caps)
    if not (caps and caps.allowocean) then a,b=Nav.Inland(a,b),Nav.Inland(b,a) end
    if not (caps and caps.ignorecreep) and webOpen(a,b) then
        local open={}
        for k,v in pairs(caps or {}) do open[k]=v end
        open.ignorecreep=true
        caps=open
    end
    return TheWorld.Pathfinder:IsClear(a.x,0,a.z,b.x,0,b.z,caps or {})
end

-- A segment may start on the wrong side of the graphics overhang when the
-- actor is already stuck. Permit only a short, passable exit onto solid land.
-- Shared with timed combat, which needs its own wider, uncached
-- shoreline checks but must respect the same moving hazard boundaries.
function Nav.BlockedSegment(a,b,atBank,fightingShade)
    return Keep.Blocks(a,b) or Hazard.Crossing(a.x,a.z,b.x,b.z,atBank,fightingShade)
end

function Nav.Leg(actor,a,b,checkWalls,atBank,fightingShade)
    local map=TheWorld.Map
    local deck=platform(actor)
    local r=math.min(.45,actor.GetPhysicsRadius and actor:GetPhysicsRadius(.45) or .45)
    local dx,dz=b.x-a.x,b.z-a.z
    local length=math.sqrt(dx*dx+dz*dz)
    if Nav.BlockedSegment(a,b,atBank,fightingShade) then return false end
    if checkWalls and not Nav.Clear(a,b,
        deck and {allowocean=true,ignorewalls=false} or fightingShade and {ignorewalls=false}
            or actor.components.locomotor.pathcaps or {}) then return false end
    if not map.IsAboveGroundAtPoint then return map:IsPassableAtPoint(b.x,0,b.z) end
    local n=math.max(1,math.ceil(length))
    local grounded,centerOnGround=false,false
    for i=0,n do
        local t=i/n
        local x,z=a.x+t*dx,a.z+t*dz
        if footing(map,x,z,r,deck) then
            grounded,centerOnGround=true,true
        elseif grounded or i==n or t*length>LIP or not map:IsPassableAtPoint(x,0,z) then
            return false
        else
            local land=onLand(map,x,z,deck)
            if centerOnGround and not land then return false end
            centerOnGround=land
        end
    end
    return true
end

-- What Nav.Leg refused, for the log.
function Nav.Blocker(actor,a,b)
    if Keep.Blocks(a,b) then return "kept ground" end
    local hazard=Hazard.Crossing(a.x,a.z,b.x,b.z)
    if hazard then return tostring(hazard) end
    local caps=actor.components.locomotor.pathcaps or {}
    if not Nav.Clear(a,b,caps) then
        local function with(name)
            local c={}
            for k,v in pairs(caps) do c[k]=v end
            c[name]=true
            return Nav.Clear(a,b,c)
        end
        local by=with("ignorewalls") and "wall" or with("ignorecreep") and "web" or with("allowocean") and "water" or "pathfinder"
        return string.format("%s@%.1f_%.1f",by,a.x,a.z)
    end
    return "footing"
end

-- No solid body (pot, chest, fire pit, wall) occupies her footprint at p.
-- A walk to such a point pushes into the building and never arrives.
local SOLID_SKIP={"INLIMBO","FX","DECOR","player","_inventoryitem"}
function Nav.Clearance(actor,p,ignore)
    local mine=actor:GetPhysicsRadius(.5)
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,mine+4,nil,SOLID_SKIP)) do
        local body=v~=actor and v~=ignore and v.Physics and v:GetPhysicsRadius(0) or 0
        if body>0 and not (v.components and v.components.locomotor) then
            local x,_,z=v.Transform:GetWorldPosition()
            if (x-p.x)^2+(z-p.z)^2<(body+mine+.1)^2 then return false end
        end
    end
    return true
end

function Nav.Surface(p)
    local map=TheWorld.Map
    if not map:IsPassableAtPoint(p:Get()) or Nav.NearHole(map,p) then return nil end
    local deck=map:GetPlatformAtPoint(p:Get())
    if deck then return deck end
    if not map.IsAboveGroundAtPoint or map:IsAboveGroundAtPoint(p:Get()) then return false end
end

-- One unobstructed land/deck leg and, if necessary, one stock platform hop.
-- A boat on the far side of open water is not a walking route.
function Nav.Connected(actor,p,to)
    local origin=actor:GetPosition()
    if Hazard.Crossing(origin.x,origin.z,p.x,p.z) then return false end
    local from=actor:GetCurrentPlatform() or false
    local dist=origin:Dist(p)
    if dist<.2 then return from==to end
    local delta=(p-origin)*(1/dist)
    local caps=actor.components.locomotor.pathcaps or {}
    if not TheWorld.Pathfinder:IsClear(origin.x,0,origin.z,p.x,0,p.z,
        (from or to) and {allowocean=true,ignorewalls=caps.ignorewalls} or caps) then return false end
    if from==to then return Nav.Leg(actor,origin,p) end
    local loco=actor.components.locomotor
    if not loco.allow_platform_hopping or not actor.components.embarker or
        to and not loco:IsValidDestinationPlatform(from or nil,to) then return false end
    local hop=loco:GetHopDistance(loco:GetSpeedMultiplier())
    if from and from.components.walkableplatform.max_hop_distance then
        hop=math.min(hop,from.components.walkableplatform.max_hop_distance)
    end
    local last=origin
    for d=.5,dist+.499,.5 do
        local q=origin+delta*math.min(d,dist)
        local at=Nav.Surface(q)
        if at~=from then
            -- Preview the native edge scan without advancing its hop-delay bookkeeping.
            local ok,_,_,platform=loco:ScanForPlatformInDir_Internal(from or nil,TheWorld.Map,last.x,last.z,
                delta.x,delta.z,hop/.5,nil,.5,true,false)
            return ok and (platform or false)==to
        end
        last=q
    end
    return false
end

function Nav.NativeReach(actor,action,target)
    if action.arrivedist then return action.arrivedist end
    local native=action.action
    local radius=target and actor:GetPhysicsRadius(0)+target:GetPhysicsRadius(0)+.15 or .15
    if action.distance and target then return math.max(radius,action.distance) end
    radius=math.max(radius,action.distance or 0)
    local extra=native.extra_arrive_dist
    if extra then
        local dest={inst=target,GetPoint=function()
            if target then return target.Transform:GetWorldPosition() end
            return action:GetActionPoint():Get()
        end}
        radius=radius+(extra(actor,dest,action,radius) or 0)
    end
    return math.max(radius,native.mindistance or 0)
end

local function stoppingPoint(at,dest,reach)
    local d=at:Dist(dest)
    if d<=reach then return at end
    return dest+(at-dest)*(reach/d)
end

-- The interaction may reach over a wire. The actor may not. Recheck the
-- live endpoint even when target movement is too small to replan the path.
function Nav.ApproachHazard(actor,a,point)
    local here=actor:GetPosition()
    local side=a.wickerSpringBank or a.wickerBoxSide
    if side=="box" and a.target and a.target:IsValid() then
        local dest=a.target:GetPosition()
        local danger,root=Hazard.At(dest.x,dest.z,side,a.wickerShadeFight)
        if danger then return danger,root end
        point=stoppingPoint(here,dest,Nav.NativeReach(actor,a,a.target))
        -- The native last step can settle within the wire's running
        -- margin. Once in range, a pour takes no step across the wire.
        -- Re-evaluate on every check in case the target moves away.
        if a.wickerStep=="DOUSE_FIRE" and rawequal(point,here) then
            return Hazard.At(here.x,here.z,"contact","electric fence")
        end
    end
    local danger,root=Hazard.Crossing(here.x,here.z,point.x,point.z,side,a.wickerShadeFight)
    if danger then return danger,root end
    return Hazard.At(point.x,point.z,side=="box" and "contact" or side,a.wickerShadeFight)
end

local function closeEnough(a,b,d) return a:DistSq(b)<=d*d end

-- Where her body touches a solid target (pot, chest, fire pit). A walk that
-- ends closer than this pushes into the target and never arrives.
local function contact(actor,target)
    local body=target and target.GetPhysicsRadius and target:GetPhysicsRadius(0) or 0
    if body<=0 then return 0 end
    return body+actor:GetPhysicsRadius(0)
end
Nav.Contact=contact

local function usableGoals(actor,goal,reach,target)
    local goals={}
    local map=TheWorld.Map
    local r=math.min(.45,actor:GetPhysicsRadius(.45))
    local deck=platform(actor)
    local touch=contact(actor,target)
    -- A solid target's centre is inside its own body.
    if touch==0 and footing(map,goal.x,goal.z,r,deck) then goals[1]=goal end
    if reach<=.2 then return goals end
    local from=actor:GetPosition()
    local angle=math.atan2(from.z-goal.z,from.x-goal.x)
    for i=0,15 do
        local theta=angle+math.ceil(i/2)*(i%2==1 and -1 or 1)*math.pi/8
        -- WALKTO may finish .15 units short. Leave room for that stop
        -- inside the range of the original action at the edge of the bank,
        -- but stay outside the target's body: the native action covers the
        -- last step from there.
        local radius=math.max(0,reach-.30,touch>0 and touch+.15 or 0)
        local x,z=goal.x+radius*math.cos(theta),goal.z+radius*math.sin(theta)
        if footing(map,x,z,r,deck) then goals[#goals+1]=Vector3(x,0,z) end
    end
    return goals
end

local function visible(actor,a,p) return Nav.Leg(actor,a,p,true) end
local dirs={{1,0},{0,1},{-1,0},{0,-1}}
local function tileKey(x,z) return x.."/"..z end

-- A bounded A* on four-connected land tiles. Four-connected edges cannot
-- slip diagonally between two ocean tiles. The returned path is smoothed with
-- native line-of-sight and a footprint check before each submitted waypoint.
local function search(actor,start,goals,canWalk)
    canWalk=canWalk or visible
    local gx,gz=goals[1].x,goals[1].z
    local x0,_,z0=TheWorld.Map:GetTileCenterPoint(start.x,0,start.z)
    -- Contact rings can leave a walkable strip between tile centres. Spend
    -- the same bounded search on half tiles only when they block this leg.
    local stride=Hazard.Crossing(start.x,start.z,gx,gz)=="contact hazard" and TILE/2 or TILE
    local function priority(x,z,g) return g+math.sqrt((x-gx)^2+(z-gz)^2) end
    local queue,best={},{}
    local function insert(ix,iz,p,g,parent)
        local k=tileKey(ix,iz)
        if best[k] and best[k]<=g then return end
        best[k]=g
        queue[#queue+1]={x=ix,z=iz,p=p,g=g,f=priority(p.x,p.z,g),parent=parent,key=k}
    end
    for ix=-1,1 do for iz=-1,1 do
        local p=Vector3(x0+stride*ix,0,z0+stride*iz)
        if canWalk(actor,start,p) then insert(ix,iz,p,math.sqrt(start:DistSq(p))) end
    end end
    for _=1,LIMIT do
        if #queue==0 then return end
        local idx=1
        for i=2,#queue do if queue[i].f<queue[idx].f then idx=i end end
        local node=queue[idx]
        queue[idx]=queue[#queue]
        queue[#queue]=nil
        if best[node.key]==node.g then
            for _,goal in ipairs(goals) do
                if closeEnough(node.p,goal,7) and canWalk(actor,node.p,goal) then
                    local path={goal}
                    while node do table.insert(path,1,node.p); node=node.parent end
                    return path
                end
            end
            for _,dir in ipairs(dirs) do
                local ix,iz=node.x+dir[1],node.z+dir[2]
                local cost=node.g+stride
                local k=tileKey(ix,iz)
                if not best[k] or cost<best[k] then
                    local p=Vector3(x0+stride*ix,0,z0+stride*iz)
                    if canWalk(actor,node.p,p) then insert(ix,iz,p,cost,node) end
                end
            end
        end
    end
end

local function nextPoint(actor,path,from)
    for i=#path,1,-1 do
        if not closeEnough(from,path[i],.25) and closeEnough(from,path[i],28) and visible(actor,from,path[i]) then
            return path[i]
        end
    end
end

-- Food and water planners need the length of both legs before committing.
-- Nearby banks share the tile search; every concrete leg is rechecked for
-- the exact endpoints, and the caller still checks animals, light and time.
function Nav.Itinerary(actor,from,to,checkWalls,canWalk,profile)
    if not TheWorld.Map.GetTileCenterPoint then return end
    if canWalk and canWalk(actor,from,to) or not canWalk and Nav.Leg(actor,from,to,checkWalls) then return end
    canWalk=canWalk or visible
    local now=GetTime()
    local memo=actor._wickerCoastalTrips
    if not memo or now>=memo.expires then
        memo={expires=now+12,paths={}}
        actor._wickerCoastalTrips=memo
    end
    local key=(profile or "land")..":"..tileKey(math.floor(from.x/TILE),math.floor(from.z/TILE))..">"..
        tileKey(math.floor(to.x/TILE),math.floor(to.z/TILE))
    local path=memo.paths[key]
    if path==nil then
        if memo.at~=now then memo.at,memo.searched=now,0 end
        if memo.searched>=2 then return end
        memo.searched=memo.searched+1
        path=search(actor,from,{to},canWalk) or false
        memo.paths[key]=path
    end
    if not path then return end
    local origin,index=from,1
    local result={}
    while index<=#path do
        local found
        for i=#path,index,-1 do
            local point=i==#path and to or path[i]
            if closeEnough(origin,point,28) and canWalk(actor,origin,point) then
                result[#result+1]=point
                origin,index,found=point,i+1,true
                break
            end
        end
        if not found then return end
    end
    return result
end

local function fails(cache,from,dest,task)
    cache.failure={from=from,dest=dest,task=task,expires=GetTime()+16,revision=Hazard.Revision()}
    return nil,NO_ROUTE
end

function Nav.Plan(actor,a,cache,shortOnly)
    cache=cache or {}
    local map=TheWorld.Map
    local id=a.action.id
    local target=a.target
    local dest=target and target:IsValid() and target:GetPosition() or a:GetActionPoint()
    if not dest or not map.IsAboveGroundAtPoint or not map.GetTileCenterPoint then return end
    if a.action.instant or a.action.do_not_locomote or a.options and (a.options.instant or a.options.do_not_locomote)
        or a.distance==math.huge or actor:HasTag("playerghost") then return end
    local ii=target and target.components.inventoryitem
    if target==actor or ii and ii:GetGrandOwner()==actor then return end
    -- The fishing rod explicitly checks cast range at the shore, and the
    -- water-tree workflow previews native platform hops before dispatch.
    if id:match("^OCEAN_FISHING_") then return end
    -- A boat kit is deployed from the shore onto open water.
    if id=="DEPLOY" and a.invobject and a.invobject:HasTag("boatbuilder") then return end
    -- Rowing aims at the water beside her own boat.
    if id:match("^ROW") and actor:GetCurrentPlatform() then return end
    local from=actor:GetPosition()
    -- A shot from where she stands takes no road to the target's foot.
    if a.wickerStandoff and closeEnough(from,dest,a.wickerStandoff) then return end
    -- No work or walk ends inside ground she keeps out of (the player's own
    -- move or stand-by mark opens its circle).
    if Keep.Contains(dest) then return fails(cache,from,dest,a.wickerStep or id) end
    -- Only a rooted-plant fight can cross that plant's perimeter. Keep
    -- checking the shoreline, player exclusions, walls and electric fences.
    if a.wickerShadeFight then
        if Nav.Leg(actor,from,dest,true,nil,a.wickerShadeFight) then return end
        return nil,NO_ROUTE
    end
    if a.wickerSpringBank then
        -- The water worker has already walked to this bank. Native FILL
        -- stops at contact, not at the spring's centre.
        local bank=a.wickerSpringBank
        if closeEnough(from,bank,3.5) and not Hazard.At(bank.x,bank.z,true)
            and Nav.Leg(actor,from,bank,true,true) then return end
        return fails(cache,from,dest,a.wickerStep or id)
    end
    -- What she lets go at her own feet takes no step. Her pack was full in a
    -- Brightshade's margin by the chest, the drop that would free a slot for a
    -- meal was refused for the ground she stood on, and she starved in 36
    -- hours with 1440 fruit in store (SV1).
    if id=="DROP" and not target and closeEnough(from,dest,1) then return end
    if not a.wickerRetreat and not a.wickerDuelTarget then
        -- Same margin as Stock:available: a chest is opened from its safe
        -- side. The actuator's per-frame checks read this mark as well.
        -- So is a loose item picked up: three warm hats lay a step inside it.
        local tc=target~=nil and target.components
        local service=tc and target.prefab=="firesuppressor"
            and (id=="ADDFUEL" or id=="ADDWETFUEL" or id=="TURNON" or id=="TURNOFF")
        a.wickerBoxSide=tc and ((service or tc.container~=nil or tc.harvestable~=nil or id=="SMOTHER" or a.wickerStep=="DOUSE_FIRE") and "box" or id=="PICKUP" and tc.inventoryitem~=nil) or nil
        local danger=Hazard.At(dest.x,dest.z,a.wickerBoxSide)
        if danger then return nil,"unsafe destination: "..danger,dest end
    end
    local reach=id=="WALKTO" and 0 or Nav.NativeReach(actor,a,target)
    -- A spin can pin her on a tile where even a zero-length walk is
    -- rejected. For a checked staff escape only the landing needs footing.
    if id=="BLINK" and a.wickerStep=="DUEL_MOON_BLINK" and a.wickerDuelTarget
        and a.wickerLanding and closeEnough(dest,a.wickerLanding,.01) and reach>0 and closeEnough(from,dest,reach)
        and Nav.Leg(actor,dest,dest) and not map:IsGroundTargetBlocked(dest) then return end
    if reach>0 and closeEnough(from,dest,reach) and Nav.Leg(actor,from,from) then return end
    -- Standing just outside a solid target's reach, the native action takes
    -- the last half step itself; a waypoint there would only repeat.
    local touch=reach>0 and contact(actor,target) or 0
    if touch>0 and closeEnough(from,dest,math.max(reach,touch+.15)+.5) and Nav.Leg(actor,from,from) then return end
    -- Land under the whole segment doesn't mean it is open. Dropping
    -- a coastal route at a fence sent the native walk back through the
    -- farm, away from the goal until the progress timer expired.
    local longWalk=id=="WALKTO" and not a.wickerRetreat and not a.wickerDuelTarget
        and not closeEnough(from,dest,28)
    if Nav.Leg(actor,from,dest,longWalk) then return end
    -- The last steps to a chest just inside a Brightshade's running margin.
    -- A target just beyond the wire is outside its margin, yet the leg
    -- to its centre crosses the wire. Approach the near side and let the
    -- native action stop within reach, checking the actual stopping point.
    local edge=a.wickerBoxSide and reach>0 and (Hazard.At(dest.x,dest.z)~=nil
        or a.wickerBoxSide=="box" and Hazard.Crossing(from.x,from.z,dest.x,dest.z)=="electric fence")
    -- Where she would stand is what counts. Only a side from which that spot
    -- is clear will do: from any other she walked up and turned back until
    -- she starved beside the seeds (E05).
    local function lastStep(at)
        local p=stoppingPoint(at,dest,reach)
        local box=a.wickerBoxSide=="box"
        return not Hazard.At(p.x,p.z,box and "contact" or true) and Nav.Leg(actor,at,p,true,a.wickerBoxSide)
    end
    if edge and closeEnough(from,dest,4) and lastStep(from) then
        if a.wickerBoxSide=="box" then actor._wickerBoxStand=GetTime()+4 end
        return
    end

    local key=a.wickerStep or id
    if map.GetPlatformAtPoint then
        local to=Nav.Surface(dest)
        if to~=nil and (platform(actor) or to) and Nav.Connected(actor,dest,to) then return end
    end
    local fail=cache.failure
    if fail and fail.revision==Hazard.Revision() and fail.task==key and fail.expires>GetTime() and closeEnough(fail.dest,dest,1)
        and closeEnough(fail.from,from,3) then return nil,NO_ROUTE end
    local goals=usableGoals(actor,dest,edge and math.max(reach,3.3) or reach,target)
    if edge then
        for i=#goals,1,-1 do if not lastStep(goals[i]) then table.remove(goals,i) end end
    end
    if #goals==0 then return fails(cache,from,dest,key) end
    -- Walking home from the heat is no flight. A Brightshade held the yard, no
    -- way round it was ever looked for, and she stood 57 from the hearth until
    -- the heat had all 125 of her health (SV1).
    local settled=a.wickerRetreat and a.wickerRetreat.mode=="thermal"
    if a.wickerRetreat and not settled or a.wickerDuelTarget and not a.wickerLongWay then
        -- Their planners rank complete threat-checked legs. A waypoint
        -- around the bay might put the actor between the chaser and the sea.
        return fails(cache,from,dest,key)
    end
    local saved=cache.route
    if saved and saved.task==key and closeEnough(saved.dest,dest,.35) and saved.expires>GetTime() then
        local p=nextPoint(actor,saved.path,from)
        if p then return p end
    end
    -- Where she stands already is no step. Three from a bundle of twigs in a
    -- Brightshade's margin she walked to her own feet for a day and a half
    -- (SV1). From a cleared side the native action takes the last steps.
    for i=#goals,1,-1 do
        if closeEnough(from,goals[i],.2) then
            if edge then
                if a.wickerBoxSide=="box" then actor._wickerBoxStand=GetTime()+4 end
                return
            end
            table.remove(goals,i)
        end
    end
    if #goals==0 then return fails(cache,from,dest,key) end
    for _,p in ipairs(goals) do
        if visible(actor,from,p) then return p end
    end
    -- A long route already found for this destination keeps leading.
    local Route=require("wicker_long_route")
    local long=cache.long
    if long and (long.task~=key or not closeEnough(long.dest,dest,1)) then
        Route.Kill(long.longRoute);long=nil;cache.long=nil
    end
    if not long or not long.longRoute or long.longRoute.status~="found" then
        local path=search(actor,from,goals)
        if path then
            local p=nextPoint(actor,path,from)
            if p then
                cache.route={path=path,dest=dest,task=key,expires=GetTime()+45}
                return p
            end
        end
    end
    if shortOnly then return fails(cache,from,dest,key) end
    -- Beyond the short tile search: her long-range A* (wicker_long_route,
    -- modelled on the Auto Walking mod). The search runs over a few frames;
    -- the caller waits in place meanwhile.
    if not long then long={task=key,dest=dest};cache.long=long end
    local status=Route.Status(actor,long,goals[1],Nav.Leg)
    if status=="searching" then return nil,SEARCHING end
    if status=="found" then
        local p=Route.Next(actor,long,Nav.Leg)
        if p then long.misses=nil;return p end
        -- No step can be walked from here. Off the route: search again. A
        -- step in reach that her footing refuses: the same search would
        -- return the same route (fresh trial 2026-12-18: a quarter day in
        -- place), so the next one leaves that node out. After a few such
        -- nodes the place counts as unreachable and the task backs off.
        local blocked=Route.Blocked(actor,long)
        Route.Kill(long.longRoute);long.longRoute=nil
        if blocked then
            long.misses=(long.misses or 0)+1
            if long.misses>Route.MAX_MISSES then
                cache.long=nil
                return fails(cache,from,dest,key)
            end
        end
        return nil,SEARCHING
    end
    cache.long=nil
    return fails(cache,from,dest,key)
end

Nav.NoRoute=NO_ROUTE
Nav.Searching=SEARCHING
return Nav
