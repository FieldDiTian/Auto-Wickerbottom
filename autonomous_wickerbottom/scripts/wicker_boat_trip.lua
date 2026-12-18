local Move=require("wicker_move_state")
-- Crossing water to a marked destination, with the game's own boat actions.
--
-- The move order first asks her land navigation for a walking route. Only
-- when there is none and the straight line to the mark crosses the ocean does
-- she take a boat: she brings an oar (her own, one from home, or a new one
-- made from a log), uses a boat near the shore or deploys a boat kit from her
-- pack or home, walks aboard, raises any lowered anchor and rows. Each stroke
-- is the native ROW action at a point just past the deck edge, aimed at the
-- next waypoint of a sea route (wicker_sea_route, E07: open water, clear of
-- the shore and sea stacks, searched again when the boat drifts off it or
-- stops making headway) and corrected for the boat's drift. Without a sea
-- route she steers straight at the landing. Near the shore she hops off
-- and walks the rest of the way.
local Boat={}
local STEP=2
local ROW_CD=.45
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

local function usableBoat(v)
    return v:IsValid() and v:HasTag("boat") and v.components.boatphysics and not v:HasTag("burnt")
        and not (v.components.health and v.components.health:IsDead())
end

-- She can walk aboard only when land lies within a short hop of the deck.
local HOP=TUNING.WILSON_HOP_DISTANCE or 4
-- Keep a hop candidate in every sector, including the far side.
local function docked(boat)
    local p=boat:GetPosition()
    local r=boat:GetPhysicsRadius(4)
    local spots={}
    for i=0,23 do
        local a=2*math.pi*i/24
        for d=r+.5,r+HOP-1,.5 do
            local x,z=p.x+math.cos(a)*d,p.z+math.sin(a)*d
            if not ocean(x,z) and TheWorld.Map:IsPassableAtPoint(x,0,z) then
                local q=Vector3(x,0,z)
                spots[#spots+1]={point=q,sector=i}
                break
            end
        end
    end
    return spots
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
local function boardingSpot(h,boat,spot)
    local p=boat:GetPosition()
    local dx,dz=spot.x-p.x,spot.z-p.z
    local len=math.max(.01,math.sqrt(dx*dx+dz*dz))
    local r=boat:GetPhysicsRadius(4)
    for d=0,math.max(0,r+HOP-.5-len),.5 do
        local q=Vector3(spot.x+dx/len*d,0,spot.z+dz/len*d)
        if reachable(h,q) then return q end
    end
end

local function deckOptions(h,launch)
    local rows,seen={},{}
    for _,origin in ipairs({h.actor:GetPosition(),launch}) do
        for _,v in ipairs(TheSim:FindEntities(origin.x,0,origin.z,30,{"boat"},{"INLIMBO","burnt"})) do
            if not seen[v] and usableBoat(v) and not v:IsAsleep() then
                seen[v]=true
                for _,site in ipairs(docked(v)) do
                    local shore=boardingSpot(h,v,site.point)
                    if shore then rows[#rows+1]={boat=v,shore=shore,sector=site.sector} end
                end
            end
        end
    end
    return rows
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

local function supplies(h)
    local oars,kits={},{}
    local held=heldOar(h)
    if held then oars[1]={id="carried",held=true,name=held.prefab} end
    h:eachStock(function(item,own)
        if not h:available(item) or item.components.inventoryitem.islockedinslot then return end
        local name=item.prefab
        local source=not own and item.components.inventoryitem.owner or nil
        if source and not h:available(source) then return end
        if not own and (h:counts()[name] or 0)<=h:reserved(name) then return end
        local r={name=name,held=own,item=item,id=name.."/"..item.GUID,source=source}
        if not held and item.components.oar then oars[#oars+1]=r end
        for _,k in ipairs(KITS) do if name==k then kits[#kits+1]=r end end
    end)
    if not held and require("wicker_knowledge").Plan(h,"oar") then
        oars[#oars+1]={id="craft",name="oar",craft=true}
    end
    return oars,kits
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
    local Sea=require("wicker_sea_route")
    -- Progress check: a boat that has hardly moved in 8 seconds is held by
    -- a rock, shoal or boat. Search the sea route again from here, and
    -- sidestep for a moment meanwhile.
    if not trip.check or now>=trip.check.time+8 then
        if trip.check and (bp.x-trip.check.x)^2+(bp.z-trip.check.z)^2<1.5*1.5 then
            trip.detour=(trip.detour or 1)*-1;trip.detourUntil=now+3
            Sea.Stalled(trip)
        end
        trip.check={time=now,x=bp.x,z=bp.z}
    end
    local aim=Sea.Aim(trip,boat,landing)
    if not aim then return false,"规划海路 / Planning a sea route",.1 end
    if trip.lastRow and now<trip.lastRow+ROW_CD then return false,"划船中 / Rowing",math.max(.1,trip.lastRow+ROW_CD-now) end
    local ax,az=aim.x-bp.x,aim.z-bp.z
    local alen=math.max(.01,math.sqrt(ax*ax+az*az))
    local ux,uz=ax/alen,az/alen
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
    if trip and trip.sailed then return nil end
    local here=actor:GetPosition()
    local launch,landing=Boat.Crossing(here,dest)
    if not launch then return nil end
    local land=require("wicker_long_route").Length(runtime)
    if not land and not (runtime.longRoute and runtime.longRoute.status=="none") then
        local Nav=require("wicker_land_navigation")
        runtime.navCache=runtime.navCache or {}
        local _,why=Nav.Plan(actor,BufferedAction(actor,nil,ACTIONS.WALKTO,nil,dest),runtime.navCache)
        if why==Nav.Searching then return false,"正在寻找陆路 / Finding a land route",.5 end
        if why~=Nav.NoRoute then land=here:Dist(dest) end
    end
    local oars,kits=supplies(h)
    local legs={}
    for _,d in ipairs(deckOptions(h,launch)) do
        d.id,d.landing="deck/"..d.boat.GUID.."/"..d.sector,landing
        legs[#legs+1]=d
    end
    local dx,dz=here.x-launch.x,here.z-launch.z
    local len=math.max(.01,math.sqrt(dx*dx+dz*dz))
    for _,kit in ipairs(kits) do
        for d=0,math.min(12,len),2 do
            local p=Vector3(launch.x+dx/len*d,0,launch.z+dz/len*d)
            local spot=deploySpot(p,landing,kit.item)
            if spot and reachable(h,p) then
                legs[#legs+1]={id="launch/"..kit.id.."/"..d,shore=p,landing=landing,kit=kit,spot=spot}
            end
        end
    end
    local chosen,status=require("robot/expedition").Journey(h,h.context,dest,land,legs,oars)
    if not chosen then
        if status=="budget" then return false,"规划渡海路线 / Comparing crossings",.25 end
        return false,#oars==0 and "需要船桨 / Need an oar" or "等待可用的船和岸边 / Waiting for a usable crossing",1
    end
    if chosen.kind=="land" then runtime.landRoute=true;runtime.boat=nil;return nil end
    runtime.landRoute=nil
    local leg=chosen.leg
    trip=trip or {}
    trip.launch,trip.landing=leg.shore,leg.landing
    runtime.boat=trip
    local function valid() return TheWorld.components.wicker_survivor.moveOrder==move end
    local function fetch(r) return h:fetch(r.name,1,valid,function(v) return v==r.item end) end
    if chosen.oar.craft then return require("wicker_knowledge").Craft(h,"oar",false,valid) end
    if not chosen.oar.held then return fetch(chosen.oar) end
    local boat=leg.boat
    if not boat then
        local kit=leg.kit
        if not kit.held then return fetch(kit) end
        if here:DistSq(trip.launch)>9 then
            local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,trip.launch)
            act.wickerStep,act.validfn="WALK_TO_SHORE",valid
            h.submit(act)
            return true
        end
        return h:point(leg.spot,kit.item,ACTIONS.DEPLOY,valid,nil,"DEPLOY_BOAT")
    end
    -- Walk to the shore beside the deck, then aboard: the stock locomotor
    -- hops onto a boat within reach of the shore.
    local spot=leg.shore
    if not spot then return false,"够不着船，请把船靠岸 / Cannot reach the boat; bring it to the shore" end
    -- Within two units she boards from where she stands (the same reach
    -- boardingSpot accepted).
    if actor:GetPosition():DistSq(spot)>4 then
        local walk=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,spot)
        walk.wickerStep,walk.validfn="WALK_TO_BOAT",function() return valid() and usableBoat(boat) end
        h.submit(walk)
        return true
    end
    trip.boardTries=(trip.boardTries or 0)+1
    if trip.boardTries>12 then return false,"够不着船，请把船靠岸 / Cannot reach the boat; bring it to the shore" end
    local act=BufferedAction(actor,nil,ACTIONS.WALKTO,nil,boat:GetPosition())
    act.wickerStep,act.validfn="BOARD_BOAT",function() return valid() and usableBoat(boat) end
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
