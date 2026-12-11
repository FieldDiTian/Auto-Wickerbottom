package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TILE_SCALE=4
local now=100
function GetTime() return now end
local plants={}
local function crop(stage,left,pickable)
    local g={stages={{name="seed"},{name="sprout"},{name="small"},{name="med"},{name="full"}},stage=stage,targettime=left and now+left}
    local v={plant_def={},components={growable=g},GetPosition=function()return {x=0,z=0} end}
    v.HasTag=function(_,t) return t=="pickable" and pickable end
    plants[#plants+1]=v
    return v
end
TheSim={FindEntities=function() return plants end}
local G=require("wicker_crop_group")
local ripe=crop(5,600,true); local slow=crop(2,400)
assert(G.Ready(ripe,{}),"a seedling sown later never holds a ripe crop")
plants={ripe}; local soon=crop(4,40)
assert(not G.Ready(ripe,{}),"wait for a neighbour that ripens in under 90 s")
soon.components.growable.targettime=nil
assert(G.Ready(ripe,{}),"a neighbour paused in the dark does not hold the harvest")
soon.components.growable.targettime=now+40; ripe.components.growable.targettime=now+50
assert(G.Ready(ripe,{}),"pick now when this crop would rot before the neighbour ripens")
plants={ripe}
assert(G.Ready(ripe,{}),"a fully ripe group is ready")
-- A marked harvest order waits only while some crop in the area ripens soon.
plants={}; crop(2,400); local paused=crop(4,nil)
assert(not G.WaitAt({x=0,z=0},8),"later sowings and paused crops never hold a marked harvest")
paused.components.growable.targettime=now+60
assert(G.WaitAt({x=0,z=0},8),"wait for a crop ripening within 90 s")
print("PASS ripe crops wait only for neighbours that ripen soon")
