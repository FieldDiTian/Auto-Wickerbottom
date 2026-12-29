-- What she has seen of a shard (E06). Pure: no world access, so the grid,
-- the frontier choice and the save format are tested offline.
--
-- The map is cut into CELL-unit squares (32 units, 8 turf tiles). A cell is
-- seen once she has stood within VIEW of its centre. The frontier is every
-- unseen cell beside a seen one; the next target is the frontier cell that
-- is cheapest to reach and still leaves time to get back. A target she
-- could not reach is kept with its reason and retried only after a
-- backoff, so a lake or a cliff is not walked at again and again.
--
-- Saved as {version, cells={["cx,cz"]=day}, failed={["cx,cz"]={reason,
-- day,count}}}: a 1600x1600 world is 50x50 cells, about 2500 entries at
-- most, well within the save envelope that the old 192-point atlas used.
local Explored={}
Explored.CELL=32
Explored.VIEW=24
Explored.VERSION=1
Explored.BACKOFF=2   -- days before a failed cell is tried again, doubling
Explored.MAX_FAILS=4 -- after this many failures the cell is given up

local function key(cx,cz) return cx..","..cz end
local function unkey(k)
    local x,z=k:match("^(-?%d+),(-?%d+)$")
    return tonumber(x),tonumber(z)
end
Explored.Key,Explored.Unkey=key,unkey

function Explored.New()
    return {version=Explored.VERSION,cells={},failed={},count=0}
end

-- A saved table back, or a fresh one if it is missing or from another
-- version (seen cells are only a lead: losing them costs a little walking).
function Explored.Load(data)
    if type(data)~="table" or data.version~=Explored.VERSION or type(data.cells)~="table" then
        return Explored.New()
    end
    local m={version=Explored.VERSION,cells={},failed={},count=0}
    for k,day in pairs(data.cells) do
        if type(k)=="string" and unkey(k) and type(day)=="number" then m.cells[k]=day;m.count=m.count+1 end
    end
    for k,f in pairs(type(data.failed)=="table" and data.failed or {}) do
        if type(k)=="string" and unkey(k) and type(f)=="table" and type(f.day)=="number" then
            m.failed[k]={reason=tostring(f.reason),day=f.day,count=tonumber(f.count) or 1}
        end
    end
    return m
end

function Explored.Save(m)
    return {version=m.version,cells=m.cells,failed=m.failed}
end

function Explored.Cell(x,z)
    return math.floor(x/Explored.CELL),math.floor(z/Explored.CELL)
end
function Explored.Centre(cx,cz)
    return (cx+.5)*Explored.CELL,(cz+.5)*Explored.CELL
end

-- Mark every cell whose centre lies within VIEW of (x,z).
function Explored.See(m,x,z,day)
    local n=0
    local r=math.ceil(Explored.VIEW/Explored.CELL)+1
    local ox,oz=Explored.Cell(x,z)
    for cx=ox-r,ox+r do for cz=oz-r,oz+r do
        local px,pz=Explored.Centre(cx,cz)
        if (px-x)^2+(pz-z)^2<=Explored.VIEW^2 then
            local k=key(cx,cz)
            if not m.cells[k] then m.count=m.count+1;n=n+1 end
            m.cells[k]=day
            m.failed[k]=nil
        end
    end end
    return n
end

function Explored.Seen(m,x,z)
    return m.cells[key(Explored.Cell(x,z))]~=nil
end

-- Record that a cell could not be reached, with why.
function Explored.Fail(m,cx,cz,reason,day)
    local k=key(cx,cz)
    local f=m.failed[k]
    m.failed[k]={reason=reason,day=day,count=(f and f.count or 0)+1}
end

local function blocked(m,k,day)
    local f=m.failed[k]
    if not f then return false end
    if f.count>=Explored.MAX_FAILS then return true end
    return day<f.day+Explored.BACKOFF*2^(f.count-1)
end

