-- A small live-registry substitute exercises the same planner House:craft calls.
package.path = "autonomous_wickerbottom/scripts/?.lua;"..package.path
local K = require("wicker_knowledge")
-- The fixture edits stock tables in place between plans. Native containers
-- push itemget/itemlose; emit the same signal so memoized stock is re-read.
do
    local Perception,plan=require("robot/perception"),K.Plan
    K.Plan=function(...) Perception.Bump() return plan(...) end
end
AllRecipes = {}
function GetValidRecipe(name) return AllRecipes[name] end
function GetTime() return 0 end
function RoundBiasedUp(n) return math.floor(n+.5) end
function CanPrototypeRecipe(level, trees) return trees.SCIENCE >= level.SCIENCE end
local function recipe(name, product, materials, count, science)
    local r = {name=name, product=product, ingredients=materials, character_ingredients={}, tech_ingredients={},
        numtogive=count or 1,level={SCIENCE=science or 0}}
    AllRecipes[name] = r
    return r
end
local function ing(name, amount) return {type=name, amount=amount} end
local saw = recipe("saw","saw",{ing("twine",2),ing("grass",1)})
recipe("bad_twine","twine",{ing("saw",1)})
recipe("woven_twine","twine",{ing("grass",3)},2)
recipe("lab","lab",{}).placer = "lab_placer"
recipe("mould","mould",{ing("press",0),ing("grass",1)})
recipe("contrast","contrast",{ing("grass",3)})
recipe("kit","kit",{ing("twine",1),ing("twine_holder",1)})
recipe("twine_holder","twine_holder",{ing("twine",1)})
recipe("rare_handle","handle",{ing("ore",1)})
recipe("wooden_handle","handle",{ing("wood",1)})
recipe("pick","pick",{ing("handle",1),ing("ore",1)})
local magic = recipe("magic","magic",{})
magic.character_ingredients = {ing("sanity",75)}

local held, stored, locked, reserved = {}, {}, {}, {}
local inv = {GetActiveItem=function() end}
function inv:Has(name, n, crafting)
    local x = (held[name] or 0) + (crafting and (self.chestOpen and stored[name] or 0) or locked[name] or 0)
    return x >= n, x
end
local b = {ingredientmod=1,accessible_tech_trees={SCIENCE=0},station_recipes={}}
function b:KnowsRecipe(r) return r.level.SCIENCE==0 end
function b:CanLearn(name) return not AllRecipes[name].builder_tag end
function b:HasCharacterIngredient(i) return i.amount < 30 end
local h = {actor={components={builder=b,inventory=inv}}}
function h:reserved(name) return reserved[name] or 0 end
function h:eachStock(fn)
    for _,counts in ipairs({held,stored,locked}) do
        for name,count in pairs(counts) do
            if count>0 then
                local item={prefab=name,components={stackable={StackSize=function() return count end}},
                    HasTag=function() return counts==locked end}
                fn(item, counts~=stored)
            end
        end
    end
end
function h:available() return true end
local function step(name,kind)
    -- The fixture edits stock tables directly; native containers would push
    -- itemget/itemlose. Signal the change so memoized stock is re-read.
    require("robot/perception").Bump()
    local s,why=K.Plan(h,name)
    assert(s and s.kind==kind, name.." expected "..kind.." got "..(s and s.kind or tostring(why)))
    return s
