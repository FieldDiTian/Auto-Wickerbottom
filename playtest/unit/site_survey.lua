-- The opening's base-site survey (E05): what a player weighs when choosing
-- where to settle, tested on hand-made looks.
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
local Survey=require("robot/site_survey")
local s=Survey.New()
local function put(prefab,x,z,n)
    local seen={}
    for i=1,n do seen[i]={prefab=prefab,x=x+i*.5,z=z} end
    return seen
end
local function look(...)
    local all={}
    for _,list in ipairs({...}) do for _,e in ipairs(list) do all[#all+1]=e end end
    return Survey.Look(s,all)
end
-- Site A (around 16,16): berries, grass, saplings, a pond, but a spider den.
look(put("berrybush",10,10,6),put("grass",12,20,8),put("sapling",20,12,6),put("pond",18,18,1),put("spiderden",22,22,1))
-- Site B (around 208,16): berries, carrots, rabbit holes, trees, boulders.
look(put("berrybush",200,10,6),put("carrot_planted",205,20,4),put("rabbithole",210,12,3),
    put("evergreen",215,20,10),put("rock1",200,25,3),put("grass",198,8,6))
-- Walking past again never counts the same bushes twice.
assert(look(put("berrybush",200,10,6))==0,"a second look adds nothing")
local a=Survey.Score(s,16,16,{x=0,z=0})
local b,parts,food=Survey.Score(s,208,16,{x=0,z=0})
assert(b>a,"a spider den beside the fire outweighs its food: "..a.." vs "..b)
assert(parts.berries>0 and parts.reach<0 and food>=Survey.MIN_FOOD)
local best=Survey.Best(s,{spawn={x=0,z=0}})
assert(best and math.abs(best.x-208)<1,"the best site is B: "..tostring(best and best.x))
-- Ground with no food is never chosen.
local bare=Survey.New()
Survey.Look(bare,put("evergreen",0,0,15))
local none,why=Survey.Best(bare,{})
assert(not none and why:find("food"),why)
-- Save and load keep the tally; foreign keys are dropped.
local back=Survey.Load({version=1,cells={["6,0"]={berries=99,junk=3},bad={berries=1}}})
assert(back.cells["6,0"].berries==Survey.CAP.berries and not back.cells["6,0"].junk and not back.cells.bad)
assert(Survey.Describe(parts):find("berries",1,true))
print("PASS base-site survey weighs food, materials and danger, and saves its tally")
-- Standing at a cell's centre she sees it whole: a mined-out field drops.
local f=Survey.New()
Survey.Look(f,put("rock1",16,16,3))
assert(f.cells["0,0"].boulder==3)
Survey.Look(f,{},{x=16,z=16})
assert((f.cells["0,0"].boulder or 0)==0,"the boulders she no longer sees are gone")
print("PASS a cell seen up close takes its current counts")
look(put("rock1",200,25,4))
-- Strict choice wants stone too: site B now has four boulders, so it stands;
-- with the stone bar raised beyond them, nothing qualifies.
assert(Survey.Best(s,{spawn={x=0,z=0},strict=true}),"B has food and stone")
local bar=Survey.MIN_STONE
Survey.MIN_STONE=99
local none2,why2=Survey.Best(s,{strict=true})
assert(not none2 and why2:find("stone"),why2)
Survey.MIN_STONE=bar
print("PASS a strict choice needs stone near the site")
-- While scouting can go on, a site beside heavy danger is no candidate.
local t=Survey.New()
Survey.Look(t,put("berrybush",0,0,8))
Survey.Look(t,put("rock1",8,8,6))
Survey.Look(t,put("tentacle",10,0,2))
assert(not Survey.Best(t,{strict=true}),"two tentacles (-40) beside the food: keep scouting")
assert(Survey.Best(t,{}),"late fallback may still take it")
print("PASS a strict choice refuses a site beside heavy danger")
