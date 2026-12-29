-- A home picking round brings fertilizer along for the plants that the
-- pick leaves barren, so feeding them needs no second trip home.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TheWorld={state={isday=true},components={wicker_survivor={pastures={sites={}}}},Map={}}
TheSim={FindEntities=function() return {} end}
ACTIONS={};FOODTYPE={};TUNING={};EQUIPSLOTS={}
function GetTime() return 0 end
local R=require("wicker_resources")
local Garden=require("wicker_garden")
local function at(d) return {DistSq=function() return d*d end} end
for name in pairs(Garden.Orchard) do
    assert(Garden.Plants[name] and Garden.Fertilizable[name])
    local reach=Garden.Berries[name] and 48 or 40
    assert(Garden.InFeedRange(name,{},at(reach)) and not Garden.InFeedRange(name,{},at(reach+.1)))
end
assert(Garden.Plants.depleted_grass and not Garden.Fertilizable.depleted_grass)
assert(not Garden.InFeedRange("grass",{},at(35)))
local function plant(prefab,cycles,barren)
    local v={prefab=prefab,tags={pickable=not barren},components={}}
    v.components.pickable={transplanted=true,cycles_left=cycles,CanBeFertilized=function() return barren end}
    function v:IsValid() return true end
    function v:IsInLimbo() return false end
    function v:HasTag(t) return self.tags[t] end
    return v
end
local held={}
local stock={poop=6,spoiled_food=0}
local h={nearby={plant("bananabush",1),plant("bananabush",3),plant("rock_avocado_bush",0,true),plant("grass",nil)}}
h.actor={components={inventory={Has=function(_,name) local n=held[name] or 0;return n>0,n end}}}
function h:counts() return stock end
function h:reserved() return 0 end
local slots=0
function h:freeSlots() return slots end
for n=0,1 do
    slots=n
    assert(not R.FertilizerToCarry(h,{}),"keep room for the harvest")
end
slots=2
assert(not R.FertilizerToCarry(h,{need="hunger"}),"pick food before fetching manure")
assert(not R.FertilizerToCarry(h,{foodUrgent=true}),"skip the detour during a shortage")
local name,total=R.FertilizerToCarry(h,{})
assert(name=="poop" and total==2,"one for the last-cycle bush and one for the barren bush")
held.poop=1
assert(not R.FertilizerToCarry(h),"with some fertilizer in hand she does not walk back for more mid-round")
held.poop=0;stock.spoiled_food=4
name,total=R.FertilizerToCarry(h)
assert(name=="spoiled_food" and total==2,"spoiled food goes before manure")
h.nearby={plant("bananabush",3)}
assert(not R.FertilizerToCarry(h),"no plant needs feeding this round")
print("PASS a picking round carries fertilizer for plants it leaves barren")
