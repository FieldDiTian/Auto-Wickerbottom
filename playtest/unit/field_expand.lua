-- E05 field opening: tile choice (robot/field_site) and the goal source a
-- wanted Garden Digamajig feeds (robot/goals).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Site=require("robot/field_site")

-- A world of grass with a few features, home at (0,0).
local function world(features)
    return function(x,z)
        local f=features[x..","..z]
        local t={plantable=true}
        if f then for k,v in pairs(f) do t[k]=v end end
        return t
    end
end

-- Empty land: the nearest tile to home that is not home itself.
local best=Site.Pick(world({}),{x=0,z=0})
assert(best and (math.abs(best.x)+math.abs(best.z))==1,"next to home on open land")
assert(not (best.x==0 and best.z==0),"never the home tile")

-- Beside the existing field beats closer to home.
best=Site.Pick(world({["3,0"]={farm=true}}),{x=0,z=0})
assert(best.adjacent==1 and (best.x==2 or best.x==4 or best.z==1 or best.z==-1),"grows the existing field")
assert(best.x==2 and best.z==0,"the side nearer home: "..best.x..","..best.z)

-- Protected, hard, occupied tiles and anything touching a structure are out.
local f={}
for x=-5,5 do for z=-5,5 do f[x..","..z]={plantable=false} end end
f["2,2"]={plantable=true,protected=true}
f["2,-2"]={plantable=true,occupied=true}
f["-2,2"]={plantable=true}
f["-3,2"]={plantable=false,structure=true}
f["-2,-2"]={plantable=true}
local why
best,why=Site.Pick(world(f),{x=0,z=0})
assert(best.x==-2 and best.z==-2,"the only clean tile: "..tostring(best and best.x)..","..tostring(best and best.z))
assert(why.protected==1 and why.occupied==1 and why["beside a structure"]==1 and why["hard or not land"]>=100)

-- Nothing at all: nil with reasons.
for k in pairs(f) do f[k]={plantable=false} end
best,why=Site.Pick(world(f),{x=0,z=0})
assert(best==nil and why["hard or not land"]>0)

-- Stays inside the managed square (wicker_farm ManagedPlant: 6 tiles).
best=Site.Pick(function(x,z) return {plantable=math.abs(x)>=5 or math.abs(z)>=5} end,{x=0,z=0})
assert(best and math.abs(best.x)<=5 and math.abs(best.z)<=5)

-- Wanted tiles and the plow's raw bill (3 boards = 12 logs, 2 rope = 6 grass).
assert(Site.Wanted(1)==2 and Site.Wanted(2)==3)
assert(Site.RAW.log==12 and Site.RAW.cutgrass==6 and Site.RAW.flint==2)

-- Goal source: a wanted plow makes its raw materials admissible as a local
-- request; a Guide stock target or the mission stage still comes first.
_G.TheWorld={components={}}
local Goals=require("robot/goals")
local s={counts={log=4},targets={},fieldExpansion={targets=Site.RAW}}
local r=Goals.Stock(s,"log")
assert(r and r.source=="local" and r.quantity==8 and r.reason:find("farm tile"),"field request for the missing logs")
assert(Goals.Stock(s,"rocks")==nil,"nothing else")
s.counts.log=12
assert(Goals.Stock(s,"log")==nil,"met")
s.targets.log=20
assert(Goals.Stock(s,"log").reason=="requested log","a Guide target is reported first")
s.missionStage={node="n1",targets={log=30}}
assert(Goals.Stock(s,"log").source=="mission")
print("field_expand ok")
-- Production can start at a fixed hearth while other structures are delayed.
local S=require("wicker_settle")
local phase,facilities={stage="scout"},{}
S.State=function() return phase end
TheSim={FindEntities=function() return facilities end}
local home={x=0,z=0}
assert(S.Pioneering(home))
phase={stage="build",site=home}
assert(S.Pioneering(home))
facilities={{prefab="firepit"}}
assert(not S.Pioneering(home))
assert(S.Pioneering({x=20,z=0}))
phase={stage="done",inherited=true}
assert(not S.Pioneering(home))
