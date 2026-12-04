-- Find reading positions inside the hearth's normal short-foraging radius.
-- The spell reaches a plant precisely when the reader stands inside its disk.
local Sites={}
local HOME_RANGE=48
local CLEARANCE=.4 -- allows for the small stopping distance of WALKTO
local function sq(x,z) return x*x+z*z end
local function clamp(x,lo,hi) return math.max(lo,math.min(x,hi)) end

-- Closest/farthest squared distance from a point to a square of half-width h.
local function near(x,z,h) return sq(math.max(math.abs(x)-h,0),math.max(math.abs(z)-h,0)) end

local function before(a,b)
    if a.dist~=b.dist then return a.dist<b.dist end
    if a.x~=b.x then return a.x<b.x end
    return a.z<b.z
end

local function robust(a,b)
    if a.inner~=b.inner then return a.inner>b.inner end
    if a.needed~=b.needed then return a.needed>b.needed end
    return before(a,b)
end

-- Include the two points at which the circumferences meet. A second, inset
-- pass below finds the interior of the same overlap whenever it has room.
local function intersections(ax,az,ar,bx,bz,br,visit)
    local dx,dz=bx-ax,bz-az
    local d2=sq(dx,dz)
    if d2==0 or d2>(ar+br)^2 or d2<(ar-br)^2 then return end
    local along=(d2+ar*ar-br*br)/(2*d2)
    local side=math.sqrt(math.max(0,ar*ar/d2-along*along))
    local x,z=ax+along*dx,az+along*dz
    visit(x-side*dz,z+side*dx)
    if side>0 then visit(x+side*dz,z-side*dx) end
end

