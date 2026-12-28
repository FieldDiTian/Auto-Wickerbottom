-- Berries are kept for the pot while there is meat for it and a better bite.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
for _,m in ipairs({"wicker_perish","wicker_food_policy"}) do package.preload[m]=function() return {} end end
package.preload.wicker_recipe_oracle=function() return {IsIngredient=function(n) return n~="petals" end} end
local Rations=require("wicker_rations")
local far,full=0,.6
local n={monstermeat_dried=5,smallmeat_dried=10}
local h={materialHome={},counts=function() return n end,actor={GetPosition=function() return {DistSq=function() return far end} end,
    components={hunger={GetPercent=function() return full end}}}}
local function item(p,ready) return {prefab=p,HasTag=function(_,t) return ready and t=="preparedfood" end} end
assert(Rations.Saved(h,item("berries"),9.4),"kept for meatballs")
assert(not Rations.Saved(h,item("smallmeat_dried"),12.5),"jerky is the better bite")
assert(not Rations.Saved(h,item("meatballs",true),12))
assert(not Rations.Saved(h,item("meat"),25))
assert(not Rations.Saved(h,item("petals"),5),"no use in a pot")
full=.2;assert(not Rations.Saved(h,item("berries"),9.4),"hungry: eat what is there");full=.6
far=1e4;assert(not Rations.Saved(h,item("berries"),9.4),"away from home");far=0
n={smallmeat_dried=10};assert(not Rations.Saved(h,item("berries"),9.4),"no meat to cook")
n={monstermeat=5};assert(not Rations.Saved(h,item("berries"),9.4),"nothing else to eat")
print("saved berries ok")