end
stored.grass=4
locked.grass=2
assert(step("saw","fetch").total==5)
inv.chestOpen=true
assert(inv:Has("grass",3,true) and not inv:Has("grass",3))
assert(step("saw","fetch").total==5,"opening the source chest must not satisfy a withdrawal")
inv.chestOpen=false
held.grass,stored.grass=3,1
assert(step("saw","craft").recipe.name=="woven_twine")
held.twine,held.grass=2,0
assert(step("saw","fetch").prefab=="grass")
held.grass,stored.grass=1,0
assert(step("saw","craft").recipe==saw)
reserved.grass=1
assert(not K.Plan(h,"saw"))
reserved.grass=0
held.twine,held.grass=0,4
assert(step("kit","craft").recipe.name=="woven_twine")
reserved.twine=2
assert(not K.Plan(h,"kit"))
reserved.twine=0
held.ore,held.wood=1,1
assert(step("pick","craft").recipe.name=="wooden_handle")
assert(not K.Plan(h,"lab") and not K.Plan(h,"magic"))
held.press=1
assert(step("mould","craft").recipe.name=="mould")
b.ingredientmod,held.grass=.5,1
assert(not K.Plan(h,"contrast"))
held.grass=2
assert(step("contrast","craft"))
b.ingredientmod=1
saw.level.SCIENCE=2
assert(not K.Plan(h,"saw"))
local station = {components={prototyper={trees={SCIENCE=2}}},
    IsValid=function() return true end,HasTag=function() return true end,HasOneOfTags=function() return false end}
h.nearby={station}
package.preload.techtree=function() return {BONUS_TECH={}} end
held.twine=2
assert(step("saw","station").station==station)
saw.builder_tag="some_other_character"
assert(not K.Plan(h,"saw"))
print("PASS transitive crafting, alternative recipes, stack counts, shared reserves, catalysts and native access checks")

-- The crafting bill draws only on supplies already in the pack and home stores.
local materials=require("wicker_materials")
local pos={x=2,z=0,Get=function() return 2,0,0 end}
TheWorld={components={},Map={IsAboveGroundAtPoint=function() return true end,IsPointNearHole=function() return false end}}
TheSim={FindEntities=function() return {} end}
function h.actor:GetDistanceSqToInst() return 4 end
function inv:CanAcceptCount(_,n) return n end
local n=3
local pile={prefab="grass",components={inventoryitem={canbepickedup=true},stackable={StackSize=function() return n end}},
    IsValid=function() return true end,GetPosition=function() return pos end,IsInLimbo=function() return false end,
    HasTag=function() return false end,HasOneOfTags=function() return false end}
h.materialSources=materials.Visible
saw.builder_tag,saw.level.SCIENCE=nil,0
held.twine,held.grass,stored.grass=0,0,0
h.nearby={pile}
n=45
assert(not K.Plan(h,"saw"),"ground materials cannot fund a crafting job")
held.grass=4
assert(step("saw","craft").recipe.name=="woven_twine")
held.grass=0
stored.grass=4
assert(step("saw","fetch").prefab=="grass")
reserved.grass=1
assert(not K.Plan(h,"saw"))
reserved.grass=0
local title="book_horticulture"
package.loaded.wicker_book_catalog={Rules={[title]={}}}
recipe(title,title,{ing("grass",1)})
recipe("book_case_tool","book_case_tool",{ing(title,1)})
assert(not K.Plan(h,title) and not K.Plan(h,"book_case_tool"),"books must be supplied by players, including intermediate recipes")
print("PASS stock-only crafting across intermediate recipes, held and shared stock, and team reserves")

-- A scythed plant can drop its output on the ground. Depleting the same
-- plant on behalf of a different player must never settle this actor's PICK.
local plant={prefab="sapling",IsValid=pile.IsValid,GetPosition=pile.GetPosition,IsInLimbo=pile.IsInLimbo,
    HasTag=function(_,tag) return tag=="plant" or tag=="silviculture" or tag=="renewable" end,
    HasOneOfTags=function(self,...) for _,tag in ipairs({...}) do if self:HasTag(tag) then return true end end return false end,
    components={pickable={product="twigs",droppicked=true,
        caninteractwith=true,CanBePicked=function() return true end}}}
h.nearby={plant}
local canCarry=true
function h:canReceive() return canCarry end
ACTIONS={PICK={}}
local check,settled
function h:action(_,_,_,valid,confirm) check,settled=valid,confirm; return true end
local step=materials.Visible(h,"twigs")
assert(step and materials.Take(h,step,function() return true end))
assert(check() and settled({wickerPicked=true}) and not settled({}),"attribute dropped harvest to the native picker")
canCarry=false
assert(not check() and not materials.Visible(h,"twigs"))
print("PASS ground harvest requires a native pick by the bot and a usable inventory slot")

