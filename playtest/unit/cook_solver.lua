-- lua5.1 playtest/unit/cook_solver.lua
-- Recipe oracle, ingredient prices, cheapest-first search, the waste limit,
-- round-robin pots and pinned ingredients, on a small stand-in cookbook that
-- follows the vanilla candidate rules (top priority, zero weight skipped).
package.path="autonomous_wickerbottom/scripts/?.lua;"..package.path
TUNING={BASE_COOK_TIME=20,PERISH_FRESH=.5,PERISH_STALE=.2}
local now=0
GetTime=function() return now end

local ingredients={
    monstermeat={tags={meat=1,monster=1}}, meat={tags={meat=1}}, butter={tags={dairy=1}},
    berries={tags={fruit=.5}}, twigs={tags={inedible=1}}, ice={tags={frozen=1}},
    honey={tags={sweetener=1}}, bird_egg={tags={egg=1}},
}
local recipes={cookpot={
    meatballs={name="meatballs",priority=-1,hunger=62.5,health=3,sanity=5,cooktime=.75,
        test=function(_,_,t) return t.meat and not t.inedible end},
    waffles={name="waffles",priority=10,hunger=37.5,health=60,sanity=5,cooktime=.5,
        test=function(_,n,t) return n.butter and n.berries and t.egg end},
    taffy={name="taffy",priority=10,hunger=25,health=-3,sanity=15,cooktime=2,
        test=function(_,_,t) return (t.sweetener or 0)>=3 and not t.meat end},
    wetgoop={name="wetgoop",priority=-2,hunger=0,health=0,sanity=0,cooktime=.25,test=function() return true end},
}}
local tests=0
function GetCandidateRecipes(cooker,data)
    tests=tests+1
    local found={}
    for _,r in pairs(recipes[cooker] or {}) do if r.test(cooker,data.names,data.tags) then found[#found+1]=r end end
    table.sort(found,function(a,b) return (a.priority or 0)>(b.priority or 0) end)
    local top={}
    for _,r in ipairs(found) do if (r.priority or 0)==(found[1].priority or 0) then top[#top+1]=r end end
    return top
end
package.loaded.cooking={ingredients=ingredients,recipes=recipes,
    GetRecipe=function(cooker,name) return recipes[cooker][name] end}
package.loaded.wicker_meals={KeepsSeed=function() return false end}

local Oracle=require("wicker_recipe_oracle")
local Price=require("wicker_ingredient_price")
local Solver=require("wicker_cook_solver")

-- Oracle: native candidates, remembered per cooker and multiset.
local a,known=Oracle.Outcomes("cookpot",{"meat","berries","berries","ice"})
assert(#a==1 and a[1].name=="meatballs" and not known)
local b,again=Oracle.Outcomes("cookpot",{"ice","berries","meat","berries"})
assert(b==a and again,"the same four names in any order are answered from memory")
assert(Oracle.Outcomes("cookpot",{"twigs","twigs","twigs","twigs"})[1].name=="wetgoop")

-- Stand-in world items.
local box={prefab="icebox",components={container={}}}
local function item(prefab,n,stats,fresh)
    return {prefab=prefab,GUID=prefab..n,components={
        edible=stats and {hungervalue=stats[1],healthvalue=stats[2],sanityvalue=stats[3]} or nil,
        stackable={StackSize=function() return n end},
        perishable=fresh and {GetPercent=function() return fresh end,perishremainingtime=10000} or nil,
        inventoryitem={owner=box}}}
end
local STATS={monstermeat={18.75,-20,-10},meat={25,1,0},butter={25,40,0},berries={9.375,0,0},
    ice={2.6,.5,0},honey={9.375,3,0},bird_egg={9.375,0,0}}
local function house(stock)
    local items={}
    for prefab,n in pairs(stock) do items[#items+1]=item(prefab,n,STATS[prefab],1) end
    return {actor={},items=items,eachStock=function(self,fn) for _,v in ipairs(self.items) do fn(v,false) end end,
        available=function() return true end,reserved=function() return 0 end}
end

-- Prices: twigs and ice are not free; butter is dear; monster meat is cheap.
assert(Price.Worth(item("twigs",1))==10 and Price.Worth(item("ice",1,STATS.ice))==10)
assert(Price.Worth(item("monstermeat",1,STATS.monstermeat))==Price.FLOOR)
assert(Price.Worth(item("butter",1,STATS.butter))==65)
assert(Price.Freshness(.1)<Price.Freshness(1),"food about to spoil costs less")
assert(Price.Scarcity(1)>Price.Scarcity(20),"the last unit of a kind costs more")

local function meatballs(outcomes)
    for _,r in ipairs(outcomes) do if r.name~="meatballs" then return false end end
    return true
end
local function contains(list,name)
    for _,v in ipairs(list) do if v==name then return true end end
    return false
end

-- Cheapest first: monster meat and berries, never butter.
local rows,left=Solver.Pantry(house({monstermeat=2,butter=3,berries=6,ice=4}))
local names,cost=Solver.Cheapest(Solver.Kinds(rows,left),"cookpot",meatballs,{waste=true})
assert(names and not contains(names,"butter"),"an ordinary dish is made from the cheapest ingredients")
table.sort(names)
assert(table.concat(names,",")=="berries,berries,monstermeat,monstermeat",table.concat(names,","))

-- The waste limit: only butter can fill the pot, so no meatballs at all.
rows,left=Solver.Pantry(house({monstermeat=1,butter=3}))
assert(Solver.Cheapest(Solver.Kinds(rows,left),"cookpot",meatballs,{waste=true})==nil,
    "meatballs are never made with three butter")

-- A dish that needs butter may still use it.
rows,left=Solver.Pantry(house({butter=1,berries=2,bird_egg=2,ice=2}))
names=Solver.Cheapest(Solver.Kinds(rows,left),"cookpot",function(o) return o[1].name=="waffles" end,{waste=true})
assert(names and contains(names,"butter"),"waffles may spend the butter they require")

-- Round robin over three pots: first dish, second dish, then the first again.
local Cooking=require("wicker_cooking")
local pots={{prefab="cookpot",GUID=1},{prefab="cookpot",GUID=2},{prefab="cookpot",GUID=3}}
rows,left=Solver.Pantry(house({meat=8,berries=8,honey=6,ice=4}))
local plan=Solver.Round(rows,left,pots,Cooking.OrderRequests({"meatballs","taffy"}))
assert(#plan.pots==3 and plan.pots[1].request.dish=="meatballs" and plan.pots[2].request.dish=="taffy"
    and plan.pots[3].request.dish=="meatballs","each pass gives every dish a pot, highest first")
local total=0
for _,n in pairs(plan.total) do total=total+n end
assert(total==12,"the round gathers exactly twelve ingredients")
assert(left.meat==8,"planning never changes the caller's stock count")

-- A pinned ingredient always goes in, even when it costs more.
plan=Solver.Round(rows,left,{pots[1]},Cooking.OrderRequests({"meatballs"},{meatballs={"ice"}}))
assert(contains(plan.pots[1].batch,"ice"),"the player's pinned ingredient is used")

-- The per-frame budget: a cold search spreads over frames, then finishes.
Oracle.Reset()
Solver.BUDGET=2
-- Taffy is the dearest acceptable set here, so several cheaper sets are
-- tested and refused first.
rows,left=Solver.Pantry(house({monstermeat=1,berries=3,ice=3,honey=6}))
local function taffy(o) return o[1].name=="taffy" end
local frames,found=0,nil
repeat
    now=now+1;frames=frames+1
    local n,state=Solver.Cheapest(Solver.Kinds(rows,left),"cookpot",taffy,{waste=true})
    if n then found=n else assert(state=="pending","nil means no batch exists; here one does") end
until found or frames>200
assert(found and frames>1,"a cold search is spread over several frames")
table.sort(found)
assert(table.concat(found,",")=="berries,honey,honey,honey",table.concat(found,","))
Solver.BUDGET=300

-- A short success cannot truncate a longer query. Pots of the same type
-- can reject different dishes, and the caller can sort the returned bill.
do
    now=now+1
    local search=Solver.MenuSearch(rows,left)
    local function compare(predicate,kind)
        local function trace(run)
            local path={}
            local n,c,o=run(kind or "cookpot",{accept=function(outcomes,bill,cost)
                path[#path+1]=table.concat(bill,",").."/"..outcomes[1].name.."/"..string.format("%.17g",cost)
                return predicate(outcomes,bill,cost)
            end})
            if n then table.sort(n) end
            return table.concat(path,"|"),n and table.concat(n,","),c,o
        end
        local a,b,c,d=trace(function(k,r)return Solver.Batch(rows,left,k,r) end)
        local e,f,g,i=trace(search)
        assert(a==e and b==f and c==g and d==i)
    end
    local function any()return true end
    local function none()return false end
    compare(any);compare(none);compare(taffy);compare(any);compare(none);compare(meatballs)
    local direct=Solver.Batch
    Solver.Batch=function()error("should replay the entire completed list")end
    assert(search("cookpot",{accept=any}))
    Solver.Batch=direct
    local pinned={"honey","honey","honey","berries"}
    assert(search("cookpot",{pins=pinned,accept=taffy}))
    Oracle.Reset()
    Solver.BUDGET=1;now=now+1
    local limited=Solver.MenuSearch(rows,left)
    local _,pending=limited("cookpot",{accept=none})
    assert(pending=="pending")
    Solver.BUDGET=300;now=now+1
    assert(limited("cookpot",{accept=taffy}),"never reuse an incomplete traversal")
end

-- A change to one ingredient invalidates only combinations containing it.
-- A new competitor changes the whole cooker, even for a cached miss.
local sweet={"honey","honey","honey","berries"}
local bland={"twigs","twigs","twigs","twigs"}
recipes.otherpot={wetgoop=recipes.cookpot.wetgoop}
local other=Oracle.Outcomes("otherpot",bland)
local original=Oracle.Outcomes("cookpot",bland)
assert(Oracle.Outcomes("cookpot",sweet)[1].name=="taffy")
ingredients.honey.tags.sweetener=.5
now=now+1
assert(Oracle.Known("cookpot",sweet)==nil and Oracle.Known("cookpot",bland)==original)
assert(Oracle.Outcomes("cookpot",sweet)[1].name=="wetgoop")
recipes.cookpot.extra={name="extra",priority=2,test=function()return true end}
now=now+1
assert(Oracle.Known("cookpot",bland)==nil and Oracle.Known("otherpot",bland)==other)
assert(Oracle.Outcomes("cookpot",bland)[1].name=="extra")
recipes.cookpot.extra.test=function()return false end
now=now+1
assert(Oracle.Outcomes("cookpot",bland)[1].name=="wetgoop")
do
    local kitchen=require("robot/kitchen")
    local w={free=1,room={ice=2},capacity={ice=40,berries=20}}
    assert(kitchen.PackGap(w,{ice=2,berries=2})==0,"use the last slot and an existing stack")
    assert(kitchen.PackGap(w,{ice=3,berries=1})==1,"one more stack spills over")
    w.free=0
    assert(kitchen.PackGap(w,{ice=2})==0 and kitchen.PackGap(w,{ice=2,berries=2})==1)
end
print("cook_solver ok")
