package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local F=require("wicker_combat_frostjaw")
local function yes() return true end
local function no() return false end
ACTIONS={OCEAN_FISHING_CATCH={},OCEAN_FISHING_REEL={},OCEAN_FISHING_STOP={}}
local a={HasTag=yes,sg={HasStateTag=no}}
local tags={fishinghook=true,oceanfishing_catchable=true}
local fish={IsValid=yes,HasTag=function(_,k) return tags[k] end,
    components={oceanfishable={IsStruggling=yes},oceanfishinghook={}}}
local c={fisher=a,target=fish,IsLineTensionHigh=no,IsLineTensionLow=no}
-- Virtual-ocean bobbers have both hook and fishable. Wait for the real fish.
assert(not F.LineAction(a,c))
tags.fishinghook=nil
fish.components.oceanfishinghook=nil
assert(F.LineAction(a,c)==ACTIONS.OCEAN_FISHING_CATCH)
tags.oceanfishing_catchable=nil
assert(not F.LineAction(a,c))
c.IsLineTensionLow=yes
assert(F.LineAction(a,c)==ACTIONS.OCEAN_FISHING_REEL)
c.IsLineTensionHigh=yes
assert(not F.LineAction(a,c))
c.fisher={}
tags.oceanfishing_catchable=true
assert(not F.LineAction(a,c))
local v={IsValid=yes,components={health={currenthealth=1}},HasTag=yes}
assert(not F.Surrendered(v))
v.components.trader={}
assert(F.Surrendered(v))
v.components.health.currenthealth=2
assert(not F.Surrendered(v))
v.components.health.currenthealth=1
v.HasTag=no
assert(not F.Surrendered(v))
v.IsValid=no
assert(not F.Surrendered(v))
local function fish(owner,weight)
    return {prefab="oceanfish_medium_2_inv",components={inventoryitem={},weighable={
        owner_name="Wickerbottom",owner_userid=owner,GetWeight=function() return weight end}}}
end
local bag={a={name="Wickerbottom",userid="playerA"},
    weights={[150]="oceanfish_medium_2_inv",[149.99]="oceanfish_medium_2_inv"}}
assert(F.OurFish(bag,fish("playerA",150)))
assert(not F.OurFish(bag,fish("playerB",150)))
assert(not F.OurFish(bag,fish("playerA",149.99)))
assert(not F.OurFish(bag,fish("playerA",152)))
-- Picking up an equippable with an empty hand bypasses Inventory:Has.
-- Check the submitted object's grand owner even if another boot is present.
local owner
local boot={IsValid=yes,components={inventoryitem={GetGrandOwner=function() return owner end}}}
local exchange={accepted=true,a=a,boot=boot}
v.stock=4
assert(not F.Received(exchange,v))
owner={}
assert(not F.Received(exchange,v))
owner=a
assert(F.Received(exchange,v))
v.stock=5
assert(not F.Received(exchange,v))
v.stock=4
exchange.accepted=false
assert(not F.Received(exchange,v))
exchange.accepted=true
boot.IsValid=no
assert(not F.Received(exchange,v))
local scripts=assert(os.getenv("DST_SCRIPTS"))
dofile(scripts.."/class.lua")
package.loaded.class=true
dofile(scripts.."/vector3.lua")
local center=Vector3(71,0,-52)
for n=0,7 do
    local axis=Vector3(math.sin(n*math.pi/4),0,math.cos(n*math.pi/4))
    local shark=center+axis*6
    local outer=shark+axis*1.7
    assert(not F.TradeStep(outer,shark,center,24))
    local flank=assert(F.TradeStep(outer,shark,center,10))
    local inner=assert(F.TradeStep(flank,shark,center,10))
    assert(flank:Dist(center)<8.5 and inner:Dist(center)<5)
    assert(not F.TradeStep(inner,shark,center,10))
end