TILE_SCALE=4
local hearth={}
local travel,homeDistance=2,8
local point={DistSq=function(_,q) assert(q==hearth);return homeDistance^2 end}
pile.prefab="twigs"
pile.GetPosition=function() return point end
h.actor.GetDistanceSqToInst=function() return travel^2 end
assert(materials.LocalDrop(h.actor,hearth,pile))
travel=5
assert(not materials.LocalDrop(h.actor,hearth,pile),"stay on the current garden visit")
homeDistance,travel=32,1
assert(not materials.LocalDrop(h.actor,hearth,pile),"do not follow a trail of loose wild twigs")
assert(materials.LocalDrop(h.actor,nil,pile),"survival before anchoring remains available")
pile.prefab="log"
assert(materials.LocalDrop(h.actor,hearth,pile),"intentional timber collection remains available")
pile.prefab="goldnugget"
point.x,point.z=136,-572
homeDistance,travel=960,960
local oldHearth=TheWorld.components.wicker_hearth
local spot={x=point.x,z=point.z,r=4}
TheWorld.components.wicker_hearth={areas={spot}}
assert(not materials.LocalDrop(h.actor,hearth,pile),"a distant past move cannot supply gold for a hoe")
spot.marked=true
assert(materials.LocalDrop(h.actor,hearth,pile),"explicit home areas remain eligible")
spot.marked=nil
travel=3
assert(materials.LocalDrop(h.actor,hearth,pile),"loose supplies can be taken on site")
TheWorld.components.wicker_hearth=oldHearth

-- Spellbook recipes stay out of her own plans. Only an active Guide craft
-- order unlocks the ordered book.
do
    local allow=false
    package.loaded.wicker_book_catalog={Rules={book_birds={}}}
    package.loaded.wicker_book_order={Allows=function(product) return allow and product=="book_birds" end}
    recipe("book_birds","book_birds",{ing("grass",1)})
    held.grass,stored.grass=1,0
    require("robot/perception").Bump()
    local s,why=K.Plan(h,"book_birds")
    assert(not s and why:find("recipe_unavailable",1,true),"no book without an order: "..tostring(why))
    allow=true
    require("robot/perception").Bump()
    s=K.Plan(h,"book_birds")
    assert(s and s.kind=="craft" and s.recipe.name=="book_birds")
end
print("PASS craft planner, spellbooks only when a read order has no copy")

local buffered={actor={components={builder={IsBuildBuffered=function() return true end}}}}
for _,name in ipairs({"firepit","coldfirepit","firesuppressor","researchlab","treasurechest"}) do
    assert(not K.PlanPlacement(buffered,{name=name}),name)
end
-- The opening (wicker_settle) may place its first base, and only that.
for _,name in ipairs({"firepit","researchlab","treasurechest","cookpot","meatrack"}) do
    assert(K.PlanPlacement(buffered,{name=name},nil,true).kind=="place",name)
end
assert(not K.PlanPlacement(buffered,{name="firesuppressor"},nil,true))
for _,name in ipairs({"campfire","coldfire"}) do
    assert(K.PlanPlacement(buffered,{name=name}).kind=="place")
end

-- 0.3 callers pass a trailing true; only a shelf plan table is a shelf.
do
    local seen
    local realPlan=K.Plan
    K.Plan=function(house,name,onHand,request) seen=request and request.shelves or false; return nil end
    local ctx={actor=h.actor,context={world={}}}
    assert(K.Craft(ctx,"torch",true,nil,true)==false,"a stray true argument is ignored")
    assert(seen==false,"and sets no shelves")
    assert(K.Craft(ctx,"torch",true,nil,{rows={1},take=function() end})==false)
    assert(type(seen)=="table","a shelf plan still passes its rows")
    K.Plan=realPlan
end
print("PASS Knowledge.Craft ignores a stray trailing true")
