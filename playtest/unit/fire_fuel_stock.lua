-- Dusk regression from the spring parallel trial. A numeric fuel request
-- from a chest reached an undeclared COOLING lookup under DST's strict.lua.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TUNING={SEG_TIME=30}
FUELTYPE={BURNABLE="burnable"}
local fuel=require("wicker_fire_fuel")
local function yes() return true end
local target={prefab="coldfirepit",IsValid=yes,components={fueled={CanAcceptFuelItem=yes,fueltype="cold"}}}
local nitre={prefab="nitre",IsValid=yes,GetIsWet=function() return false end,
    components={fuel={fuelvalue=60,fueltype="cold"}}}
local house={actor={components={inventory={FindItems=function() return {} end}}}}
function house:eachStock(fn) fn(nitre,false) end
function house:counts() return {nitre=4} end -- fewer than the six she would take
function house:reserved() return 0 end
local fetched
function house:fetch(name,n,needed,valid)
    assert(name=="nitre" and needed() and valid(nitre))
    fetched=n
    return true
end
assert(fuel.UseFuel(house,target,true,false,function() return 1 end))
assert(fetched==4,"Keep the cold fire reserve when fetching nitre")
target.prefab="other_fueled_object"
assert(fuel.UseFuel(house,target,true,false,function() return 1 end))
assert(fetched==1,"Do not apply the cold fire reserve to other targets")
-- A few wet tufts in hand do not stand in for the twigs in the chest (E05).
TUNING.WET_FUEL_PENALTY=.75
TheWorld={state={isnight=true},components={}}
package.loaded.wicker_field_safety=package.loaded.wicker_field_safety or {SafePoint=yes,SafeLeg=yes}
local pit={prefab="firepit",IsValid=yes,components={fueled={CanAcceptFuelItem=yes,fueltype="burnable",GetPercent=function() return .1 end}}}
local function burn(name,value,wet)
    return {prefab=name,IsValid=yes,GetIsWet=function() return wet end,components={fuel={fuelvalue=value,fueltype="burnable"},
        inventoryitem={GetGrandOwner=function() return nil end}}}
end
local tuft,twig=burn("cutgrass",15,true),burn("twigs",60,false)
house.actor.components.inventory.FindItems=function(_,fn) return fn(tuft) and {tuft} or {} end
house.counts=function() return {twigs=40,cutgrass=30} end
house.eachStock=function(_,fn) fn(twig,false) end
local got
house.fetch=function(_,name) got=name;return true end
house.action=function(_,_,_,item) got=item.prefab;return true end
ACTIONS=ACTIONS or {ADDFUEL={},ADDWETFUEL={}}
assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and got=="twigs","the better fuel is fetched")
assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and got=="cutgrass","enough in hand")
house.eachStock=function() end
TheSim={FindEntities=function() return {} end}
house.actor.Transform={GetWorldPosition=function() return 0,0,0 end}
assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and got=="cutgrass","nothing better, so this")
print("PASS night fire takes the better fuel")
-- The planner turned down what she held: the chest is looked at, no crash.
do
    house.eachStock=function(_,fn) fn(twig,false) end
    house.context={world={}}
    local asked=0
    package.loaded["robot/preparation"]={Fuel=function(_,_,_,rows)
        asked=asked+1
        if asked==1 then return end
        return {item=rows[#rows].item,value=60}
    end}
    got=nil
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and got=="twigs","then the chest")
    house.context=nil
end
print("PASS refused fuel in hand")
-- One trip for grass brings a night's worth, not the single tuft now missing.
do
    house.context=nil
    house.eachStock=function(_,fn) fn(burn("cutgrass",15,false),false) end
    house.actor.components.inventory.FindItems=function() return {} end
    house.counts=function() return {cutgrass=400} end
    local n
    house.fetch=function(_,_,qty) n=qty;return true end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and n==20,"a stack of grass for the night")
    house.counts=function() return {cutgrass=9} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and n==9,"or what there is")
    print("PASS grass comes by the stack")
end
-- A refuel called off because the fire had enough is no fault of the pit's.
do
    local Stock=require("wicker_stock")
    ACTIONS=ACTIONS or {ADDFUEL="ADDFUEL",ADDWETFUEL="ADDWETFUEL"}
    function GetTime() return 100 end
    pit.components.fueled.currentfuel=20
    local h={retry={},failed=Stock.failed,calledOff=Stock.calledOff,wasCalledOff=Stock.wasCalledOff}
    h:failed(pit);assert(h.retry[pit],"a refused pit rests");h.retry[pit]=nil
    h:calledOff(pit);assert(h:wasCalledOff(pit));h:failed(pit,45)
    assert(not h.retry[pit],"a called-off one does not")
    assert(not h:wasCalledOff(nil))
    local stick=burn("twigs",15,true)
    house.actor.components.inventory.FindItems=function() return {stick} end
    house.eachStock=function(_,fn) fn(stick,true) end
    house.calledOff,house.wasCalledOff=Stock.calledOff,Stock.wasCalledOff
    local short,check=true
    house.action=function(_,_,_,_,valid) check=valid;return true end
    fuel.UseFuel(house,pit,false,false,function() return short and 5 end)
    assert(check,"she goes to feed it");short=false
    assert(not check() and house:wasCalledOff(pit),"the need passed on the way")
    print("PASS a called-off refuel leaves the pit free")
end
-- The last twigs are for torches while there is grass to burn (SV1).
do
    house.context=nil
    house.actor.components.inventory.FindItems=function() return {} end
    local grass,stick=burn("cutgrass",15,false),burn("twigs",15,false)
    house.eachStock=function(_,fn) fn(stick,false);fn(grass,false) end
    local took,n
    house.fetch=function(_,name,qty) took,n=name,qty;return true end
    house.counts=function() return {twigs=8,cutgrass=300} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and took=="cutgrass","grass, not the last twigs")
    house.counts=function() return {twigs=8,cutgrass=5} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and took=="twigs","no grass: twigs burn")
    house.counts=function() return {twigs=22,cutgrass=20} end
    assert(fuel.UseFuel(house,pit,true,false,function() return 5 end) and took=="twigs" and n==14,"only the spare ones")
    print("PASS twigs kept for torches")
end
-- A full pack by a dying pit: a piece of gear makes way for the fuel.
do
    house.context=nil
    house.point=function() end
    local inv=house.actor.components.inventory
    inv.FindItems=function() return {} end
    local room=0
    inv.CanAcceptCount=function() return room end
    local goop=burn("glommerfuel",180,false)
    house.counts=function() return {glommerfuel=19} end
    house.eachStock=function(_,fn) fn(goop,false) end
    local shed,got=0
    package.loaded.wicker_storage={ShedGear=function(_,needed) assert(needed());shed=shed+1;room=1;return true end}
    house.fetch=function(_,name) got=name;return room>0 end
    assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and shed==1 and not got,"a piece is put down first")
    assert(fuel.UseFuel(house,pit,true,false,function() return 200 end) and shed==1 and got=="glommerfuel","then the fuel comes")
end
print("PASS a full pack makes room for fuel")
-- The scarcer of twigs and grass is left alone while the other is plenty (SV1).
assert(fuel.Kindling({twigs=40,cutgrass=300},"twigs")==40 and fuel.Kindling({twigs=40,cutgrass=300},"cutgrass")==8,"burn the grass")
assert(fuel.Kindling({twigs=200,cutgrass=300},"twigs")==8 and fuel.Kindling({twigs=5,cutgrass=10},"twigs")==0,"plenty of both, or neither")
print("PASS the scarcer kindling is kept")
