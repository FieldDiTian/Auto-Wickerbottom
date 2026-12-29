package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4
TUNING={DEERCLOPSEYEBALL_SENTRYWARD_GROUND_ICE_RADIUS=3.5}
local hearth={origin={x=0,z=0}}
local survivor={}
TheWorld={ismastersim=true,components={wicker_hearth=hearth,wicker_survivor=survivor}}
local function pt(x,z) return {x=x,z=z} end

local Keep=require("wicker_keepout")
assert(not Keep.Any() and not Keep.Blocks(pt(0,0),pt(20,0)))

-- A marked spot covers one turf; marking inside it again clears it.
assert(Keep.Toggle(10,0)==true and Keep.Any())
assert(Keep.Contains(pt(12,1)) and not Keep.Contains(pt(15,0)))
assert(Keep.Blocks(pt(0,0),pt(20,0)),"a leg through the mark is blocked")
assert(not Keep.Blocks(pt(0,0),pt(0,20)),"a leg beside the mark is clear")
assert(not Keep.Blocks(pt(11,0),pt(30,0)),"a leg starting inside may leave")
assert(Keep.Blocks(pt(0,0),pt(10,1)),"no leg ends inside the mark")
-- Her own move mark opens its circle; nothing else does.
survivor.moveOrder={x=10,z=1}
assert(not Keep.Contains(pt(10,0)) and not Keep.Blocks(pt(0,0),pt(10,1)))
assert(Keep.ProtectsPlant(pt(10,0)))
survivor.moveOrder=nil
survivor.standby={x=9,z=0}
assert(not Keep.Contains(pt(10,0)))
assert(Keep.ProtectsPlant(pt(10,0)))
survivor.standby=nil
assert(Keep.Toggle(11,1)==false and not Keep.Any(),"marking again clears the spot")

-- The Ice Crystaleyezer's ground ice ring (3.5 + margin) is kept out of.
local hooks={}
Keep.Register(function(name,fn) hooks[name]=fn end)
local ring={IsValid=function() return true end,IsInLimbo=function() return false end,
    Transform={GetWorldPosition=function() return -20,0,0 end}}
hooks.deerclopseyeball_sentryward_fx(ring)
assert(not Keep.ProtectsPlant(pt(-16,0)),"the extra walking margin is not a player mark")
assert(Keep.Contains(pt(-17,0)) and not Keep.Contains(pt(-15,0)))
assert(Keep.Blocks(pt(-30,0),pt(-10,0)) and not Keep.Blocks(pt(-30,10),pt(-10,10)))
local z=Keep.At(pt(-20,1))
assert(z and z.kind=="ice" and z.r==4)
ring.IsValid=function() return false end
assert(not Keep.Contains(pt(-20,0)),"a removed ring stops counting")
local tower={IsValid=function()return true end,IsInLimbo=ring.IsInLimbo,
    GetPosition=function()return {DistSq=function(_,p)return p.x^2+p.z^2 end} end}
hooks.deerclopseyeball_sentryward(tower)
assert(not Keep.IceAt(pt(1,0)) and not Keep.ProtectsPlant(pt(1,0)),"an empty tower is not a ward")
tower.ice={_radius=3.5,IsValid=tower.IsValid}
assert(Keep.IceAt(pt(3.5,0))==tower and not Keep.IceAt(pt(3.6,0)))
tower.ice._radius=1
assert(not Keep.IceAt(pt(1.5,0)),"the expanding ice circle has not reached this plant")
tower.IsValid=function()return false end
assert(not Keep.ProtectsPlant(pt(0,0)))

-- Home spots: one turf, marking again clears, wider move extensions stay.
dofile(os.getenv("DST_SCRIPTS").."/class.lua")
package.loaded.wicker_giant_harvest={}
local Hearth=require("components/wicker_hearth")
local h=Hearth()
h.origin={x=0,z=0}
h.areas={{x=100,z=0}}
assert(h:ToggleArea(pt(50,0),4)==true and #h.areas==2)
TheWorld.components.wicker_hearth=h
local Range=require("wicker_home_range")
assert(Range.InExtension(pt(53,0)) and not Range.InExtension(pt(55,0)))
assert(Range.InExtension(pt(114,0)),"a move-order extension keeps its four turfs")
local function plant(name,x,transplanted)
    local p=pt(x,0)
    function p:DistSq(other) return (self.x-other.x)^2+(self.z-other.z)^2 end
    return {prefab=name,GetPosition=function() return p end,components={pickable={transplanted=transplanted}}}
end
for _,name in ipairs({"grass","sapling","berrybush","berrybush_juicy"}) do
    assert(not Range.GardenPlant(pt(0,0),plant(name,100)),"a previous walk is not a wild harvest order")
    assert(Range.GardenPlant(pt(0,0),plant(name,52)),"explicit garden mark")
    assert(not Range.GardenPlant(pt(0,0),plant(name,36)),"isolated wild plant beyond the base")
    assert(Range.GardenPlant(pt(0,0),plant(name,36,true)),"a planted outer row")
    assert(Range.GardenPlant(pt(0,0),plant(name,12)),"near home")
end
assert(h:ToggleArea(pt(51,1),4)==false and #h.areas==1 and h.areas[1].x==100)
h.origin=nil
assert(h:ToggleArea(pt(50,0),4)==nil,"no home, no home spot")
print("PASS keep-out marks, ice ring, home spots")
