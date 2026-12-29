-- Long walks: her own A* over the land, modelled on the Auto Walking mod
-- (workshop 2849308125), whose default pathfinder is a Lua A* rather than
-- the engine search. Like that mod:
--   * nodes sit on a 4-unit grid and the open set is a binary heap;
--   * a node is walkable on land without a wall or spider creep (and here
--     also outside the ground she keeps out of);
--   * road and cobblestone cost less, so long walks follow the roads;
--   * the search runs a slice of work per frame, up to 15000 nodes;
--   * the engine search (TheWorld.Pathfinder) runs alongside and is used
--     only when the A* finds nothing.
-- On land she never plans over water: a river or bay is walked around
-- whenever the land connects.
local Route={}
local Hazard=require("wicker_route_hazards")
local NODE=4
local MAX_WORK=15000
local FRAME_BUDGET=.0015 -- seconds of search per frame
local FRAME_NODES=250    -- when no wall clock is available
local MAX_SECONDS=4
local LOOKAHEAD=Hazard.LOOKAHEAD
local ROAD_COST=.75      -- players walk faster on roads
local TURN_COST=1.1      -- a small penalty smooths zigzags
-- The distance estimate assumes road speed everywhere, so a road that
-- saves time is found even when it lies a little off the straight line.
local HEURISTIC=ROAD_COST
local CALCULATING,FOUND,NOPATH=0,1,2

local clock=os and os.clock or nil
local function now() return GetStaticTime and GetStaticTime() or GetTime() end

