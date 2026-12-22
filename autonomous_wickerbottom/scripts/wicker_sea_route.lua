-- Live side of the sea routes (robot/sea_route) for wicker_boat_trip.
-- Reads only the map and nearby entities; rowing stays the native ROW
-- action. A route is searched a slice per brain step, followed waypoint by
-- waypoint, and searched again from where the boat is when it drifts off
-- the route or stops making headway (a shoal, a boat, a sea stack). With
-- no sea route the trip falls back to steering straight at the landing.
local Sea=require("robot/sea_route")
local Live={}
Live.SLICE=400     -- node expansions per brain step
Live.SLACK=12      -- off-route distance that triggers a new search
Live.REPATHS=4     -- searches per trip before steering straight

local BLOCK={"seastack","boat","oceanvine","waterplant","oceantree","boatbumper","walkableplatform"}
local SKIP={"INLIMBO","FX","NOCLICK","DECOR","player","flying"}

-- probe(x,z) for robot/sea_route. own: the boat she is on (not an obstacle).
function Live.Probe(own)
    local map=TheWorld.Map
    local land={}
    local function wet(x,z)
        local k=math.floor(x/2)..":"..math.floor(z/2)
        local v=land[k]
        if v==nil then v=map:IsOceanAtPoint(x,0,z,false) and true or false;land[k]=v end
        return v
    end
    return function(x,z)
        if not wet(x,z) then return nil end
        local shore
        for _,r in ipairs({2,4,7,10}) do
            for a=0,7 do
                local t=a*math.pi/4
                if not wet(x+r*math.cos(t),z+r*math.sin(t)) then shore=r break end
            end
            if shore then break end
        end
        for _,e in ipairs(TheSim:FindEntities(x,0,z,2.8,nil,SKIP,BLOCK)) do
            if e~=own then return {blocked=true,shore=shore} end
        end
        local cost=0
        -- Rough water from the sea weather costs a little (wave hazard).
        if map.GetTileAtPoint then
            local tile=map:GetTileAtPoint(x,0,z)
            if WORLD_TILES and (tile==WORLD_TILES.OCEAN_ROUGH or tile==WORLD_TILES.OCEAN_HAZARDOUS) then cost=tile==WORLD_TILES.OCEAN_HAZARDOUS and 3 or .6 end
            if WORLD_TILES and tile==WORLD_TILES.OCEAN_BRINEPOOL then cost=cost+1 end
        end
        return {shore=shore,cost=cost}
    end
end

-- Price the selected crossing before committing a boat kit or stepping
-- aboard. Keep the search in the unsaved move runtime only.
function Live.Estimate(runtime,boat,from,to)
    local quote=runtime.crossing
    local now=GetTime()
    if not quote or quote.boat~=boat or quote.from:DistSq(from)>4 or quote.to:DistSq(to)>4
        or now<quote.at or now-quote.at>12 then
        quote={boat=boat,from=from,to=to,at=now,search=Sea.NewSearch(Live.Probe(boat),from,to,
            {radius=18,startRadius=boat and boat:GetPhysicsRadius(4)+6 or 10})}
        runtime.crossing=quote
    end
    local r=quote.search
    if r.status==Sea.CALCULATING then Sea.Step(r,Live.SLICE) end
    if r.status==Sea.CALCULATING then return nil,"searching" end
    if r.status~=Sea.FOUND then return nil,"no sea route" end
    local function leg(p,q) return math.sqrt((p.x-q.x)^2+(p.z-q.z)^2) end
    return Sea.Length(r.steps)+leg(from,r.steps[1])+leg(to,r.steps[#r.steps])
end

-- The point to steer for on this trip, or nil while the route is being
-- searched (with a status), or the landing itself when there is no route.
function Live.Aim(trip,boat,landing)
    local bp=boat:GetPosition()
    local r=trip.sea
    if r and r.status==Sea.FOUND and Sea.Off(r.steps,r.index,bp,Live.SLACK) then
        print(string.format("[Wickerbot] SEA_ROUTE off route at %.0f,%.0f: search again",bp.x,bp.z))
        trip.sea,r=nil,nil
    end
    if not r then
        trip.searches=(trip.searches or 0)+1
        if trip.searches>Live.REPATHS then return landing,"straight" end
        r=Sea.NewSearch(Live.Probe(boat),bp,landing,{radius=18,startRadius=boat:GetPhysicsRadius(4)+6})
        r.index=1
        trip.sea=r
    end
    if r.status==Sea.CALCULATING then
        if Sea.Step(r,Live.SLICE)==Sea.CALCULATING then return nil,"searching" end
        if r.status==Sea.FOUND then
            print(string.format("[Wickerbot] SEA_ROUTE found steps=%d length=%.0f work=%d eta=%.0fs",#r.steps,Sea.Length(r.steps),r.work,Sea.Seconds(r.steps)))
        else
            print("[Wickerbot] SEA_ROUTE none: "..tostring(r.why))
        end
    end
    if r.status~=Sea.FOUND then return landing,"straight" end
    local p
    p,r.index=Sea.Next(r.steps,r.index,bp,boat:GetPhysicsRadius(4)+3)
    if r.index>=#r.steps then return landing,"landing" end
    return Vector3(p.x,0,p.z),"route"
end

-- Stalled: drop the route so the next step searches from here.
function Live.Stalled(trip)
    if trip.sea then
        print("[Wickerbot] SEA_ROUTE stalled: search again")
        trip.sea=nil
    end
end

return Live