-- Frontier cells: unseen, beside a seen cell, not on backoff.
function Explored.Frontier(m,day)
    local out,seen={},{}
    for k in pairs(m.cells) do
        local cx,cz=unkey(k)
        for _,d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
            local nk=key(cx+d[1],cz+d[2])
            if not m.cells[nk] and not seen[nk] then
                seen[nk]=true
                if not blocked(m,nk,day) then out[#out+1]={cx=cx+d[1],cz=cz+d[2]} end
            end
        end
    end
    table.sort(out,function(a,b) return a.cx<b.cx or a.cx==b.cx and a.cz<b.cz end)
    return out
end

-- The next frontier cell to walk to. opts:
--   from    {x,z} where she is
--   home    {x,z} where she must get back to (default: from)
--   speed   units per second
--   seconds time she has before she must be home again (daylight, light
--           fuel or rations, whichever is shortest)
--   land    function(x,z) true when the cell centre can be walked to; a
--           false cell is recorded as failed ("not land")
--   day     current day
-- Returns {cx,cz,x,z,eta} or nil and why. Route time is the straight line
-- times DETOUR, out and back, plus LINGER seconds of looking round.
Explored.DETOUR=1.4
Explored.LINGER=20
-- outward: rank by the walk from where she is and by ground gained away
-- from home. Ranked by the round trip alone she circled the yard, one cell a
-- day, with the nearest boulder 210 away (E05). At a half she still took the
-- nearest ring first, one cell and home again, for 18 days: the second rod
-- wanted three rocks and lightning took three chests (SV1). Above one, the
-- far end of what she has seen comes first.
Explored.OUTWARD=1.1
function Explored.Next(m,opts)
    local from,home=opts.from,opts.home or opts.from
    local speed=math.max(1,opts.speed or 6)
    local best,rank,why=nil,nil,"no frontier"
    local rejected={}
    for _,c in ipairs(Explored.Frontier(m,opts.day or 0)) do
        local x,z=Explored.Centre(c.cx,c.cz)
        local out=math.sqrt((x-from.x)^2+(z-from.z)^2)*Explored.DETOUR/speed
        local back=math.sqrt((x-home.x)^2+(z-home.z)^2)*Explored.DETOUR/speed
        local eta=out+back+Explored.LINGER
        if opts.range and (x-home.x)^2+(z-home.z)^2>opts.range^2 then
            rejected.range=true
        elseif opts.seconds and eta>opts.seconds then
            rejected.time=(rejected.time or 0)+1
        elseif opts.land and not opts.land(x,z) then
            Explored.Fail(m,c.cx,c.cz,"not land",opts.day or 0)
            rejected.land=(rejected.land or 0)+1
        elseif opts.hazard and opts.hazard(x,z) then
            Explored.Fail(m,c.cx,c.cz,"hazard",opts.day or 0)
        else
            -- A detour can temporarily raise the cost of the active
            -- destination. Keep it only while still eligible above.
            local goal=opts.preferred
            if goal and goal.cx==c.cx and goal.cz==c.cz then
                return {cx=c.cx,cz=c.cz,x=x,z=z,eta=eta}
            end
            local cost=opts.outward and out-back*Explored.OUTWARD or eta
            if not best or cost<rank then best,rank={cx=c.cx,cz=c.cz,x=x,z=z,eta=eta},cost end
        end
    end
    if best then return best end
    if rejected.time then why="no frontier within the time left" elseif rejected.land then why="frontier is water or void" end
    return nil,why
end

-- Share of the cells within radius of a point she has seen, 0..1.
function Explored.Coverage(m,x,z,radius)
    local seen,total=0,0
    local r=math.ceil(radius/Explored.CELL)
    local ox,oz=Explored.Cell(x,z)
    for cx=ox-r,ox+r do for cz=oz-r,oz+r do
        local px,pz=Explored.Centre(cx,cz)
        if (px-x)^2+(pz-z)^2<=radius^2 then
            total=total+1
            if m.cells[key(cx,cz)] then seen=seen+1 end
        end
    end end
    return total>0 and seen/total or 0
end

-- Travel-time estimate for a leg, for GOAP (seconds). Unseen ground costs
-- more: the route there is not known yet.
Explored.UNSEEN=1.6
function Explored.Eta(m,a,b,speed)
    local d=math.sqrt((a.x-b.x)^2+(a.z-b.z)^2)
    if d<1 then return 0 end
    local steps=math.max(1,math.ceil(d/Explored.CELL))
    local unseen=0
    for i=0,steps do
        local t=i/steps
        if not Explored.Seen(m,a.x+(b.x-a.x)*t,a.z+(b.z-a.z)*t) then unseen=unseen+1 end
    end
    local factor=Explored.DETOUR*(1+(Explored.UNSEEN-1)*unseen/(steps+1))
    return d*factor/math.max(1,speed or 6)
end

return Explored
