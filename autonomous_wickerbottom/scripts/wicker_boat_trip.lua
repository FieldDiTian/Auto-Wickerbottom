local Move=require("wicker_move_state")
-- Crossing water to a marked destination, with the game's own boat actions.
--
-- The move order first asks her land navigation for a walking route. Only
-- when there is none and the straight line to the mark crosses the ocean does
-- she take a boat: she brings an oar (her own, one from home, or a new one
-- made from a log), uses a boat near the shore or deploys a boat kit from her
-- pack or home, walks aboard, raises any lowered anchor and rows. Each stroke
-- is the native ROW action at a point just past the deck edge, aimed at the
-- landing shore and corrected for the boat's drift. Near the shore she hops
-- off and walks the rest of the way.
local Boat={}
local STEP=2
local ROW_CD=.45
local OARS={"oar","oar_driftwood","oar_monkey","malbatross_beak","yotd_oar"}
local KITS={"boat_item","boat_grass_item","boat_ancient_item"}

local function ocean(x,z)
    return TheWorld.Map:IsOceanAtPoint(x,0,z,false)
end

-- Walk the straight line from a to b. Returns the last land point before the
-- water (launch) and the first land point after the last stretch of water
-- (landing), or nil when the line stays on land.
function Boat.Crossing(a,b)
    local dx,dz=b.x-a.x,b.z-a.z
    local length=math.sqrt(dx*dx+dz*dz)
    if length<STEP then return end
    local ux,uz=dx/length,dz/length
    local launch,landing,wet
    for d=0,length,STEP do
        local x,z=a.x+ux*d,a.z+uz*d
        if ocean(x,z) then
            if not wet and not launch then launch=Vector3(a.x+ux*math.max(0,d-STEP),0,a.z+uz*math.max(0,d-STEP)) end
            wet=true
        elseif wet then
            landing=Vector3(x,0,z)
            wet=false
        end
    end
    if not launch then return end
    return launch,landing or Vector3(b.x,0,b.z)
end

local function heldOar(h)
    local inv=h.actor.components.inventory
    local hand=inv:GetEquippedItem(EQUIPSLOTS.HANDS)
    if hand and hand.components.oar then return hand end
    return inv:FindItem(function(v) return v.components.oar~=nil end)
end

local function heldKit(h)
    return h.actor.components.inventory:FindItem(function(v)
        for _,id in ipairs(KITS) do if v.prefab==id then return true end end
    end)
end

local function usableBoat(v)
    return v:IsValid() and v:HasTag("boat") and v.components.boatphysics and not v:HasTag("burnt")
        and not (v.components.health and v.components.health:IsDead())
end

-- She can walk aboard only when land lies within a short hop of the deck.
local HOP=TUNING.WILSON_HOP_DISTANCE or 4
-- The land spot nearest `from` within a short hop of the deck, if any.
local function docked(boat,from)
    local p=boat:GetPosition()
    local r=boat:GetPhysicsRadius(4)
    local best,dist
    for i=0,23 do
        local a=2*math.pi*i/24
        for d=r+.5,r+HOP-1,.5 do
            local x,z=p.x+math.cos(a)*d,p.z+math.sin(a)*d
            if not ocean(x,z) and TheWorld.Map:IsPassableAtPoint(x,0,z) then
                local q=Vector3(x,0,z)
                local dd=from and q:DistSq(from) or 0
                if not best or dd<dist then best,dist=q,dd end
                break
            end
        end
    end
    return best
end

-- The shore spot must be one she can walk to from where she is.
-- She is already there when it is under two units away.
local function reachable(h,spot)
    if not spot then return false end
    local actor=h.actor
    if actor:GetPosition():DistSq(spot)<4 then return true end
    local Nav=require("wicker_land_navigation")
    local _,why=Nav.Plan(actor,BufferedAction(actor,nil,ACTIONS.WALKTO,nil,spot),{})
    return why~=Nav.NoRoute
end
Boat._reachable=reachable

-- The walkable land spot to board this boat from: a hop spot by the deck,
-- or a little inland of it when her navigation refuses the shoreline.
local function boardingSpot(h,boat)
    local here=h.actor:GetPosition()
    local spot=docked(boat,here)
    if not spot then return end
    local p=boat:GetPosition()
    local dx,dz=spot.x-p.x,spot.z-p.z
    local len=math.max(.01,math.sqrt(dx*dx+dz*dz))
    local r=boat:GetPhysicsRadius(4)
    for d=0,math.max(0,r+HOP-.5-len),.5 do
        local q=Vector3(spot.x+dx/len*d,0,spot.z+dz/len*d)
        if reachable(h,q) then return q end
    end
end

