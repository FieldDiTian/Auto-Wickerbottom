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
function house:counts() return {nitre=4} end
function house:reserved() return 0 end
local fetched
function house:fetch(name,n,needed,valid)
    assert(name=="nitre" and needed() and valid(nitre))
    fetched=n
    return true
end
assert(fuel.UseFuel(house,target,true,false,function() return 1 end))
assert(fetched==3,"Keep the cold fire reserve when fetching nitre")
target.prefab="other_fueled_object"
assert(fuel.UseFuel(house,target,true,false,function() return 1 end))
assert(fetched==1,"Do not apply the cold fire reserve to other targets")