function Sites.Points(rows,here,home,radius,canStand,qualifies)
    if not home or #rows==0 then return {},0 end
    local r2=radius*radius
    local inner=math.max(0,radius-CLEARANCE)
    local inner2=inner*inner
    local needed=0
    local targets={}
    local locations={}
    for _,row in ipairs(rows) do
        local x,z=row.p.x,row.p.z
        local line=locations[x]
        if not line then line={};locations[x]=line end
        local target=line[z]
        if not target then
            target={x=x,z=z,n=0,needed=0}
            line[z]=target
            targets[#targets+1]=target
        end
        target.n=target.n+1
        if row.needed then target.needed=target.needed+1;needed=needed+1 end
    end
    if needed==0 then return {},0 end
    table.sort(targets,function(a,b) return a.x<b.x or a.x==b.x and a.z<b.z end)

    local seen={}
    local best,nearest,stable=0,nil,nil
    local geometric=0
    local function test(x,z,edge,core,coreNeeded)
        if sq(x-home.x,z-home.z)>HOME_RANGE^2 then return end
        local n,use,padded=core,coreNeeded,core
        for _,v in ipairs(edge) do
            local d2=sq(v.x-x,v.z-z)
            if d2<r2 then
                n,use=n+v.n,use+v.needed
                if d2<inner2 then padded=padded+v.n end
            end
        end
        if use==0 then return end
        geometric=math.max(geometric,n)
        if n<best then return end
        local site={x=x,z=z,dist=sq(x-here.x,z-here.z),needed=use,inner=padded}
        if n==best and not before(site,nearest) and not robust(site,stable) then return end
        -- Adjacent cells share vertices. Only memoize points that would need
        -- a game query; mathematical bounds handle the rest without one.
        local key=string.format("%.8f/%.8f",x,z)
        if seen[key] then return end
        seen[key]=true
        site.p=Vector3(x,0,z)
        if qualifies and not qualifies(site.p) or not canStand(site.p) then return end
        if n>best then
            best,nearest,stable=n,site,site
        else
            if before(site,nearest) then nearest=site end
            if robust(site,stable) then stable=site end
        end
    end

    test(here.x,here.z,targets,0,0)
    if nearest and nearest.dist==0 and best==#rows and stable.inner==best then return {nearest.p},best end
    test(home.x,home.z,targets,0,0)

    local function cell(x,z,h,edge,core,coreNeeded)
        if near(x-home.x,z-home.z,h)>HOME_RANGE^2 then return end
        local rim={}
        local n,use=core,coreNeeded
        for _,v in ipairs(edge) do
            local dx,dz=v.x-x,v.z-z
            if near(dx,dz,h)<r2 then
                n,use=n+v.n,use+v.needed
                if sq(math.abs(dx)+h,math.abs(dz)+h)<inner2 then
                    core,coreNeeded=core+v.n,coreNeeded+v.needed
                else
                    rim[#rim+1]=v
                end
            end
        end
        if use==0 or n<best then return end
        return {x=x,z=z,h=h,edge=rim,core=core,use=coreNeeded,upper=n,needed=use,dist=near(x-here.x,z-here.z,h)}
    end

    local function competitive(c)
        return c.upper>best or c.upper==best and
            (c.dist<=nearest.dist or stable.inner<best or c.needed>stable.needed or c.dist<=stable.dist)
    end
    local function search(c)
        if not competitive(c) then return end
        local x,z,h=c.x,c.z,c.h
        local function probe(px,pz)
            if math.abs(px-x)<=h+.0000001 and math.abs(pz-z)<=h+.0000001 then
                test(px,pz,c.edge,c.core,c.use)
            end
        end
        probe(clamp(here.x,x-h,x+h),clamp(here.z,z-h,z+h))
        probe(x,z)
        if not competitive(c) then return end
        if h>1.5 or #c.edge>12 and h>.1875 then
            local sub={}
            local d=h*.5
            for ix=-1,1,2 do for iz=-1,1,2 do
                local child=cell(x+ix*d,z+iz*d,d,c.edge,c.core,c.use)
                if child then sub[#sub+1]=child end
            end end
            table.sort(sub,function(a,b)
                if a.upper~=b.upper then return a.upper>b.upper end
                if a.needed~=b.needed then return a.needed>b.needed end
                return before(a,b)
            end)
            for _,child in ipairs(sub) do search(child) end
            return
        end
        -- Samples inside each three-unit square also find walkable portions
        -- of winning regions cut by an obstruction or shoreline.
        for dx=-1,1 do for dz=-1,1 do probe(x+dx*h,z+dz*h) end end
        if not competitive(c) then return end
        local function crossEdges(a,r,visit)
            for sign=-1,1,2 do
                local side=x+sign*h
                local offset=r*r-(side-a.x)^2
                if offset>=0 then
                    offset=math.sqrt(offset)
                    visit(side,a.z+offset);visit(side,a.z-offset)
                end
                side=z+sign*h
                offset=r*r-(side-a.z)^2
                if offset>=0 then
                    offset=math.sqrt(offset)
                    visit(a.x+offset,side);visit(a.x-offset,side)
                end
            end
        end
        local function vertices(r,homeRadius,visit)
            crossEdges(home,homeRadius,visit)
            for i,a in ipairs(c.edge) do
                local dx,dz=here.x-a.x,here.z-a.z
                local d=math.sqrt(sq(dx,dz))
                if d>0 then visit(a.x+r*dx/d,a.z+r*dz/d) end
                for j=1,i-1 do
                    local b=c.edge[j]
                    intersections(a.x,a.z,r,b.x,b.z,r,visit)
                end
                intersections(a.x,a.z,r,home.x,home.z,homeRadius,visit)
                crossEdges(a,r,visit)
            end
        end
        -- On open ground a maximal overlap either contains a square corner
        -- or has a vertex on a plant disk or the home boundary.
        vertices(inner,HOME_RANGE-.0000001,probe)
        vertices(radius-.0000001,HOME_RANGE-.0000001,probe)
        if c.upper>geometric then
            -- Closed disks give an upper bound even for a strictly open
            -- casting radius. This last pass only proves the bound; boundary
            -- touches never add a target to a playable reading.
            local function bound(px,pz)
                if c.upper<=geometric or math.abs(px-x)>h+.0000001 or math.abs(pz-z)>h+.0000001
                    or sq(px-home.x,pz-home.z)>HOME_RANGE^2+.000001 then return end
                local n,use=c.core,c.use
                for _,v in ipairs(c.edge) do
                    if sq(px-v.x,pz-v.z)<=r2+.000001 then n,use=n+v.n,use+v.needed end
                end
                if use>0 then geometric=math.max(geometric,n) end
            end
            for dx=-1,1,2 do for dz=-1,1,2 do bound(x+dx*h,z+dz*h) end end
            vertices(radius,HOME_RANGE,bound)
        end
    end
    local root=cell(home.x,home.z,HOME_RANGE,targets,0,0)
    if root then search(root) end
    if not nearest then return {},geometric end
    if nearest==stable then return {stable.p},geometric end
    return {stable.p,nearest.p},geometric
end

return Sites