----------------------------------------------------------------------------
-- Binary heap on f score.
local function push(heap,node)
    heap[#heap+1]=node
    local i=#heap
    while i>1 do
        local parent=math.floor(i/2)
        if heap[parent].f<=node.f then break end
        heap[i],heap[parent]=heap[parent],node
        i=parent
    end
end
local function pop(heap)
    local top=heap[1]
    local last=heap[#heap]
    heap[#heap]=nil
    local n=#heap
    if n>0 then
        heap[1]=last
        local i=1
        while true do
            local l,r,small=2*i,2*i+1,i
            if l<=n and heap[l].f<heap[small].f then small=l end
            if r<=n and heap[r].f<heap[small].f then small=r end
            if small==i then break end
            heap[i],heap[small]=heap[small],heap[i]
            i=small
        end
    end
    return top
end
Route._push,Route._pop=push,pop

----------------------------------------------------------------------------
-- Walkability. Overridable in tests.
local function key(ix,iz) return (ix+20000)*65536+(iz+20000) end

function Route.Walkable(x,z)
    local map=TheWorld.Map
    if map.IsVisualGroundAtPoint then
        if not map:IsVisualGroundAtPoint(x,0,z) then return false end
    elseif map.IsAboveGroundAtPoint and not map:IsAboveGroundAtPoint(x,0,z) then return false end
    local pf=TheWorld.Pathfinder
    if pf and pf.HasWall and pf:HasWall(x,0,z) then return false end
    local creep=TheWorld.GroundCreep
    -- The den she is sent to break stands on web across a channel. The way
    -- round was never found, and its queen came to the hearth (SV1).
    if creep and creep.OnCreep and creep:OnCreep(x,0,z)
        and not require("wicker_land_navigation").WebOpened(x,z) then return false end
    local Keep=require("wicker_keepout")
    if Keep.Any() and Keep.Contains(Vector3(x,0,z)) then return false end
    if Hazard.At(x,z) then return false end
    return true
end

function Route.Cost(x,z)
    if RoadManager and RoadManager.IsOnRoad and RoadManager:IsOnRoad(x,0,z) then return ROAD_COST end
    local map=TheWorld.Map
    local tile=map.GetTileAtPoint and map:GetTileAtPoint(x,0,z)
    if tile and GROUND_ROADWAYS and GROUND_ROADWAYS[tile] then return ROAD_COST end
    return 1
end

local function octile(ax,az,bx,bz)
    local dx,dz=math.abs(ax-bx),math.abs(az-bz)
    return dx+dz-(2-math.sqrt(2))*math.min(dx,dz)
end

local DIRS={{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}

-- The nearest walkable grid node to a point (start or goal on a shoreline,
-- beside a wall or inside a structure's footprint).
local function snap(x,z,walk)
    local cx,cz=math.floor(x/NODE+.5),math.floor(z/NODE+.5)
    for r=0,2 do
        local best,bd
        for ix=cx-r,cx+r do for iz=cz-r,cz+r do
            if math.max(math.abs(ix-cx),math.abs(iz-cz))==r then
                local px,pz=ix*NODE,iz*NODE
                if walk(px,pz) then
                    local d=(px-x)^2+(pz-z)^2
                    if not best or d<bd then best,bd={ix=ix,iz=iz},d end
                end
            end
        end end
        if best then return best end
    end
end

----------------------------------------------------------------------------
-- One search. Step() advances it by a time or node budget.
local Search={}
Search.__index=Search

function Route.NewSearch(from,to,opts)
    opts=opts or {}
    local cache={}
    local walkFn=opts.walkable or Route.Walkable
    -- Grid nodes the walker could not reach on an earlier route to the same
    -- place (opts.avoid): the grid called them open, her footing did not.
    local avoid=opts.avoid
    local function walk(x,z)
        local k=x*100003+z
        local v=cache[k]
        if v==nil then
            v=walkFn(x,z) and true or false
            for _,p in ipairs(v and avoid or {}) do
                if math.abs(p.x-x)<.01 and math.abs(p.z-z)<.01 then v=false;break end
            end
            cache[k]=v
        end
        return v
    end
    local s=setmetatable({from=from,to=to,walk=walk,cost=opts.cost or Route.Cost,edge=opts.edge,
        heap={},g={},closed={},work=0,status=CALCULATING,started=now()},Search)
    -- Start from a node she can actually step to (opts.reach), so the first
    -- leg of a found route is walkable; without one, the nearest open node.
    local reach=opts.reach
    local a=reach and snap(from.x,from.z,function(x,z) return walk(x,z) and reach(x,z) end)
        or snap(from.x,from.z,walk)
    local b=snap(to.x,to.z,walk)
    if not a or not b then s.status=NOPATH;return s end
    s.goal=b
    s.g[key(a.ix,a.iz)]=0
    push(s.heap,{ix=a.ix,iz=a.iz,g=0,f=octile(a.ix,a.iz,b.ix,b.iz)*NODE*HEURISTIC})
    return s
end

function Search:finish(node)
    local pts={}
    while node do
        table.insert(pts,1,Vector3(node.ix*NODE,0,node.iz*NODE))
        node=node.parent
    end
    pts[#pts+1]=Vector3(self.to.x,0,self.to.z)
    self.steps=pts
    self.status=FOUND
end

function Search:Step(budget,nodes)
    if self.status~=CALCULATING then return self.status end
    local stop=clock and budget and clock()+budget
    local limit=nodes or (stop and math.huge or FRAME_NODES)
    local heap,g,closed,goal,walk=self.heap,self.g,self.closed,self.goal,self.walk
    local count=0
    while true do
        if #heap==0 then self.status=NOPATH;return NOPATH end
        if self.work>=MAX_WORK then self.status=NOPATH;self.exhausted=true;return NOPATH end
        local node=pop(heap)
        local k=key(node.ix,node.iz)
        if not closed[k] then
            closed[k]=true
            self.work=self.work+1
            if node.ix==goal.ix and node.iz==goal.iz then self:finish(node);return FOUND end
            local x,z=node.ix*NODE,node.iz*NODE
            for i,d in ipairs(DIRS) do
                local nx,nz=node.ix+d[1],node.iz+d[2]
                local nk=key(nx,nz)
                if not closed[nk] then
                    local px,pz=nx*NODE,nz*NODE
                    local ok=walk(px,pz) and walk(x+d[1]*NODE/2,z+d[2]*NODE/2)
                    -- Diagonals never cut a corner of water or wall.
                    if ok and i>4 then ok=walk(x+d[1]*NODE,z) and walk(x,z+d[2]*NODE) end
                    if ok and not Hazard.Crossing(x,z,px,pz) then
                        local step=(i>4 and math.sqrt(2) or 1)*NODE*self.cost(px,pz)
                        if node.dir and node.dir~=i then step=step*TURN_COST end
                        local cost=node.g+step
                        if (not g[nk] or cost<g[nk]) and (not self.edge or self.edge(x,z,px,pz)) then
                            g[nk]=cost
                            push(heap,{ix=nx,iz=nz,g=cost,f=cost+octile(nx,nz,goal.ix,goal.iz)*NODE*HEURISTIC,parent=node,dir=i})
                        end
                    end
                end
            end
        end
        count=count+1
        if count>=limit or stop and count%16==0 and clock()>=stop then return CALCULATING end
        if count%64==0 and now()-self.started>MAX_SECONDS then self.status=NOPATH;self.exhausted=true;return NOPATH end
    end
end

----------------------------------------------------------------------------
-- Searches in flight advance every frame from one world task.
local active={}
local ticker
local function tick()
    local any=false
    for s in pairs(active) do
        if s:Step(FRAME_BUDGET)==CALCULATING then any=true else active[s]=nil end
    end
    if not any and ticker then ticker:Cancel();ticker=nil end
end
local function run(s)
    active[s]=true
    if not ticker and TheWorld and TheWorld.DoPeriodicTask then ticker=TheWorld:DoPeriodicTask(0,tick) end
end
-- Tests advance the searches by hand.
function Route.Pump() tick() end

local function pathcaps(actor)
    local loco=actor.components.locomotor
    local caps={}
    for k,v in pairs(loco and loco.pathcaps or {}) do caps[k]=v end
    caps.player,caps.ignorecreep,caps.allowocean,caps.ignoreLand=true,false,false,false
    return caps
end

local function kill(route)
    if not route then return end
    if route.handle and TheWorld.Pathfinder and TheWorld.Pathfinder.KillSearch then
        TheWorld.Pathfinder:KillSearch(route.handle)
    end
    route.handle=nil
    if route.search then active[route.search]=nil end
end
Route.Kill=kill

local function engineResult(route,dest)
    local pf=TheWorld.Pathfinder
    if not route.handle then return NOPATH end
    local status=pf:GetSearchStatus(route.handle)
    if status==CALCULATING then return CALCULATING end
    if status==FOUND then
        local result=pf:GetSearchResult(route.handle)
        local steps={}
        for _,s in ipairs(result and result.steps or {}) do steps[#steps+1]=Vector3(s.x,0,s.z) end
        steps[#steps+1]=Vector3(dest.x,0,dest.z)
        route.steps=steps
        return FOUND
    end
    return NOPATH
end

-- A destination with no land path from here is not searched again for a
-- minute: a full search can walk the whole landmass.
local UNREACHABLE_SECONDS=60
local unreachable={}
local revision
local function placeKey(p) return math.floor(p.x/16)..":"..math.floor(p.z/16) end

-- Returns "found", "none" or "searching". The route lives on the holder
-- (a move order or a navigation cache), so a new destination starts over.
-- clearLeg (optional) is the caller's own leg test: the search then starts
-- at a node she can step to. holder.avoid lists nodes to leave out.
function Route.Status(actor,holder,dest,clearLeg)
    local current=Hazard.Revision()
    if revision~=current then unreachable,revision={},current end
    local r=holder.longRoute
    if holder.shadeRevision~=current then
        holder.shadeRevision=current
        if r and r.status=="none" then holder.longRoute,r=nil,nil end
    end
    if r and (math.abs(r.x-dest.x)>.5 or math.abs(r.z-dest.z)>.5) then kill(r);r=nil end
    if r and r.status~="searching" then return r.status end
    if not r then
        local p=actor:GetPosition()
        local miss=unreachable[placeKey(p)..">"..placeKey(dest)]
        if miss and GetTime()-miss<UNREACHABLE_SECONDS and GetTime()>=miss then
            holder.longRoute={x=dest.x,z=dest.z,status="none",cached=true}
            return "none"
        end
        r={x=dest.x,z=dest.z,fromX=p.x,fromZ=p.z,status="searching",started=GetTime()}
        local pf=TheWorld.Pathfinder
        -- A thin wall between sampling points can reject a whole row
        -- of approaches. After a refused waypoint check actual edges,
        -- instead of moving along the same fence one grid node per retry.
        if holder.avoid and not clearLeg then clearLeg=require("wicker_land_navigation").Leg end
        local caps=holder.avoid and pf and pf.IsClear and pathcaps(actor)
        local edge=caps and function(x,z,px,pz) return pf:IsClear(x,0,z,px,0,pz,caps) end
        r.search=Route.NewSearch(p,dest,{avoid=holder.avoid,edge=edge,
            reach=clearLeg and function(x,z) return clearLeg(actor,p,Vector3(x,0,z),true) end or nil})
        if pf and pf.SubmitSearch then r.handle=pf:SubmitSearch(p.x,0,p.z,dest.x,0,dest.z,pathcaps(actor)) end
        holder.longRoute=r
        if r.search.status==CALCULATING then run(r.search) end
    end
    local mine=r.search.status
    if mine==CALCULATING then return "searching" end
    if mine==FOUND then
        r.steps,r.source=r.search.steps,"astar"
    else
        -- As in the mod's fused pathfinder: the engine result only when the
        -- A* has none.
        local engine=engineResult(r,dest)
        if engine==CALCULATING then return "searching" end
        r.source=engine==FOUND and "engine" or nil
    end
    r.status=r.steps and "found" or "none"
    if r.status=="none" then
        unreachable[placeKey(Vector3(r.fromX,0,r.fromZ))..">"..placeKey(dest)]=GetTime()
    end
    r.index=1
    local length=0
    for i=2,#(r.steps or {}) do length=length+math.sqrt(r.steps[i]:DistSq(r.steps[i-1])) end
    r.length=r.steps and length or nil
    kill(r)
    print(string.format("[Wickerbot] LONG_ROUTE %s by=%s nodes=%d steps=%d length=%.0f to=%.0f,%.0f",r.status,tostring(r.source),
        r.search.work or 0,r.steps and #r.steps or 0,r.length or 0,dest.x,dest.z))
    return r.status
end

-- The next waypoint: the farthest step within sight and reach, so the walk
-- skips the grid corners. Nil when no step is in sight any more (she was
-- pushed off the route); the caller searches again.
function Route.Next(actor,holder,clearLeg)
    local r=holder.longRoute
    if not r or r.status~="found" then return end
    local here=actor:GetPosition()
    while r.index<#r.steps and here:DistSq(r.steps[r.index])<=2.25 do r.index=r.index+1 end
    for i=#r.steps,r.index,-1 do
        local p=r.steps[i]
        if here:DistSq(p)<=LOOKAHEAD^2 and clearLeg(actor,here,p,true) then r.index=i;return p end
    end
    -- All callers need the same evidence on retry. A directed walk once
    -- kept finding the same seven steps through a wall for two nights.
    local blocked=Route.Blocked(actor,holder)
    if blocked then
        local avoid=holder.avoid or {}
        holder.avoid=avoid
        if #avoid>=Route.MAX_MISSES then table.remove(avoid,1) end
        avoid[#avoid+1]={x=blocked.x,z=blocked.z}
    end
end

Route.MAX_MISSES=5

-- The step that Next could not offer although it is within reach: the grid
-- joined two nodes her footing cannot. Nil when she is simply off the route.
function Route.Blocked(actor,holder)
    local r=holder.longRoute
    local p=r and r.status=="found" and r.steps[r.index]
    if p and actor:GetPosition():DistSq(p)<=LOOKAHEAD^2 then return p end
end

-- Walking length of a found route, for trip planning.
function Route.Length(holder)
    local r=holder and holder.longRoute
    return r and r.status=="found" and r.length or nil
end

return Route
