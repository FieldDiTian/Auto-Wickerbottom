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

-- Harvest validity is live even if the crop group has cached its maturity.
do
    local guards={}
    local actor={HasTag=function() return false end}
    TUNING={FARM_PLANT_DEFENDER_SEARCH_DIST=10}
    function TheSim:FindEntities(x,y,z,r,must)
        if must[1]=="farm_plant_defender" then return guards end
        return {ripe}
    end
    local cache={}
    assert(G.Ready(ripe,cache,actor))
    guards[1]={components={}}
    assert(not G.Ready(ripe,cache,actor),"a native pick must recheck the guard after the approach")
    assert(G.Ready(ripe,cache),"a maturity-only query still reports a ripe crop")
    guards[1]=nil
    assert(G.Ready(ripe,cache,actor))
    print("PASS autonomous crop pick rechecks defenders independently of the maturity cache")
end

-- Bindweeds guard one another. A healthy resident may dig one by day.
do
    local G=dofile("autonomous_wickerbottom/scripts/wicker_crop_group.lua")
    TUNING=TUNING or {};TUNING.FARM_PLANT_DEFENDER_SEARCH_DIST=10
    TheWorld=TheWorld or {};TheWorld.state=TheWorld.state or {};TheWorld.state.isnight=false
    local hp,food=100,.8
    local actor={HasTag=function() return false end,GetPosition=function() return {x=0,z=0} end,
        components={health={currenthealth=hp},hunger={GetPercent=function() return food end}}}
    local function plant(def,...)
        local t={};for _,v in ipairs({...}) do t[v]=true end
        return {plant_def=def,components={},HasTag=function(_,k) return t[k] or false end,GetPosition=function() return {x=0,z=0} end}
    end
    local ivy,crop=plant(nil,"farm_plant","farm_plant_defender"),plant({},"farm_plant")
    local other=plant(nil,"farm_plant","farm_plant_defender")
    local ring={}
    function TheSim:FindEntities(x,y,z,r,must) return must[1]=="groundspike" and ring or {other} end
    assert(G.SafeToDisturb(actor,ivy),"mutual guards must not lock the field")
    assert(not G.SafeToDisturb(actor,crop),"clear the guards before picking")
    food=.1;assert(G.SafeToDisturb(actor,crop),"starvation outweighs one small hit");food=.8
    TheWorld.state.isnight=true;assert(not G.SafeToDisturb(actor,ivy));TheWorld.state.isnight=false
    actor.components.health.currenthealth=40;assert(not G.SafeToDisturb(actor,ivy))
    ACTIONS=ACTIONS or {};ACTIONS.ATTACK=ACTIONS.ATTACK or {id="ATTACK"}
    BufferedAction=function(a,b,c) return {doer=a,target=b,action=c} end
    assert(not G.BreakSnare(actor))
    local dead=false
    ring[1]={prefab="ivy_snare",target=actor,components={health={IsDead=function() return dead end}}}
    assert(G.BreakSnare(actor).target==ring[1])
    dead=true;assert(not G.BreakSnare(actor))
    print("PASS bindweed is dug by day when healthy and its snare is broken")
end
