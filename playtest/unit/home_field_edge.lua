-- Winter home, day 233. Same offset mirrored across every edge, including
-- after harvest when no standing plant can be used to find that plot.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4
TUNING={FARM_PANT_OVERCROWDING_MAX_PLANTS=10}
WORLD_TILES={FARMING_SOIL=1}
package.loaded["prefabs/farm_plant_defs"]={PLANT_DEFS={}}
function Vector3(x,y,z)
    return {x=x,z=z,Get=function(p)return p.x,0,p.z end,
        DistSq=function(p,q)return (p.x-q.x)^2+(p.z-q.z)^2 end}
end
local home=Vector3(-288,0,104)
local clock=0
function GetTime() clock=clock+20 return clock end
local map={}
TheWorld={Map=map,components={wicker_hearth={areas={}}}}
local function tile(x,z) return math.floor(x/TILE_SCALE),math.floor(z/TILE_SCALE) end
function map:GetTileCoordsAtPoint(x,_,z) return tile(x,z) end
function map:GetTileCenterPoint(x,z) return x*4+2,0,z*4+2 end
function map:GetTileAtPoint(x,_,z) return self:GetTile(tile(x,z)) end
local plant={plant_def={},HasTag=function(_,tag)return tag=="farm_plant" end,
    GetPosition=function(self)return self.point end}
function map:GetTile(x,z)
    local i,j=tile(plant.point.x,plant.point.z)
    return x==i and z==j and 1 or 0
end
function map:GetEntitiesOnTileAtPoint()return {} end
local range=require("wicker_home_range")
local farm=require("wicker_farm")
local function check(dx,dz,want)
    plant.point=Vector3(home.x+dx,0,home.z+dz)
    local tiles=range.FieldTiles(home)
    assert(#tiles==(want and 1 or 0),"wrong field count at "..dx..","..dz)
    assert(not not farm.ManagedPlant(home,plant)==want,"crop/field mismatch")
end
check(-24.67,-1.33,true)
check(24.67,1.33,true)
check(1,-26,true)
check(1,26,true)
check(-38,2,false)
TheWorld.components.wicker_hearth.areas={{x=home.x-38,z=home.z+2,r=4}}
check(-38,2,true)
-- A bed that starts inside is hers across one turf of path, up to 44.
TheWorld.components.wicker_hearth.areas={}
local soil={}
function map:GetTile(x,z) return soil[x..","..z] or 0 end
local function bed(...)
    soil={}
    for _,dx in ipairs({...}) do local x,z=tile(home.x+dx,home.z-1); soil[x..","..z]=1 end
    return #range.FieldTiles(home)
end
assert(bed(-26,-34)==2,"the outer half of a bed counts")
plant.point=Vector3(home.x-34,0,home.z-1)
assert(farm.ManagedPlant(home,plant),"and so do its crops")
assert(bed(-34)==0,"a bed wholly outside does not")
assert(not farm.ManagedPlant(home,plant),"nor do its crops")
assert(bed(-26,-38)==1,"two turfs of gap part them")
assert(bed(-26,-34,-42,-50)==3,"the bed ends at 44")
print("PASS home crop, harvested turf, remote and extended fields")
