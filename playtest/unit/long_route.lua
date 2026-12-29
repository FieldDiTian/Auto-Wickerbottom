-- Her long-range A*, modelled on the Auto Walking mod's default pathfinder:
-- a 4-unit grid, binary heap, roads preferred, water and walls avoided,
-- work spread over frames, and the engine search only as a fallback.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local mt={};mt.__index=mt
function Vector3(x,y,z) return setmetatable({x=x,y=y or 0,z=z},mt) end
function mt:DistSq(p) return (self.x-p.x)^2+(self.z-p.z)^2 end
local now=0;function GetTime() return now end
local engine={status=0}
TheWorld={Map={},Pathfinder={
    SubmitSearch=function(_,x0,_,z0,x1,_,z1,caps) engine.caps=caps;engine.submitted=true;return 7 end,
    GetSearchStatus=function() return engine.status end,
    GetSearchResult=function() return {steps={{x=0,z=0},{x=0,z=99}}} end,
    KillSearch=function() engine.killed=true end}}
package.loaded.wicker_keepout={Any=function() return false end}
package.loaded.wicker_land_navigation={Leg=function() return true end}
local Route=require("wicker_long_route")

-- Heap order.
local heap={}
for _,f in ipairs({5,3,9,1,7,2}) do Route._push(heap,{f=f}) end
local out={}
while #heap>0 do out[#out+1]=Route._pop(heap).f end
assert(table.concat(out,",")=="1,2,3,5,7,9")

-- A river (x between 18 and 26) with one ford far north at z 80..90.
local function land(x,z) return not (x>18 and x<26) or (z>=80 and z<=90) end
local function solve(from,to,opts)
    local s=Route.NewSearch(from,to,opts)
    for _=1,200 do if s:Step(nil,200)~=0 then break end end
    return s
end
local s=solve(Vector3(0,0,0),Vector3(44,0,0),{walkable=land,cost=function() return 1 end})
assert(s.status==1,"walks around the river by the ford")
local north=0
for _,p in ipairs(s.steps) do
    assert(land(p.x,p.z),"every step is on land")
    north=math.max(north,p.z)
end
assert(north>=80 and north<=90,"the route crosses at the ford")
-- A one-unit fence at x=9 falls between every grid and midpoint sample.
do
    local function gate(x,z,px,pz) return x>9 or px<9 or math.min(z,pz)>=12 end
    local detour=solve(Vector3(0,0,0),Vector3(44,0,0),{
        walkable=function() return true end,cost=function() return 1 end,edge=gate})
    assert(detour.status==1)
    local x,z=0,0
    for _,p in ipairs(detour.steps) do
        assert(gate(x,z,p.x,p.z))
        x,z=p.x,p.z
    end
    assert(x==44)
end
-- No ford: no land route, and the search ends.
s=solve(Vector3(0,0,0),Vector3(44,0,0),{walkable=function(x) return not (x>18 and x<26) end,cost=function() return 1 end})
assert(s.status==2)

