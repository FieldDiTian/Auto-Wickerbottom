-- Silk and pigskin go to the umbrella and its sewing kit before any hat.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local now=100
function GetTime() now=now+100 return now end
function RoundBiasedUp(n) return math.floor(n+.5) end
FUELTYPE={USAGE="USAGE"};EQUIPSLOTS={HEAD="head",BODY="body",HANDS="hands"};SEASONS={WINTER="winter"}
TheWorld={state={},components={}}
local function ing(t) local o={} for k,v in pairs(t) do o[#o+1]={type=k,amount=v} end return {ingredients=o} end
local recipes={umbrella=ing{twigs=6,pigskin=1,silk=2},sewing_kit=ing{log=1,silk=8,houndstooth=2},eyebrellahat=ing{deerclops_eyeball=1,twigs=15,boneshard=4}}
function GetValidRecipe(n) return recipes[n] end
local K=require("wicker_rain_kit")
local stock,items,mind={silk=12,houndstooth=40},{},.6
local h={actor={components={builder={ingredientmod=1},inventory={equipslots={}},sanity={GetPercentWithPenalty=function() return mind end}}},
    counts=function() return stock end,reserved=function() return 0 end,
    eachStock=function(_,f) for _,v in ipairs(items) do f(v) end end}
local function umbrella(left) return {prefab="umbrella",HasTag=function() return false end,components={waterproofer={},equippable={equipslot="hands"},
    fueled={maxfuel=10,fueltype="USAGE",GetPercent=function() return left end}}} end
items={umbrella(.8)}
local st=K.State(h)
assert(st.goal=="sewing_kit" and st.silk==8 and not st.trip,"a sound umbrella: make the kit, but do not go out for it")
assert(not K.Spares(h,"silk",6),"twelve silk are not two top hats")
stock.silk=14;assert(K.Spares(h,"silk",6))
stock.silk=6;mind=.1;assert(K.Spares(h,"silk",6),"a failing mind comes first");mind=.6
items={umbrella(.3)};assert(K.State(h).trip,"half worn and nothing to mend it with")
TheWorld.state.isspring=true
stock.pigskin=1
assert(not K.Spares(h,"pigskin",1,true),"goggles must leave a replacement when silk runs short")
assert(K.Spares(h,"pigskin",1),"the reservation does not block raid gear")
mind=.1;assert(K.Spares(h,"pigskin",1,true));mind=.6
stock.silk=8
assert(K.Spares(h,"pigskin",1,true),"enough silk to mend the umbrella")
TheWorld.state.isspring=nil
items={umbrella(.02)};stock={silk=10,houndstooth=2,pigskin=0}
st=K.State(h);assert(not st.cover and st.name=="umbrella" and st.silk==10 and st.goal=="sewing_kit" and st.needs.pigskin==1)
assert(K.Owns(h,"umbrella")==false,"worn out is not owned")
stock.pigskin=1;assert(K.State(h).goal=="umbrella" and not K.Spares(h,"pigskin",1))
stock={deerclops_eyeball=1,boneshard=4};st=K.State(h)
assert(st.goal=="eyebrellahat" and st.needs.twigs==15,"an eyeball makes the better cover")
stock.boneshard=1;assert(K.State(h).name=="umbrella")
items={umbrella(1),{prefab="sewing_kit",components={sewing={}}}}
st=K.State(h);assert(not st.goal and not next(st.needs) and not st.trip and K.Owns(h,"rope")==nil)
print("PASS rain kit")