local function nearestBoat(h,launch)
    local best,dist
    for _,origin in ipairs({h.actor:GetPosition(),launch}) do
        for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,30,{"boat"},{"INLIMBO","burnt"})) do
            -- A sleeping boat would not move under the oar; launch a kit instead.
            if usableBoat(v) and not v:IsAsleep() and boardingSpot(h,v) then
                local d=v:GetDistanceSqToPoint(launch:Get())
                if not best or d<dist then best,dist=v,d end
            end
        end
    end
    return best
end

-- A water point off the launch shore where a boat kit fits.
local function deploySpot(launch,toward,kit)
    local dx,dz=toward.x-launch.x,toward.z-launch.z
    local len=math.max(.01,math.sqrt(dx*dx+dz*dz))
    dx,dz=dx/len,dz/len
    local dep=kit.components.deployable
    for d=3,16,1 do
        for _,side in ipairs({0,1.5,-1.5,3,-3}) do
            local p=Vector3(launch.x+dx*d-dz*side,0,launch.z+dz*d+dx*side)
            if ocean(p.x,p.z) and (not dep or dep:CanDeploy(p,nil,nil,0)) then return p end
        end
    end
end

-- Get an oar into her inventory: from home, or craft one from a log.
local function getOar(h,valid)
    for _,id in ipairs(OARS) do
        if h:fetch(id,1,valid) then return true end
    end
    return h:craft("oar","rowing across the water")
end

local function raiseAnchor(h,boat)
    local p=boat:GetPosition()
    local r=boat:GetPhysicsRadius(4)
    for _,v in ipairs(TheSim:FindEntities(p.x,0,p.z,r+1,nil,{"INLIMBO","burnt"})) do
        local a=v.components.anchor
        if a and v:GetCurrentPlatform()==boat and a.is_anchor_lowered then
            return h:action(v,ACTIONS.RAISE_ANCHOR,nil,function() return a.is_anchor_lowered end,nil,"RAISE_ANCHOR")
        end
    end
end

local function sail(h,trip,boat)
    local actor=h.actor
    local inv=actor.components.inventory
    local oar=heldOar(h)
    if not oar then return false,"船上没有桨 / No oar aboard" end
    if inv:GetEquippedItem(EQUIPSLOTS.HANDS)~=oar then
        local act=BufferedAction(actor,nil,ACTIONS.EQUIP,oar)
        act.wickerStep="EQUIP_OAR"
        h.submit(act)
        return true
    end
    -- With no client nearby the engine would put the boat to sleep and its
    -- physics would stop; keep it running while she sails.
    boat.entity:SetCanSleep(false)
    if raiseAnchor(h,boat) then return true end
    local landing=trip.landing
    local bp=boat:GetPosition()
    local radius=boat:GetPhysicsRadius(4)
    local dx,dz=landing.x-bp.x,landing.z-bp.z
    local dist=math.sqrt(dx*dx+dz*dz)
    if dist<=radius+2.5 then
        -- Hop off onto the landing shore.
        trip.sailed=true
        boat.entity:SetCanSleep(true)
        local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,landing)
        act.wickerStep="DISEMBARK"
        h.submit(act)
        return true
    end
    local now=GetTime()
    -- Progress check: steer around a rock or shoal that holds the boat.
    if not trip.check or now>=trip.check.time+8 then
        if trip.check and trip.check.dist-dist<1.5 then trip.detour=(trip.detour or 1)*-1;trip.detourUntil=now+3 end
        trip.check={time=now,dist=dist}
    end
    if trip.lastRow and now<trip.lastRow+ROW_CD then return false,"划船中 / Rowing",math.max(.1,trip.lastRow+ROW_CD-now) end
    local ux,uz=dx/dist,dz/dist
    if trip.detourUntil and now<trip.detourUntil then ux,uz=-uz*trip.detour,ux*trip.detour end
    -- Aim the stroke so the boat's velocity turns toward the landing.
    local vx,vz=0,0
    local physics=boat.components.boatphysics
    if physics and physics.velocity_x then vx,vz=physics.velocity_x,physics.velocity_z end
    local speed=TUNING.BOAT.MAX_FORCE_VELOCITY or 5
    local cx,cz=ux*speed-vx,uz*speed-vz
    local clen=math.sqrt(cx*cx+cz*cz)
    if clen>.01 then cx,cz=cx/clen,cz/clen else cx,cz=ux,uz end
    local here=actor:GetPosition()
    local target=Vector3(here.x+cx*(radius+4),0,here.z+cz*(radius+4))
    local act=BufferedAction(actor,nil,ACTIONS.ROW,oar,target)
    act.wickerStep="ROW"
    trip.lastRow=now
    h.submit(act)
    return true
end