-- A road a little out of the way is preferred over open ground.
local function road(x,z) return z>=12 and z<=16 and 1 or 1 end
local roadCost=function(x,z) return (z>=12 and z<=16) and .5 or 1 end
s=solve(Vector3(0,0,0),Vector3(200,0,0),{walkable=function() return true end,cost=roadCost})
local onRoad=0
for _,p in ipairs(s.steps) do if p.z>=12 and p.z<=16 then onRoad=onRoad+1 end end
assert(onRoad>#s.steps/2,"long walks follow the road")

-- Status: her A* result wins; the engine search runs beside it.
Route.Walkable=land
Route.Cost=function() return 1 end
local actor={components={locomotor={pathcaps={allowocean=true}}},GetPosition=function() return Vector3(0,0,0) end}
local holder={}
local dest=Vector3(44,0,0)
-- Pump slices are CPU-time limited. A full no-path search can take more
-- than 100 slices, so check the engine fallback only once A* has settled.
local function finishSearch(route)
    local search=(route or holder).longRoute.search
    for _=1,1000 do
        if search.status~=0 then return end
        Route.Pump()
    end
    assert(search.status~=0,"A* did not finish within the test budget")
end
assert(Route.Status(actor,holder,dest)=="searching")
assert(engine.caps.allowocean==false and engine.caps.player,"the engine fallback never plans over water")
finishSearch()
assert(Route.Status(actor,holder,dest)=="found" and holder.longRoute.source=="astar" and engine.killed)
assert(Route.Length(holder)>44,"the route is longer than the straight line")
-- The farthest visible step comes next.
local p=Route.Next(actor,holder,require("wicker_land_navigation").Leg)
assert(p and p~=holder.longRoute.steps[1])
-- With no land route of its own, the engine result is used.
Route.Walkable=function(x) return not (x>18 and x<26) end
holder={};engine.status=0
assert(Route.Status(actor,holder,dest)=="searching")
finishSearch()
assert(Route.Status(actor,holder,dest)=="searching","waits for the engine")
engine.status=1
assert(Route.Status(actor,holder,dest)=="found" and holder.longRoute.source=="engine")
-- Both find nothing: none, so a move order may take a boat.
holder={};engine.status=2
assert(Route.Status(actor,holder,dest)=="searching")
finishSearch()
assert(Route.Status(actor,holder,dest)=="none")
-- A new destination starts over.
assert(Route.Status(actor,holder,Vector3(-40,0,0))=="searching")
-- A found route whose first step her footing refuses is not searched again
-- unchanged (fresh trial 2026-12-18: a quarter day in place). The start is
-- a node she can step to, and a refused node is left out of the next search.
local open=function() return true end
s=solve(Vector3(1,0,1),Vector3(40,0,0),{walkable=open,cost=function() return 1 end})
assert(s.steps[1].x==0 and s.steps[1].z==0,"the nearest node starts the route")
s=solve(Vector3(1,0,1),Vector3(40,0,0),{walkable=open,cost=function() return 1 end,
    reach=function(x,z) return not (x==0 and z==0) end})
assert(s.status==1 and not (s.steps[1].x==0 and s.steps[1].z==0),"the start is a node she can step to")
s=solve(Vector3(1,0,1),Vector3(40,0,0),{walkable=open,cost=function() return 1 end,reach=function() return false end})
assert(s.status==1 and s.steps[1].x==0,"with no such node the nearest open one still starts it")
local first=solve(Vector3(0,0,0),Vector3(40,0,0),{walkable=open,cost=function() return 1 end})
local refused=first.steps[3]
s=solve(Vector3(0,0,0),Vector3(40,0,0),{walkable=open,cost=function() return 1 end,avoid={{x=refused.x,z=refused.z}}})
assert(s.status==1,"a route around the refused node")
for _,p in ipairs(s.steps) do assert(not (p.x==refused.x and p.z==refused.z),"the refused node is left out") end
-- Status passes the caller's leg test and the holder's refused nodes on.
Route.Walkable=open
engine.status=0
holder={avoid={{x=4,z=0}}}
local asked
local function leg(_,from,to) asked=true;return not (to.x==0 and to.z==0) end
dest=Vector3(60,0,40) -- the earlier destination is remembered as unreachable
assert(Route.Status(actor,holder,dest,leg)=="searching")
finishSearch()
assert(Route.Status(actor,holder,dest,leg)=="found" and asked)
for _,p in ipairs(holder.longRoute.steps) do
    assert(not (p.x==4 and p.z==0) and not (p.x==0 and p.z==0 and p~=holder.longRoute.steps[#holder.longRoute.steps]),
        "neither the refused node nor the unreachable start is on the route")
end
-- Blocked: the next step when it is in reach, nothing when she is off the route.
assert(Route.Blocked(actor,holder)==holder.longRoute.steps[holder.longRoute.index])
local far={components=actor.components,GetPosition=function() return Vector3(0,0,400) end}
assert(Route.Blocked(far,holder)==nil)
do
    local wall=Vector3(4,0,0)
    local move={longRoute={status="found",steps={wall},index=1}}
    assert(not Route.Next(actor,move,function() return false end))
    assert(move.avoid and move.avoid[1].x==4)
    move.longRoute=nil
    local checks=0
    TheWorld.Pathfinder.IsClear=function() checks=checks+1 return true end
    assert(Route.Status(actor,move,dest)=="searching")
    finishSearch(move)
    assert(Route.Status(actor,move,dest)=="found" and checks>0)
    for _,q in ipairs(move.longRoute.steps) do assert(q:DistSq(wall)>0) end
end
print("PASS her A* walks around rivers by the ford, follows roads, and falls back to the engine search")
print("PASS a route starts where she can step and leaves out a node her footing refused")
