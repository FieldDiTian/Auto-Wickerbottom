-- Cook orders can pin crock-pot ingredients per dish.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
STRINGS={NAMES={MEATBALLS="Meatballs",MEAT="Meat",ICE="Ice",BERRIES="Berries",FISHSTICKS="Fish Sticks"}}
local ingredients={meat={tags={meat=1}},ice={tags={frozen=1}},berries={tags={fruit=.5}},twigs={tags={inedible=1}},
    fish={tags={meat=.5,fish=1}},meat_cooked={tags={meat=1}}}
package.loaded.cooking={ingredients=ingredients}
function GetCandidateRecipes(cooker,data)
    if cooker~="cookpot" then return {} end
    local t=data.tags
    if (data.names.twigs or 0)>=1 and (t.fish or 0)>=.5 then return {{name="fishsticks",weight=1}} end
    if (t.meat or 0)>0 and not data.names.twigs then return {{name="meatballs",weight=1}} end
    return {{name="wetgoop",weight=1}}
end
local Pins=require("wicker_dish_pins")

-- Wire format round trip.
assert(Pins.Encode("meatballs",{"meat","ice","ice"})=="meatballs=meat+ice+ice" and Pins.Encode("meatballs",nil)=="meatballs")
local dishes,pins=Pins.Split({"meatballs=meat+ice+ice","fishsticks"})
assert(dishes[1]=="meatballs" and dishes[2]=="fishsticks" and #pins.meatballs==3 and not pins.fishsticks)
assert(not Pins.Split({"meatballs=a+b+c+d+e"}),"at most four pins")
assert(not Pins.Split({"meat balls"}) and not Pins.Split({"meatballs=meat++ice"}))

-- The picker lists prefabs, mapping vanilla's cooked-meat keys back.
local listed={}
for _,p in ipairs(Pins.Ingredients()) do listed[p]=true end
assert(listed.cookedmeat and not listed.meat_cooked and listed.meat)
assert(Pins.IsIngredient("cookedmeat") and not Pins.IsIngredient("meat_cooked=") and not Pins.IsIngredient("rocks"))

-- Four pins must make the dish; fewer are accepted and filled by her search.
assert(Pins.Makes({"meat","ice","ice","berries"},"meatballs"))
assert(not Pins.Makes({"meat","ice","ice","twigs"},"meatballs"))
local ok,why=Pins.Validate({meatballs={"meat","ice","ice","twigs"}},{"meatballs"})
assert(not ok and why:find("Meatballs",1,true),why)
assert(not Pins.Validate({meatballs={"rocks"}},{"meatballs"}),"only crock-pot ingredients")
assert(not Pins.Validate({fishsticks={"fish"}},{"meatballs"}),"pins belong to ordered dishes")
local clean=Pins.Validate({meatballs={"meat","meat"}},{"meatballs"})
assert(clean and #clean.meatballs==2)
assert(next(Pins.Validate(nil,{"meatballs"}))==nil)

-- The search keeps only pots holding every pin of the dish they make.
assert(Pins.Fits({"meat","meat","ice","ice"},{"meatballs"},clean))
assert(not Pins.Fits({"meat","ice","ice","ice"},{"meatballs"},clean))
assert(Pins.Fits({"fish","twigs","ice","ice"},{"fishsticks"},clean),"unpinned dishes are unaffected")
assert(Pins.Fits({"meat"},{"meatballs"},nil))

-- Missing pinned stock is named for the order status.
local short=Pins.Missing({"meat","meat","ice"},{meat={available=1},ice={available=3}})
assert(short=="Meat 1/2",short)
print("PASS dish pins: wire format, picker list, four-pin recipe check, partial pins in the search and missing stock")