-- One step of a move order that may need a boat. Returns nil when she should
-- simply walk, true when an action was submitted, or false and a status.
function Boat.Step(h,move,dest)
    local runtime=Move.Runtime(move)
    local actor=h.actor
    local platform=actor:GetCurrentPlatform()
    local trip=runtime.boat
    if platform and usableBoat(platform) then
        if not trip then
            -- Already aboard: row toward the destination's shore.
            local _,landing=Boat.Crossing(actor:GetPosition(),dest)
            trip={landing=landing or dest}
            runtime.boat=trip
        end
        if trip.sailed then return nil end
        return sail(h,trip,platform)
    end
    if runtime.landRoute or trip and trip.sailed then return nil end
    local here=actor:GetPosition()
    if not trip then
        local launch,landing=Boat.Crossing(here,dest)
        if not launch then return nil end
        -- Her own land navigation decides: the same check that plans and
        -- vets every walk she makes.
        -- A long search the move order already finished is the answer.
        local known=runtime.longRoute and runtime.longRoute.status
        if known=="found" then runtime.landRoute=true;return nil end
        if known~="none" then
            local Nav=require("wicker_land_navigation")
            runtime.navCache=runtime.navCache or {}
            local _,why=Nav.Plan(actor,BufferedAction(actor,nil,ACTIONS.WALKTO,nil,dest),runtime.navCache)
            if why==Nav.Searching then return false,"正在寻找陆路 / Finding a land route",.5 end
            if why~=Nav.NoRoute then runtime.landRoute=true;return nil end
        end
        -- The last dry sample sits on the shoreline, which her navigation
        -- may refuse as a goal; step inland until it accepts one.
        local dx,dz=here.x-launch.x,here.z-launch.z
        local len=math.max(.01,math.sqrt(dx*dx+dz*dz))
        local shore
        for d=0,math.min(12,len),1 do
            local p=Vector3(launch.x+dx/len*d,0,launch.z+dz/len*d)
            if reachable(h,p) then shore=p break end
        end
        if not shore then return false,"走不到岸边 / Cannot reach the shore" end
        trip={launch=shore,landing=landing}
        runtime.boat=trip
        print(string.format("[Wickerbot] BOAT_TRIP launch=%.0f,%.0f landing=%.0f,%.0f",launch.x,launch.z,landing.x,landing.z))
    end
    local function valid() return TheWorld.components.wicker_survivor.moveOrder==move end
    if not heldOar(h) then
        if getOar(h,valid) then return true end
        return false,"需要船桨，带一根木头或船桨回家 / Needs an oar: leave one or a log at home"
    end
    local boat=nearestBoat(h,trip.launch)
    if not boat then
        local kit=heldKit(h)
        if not kit then
            for _,id in ipairs(KITS) do
                if h:fetch(id,1,valid) then return true end
            end
            return false,"需要船或船套件 / Needs a boat or a boat kit"
        end
        if actor:GetPosition():DistSq(trip.launch)>9 then
            local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,trip.launch)
            act.wickerStep="WALK_TO_SHORE"
            h.submit(act)
            return true
        end
        local spot=deploySpot(trip.launch,trip.landing,kit)
        if not spot then return false,"岸边放不下船 / No room to launch a boat here" end
        if h:point(spot,kit,ACTIONS.DEPLOY,valid,nil,"DEPLOY_BOAT") then return true end
        return false,"放船失败，换个地点重试 / Could not launch the boat; retrying"
    end
    -- Walk to the shore beside the deck, then aboard: the stock locomotor
    -- hops onto a boat within reach of the shore.
    local spot=boardingSpot(h,boat)
    if not spot then return false,"够不着船，请把船靠岸 / Cannot reach the boat; bring it to the shore" end
    -- Within two units she boards from where she stands (the same reach
    -- boardingSpot accepted).
    if actor:GetPosition():DistSq(spot)>4 then
        local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,spot)
        walk.wickerStep="WALK_TO_BOAT"
        h.submit(walk)
        return true
    end
    trip.boardTries=(trip.boardTries or 0)+1
    if trip.boardTries>12 then return false,"够不着船，请把船靠岸 / Cannot reach the boat; bring it to the shore" end
    local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,boat:GetPosition())
    act.wickerStep="BOARD_BOAT"
    h.submit(act)
    return true
end
-- A boat built while she is launching one is hers: keep it awake from
-- construction (a boat spawned out of any client's range starts asleep),
-- then release any that turn out to be elsewhere.
local function launching()
    local w=TheWorld.components.wicker_survivor
    local actor=w and w.actor
    local move=w and w.moveOrder
    local trip=move and Move.Runtime(move).boat
    return actor and actor:IsValid() and trip and not trip.sailed and actor or nil
end
function Boat.Launched(boat)
    if not launching() then return end
    boat.entity:SetCanSleep(false)
    boat:DoTaskInTime(0,function(b)
        local actor=launching()
        if not actor or b:GetDistanceSqToInst(actor)>400 then b.entity:SetCanSleep(true) end
    end)
end

return Boat
