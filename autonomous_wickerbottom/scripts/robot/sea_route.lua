-- Sea routes (E07). Pure A* over the open water, the sea counterpart of
-- wicker_long_route. Its approach follows the Auto Walking mod's ocean
-- mode (workshop 2849308125: path caps that allow the ocean and ignore the
-- land, nodes on a fixed grid, a heap open set, work sliced over frames)
-- and is written anew for a server-side brain; no source is copied.
--
-- The caller passes probe(x,z) -> nil for land or void, else a table:
--   cost    extra cost of the cell (rough water, a known danger), >= 0
--   blocked true when a sea stack, boat or other obstacle stands there
--   shore   distance in units to the nearest land, or nil when far
-- Cells closer to land than MARGIN are refused (a boat is ~4 wide and
-- beaches on the shore); cells within NEAR of land cost more, so the
-- route keeps to open water unless the coast is the only way.
local Sea={}
Sea.NODE=4
Sea.MARGIN=3
Sea.NEAR=10
Sea.NEAR_COST=1.5
Sea.MAX_WORK=40000
local CALCULATING,FOUND,NOPATH=0,1,2
Sea.CALCULATING,Sea.FOUND,Sea.NOPATH=CALCULATING,FOUND,NOPATH

local function push(heap,node)
    heap[#heap+1]=node
    local i=#heap
    while i>1 do
        local p=math.floor(i/2)
        if heap[p].f<=node.f then break end
        heap[i],heap[p]=heap[p],node
        i=p
    end
end
local function pop(heap)
    local top=heap[1]
    local last=table.remove(heap)
    if #heap>0 then
        heap[1]=last
        local i=1
        while true do
            local l,r,m=2*i,2*i+1,i
            if heap[l] and heap[l].f<heap[m].f then m=l end
            if heap[r] and heap[r].f<heap[m].f then m=r end
            if m==i then break end
            heap[i],heap[m]=heap[m],heap[i]
            i=m
        end
    end
    return top
end
local function key(ix,iz) return (ix+20000)*65536+(iz+20000) end
local function octile(ax,az,bx,bz)
    local dx,dz=math.abs(ax-bx),math.abs(az-bz)
    return math.max(dx,dz)+.41421356*math.min(dx,dz)
end

-- The cost of entering a water cell, or nil when the boat cannot.
function Sea.CellCost(c)
    if not c or c.blocked then return nil end
    if c.shore and c.shore<Sea.MARGIN then return nil end
    local extra=c.cost or 0
    if c.shore and c.shore<Sea.NEAR then extra=extra+Sea.NEAR_COST*(1-(c.shore-Sea.MARGIN)/(Sea.NEAR-Sea.MARGIN)) end
    return 1+extra
end

-- Nearest acceptable water node to (x,z), searched in rings up to radius.
local function snap(cost,x,z,radius)
    local n=Sea.NODE
    local ix,iz=math.floor(x/n+.5),math.floor(z/n+.5)
    for r=0,math.ceil((radius or 16)/n) do
        local best,bd
        for dx=-r,r do for dz=-r,r do
            if math.max(math.abs(dx),math.abs(dz))==r and cost(ix+dx,iz+dz) then
                local d=dx*dx+dz*dz
                if not bd or d<bd then best,bd={ix+dx,iz+dz},d end
            end
        end end
        if best then return best[1],best[2] end
    end
end

-- A new search from a to b (world points). opts.radius: how far from b
-- the route may end (a landing shore is land, so the route ends in the
-- water beside it). opts.limit: max work.
function Sea.NewSearch(probe,a,b,opts)
    opts=opts or {}
    local n=Sea.NODE
    local memo={}
    local function cost(ix,iz)
        local k=key(ix,iz)
        local v=memo[k]
        if v==nil then
            v=Sea.CellCost(probe(ix*n,iz*n)) or false
            memo[k]=v
        end
        return v or nil
    end
    local s={probe=probe,cost=cost,status=CALCULATING,work=0,limit=opts.limit or Sea.MAX_WORK,open={},closed={},best={}}
    local sx,sz=snap(cost,a.x,a.z,opts.startRadius or 12)
    local gx,gz=snap(cost,b.x,b.z,opts.radius or 16)
    if not sx or not gx then s.status=NOPATH;s.why=not sx and "start not on open water" or "no water beside the goal";return s end
    s.gx,s.gz,s.goal={gx,gz},nil,{x=b.x,z=b.z}
    s.gx,s.gz=gx,gz
    local start={ix=sx,iz=sz,g=0,f=octile(sx,sz,gx,gz)}
    s.best[key(sx,sz)]=0
    push(s.open,start)
    return s
end

local DIRS={{1,0,1},{-1,0,1},{0,1,1},{0,-1,1},{1,1,1.41421356},{1,-1,1.41421356},{-1,1,1.41421356},{-1,-1,1.41421356}}

local function finish(s,node)
    local n=Sea.NODE
    local cells={}
    while node do table.insert(cells,1,{x=node.ix*n,z=node.iz*n}) node=node.parent end
    s.cells=cells
    s.steps=Sea.Smooth(s.cost,cells)
    s.status=FOUND
end

-- Run up to `budget` node expansions. Returns the status.
function Sea.Step(s,budget)
    if s.status~=CALCULATING then return s.status end
    local done=0
    while #s.open>0 and done<(budget or math.huge) do
        local node=pop(s.open)
        local k=key(node.ix,node.iz)
        if not s.closed[k] then
            s.closed[k]=true
            done=done+1;s.work=s.work+1
            if node.ix==s.gx and node.iz==s.gz then finish(s,node);return s.status end
            if s.work>=s.limit then s.status=NOPATH;s.why="search too long";return s.status end
            for _,d in ipairs(DIRS) do
                local ix,iz=node.ix+d[1],node.iz+d[2]
                local nk=key(ix,iz)
                if not s.closed[nk] then
                    local c=s.cost(ix,iz)
                    -- No corner cutting past land on a diagonal.
                    if c and (d[3]==1 or s.cost(node.ix+d[1],node.iz) and s.cost(node.ix,node.iz+d[2])) then
                        local g=node.g+c*d[3]
                        if not s.best[nk] or g<s.best[nk] then
                            s.best[nk]=g
                            push(s.open,{ix=ix,iz=iz,g=g,f=g+octile(ix,iz,s.gx,s.gz),parent=node})
                        end
                    end
                end
            end
        end
    end
    if #s.open==0 and s.status==CALCULATING then s.status=NOPATH;s.why="no sea route" end
    return s.status
end

-- Drop waypoints while the straight leg between kept points stays on
-- acceptable water (sampled every half node).
function Sea.Clear(cost,a,b)
    local n=Sea.NODE
    local dx,dz=b.x-a.x,b.z-a.z
    local len=math.sqrt(dx*dx+dz*dz)
    local steps=math.max(1,math.ceil(len/(n/2)))
    for i=0,steps do
        local t=i/steps
        local x,z=a.x+dx*t,a.z+dz*t
        if not cost(math.floor(x/n+.5),math.floor(z/n+.5)) then return false end
    end
    return true
end
function Sea.Smooth(cost,cells)
    if #cells<=2 then return cells end
    local out={cells[1]}
    local i=1
    while i<#cells do
        local j=#cells
        while j>i+1 and not Sea.Clear(cost,cells[i],cells[j]) do j=j-1 end
        out[#out+1]=cells[j]
        i=j
    end
    return out
end

function Sea.Length(steps)
    local len=0
    for i=2,#(steps or {}) do
        len=len+math.sqrt((steps[i].x-steps[i-1].x)^2+(steps[i].z-steps[i-1].z)^2)
    end
    return len
end

-- Next waypoint to steer for: skip the ones already within `reach`.
function Sea.Next(steps,index,pos,reach)
    index=index or 1
    reach=reach or 6
    while index<#steps and (steps[index].x-pos.x)^2+(steps[index].z-pos.z)^2<=reach*reach do index=index+1 end
    return steps[index],index
end

-- Off the route: farther than `slack` from every leg ahead of index.
function Sea.Off(steps,index,pos,slack)
    for i=math.max(1,(index or 1)-1),#steps-1 do
        local a,b=steps[i],steps[i+1]
        local dx,dz=b.x-a.x,b.z-a.z
        local l=dx*dx+dz*dz
        local t=l>0 and math.max(0,math.min(1,((pos.x-a.x)*dx+(pos.z-a.z)*dz)/l)) or 0
        if (pos.x-a.x-dx*t)^2+(pos.z-a.z-dz*t)^2<=slack*slack then return false end
    end
    return true
end

-- Trip budget for a crossing (seconds): sailing time at speed, plus a
-- margin for steering, for each way. Speed ~ a rowed boat's cruise.
Sea.SPEED=3.5
Sea.MARGIN_FACTOR=1.3
function Sea.Seconds(steps,speed)
    return Sea.Length(steps)*Sea.MARGIN_FACTOR/(speed or Sea.SPEED)
end

return Sea
