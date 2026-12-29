-- E06 exploration grid: seen cells, frontier, return budget, failure
-- backoff, save round trip and route estimates.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local E=require("robot/explored")
local m=E.New()
assert(E.See(m,16,16,1)>0 and E.Seen(m,16,16) and not E.Seen(m,400,400))
local count=m.count
assert(E.See(m,16,16,2)==0 and m.count==count,"seeing again adds nothing")

-- Frontier: unseen cells beside seen ones; the nearest is picked.
local f=E.Frontier(m,2)
assert(#f>0)
for _,c in ipairs(f) do assert(not m.cells[E.Key(c.cx,c.cz)]) end
local n=E.Next(m,{from={x=16,z=16},speed=6,day=2})
assert(n and math.abs(n.cx)<=2 and math.abs(n.cz)<=2)

-- Time budget: nothing fits in 5 seconds.
local none,why=E.Next(m,{from={x=16,z=16},speed=6,seconds=5,day=2})
assert(none==nil and why=="no frontier within the time left")

-- A cell far from home costs the walk back too.
local far=E.Next(m,{from={x=16,z=16},home={x=-2000,z=16},speed=6,day=2})
assert(far.x<16,"prefers the side toward home")

-- Water: failed with a reason, backed off, finally given up.
local wet=function() return false end
none,why=E.Next(m,{from={x=16,z=16},speed=6,land=wet,day=2})
assert(none==nil and why=="frontier is water or void")
assert(#E.Frontier(m,2)==0,"all on backoff")
assert(#E.Frontier(m,2+E.BACKOFF)>0,"retried after the backoff")
for d=1,E.MAX_FAILS do
    local day=1000*d
    for _,c in ipairs(E.Frontier(m,day)) do E.Fail(m,c.cx,c.cz,"not land",day) end
end
assert(#E.Frontier(m,100000)==0,"given up after MAX_FAILS")
for _,v in pairs(m.failed) do assert(v.reason=="not land") end

-- Seeing a failed cell clears its failure.
local k,fail=next(m.failed)
local cx,cz=E.Unkey(k)
local x,z=E.Centre(cx,cz)
E.See(m,x,z,5)
assert(m.failed[k]==nil)

-- Save and load; junk is dropped; another version starts afresh.
local data=E.Save(m)
data.cells["junk"]=3
local back=E.Load(data)
assert(back.count==m.count and back.cells[k]==5)
assert(E.Load({version=99,cells={}}).count==0 and E.Load(nil).count==0)

-- Coverage and route estimate (unseen ground is slower).
assert(E.Coverage(m,16,16,24)>0.5 and E.Coverage(m,4000,4000,64)==0)
local seen=E.Eta(m,{x=16,z=16},{x=48,z=16},6)
local unseen=E.Eta(m,{x=3000,z=3000},{x=3032,z=3000},6)
assert(unseen>seen and seen>0)

-- A walk of 2000 units along a line, cell count stays bounded.
local w=E.New()
for i=0,2000,8 do E.See(w,i,0,1) end
assert(w.count<200,"a line walk marks a strip: "..w.count)
do -- a cell under a hazard is passed over and left alone for a while (E05)
    local g=E.New();E.See(g,16,16,1)
    local first=E.Next(g,{from={x=16,z=16},day=1})
    local other=E.Next(g,{from={x=16,z=16},day=1,hazard=function(x,z) return x==first.x and z==first.z end})
    assert(other and (other.cx~=first.cx or other.cz~=first.cz),"on to the next cell")
    assert(g.failed[E.Key(first.cx,first.cz)].reason=="hazard")
end
do
    local g=E.New();E.See(g,16,16,1)
    local o={from={x=-15,z=16},home={x=16,z=16},day=1,preferred={cx=1,cz=0}}
    assert(E.Next(g,o).cx==1,"a bend does not change the destination")
    o.seconds=30
    assert(E.Next(g,o).cx==-1,"leave time to return")
    o.seconds=nil
    E.Fail(g,1,0,"blocked",1)
    assert(E.Next(g,o).cx==-1,"respect a failed route")
end
do
    -- A search for material keeps going out instead of circling the yard.
    local g=E.New()
    for x=-1,1 do for z=-1,1 do g.cells[E.Key(x,z)]=1 end end
    local at,far={x=48,z=16},0
    for _=1,6 do
        local n=assert(E.Next(g,{from=at,home={x=16,z=16},speed=6,day=2,outward=true,range=260}))
        g.cells[E.Key(n.cx,n.cz)]=2
        at={x=n.x,z=n.z}
        far=math.max(far,math.sqrt((n.x-16)^2+(n.z-16)^2))
    end
    assert(far>150,"six cells take her well beyond the yard: "..far)
end
print("explored ok")
